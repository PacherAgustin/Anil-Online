// Escribe un Blob en OPFS usando createSyncAccessHandle (funciona en Safari ≥ 16.4,
// que no tiene createWritable en el hilo principal en versiones viejas).
// Mensaje: { path: "dir/sub/archivo", blob }  →  responde { ok, size } o { ok:false, error }
self.onmessage = async ({ data: { path, blob } }) => {
  let handle;
  try {
    const parts = path.split("/").filter(Boolean);
    let dir = await navigator.storage.getDirectory();
    for (const p of parts.slice(0, -1)) dir = await dir.getDirectoryHandle(p, { create: true });
    const fh = await dir.getFileHandle(parts.at(-1), { create: true });
    handle = await fh.createSyncAccessHandle();
    handle.truncate(0);
    const CHUNK = 4 * 1024 * 1024; // de a 4 MB, para no cargar todo en memoria
    for (let off = 0; off < blob.size; off += CHUNK) {
      const buf = new Uint8Array(await blob.slice(off, off + CHUNK).arrayBuffer());
      let written = 0;
      while (written < buf.length) written += handle.write(buf.subarray(written), { at: off + written });
    }
    handle.flush();
    const size = handle.getSize();
    handle.close();
    self.postMessage({ ok: true, size });
  } catch (e) {
    try { handle?.close(); } catch { /* nada */ }
    self.postMessage({ ok: false, error: String(e) });
  }
};
