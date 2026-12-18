// El juego del usuario en el disco privado del navegador (OPFS):
//   game/            ← archivos del juego, descomprimidos del .zip (lo que monta el motor)
//   anil-game.json   ← datos del juego instalado; solo existe si la descompresión terminó bien
// Las partidas están aparte (saves/), así que cambiar de juego no las borra.
const MARKER = "anil-game.json";
const GAME_DIR = "game";

export async function getInstalledGame() {
  const root = await navigator.storage.getDirectory();
  try {
    const fh = await root.getFileHandle(MARKER);
    const info = JSON.parse(await (await fh.getFile()).text());
    await root.getDirectoryHandle(GAME_DIR); // la carpeta tiene que existir
    return info?.entry ? info : null;
  } catch {
    return null;
  }
}

export async function forgetGame() {
  const root = await navigator.storage.getDirectory();
  for (const [name, opts] of [[MARKER, {}], [GAME_DIR, { recursive: true }]]) {
    try {
      await root.removeEntry(name, opts);
    } catch (e) {
      if (e.name !== "NotFoundError") console.warn(`No se pudo borrar ${name}:`, e);
    }
  }
}

// Descomprime el .zip en un Worker; onProgress({done,total,name}). Devuelve los datos del juego.
export async function installGame(file, onProgress) {
  const root = await navigator.storage.getDirectory();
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
      w.postMessage({ file, dir: GAME_DIR });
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
      w.postMessage({ path: MARKER, blob: new Blob([text]) });
    });
    if (!res.ok) throw new Error(res.error);
  } finally {
    w.terminate();
  }
}
