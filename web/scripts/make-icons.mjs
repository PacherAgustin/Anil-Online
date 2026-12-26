// Genera los íconos de la app de la pantalla de inicio (web/public/icons/*.png). Se corre a mano y los PNG se suben al repo:
//   node web/scripts/make-icons.mjs
//   - apple-touch-icon, icon-192 e icon-512, el de siempre: los botones A y B (art-pad.txt, con su crédito) sobre el fondo del
//     Inicio, más claro;
//   - <nombre>-180, -192 y -512: los que se pueden elegir en el Inicio (icons-art.txt y src/app-icon.js).
import { readFileSync, writeFileSync } from "node:fs";
import { createRequire } from "node:module";
import { readArt } from "../src/art.js";

const { chromium } = createRequire(import.meta.url)("playwright");
const drawings = (file) => readArt(readFileSync(new URL(file, import.meta.url), "utf8"));
const art = drawings("../src/art-pad.txt");
const buttons = [[art.get("b"), 0, 13], [art.get("a"), 14, 0]]; // dónde va cada uno, en puntos

function draw({ size, dot, buttons, picture }) {
  const c = Object.assign(document.createElement("canvas"), { width: size, height: size });
  const g = c.getContext("2d");
  const square = (color, x, y, w) => {
    g.fillStyle = color;
    g.fillRect(x, y, w, w);
  };
  if (picture) {
    const { colors, rows } = picture;
    const n = rows.length;
    const start = (size - n * dot) / 2;
    const extra = Math.ceil(start / dot);
    const near = (v) => Math.min(Math.max(v, 0), n - 1);
    for (let y = -extra; y < n + extra; y++)
      for (let x = -extra; x < n + extra; x++) {
        let letter = rows[near(y)][near(x)];
        if (letter !== "." && x !== near(x)) letter = rows[near(y)][x < 0 ? -1 - x : 2 * n - 1 - x]; // (lo que llega al borde sigue, en espejo)
        square("#" + colors[letter === "." ? 1 + ((Math.floor(x / 6) + Math.floor(y / 6)) & 1) : letter], start + x * dot, start + y * dot, dot);
      }
    return c.toDataURL("image/png").split(",")[1];
  }
  const tile = 6 * dot;
  for (let y = -9; y < 9; y++) for (let x = -9; x < 9; x++) square((x + y) % 2 ? "#539ba0" : "#4a8f94", size / 2 + x * tile, size / 2 + y * tile, tile);
  const [left, top] = [(size - 30 * dot) >> 1, (size - 29 * dot) >> 1];
  for (const [{ colors, rows }, x0, y0] of buttons)
    rows.forEach((row, y) => [...row].forEach((letter, x) => letter !== "." && square("#" + colors[letter], left + (x0 + x) * dot, top + (y0 + y) * dot, dot)));
  return c.toDataURL("image/png").split(",")[1];
}

const browser = await chromium.launch();
const page = await browser.newPage();
const save = async (name, what) => {
  writeFileSync(new URL(`../public/icons/${name}.png`, import.meta.url), Buffer.from(await page.evaluate(draw, what), "base64"));
  console.log(`${name}.png (${what.size}×${what.size})`);
};
// (el de 512 es también el "maskable" de Android: todo adentro del círculo central del 80 %)
for (const [name, size, dot] of [["apple-touch-icon", 180, 5], ["icon-192", 192, 5], ["icon-512", 512, 11]]) await save(name, { size, dot, buttons });
for (const [name, picture] of drawings("icons-art.txt"))
  for (const [size, dot] of [[180, 5], [192, 5], [512, 11]]) await save(`${name}-${size}`, { size, dot, picture });
await browser.close();
