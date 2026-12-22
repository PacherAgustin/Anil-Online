// Teclado de la compu: las mismas teclas que Pokémon Añil en PC (las que trae mkxp-z para juegos de RPG Maker XP;
// en Añil nadie las cambió). El motor web las repartía distinto (Z aceptaba, Enter y Escape no eran del juego y
// otras letras eran atajos de RetroArch), así que la página toma las teclas físicas y aprieta los botones que
// corresponden, igual que los de la pantalla. No le llega al motor ninguna tecla física directamente.
const KEYS = {
  ArrowUp: "up",
  ArrowDown: "down",
  ArrowLeft: "left",
  ArrowRight: "right",
  // USE: aceptar, hablar
  KeyC: "a",
  Enter: "a",
  NumpadEnter: "a",
  Space: "a",
  // BACK: cancelar y, en el mapa, abrir el menú (lo mismo que el botón «Menú»: marca + BACK)
  KeyX: "r2 b",
  Escape: "r2 b",
  Numpad0: "r2 b",
  // ACTION: mantenida, corre
  KeyZ: "x",
  ShiftLeft: "x",
  KeyA: "y",
  KeyS: "l3",
  KeyD: "r3",
  KeyW: "r",
  // Turbo de Añil
  KeyQ: "l",
  AltLeft: "start",
  AltRight: "start",
};

/** `press(botón)` y `release(botón)` llegan una vez por botón aunque haya dos teclas para lo mismo.
 *  Mientras `busy()` (hay un cuadro de la página abierto) el teclado es de la página y no del juego. */
export function setupKeyboard({ press, release, busy = () => false, target = window }) {
  const held = new Map(); // tecla → botones que apretó
  const count = new Map(); // botón → cuántas teclas lo aprietan

  const down = (code) => {
    const buttons = KEYS[code].split(" ");
    held.set(code, buttons);
    for (const b of buttons) {
      const n = (count.get(b) || 0) + 1;
      count.set(b, n);
      if (n === 1) press(b);
    }
  };
  const up = (code) => {
    const buttons = held.get(code);
    if (!buttons) return;
    held.delete(code);
    for (const b of [...buttons].reverse()) {
      const n = count.get(b) - 1;
      count.set(b, n);
      if (n === 0) release(b);
    }
  };
  const releaseAll = () => [...held.keys()].forEach(up);

  target.addEventListener(
    "keydown",
    (e) => {
      e.stopImmediatePropagation();
      if (busy()) return;
      // Ctrl/Cmd + tecla es del navegador (copiar, recargar…)
      if (!Object.hasOwn(KEYS, e.code) || e.ctrlKey || e.metaKey) return;
      e.preventDefault();
      if (!e.repeat && !held.has(e.code)) down(e.code);
    },
    true,
  );
  target.addEventListener(
    "keyup",
    (e) => {
      e.stopImmediatePropagation();
      if (!held.has(e.code)) return;
      e.preventDefault();
      up(e.code);
    },
    true,
  );
  // Al cambiar de ventana no llega el «soltar»: sin esto el personaje seguiría caminando solo
  target.addEventListener("blur", releaseAll);
  target.document?.addEventListener("visibilitychange", releaseAll);
}
