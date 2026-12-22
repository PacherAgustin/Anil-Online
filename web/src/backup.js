// Respaldo de partidas: arma un .zip con la carpeta de partidas del disco privado del navegador (OPFS
// `saves/`) y lo comparte con la hoja de compartir de iOS (Web Share API) → «Guardar en Archivos» / iCloud Drive.
// Importar: lee un respaldo .zip y vuelve a escribir esos archivos en `saves/`.
//
// Detalle importante: mientras el motor corre, sus archivos abiertos quedan bloqueados para escribir (pero no
// para leer). Por eso importar con el juego andando deja el .zip en OPFS (`importar-pendiente.zip`), recarga
// la página y lo aplica antes de abrir el motor.
import { ZipWriter, ZipReader, BlobWriter, BlobReader, Uint8ArrayWriter } from "@zip.js/zip.js";
import { onlineKey, onlineRoot } from "./online.js";

const SAVES = "saves";
const PENDING = "importar-pendiente.zip";
const PREVIOUS = "respaldo-previo.zip"; // copia de las partidas de antes de la última importación
const MANIFEST = "anil-respaldo.json";
const LAST_KEY = onlineKey("anil-ultimo-respaldo");
const ZIP_OPTS = { useWebWorkers: false };

const pad = (n) => String(n).padStart(2, "0");

// anil-partida-2026-12-18-2030.zip (hora local)
export function backupName(d = new Date()) {
  return `anil-partida-${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}-${pad(d.getHours())}${pad(d.getMinutes())}.zip`;
}

// Las rutas (saves/…, importar-pendiente.zip…) son relativas a la carpeta online/ de OPFS (ver online.js).
async function opfsRoot() {
  return onlineRoot();
}

// Todos los archivos de `saves/` → [{ path: "saves/…", file: File }]
export async function listSaveFiles() {
  const out = [];
  let dir;
  try {
    dir = await (await opfsRoot()).getDirectoryHandle(SAVES);
  } catch {
    return out;
  }
  async function walk(d, prefix) {
    for await (const [name, h] of d.entries()) {
      if (h.kind === "directory") await walk(h, `${prefix}${name}/`);
      else out.push({ path: prefix + name, file: await h.getFile() });
    }
  }
  await walk(dir, SAVES + "/");
  return out.sort((a, b) => a.path.localeCompare(b.path));
}

// Arma el respaldo. Devuelve { file, count, bytes } (count = 0 si no hay partidas).
export async function buildBackup(gameTitle = "") {
  const saves = await listSaveFiles();
  const now = new Date();
  const name = backupName(now);
  const manifest = {
    app: "anil-web",
    version: 1,
    created: now.toISOString(),
    game: gameTitle,
    files: saves.map((s) => ({ path: s.path, size: s.file.size, modified: new Date(s.file.lastModified).toISOString() })),
  };
  const zw = new ZipWriter(new BlobWriter("application/zip"), ZIP_OPTS);
  await zw.add(MANIFEST, new BlobReader(new Blob([JSON.stringify(manifest, null, 1)])), { lastModDate: now });
  for (const s of saves) await zw.add(s.path, new BlobReader(s.file), { lastModDate: new Date(s.file.lastModified || now) });
  const blob = await zw.close();
  return { file: new File([blob], name, { type: "application/zip" }), count: saves.length, bytes: saves.reduce((t, s) => t + s.file.size, 0) };
}

// Hoja de compartir de iOS; si el navegador no puede compartir archivos, se descarga.
// Devuelve "share" | "download" | "cancel". Lanza NotAllowedError si se perdió el "toque" del usuario
// (Safari exige que share() se llame enseguida después del toque).
export async function shareOrDownload(file) {
  if (navigator.canShare?.({ files: [file] })) {
    try {
      await navigator.share({ files: [file], title: file.name });
      return "share";
    } catch (e) {
      if (e.name === "AbortError") return "cancel";
      throw e;
    }
  }
  const url = URL.createObjectURL(file);
  const a = Object.assign(document.createElement("a"), { href: url, download: file.name });
  document.body.append(a);
  a.click();
  a.remove();
  setTimeout(() => URL.revokeObjectURL(url), 60000);
  return "download";
}

export function rememberBackup(info) {
  try {
    localStorage.setItem(LAST_KEY, JSON.stringify({ at: new Date().toISOString(), ...info }));
  } catch {
    /* nada */
  }
}

export function lastBackup() {
  try {
    return JSON.parse(localStorage.getItem(LAST_KEY) || "null");
  } catch {
    return null;
  }
}

// Lee y valida un respaldo. Devuelve { manifest, entries: [{ path, data: Uint8Array }] }.
export async function readBackup(file) {
  let reader;
  try {
    reader = new ZipReader(new BlobReader(file), ZIP_OPTS);
    const all = await reader.getEntries();
    let manifest = null;
    const m = all.find((e) => e.filename === MANIFEST);
    if (m) {
      try {
        manifest = JSON.parse(new TextDecoder().decode(await m.getData(new Uint8ArrayWriter())));
      } catch {
        /* manifiesto ilegible: se usan igual los archivos de saves/ */
      }
    }
    const entries = [];
    for (const e of all) {
      if (e.directory || !e.filename.startsWith(SAVES + "/")) continue;
      if (e.filename.split("/").some((p) => p === ".." || p === "")) continue; // rutas raras: no
      entries.push({ path: e.filename, data: await e.getData(new Uint8ArrayWriter()) });
    }
    if (!entries.length) throw new Error("Ese .zip no es un respaldo de partidas de Añil Web (no tiene la carpeta «saves/»).");
    return { manifest, entries };
  } catch (e) {
    if (e.message?.includes("saves/")) throw e;
    throw new Error("No se pudo leer el respaldo: " + (e?.message || e));
  } finally {
    await reader?.close().catch(() => {});
  }
}

// Escribe los archivos del respaldo en OPFS. `write(path, blob)` = la función de escritura de la página
// (createSyncAccessHandle en un Worker). Antes guarda las partidas actuales en respaldo-previo.zip.
export async function applyBackup({ entries }, write) {
  try {
    const prev = await buildBackup("(antes de importar)");
    if (prev.count) await write(PREVIOUS, prev.file);
  } catch (e) {
    console.warn("No se pudo guardar la copia previa de las partidas:", e);
  }
  for (const { path, data } of entries) await write(path, new Blob([data]));
  return entries.length;
}

// Copia de las partidas de antes de la última importación (respaldo-previo.zip), o null si no hay.
export async function previousBackup() {
  try {
    const file = await (await (await opfsRoot()).getFileHandle(PREVIOUS)).getFile();
    return new File([await file.arrayBuffer()], PREVIOUS, { type: "application/zip" });
  } catch {
    return null;
  }
}

// --- Importación pendiente (cuando el motor ya estaba corriendo) ---
export async function savePendingImport(file, write) {
  await write(PENDING, file);
}

export async function takePendingImport() {
  const root = await opfsRoot();
  let file;
  try {
    file = await (await root.getFileHandle(PENDING)).getFile();
  } catch {
    return null;
  }
  const copy = new File([await file.arrayBuffer()], PENDING, { type: "application/zip" });
  await root.removeEntry(PENDING).catch(() => {});
  return copy;
}
