// Para elegir los servidores del puente (src/bridge.js): cuáles andan, cuánto demoran y dónde están. Con cada uno, dos jugadores
// se hablan sin parar, los dos desde esta máquina. En el CI se corre a pedido (la entrada `puentes` del workflow): la red de las
// sesiones no deja pasar WebSocket.
// Uso: node scripts/puentes.mjs <direcciones separadas por comas, o «todos» para los que usa la página>
// (MINUTOS es cuánto se hablan)
import { lookup } from "node:dns/promises";
import { connect } from "node:net";
import { Bridge, newBridge, SERVERS } from "../src/bridge.js";

const EACH = 100; // ms entre mensajes: más de lo que se manda jugando
const BIG = 50; // uno de cada tantos es de los más largos que se mandan (un combate entero)
const { MINUTOS = 1 } = process.env;
const total = Math.round((MINUTOS * 60000) / EACH);
const pause = (ms) => new Promise((r) => setTimeout(r, ms));
const middle = (list) => list.sort((a, b) => a - b)[list.length >> 1];

// Lo que tarda en ir y volver un paquete de acá al servidor
async function distance(host, port) {
  const times = [];
  for (let i = 0; i < 5; i++) {
    const start = performance.now();
    const ok = await new Promise((done) => {
      const socket = connect({ host, port, timeout: 5000 });
      const end = (value) => () => (socket.destroy(), done(value));
      socket.on("connect", end(true)).on("error", end(false)).on("timeout", end(false));
    });
    if (ok) times.push(performance.now() - start);
  }
  return times.length ? `${Math.round(middle(times))} ms` : "no contesta";
}

async function place(ip) {
  try {
    const r = await fetch(`https://ipinfo.io/${ip}/json`, { signal: AbortSignal.timeout(8000) });
    const { city, country, org } = await r.json();
    return [city, country, org].filter(Boolean).join(", ");
  } catch {
    return "?";
  }
}

async function audition(url) {
  const { hostname, host, port } = new URL(url);
  const ip = await lookup(hostname).then((r) => r.address, () => null);
  if (!ip) return `❌ ${host}: no existe`;
  const where = `${host} (${await place(ip)}; ida y vuelta ${await distance(ip, Number(port) || 443)})`;
  const keys = newBridge();
  const start = performance.now();
  const pair = [true, false].map((first) => new Bridge(keys, first, [url]));
  const got = pair.map(() => []);
  let cuts = 0;
  pair.forEach((b, i) => {
    b.on("data", (d) => got[i].push(performance.now() - Number(d.split(" ")[0])));
    const { gone } = b;
    b.gone = (link) => (cuts++, gone.call(b, link));
  });
  await Promise.race([pause(20000), Promise.all(pair.map((b) => new Promise((done) => b.on("open", done))))]);
  if (!pair.every((b) => b.open)) {
    pair.forEach((b) => b.close());
    return `❌ ${where}: no se encontraron`;
  }
  const met = ((performance.now() - start) / 1000).toFixed(1);
  for (let i = 0; i < total; i++) {
    pair.forEach((b) => b.send(`${performance.now()} ${"relleno ".repeat(i % BIG ? 6 : 1000)}`));
    await pause(EACH);
  }
  await pause(5000);
  pair.forEach((b) => b.close());
  const all = got.flat();
  const how = `se encontraron en ${met} s · llegaron ${all.length} de ${2 * total} · cortes ${cuts}`;
  return `${all.length === 2 * total && !cuts ? "✅" : "❌"} ${where}: ${how}` + (all.length ? ` · demora de uno a otro ${Math.round(middle(all))} ms, la mayor ${Math.round(all.at(-1))}` : "");
}

const asked = process.argv[2] || "todos";
const servers = asked === "todos" ? SERVERS : asked.split(",").map((s) => s.trim());
const results = await Promise.all(servers.map((url) => audition(url).catch((e) => `❌ ${url.replace(/\/\/.*@/, "//")}: ${e.message}`)));
console.log(`==================== RESUMEN ====================\n${results.join("\n")}`);
process.exit();
