// Teclado de la compu. El motor web repartía las teclas distinto que Añil en PC (Z aceptaba, Enter y Escape no eran del juego y
// otras letras eran atajos de RetroArch), así que la página toma las teclas físicas y aprieta los botones que corresponden, igual
// que los de la pantalla. No le llega al motor ninguna tecla física directamente. Qué hace cada una: controls.js.

const NAMES = {
  ArrowUp: "↑",
  ArrowDown: "↓",
  ArrowLeft: "←",
  ArrowRight: "→",
  Space: "Espacio",
  Escape: "Esc",
  Enter: "Enter",
  Backspace: "Borrar",
  Tab: "Tab",
  CapsLock: "Bloq Mayús",
  ShiftLeft: "Shift izq.",
  ShiftRight: "Shift der.",
  AltLeft: "Alt izq.",
  AltRight: "Alt der.",
  Semicolon: "Ñ",
};
const SIGNS = { Enter: "Enter", Add: "+", Subtract: "−", Multiply: "×", Divide: "÷", Decimal: "." };
let layout = null; // lo que dice cada tecla en este teclado (solo algunos navegadores lo cuentan)
globalThis.navigator?.keyboard?.getLayoutMap?.().then((m) => (layout = m), () => {});

/** Cómo se llama una tecla para la gente */
export function keyName(code) {
  if (NAMES[code] && code !== "Semicolon") return NAMES[code];
  const pad = /^Numpad(.+)$/.exec(code)?.[1];
  if (pad) return `Num ${SIGNS[pad] || pad}`;
  return layout?.get(code)?.toUpperCase() || NAMES[code] || code.replace(/^(Key|Digit)/, "");
}

/** Mientras `busy()` (hay un cuadro de la página abierto) el teclado es de la página y no del juego; lo que ya estaba apretado
 *  se suelta igual. */
export function setupKeyboard({ actionOf, presser, busy = () => false, target = window }) {
  const held = new Set();
  const releaseAll = () => {
    presser.releaseAll((source) => held.has(source));
    held.clear();
  };

  target.addEventListener(
    "keydown",
    (e) => {
      e.stopImmediatePropagation();
      if (busy()) return;
      const action = actionOf(e.code);
      // Ctrl/Cmd + tecla es del navegador (copiar, recargar…)
      if (!action || e.ctrlKey || e.metaKey) return;
      e.preventDefault();
      if (e.repeat || held.has(e.code)) return;
      held.add(e.code);
      presser.down(e.code, action);
    },
    true,
  );
  target.addEventListener(
    "keyup",
    (e) => {
      e.stopImmediatePropagation();
      if (!held.delete(e.code)) return;
      e.preventDefault();
      presser.up(e.code);
    },
    true,
  );
  // Al cambiar de ventana no llega el «soltar»: sin esto el personaje seguiría caminando solo
  target.addEventListener("blur", releaseAll);
  target.document?.addEventListener("visibilitychange", releaseAll);
}
