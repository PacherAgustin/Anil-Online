// Dos jugadores lejos de verdad: dos máquinas, cada una en su red, con el juego de prueba andando y los servicios reales.
// Una crea la sala y la otra entra (Chrome, o el Safari de una Mac, que es el motor del iPhone). En el CI son dos trabajos
// que corren a la vez.
// Uso: node scripts/lejos.mjs dist crea|entra chrome|safari <número de pareja>
// (el código de la sala sale del número de corrida y el de pareja; MINUTOS es cuánto juegan seguido; con DIRECTO=0 van por el
// puente aunque la red deje conectar directo. Para probarlo en una sola máquina: CODIGO y SALAS como en sala.mjs, PUENTE para
// ir solo por esos servidores, PUERTO distinto para cada uno y CHROME con la ruta del navegador)
import { spawn } from "node:child_process";
import { createHash } from "node:crypto";
import { join } from "node:path";
import { servir } from "./servir.mjs";

const [dist, role, name, pair] = process.argv.slice(2);
const host = role === "crea";
const { SALAS, PUENTE, DIRECTO = PUENTE ? "0" : "1", CODIGO, CHROME, CHROMEWEBDRIVER = "", PUERTO = 8125, MINUTOS = 1, GITHUB_RUN_ID = "", GITHUB_RUN_ATTEMPT = "" } = process.env;
const LETTERS = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"; // las de room.js
const CODE = CODIGO || [...createHash("sha256").update(`${GITHUB_RUN_ID} ${GITHUB_RUN_ATTEMPT} ${pair}`).digest().subarray(0, 5)].map((n) => LETTERS[n % 32]).join("");
const LINES = 150;
const EACH = 125; // ms entre líneas en el rato largo: más o menos lo que se manda corriendo sin parar
const OTHER_ARRIVES = 900; // s: la otra máquina puede tardar en estar disponible

const results = [];
const report = (ok, text) => {
  results.push(`${ok === null ? "ℹ️" : ok ? "✅" : "❌"} ${text}`);
  console.log("RESULTADO " + results.at(-1));
};
const pause = (ms) => new Promise((r) => setTimeout(r, ms));

// Un navegador de verdad, manejado por WebDriver (los dos drivers ya vienen en las máquinas del CI)
async function browser() {
  const port = Number(PUERTO) + 1000;
  const chrome = name === "chrome";
  const driver = chrome ? spawn(join(CHROMEWEBDRIVER, "chromedriver"), [`--port=${port}`]) : spawn("safaridriver", ["--port", String(port)]);
  driver.on("error", (e) => console.log("driver:", e.message));
  const call = async (method, path, body) => {
    const r = await fetch(`http://localhost:${port}/session${path}`, { method, headers: { "content-type": "application/json" }, body: body && JSON.stringify(body) });
    const { value } = await r.json();
    if (value?.error) throw new Error(`${value.error}: ${String(value.message).split("\n")[0]}`);
    return value;
  };
  const options = { args: ["--headless=new", "--no-sandbox", "--enable-unsafe-swiftshader", "--window-size=1000,700"], ...(CHROME ? { binary: CHROME } : {}) };
  const alwaysMatch = { browserName: name, ...(chrome ? { "goog:chromeOptions": options } : {}) };
  let session;
  for (let i = 0; !session; i++) {
    await pause(1000);
    session = await call("POST", "", { capabilities: { alwaysMatch } }).catch((e) => {
      if (i > 20) throw e;
    });
  }
  const id = `/${session.sessionId}`;
  await call("POST", `${id}/timeouts`, { script: 120000, pageLoad: 120000 });
  const element = async (css) => Object.values(await call("POST", `${id}/element`, { using: "css selector", value: css }))[0];
  const page = {
    go: (url) => call("POST", `${id}/url`, { url }),
    click: async (css) => call("POST", `${id}/element/${await element(css)}/click`, {}),
    write: async (css, text) => call("POST", `${id}/element/${await element(css)}/value`, { text }),
    // Corre `fn` en la página, con un solo dato, y espera si devuelve una promesa
    run: async (fn, data = null) => {
      const script = `const [data, done] = arguments; Promise.resolve().then(() => (${fn})(data)).then((v) => done({ v }), (e) => done({ e: String(e) }))`;
      const { v, e } = await call("POST", `${id}/execute/async`, { script, args: [data] });
      if (e) throw new Error(e);
      return v;
    },
    // Segundos hasta que `fn` dé verdadero en la página, o null
    until: async (fn, seconds, data) => {
      const start = Date.now();
      while (Date.now() - start < seconds * 1000) {
        if (await page.run(fn, data).catch(() => false)) return (Date.now() - start) / 1000;
        await pause(300);
      }
      return null;
    },
    close: async () => {
      await call("DELETE", id).catch(() => {});
      driver.kill();
    },
  };
  return page;
}

const state = () => document.getElementById("roomstate").textContent.replace(/\n/g, " / ");
const connected = () => document.getElementById("roomstate").textContent.startsWith("✅");

// Arranca el juego de prueba. Devuelve cuánto tardó, o null
async function start(page, url) {
  await page.go(url);
  if ((await page.until(() => !document.getElementById("start").hidden, 120)) === null) return null;
  await page.click("#start");
  const seconds = await page.until(() => /\d fps/.test(document.getElementById("fps").textContent), 120);
  // Las líneas de esta prueba se juntan aparte, y se cuentan los cortes (volver a la sala lleva menos de lo que se tarda en
  // mirar); lo demás sigue su camino
  await page.run(() => {
    const { onLine, onState, connected } = window.__room;
    let was = connected;
    window.__got = [];
    window.__cuts = 0;
    const long = (window.__long = { got: 0, silence: 0, pings: [], servers: {} });
    let at = 0;
    window.__room.onLine = (line) => {
      if (line.startsWith("prueba ")) return window.__got.push(Number(line.split(" ")[1]));
      if (!line.startsWith("larga ")) return onLine(line);
      const now = performance.now();
      if (long.got++) long.silence = Math.max(long.silence, now - at);
      at = now;
    };
    window.__room.onState = (s) => {
      if (was && !s.connected) window.__cuts++;
      was = s.connected;
      if (s.ping) long.pings.push(s.ping);
      onState(s);
    };
  });
  return seconds;
}

// Un rato largo jugando seguido: si algún servidor frena o corta después de un tiempo, se ve acá
async function play(page, minutes) {
  const total = Math.round((minutes * 60000) / EACH);
  await page.run(
    ([n, each]) => {
      let i = 0;
      const timer = setInterval(() => (i++ < n ? window.__room.sendLine(`larga ${"relleno ".repeat(6)}`) : clearInterval(timer)), each);
      // Por el puente, cuántos paquetes trae cada servidor (lo repetido se descarta después)
      const { conn } = window.__room;
      const { incoming } = conn;
      const { servers } = window.__long;
      if (conn.links) {
        conn.incoming = (link, box) => {
          servers[link.host] = (servers[link.host] || 0) + 1;
          incoming.call(conn, link, box);
        };
      }
    },
    [total, EACH],
  );
  await pause(minutes * 60000);
  await page.until((n) => window.__long.got >= n, 45, total);
  const r = await page.run(() => {
    const cuts = window.__cuts;
    window.__cuts = 0;
    return { ...window.__long, cuts };
  });
  const pings = r.pings.sort((a, b) => a - b);
  const servers = Object.entries(r.servers).map(([host, n]) => ` · ${host}: ${n}`);
  report(r.got === total && !r.cuts, `${minutes} minuto(s) seguidos: llegaron ${r.got} de ${total} líneas · cortes: ${r.cuts} · la pausa más larga, ${(r.silence / 1000).toFixed(1)} s · demora entre ${pings[0]} y ${pings.at(-1)} ms (la del medio, ${pings[pings.length >> 1]})${servers.join("")}`);
}

async function panel(page) {
  await page.click("#emubtn");
  await page.click("#emuroom");
}

// Lo que anotó la página sobre la sala (Safari no deja leer la consola desde afuera)
async function log(page) {
  const text = await page.run(() => {
    document.getElementById("logrefresh").click();
    return document.getElementById("logtext").value;
  });
  const now = text.split("=== Esta sesión ===").pop();
  return now.split("\n").filter((l) => /\[online\]|ERROR|❌|promesa rechazada/.test(l) && !/\[ERROR\] \[|libretro ERROR/.test(l));
}

const server = await servir(dist, Number(PUERTO));
const page = await browser();
try {
  let url = `http://localhost:${PUERTO}/play.html?game=prueba${SALAS ? "&salas=" + SALAS : ""}${DIRECTO === "0" ? "&directo=0" : ""}${PUENTE ? "&puente=" + PUENTE : ""}`;
  await page.go(url);
  report(null, `${role}: ${await page.run(() => navigator.userAgent.replace(/^.*\) /, ""))} · sala ${CODE}`);
  // Safari no tiene disco privado en las ventanas que maneja un programa: ahí el juego va en la memoria
  const disk = await page.run(async () => !!(await navigator.storage.getDirectory()).getDirectoryHandle("online-prueba", { create: true })).catch(() => false);
  if (!disk) url += "&opfs=0";
  const seconds = await start(page, url);
  await pause(4000);
  const fps = await page.run(() => document.getElementById("fps").textContent);
  report(seconds !== null, `el juego arranca con el motor con hilos${seconds === null ? `: ${await page.run(() => document.getElementById("status").textContent.replace(/\n/g, " "))}` : ` en ${seconds.toFixed(1)} s · ${fps}`}${disk ? "" : " · sin disco privado"}`);

  if (host) await page.run((code) => localStorage.setItem("online-sala-propia", code), CODE);
  await panel(page);
  if (host) await page.click("#roomcreate");
  else {
    await page.write("#joincode", CODE);
    await page.click("#roomjoin");
  }
  const met = await page.until(connected, OTHER_ARRIVES);
  if (met === null) throw new Error(`no se conectaron: ${await page.run(state)}`);
  await page.run((n) => {
    let i = 0;
    const timer = setInterval(() => (i < n ? window.__room.sendLine(`prueba ${i++} ${"relleno ".repeat(8)}`) : clearInterval(timer)), 66);
  }, LINES);
  const all = await page.until((n) => window.__got.length >= n, 40, LINES);
  const got = await page.run(() => ({ n: window.__got.length, sorted: window.__got.every((v, i) => v === i) }));
  report(true, `conectados · ${await page.run(state)}`);
  report(all !== null && got.sorted, `llegaron ${got.n} de ${LINES} líneas del otro${got.sorted ? "" : ", desordenadas"}`);
  const delays = await page.run(() => window.__onlineMeasure(false, 10));
  report(delays?.length === 10, `mensajes entre la página y el juego: ${delays?.length ? `${delays.length} de 10, ${Math.max(...delays)} ms el peor` : "no contesta"}`);
  await play(page, Number(MINUTOS));
  (await log(page)).forEach((l) => console.log("   " + l.slice(0, 260)));

  if (host) {
    const gone = await page.until(() => window.__cuts > 0, 120);
    report(gone !== null, "cuando el otro recarga la página se entera");
    const back = await page.until(connected, 180);
    report(back !== null, `y el otro vuelve solo a la sala${back === null ? `: ${await page.run(state)}` : ""}`);
    const left = await page.until(() => /salió de la sala/.test(document.getElementById("roomstate").textContent), 60);
    report(left !== null, `cuando el otro sale de la sala se entera${left === null ? `: ${await page.run(state)}` : ""}`);
  } else {
    await pause(12000); // (que el otro termine de contar)
    const again = await start(page, url);
    const back = await page.until(connected, 120);
    report(again !== null && back !== null, `recarga: vuelve a arrancar${again === null ? " ❌" : ` en ${again.toFixed(1)} s`} y a la sala${back === null ? `: ${await page.run(state)}` : " sin tocar nada"}`);
    await pause(5000);
    await panel(page);
    await page.click("#roomleave");
    await pause(2000);
  }
  (await log(page)).slice(-12).forEach((l) => console.log("   " + l.slice(0, 260)));
} catch (e) {
  report(false, String(e.message || e).split("\n")[0]);
  await log(page).then((l) => l.forEach((t) => console.log("   " + t.slice(0, 260))), () => {});
}
await page.close();
server.close();
console.log("\n==================== RESUMEN ====================\n" + results.join("\n"));
process.exit(0);
