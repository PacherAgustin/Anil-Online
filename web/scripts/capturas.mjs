// AÑIL ONLINE: fotos de la página en WebKit (el motor de Safari), con el tamaño de un iPhone parado y acostado, para mirar cómo queda
// lo que se cambió. Quedan en la corrida de GitHub Actions, en «capturas».
//
// Uso: node scripts/capturas.mjs dist <carpeta> [chromium]
import { mkdir } from "node:fs/promises";
import * as playwright from "playwright";
import { servir } from "./servir.mjs";

const [root, out, engine = "webkit"] = process.argv.slice(2);
const SITE = "http://localhost:8127/";
const GAME = SITE + "play.html?game=prueba&v=" + (engine === "webkit" ? "unthreaded" : "threaded"); // (el de Linux no arranca el motor con hilos)
const server = await servir(root, 8127);
await mkdir(out, { recursive: true });
const browser = await playwright[engine].launch();
const { defaultBrowserType, ...iphone } = playwright.devices["iPhone 14"];

async function tour(name, viewport) {
  const page = await (await browser.newContext({ ...iphone, viewport, deviceScaleFactor: 2 })).newPage();
  page.setDefaultTimeout(60000);
  page.on("pageerror", (e) => console.log(`${name}: ${e.message}`));
  let n = 0;
  const shot = async (what) => {
    await page.waitForTimeout(400);
    // Sin animaciones: en la máquina de GitHub, que dibuja lento, un cuadro podía salir a medio abrir
    await page.screenshot({ path: `${out}/${name}-${String(n++).padStart(2, "0")}-${what}.png`, animations: "disabled" });
  };
  const open = async (what, ...clicks) => {
    for (const c of clicks) await page.click(c);
    await shot(what);
  };

  await page.goto(SITE);
  await page.evaluate(() => document.fonts.ready);
  await shot("inicio");
  await open("opciones", "#optionsopen");
  await open("icono", "#iconopen");
  await open("pantalla-completa", "#icons [data-close]", "#fullopen");

  await page.goto(GAME);
  await page.waitForSelector("#start:not([hidden])", { timeout: 120000 });
  await shot("listo");
  await page.click("#start", { timeout: 240000 }); // (sin hilos, la página no contesta mientras carga el motor)
  await page.waitForTimeout(1500);
  await shot("huevo");
  await page.waitForFunction(() => /\d fps/.test(document.getElementById("fps").textContent), null, { timeout: 240000 });
  await shot("jugando");
  await open("menu", "#emubtn");
  await open("personaje", "#emume");
  await open("controles", "#meclose", "#emubtn", "#emuctrl");
  await open("teclado", "#ctrlkeys");
  await open("tamano", "#ctrlback", "#ctrlsize");
  await open("sala", "#ctrlback", "#ctrlback", "#emubtn", "#emuroom");
  await open("log", "#roomclose", "#emubtn", "#emulog");
  await open("pregunta", "#logclose", "#emubtn", "#emuhome");
  console.log(`${name}: ${n} fotos`);
}

const results = await Promise.allSettled([tour("parado", { width: 390, height: 664 }), tour("acostado", { width: 750, height: 342 })]);
for (const { reason } of results) if (reason) console.log("❌ " + reason.message);
await browser.close();
server.close();
process.exitCode = results.some((r) => r.reason) ? 1 : 0;
