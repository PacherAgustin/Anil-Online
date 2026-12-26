// Genera los íconos de la app de la pantalla de inicio (web/public/icons/*.png): los botones A y B (art-pad.txt, con su crédito)
// sobre el fondo del Inicio, más claro. Se corre a mano y los PNG se suben al repo:
//   node web/scripts/make-icons.mjs
import { readFileSync, writeFileSync } from "node:fs";
import { createRequire } from "node:module";
import { readArt } from "../src/art.js";

const { chromium } = createRequire(import.meta.url)("playwright");
const art = readArt(readFileSync(new URL("../src/art-pad.txt", import.meta.url), "utf8"));
const buttons = [[art.get("b"), 0, 13], [art.get("a"), 14, 0]]; // dónde va cada uno, en puntos

function draw({ size, dot, buttons }) {
  const c = Object.assign(document.createElement("canvas"), { width: size, height: size });
  const g = c.getContext("2d");
  const square = (color, x, y, w) => {
    g.fillStyle = color;
    g.fillRect(x, y, w, w);
  };
  const tile = 6 * dot;
  for (let y = -9; y < 9; y++) for (let x = -9; x < 9; x++) square((x + y) % 2 ? "#539ba0" : "#4a8f94", size / 2 + x * tile, size / 2 + y * tile, tile);
  const [left, top] = [(size - 30 * dot) >> 1, (size - 29 * dot) >> 1];
  for (const [{ colors, rows }, x0, y0] of buttons)
    rows.forEach((row, y) => [...row].forEach((letter, x) => letter !== "." && square("#" + colors[letter], left + (x0 + x) * dot, top + (y0 + y) * dot, dot)));
  return c.toDataURL("image/png").split(",")[1];
}

const browser = await chromium.launch();
const page = await browser.newPage();
// (el de 512 es también el "maskable" de Android: todo adentro del círculo central del 80 %)
for (const [name, size, dot] of [["apple-touch-icon.png", 180, 5], ["icon-192.png", 192, 5], ["icon-512.png", 512, 11]]) {
  writeFileSync(new URL("../public/icons/" + name, import.meta.url), Buffer.from(await page.evaluate(draw, { size, dot, buttons }), "base64"));
  console.log(`${name} (${size}×${size})`);
}
await browser.close();
