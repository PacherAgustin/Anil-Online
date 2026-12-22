// Pruebas que solo se pueden hacer dentro de un Worker:
// - WebGL en OffscreenCanvas (la variante threaded dibuja desde un hilo, como hace RetroArch:
//   el <canvas> de la página se "transfiere" al hilo con transferControlToOffscreen)
// - OPFS con createSyncAccessHandle (lo usa WasmFS para leer el juego del disco)
const ATTRS = { alpha: true, depth: true, stencil: true, antialias: false, powerPreference: "high-performance" };

function tryGl(canvas, type) {
  try {
    const gl = canvas.getContext(type, ATTRS);
    return gl ? "OK" : "null";
  } catch (e) {
    return "ERROR " + e;
  }
}

self.onmessage = async ({ data }) => {
  const out = {};
  out.offscreenWebgl2 = tryGl(new OffscreenCanvas(16, 16), "webgl2");
  out.offscreenWebgl1 = tryGl(new OffscreenCanvas(16, 16), "webgl");
  if (data?.c1) out.transferredWebgl1 = tryGl(data.c1, "webgl");
  if (data?.c2) out.transferredWebgl2 = tryGl(data.c2, "webgl2");
  try {
    const root = await navigator.storage.getDirectory();
    const dir = await root.getDirectoryHandle("online-anil-diag", { create: true }); // prefijo «online» (ver online.js)
    const fh = await dir.getFileHandle("sync.bin", { create: true });
    const h = await fh.createSyncAccessHandle();
    const bytes = new Uint8Array(1024 * 1024).fill(7);
    h.truncate(0);
    h.write(bytes, { at: 0 });
    h.flush();
    const back = new Uint8Array(16);
    h.read(back, { at: 1000 });
    const size = h.getSize();
    h.close();
    await dir.removeEntry("sync.bin");
    out.opfsSync = back[0] === 7 && size === bytes.length ? "OK (1 MB escrito y leído)" : "lectura incorrecta";
  } catch (e) {
    out.opfsSync = "ERROR " + e;
  }
  self.postMessage(out);
};
