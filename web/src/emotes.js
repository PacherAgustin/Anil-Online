// AÑIL ONLINE: gestos (pedido del usuario): caras de Pokémon en pixel art, para contestarse sin escribir. El botón de arriba (o una
// tecla, o el mando) abre las caras; la elegida aparece unos segundos arriba de mi personaje, en los dos juegos (online-emotes.rb).
// Si no se ve al personaje (está en un combate, en otro mapa…) sale chica en una esquina de la página, fuera de la imagen del juego
// si hay lugar: así también sirven para reaccionar al combate del otro sin molestarlo.
import artText from "../compat/art-emotes.txt?raw";
import { readArt, picture } from "./art.js";
import { outline } from "./me.js";

const $ = (id) => document.getElementById(id);
const ART = readArt(artText);
const NAMES = {
  risa: "Risa",
  amor: "Amor",
  hola: "¡Hola!",
  vamos: "¡Vamos!",
  fiesta: "¡Fiesta!",
  plata: "Plata",
  serio: "Serio",
  confundido: "No entiendo",
  sorpresa: "¡Sorpresa!",
  miedo: "Miedo",
  llanto: "Llanto",
  ko: "K.O.",
  enojo: "Enojo",
  boom: "¡Boom!",
  travieso: "Travieso",
  canchero: "Canchero",
  burla: "Burla",
  dormido: "Sueño",
};
const COLUMNS = 6;
const PAUSE = 700; // ms entre un gesto y el siguiente
const LASTS = 3200; // ms en la esquina (como la animación de play.css)
const face = (name) => picture(ART.get(name), "ffffff");

/** `send(cara)`: mostrarla en mi juego y mandársela al otro. `who(mía)`: el nombre de quien la mandó, y su color */
export function setupEmotes({ send, who }) {
  const panel = $("emotepanel");
  let sentAt = 0;
  let at = 0; // la marcada, con el teclado o el mando
  const buttons = Object.entries(NAMES).map(([name, title]) => {
    const b = document.createElement("button");
    b.type = "button";
    b.ariaLabel = b.title = title;
    b.append(face(name));
    b.onclick = () => pick(name);
    return b;
  });
  const mark = (i, visible = true) => {
    buttons[at].classList.remove("on");
    at = i;
    buttons[at].classList.toggle("on", visible);
  };
  const close = () => (panel.hidden = true);
  const open = (marked) => {
    if ($("emotebtn").hidden) return;
    panel.hidden = false;
    mark(at, marked);
  };
  const pick = (name) => {
    close();
    const now = performance.now();
    if (now - sentAt < PAUSE) return;
    sentAt = now;
    mark(Object.keys(NAMES).indexOf(name), false);
    send(name);
  };
  panel.append(...buttons);
  $("emotebtn").append(face("risa"));
  $("emotebtn").onclick = () => (panel.hidden ? open(false) : close());
  // Tocar el juego lo cierra (los botones de la pantalla no: se puede elegir la cara caminando)
  $("stage").addEventListener("pointerdown", close);

  return {
    open: () => open(true),
    /** Con las caras a la vista, el teclado y el mando eligen. Devuelve si esa acción era para esto. */
    use(action) {
      if (panel.hidden) return false;
      const step = { left: -1, right: 1, up: -COLUMNS, down: COLUMNS }[action];
      if (step) mark((at + step + buttons.length) % buttons.length);
      else if (action === "ok") buttons[at].click();
      else close();
      return step || !["chat", "watch"].includes(action);
    },
    /** Hay alguien conectado (o no) */
    ready(on) {
      $("emotebtn").hidden = !on;
      if (!on) close();
    },
    /** En la esquina: no se ve al personaje de quien la mandó */
    corner(mine, name) {
      if (!ART.has(name) || document.hidden) return;
      const box = document.createElement("div");
      const label = document.createElement("span");
      const [text, color] = who(mine);
      label.textContent = text;
      outline(label, color);
      box.append(face(name), label);
      $("emotepops").append(box);
      while ($("emotepops").childElementCount > 3) $("emotepops").firstElementChild.remove();
      setTimeout(() => box.remove(), LASTS);
    },
  };
}
