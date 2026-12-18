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

// Una "sesión": abre play.html, toca empezar, prueba el menú (Menú → Guardar partida) y la cruceta,
// y devuelve los colores de la captura + todo el texto de consola.
async function session(context, query, t0, label) {
  const page = await context.newPage();
  const logs = [];
  const log = (t) => {
    logs.push(t);
    console.log(`[${label} ${((Date.now() - t0) / 1000).toFixed(1)}s] ${t}`);
  };
  page.on("console", (m) => log(`${m.type()}: ${m.text()}`));
  page.on("pageerror", (e) => log(`[pageerror] ${e.message}`));
  page.on("worker", (w) => w.on("console", (m) => log(`[worker] ${m.type()}: ${m.text()}`)));
  try {
    await page.goto(`http://localhost:8123/play.html?${query}`);
    await page.waitForFunction(
      () => !document.getElementById("start").hidden || document.getElementById("status").textContent.startsWith("❌"),
      null,
      { timeout: 240000, polling: 500 },
    );
    const status = await page.textContent("#status");
    if (status.startsWith("❌")) throw new Error(status);
    await page.click("#start");
    const stop = (l) => l.includes("[juego] FPS") || /Failed to initialize webgl|El motor no pudo|❌/.test(l);
    for (let i = 0; i < 240 && !logs.some(stop); i++) await page.waitForTimeout(500);
    if (!logs.some((l) => l.includes("[juego] FPS"))) throw new Error("el juego no arrancó: " + (logs.find((l) => /Failed to initialize webgl|❌/.test(l)) || "sin FPS en 2 min"));
    await page.waitForTimeout(8000);
    const press = async (b, ms = 150) => {
      await page.evaluate((b) => window.__nostalgist.pressDown(b), b);
      await page.waitForTimeout(ms);
      await page.evaluate((b) => window.__nostalgist.pressUp(b), b);
      await page.waitForTimeout(400);
    };
    await press("right", 1000); // mover el cuadrado
    await press("x"); // botón "Menú" (Input::A = ACTION de Essentials)
    await press("a"); // "Guardar partida"
    await page.waitForTimeout(5000); // dejar que se sincronicen las partidas
    const st = colorStats(await page.screenshot());
    // Panel de Log: "Copiar log" tiene que confirmar la copia (el usuario manda el log desde el iPhone).
    let copy = "?";
    try {
      await page.click("#logbtn");
      await page.click("#logcopy");
      await page.waitForTimeout(500);
      copy = (await page.textContent("#logcopy")).trim();
    } catch (e) {
      copy = "error: " + e.message.split("\n")[0];
    }
    return { st, copy, logs: logs.join("\n") };
  } finally {
    await page.close();
  }
}

const CASES = [
  // Comparación (a veces el motor threaded no arranca en el CI): memoria del core (2 GB) vs. la nuestra (1 GB),
  // alternadas y repetidas para ver si el cuelgue depende de eso o del orden.
  ["chromium", chromium, "v=threaded&wasmmem=0"],
  ["chromium", chromium, "v=threaded"],
  ["chromium", chromium, "v=threaded&wasmmem=0"],
  ["chromium", chromium, "v=threaded"],
  ["chromium", chromium, "v=threaded&wasmmem=0"],
  ["chromium", chromium, "v=threaded"],
  ["chromium", chromium, "v=unthreaded"],
  ["webkit", webkit, "v=threaded&opfs=0"], // el WebKit de Playwright en Linux no deja usar OPFS
  ["webkit", webkit, "v=unthreaded"],
];
const results = [];
for (const [bname, btype] of [["chromium", chromium], ["webkit", webkit]]) {
  const browser = await btype.launch();
  try {
    const page = await browser.newPage();
    await page.goto("http://localhost:8123/diag.html");
    await page.waitForSelector("#copy:not([disabled])", { timeout: 60000 });
    const rows = await page.evaluate(() => [...document.querySelectorAll("#results tr")].map((r) => r.innerText.replace(/\s+/g, " ")));
    console.log(`\n==================== diagnóstico ${bname} ====================\n` + rows.join("\n"));
    results.push(`diagnóstico ${bname}: ` + rows.filter((r) => /WebGL|OPFS|crossOrigin/.test(r)).join(" | "));
  } catch (e) {
    console.log(`diagnóstico ${bname} falló: ${e.message}`);
  } finally {
    await browser.close();
  }
}
for (const [bname, btype, query] of CASES) {
  const name = `${bname} ${query}`;
  console.log(`\n==================== ${name} ====================`);
  const t0 = Date.now();
  const browser = await btype.launch();
  const context = await browser.newContext({ viewport: { width: 926, height: 428 } });
  const checks = [];
  try {
    const a = await session(context, query, t0, "1ª");
    checks.push(`${a.st.blueFraction > 0.2 ? "✅" : "❌"} dibuja (azul ${a.st.fondoAzul})`);
    checks.push(`${/\[juego\] Ruby 3\./.test(a.logs) ? "✅" : "❌"} Ruby 3`);
    checks.push(`${/\[juego\] FPS (5\d|6\d)/.test(a.logs) ? "✅" : "❌"} FPS≥50 (${(a.logs.match(/\[juego\] FPS [\d.]+/g) || ["?"]).pop()})`);
    checks.push(`${/Guardar partida: OK/.test(a.logs) ? "✅" : "❌"} menú → Guardar partida`);
    checks.push(`${a.copy.startsWith("✅") ? "✅" : "❌"} copiar log (${a.copy})`);
    const b = await session(context, query, t0, "2ª");
    checks.push(`${/\[juego\] Arranques: 2/.test(b.logs) ? "✅" : "❌"} persiste al recargar (${(b.logs.match(/\[juego\] Arranques: \d+/) || ["?"])[0]})`);
    checks.push(`${/Cargar partida|\[juego\] Leer: OK \(leído\)/.test(b.logs) ? "✅" : "❌"} lee la partida guardada`);
  } catch (e) {
    checks.push("❌ " + String(e.message || e).split("\n")[0]);
  } finally {
    await browser.close();
  }
  const line = `${checks.every((c) => c.startsWith("✅")) ? "✅" : "❌"} ${name}: ${checks.join(" · ")}`;
  console.log("RESULTADO " + line);
  results.push(line);
}
server.close();
console.log("\n==================== RESUMEN ====================\n" + results.join("\n"));
