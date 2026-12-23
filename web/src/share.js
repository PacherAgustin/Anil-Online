// Mandar un archivo con la hoja de compartir del teléfono (WhatsApp, «Guardar en Archivos», iCloud Drive…: Web Share API);
// si el navegador no puede compartir archivos, se descarga.

const pad = (n) => String(n).padStart(2, "0");

// 2026-12-18-2030 (hora local), para los nombres de los archivos
export const fileStamp = (d = new Date()) => `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}-${pad(d.getHours())}${pad(d.getMinutes())}`;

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
