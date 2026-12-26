// AÑIL ONLINE: los botones para jugar, en pixel art (pedido del usuario). Los dibujos están en art-pad.txt, uno por clase de botón.

import { picture, readArt } from "./art.js";
import padArt from "./art-pad.txt?raw";

const $ = (id) => document.getElementById(id);
const art = readArt(padArt);

export function drawPad() {
  for (const b of $("pad").querySelectorAll("button")) b.replaceChildren(picture(art.get(b.className)));
  $("dpad").prepend(picture(art.get("cross"))); // (los de las direcciones son la cruceta con ese brazo en rojo)
  new ResizeObserver(seeThrough).observe($("pad")); // (al aparecer, al girar el teléfono y si cambian sus márgenes)
}

// La velocidad del juego en el ⏩ (pedido del usuario): sin color la normal, una flechita la del medio y las dos la más rápida
export function showSpeed(speed) {
  $("pad").querySelector(".turbo").replaceChildren(picture(art.get(["turbo", "turbo1"][speed] || "turbo2")));
}

// Con el teléfono acostado algunos quedan encima de la imagen del juego: esos van un poco transparentes, para que se lea lo que
// hay abajo. Se llama cuando cambia de lugar la imagen o el tamaño de los botones.
export function seeThrough() {
  const game = $("canvas").getBoundingClientRect();
  const over = (r) => r.left < game.right - 1 && r.right > game.left + 1 && r.top < game.bottom - 1 && r.bottom > game.top + 1;
  for (const group of $("pad").children) {
    group.classList.toggle("over", [...group.querySelectorAll("canvas")].some((c) => over(c.getBoundingClientRect())));
  }
}
