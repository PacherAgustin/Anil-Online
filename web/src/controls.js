// AÑIL ONLINE: qué hace cada tecla y cada botón del mando, y «Emulador → 🎮 Controles» (pedido del usuario): cambiar las teclas,
// cambiar los botones del mando, el tamaño de los botones de la pantalla, y esconderlos o mostrarlos. Queda guardado en este
// navegador.
import { onlineKey } from "./online.js";
import { keyName } from "./keyboard.js";
import { padName } from "./gamepad.js";
import { seeThrough } from "./pad-art.js";
import { setText } from "./ui.js";

const $ = (id) => document.getElementById(id);

// Acción → nombre y botones del motor (input_player1_* en play.js). Varios: se aprietan en ese orden y se sueltan al revés.
const ACTIONS = {
  up: ["Arriba", "up"],
  down: ["Abajo", "down"],
  left: ["Izquierda", "left"],
  right: ["Derecha", "right"],
  ok: ["Aceptar, hablar", "a"],
  menu: ["Cancelar, abrir el menú", "r2 b"],
  back: ["Cancelar, correr (mantenido)", "b"],
  run: ["Correr (mantenido), megaevolucionar", "x"],
  turbo: ["Turbo", "l"],
  // (las teclas que usa Añil, las mismas que hay en la pantalla)
  a: ["Tecla A: Vial, info en combate", "y"],
  s: ["Tecla S: Volar, Poké Ball en combate", "l3"],
  d: ["Tecla D: Radar, objetos clave", "r3"],
  w: ["Tecla W: repelente", "r"],
  // (y lo que hace la página, sin pasar por el juego)
  chat: ["Abrir el chat", ""],
  emote: ["Gestos", ""],
  watch: ["Mirar el combate de tu amigo", ""],
};

// Las teclas de siempre: las de Pokémon Añil en PC (las que trae mkxp-z para juegos de RPG Maker XP; en Añil nadie las cambió)
const KEYS = {
  ArrowUp: "up",
  ArrowDown: "down",
  ArrowLeft: "left",
  ArrowRight: "right",
  KeyC: "ok",
  Enter: "ok",
  Space: "ok",
  NumpadEnter: "ok",
  KeyX: "menu",
  Escape: "menu",
  Numpad0: "menu",
  KeyZ: "run",
  ShiftLeft: "run",
  KeyQ: "turbo",
  AltLeft: "turbo",
  AltRight: "turbo",
  KeyA: "a",
  KeyS: "s",
  KeyD: "d",
  KeyW: "w",
  KeyT: "chat", // (estas tres no son de Añil)
  KeyG: "emote",
  KeyV: "watch",
};

// Los botones del mando: b<número> o a<eje><lado>, numerados como en https://w3c.github.io/gamepad/#remapping. Son los que ya
// repartía el motor, más «Menú» en Start y en el gatillo (antes había que apretar dos a la vez) y la palanca para moverse.
const PAD = {
  b12: "up",
  "a1-": "up",
  b13: "down",
  "a1+": "down",
  b14: "left",
  "a0-": "left",
  b15: "right",
  "a0+": "right",
  b1: "ok",
  b9: "menu",
  b7: "menu",
  b0: "back",
  b3: "run",
  b4: "turbo",
  b2: "a",
  b10: "s",
  b11: "d",
  b5: "w",
  b8: "emote",
};
// Lo que se agregó después: a quien ya había cambiado los controles también le hace falta
const ADDED = ["emote"];

const KINDS = {
  keys: {
    title: "⌨️ Teclado",
    store: onlineKey("teclas"),
    first: KEYS,
    name: keyName,
    hint: "Tocá una tecla para cambiarla, o ＋ para agregar otra.",
    press: "Apretá la tecla nueva.",
  },
  pad: {
    title: "🎮 Mando",
    store: onlineKey("mando"),
    first: PAD,
    name: padName,
    hint: "Tocá un botón para cambiarlo, o ＋ para agregar otro.",
    press: "Apretá el botón nuevo en el mando.",
  },
};
const SIZES = { dpad: "Cruceta", actions: "Botones A, B, Menú y ⏩", keys: "Teclas W A S D" };
const SIZE_KEY = onlineKey("tamanos");
const HIDE_KEY = onlineKey("teclado"); // «1»: los botones de la pantalla, escondidos

function load(key) {
  try {
    const v = JSON.parse(localStorage.getItem(key));
    return v && typeof v === "object" ? v : null;
  } catch {
    return null;
  }
}
function save(key, value) {
  try {
    value ? localStorage.setItem(key, value) : localStorage.removeItem(key);
  } catch {
    /* sin localStorage: vale hasta cerrar la página */
  }
}

const added = (first) => Object.fromEntries(Object.entries(first).filter(([, action]) => ADDED.includes(action)));

// Lo que hace cada tecla (o botón del mando) ahora
const maps = {};
for (const [kind, { store, first }] of Object.entries(KINDS)) {
  const saved = load(store);
  const mine = Object.entries({ ...(saved && added(first)), ...saved }).filter(([, action]) => Object.hasOwn(ACTIONS, action));
  maps[kind] = mine.length ? Object.fromEntries(mine) : { ...first };
}
export const actionOf = (kind, source) => (Object.hasOwn(maps[kind], source) ? maps[kind][source] : null);

/** Aprieta los botones de cada acción. `press` y `release` llegan una vez por botón aunque lo aprieten a la vez dos teclas, o
 *  una tecla y el mando. `page`: las acciones que no son botones del juego. `use(acción)`: ¿la usó la página para otra cosa? */
export function makePresser({ press, release, page, use }) {
  const held = new Map(); // tecla o botón → botones del motor que apretó
  const count = new Map(); // botón del motor → cuántos lo aprietan
  const up = (source) => {
    const buttons = held.get(source);
    if (!buttons) return false;
    held.delete(source);
    for (const b of [...buttons].reverse()) {
      const n = count.get(b) - 1;
      count.set(b, n);
      if (n === 0) release(b);
    }
    return true;
  };
  return {
    down(source, action) {
      if (held.has(source) || use(action)) return;
      if (Object.hasOwn(page, action)) return page[action]();
      const buttons = ACTIONS[action][1].split(" ");
      held.set(source, buttons);
      for (const b of buttons) {
        const n = (count.get(b) || 0) + 1;
        count.set(b, n);
        if (n === 1) press(b);
      }
    },
    up,
    releaseAll: (which = () => true) => [...held.keys()].filter(which).forEach(up),
  };
}

// --- El cuadro «Controles» ---

let waiting = null; // { kind, action, old }: se espera la tecla (o el botón) que va a hacer `action`, en lugar de `old`
/** Una tecla o un botón apretado: ¿era para esto? */
export function taken(kind, source) {
  if (waiting?.kind !== kind) return false;
  const { action, old } = waiting;
  const owner = actionOf(kind, source);
  // En el mismo lugar que la que reemplaza. Si la nueva era de otra acción, se cambian entre ellas.
  const next = Object.entries(maps[kind]).map(([s, a]) => (s === old ? [source, action] : s === source ? [old, owner] : [s, a]));
  if (!old) next.push([source, action]);
  change(kind, Object.fromEntries(next.filter(([s]) => s)));
  return true;
}

function change(kind, map) {
  maps[kind] = map || { ...KINDS[kind].first };
  // (lo que se le quitó a esas teclas queda anotado, para no volver a ponérselo)
  const free = Object.keys(added(KINDS[kind].first)).map((s) => [s, ""]);
  save(KINDS[kind].store, map && JSON.stringify({ ...Object.fromEntries(free), ...map }));
  console.log(`Controles (${kind}): ${map ? JSON.stringify(map) : "los de siempre"}`);
  waiting = null;
  drawList(kind);
}

function wait(w) {
  const { kind } = waiting || w || {};
  waiting = w;
  if (kind) drawList(kind);
}

function button(text, onclick, cls = "") {
  const b = document.createElement("button");
  b.type = "button";
  b.textContent = text;
  b.className = cls;
  b.onclick = onclick;
  return b;
}

function drawList(kind) {
  const { press, name, hint, first } = KINDS[kind];
  const usual = new Set(Object.values(first));
  $("ctrlhint").textContent = hint;
  $("ctrllist").replaceChildren(
    ...Object.entries(ACTIONS).map(([action, [title]]) => {
      const row = document.createElement("div");
      row.className = "ctrlrow";
      const label = document.createElement("span");
      label.textContent = title;
      const chips = document.createElement("span");
      chips.className = "ctrlchips";
      const here = waiting?.action === action;
      const mine = Object.keys(maps[kind]).filter((s) => maps[kind][s] === action);
      for (const s of mine) {
        const now = here && waiting.old === s;
        chips.append(button(now ? "…" : name(s), () => wait(now ? null : { kind, action, old: s }), now ? "now" : ""));
      }
      if (here && !waiting.old) chips.append(button("…", () => wait(null), "now"));
      else chips.append(button("＋", () => wait({ kind, action, old: "" }), "more"));
      row.classList.toggle("none", !mine.length && usual.has(action));
      row.append(label, chips);
      if (!here) return row;
      const ask = document.createElement("div");
      ask.className = "ctrlask";
      ask.append(press);
      if (waiting.old) {
        const { old } = waiting;
        ask.append(button(`Quitar ${name(old)}`, () => change(kind, Object.fromEntries(Object.entries(maps[kind]).filter(([s]) => s !== old)))));
      }
      ask.append(button("Cancelar", () => wait(null)));
      row.append(ask);
      return row;
    }),
  );
  $("ctrllist").querySelector(".ctrlask")?.scrollIntoView({ block: "nearest" });
}

// El tamaño se guarda aparte para el teléfono parado y acostado: no entra lo mismo
const upright = matchMedia("(orientation: portrait)");
const sizes = load(SIZE_KEY) || {};
const sizesNow = () => (sizes[upright.matches ? "parado" : "acostado"] ??= {});
const sizeOf = (k) => Math.min(150, Math.max(60, Number(sizesNow()[k]) || 100));
function applySizes() {
  for (const k of Object.keys(SIZES)) $("pad").style.setProperty(`--${k}`, sizeOf(k) / 100);
  seeThrough();
}
// ¿Lo que se está agrandando tapa a los otros botones? (con el teléfono parado no entra todo grande)
function clashes(k) {
  const boxes = (id) => (id === "dpad" ? [$(id)] : [...$(id).children]).map((e) => e.getBoundingClientRect());
  const others = Object.keys(SIZES).filter((id) => id !== k).flatMap(boxes);
  return boxes(k).some((a) => others.some((b) => a.left < b.right - 1 && b.left < a.right - 1 && a.top < b.bottom - 1 && b.top < a.bottom - 1));
}

function drawSizes() {
  $("ctrlsizelist").replaceChildren(
    ...Object.entries(SIZES).map(([k, title]) => {
      const label = document.createElement("label");
      const text = document.createElement("span");
      const range = Object.assign(document.createElement("input"), { type: "range", min: 60, max: 150, step: 5, value: sizeOf(k) });
      range.dataset.size = k;
      const show = () => (text.textContent = `${title}: ${sizeOf(k)} %`);
      range.oninput = () => {
        const from = sizeOf(k);
        let n = Number(range.value);
        const put = () => {
          sizesNow()[k] = n;
          applySizes();
        };
        for (put(); n > from && clashes(k); put()) n -= 5; // hasta donde entra
        range.value = n;
        show();
        save(SIZE_KEY, JSON.stringify(sizes));
      };
      show();
      label.append(text, range);
      return label;
    }),
  );
}

function setHidden(on) {
  document.body.classList.toggle("with-keyboard", on);
  setText($("ctrlhide"), on ? "📱 Mostrar los botones de la pantalla" : "🙈 Esconder los botones de la pantalla");
  $("ctrlhide").setAttribute("aria-pressed", String(on));
}

export function setupControls() {
  const panel = $("ctrlpanel");
  let view = "main";
  const show = (v) => {
    wait(null);
    view = v;
    const kind = Object.hasOwn(KINDS, v);
    setText($("ctrltitle"), kind ? KINDS[v].title : v === "sizes" ? "📐 Tamaño de los botones" : "🎮 Controles");
    $("ctrlmain").hidden = v !== "main";
    $("ctrledit").hidden = !kind;
    $("ctrlsizes").hidden = v !== "sizes";
    // (los botones de la pantalla se ven mientras se les cambia el tamaño, aunque estén escondidos)
    document.body.classList.toggle("ctrl-sizes", v === "sizes" && !panel.hidden);
    if (kind) drawList(v);
    if (v === "sizes") drawSizes();
    $("ctrledit").scrollTop = 0;
  };
  const close = () => {
    panel.hidden = true;
    show("main");
  };
  $("emuctrl").onclick = () => {
    $("emumenu").hidden = true;
    panel.hidden = false;
    show("main");
  };
  panel.addEventListener("click", (e) => e.target === panel && (waiting ? wait(null) : close()));
  $("ctrlkeys").onclick = () => show("keys");
  $("ctrlpad").onclick = () => show("pad");
  $("ctrlsize").onclick = () => show("sizes");
  $("ctrlback").onclick = () => (view === "main" ? close() : show("main"));
  $("ctrlreset").onclick = () => change(view, null);
  $("ctrlsizereset").onclick = () => {
    for (const k of Object.keys(SIZES)) delete sizesNow()[k];
    save(SIZE_KEY, JSON.stringify(sizes));
    applySizes();
    drawSizes();
  };
  upright.addEventListener("change", () => {
    applySizes();
    if (view === "sizes") drawSizes();
  });
  $("ctrlhide").onclick = () => {
    const on = !document.body.classList.contains("with-keyboard");
    save(HIDE_KEY, on ? "1" : "0");
    setHidden(on);
    close();
  };
  let hide = "";
  try {
    hide = localStorage.getItem(HIDE_KEY);
  } catch {
    /* sin localStorage */
  }
  setHidden(hide === "1");
  applySizes();
  // La tecla que se está eligiendo no puede llegar al juego ni al navegador
  addEventListener(
    "keydown",
    (e) => {
      if (waiting?.kind !== "keys") return;
      e.stopImmediatePropagation();
      if (!e.code || e.repeat || /^(F\d+|Meta|Control|OS)/.test(e.code)) return; // (esas son del navegador)
      e.preventDefault();
      taken("keys", e.code);
    },
    true,
  );
}
