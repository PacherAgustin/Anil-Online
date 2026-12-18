// Descomprime el .zip del juego directo al disco privado del navegador (OPFS), sin cargarlo entero en memoria:
// zip.js lee el archivo por partes (Blob.slice) y cada archivo se escribe con createSyncAccessHandle.
// Mensaje de entrada: { file: File, dir: "game" }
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

// La carpeta raíz del juego: la menos profunda que tenga Game.ini (o mkxp.json si no hay Game.ini).
function findRoot(names) {
  const pick = (re) => {
    let best = null;
    for (const n of names) {
      if (!re.test(n) || SKIP(n)) continue;
      const depth = n.split("/").length;
      if (!best || depth < best.depth) best = { depth, prefix: n.slice(0, n.lastIndexOf("/") + 1), file: n.split("/").pop() };
    }
    return best;
  };
  return pick(/(^|\/)game\.ini$/i) || pick(/(^|\/)mkxp\.json$/i);
}

async function removeDir(root, name) {
  try {
    await root.removeEntry(name, { recursive: true });
  } catch (e) {
    if (e.name !== "NotFoundError") throw e;
  }
}

self.onmessage = async ({ data: { file, dir = "game" } }) => {
  const t0 = Date.now();
  let reader;
  try {
    log(`Archivo: ${file.name} (${(file.size / 1048576).toFixed(1)} MB)`);
    reader = new ZipReader(new WindowedBlobReader(file));
    const entries = await reader.getEntries();
    const root = findRoot(entries.map((e) => e.filename));
    if (!root) throw new Error("El .zip no tiene Game.ini ni mkxp.json: no parece un juego de RPG Maker / Essentials.");
    log(`Raíz del juego: "${root.prefix || "(raíz del zip)"}" · ${entries.length} entradas en el zip`);

    const files = entries.filter((e) => !e.directory && e.filename.startsWith(root.prefix) && !SKIP(e.filename));
    const total = files.reduce((s, e) => s + e.uncompressedSize, 0);
    log(`A extraer: ${files.length} archivos, ${(total / 1048576).toFixed(1)} MB`);
    if (entries.some((e) => e.encrypted)) throw new Error("El .zip tiene contraseña: descomprimilo y volvé a comprimirlo sin contraseña.");

    const opfs = await navigator.storage.getDirectory();
    await removeDir(opfs, dir); // juego anterior (las partidas están en otra carpeta y no se tocan)
    const gameDir = await opfs.getDirectoryHandle(dir, { create: true });
    const dirCache = new Map([["", gameDir]]);
    const getDir = async (path) => {
      if (dirCache.has(path)) return dirCache.get(path);
      const i = path.lastIndexOf("/");
      const parent = await getDir(i < 0 ? "" : path.slice(0, i));
      const h = await parent.getDirectoryHandle(path.slice(i + 1), { create: true });
      dirCache.set(path, h);
      return h;
    };

    let done = 0;
    let lastPost = 0;
    let nonAscii = 0;
    for (const e of files) {
      const rel = e.filename.slice(root.prefix.length);
      if (/[^\x20-\x7e]/.test(rel)) nonAscii++;
      const i = rel.lastIndexOf("/");
      const d = await getDir(i < 0 ? "" : rel.slice(0, i));
      const fh = await d.getFileHandle(rel.slice(i + 1), { create: true });
      const handle = await fh.createSyncAccessHandle();
      try {
        handle.truncate(0);
        let pos = 0;
        const writeChunk = (chunk) => {
          let w = 0;
          while (w < chunk.length) w += handle.write(chunk.subarray(w), { at: pos + w });
          pos += chunk.length;
          done += chunk.length;
          const now = Date.now();
          if (now - lastPost > 250) {
            lastPost = now;
            post({ type: "progress", done, total, name: rel });
          }
        };
        if (e.uncompressedSize <= SMALL) {
          // Archivos chicos (la mayoría): de una sola vez, es bastante más rápido que con streams
          writeChunk(await e.getData(new Uint8ArrayWriter()));
        } else {
          await e.getData(new WritableStream({ write: writeChunk }));
        }
        handle.flush();
        if (pos !== e.uncompressedSize) throw new Error(`tamaño distinto (${pos} de ${e.uncompressedSize} bytes)`);
      } catch (err) {
        throw new Error(`Falló al extraer "${rel}": ${err?.message || err}`);
      } finally {
        handle.close();
      }
    }
    post({ type: "progress", done: total, total, name: "" });

    // Título del juego (Game.ini → Title=, o mkxp.json → windowTitle)
    let title = "";
    try {
      const fh = await gameDir.getFileHandle(root.file);
      const text = await (await fh.getFile()).text();
      title = (root.file.toLowerCase() === "game.ini" ? text.match(/^\s*Title\s*=\s*(.+?)\s*$/im) : text.match(/"windowTitle"\s*:\s*"([^"]*)"/))?.[1] || "";
    } catch {
      /* sin título */
    }
    if (root.file.toLowerCase() === "game.ini") {
      try {
        const fh = await gameDir.getFileHandle("mkxp.json");
        const text = await (await fh.getFile()).text();
        title = text.match(/"windowTitle"\s*:\s*"([^"]*)"/)?.[1] || title;
      } catch {
        /* sin mkxp.json */
      }
    }
    const secs = (Date.now() - t0) / 1000;
    if (nonAscii) log(`Aviso: ${nonAscii} archivo(s) con letras no ASCII en el nombre (acentos, ñ)`);
    log(`Extraído en ${secs.toFixed(1)} s (${(total / 1048576 / secs).toFixed(1)} MB/s)`);
    post({
      type: "done",
      info: { title: title || file.name.replace(/\.zip$/i, ""), entry: root.file, files: files.length, bytes: total, zipName: file.name, installedAt: new Date().toISOString(), seconds: secs },
    });
  } catch (e) {
    post({ type: "error", error: String(e?.message || e) });
  } finally {
    try {
      await reader?.close();
    } catch {
      /* nada */
    }
  }
};
