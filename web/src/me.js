// AÑIL ONLINE: «Emulador → 🎨 Mi personaje»: cómo me ve mi amigo. El color del contorno de mi nombre (pedido del usuario), que se ve
// arriba de mi personaje en su juego, y en el chat. Queda guardado en este navegador.
import { onlineKey } from "./online.js";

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

/** `tell()`: avisarle al juego (y él, al amigo); `name()`: cómo me llamo en mi partida */
export function setupMe({ tell, name }) {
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
  };
  $("meclose").onclick = close;
  panel.addEventListener("click", (e) => e.target === panel && close());
}
