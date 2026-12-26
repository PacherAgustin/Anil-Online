// La página YA PUBLICADA, con dos jugadores: lo mismo que abren ellos. Corre en el CI después de publicar (la red de las
// sesiones no deja entrar a github.io). Espera a que se vea la versión nueva, abre el Inicio, arranca el juego de prueba en
// dos navegadores (con el service worker, que en las otras pruebas no hace falta), los junta en una sala, recarga uno y los hace
// pasar al puente.
// Uso: node scripts/publicada.mjs <dirección>   (requiere el paquete "playwright" y Chromium; GITHUB_SHA: la versión que
// tiene que estar publicada; SALAS=9000 y PUENTE=9001,9002 usan un PeerServer y servidores MQTT de esta máquina)
import { chromium } from "playwright";

const base = new URL(process.argv[2]).href;
const { GITHUB_SHA: SHA, SALAS, PUENTE } = process.env;
const results = [];
const report = (ok, text) => {
  results.push(`${ok ? "✅" : "❌"} ${text}`);
  console.log("RESULTADO " + results.at(-1));
  return ok;
};
const pause = (ms) => new Promise((r) => setTimeout(r, ms));
async function until(check, seconds) {
  const start = Date.now();
  while (Date.now() - start < seconds * 1000) {
    if (await check().catch(() => false)) return (Date.now() - start) / 1000;
    await pause(200);
  }
  return null;
}
const took = (s) => (s === null ? "" : ` (${s.toFixed(1)} s)`);

async function published() {
  if (!SHA) return;
  let seen = "?";
  const s = await until(async () => {
    const info = await (await fetch(`${base}build-info.json?${Date.now()}`)).json();
    seen = info.site_commit;
    return seen === SHA;
  }, 600);
  report(s !== null, `versión publicada: ${String(seen).slice(0, 7)}${s === null ? `, se esperaba ${SHA.slice(0, 7)}` : took(s)}`);
}

async function player(browser, name) {
  const context = await browser.newContext({ viewport: { width: 844, height: 390 } });
  const page = await context.newPage();
  const logs = [];
  page.on("console", (m) => {
    logs.push(m.text());
    if (/\[online\]|❌|⚠️|crossOriginIsolated|se trabó/.test(m.text())) console.log(`   ${name}: ${m.text().slice(0, 300)}`);
  });
  page.on("pageerror", (e) => console.log(`   ${name}: ERROR ${e.message}`));
  return { page, name, logs, state: () => page.evaluate(() => document.getElementById("roomstate").textContent.replace(/\n/g, " / ")) };
}

async function start({ page, logs }) {
  const from = logs.length;
  await page.waitForFunction(() => !document.getElementById("start").hidden, null, { timeout: 120000, polling: 300 });
  await page.click("#start");
  return until(async () => logs.slice(from).some((l) => l.includes("[juego] FPS")), 120);
}

async function openPanel({ page }) {
  await page.click("#emubtn");
  await page.click("#emuroom");
}

const browser = await chromium.launch({ args: ["--disable-features=WebRtcHideLocalIpsWithMdns"] });
try {
  await published();
  const [a, b] = [await player(browser, "crea"), await player(browser, "entra")];

  await a.page.goto(base);
  await pause(6000); // (la primera vez el service worker recarga la página)
  const title = await a.page.title();
  report(/Pokémon Añil/.test(title) && (await a.page.evaluate(() => window.crossOriginIsolated)), `Inicio: «${title}» ${await a.page.innerText("#version")}, con lo que necesita el motor (crossOriginIsolated)`);

  for (const p of [a, b]) await p.page.goto(`${base}play.html?game=prueba${SALAS ? "&salas=" + SALAS : ""}${PUENTE ? "&puente=" + PUENTE : ""}`);
  const starts = await Promise.all([a, b].map(start));
  report(!starts.includes(null), `el juego arranca en los dos${starts.includes(null) ? "" : ` (${starts.map((s) => s.toFixed(1)).join(" y ")} s)`}`);

  await openPanel(a);
  await a.page.click("#roomcreate");
  await until(async () => /Esperando a tu amigo/.test(await a.state()), 20);
  const code = await a.page.textContent("#roomcode");
  await openPanel(b);
  await b.page.fill("#joincode", code);
  await b.page.click("#roomjoin");
  const met = await until(async () => /Conectado/.test(await b.state()) && /Conectado/.test(await a.state()), 60);
  await pause(4500); // (la demora se mide cada 2 s)
  report(met !== null, `sala: ${met === null ? `no se conectaron: ${await b.state()}` : `conectados${took(met)} · ${await b.state()}`}`);

  const delays = await Promise.all([a, b].map((p) => p.page.evaluate(() => window.__onlineMeasure?.(false, 10))));
  report(delays.every((d) => d?.length === 10), `mensajes entre la página y el juego: ${delays.map((d) => (d?.length ? `${d.length} de 10, ${Math.max(...d)} ms el peor` : "no contesta")).join(" · ")}`);

  await b.page.reload();
  const again = await start(b);
  const back = await until(async () => /Conectado/.test(await b.state()) && /Conectado/.test(await a.state()), 60);
  report(again !== null && back !== null, `uno recarga: vuelve a arrancar${took(again)} y a la sala${back === null ? `: ${await b.state()}` : ""}`);

  // Como en una red que no deja conectar directo. (Los servidores del puente podrían rechazar a la página por su dirección)
  for (const p of [a, b]) {
    await p.page.evaluate(() => {
      window.__room.server = { config: { iceServers: [], iceTransportPolicy: "relay" } };
      window.__room.restart("prueba");
    });
  }
  const crossed = await until(async () => /Conectado/.test(await b.state()) && /Conectado/.test(await a.state()), 60);
  await pause(10000);
  const [route, bridged] = await b.page.evaluate(() => [window.__room.conn?.route?.() || "", !!window.__room.conn?.links]);
  report(crossed !== null && bridged && route.split("✓").length > 2, `sin conexión directa, por el puente: ${crossed === null ? `no se conectaron: ${await b.state()}` : `conectados${took(crossed)} · ${await b.state()} · ${route}`}`);
} catch (e) {
  report(false, String(e.message || e).split("\n")[0]);
}
await browser.close();
console.log("\n==================== RESUMEN ====================\n" + results.join("\n"));
