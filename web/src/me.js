// AÑIL ONLINE: «Emulador → 🎨 Mi personaje» (pedidos del usuario):
//   - el color del contorno de mi nombre, como lo ve mi amigo arriba de mi personaje y en el chat, y mi disfraz: gorro, y color de la
//     remera y del pantalón (online-outfit.rb). Quedan guardados en este navegador; cómo quedo lo dibuja el juego.
//   - el efecto al caminar, de los que gané (online-steps.rb). Queda en la partida: la lista la manda el juego.
import stepsArt from "../compat/art-steps.txt?raw";
import hatsArt from "../compat/art-hats.txt?raw";
import { onlineKey } from "./online.js";
import { readArt, picture } from "./art.js";

const $ = (id) => document.getElementById(id);
const COLOR_KEY = onlineKey("color-nombre");
const COLORS = {
  Rojo: "e03131",
  Naranja: "f76707",
  Amarillo: "f2b705",
  Verde: "2b9a3e",
  Lima: "82c91e",
  Turquesa: "0ca49a",
  Celeste: "1c9ee8",
  Azul: "2f55e0",
  Violeta: "8a3ffc",
  Rosa: "ec3d8c",
  Marrón: "8d5524",
  Oscuro: "", // el de siempre
};

const DYES = {
  Rojo: "d83838",
  Naranja: "f08030",
  Amarillo: "f0c828",
  Lima: "98d040",
  Verde: "3a9e48",
  Turquesa: "28b0a0",
  Celeste: "58b8f0",
  Azul: "3858d8",
  Violeta: "8848d0",
  Rosa: "f078b0",
  Marrón: "8c5830",
  Blanco: "f4f4f4",
  Gris: "909098",
  Negro: "383840",
};
const OUTFIT_KEY = onlineKey("disfraz");
const HATS = readArt(hatsArt);

const saved = (key) => {
  try {
    return localStorage.getItem(key) || "";
  } catch {
    return ""; // sin localStorage: lo de siempre
  }
};
const keep = (key, value) => {
  try {
    localStorage.setItem(key, value);
  } catch {
    /* sin localStorage: dura hasta cerrar la página */
  }
};

let color = saved(COLOR_KEY);
export const myColor = () => color;
let [hat = "", ...dyes] = saved(OUTFIT_KEY).split(","); // el gorro, y los colores: del gorro, de la remera y del pantalón
if (!HATS.has(hat + ".frente")) hat = "";
dyes = [0, 1, 2].map((i) => dyes[i] || "");
export const myOutfit = () => [hat, ...dyes].join("\t");

// Letras blancas con el contorno de ese color, y uno oscuro por fuera (como lo dibuja online.rb)
const ring = (r, c) => [...Array(8)].map((_, i) => `${(Math.cos((i * Math.PI) / 4) * r).toFixed(1)}px ${(Math.sin((i * Math.PI) / 4) * r).toFixed(1)}px 0 ${c}`);
export function outline(el, c) {
  el.style.color = "#fff";
  el.style.textShadow = [...(c ? [...ring(1, "#" + c), ...ring(2, "#" + c)] : []), ...ring(c ? 3 : 1, "#141830")].join(", ");
}

// El dibujo de un gorro, de frente y sin lo que le sobra a los costados. Los que se tiñen, de ese color (como en online-outfit.rb).
function hatPicture(name, dye) {
  const { colors, rows } = HATS.get(name + ".frente");
  const from = Math.min(...rows.map((r) => r.search(/[^.]/)).filter((x) => x >= 0));
  const to = Math.max(...rows.map((r) => r.replace(/\.+$/, "").length));
  const light = (k) =>
    [0, 2, 4]
      .map((i) => parseInt(dye.slice(i, i + 2), 16))
      .map((v) => Math.round(k > 1 ? v + (255 - v) * (k - 1) : v * k).toString(16).padStart(2, "0"))
      .join("");
  const mine = colors.tinte && dye ? { ...colors, a: light(1.35), b: dye, c: light(0.74), o: light(0.36) } : colors;
  return picture({ colors: mine, rows: rows.map((r) => r.slice(from, to)) });
}

// Cómo quedo, de cada lado: lo manda el juego (online-outfit.rb) cuando cambio algo, o cuando abro el panel
const views = [];
export function showView([i, colors, ...rows]) {
  views[i] = { colors: Object.fromEntries(colors.split(" ").map((c) => [c[0], c.slice(2)])), rows };
  $("meviews").hidden = false;
  $("meviews").replaceChildren(
    ...views.map((v) => {
      const c = picture(v);
      c.style.width = c.width * Math.max(1, Math.floor((innerHeight < 500 ? 80 : 130) / c.height)) + "px";
      return c;
    }),
  );
}

// Los efectos: [cuántos hay (0: todavía no abrió la partida), el que uso, y de cada uno que tengo: cuál es, su nombre y su dibujo]
const ART = readArt(stepsArt);
let send = () => {};
let steps = [0];
export function showSteps(list) {
  steps = list;
  const [total, on, ...rest] = list;
  const have = [];
  for (let i = 0; i + 2 < rest.length; i += 3) have.push(rest.slice(i, i + 3));
  $("mestepsinfo").textContent = !Number(total)
    ? "Abrí tu partida para ver los que ganaste."
    : have.length
      ? `Ganaste ${have.length} de ${total}. Salen al vencer entrenadores: a vos y a tu amigo, siempre distintos.`
      : "Todavía no ganaste ninguno. Salen al vencer entrenadores: a vos y a tu amigo, siempre distintos.";
  const button = (id, label, drawing) => {
    const art = ART.get(drawing);
    return tile(label, id === on, art && picture(art), () => send("F\t" + (id || "-")));
  };
  $("mesteps").replaceChildren(...(have.length ? [button("", "Ninguno"), ...have.map((e) => button(...e))] : []));
}

function tile(label, on, drawing, act) {
  const b = document.createElement("button");
  b.type = "button";
  b.setAttribute("aria-pressed", on);
  if (drawing) b.append(drawing);
  b.append(label);
  b.onclick = act;
  return b;
}

// Una fila de colores. `none`: qué dice el botón de «ninguno», si hay
function swatches(list, now, pick, none) {
  const all = Object.entries(list).map(([label, value]) => {
    const b = tile("", value === now, null, () => pick(value));
    b.ariaLabel = b.title = label;
    b.style.background = "#" + (value || "141830");
    return b;
  });
  if (none) all.unshift(tile(none, !now, null, () => pick("")));
  return all;
}

/** `tell()`: avisarle al juego mi color (y él, al amigo); `name()`: cómo me llamo en mi partida; `send(línea)`: al juego */
export function setupMe({ tell, name, send: toGame }) {
  send = toGame;
  const panel = $("mepanel");
  const dress = () => {
    keep(OUTFIT_KEY, [hat, ...dyes].join(","));
    draw();
    send("O\t" + myOutfit());
  };
  const dye = (i) => (value) => {
    dyes[i] = value;
    dress();
  };
  const draw = () => {
    $("mename").textContent = name() || "Tu nombre";
    outline($("mename"), color);
    $("mecolors").replaceChildren(
      ...swatches(COLORS, color, (value) => {
        keep(COLOR_KEY, (color = value));
        draw();
        tell();
      }),
    );
    const wear = (id) => () => {
      hat = id;
      dress();
    };
    const plain = [tile("Ninguno", !hat, null, wear(""))]; // los de colores
    const pokemon = [];
    for (const [key, { colors }] of HATS) {
      const id = key.split(".")[0];
      if (colors.nombre) (colors.tinte ? plain : pokemon).push(tile(colors.nombre.replaceAll("_", " "), id === hat, hatPicture(id, dyes[0]), wear(id)));
    }
    $("mehats").replaceChildren(...plain);
    $("mepokehats").replaceChildren(...pokemon);
    $("mehatcolors").replaceChildren(...swatches(DYES, dyes[0] || DYES.Rojo, dye(0)));
    $("meshirts").replaceChildren(...swatches(DYES, dyes[1], dye(1), "Original"));
    $("mepants").replaceChildren(...swatches(DYES, dyes[2], dye(2), "Original"));
  };
  const close = () => (panel.hidden = true);
  $("emume").onclick = () => {
    $("emumenu").hidden = true;
    panel.hidden = false;
    draw();
    showSteps(steps);
    send("F"); // (contesta con la lista de ahora)
    send("O"); // (y con cómo quedo)
  };
  $("meclose").onclick = close;
  panel.addEventListener("click", (e) => e.target === panel && close());
}
