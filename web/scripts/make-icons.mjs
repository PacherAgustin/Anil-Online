// Genera los íconos de la app de la pantalla de inicio (web/public/icons/*.png) a partir de un SVG propio:
// fondo añil con una cruceta y dos botones (nada de Pokémon). Se corre a mano y los PNG se suben al repo:
//   node web/scripts/make-icons.mjs
// Todo lo dibujado queda dentro del círculo central del 80 % (sirve también como ícono "maskable").
import { createRequire } from "node:module";
import { fileURLToPath } from "node:url";
import { dirname, join } from "node:path";

const require = createRequire(import.meta.url);
const { chromium } = require("playwright");
const out = join(dirname(fileURLToPath(import.meta.url)), "..", "public", "icons");

const svg = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512">
  <defs>
    <linearGradient id="bg" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0" stop-color="#4b3fd0"/>
      <stop offset="1" stop-color="#16124f"/>
    </linearGradient>
    <filter id="sh" x="-20%" y="-20%" width="140%" height="140%">
      <feDropShadow dx="0" dy="6" stdDeviation="6" flood-color="#0a0830" flood-opacity=".55"/>
    </filter>
  </defs>
  <rect width="512" height="512" fill="url(#bg)"/>
  <g filter="url(#sh)" fill="#ffffff">
    <rect x="92" y="226" width="148" height="60" rx="14"/>
    <rect x="136" y="182" width="60" height="148" rx="14"/>
    <circle cx="340" cy="292" r="38"/>
    <circle cx="414" cy="226" r="38" fill="#cfcaff"/>
  </g>
  <circle cx="166" cy="256" r="12" fill="#4b3fd0" opacity=".35"/>
</svg>`;

const sizes = [["apple-touch-icon.png", 180], ["icon-192.png", 192], ["icon-512.png", 512]];
const browser = await chromium.launch();
try {
  for (const [name, size] of sizes) {
    const page = await browser.newPage({ viewport: { width: size, height: size }, deviceScaleFactor: 1 });
    await page.setContent(`<html><body style="margin:0">${svg.replace("<svg ", `<svg width="${size}" height="${size}" `)}</body></html>`);
    await page.screenshot({ path: join(out, name), omitBackground: false, clip: { x: 0, y: 0, width: size, height: size } });
    await page.close();
    console.log(`${name} (${size}×${size})`);
  }
} finally {
  await browser.close();
}
