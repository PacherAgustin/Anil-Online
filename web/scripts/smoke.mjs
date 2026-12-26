// Prueba automática del motor en el CI: sirve dist/ con cabeceras COOP/COEP reales, abre
// play.html en Chromium y WebKit (el motor de Safari), toca "empezar", espera y revisa que se
// dibuje la pantalla del juego de prueba. Imprime el log completo para depurar sin el iPhone.
// Uso: node scripts/smoke.mjs dist [juego-para-subir.zip]   (requiere el paquete "playwright" y sus navegadores)
// Con el .zip, prueba también "Elegir el .zip del juego" (descompresión a OPFS y arranque desde la carpeta).
import { readFileSync } from "node:fs";
import { join } from "node:path";
import { inflateSync } from "node:zlib";
import { execFileSync } from "node:child_process";
import { tmpdir } from "node:os";
import { chromium, webkit } from "playwright";
import { servir } from "./servir.mjs";

const root = process.argv[2] || "dist";
const UPLOAD_ZIP = process.argv[3] || "";
const BIG_ZIP = process.argv[4] || ""; // el mismo juego con 26 000 archivos de relleno (como Añil)
const server = await servir(root, 8123);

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
async function session(context, query, t0, label, upload) {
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
    if (upload) {
      // 1ª vez: no hay juego → "Elegir el .zip del juego". 2ª vez (recarga): ya está instalado.
      await page.waitForFunction(
        () => !document.getElementById("pick").hidden || !document.getElementById("start").hidden || document.getElementById("status").textContent.startsWith("❌"),
        null,
        { timeout: 120000, polling: 250 },
      );
      if (!(await page.isHidden("#pick"))) await page.setInputFiles("#file", upload);
    }
    await page.waitForFunction(
      () => !document.getElementById("start").hidden || document.getElementById("status").textContent.startsWith("❌"),
      null,
      { timeout: 240000, polling: 500 },
    );
    const status = await page.textContent("#status");
    if (status.startsWith("❌")) throw new Error(status);
    // El huevo de la pantalla de carga (egg.js): se anota lo que muestra, y cuándo sigue el juego. Se instala antes del toque (el
    // juego de prueba carga en ~3 s), y otra vez si la página se recarga por la traba de OPFS.
    const watchLoading = () =>
      page.evaluate(() => {
        const el = document.getElementById("loading");
        const [egg, creature] = el.querySelectorAll("canvas");
        const seen = (window.__loadingSeen = { text: "", bar: [], pictures: 0, creature: 0, end: 0, game: 0 });
        let last = "";
        const timer = setInterval(() => {
          if (el.hidden && last) seen.end = Date.now();
          if (seen.end) return clearInterval(timer);
          if (el.hidden) return;
          seen.text += el.innerText.trim();
          if (!creature.hidden) seen.creature ||= Date.now();
          const row = egg.getContext("2d").getImageData(0, 34, egg.width, 1).data;
          const filled = row.filter((v, i) => i % 4 === 1 && v > 150).length;
          if (row[3] && seen.bar.at(-1) !== filled) seen.bar.push(filled);
          const now = egg.toDataURL();
          if (now !== last) seen.pictures++;
          last = now;
        }, 20);
        const { log } = console;
        console.log = (...args) => {
          if (/Sigue después del primer cuadro/.test(args[0])) seen.game = Date.now();
          log(...args);
        };
      });
    await watchLoading();
    await page.click("#start");
    const stop = (l) => l.includes("[juego] FPS") || /Failed to initialize webgl|El motor no pudo|❌|se trabó al montar/.test(l);
    for (let i = 0; i < 240 && !logs.some(stop); i++) await page.waitForTimeout(500);
    // Vigía de la página: si el montaje de OPFS se trabó, avisa; se recarga una vez (como haría el usuario)
    // y queda anotado como ⚠️ en el resultado.
    let mountStall = null;
    if (!logs.some((l) => l.includes("[juego] FPS")) && logs.some((l) => /se trabó al montar/.test(l))) {
      mountStall = "⚠️ el montaje de OPFS se trabó: el vigía avisó y al recargar arrancó";
      const from = logs.length;
      const after = () => logs.slice(from);
      await page.reload();
      await page.waitForFunction(() => !document.getElementById("start").hidden, null, { timeout: 240000, polling: 500 });
      await watchLoading();
      await page.click("#start");
      for (let i = 0; i < 240 && !after().some(stop); i++) await page.waitForTimeout(500);
      if (!after().some((l) => l.includes("[juego] FPS"))) mountStall = null;
    }
    if (!logs.some((l) => l.includes("[juego] FPS"))) throw new Error("el juego no arrancó: " + (logs.find((l) => /Failed to initialize webgl|❌|se trabó al montar/.test(l)) || "sin FPS en 2 min"));
    await page.waitForTimeout(8000);
    const press = async (b, ms = 150) => {
      await page.evaluate((b) => window.__nostalgist.pressDown(b), b);
      await page.waitForTimeout(ms);
      await page.evaluate((b) => window.__nostalgist.pressUp(b), b);
      await page.waitForTimeout(400);
    };
    // Tocar un botón de la página (como el dedo: pointerdown … pointerup), para probar también lo que
    // mandan ("Menú" = marca + BACK)
    const tap = async (sel, ms = 150) => {
      await page.dispatchEvent(sel, "pointerdown");
      await page.waitForTimeout(ms);
      await page.dispatchEvent(sel, "pointerup");
      await page.waitForTimeout(400);
    };
    await press("right", 1000); // mover el cuadrado
    // «⏩» (turbo de Añil): cada flechita, en color o no, según la velocidad del juego
    const arrows = () =>
      page.evaluate(() => {
        const g = document.querySelector("#actions .turbo canvas").getContext("2d");
        return [4, 7].map((x) => (new Set(g.getImageData(x, 4, 1, 1).data.slice(0, 3)).size > 1 ? "color" : "gris")).join(" ");
      });
    const speeds = [await arrows()];
    for (let i = 0; i < 3; i++) {
      await tap("#actions .turbo");
      speeds.push(await arrows());
    }
    for (const k of ["kw", "ka", "ks", "kd"]) await tap(`#keys .${k}`); // teclas [W] [A] [S] [D]
    await tap("#actions .b"); // B solo en el mapa: no abre el menú (como en Game Boy)
    await page.dispatchEvent("#actions .b", "pointerdown"); // B mantenido + derecha: corre
    await press("right", 700);
    await page.dispatchEvent("#actions .b", "pointerup");
    await page.waitForTimeout(400);
    await tap("#actions .menu"); // «Menú»: abre el menú
    await press("a"); // "Guardar partida"
    await page.waitForTimeout(5000); // dejar que se sincronicen las partidas
    const st = colorStats(await page.screenshot());
    // Botones de la página: sin «Correr» (corre B mantenido) ni respaldo/importar arriba; A y B de 68 px.
    // En el navegador (no en la app de la pantalla de inicio) no aparece «Traer mis partidas».
    const ui = await page.evaluate(() => {
      const size = (sel) => Math.round(document.querySelector(sel)?.getBoundingClientRect().width || 0);
      return {
        extra: ["#actions .run", "#backup", "#importbtn"].filter((sel) => document.querySelector(sel)),
        // La barra de arriba tiene solo el botón «Emulador» (arriba a la izquierda, donde estaba la ✕) y los FPS:
        // sin la ✕, el cartel «ONLINE», el botón «Log», la variante ni la memoria (pedido del usuario)
        topbar: ["#variant", "#mem", "#onlinetag", "#logbtn", '#topbar a[href="./"]'].filter((sel) => document.querySelector(sel)),
        emubtn: Math.round(document.getElementById("emubtn")?.getBoundingClientRect().width || 0),
        emuLeft: Math.round(document.getElementById("emubtn")?.getBoundingClientRect().left ?? 999),
        topText: document.getElementById("topbar").innerText.replace(/\s+/g, " ").trim(),
        a: size("#actions .a"),
        b: size("#actions .b"),
        bring: !document.getElementById("bring").hidden,
      };
    });
    // Llevar las partidas a la app (juego del usuario): en el iPhone, el Inicio («Opciones» → «Pantalla completa» →
    // «📤 Guardar mis partidas en Archivos») arma el .zip; sin hoja de compartir en el CI → se descarga.
    let backup = null;
    if (upload && label === "1ª") {
      const home = await context.newPage();
      try {
        await home.addInitScript(inSafari);
        await home.goto("http://localhost:8123/index.html");
        await home.click("#optionsopen");
        await home.click("#fullopen");
        await home.waitForSelector("#export", { timeout: 30000 }); // (se ve solo si hay partidas)
        const dl = home.waitForEvent("download", { timeout: 30000 });
        await home.click("#export");
        const d = await dl;
        const path = join(tmpdir(), d.suggestedFilename());
        await d.saveAs(path);
        backup = { name: d.suggestedFilename(), path, list: execFileSync("unzip", ["-l", path]).toString() };
        log("respaldo para la app: " + backup.name + "\n" + backup.list);
      } catch (e) {
        backup = { error: e.message.split("\n")[0] };
      } finally {
        await home.close();
      }
    }
    // Sonido al volver de otra app (iPhone): Safari deja el AudioContext suspendido; un toque lo tiene que reanudar
    let audio = { n: 0 };
    try {
      audio = await page.evaluate(async () => {
        const cs = window.__labAudio?.contexts?.() || [];
        const before = cs.map((c) => c.state).join(",");
        if (!cs.length) return { n: 0 };
        await Promise.all(cs.map((c) => c.suspend()));
        const paused = cs.map((c) => c.state).join(",");
        return { n: cs.length, before, paused };
      });
      if (audio.n) {
        await page.dispatchEvent("body", "pointerup");
        await page.waitForTimeout(800);
        audio.after = await page.evaluate(() => window.__labAudio.contexts().map((c) => c.state).join(","));
        // Otra falla de Safari: dice «running» pero el reloj no avanza. Se congela el reloj (solo en la prueba), se
        // simula volver a la página y un toque lo tiene que reiniciar.
        audio.frozen = await page.evaluate(async () => {
          const cs = window.__labAudio.contexts();
          for (const c of cs) {
            const t = c.currentTime;
            Object.defineProperty(c, "currentTime", { get: () => t, configurable: true });
          }
          document.dispatchEvent(new Event("visibilitychange"));
          await new Promise((r) => setTimeout(r, 1200));
          const seen = window.__labAudio.frozen();
          for (const c of cs) delete c.currentTime;
          return seen;
        });
        await page.dispatchEvent("body", "pointerup");
        await page.waitForTimeout(800);
        audio.unfrozen = await page.evaluate(() => window.__labAudio.frozen());
        audio.after2 = await page.evaluate(() => window.__labAudio.contexts().map((c) => c.state).join(","));
      }
    } catch (e) {
      audio = { n: -1, error: e.message.split("\n")[0] };
    }
    // Menú «Emulador» (pedido del usuario): el botón de arriba a la izquierda lo abre; «Cerrar» o tocar afuera lo
    // cierran; adentro, «📋 Log» abre el panel del log ("Copiar log" tiene que confirmar la copia: el usuario manda
    // el log desde el iPhone) y se ve la versión. Mantener apretados los FPS ya no abre nada.
    let copy = "?";
    let hidden = "?";
    let button = "?";
    let menu = "?";
    let version = "";
    try {
      await page.click("#emubtn");
      await page.waitForTimeout(300);
      const open1 = await page.isVisible("#emumenu");
      version = ((await page.textContent("#emuversion")) || "").replace(/\s+/g, " ").trim();
      await page.click("#emuclose");
      await page.waitForTimeout(300);
      const closed1 = await page.isHidden("#emumenu");
      await page.click("#emubtn");
      await page.waitForTimeout(300);
      await page.click("#emumenu", { position: { x: 4, y: 4 } }); // afuera del cuadro
      await page.waitForTimeout(300);
      const closed2 = await page.isHidden("#emumenu");
      menu = open1 && closed1 && closed2 ? "OK" : `abre ${open1 ? "sí" : "NO"} · «Cerrar» ${closed1 ? "cierra" : "NO cierra"} · tocar afuera ${closed2 ? "cierra" : "NO cierra"}`;
      await page.click("#emubtn");
      await page.waitForTimeout(300);
      await page.click("#emulog");
      await page.waitForTimeout(300);
      button = (await page.isVisible("#log")) && (await page.isHidden("#emumenu")) ? "OK" : "«📋 Log» no abrió el panel";
      await page.click("#logclose");
      await page.waitForTimeout(300);
      await page.dispatchEvent("#fps", "pointerdown");
      await page.waitForTimeout(2500);
      await page.dispatchEvent("#fps", "pointerup");
      await page.waitForTimeout(300);
      hidden = (await page.isHidden("#log")) && (await page.isHidden("#emumenu")) ? "OK" : "ABRIÓ algo";
      await page.click("#emubtn");
      await page.waitForTimeout(300);
      await page.click("#emulog");
      await page.waitForTimeout(300);
      await page.click("#logcopy");
      await page.waitForTimeout(500);
      copy = (await page.textContent("#logcopy")).trim();
      await page.click("#logclose");
    } catch (e) {
      copy = "error: " + e.message.split("\n")[0];
    }
    const fps = ((await page.textContent("#fps")) || "").trim(); // FPS en la barra de arriba
    // Añil Online: demora del «buzón» con el juego andando (la primera respuesta incluye el arranque: no sirve)
    const online = await page.evaluate(async () => ({ on: await window.__onlineMeasure?.(true), off: await window.__onlineMeasure?.(false, 10) }));
    const loading = await page.evaluate(() => window.__loadingSeen);
    // «🏠 Ir al menú principal» (lo último: se va de la página): con el juego andando pregunta; «Cancelar» se queda
    // y «Ir al menú» va al Inicio.
    let home = "?";
    try {
      await page.click("#emubtn");
      await page.waitForTimeout(300);
      await page.click("#emuhome");
      await page.click(".ask button >> nth=0");
      await page.waitForTimeout(800);
      const stayed = page.url().includes("play.html");
      await page.click("#emuhome");
      await Promise.all([page.waitForURL((u) => !u.pathname.endsWith("play.html"), { timeout: 15000 }), page.click(".ask button >> nth=1")]);
      const url = new URL(page.url());
      home = stayed && /\/(index\.html)?$/.test(url.pathname) ? "OK" : `${stayed ? "preguntó" : "se fue sin preguntar"} · fue a ${url.pathname}`;
    } catch (e) {
      home = "error: " + e.message.split("\n")[0];
    }
    return { st, copy, hidden, button, menu, version, home, loading, backup, mountStall, fps, ui, audio, online, speeds: speeds.join(" → "), logs: logs.join("\n") };
  } finally {
    await page.close();
  }
}

// Juego "del tamaño de Añil": subir, copiar a game.mkxpz y medir cuánto tarda en abrir (índice de archivos, etc.)
async function bigSession(context, t0) {
  const page = await context.newPage();
  const logs = [];
  page.on("console", (m) => {
    const t = m.text();
    logs.push(t);
    if (/\[zip\]|Carga:|Juego instalado|primer cuadro|❌|⚠️|⏳|Path cache|\[juego\] FPS|Mount OPFS|RetroArch 1/.test(t)) console.log(`[grande ${((Date.now() - t0) / 1000).toFixed(1)}s] ${t}`);
  });
  try {
    await page.goto("http://localhost:8123/play.html?v=threaded");
    await page.waitForSelector("#pick:not([hidden])", { timeout: 120000 });
    await page.setInputFiles("#file", BIG_ZIP);
    await page.waitForFunction(() => !document.getElementById("start").hidden || document.getElementById("status").textContent.startsWith("❌"), null, { timeout: 900000, polling: 1000 });
    await page.click("#start");
    const done = (l) => l.includes("[juego] FPS") || /se trabó al montar/.test(l);
    for (let i = 0; i < 360 && !logs.some(done); i++) await page.waitForTimeout(500);
    let stall = "";
    if (!logs.some((l) => l.includes("[juego] FPS")) && logs.some((l) => /se trabó al montar/.test(l))) {
      stall = " · ⚠️ el montaje de OPFS se trabó (recargó)";
      await page.reload();
      await page.waitForFunction(() => !document.getElementById("start").hidden, null, { timeout: 240000, polling: 500 });
      await page.click("#start");
      for (let i = 0; i < 360 && !logs.some((l) => l.includes("[juego] FPS")); i++) await page.waitForTimeout(500);
    }
    if (!logs.some((l) => l.includes("[juego] FPS"))) console.log("[grande] últimas líneas:\n" + logs.slice(-30).join("\n"));
    const copy = (logs.join("\n").match(/\[zip\] Copiado en ([\d.]+) s/) || [])[1];
    const cache = (logs.join("\n").match(/Carga: «Armando el índice[^»]*» tardó ([\d.]+) s/) || [])[1];
    const total = (logs.join("\n").match(/Carga: [^\n]*total ([\d.]+) s\)/g) || []).pop();
    const ok = logs.some((l) => l.includes("[juego] FPS"));
    return `${ok ? "✅" : "❌"} juego con 26 000 archivos: copia ${copy ?? "?"} s · índice de archivos ${cache ?? "?"} s · ${total ?? "sin primer cuadro"}${stall}`;
  } catch (e) {
    return "❌ juego con 26 000 archivos: " + String(e.message || e).split("\n")[0];
  } finally {
    await page.close();
  }
}

// «📋 Log» → «📤 Mandar log» en una página recién recargada: baja un archivo de texto que empieza con el final de la
// sesión anterior (la que estaba jugando) y sigue con esta.
async function sentLog(page) {
  try {
    await page.evaluate(() => document.getElementById("emulog").click());
    const [d] = await Promise.all([page.waitForEvent("download", { timeout: 15000 }), page.click("#logsend")]);
    const path = join(tmpdir(), "log-" + d.suggestedFilename());
    await d.saveAs(path);
    await page.click("#logclose");
    const [before, now] = readFileSync(path, "utf8").split("=== Esta sesión ===");
    const name = /^anil-log-(compu|iphone|android)-\d{4}-\d\d-\d\d-\d{4}\.txt$/.test(d.suggestedFilename());
    const ok = name && before.startsWith("=== Final de la sesión anterior ===") && /\[juego\] Arranques: \d/.test(before) && /Variante: /.test(now || "");
    return `${ok ? "✅" : "❌"} «📤 Mandar log» después de recargar: ${d.suggestedFilename()} · sesión anterior ${before.split("\n").length} líneas, esta ${(now || "").split("\n").length}`;
  } catch (e) {
    return "❌ «📤 Mandar log»: " + String(e.message || e).split("\n")[0];
  }
}

// La app de la pantalla de inicio en un navegador "limpio" (su almacenamiento empieza vacío, como en el iPhone):
// el Inicio no muestra «Pantalla completa», el menú del juego ofrece «📥 Traer mis partidas de Safari» y, con el respaldo
// hecho después del 1er arranque, el juego tiene que decir "Arranques: 2".
async function appSession(context, query, t0, upload, backupPath) {
  const page = await context.newPage();
  const logs = [];
  const log = (t) => {
    logs.push(t);
    console.log(`[app ${((Date.now() - t0) / 1000).toFixed(1)}s] ${t}`);
  };
  page.on("console", (m) => log(`${m.type()}: ${m.text()}`));
  page.on("pageerror", (e) => log(`[pageerror] ${e.message}`));
  const checks = [];
  const waitStart = () => page.waitForFunction(() => !document.getElementById("start").hidden || document.getElementById("status").textContent.startsWith("❌"), null, { timeout: 240000, polling: 500 });
  // Si el montaje de OPFS se trabó (el vigía de la página avisa), se recarga una vez como haría el usuario
  // y queda anotado como ⚠️ en el resultado.
  const waitBoots = async (from) => {
    let reloaded = false;
    for (let i = 0; i < 240; i++) {
      const since = logs.slice(from).join("\n");
      const m = since.match(/\[juego\] Arranques: (\d+)/);
      if (m) return m[1];
      if (!reloaded && /se trabó al montar/.test(since)) {
        reloaded = true;
        checks.push("⚠️ app: el montaje de OPFS se trabó: el vigía avisó y al recargar arrancó");
        await page.reload();
        await waitStart();
        await page.click("#start");
      }
      await page.waitForTimeout(500);
    }
    return "?";
  };
  try {
    await page.goto("http://localhost:8123/index.html");
    await page.waitForTimeout(1500);
    const ready = await page.isVisible("#version");
    await page.click("#optionsopen");
    const full = await page.isVisible("#fullopen");
    await page.click("#iconopen");
    const how = await page.innerText("#icons");
    checks.push(`${ready && !full && /desde Safari/.test(how) && !(await page.isVisible("#iconlist")) ? "✅" : "❌"} app: en «Opciones» no está «Pantalla completa», y el ícono manda a elegirlo en Safari`);
    await page.goto(`http://localhost:8123/play.html?${query}`);
    await page.waitForSelector("#pick:not([hidden])", { timeout: 120000 });
    const bring0 = !(await page.isHidden("#bring"));
    await page.setInputFiles("#file", upload);
    await waitStart();
    await page.setInputFiles("#bringfile", backupPath);
    await page.waitForFunction(() => /Partidas traídas|❌/.test(document.getElementById("noticetext").textContent), null, { timeout: 30000 });
    const n1 = (await page.textContent("#noticetext")).trim();
    const bring1 = !(await page.isHidden("#bring"));
    const from = logs.length;
    await page.click("#start");
    const b1 = await waitBoots(from);
    const mode = logs.some((l) => l.includes("Modo: app de la pantalla de inicio"));
    checks.push(`${bring0 && !bring1 && mode && n1.startsWith("✅") && b1 === "2" ? "✅" : "❌"} app: «Traer mis partidas de Safari» (botón ${bring0 ? "sí" : "no"} → ${bring1 ? "sigue" : "se va"} · Arranques: ${b1})`);
    // Botón «💾 Partidas guardadas» (pedido del usuario), antes de jugar. La partida guarda los arranques en cada
    // arranque: ahora tiene 2. 1) Exportar → .zip con la partida. 2) Importar el .zip de antes (1 arranque) →
    // al jugar tiene que decir "Arranques: 2" (sin importar diría 3). 3) Importarlo otra vez y «↩ Volver a las
    // partidas de antes» → vuelve la de 2 arranques → "Arranques: 3" (sin volver diría 2).
    try {
      const openPanel = async () => {
        await page.reload();
        await waitStart();
        await page.click("#savespanel summary");
        await page.waitForFunction(() => /archivo\(s\) de partidas|No se pudieron/.test(document.getElementById("savesinfo").textContent), null, { timeout: 30000 });
      };
      const imported = async (sel, how) => {
        await page.evaluate(() => (document.getElementById("savesmsg").textContent = ""));
        await how(sel);
        await page.click(".ask button >> nth=1"); // «¿Poner las partidas…?» → «Poner»
        await page.waitForFunction(() => /✅|❌|recargar/.test(document.getElementById("savesmsg").textContent), null, { timeout: 30000 });
        return (await page.textContent("#savesmsg")).trim();
      };
      await openPanel();
      const panel = !(await page.isHidden("#savespanel"));
      const dl = page.waitForEvent("download", { timeout: 30000 });
      await page.click("#saveexport");
      const d = await dl;
      const path = join(tmpdir(), "panel-" + d.suggestedFilename());
      await d.saveAs(path);
      const list = execFileSync("unzip", ["-l", path]).toString();
      const exported = /anil-respaldo\.json/.test(list) && /PruebaAnil\.rxdata/.test(list) && /^anil-partida-\d{4}-\d\d-\d\d-\d{4}\.zip$/.test(d.suggestedFilename());
      const m1 = await imported("#saveimportfile", (sel) => page.setInputFiles(sel, backupPath));
      const undo1 = await page.waitForSelector("#saveundo:not([hidden])", { timeout: 15000 }).then(() => true, () => false);
      let from2 = logs.length;
      await page.click("#start");
      const b2 = await waitBoots(from2);
      checks.push(`${panel && exported && m1.startsWith("✅") && undo1 && b2 === "2" ? "✅" : "❌"} partidas: exportar e importar un .zip antes de jugar (botón ${panel ? "sí" : "no"} · exportado ${exported ? d.suggestedFilename() : "MAL"} · importado «${m1}» · ↩ ${undo1 ? "sí" : "no"} · Arranques: ${b2})`);
      await openPanel();
      checks.push(await sentLog(page));
      const m2 = await imported("#saveimportfile", (sel) => page.setInputFiles(sel, backupPath));
      const m3 = await imported("#saveundo", (sel) => page.click(sel));
      from2 = logs.length;
      await page.click("#start");
      const b3 = await waitBoots(from2);
      checks.push(`${m2.startsWith("✅") && m3.startsWith("✅") && b3 === "3" ? "✅" : "❌"} partidas: «↩ Volver a las partidas de antes de importar» (${m3} · Arranques: ${b3})`);
    } catch (e) {
      checks.push("❌ partidas: exportar / importar: " + String(e.message || e).split("\n")[0]);
    }
  } catch (e) {
    checks.push("❌ app: " + String(e.message || e).split("\n")[0]);
  } finally {
    await page.close();
  }
  return checks;
}

// Como Safari en un iPhone (sin estar en la app)
const inSafari = () => Object.defineProperty(Navigator.prototype, "standalone", { get: () => false, configurable: true });

// El Inicio, como lo pidió el usuario (26-dic-2026): el título, los dos botones y la versión, abajo en el medio, sin nada que se mueva
// con el dedo. En «Opciones», «Pantalla completa» explica cómo se hace en el aparato que se está usando, y deja ver los otros; e
// «Ícono» cambia el de la app.
async function homeCheck(browser, name) {
  const wrong = [];
  const android = "Mozilla/5.0 (Linux; Android 14; Pixel 7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36";
  const more = { ios: [[375, 553], [667, 311]], android: [[360, 616], [800, 340]], pc: [] }; // (otros tamaños en los que también tiene que entrar todo)
  const cases = { ios: { viewport: { width: 390, height: 664 } }, android: { viewport: { width: 412, height: 839 }, userAgent: android }, pc: { viewport: { width: 1280, height: 720 } } };
  for (const [device, options] of Object.entries(cases)) {
    const page = await browser.newPage(options);
    try {
      if (device === "ios") await page.addInitScript(inSafari);
      await page.goto("http://localhost:8123/index.html");
      await page.waitForSelector("#optionsopen");
      const text = (await page.innerText("main")).split("\n").map((t) => t.trim()).filter(Boolean).join(" / ");
      if (!/^Emulador para \/ Pokémon Añil \/ ▶ Cargar juego \/ ⚙ Opciones \/ v\d+(\.\d+){3}$/.test(text)) wrong.push(`${device}: se ve «${text}»`);
      // La letra y los íconos son los propios, y los íconos salen con sus colores
      const drawn = await page.evaluate(async () => {
        const fonts = [...(await document.fonts.ready)].map((f) => `${f.family} ${f.status}`).join(", ");
        const g = document.createElement("canvas").getContext("2d", { willReadFrequently: true });
        g.font = "48px Icons";
        g.fillText("▶", 4, 52);
        const { data } = g.getImageData(0, 0, 80, 80);
        let green = 0;
        for (let i = 0; i < data.length; i += 4) if (data[i] === 0x99 && data[i + 1] === 0xd7 && data[i + 2] === 0x70) green++;
        return { fonts, green };
      });
      if (drawn.fonts !== "Jersey loaded, Icons loaded" || drawn.green < 200) wrong.push(`${device}: letra e íconos: ${drawn.fonts} · ${drawn.green} puntos verdes en el ▶`);
      const at = await page.evaluate(() => {
        const range = document.createRange();
        range.selectNodeContents(document.getElementById("version"));
        const r = range.getBoundingClientRect();
        return [Math.round(r.left + r.width / 2 - innerWidth / 2), Math.round(innerHeight - r.bottom)];
      });
      if (Math.abs(at[0]) > 2 || at[1] < 0 || at[1] > 40) wrong.push(`${device}: la versión no está abajo en el medio (${at})`);
      const top = () => page.evaluate(() => document.querySelector("h1").getBoundingClientRect().top);
      for (const [width, height] of [Object.values(options.viewport), ...more[device]]) {
        await page.setViewportSize({ width, height });
        const before = await top();
        await page.mouse.move(100, 100);
        await page.mouse.wheel(0, 300);
        await page.waitForTimeout(200);
        const extra = await page.evaluate(() => [...document.querySelectorAll("html, body, main")].map((e) => e.scrollHeight - e.clientHeight).join());
        if ((await top()) !== before || extra !== "0,0,0") wrong.push(`${device}: en ${width}×${height} se mueve (${before} → ${await top()}, sobra ${extra})`);
      }
      await page.setViewportSize(options.viewport);
      const shown = (box = "full") => page.evaluate((box) => [...document.querySelectorAll(`#${box}[open] [data-on]`)].filter((d) => d.offsetParent).map((d) => d.dataset.on).join(), box);
      await page.click("#optionsopen");
      await page.click("#fullopen");
      if ((await shown()) !== device) wrong.push(`${device}: explica «${await shown()}»`);
      for (const other of Object.keys(cases)) {
        await page.click(`[data-for=${other}]`);
        if ((await shown()) !== other) wrong.push(`${device}: tocando ${other} explica «${await shown()}»`);
      }
      await page.click("#full [data-close]");
      if (await shown()) wrong.push(`${device}: no se cierra`);
      // «Ícono»: están todos, con su manifiesto y sus tamaños, y el elegido queda (también en la página del juego)
      await page.click("#iconopen");
      if ((await shown("icons")) !== device) wrong.push(`${device}: el ícono explica «${await shown("icons")}»`);
      const icons = await page.evaluate(async () => {
        const width = async (src) => {
          const img = Object.assign(new Image(), { src });
          await img.decode();
          return img.naturalWidth;
        };
        const bad = [];
        const list = [...document.querySelectorAll("#iconlist img")];
        for (const { src } of list) {
          const file = `manifest${src.match(/\/(\w+)-180\.png$/)?.[1]?.replace(/^/, "-") || ""}.webmanifest`;
          const { icons, id, start_url } = await (await fetch(file)).json();
          const sizes = (await Promise.all([width(src), ...icons.map((i) => width(i.src))])).join();
          if (sizes !== "180,192,512,512" || id !== "/Anil-Online/" || !start_url) bad.push(`${file}: ${sizes}`);
        }
        return [list.length, ...bad].join(" · ");
      });
      if (icons !== "11") wrong.push(`${device}: íconos: ${icons}`);
      const links = () => page.evaluate(() => [...document.querySelectorAll("[data-icon]")].map((l) => new URL(l.href).pathname.replace(/^.*\/(?=icons)|^\//, "")).join(" "));
      const usual = await links();
      await Promise.all([page.waitForEvent("load"), page.click('#iconlist [title="Ditto"]')]);
      await page.waitForSelector("#icons[open]");
      if ((await page.innerText("#iconname")) !== "Ditto" || (await links()) !== "manifest-ditto.webmanifest icons/ditto-192.png icons/ditto-180.png") wrong.push(`${device}: elegí Ditto y quedó ${await links()}`);
      await page.goto("http://localhost:8123/play.html", { waitUntil: "domcontentloaded" });
      if (!/^manifest-ditto/.test(await links())) wrong.push(`${device}: en el juego, el ícono quedó ${await links()}`);
      await page.goto("http://localhost:8123/index.html");
      await page.click("#optionsopen");
      await page.click("#iconopen");
      await Promise.all([page.waitForEvent("load"), page.click("#iconlist button")]);
      await page.waitForSelector("#icons[open]");
      if ((await links()) !== usual) wrong.push(`${device}: no vuelve al ícono de siempre (${await links()})`);
      for (const box of ["icons", "options"]) await page.click(`#${box} [data-close]`);
      if (await page.evaluate(() => document.querySelector("dialog[open]")?.id)) wrong.push(`${device}: «Opciones» no se cierra`);
    } catch (e) {
      wrong.push(`${device}: ${String(e.message || e).split("\n")[0]}`);
    } finally {
      await page.close();
    }
  }
  return `${wrong.length ? "❌" : "✅"} Inicio en ${name}: título, botones con su letra y sus íconos, versión, sin moverse; «Pantalla completa» y el ícono a elección, en iPhone, Android y PC${wrong.length ? " · " + wrong.join(" · ") : ""}`;
}

// Manifest e íconos de la app de la pantalla de inicio (servidos y bien armados)
async function manifestCheck() {
  try {
    const base = "http://localhost:8123/";
    const m = await (await fetch(base + "manifest.webmanifest")).json();
    const icons = await Promise.all(
      (m.icons || []).map(async (i) => {
        const r = await fetch(base + i.src);
        return r.ok && r.headers.get("content-type") === "image/png" && (await r.arrayBuffer()).byteLength > 1000;
      }),
    );
    const apple = await fetch(base + "icons/apple-touch-icon.png");
    const html = await (await fetch(base + "play.html")).text();
    const ok = m.display === "standalone" && m.start_url && icons.length >= 2 && icons.every(Boolean) && apple.ok && /rel="manifest"/.test(html) && /apple-touch-icon/.test(html);
    return `${ok ? "✅" : "❌"} app de la pantalla de inicio: manifest («${m.short_name}», ${m.display}, ${m.start_url}) e íconos (${icons.filter(Boolean).length}/${icons.length} + apple-touch-icon ${apple.status})`;
  } catch (e) {
    return "❌ app de la pantalla de inicio: " + String(e.message || e).split("\n")[0];
  }
}

// LABORATORIO: SMOKE_ONLY=<expresión regular> corre solo los casos cuyo nombre coincide (p. ej. "chromium v=threaded"
// para probar en una máquina sin el motor sin hilos); SMOKE_BANCO=0 saltea el banco de medición.
// El lienzo del tamaño del juego (src/canvas-fit.js) tiene que dar la misma imagen que el de toda la pantalla: el juego de prueba
// con uno y con otro, y se compara punto por punto la franja del título, que está quieta. Los puntos que caen justo en el borde
// entre dos del juego no cuentan: van para un lado o para el otro según cómo redondea la placa de video.
async function canvasSession(browser, query) {
  const context = await browser.newContext({ viewport: { width: 1500, height: 900 } });
  try {
    const seen = [];
    for (const lienzo of [0, 1]) {
      const page = await context.newPage();
      const logs = [];
      page.on("console", (m) => logs.push(m.text()));
      page.on("pageerror", (e) => logs.push(`[pageerror] ${e.message}`));
      await page.goto(`http://localhost:8123/play.html?${query}&lab=lienzo:${lienzo}`);
      await page.waitForFunction(() => !document.getElementById("start").hidden, null, { timeout: 240000, polling: 500 });
      await page.click("#start");
      for (let i = 0; i < 240 && !logs.some((l) => l.includes("[juego] FPS")); i++) await page.waitForTimeout(500);
      if (!logs.some((l) => l.includes("[juego] FPS"))) return `❌ lienzo=${lienzo}: el juego no arrancó: ${logs.slice(-3).join(" / ").slice(0, 300)}`;
      await page.waitForTimeout(2000);
      const { box, size } = await page.evaluate(() => {
        const canvas = document.getElementById("canvas");
        const { x, y, width, height } = canvas.getBoundingClientRect();
        return { box: { x, y, width, height }, size: { width: canvas.width, height: canvas.height } };
      });
      seen.push({ box, size, png: decodePng(await page.screenshot()) });
      await page.close();
    }
    const [{ png: a, size: before }, { png: b, box, size }] = seen;
    const onEdge = (i, points, game) => ((2 * i + 1) * game) % (2 * points) === 0;
    let equal = 0, edge = 0, different = 0, most = 0;
    for (let y = 0; y < Math.floor((box.height * 26) / size.height); y++) {
      for (let x = 0; x < box.width; x++) {
        const i = (box.y + y) * a.w + box.x + x;
        const d = Math.max(...[0, 1, 2].map((k) => Math.abs(a.px[i * a.bpp + k] - b.px[i * b.bpp + k])));
        if (!d) equal++;
        else if (onEdge(x, box.width, size.width) || onEdge(y, box.height, size.height)) edge++;
        else {
          different++;
          most = Math.max(most, d);
        }
      }
    }
    const small = size.width === 640 && size.height === 480 && before.width === 1500 && before.height === 900;
    return `${small && !different && equal > 10000 ? "✅" : "❌"} lienzo de ${size.width}×${size.height} en ${box.width}×${box.height} (antes ${before.width}×${before.height}): ` +
      `puntos iguales ${equal}, en un borde ${edge}, distintos ${different}${different ? ` (hasta ${most})` : ""}`;
  } finally {
    await context.close();
  }
}

// El navegador le corta los gráficos al juego y se los devuelve (en el celular pasa al volver de otra app): tiene que dibujar otra
// vez. El juego de prueba escribe sus renglones una vez por segundo: tienen que volver (se cuentan los puntos blancos). El título lo
// escribe una sola vez: si todavía está, lo que se ve es la imagen de antes.
async function cutSession(browser, query) {
  const context = await browser.newContext({ viewport: { width: 926, height: 428 } });
  try {
    const page = await context.newPage();
    const logs = [];
    page.on("console", (m) => logs.push(m.text()));
    page.on("pageerror", (e) => logs.push(`[pageerror] ${e.message}`));
    const saw = async (re, seconds) => {
      for (let i = 0; i < seconds * 2 && !logs.some((l) => re.test(l)); i++) await page.waitForTimeout(500);
      return logs.some((l) => re.test(l));
    };
    // En la página y, delante del motor, en el hilo que dibuja: corta y devuelve cuando se lo piden
    const cutter = () => {
      for (const Canvas of [globalThis.OffscreenCanvas, globalThis.HTMLCanvasElement]) {
        if (!Canvas) continue;
        const { getContext } = Canvas.prototype;
        Canvas.prototype.getContext = function (kind, options) {
          const gl = getContext.call(this, kind, options);
          if (/^webgl/.test(kind) && gl && !globalThis.cuts) { // (sin hilos el motor usa WebGL 1)
            const extension = gl.getExtension("WEBGL_lose_context");
            console.log(`corte: ${extension ? "listo" : "falta WEBGL_lose_context"}`);
            globalThis.cuts = new BroadcastChannel("cuts");
            globalThis.cuts.onmessage = (e) => {
              console.log(`corte: ${e.data}`);
              extension[e.data]();
            };
          }
          return gl;
        };
      }
    };
    await page.addInitScript(cutter);
    await page.route("**/mkxp-z_libretro.js*", async (route) => {
      const response = await route.fetch();
      await route.fulfill({ response, body: `(${cutter})();\n${await response.text()}` });
    });
    const tell = (order) => page.evaluate((order) => new BroadcastChannel("cuts").postMessage(order), order);
    const white = async () => {
      const { w, bpp, px } = decodePng(await page.screenshot());
      const count = (top, bottom) => {
        let n = 0;
        for (let y = top; y < bottom; y++) for (let x = 185; x < 745; x++) n += Math.min(...px.subarray((y * w + x) * bpp, (y * w + x) * bpp + 3)) > 200;
        return n;
      };
      return { title: count(2, 21), text: count(26, 290) };
    };
    await page.goto(`http://localhost:8123/play.html?${query}`);
    await page.waitForFunction(() => !document.getElementById("start").hidden, null, { timeout: 240000, polling: 500 });
    await page.click("#start");
    if (!(await saw(/\[juego\] FPS/, 120))) return `❌ gráficos cortados: el juego no arrancó: ${logs.slice(-3).join(" / ").slice(0, 300)}`;
    await page.waitForTimeout(2000);
    const before = await white();
    await tell("loseContext");
    const lost = await saw(/WebGL context lost/, 10);
    await page.waitForTimeout(1000);
    await tell("restoreContext");
    const back = await saw(/WebGL context restored/, 10);
    const asked = !/v=threaded/.test(query) || (await saw(/los gráficos volvieron: se dibuja todo otra vez/, 15)); // (el pedido va por el buzón)
    await page.waitForTimeout(3000);
    const after = await white();
    const ok = lost && back && asked && before.title > 100 && before.text > 2000 && after.title === 0 && after.text > before.text * 0.8;
    return `${ok ? "✅" : "❌"} gráficos cortados y devueltos: el motor ${lost ? "" : "NO "}se enteró, ${back ? "" : "NO "}volvió` +
      `${asked ? "" : ", al juego NO le llegó el pedido"} · puntos del texto ${before.text} → ${after.text} · del título ${before.title} → ${after.title}` +
      (ok ? "" : ` · ${logs.filter((l) => /corte: |pageerror|context/.test(l)).slice(-6).join(" / ").slice(0, 500) || "sin noticias"}`);
  } finally {
    await context.close();
  }
}

const ONLY = process.env.SMOKE_ONLY ? new RegExp(process.env.SMOKE_ONLY) : null;
const CASES = [
  ["chromium", chromium, "v=threaded", UPLOAD_ZIP], // juego del usuario: sube el .zip y arranca desde OPFS
  ["chromium", chromium, "v=threaded&game=prueba"],
  ["chromium", chromium, "v=threaded&game=prueba&wasmmem=0"], // memoria del core (2 GB), para comparar si vuelve el cuelgue ocasional
  ["chromium", chromium, "v=unthreaded"],
  ["webkit", webkit, "v=threaded&opfs=0"], // el WebKit de Playwright en Linux no deja usar OPFS
  ["webkit", webkit, "v=unthreaded"],
].filter((c) => (c.length < 4 || c[3]) && (!ONLY || ONLY.test(`${c[0]} ${c[2]}` + (c[3] ? " (subir .zip)" : ""))))
  // SMOKE_LAB=gc:full,img:0,… cambia esas mejoras en todos los casos (para comparar con todo apagado)
  .map((c) => (process.env.SMOKE_LAB ? [c[0], c[1], `${c[2]}&lab=${process.env.SMOKE_LAB}`, ...c.slice(3)] : c));

// LABORATORIO: banco de medición dentro del motor (juego de prueba con banco=1, test-game/scripts/0_lab_banco.rb).
// Devuelve las líneas «[lab] banco …» y «[anil-web] laboratorio …» del log.
async function benchSession(context, query, t0) {
  const page = await context.newPage();
  const logs = [];
  page.on("console", (m) => {
    logs.push(m.text());
    if (/\[lab\]|laboratorio|❌|Error/.test(m.text())) console.log(`[banco ${((Date.now() - t0) / 1000).toFixed(1)}s] ${m.text()}`);
  });
  try {
    await page.goto(`http://localhost:8123/play.html?${query}`);
    await page.waitForFunction(() => !document.getElementById("start").hidden || document.getElementById("status").textContent.startsWith("❌"), null, { timeout: 240000, polling: 500 });
    await page.click("#start");
    for (let i = 0; i < 900 && !logs.some((l) => /\[lab\] banco fin|El motor no pudo|❌/.test(l)); i++) await page.waitForTimeout(500);
  } finally {
    await page.close();
  }
  return logs.filter((l) => /\[lab\] banco|\[anil-web\] laboratorio/.test(l));
}
const results = [];
results.push(await manifestCheck());
for (const [bname, btype] of [["chromium", chromium], ["webkit", webkit]].filter(([b]) => !ONLY || ONLY.test(b))) {
  const browser = await btype.launch();
  try {
    const page = await browser.newPage();
    await page.goto("http://localhost:8123/diag.html");
    await page.waitForSelector("#copy:not([disabled])", { timeout: 60000 });
    const rows = await page.evaluate(() => [...document.querySelectorAll("#results tr")].map((r) => r.innerText.replace(/\s+/g, " ")));
    console.log(`\n==================== diagnóstico ${bname} ====================\n` + rows.join("\n"));
    results.push(`diagnóstico ${bname}: ` + rows.filter((r) => /WebGL|OPFS|crossOrigin/.test(r)).join(" | "));
    results.push(await homeCheck(browser, bname));
  } catch (e) {
    console.log(`diagnóstico ${bname} falló: ${e.message}`);
  } finally {
    await browser.close();
  }
}
for (const [bname, btype, query, upload] of CASES) {
  const name = `${bname} ${query}` + (upload ? " (subir .zip)" : "");
  console.log(`\n==================== ${name} ====================`);
  const t0 = Date.now();
  const browser = await btype.launch();
  const context = await browser.newContext({ viewport: { width: 926, height: 428 } });
  const checks = [];
  try {
    const a = await session(context, query, t0, "1ª", upload);
    checks.push(`${a.st.blueFraction > 0.2 ? "✅" : "❌"} dibuja (azul ${a.st.fondoAzul})`);
    checks.push(`${/\[juego\] Ruby 3\./.test(a.logs) ? "✅" : "❌"} Ruby 3`);
    checks.push(`${/\[juego\] FPS (5\d|6\d)/.test(a.logs) ? "✅" : "❌"} FPS≥50 (${(a.logs.match(/\[juego\] FPS [\d.]+/g) || ["?"]).pop()})`);
    checks.push(`${/Guardar partida: OK/.test(a.logs) ? "✅" : "❌"} menú → Guardar partida`);
    const egg = a.loading;
    const eggOk = !egg.text && egg.bar.every((n, i) => !i || n > egg.bar[i - 1]) && egg.bar.at(-1) === 32 && egg.creature && egg.end > egg.creature && egg.game > egg.end - 500;
    checks.push(`${eggOk && /Huevo: va a salir PRUEBA(UNO|DOS) \(uno de 2,/.test(a.logs) ? "✅" : "❌"} pantalla de carga: sin palabras, la barrita se llena, sale un Pokémon del juego y recién ahí sigue el juego (barrita ${egg.bar.join(" ")} · ${egg.pictures} dibujos · el Pokémon se vio ${egg.end - egg.creature} ms · el juego siguió a los ${egg.game - egg.end} ms${egg.text && " · texto: " + egg.text.slice(0, 40)})`);
    checks.push(`${a.menu === "OK" ? "✅" : "❌"} menú «Emulador»: se abre con el botón y se cierra con «Cerrar» o tocando afuera (${a.menu})`);
    checks.push(`${a.button === "OK" ? "✅" : "❌"} menú «Emulador» → «📋 Log» abre el panel del log (${a.button})`);
    checks.push(`${/^Versión: Añil Online v\d+(\.\d+){3} Sitio \S+/.test(a.version) && /RetroArch \S+/.test(a.version) ? "✅" : "❌"} menú «Emulador»: versión («${a.version}»)`);
    checks.push(`${a.home === "OK" ? "✅" : "❌"} menú «Emulador» → «🏠 Ir al menú principal»: con el juego andando pregunta y va al Inicio (${a.home})`);
    checks.push(`${a.hidden === "OK" ? "✅" : "❌"} mantener apretados los FPS 2,5 s no abre nada (${a.hidden})`);
    checks.push(`${a.copy.startsWith("✅") ? "✅" : "❌"} copiar log (${a.copy})`);
    const au = a.audio || { n: 0 };
    checks.push(
      au.n > 0
        ? `${/^(running,?)+$/.test(au.after || "") && /suspended/.test(au.paused || "") ? "✅" : "❌"} sonido al volver de otra app: un toque lo reanuda (${au.n} AudioContext: ${au.before} → ${au.paused} → ${au.after})`
        : `⚠️ sonido al volver de otra app: ${au.n < 0 ? "error " + au.error : "el motor no creó AudioContext"} (no se pudo probar)`,
    );
    if (au.n > 0) {
      checks.push(
        `${au.frozen === au.n && au.unfrozen === 0 && /^(running,?)+$/.test(au.after2 || "") ? "✅" : "❌"} sonido «running» con el reloj parado: se detecta al volver y un toque lo reinicia (parados ${au.frozen} → ${au.unfrozen}; ${au.after2})`,
      );
    }
    checks.push(`${!a.ui.topbar.length && a.ui.emubtn > 0 && a.ui.emuLeft < 40 && /^Emulador( \d+ fps)?/.test(a.ui.topText) ? "✅" : "❌"} barra de arriba: solo «Emulador» arriba a la izquierda (donde estaba la ✕) y los FPS («${a.ui.topText}»${a.ui.topbar.length ? " · sobran " + a.ui.topbar.join(" ") : ""})`);
    checks.push(`${/\[anil-web\] compatibilidad v\d+ cargada/.test(a.logs) ? "✅" : "❌"} precarga zz-anil-web.rb`);
    // Añil Online: «buzón» de la página al juego (la página manda una línea y Ruby la contesta por el log). Sin
    // hilos o con la memoria del core no hay memoria compartida: ahí no se juega en cooperativo.
    // Conectado, el juego lo mira en cada cuadro; sin conexión, cada 15.
    if (/v=threaded/.test(query) && !/wasmmem=0/.test(query)) {
      const median = (l) => (l?.length ? [...l].sort((x, y) => x - y)[l.length >> 1] : NaN);
      const { on, off } = a.online;
      const ok = on?.length === 20 && off?.length === 10 && median(on) < 100 && median(off) < 1000;
      checks.push(`${ok ? "✅" : "❌"} buzón de la página al juego: conectado ${median(on)} ms (máx ${Math.max(...(on || []))}, ${on?.length ?? 0}/20 respuestas) · sin conexión ${median(off)} ms (${off?.length ?? 0}/10)`);
    }
    checks.push(`${/Game\.ini vía Win32API: OK "Anil Web Prueba"/.test(a.logs) ? "✅" : "❌"} Win32API GetPrivateProfileString`);
    checks.push(`${/HTTPLite \(sin red\): ERROR AnilWeb::NoNetworkError/.test(a.logs) && /HTTPLite con rescue MKXPError: OK atrapado/.test(a.logs) ? "✅" : "❌"} HTTPLite falso (también lo atrapa \`rescue MKXPError\`)`);
    checks.push(`${/HTTPLite::JSON \(mkxp\.json con comentarios\): OK vsync=true/.test(a.logs) ? "✅" : "❌"} HTTPLite::JSON (${(a.logs.match(/HTTPLite::JSON \([^\n]*/) || ["?"])[0]})`);
    checks.push(`${/Datos grandes \(load_data\): OK/.test(a.logs) ? "✅" : "❌"} load_data grande, leído de una vez (${(a.logs.match(/Datos grandes[^\n]*/) || ["?"])[0]})`);
    checks.push(`${/Plugin online \(socket falso\): OK sin conexión como se esperaba/.test(a.logs) ? "✅" : "❌"} plugin con socket (falso, sin red)`);
    checks.push(`${/primer cuadro \([\d.]+ s desde la precarga; [1-9]\d* scripts/.test(a.logs) && !/\[anil-web\] »/.test(a.logs) ? "✅" : "❌"} seguimiento de la carga (${(a.logs.match(/primer cuadro \([^)]*\)/) || ["?"])[0]})`);
    checks.push(`${/caller con argumentos: OK da online\.rb/.test(a.logs) ? "✅" : "❌"} caller con argumentos (${(a.logs.match(/caller con argumentos: [^\n]*/) || ["?"])[0]})`);
    checks.push(`${/Espera sin cuadros \(System\.uptime\): OK/.test(a.logs) ? "✅" : "❌"} espera activa sin cuadros (${(a.logs.match(/Espera sin cuadros[^\n]*/) || ["?"])[0]})`);
    checks.push(`${/Hilo con sleep \(como Box Auto-Sort\): terminó/.test(a.logs) ? "✅" : "❌"} hilo con sleep (${(a.logs.match(/Hilo con sleep[^\n]*/) || ["?"])[0]})`);
    checks.push(`${/Cuadros por segundo \(syncToRefreshrate\): OK 60/.test(a.logs) && /\[anil-web\] cuadros por segundo: 60/.test(a.logs) ? "✅" : "❌"} 60 FPS como en escritorio (${(a.logs.match(/Cuadros por segundo \(sync[^\n]*/) || ["?"])[0]})`);
    checks.push(`${/Ruby 3\.1 \(File\.exists\?, Fixnum\): OK sí/.test(a.logs) && /Ruby 3\.1 en los scripts \(en la web se imita\): File\/Dir\.exists\? ← [^\n]*\[Prueba Online\]/.test(a.logs) ? "✅" : "❌"} funciones de Ruby 3.1 (File.exists?…)`);
    checks.push(`${/Botón ⏩ \(Input::L, turbo de Añil\): OK/.test(a.logs) ? "✅" : "❌"} botón ⏩ (turbo)`);
    checks.push(`${a.speeds === "gris gris → color gris → color color → gris gris" ? "✅" : "❌"} las flechitas del ⏩ muestran la velocidad (${a.speeds})`);
    checks.push(`${!a.ui.extra.length && a.ui.a === 68 && a.ui.b === 68 && !a.ui.bring ? "✅" : "❌"} botones: sin Correr ni respaldo arriba, A y B de 68 px (${a.ui.extra.length ? "sobran " + a.ui.extra.join(" ") + " · " : ""}A ${a.ui.a} · B ${a.ui.b}${a.ui.bring ? " · «Traer partidas» en el navegador" : ""})`);
    const teclas = ["A (Input::X)", "S (Input::Y)", "D (Input::Z)", "W (Input::R)"].filter((t) => !a.logs.includes(`Tecla ${t}: OK`));
    checks.push(`${teclas.length ? "❌" : "✅"} teclas [W] [A] [S] [D]${teclas.length ? " (faltan: " + teclas.join(", ") + ")" : ""}`);
    const mapa = [["B solo no abre el menú", /Mapa: B solo no abre el menú: OK/], ["«Menú» abre el menú", /Mapa: «Menú» abre el menú: OK/], ["B mantenido corre", /Mapa: B mantenido corre: OK/]];
    const mapaMal = mapa.filter(([, re]) => !re.test(a.logs)).map(([n]) => n);
    checks.push(`${mapaMal.length ? "❌" : "✅"} mapa: B solo no abre el menú, «Menú» sí, B mantenido corre${mapaMal.length ? " (falla: " + mapaMal.join(", ") + ")" : ""}`);
    checks.push(`${/FPS \(opción de la web\): OK 30 40 60 /.test(a.logs) ? "✅" : "❌"} opción de FPS (${(a.logs.match(/FPS \(opción de la web\): [^\n]*/) || ["sin línea"])[0].slice(23, 90)})`);
    const perfil = a.logs.match(/\[anil-web\] mapa \(ms de Ruby por cuadro\)[^\n]*/);
    checks.push(`${perfil ? "✅" : "❌"} perfil del mapa${perfil ? " (" + perfil[0].slice(41, 150) + ")" : ""}`);
    // Tiles rápidos (sección 13): el .zip subido trae el TilemapRenderer oficial (lo baja el CI) y compara
    // el dibujo original con el rápido; el juego publicado no lo trae (no se publica nada de Essentials).
    const tiles = (a.logs.match(/Tiles rápidos: [^\n]*/) || ["Tiles rápidos: sin línea"])[0];
    const tilesOk = upload ? /Tiles rápidos: OK/.test(tiles) && /tiles: dibujo rápido activado/.test(a.logs) : /sin TilemapRenderer/.test(tiles);
    checks.push(`${tilesOk ? "✅" : "❌"} tiles rápidos (${tiles.slice(15, 230)})`);
    // Laboratorio (interruptor tiles): tileset y autotiles guardados entre mapas, con el TilemapRenderer oficial
    const park = (a.logs.match(/Tiles guardados: [^\n]*/) || ["Tiles guardados: sin línea"])[0];
    const parkOk = upload ? /Tiles guardados: (OK|sin probar \(tiles=0\))/.test(park) : /Tiles guardados: sin TilemapRenderer/.test(park);
    checks.push(`${parkOk ? "✅" : "❌"} tiles guardados entre mapas (${park.slice(17, 200)})`);
    // Laboratorio (interruptor tiles): tiles de eventos copiados sin releer el tileset, con el RPG_Cache oficial
    const tilex = (a.logs.match(/Tiles de eventos: [^\n]*/) || ["Tiles de eventos: sin línea"])[0];
    const tilexOk = upload ? /Tiles de eventos: (OK|sin probar \(tiles=0\))/.test(tilex) : /Tiles de eventos: sin RPG::Cache\.tileEx/.test(tilex);
    checks.push(`${tilexOk ? "✅" : "❌"} tiles de eventos sin releer el tileset (${tilex.slice(18, 200)})`);
    // Oscuridad (laboratorio oscuro, sección 16 e): con los círculos rápidos, la máscara es igual píxel por píxel
    const dark = (a.logs.match(/Oscuridad: [^\n]*/) || ["Oscuridad: sin línea"])[0];
    checks.push(`${/Oscuridad: (OK|sin probar \(oscuro=0\))/.test(dark) ? "✅" : "❌"} oscuridad: círculos rápidos, mismo dibujo (${dark.slice(11, 170)})`);
    // Medición por cuadro (sección 14): con un Graphics.update adentro, solo lo del cuadro actual
    checks.push(`${/Medición por cuadro: OK/.test(a.logs) ? "✅" : "❌"} medición por cuadro (${(a.logs.match(/Medición por cuadro: [^\n]*/) || ["sin línea"])[0].slice(20, 140)})`);
    // Tirones (sección 14): el juego de prueba provoca uno con un load_data adentro y tiene que quedar anotado
    checks.push(`${/Tirones anotados: OK/.test(a.logs) && /tirón de \d+ ms en [^\n]*load_data 1 \(\d+ ms, último Data\/PluginScripts\.rxdata\)/.test(a.logs) ? "✅" : "❌"} tirones anotados (${(a.logs.match(/tirón de \d+ ms en [^\n]*PluginScripts[^\n]*/) || a.logs.match(/Tirones anotados: [^\n]*/) || ["?"])[0].slice(0, 200)})`);
    // Acompañante con turbo (sección 15): un paso que empieza y termina en un solo cuadro igual da la orden de seguir
    checks.push(`${/Acompañante con turbo: OK 1 orden por paso/.test(a.logs) && /acompañante: el jugador dio un paso entero en un solo cuadro/.test(a.logs) ? "✅" : "❌"} acompañante con turbo (${(a.logs.match(/Acompañante con turbo: [^\n]*/) || ["sin línea"])[0].slice(22, 100)})`);
    checks.push(`${/Graphics\.scale sin efecto: OK/.test(a.logs) ? "✅" : "❌"} Graphics.scale sin efecto (${(a.logs.match(/Graphics\.scale sin efecto: [^\n]*/) || ["?"])[0]})`);
    checks.push(`${/^\d+ fps$/.test(a.fps) && /\[anil-web\] FPS [\d.]+ \(objetivo 60\) · Ruby [\d.]+ ms/.test(a.logs) ? "✅" : "❌"} FPS en la barra («${a.fps}») y en el log (${(a.logs.match(/\[anil-web\] FPS [^\n]*/g) || ["?"]).pop().slice(10, 170)})`);
    checks.push(`${/require en los scripts: .*socket \(falsa\) ← \[Prueba Online\]/.test(a.logs) && /Win32API sin imitar: winmm\/midiOutGetNumDevs/.test(a.logs) ? "✅" : "❌"} revisión de scripts y plugins (${(a.logs.match(/scripts del juego: [^\n]*/) || ["?"])[0]})`);
    if (upload) checks.push(`${a.backup?.list && /anil-respaldo\.json/.test(a.backup.list) && /PruebaAnil\.rxdata/.test(a.backup.list) && /^anil-partida-\d{4}-\d\d-\d\d-\d{4}\.zip$/.test(a.backup.name) ? "✅" : "❌"} guardar partidas para la app, desde el Inicio (${a.backup?.name || a.backup?.error})`);
    if (upload) checks.push(`${/\[zip\] Copiado en/.test(a.logs) && /Contenido: \/anil\/opfs\/online\/game\.mkxpz/.test(a.logs) ? "✅" : "❌"} .zip copiado a online/game.mkxpz y abierto desde OPFS (carpeta de Añil Online)`);
    if (upload) checks.push(`${/primer cuadro/.test(a.logs) ? "✅" : "❌"} indicador de carga (${(a.logs.match(/Carga: [^\n]*total [\d.]+ s\)/g) || ["?"]).pop()})`);
    if (a.mountStall) checks.push(a.mountStall);
    const b = await session(context, query, t0, "2ª", upload);
    if (b.mountStall) checks.push(b.mountStall + " (2ª)");
    checks.push(`${/\[juego\] Arranques: 2/.test(b.logs) ? "✅" : "❌"} persiste al recargar (${(b.logs.match(/\[juego\] Arranques: \d+/) || ["?"])[0]})`);
    checks.push(`${/Cargar partida|\[juego\] Leer: OK \(leído\)/.test(b.logs) ? "✅" : "❌"} lee la partida guardada`);
    if (upload && a.backup?.path) {
      const fresh = await browser.newContext({ viewport: { width: 926, height: 428 } });
      // Como la app de la pantalla de inicio del iPhone (navigator.standalone)
      await fresh.addInitScript(() => Object.defineProperty(navigator, "standalone", { value: true, configurable: true }));
      try {
        checks.push(...(await appSession(fresh, query, t0, upload, a.backup.path)));
      } finally {
        await fresh.close();
      }
    }
  } catch (e) {
    checks.push("❌ " + String(e.message || e).split("\n")[0]);
  } finally {
    await browser.close();
  }
  const line = `${checks.every((c) => c.startsWith("✅") || c.startsWith("⚠️")) ? "✅" : "❌"} ${name}: ${checks.join(" · ")}`;
  console.log("RESULTADO " + line);
  results.push(line);
}
if (process.env.SMOKE_BANCO !== "0") {
  console.log("\n==================== banco de medición (chromium v=threaded, juego de prueba) ====================");
  const browser = await chromium.launch();
  const context = await browser.newContext({ viewport: { width: 926, height: 428 } });
  try {
    // SMOKE_BANCO_RUNS: corridas separadas por «;», cada una con interruptores extra (p. ej. "pre:0;pre:1")
    for (const extra of (process.env.SMOKE_BANCO_RUNS ?? "pre:0;pre:1").split(";")) {
      const lines = await benchSession(context, `v=threaded&game=prueba&lab=banco:1${extra ? "," + extra : ""}`, Date.now());
      const done = lines.some((l) => /\[lab\] banco fin/.test(l));
      const errs = lines.filter((l) => /ERROR|DISTINTA|no vino del caché/.test(l));
      const line = `${done && !errs.length ? "✅" : "❌"} banco de medición (${extra || "por defecto"})${done ? "" : " (no terminó)"}${errs.length ? " · " + errs.join(" | ") : ""}`;
      console.log("RESULTADO " + line);
      results.push(line, ...lines.filter((l) => /\[lab\] banco (?!inicio)|laboratorio pre=/.test(l)).map((l) => "   " + l.replace(/^.*?\[(lab|anil-web)\] /, "")));
    }
  } catch (e) {
    results.push("❌ banco de medición: " + String(e.message || e).split("\n")[0]);
  } finally {
    await browser.close();
  }
}
for (const [bname, btype, query] of [
  ["chromium", chromium, "v=threaded&game=prueba"],
  ["webkit", webkit, "v=unthreaded"],
  // (con hilos, como en el iPhone: el WebKit de Linux no arranca así)
  ...(process.platform === "darwin" ? [["webkit", webkit, "v=threaded&opfs=0"]] : []),
]) {
  for (const [what, run] of [["lienzo", canvasSession], ["corte", cutSession]]) {
    if (ONLY && !ONLY.test(`${bname} ${what}`)) continue;
    console.log(`\n==================== ${bname} ${what} ====================`);
    const browser = await btype.launch();
    let line;
    try {
      line = await run(browser, query);
    } catch (e) {
      line = `❌ ${what}: ${e.message.slice(0, 300)}`;
    } finally {
      await browser.close();
    }
    console.log(`RESULTADO ${bname}: ${line}`);
    results.push(`${bname} ${query}: ${line}`);
  }
}
if (BIG_ZIP && (!ONLY || ONLY.test("chromium v=threaded (juego grande)"))) {
  console.log("\n==================== chromium v=threaded (juego grande) ====================");
  const browser = await chromium.launch();
  const context = await browser.newContext({ viewport: { width: 926, height: 428 } });
  try {
    const line = await bigSession(context, Date.now());
    console.log("RESULTADO " + line);
    results.push(line);
  } finally {
    await browser.close();
  }
}
server.close();
console.log("\n==================== RESUMEN ====================\n" + results.join("\n"));
