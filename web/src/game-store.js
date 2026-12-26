// El juego del usuario en el disco privado del navegador (OPFS), dentro de la carpeta online/ (ver online.js):
//   game.mkxpz       ← el juego en un solo archivo (zip sin compresión, lo que abre el motor)
//   anil-game.json   ← datos del juego instalado; solo existe si la copia terminó bien
// (Formato 1, viejo: carpeta game/ con los archivos sueltos → muy lento de indexar; se borra y se pide el .zip.)
// Las partidas están aparte (saves/), así que cambiar de juego no las borra.
import { ONLINE_DIR, onlineRoot } from "./online.js";

const MARKER = "anil-game.json";
const GAME_DIR = "game"; // formato viejo
const ARCHIVE = "game.mkxpz";

export async function getInstalledGame() {
  const root = await onlineRoot();
  try {
    const fh = await root.getFileHandle(MARKER);
    const info = JSON.parse(await (await fh.getFile()).text());
    if (info?.format !== 2 || !info.archive) {
      console.log("Juego instalado con el formato viejo (archivos sueltos): se borra y hay que elegir el .zip otra vez");
      await forgetGame();
      return null;
    }
    await root.getFileHandle(info.archive); // el archivo tiene que existir
    return info;
  } catch {
    return null;
  }
}

export async function installedFile(info) {
  return (await (await onlineRoot()).getFileHandle(info.archive)).getFile();
}

export async function forgetGame() {
  const root = await onlineRoot();
  for (const [name, opts] of [[MARKER, {}], [ARCHIVE, {}], [GAME_DIR, { recursive: true }]]) {
    try {
      await root.removeEntry(name, opts);
    } catch (e) {
      if (e.name !== "NotFoundError") console.warn(`No se pudo borrar ${name}:`, e);
    }
  }
}

// Descomprime el .zip en un Worker; onProgress({done,total,name}). Devuelve los datos del juego.
export async function installGame(file, onProgress) {
  const root = await onlineRoot();
  try {
    await root.removeEntry(MARKER);
  } catch {
    /* no había */
  }
  const w = new Worker(new URL("./unzip-worker.js", import.meta.url), { type: "module" });
  try {
    const info = await new Promise((resolve, reject) => {
      w.onmessage = ({ data: m }) => {
        if (m.type === "progress") onProgress?.(m);
        else if (m.type === "log") console.log("[zip] " + m.text);
        else if (m.type === "done") resolve(m.info);
        else if (m.type === "error") reject(new Error(m.error));
      };
      w.onerror = (e) => reject(new Error(e.message || "error en el worker de descompresión"));
      w.postMessage({ file, archive: ARCHIVE, dir: ONLINE_DIR });
    });
    const fh = await root.getFileHandle(MARKER, { create: true });
    const wr = await fh.createWritable().catch(() => null);
    const json = JSON.stringify(info, null, 1);
    if (wr) {
      await wr.write(json);
      await wr.close();
    } else {
      await writeViaWorker(json);
    }
    return info;
  } finally {
    w.terminate();
  }
}

// Safari viejo sin createWritable en el hilo principal: se escribe con el worker de OPFS.
async function writeViaWorker(text) {
  const w = new Worker(new URL("./opfs-write-worker.js", import.meta.url), { type: "module" });
  try {
    const res = await new Promise((resolve, reject) => {
      w.onmessage = (e) => resolve(e.data);
      w.onerror = (e) => reject(new Error(e.message || "error en el worker de OPFS"));
      w.postMessage({ path: `${ONLINE_DIR}/${MARKER}`, blob: new Blob([text]) });
    });
    if (!res.ok) throw new Error(res.error);
  } finally {
    w.terminate();
  }
}
