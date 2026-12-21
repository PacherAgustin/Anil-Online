// Sonido al volver de otra app (iPhone).
//
// Al salir a otra app, Safari pausa el sonido de la página (el AudioContext queda «suspended» o «interrupted») y
// el motor, al volver, pide reanudarlo fuera de un toque, cosa que Safari puede rechazar: el juego seguía andando
// pero mudo hasta recargar. Acá se anotan los AudioContext que crea el motor y, mientras la página está a la vista,
// se reanudan los que no estén sonando: al volver a la página y, si Safari no lo deja, en el próximo toque o tecla
// (que sí cuenta como gesto del usuario). No cambia nada más: el sonido es el mismo y el motor no se entera de otra
// cosa que de que su AudioContext vuelve a estar «running».
//
// Otra falla conocida de Safari al volver: el AudioContext dice «running» pero su reloj no avanza (no suena nada).
// Al volver a la página se mira si el reloj avanza; si no, en el próximo toque se lo pausa y se lo reanuda (dentro
// del toque, que es cuando Safari lo permite).
const contexts = new Set();
const frozen = new Set(); // dicen «running» pero el reloj no avanza
let installed = false;
let pending = null;

function visible() {
  return document.visibilityState !== "hidden";
}

function stalled() {
  for (const ctx of contexts) {
    if (ctx.state === "closed") {
      contexts.delete(ctx);
      frozen.delete(ctx);
    } else if (ctx.state !== "running" || frozen.has(ctx)) return true;
  }
  return false;
}

// Al volver a la página: ¿el reloj de los que dicen «running» avanza?
function checkClocks() {
  for (const ctx of contexts) {
    if (ctx.state !== "running" || frozen.has(ctx)) continue;
    const t0 = ctx.currentTime;
    setTimeout(() => {
      if (visible() && ctx.state === "running" && ctx.currentTime === t0 && !frozen.has(ctx)) {
        frozen.add(ctx);
        console.log("Sonido: dice «running» pero no avanza; se reinicia al tocar");
      }
    }, 700);
  }
}

export function resumeAudio(why, gesture = false) {
  if (!visible() || !stalled()) return;
  for (const ctx of contexts) {
    if (ctx.state === "closed") continue;
    if (ctx.state === "running") {
      if (!gesture || !frozen.has(ctx)) continue;
      // Pausar y reanudar en el mismo toque: las dos llamadas se hacen ahora, dentro del gesto
      frozen.delete(ctx);
      const t0 = ctx.currentTime;
      ctx.suspend().catch(() => {});
      ctx.resume().then(
        () => console.log(`Sonido: reiniciado (${why}; el reloj estaba parado en ${t0.toFixed(2)} s)`),
        (e) => {
          frozen.add(ctx);
          console.log(`Sonido: Safari no dejó reiniciarlo (${why}): ${e?.message || e}; se reintenta al tocar`);
        },
      );
      continue;
    }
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
  const back = (why) => {
    resumeAudio(why);
    checkClocks();
  };
  document.addEventListener("visibilitychange", () => visible() && setTimeout(() => back("al volver a la página"), 0));
  addEventListener("pageshow", () => back("al mostrar la página"));
  addEventListener("focus", () => resumeAudio("al volver el foco"));
  for (const ev of ["touchend", "pointerup", "click", "keydown", "touchstart", "pointerdown"]) {
    addEventListener(ev, () => resumeAudio("al tocar", true), { capture: true, passive: true });
  }
}

// Para la prueba automática
export function audioContexts() {
  return [...contexts];
}

export function frozenAudio() {
  return frozen.size;
}
