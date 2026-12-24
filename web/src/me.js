// AÑIL ONLINE: «Emulador → 🎨 Mi personaje» (pedidos del usuario):
//   - el color del contorno de mi nombre, como lo ve mi amigo arriba de mi personaje y en el chat. Queda guardado en este navegador.
//   - el efecto al caminar, de los que gané (online-steps.rb). Queda en la partida: la lista la manda el juego.
import stepsArt from "../compat/art-steps.txt?raw";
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

let color = "";
try {
  color = localStorage.getItem(COLOR_KEY) || "";
} catch {
  /* sin localStorage: el color de siempre */
}
export const myColor = () => color;

// Letras blancas con el contorno de ese color, y uno oscuro por fuera (como lo dibuja online.rb)
const ring = (r, c) => [...Array(8)].map((_, i) => `${(Math.cos((i * Math.PI) / 4) * r).toFixed(1)}px ${(Math.sin((i * Math.PI) / 4) * r).toFixed(1)}px 0 ${c}`);
export function outline(el, c) {
  el.style.color = "#fff";
  el.style.textShadow = [...(c ? [...ring(1, "#" + c), ...ring(2, "#" + c)] : []), ...ring(c ? 3 : 1, "#141830")].join(", ");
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
    const b = document.createElement("button");
    b.type = "button";
    b.setAttribute("aria-pressed", id === on);
    const art = ART.get(drawing);
    if (art) b.append(picture(art));
    b.append(label);
    b.onclick = () => send("F\t" + (id || "-"));
    return b;
  };
  $("mesteps").replaceChildren(...(have.length ? [button("", "Ninguno"), ...have.map((e) => button(...e))] : []));
}

/** `tell()`: avisarle al juego mi color (y él, al amigo); `name()`: cómo me llamo en mi partida; `send(línea)`: al juego */
export function setupMe({ tell, name, send: toGame }) {
  send = toGame;
  const panel = $("mepanel");
  const draw = () => {
    $("mename").textContent = name() || "Tu nombre";
    outline($("mename"), color);
    for (const b of $("mecolors").children) b.setAttribute("aria-pressed", b.value === color);
  };
  $("mecolors").append(
    ...Object.entries(COLORS).map(([label, value]) => {
      const b = document.createElement("button");
      b.type = "button";
      b.value = value;
      b.ariaLabel = b.title = label;
      b.style.background = "#" + (value || "141830");
      b.onclick = () => {
        color = value;
        try {
          localStorage.setItem(COLOR_KEY, color);
        } catch {
          /* sin localStorage: dura hasta cerrar la página */
        }
        draw();
        tell();
      };
      return b;
    }),
  );
  const close = () => (panel.hidden = true);
  $("emume").onclick = () => {
    $("emumenu").hidden = true;
    panel.hidden = false;
    draw();
    showSteps(steps);
    send("F"); // (contesta con la lista de ahora)
  };
  $("meclose").onclick = close;
  panel.addEventListener("click", (e) => e.target === panel && close());
}
