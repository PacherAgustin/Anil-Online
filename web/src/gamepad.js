// Mando (Xbox, PlayStation, Switch…): lo lee la página y aprieta los botones del juego, igual que el teclado, para que cada uno
// pueda elegir qué hace cada botón (controls.js). El motor no se entera de que hay un mando.

const XBOX = ["A", "B", "X", "Y", "LB", "RB", "LT", "RT", "View", "Menú ☰", "Clic palanca izq.", "Clic palanca der.", "↑", "↓", "←", "→", "Guía"];
const PLAYSTATION = ["✕", "○", "□", "△", "L1", "R1", "L2", "R2", "Share", "Options", "L3", "R3", "↑", "↓", "←", "→", "PS"];
const NINTENDO = ["B", "A", "Y", "X", "L", "R", "ZL", "ZR", "−", "+", "Clic palanca izq.", "Clic palanca der.", "↑", "↓", "←", "→", "Home"];
const SIDES = ["←", "→", "↑", "↓"];
const ON = 0.5; // cuánto hay que mover una palanca
const OFF = 0.35; // y hasta dónde tiene que volver
const HAT = 9; // en los mandos que el navegador no conoce, la cruceta suele venir en este eje: ↑ = -1, y sigue dando la vuelta
const AROUND = [["a1-"], ["a1-", "a0+"], ["a0+"], ["a0+", "a1+"], ["a1+"], ["a1+", "a0-"], ["a0-"], ["a0-", "a1-"]];

let names = XBOX;
const getPads = navigator.getGamepads?.bind(navigator);

/** Cómo se llama un botón del mando para la gente */
export function padName(source) {
  const [, kind, n, side] = /^([ab])(\d+)([+-]?)$/.exec(source) || [];
  if (kind === "b") return names[n] || `Botón ${Number(n) + 1}`;
  if (n > 3) return `Eje ${n}${side}`;
  return `Palanca ${n < 2 ? "" : "der. "}${SIDES[(n % 2) * 2 + (side === "+")]}`;
}

/** Lo que está apretado en un mando (`was`: lo que ya lo estaba) */
export function pressedOn(pad, was = new Set()) {
  const now = new Set();
  pad.buttons.forEach((b, i) => (b.pressed || b.value > ON) && now.add(`b${i}`));
  pad.axes.forEach((v, i) => {
    if (i === HAT && pad.mapping !== "standard") {
      if (v >= -1.01 && v <= 1.01) AROUND[Math.round((v + 1) * 3.5)]?.forEach((s) => now.add(s));
      return;
    }
    const other = Math.abs(pad.axes[i ^ 1] || 0);
    for (const [side, n] of [["-", -v], ["+", v]]) {
      const s = `a${i}${side}`;
      // De cada palanca, un solo lado a la vez: el que más se mueve
      if (was.has(s) ? n > OFF && n * 1.3 > other : n > ON && n > other) now.add(s);
    }
  });
  return now;
}

/** `actionOf(botón)`: qué hace. `taken(botón)`: ¿se lo estaba eligiendo en el cuadro de los controles? */
export function setupGamepad({ actionOf, taken, presser, busy, log }) {
  let was = new Set();
  let running = false;

  if (!getPads) return;
  // Al motor se le dice que este navegador no maneja mandos. Si no, frena en cada cuadro a esperar que la página le conteste cómo están
  Object.defineProperty(navigator, "getGamepads", { configurable: true, writable: true, value: undefined });
  const pads = () => [...getPads()].filter((p) => p?.connected);
  const sample = () => {
    const list = pads();
    const now = new Set(document.hidden ? [] : list.flatMap((p) => [...pressedOn(p, was)]));
    for (const s of was) if (!now.has(s)) presser()?.up("mando " + s);
    for (const s of now) {
      if (was.has(s) || taken(s) || busy()) continue;
      const action = actionOf(s);
      if (action) presser()?.down("mando " + s, action);
    }
    was = now;
    running = list.length > 0;
  };
  const loop = () => {
    sample();
    if (running) requestAnimationFrame(loop);
  };
  // (se anota antes que el motor, así a él no le llega)
  addEventListener(
    "gamepadconnected",
    (e) => {
      e.stopImmediatePropagation();
      const { id, mapping } = e.gamepad;
      names = /sony|playstation|dualshock|dualsense|054c/i.test(id) ? PLAYSTATION : /nintendo|switch|joy-con|057e/i.test(id) ? NINTENDO : XBOX;
      log(`mando conectado: ${id}${mapping ? "" : " (el navegador no lo conoce: puede hacer falta elegir los botones)"}`);
      if (running) return;
      running = true;
      requestAnimationFrame(loop);
    },
    true,
  );
  // (con la página tapada no hay cuadros: lo que estaba apretado se suelta ya)
  document.addEventListener("visibilitychange", () => document.hidden && running && sample());
}
