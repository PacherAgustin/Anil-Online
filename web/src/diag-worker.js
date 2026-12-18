// Pruebas que solo se pueden hacer dentro de un Worker:
// - WebGL2 en OffscreenCanvas (lo usa la variante threaded para dibujar desde un hilo)
// - OPFS con createSyncAccessHandle (lo usa WasmFS para leer el juego del disco)
self.onmessage = async () => {
  const out = {};
  try {
    const c = new OffscreenCanvas(16, 16);
    const gl = c.getContext("webgl2");
    out.offscreenWebgl2 = gl ? "OK" : "getContext('webgl2') devolvió null";
  } catch (e) {
    out.offscreenWebgl2 = "ERROR " + e;
  }
  try {
    const root = await navigator.storage.getDirectory();
    const dir = await root.getDirectoryHandle("anil-diag", { create: true });
    const fh = await dir.getFileHandle("sync.bin", { create: true });
    const h = await fh.createSyncAccessHandle();
    const data = new Uint8Array(1024 * 1024).fill(7);
    h.truncate(0);
    h.write(data, { at: 0 });
    h.flush();
    const back = new Uint8Array(16);
    h.read(back, { at: 1000 });
    const size = h.getSize();
    h.close();
    await dir.removeEntry("sync.bin");
    out.opfsSync = back[0] === 7 && size === data.length ? "OK (1 MB escrito y leído)" : "lectura incorrecta";
  } catch (e) {
    out.opfsSync = "ERROR " + e;
  }
  self.postMessage(out);
};
