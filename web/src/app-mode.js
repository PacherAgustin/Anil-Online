// ¿La página está abierta como app de la pantalla de inicio (pantalla completa, sin las barras de Safari)?
// En el iPhone esa app tiene su propio almacenamiento, separado del de Safari.
export function isStandalone() {
  return (
    navigator.standalone === true ||
    !!globalThis.matchMedia?.("(display-mode: standalone)").matches ||
    !!globalThis.matchMedia?.("(display-mode: fullscreen)").matches
  );
}
