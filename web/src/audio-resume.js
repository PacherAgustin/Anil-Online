// Sonido al volver de otra app (iPhone).
//
// Al salir a otra app, Safari pausa el sonido de la página (el AudioContext queda «suspended» o «interrupted») y
// el motor, al volver, pide reanudarlo fuera de un toque, cosa que Safari puede rechazar: el juego seguía andando
// pero mudo hasta recargar. Acá se anotan los AudioContext que crea el motor y, mientras la página está a la vista,
// se reanudan los que no estén sonando: al volver a la página y, si Safari no lo deja, en el próximo toque o tecla
// (que sí cuenta como gesto del usuario). No cambia nada más: el sonido es el mismo y el motor no se entera de otra
// cosa que de que su AudioContext vuelve a estar «running».
const contexts = new Set();
let installed = false;
let pending = null;

function visible() {
  return document.visibilityState !== "hidden";
}

function stalled() {
  for (const ctx of contexts) {
    if (ctx.state === "closed") contexts.delete(ctx);
    else if (ctx.state !== "running") return true;
  }
  return false;
}

export function resumeAudio(why) {
  if (!visible() || !stalled()) return;
  for (const ctx of contexts) {
    if (ctx.state === "running" || ctx.state === "closed") continue;
    const before = ctx.state;
    ctx.resume().then(
      () => {
        if (ctx.state === "running") console.log(`Sonido: reanudado (${why}; estaba «${before}»)`);
      },
      (e) => {
        if (pending !== why) console.log(`Sonido: Safari no dejó reanudarlo (${why}): ${e?.message || e}; se reintenta al tocar`);
        pending = why;
      },
    );
  }
}

function watch(ctx) {
  contexts.add(ctx);
  ctx.addEventListener("statechange", () => {
    if (ctx.state !== "running" && ctx.state !== "closed") {
      console.log(`Sonido: el navegador lo dejó en «${ctx.state}»${visible() ? "" : " (página oculta)"}`);
    }
  });
}

export function installAudioResume() {
  if (installed) return;
  installed = true;
  for (const name of ["AudioContext", "webkitAudioContext"]) {
    const Orig = window[name];
    if (typeof Orig !== "function") continue;
    const Watched = class extends Orig {
      constructor(...args) {
        super(...args);
        watch(this);
      }
    };
    Object.defineProperty(Watched, "name", { value: Orig.name });
    window[name] = Watched;
  }
  document.addEventListener("visibilitychange", () => visible() && setTimeout(() => resumeAudio("al volver a la página"), 0));
  addEventListener("pageshow", () => resumeAudio("al mostrar la página"));
  addEventListener("focus", () => resumeAudio("al volver el foco"));
  for (const ev of ["touchend", "pointerup", "click", "keydown", "touchstart", "pointerdown"]) {
    addEventListener(ev, () => resumeAudio("al tocar"), { capture: true, passive: true });
  }
}

// Para la prueba automática
export function audioContexts() {
  return [...contexts];
}
