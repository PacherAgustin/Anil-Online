// Prueba de la sala de a dos con el servicio REAL de PeerJS, el que usan los jugadores. Corre en el CI: la red de las
// sesiones no deja pasar WebSocket. Dos páginas entran a la misma sala, se rechaza a un tercero y una vuelve a entrar
// después de recargar. Además mira si anda el servidor que reenvía (TURN) cuando la red no permite la conexión directa.
// Uso: node scripts/sala.mjs dist   (requiere el paquete "playwright" y sus navegadores; con SALAS=9000 usa un PeerServer local)
import { chromium, webkit } from "playwright";
import { servir } from "./servir.mjs";

const PORT = 8124;
const PAGE = `http://localhost:${PORT}/play.html?game=prueba${process.env.SALAS ? "&salas=" + process.env.SALAS : ""}`;
const server = await servir(process.argv[2] || "dist", PORT);
const results = [];
const report = (mark, text) => {
  console.log(`RESULTADO ${mark} ${text}`);
  results.push(`${mark} ${text}`);
};

const state = (page) => page.evaluate(() => document.getElementById("roomstate").textContent.replace(/\n/g, " / "));

async function openPanel(page) {
  await page.click("#emubtn");
  await page.click("#emuroom");
}

async function newPlayer(browser, name) {
  const context = await browser.newContext({ viewport: { width: 844, height: 390 } });
  // Para probar después el reenvío con la misma configuración que usa la sala
  await context.addInitScript(() => {
    const Real = window.RTCPeerConnection;
    if (!Real) return;
    window.RTCPeerConnection = class extends Real {
      constructor(config, ...rest) {
        super(config, ...rest);
        window.__rtcConfig ??= config;
      }
    };
  });
  const page = await context.newPage();
  page.on("console", (m) => /\[online\]/.test(m.text()) && console.log(`   ${name}: ${m.text()}`));
  page.on("pageerror", (e) => console.log(`   ${name}: ERROR ${e.message}`));
  await page.goto(PAGE);
  await openPanel(page);
  return page;
}

// Segundos hasta que el estado de la sala diga `re`, o null si no pasa
async function until(page, re, seconds = 45) {
  const start = Date.now();
  while (Date.now() - start < seconds * 1000) {
    if (re.test(await state(page))) return (Date.now() - start) / 1000;
    await page.waitForTimeout(100);
  }
  return null;
}

async function connect(host, guest) {
  await host.click("#roomcreate");
  if ((await until(host, /Esperando a tu amigo/, 20)) === null) return { error: `la sala no se abrió: ${await state(host)}` };
  const code = await host.textContent("#roomcode");
  await guest.fill("#joincode", code);
  await guest.click("#roomjoin");
  const seconds = await until(guest, /Conectado/);
  if (seconds === null || (await until(host, /Conectado/, 5)) === null) return { error: `no se conectaron: ${await state(guest)}` };
  await guest.waitForTimeout(4500); // (la demora se mide cada 2 s)
  return { code, seconds, ping: /Demora: (\d+) ms/.exec(await state(guest))?.[1] };
}

// ¿Pasan datos entre dos conexiones que solo pueden usar el servidor de reenvío? Devuelve la ida y vuelta en ms, o null
const relayTrip = (page) =>
  page.evaluate(async () => {
    const config = { ...window.__rtcConfig, iceTransportPolicy: "relay" };
    const [a, b] = [new RTCPeerConnection(config), new RTCPeerConnection(config)];
    a.onicecandidate = (e) => e.candidate && b.addIceCandidate(e.candidate);
    b.onicecandidate = (e) => e.candidate && a.addIceCandidate(e.candidate);
    b.ondatachannel = ({ channel }) => (channel.onmessage = (e) => channel.send(e.data));
    const channel = a.createDataChannel("prueba");
    const trip = new Promise((resolve) => {
      let sent = 0;
      channel.onopen = () => {
        sent = performance.now();
        channel.send("hola");
      };
      channel.onmessage = () => resolve(Math.round(performance.now() - sent));
      setTimeout(() => resolve(null), 25000);
    });
    await a.setLocalDescription(await a.createOffer());
    await b.setRemoteDescription(a.localDescription);
    await b.setLocalDescription(await b.createAnswer());
    await a.setRemoteDescription(b.localDescription);
    const ms = await trip;
    a.close();
    b.close();
    return ms;
  });

// Cada servidor de reenvío por separado: cuánto tarda en dar una dirección, qué error da y si pasan datos.
// Open Relay (de Metered) usa la clave compartida que publica para programas libres: usuario = vencimiento, contraseña = HMAC.
const relayList = (page) =>
  page.evaluate(async () => {
    const enc = new TextEncoder();
    const user = Math.floor(Date.now() / 1000) + 86400 + ":anil";
    const key = await crypto.subtle.importKey("raw", enc.encode("openrelayprojectsecret"), { name: "HMAC", hash: "SHA-1" }, false, ["sign"]);
    const pass = btoa(String.fromCharCode(...new Uint8Array(await crypto.subtle.sign("HMAC", key, enc.encode(user)))));
    const list = [];
    for (const h of ["eu-0", "us-0"]) for (const t of ["udp", "tcp"]) list.push([`turn:${h}.turn.peerjs.com:3478?transport=${t}`, "peerjs", "peerjsp"]);
    for (const port of [80, 443]) for (const t of ["udp", "tcp"]) list.push([`turn:staticauth.openrelay.metered.ca:${port}?transport=${t}`, user, pass]);
    list.push(["turns:staticauth.openrelay.metered.ca:443?transport=tcp", user, pass]);
    for (const [port, t] of [[80, "udp"], [443, "tcp"]]) list.push([`turn:openrelay.metered.ca:${port}?transport=${t}`, "openrelayproject", "openrelayproject"]);
    const one = async ([urls, username, credential]) => {
      const config = { iceServers: [{ urls, username, credential }], iceTransportPolicy: "relay" };
      const [a, b] = [new RTCPeerConnection(config), new RTCPeerConnection(config)];
      const start = performance.now();
      const found = [];
      const errors = new Set();
      a.onicecandidate = (e) => {
        if (!e.candidate?.candidate) return;
        found.push(Math.round(performance.now() - start));
        b.addIceCandidate(e.candidate);
      };
      b.onicecandidate = (e) => e.candidate?.candidate && a.addIceCandidate(e.candidate);
      a.onicecandidateerror = (e) => errors.add(`${e.errorCode} ${e.errorText}`);
      b.ondatachannel = ({ channel }) => (channel.onmessage = (e) => channel.send(e.data));
      const channel = a.createDataChannel("prueba");
      const trip = new Promise((resolve) => {
        const trips = [];
        let sent = 0;
        const again = () => ((sent = performance.now()), channel.send("hola"));
        channel.onopen = again;
        channel.onmessage = () => (trips.push(Math.round(performance.now() - sent)) < 5 ? again() : resolve(trips));
        setTimeout(() => resolve(trips), 20000);
      });
      await a.setLocalDescription(await a.createOffer());
      await b.setRemoteDescription(a.localDescription);
      await b.setLocalDescription(await b.createAnswer());
      await a.setRemoteDescription(b.localDescription);
      const trips = await trip;
      const total = Math.round(performance.now() - start);
      a.close();
      b.close();
      return { urls, found, errors: [...errors], trips, total };
    };
    return Promise.all(list.map(one));
  });

const pair = async (title, hostBrowser, guestBrowser, more) => {
  console.log(`\n==================== ${title} ====================`);
  try {
    const host = await newPlayer(hostBrowser, "crea");
    const guest = await newPlayer(guestBrowser, "entra");
    const c = await connect(host, guest);
    if (c.error) return report("❌", `${title}: ${c.error}`);
    report("✅", `${title}: conectados en ${c.seconds.toFixed(1)} s · demora ${c.ping} ms`);
    await more?.(host, guest, c.code);
    await host.context().close();
    await guest.context().close();
  } catch (e) {
    report("❌", `${title}: ${String(e.message || e).split("\n")[0]}`);
  }
};

// Sin esta opción Chromium esconde la dirección local y dos páginas de la misma máquina pueden no encontrarse
const chrome = await chromium.launch({ args: ["--disable-features=WebRtcHideLocalIpsWithMdns"] });
await pair("Chromium con Chromium", chrome, chrome, async (host, guest, code) => {
  const third = await newPlayer(chrome, "tercero");
  await third.fill("#joincode", code);
  await third.click("#roomjoin");
  const refused = await until(third, /ya tiene dos jugadores/, 25);
  const still = /Conectado/.test(await state(host));
  report(refused !== null && still ? "✅" : "❌", `un tercero no entra${refused === null ? `: ${await state(third)}` : ""}${still ? "" : " · y se cortó a los que estaban"}`);
  await third.context().close();

  await guest.reload();
  await openPanel(guest);
  await guest.click("#roomjoin");
  const back = await until(guest, /Conectado/, 60);
  report(back !== null ? "✅" : "❌", `vuelve a entrar después de recargar${back === null ? `: ${await state(guest)}` : ` en ${back.toFixed(1)} s`}`);

  for (const r of await relayList(guest)) {
    console.log(`   ${r.trips.length ? "✅" : "❌"} ${r.urls}: dirección ${r.found[0] ?? "—"} ms · ida y vuelta ${r.trips.join("/") || "—"} ms · total ${r.total} ms${r.errors.length ? " · " + r.errors.join(" | ") : ""}`);
  }
  const ms = await relayTrip(guest);
  report(ms !== null ? "✅" : "⚠️", ms !== null ? `servidor de reenvío: anda, ida y vuelta ${ms} ms` : "servidor de reenvío: no contesta (si la red de alguno no permite la conexión directa, no van a poder conectarse)");
});

const safari = await webkit.launch().catch((e) => console.log("WebKit no arrancó:", e.message.split("\n")[0]));
if (safari) {
  const probe = await (await safari.newContext()).newPage();
  await probe.goto(PAGE);
  if ((await probe.evaluate(() => typeof RTCPeerConnection)) === "undefined") {
    report("➖", "WebKit con Chromium: el WebKit de estas pruebas no trae WebRTC (el Safari del iPhone sí), no se puede probar acá");
  } else {
    await pair("WebKit (crea) con Chromium (entra)", safari, chrome);
    await pair("Chromium (crea) con WebKit (entra)", chrome, safari);
  }
  await safari.close();
}
await chrome.close();
server.close();
console.log("\n==================== RESUMEN ====================\n" + results.join("\n"));
