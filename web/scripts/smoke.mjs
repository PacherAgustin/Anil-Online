// Prueba automática del motor en el CI: sirve dist/ con cabeceras COOP/COEP reales, abre
// play.html en Chromium y WebKit (el motor de Safari), toca "empezar", espera y revisa que se
// dibuje la pantalla del juego de prueba. Imprime el log completo para depurar sin el iPhone.
// Uso: node scripts/smoke.mjs dist   (requiere el paquete "playwright" y sus navegadores)
import { createServer } from "node:http";
import { readFile } from "node:fs/promises";
import { extname, join } from "node:path";
import { inflateSync } from "node:zlib";
import { chromium, webkit } from "playwright";

const root = process.argv[2] || "dist";
const TYPES = { ".html": "text/html", ".js": "text/javascript", ".css": "text/css", ".json": "application/json", ".wasm": "application/wasm" };
const server = createServer(async (req, res) => {
  let p = decodeURIComponent(new URL(req.url, "http://x").pathname);
  if (p.endsWith("/")) p += "index.html";
  try {
    const body = await readFile(join(root, p));
    res.writeHead(200, {
      "content-type": TYPES[extname(p)] || "application/octet-stream",
      "cross-origin-opener-policy": "same-origin",
      "cross-origin-embedder-policy": "require-corp",
    });
    res.end(body);
  } catch {
    res.writeHead(404);
    res.end();
  }
});
await new Promise((r) => server.listen(8123, r));

// Decodificador PNG mínimo (RGBA/RGB 8 bits) para contar colores de la captura.
function decodePng(buf) {
  let pos = 8, w, h, ct, idat = [];
  while (pos < buf.length) {
    const len = buf.readUInt32BE(pos), type = buf.toString("ascii", pos + 4, pos + 8);
    const data = buf.subarray(pos + 8, pos + 8 + len);
    if (type === "IHDR") { w = data.readUInt32BE(0); h = data.readUInt32BE(4); ct = data[9]; }
    if (type === "IDAT") idat.push(data);
    pos += 12 + len;
  }
  const bpp = ct === 6 ? 4 : 3, stride = w * bpp, raw = inflateSync(Buffer.concat(idat));
  const out = Buffer.alloc(h * stride);
  for (let y = 0; y < h; y++) {
    const f = raw[y * (stride + 1)], line = raw.subarray(y * (stride + 1) + 1, (y + 1) * (stride + 1));
    for (let x = 0; x < stride; x++) {
      const a = x >= bpp ? out[y * stride + x - bpp] : 0, b = y ? out[(y - 1) * stride + x] : 0;
      const c = x >= bpp && y ? out[(y - 1) * stride + x - bpp] : 0;
      let v = line[x];
      if (f === 1) v += a; else if (f === 2) v += b; else if (f === 3) v += (a + b) >> 1;
      else if (f === 4) { const pp = a + b - c, pa = Math.abs(pp - a), pb = Math.abs(pp - b), pc = Math.abs(pp - c); v += pa <= pb && pa <= pc ? a : pb <= pc ? b : c; }
      out[y * stride + x] = v & 255;
    }
  }
  return { w, h, bpp, px: out };
}

function colorStats(png) {
  const { w, h, bpp, px } = decodePng(png);
  let blue = 0, yellow = 0, black = 0;
  for (let i = 0; i < w * h; i++) {
    const r = px[i * bpp], g = px[i * bpp + 1], b = px[i * bpp + 2];
    if (Math.abs(r - 20) < 12 && Math.abs(g - 30) < 12 && Math.abs(b - 70) < 12) blue++;
    else if (r > 230 && g > 190 && b < 80) yellow++;
    else if (r < 8 && g < 8 && b < 8) black++;
  }
  const pct = (n) => ((100 * n) / (w * h)).toFixed(1) + "%";
  return { fondoAzul: pct(blue), amarillo: pct(yellow), negro: pct(black), blueFraction: blue / (w * h) };
}

const results = [];
for (const [bname, btype] of [["chromium", chromium], ["webkit", webkit]]) {
  for (const variant of ["threaded", "unthreaded"]) {
    const name = `${bname}/${variant}`;
    console.log(`\n==================== ${name} ====================`);
    const t0 = Date.now();
    const browser = await btype.launch();
    let ok = false, detail = "";
    try {
      const page = await browser.newPage({ viewport: { width: 926, height: 428 } });
      page.on("console", (m) => console.log(`[${((Date.now() - t0) / 1000).toFixed(1)}s] ${m.type()}: ${m.text()}`));
      page.on("pageerror", (e) => console.log(`[pageerror] ${e.message}`));
      page.on("worker", (w) => {
        console.log(`[worker creado] ${w.url().slice(0, 80)}`);
        w.on("console", (m) => console.log(`[worker] ${m.type()}: ${m.text()}`));
      });
      await page.goto(`http://localhost:8123/play.html?v=${variant}`);
      await page.waitForFunction(
        () => !document.getElementById("start").hidden || document.getElementById("status").textContent.startsWith("❌"),
        null,
        { timeout: 240000, polling: 500 },
      );
      const status = await page.textContent("#status");
      if (status.startsWith("❌")) throw new Error(status);
      console.log(`Listo para empezar en ${((Date.now() - t0) / 1000).toFixed(1)}s`);
      await page.click("#start");
      await page.waitForTimeout(25000);
      await page.keyboard.down("ArrowRight");
      await page.waitForTimeout(1000);
      await page.keyboard.up("ArrowRight");
      await page.waitForTimeout(1000);
      const png = await page.screenshot();
      const st = colorStats(png);
      detail = `fondo azul ${st.fondoAzul}, amarillo ${st.amarillo}, negro ${st.negro}`;
      ok = st.blueFraction > 0.2;
    } catch (e) {
      detail = String(e.message || e).split("\n")[0];
    } finally {
      await browser.close();
    }
    console.log(`RESULTADO ${name}: ${ok ? "OK" : "FALLA"} — ${detail}`);
    results.push(`${ok ? "✅" : "❌"} ${name}: ${detail}`);
  }
}
server.close();
console.log("\n==================== RESUMEN ====================\n" + results.join("\n"));
