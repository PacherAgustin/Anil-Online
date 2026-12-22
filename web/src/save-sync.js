import { onlineKey } from "./online.js";

// Partidas persistentes cuando el motor NO usa OPFS (variante unthreaded, o threaded con ?opfs=0):
// el motor escribe en su disco en memoria; acá copiamos esa carpeta a IndexedDB cada 2 s
// (y al salir de la página), y al arrancar la restauramos antes de iniciar el juego.
const DB_NAME = onlineKey("anil-partidas"); // base aparte de la del original y la del laboratorio (ver online.js)
const STORE = "archivos";

function openDb() {
  return new Promise((resolve, reject) => {
    const req = indexedDB.open(DB_NAME, 1);
    req.onupgradeneeded = () => req.result.createObjectStore(STORE);
    req.onsuccess = () => resolve(req.result);
    req.onerror = () => reject(req.error);
  });
}

function done(tx) {
  return new Promise((resolve, reject) => {
    tx.oncomplete = () => resolve();
    tx.onerror = tx.onabort = () => reject(tx.error);
  });
}

function walk(fs, dir, out) {
  for (const name of fs.readdir(dir)) {
    if (name === "." || name === "..") continue;
    const p = dir + "/" + name;
    const st = fs.stat(p);
    if ((st.mode & 0o170000) === 0o040000) walk(fs, p, out); // directorio (WasmFS no tiene FS.isDir)
    else out.set(p, `${st.size}:${+st.mtime}`);
  }
  return out;
}

// Copia a `fs` los archivos guardados bajo `dir`. Devuelve cuántos restauró.
export async function restoreSaves(fs, dir) {
  const db = await openDb();
  const tx = db.transaction(STORE, "readonly");
  const store = tx.objectStore(STORE);
  const [keys, values] = await Promise.all(
    [store.getAllKeys(), store.getAll()].map((r) => new Promise((res, rej) => ((r.onsuccess = () => res(r.result)), (r.onerror = () => rej(r.error))))),
  );
  db.close();
  let n = 0;
  keys.forEach((key, i) => {
    if (!String(key).startsWith(dir + "/")) return;
    fs.mkdirTree(String(key).slice(0, String(key).lastIndexOf("/")));
    fs.writeFile(key, values[i]);
    n++;
  });
  return n;
}

export function startSaveSync(fs, dir) {
  let snapshot = walk(fs, dir, new Map());
  let running = false;
  const sync = async (why) => {
    if (running) return;
    running = true;
    try {
      const cur = walk(fs, dir, new Map());
      const changed = [...cur].filter(([p, sig]) => snapshot.get(p) !== sig).map(([p]) => p);
      const deleted = [...snapshot.keys()].filter((p) => !cur.has(p));
      if (!changed.length && !deleted.length) return;
      const db = await openDb();
      const tx = db.transaction(STORE, "readwrite");
      const store = tx.objectStore(STORE);
      for (const p of changed) store.put(fs.readFile(p), p);
      for (const p of deleted) store.delete(p);
      await done(tx);
      db.close();
      snapshot = cur;
      console.log(`Partidas guardadas en IndexedDB (${why}): ${changed.map((p) => p.split("/").pop()).join(", ") || "-"}${deleted.length ? " · borradas: " + deleted.length : ""}`);
    } catch (e) {
      console.warn("No se pudieron guardar las partidas en IndexedDB:", e);
    } finally {
      running = false;
    }
  };
  setInterval(() => sync("automático"), 2000);
  document.addEventListener("visibilitychange", () => document.visibilityState === "hidden" && sync("al salir"));
  addEventListener("pagehide", () => sync("al cerrar"));
  return sync;
}
