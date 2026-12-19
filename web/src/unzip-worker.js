// Copia el juego del .zip del usuario al disco privado del navegador (OPFS) como un .mkxpz sin compresión,
// sin cargarlo entero en memoria: zip.js lee el .zip por partes y se escribe con createSyncAccessHandle.
// Mensajes de salida: { type: "progress", done, total, name } · { type: "log", text }
//                     { type: "done", info } · { type: "error", error }
import { ZipReader, Reader, Uint8ArrayWriter, configure } from "@zip.js/zip.js";

configure({ useWebWorkers: false, useCompressionStream: true }); // ya estamos en un Worker

const post = (m) => self.postMessage(m);
const SMALL = 2 * 1024 * 1024; // hasta 2 MB se descomprime en memoria de una vez

// Lector del .zip con una "ventana" de 8 MB en memoria: cada lectura de un File (Blob) cuesta
// ~1 ms, y zip.js hace 2 por archivo (cabecera + datos). Con miles de archivos chicos eso era
// lo más lento; con la ventana se lee el .zip en tramos grandes y casi siempre en orden.
const WINDOW = 8 * 1024 * 1024;
class WindowedBlobReader extends Reader {
  constructor(blob) {
    super();
    this.blob = blob;
    this.size = blob.size;
    this.winStart = 0;
    this.win = new Uint8Array(0);
  }
  async readUint8Array(offset, length) {
    if (length > WINDOW / 2) return new Uint8Array(await this.blob.slice(offset, offset + length).arrayBuffer());
    const end = offset + length;
    if (offset < this.winStart || end > this.winStart + this.win.length) {
      this.winStart = offset;
      this.win = new Uint8Array(await this.blob.slice(offset, Math.min(this.size, offset + WINDOW)).arrayBuffer());
    }
    return this.win.slice(offset - this.winStart, end - this.winStart);
  }
}
const log = (text) => post({ type: "log", text });

// Archivos que el motor no usa (ejecutables de Windows, basura de macOS).
const SKIP = (p) => {
  const low = p.toLowerCase();
  const base = low.split("/").pop();
  return (
    low.startsWith("__macosx/") || low.includes("/__macosx/") || base === ".ds_store" || base === "thumbs.db" ||
    base.startsWith("._") || /\.(exe|dll)$/.test(base)
  );
};

// ¿Tiene la carpeta los datos del juego? (Data/*.rxdata —Scripts.rxdata y compañía— o un Game.rgssad empaquetado)
function hasGameData(lowNames, prefix) {
  const p = prefix.toLowerCase();
  return lowNames.some((n) => {
    if (!n.startsWith(p)) return false;
    const rel = n.slice(p.length);
    return /^data\/[^/]+\.(rxdata|rvdata2?)$/.test(rel) || /^[^/]+\.rgss(ad|2a|3a)$/.test(rel);
  });
}

// La carpeta raíz del juego: la menos profunda que tenga Game.ini (o mkxp.json si no hay Game.ini) y además
// los datos del juego. Un respaldo de partidas (saves/mkxp.json) o cualquier otro .zip con un mkxp.json suelto
// no cuenta: el motor no encontraría el juego y se cerraría.
function findRoot(names) {
  const low = names.map((n) => n.toLowerCase());
  const pick = (re) => {
    let best = null;
    for (const n of names) {
      if (!re.test(n) || SKIP(n)) continue;
      const depth = n.split("/").length;
      const prefix = n.slice(0, n.lastIndexOf("/") + 1);
      if (!hasGameData(low, prefix)) continue;
      if (!best || depth < best.depth) best = { depth, prefix, file: n.split("/").pop() };
    }
    return best;
  };
  return pick(/(^|\/)game\.ini$/i) || pick(/(^|\/)mkxp\.json$/i);
}

// ¿Es un respaldo de partidas de Añil Web (anil-partida-….zip) en vez del juego?
function isSavesBackup(names) {
  const files = names.filter((n) => !n.endsWith("/") && !SKIP(n));
  return files.some((n) => /(^|\/)anil-respaldo\.json$/i.test(n)) || (files.length > 0 && files.every((n) => /^saves\//i.test(n)));
}

async function removeEntry(root, name, recursive = false) {
  try {
    await root.removeEntry(name, { recursive });
  } catch (e) {
    if (e.name !== "NotFoundError") throw e;
  }
}

// CRC-32 (por si el .zip original no lo trae en el directorio central)
const CRC_TABLE = new Uint32Array(256).map((_, n) => {
  let c = n;
  for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
  return c >>> 0;
});
function crc32Update(crc, buf) {
  let c = ~crc >>> 0;
  for (let i = 0; i < buf.length; i++) c = CRC_TABLE[(c ^ buf[i]) & 0xff] ^ (c >>> 8);
  return ~c >>> 0;
}

function dosDateTime(d) {
  d = d instanceof Date && !isNaN(d) && d.getFullYear() >= 1980 ? d : new Date(1980, 0, 1);
  return {
    time: (d.getHours() << 11) | (d.getMinutes() << 5) | (d.getSeconds() >> 1),
    date: ((d.getFullYear() - 1980) << 9) | ((d.getMonth() + 1) << 5) | d.getDate(),
  };
}

// Mensaje: { file: File, archive: "game.mkxpz" }
// Arma un .mkxpz (zip SIN compresión, con la carpeta raíz del juego quitada) en un solo archivo de OPFS.
// Por qué un solo archivo: el motor lee OPFS con operaciones asíncronas por archivo; con 26 000 archivos sueltos,
// armar su índice de nombres (pathCache) tardaba minutos. Con un .mkxpz el índice se arma en memoria leyendo solo
// el directorio central, y cada archivo del juego se lee con un "seek" dentro del mismo archivo.
self.onmessage = async ({ data: { file, archive = "game.mkxpz" } }) => {
  const t0 = Date.now();
  let reader;
  let handle;
  try {
    log(`Archivo: ${file.name} (${(file.size / 1048576).toFixed(1)} MB)`);
    reader = new ZipReader(new WindowedBlobReader(file));
    const entries = await reader.getEntries();
    const names = entries.map((e) => e.filename);
    const root = findRoot(names);
    if (!root && isSavesBackup(names)) {
      throw new Error(
        `«${file.name}» es un respaldo de partidas, no el juego.\n` +
          "Elegí el .zip del juego (por ejemplo «POKEMON ANIL v4.14.zip», de unos 600 MB). " +
          "Las partidas se traen después, desde la app de la pantalla de inicio, con «📥 Traer mis partidas de Safari».",
      );
    }
    if (!root) {
      throw new Error(
        `«${file.name}» no parece un juego de RPG Maker / Essentials: no tiene Game.ini (o mkxp.json) junto con la carpeta Data (Scripts.rxdata).\n` +
          "Elegí el .zip del juego (por ejemplo «POKEMON ANIL v4.14.zip»).",
      );
    }
    log(`Raíz del juego: "${root.prefix || "(raíz del zip)"}" · ${entries.length} entradas en el zip`);

    const files = entries.filter((e) => !e.directory && e.filename.startsWith(root.prefix) && !SKIP(e.filename));
    const total = files.reduce((s, e) => s + e.uncompressedSize, 0);
    log(`A copiar: ${files.length} archivos, ${(total / 1048576).toFixed(1)} MB`);
    if (entries.some((e) => e.encrypted)) throw new Error("El .zip tiene contraseña: descomprimilo y volvé a comprimirlo sin contraseña.");
    if (files.length >= 0xffff || total + files.length * 200 >= 0xffffffff) {
      throw new Error(`El juego es demasiado grande para el formato actual (${files.length} archivos, ${(total / 1073741824).toFixed(2)} GB). Avisame.`);
    }

    const opfs = await navigator.storage.getDirectory();
    await removeEntry(opfs, "game", true); // formato viejo (carpeta con los archivos sueltos)
    const fh = await opfs.getFileHandle(archive, { create: true });
    handle = await fh.createSyncAccessHandle();
    handle.truncate(0);
    const writeAt = (buf, at) => {
      let w = 0;
      while (w < buf.length) w += handle.write(buf.subarray(w), { at: at + w });
    };

    const enc = new TextEncoder();
    const central = [];
    let off = 0;
    let done = 0;
    let lastPost = 0;
    let nonAscii = 0;
    const texts = {}; // Game.ini y mkxp.json (para el título)
    for (const e of files) {
      const rel = e.filename.slice(root.prefix.length);
      if (/[^\x20-\x7e]/.test(rel)) nonAscii++;
      const name = enc.encode(rel);
      const { time, date } = dosDateTime(e.lastModDate);
      const size = e.uncompressedSize;
      const hasCrc = typeof e.crc32 === "number" || typeof e.signature === "number";
      let crc = hasCrc ? (e.crc32 ?? e.signature) >>> 0 : 0;
      // Cabecera local (30 bytes + nombre). Método 0 (sin compresión), bit 11 = nombre en UTF-8.
      const hdr = new DataView(new ArrayBuffer(30));
      hdr.setUint32(0, 0x04034b50, true);
      hdr.setUint16(4, 10, true);
      hdr.setUint16(6, 0x0800, true);
      hdr.setUint16(8, 0, true);
      hdr.setUint16(10, time, true);
      hdr.setUint16(12, date, true);
      hdr.setUint32(14, crc, true);
      hdr.setUint32(18, size, true);
      hdr.setUint32(22, size, true);
      hdr.setUint16(26, name.length, true);
      hdr.setUint16(28, 0, true);
      writeAt(new Uint8Array(hdr.buffer), off);
      writeAt(name, off + 30);
      const dataStart = off + 30 + name.length;
      let pos = 0;
      let runCrc = 0;
      const writeChunk = (chunk) => {
        writeAt(chunk, dataStart + pos);
        if (!hasCrc) runCrc = crc32Update(runCrc, chunk);
        pos += chunk.length;
        done += chunk.length;
        const now = Date.now();
        if (now - lastPost > 250) {
          lastPost = now;
          post({ type: "progress", done, total, name: rel });
        }
      };
      try {
        if (size <= SMALL) {
          const data = await e.getData(new Uint8ArrayWriter());
          const low = rel.toLowerCase();
          if (low === root.file.toLowerCase() || low === "mkxp.json") texts[low] = new TextDecoder().decode(data);
          writeChunk(data);
        } else {
          await e.getData(new WritableStream({ write: writeChunk }));
        }
      } catch (err) {
        throw new Error(`Falló al copiar "${rel}": ${err?.message || err}`);
      }
      if (pos !== size) throw new Error(`Falló al copiar "${rel}": tamaño distinto (${pos} de ${size} bytes)`);
      if (!hasCrc) {
        crc = runCrc;
        const c = new DataView(new ArrayBuffer(4));
        c.setUint32(0, crc, true);
        writeAt(new Uint8Array(c.buffer), off + 14);
      }
      central.push({ name, crc, size, time, date, offset: off });
      off = dataStart + size;
    }

    // Directorio central + fin del directorio central
    const cdStart = off;
    for (const c of central) {
      const h = new DataView(new ArrayBuffer(46));
      h.setUint32(0, 0x02014b50, true);
      h.setUint16(4, 0x031e, true); // hecho por: UNIX, versión 3.0
      h.setUint16(6, 10, true);
      h.setUint16(8, 0x0800, true);
      h.setUint16(10, 0, true);
      h.setUint16(12, c.time, true);
      h.setUint16(14, c.date, true);
      h.setUint32(16, c.crc, true);
      h.setUint32(20, c.size, true);
      h.setUint32(24, c.size, true);
      h.setUint16(28, c.name.length, true);
      // extra, comentario, disco, atributos internos = 0
      h.setUint32(38, 0o100644 << 16, true); // atributos externos: archivo normal
      h.setUint32(42, c.offset, true);
      writeAt(new Uint8Array(h.buffer), off);
      writeAt(c.name, off + 46);
      off += 46 + c.name.length;
    }
    const eocd = new DataView(new ArrayBuffer(22));
    eocd.setUint32(0, 0x06054b50, true);
    eocd.setUint16(8, central.length, true);
    eocd.setUint16(10, central.length, true);
    eocd.setUint32(12, off - cdStart, true);
    eocd.setUint32(16, cdStart, true);
    writeAt(new Uint8Array(eocd.buffer), off);
    off += 22;
    handle.truncate(off);
    handle.flush();
    handle.close();
    handle = null;
    post({ type: "progress", done: total, total, name: "" });

    // Título del juego (mkxp.json → windowTitle; si no, Game.ini → Title=)
    const ini = texts["game.ini"] || "";
    const json = texts["mkxp.json"] || "";
    const title = json.match(/"windowTitle"\s*:\s*"([^"]*)"/)?.[1] || ini.match(/^\s*Title\s*=\s*(.+?)\s*$/im)?.[1] || "";
    const secs = (Date.now() - t0) / 1000;
    if (nonAscii) log(`Aviso: ${nonAscii} archivo(s) con letras no ASCII en el nombre (acentos, ñ)`);
    log(`Copiado en ${secs.toFixed(1)} s (${(total / 1048576 / secs).toFixed(1)} MB/s) → ${archive} (${(off / 1048576).toFixed(1)} MB, sin compresión)`);
    post({
      type: "done",
      info: {
        format: 2,
        archive,
        title: title || file.name.replace(/\.zip$/i, ""),
        entry: root.file,
        files: files.length,
        bytes: total,
        archiveBytes: off,
        zipName: file.name,
        installedAt: new Date().toISOString(),
        seconds: secs,
      },
    });
  } catch (e) {
    try {
      handle?.close();
    } catch {
      /* nada */
    }
    post({ type: "error", error: String(e?.message || e) });
  } finally {
    try {
      await reader?.close();
    } catch {
      /* nada */
    }
  }
};
