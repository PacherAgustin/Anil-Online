// ¿La página está abierta como app de la pantalla de inicio (pantalla completa, sin las barras de Safari)?
// En el iPhone esa app tiene su propio almacenamiento, separado del de Safari.
export function isStandalone() {
  return (
    navigator.standalone === true ||
    !!globalThis.matchMedia?.("(display-mode: standalone)").matches ||
    !!globalThis.matchMedia?.("(display-mode: fullscreen)").matches
  );
}

// ¿iPhone, iPad o Safari? (navigator.standalone existe solo ahí.) En Android la app instalada desde Chrome comparte el
// almacenamiento con Chrome y no hay que mudar las partidas: cambian las instrucciones.
export const IS_APPLE = "standalone" in navigator || /iP(hone|ad|od)/.test(navigator.userAgent);
export const BROWSER = IS_APPLE ? "Safari" : "el navegador";
export const DEVICE = /iPhone/.test(navigator.userAgent) ? "tu iPhone" : /iPad/.test(navigator.userAgent) ? "tu iPad" : "este dispositivo";
