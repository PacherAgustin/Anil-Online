// Prueba de la sala cooperativa con los servicios REALES, los que usan los jugadores. Corre en el CI: la red de las sesiones
// no deja pasar WebSocket. Dos páginas entran a la misma sala, se rechaza a un tercero y cada una vuelve sola después de
// recargar o de un corte que el otro no nota. Después, con una red que no permite la conexión directa: por el puente (bridge.js) y por cada servidor suyo. Y
// sin llegar al servidor de encuentro de PeerJS, los dos o uno solo.
// Uso: node scripts/sala.mjs dist   (requiere el paquete "playwright" y sus navegadores; con SALAS=9000 y PUENTE=9001,9002
// usa un PeerServer y servidores MQTT de esta máquina)
import { chromium, devices, webkit } from "playwright";
import { servir } from "./servir.mjs";

const PORT = 8124;
const { SALAS, PUENTE } = process.env;
const PAGE = `http://localhost:${PORT}/play.html?game=prueba${SALAS ? "&salas=" + SALAS : ""}${PUENTE ? "&puente=" + PUENTE : ""}`;
const INDIRECT = "directo=0"; // como en una red que no permite la conexión directa
const NO_MEETING = "salas=1"; // no hay nadie en ese puerto: como si el servidor de encuentro estuviera caído
const server = await servir(process.argv[2] || "dist", PORT);
const results = [];
const report = (mark, text) => {
  console.log(`RESULTADO ${mark} ${text}`);
  results.push(`${mark} ${text}`);
};

// Una página que deja de contestar no puede trabar la prueba entera: pasado ese tiempo se anota en qué quedó y se sigue
async function within(seconds, title, work) {
  const at = { step: "" };
  let timer;
  const late = new Promise((done) => {
    timer = setTimeout(() => done(report("❌", `${title}: sin terminar a los ${seconds} s${at.step && ` (lo último: ${at.step})`}`)), seconds * 1000);
  });
  await Promise.race([work(at), late]);
  clearTimeout(timer);
}

const state = (page) => page.evaluate(() => document.getElementById("roomstate").textContent.replace(/\n/g, " / "));

async function openPanel(page) {
  await page.click("#emubtn");
  await page.click("#emuroom");
}

async function newPlayer(browser, name, query = "") {
  const context = await browser.newContext({ viewport: { width: 844, height: 390 } });
  const page = await context.newPage();
  page.on("console", (m) => /\[online\]/.test(m.text()) && console.log(`   ${name}: ${m.text()}`));
  page.on("pageerror", (e) => console.log(`   ${name}: ERROR ${e.message}`));
  const url = new URL(PAGE);
  new URLSearchParams(query).forEach((value, key) => url.searchParams.set(key, value));
  await page.goto(url.href);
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
  if ((await until(host, /Esperando a tu amigo|No se pudo llegar|no responde/, 20)) === null) return { error: `la sala no se abrió: ${await state(host)}` };
  const code = await host.textContent("#roomcode");
  await guest.fill("#joincode", code);
  await guest.click("#roomjoin");
  const seconds = await until(guest, /Conectado/);
  if (seconds === null || (await until(host, /Conectado/, 5)) === null) return { error: `no se conectaron: ${await state(guest)}` };
  await guest.waitForTimeout(4500); // (la demora se mide cada 2 s)
  return { code, seconds, ping: /Demora: (\d+) ms/.exec(await state(guest))?.[1] };
}

// Como cuando el teléfono del que entró pasa de wifi a datos: su conexión queda muda, sin que el otro se entere, y vuelve
// enseguida. El que creó la sala tiene que reconocerlo, en vez de rechazarlo por estar completa
async function comeBack(guest, limit, indent = "") {
  await guest.evaluate(() => {
    const room = window.__room;
    room.conn.close = room.conn.send = () => {};
    room.lost("prueba");
  });
  const seconds = await until(guest, /Conectado/, 60);
  report(seconds !== null && seconds < limit ? "✅" : "❌", `${indent}al que entró se le corta sin aviso y vuelve${seconds === null ? `: ${await state(guest)}` : ` en ${seconds.toFixed(1)} s`}`);
}

// Lo mismo con el que creó la sala: además se le corta la del servidor de encuentro, donde la sala sigue figurando abierta
async function hostComesBack(host, limit) {
  await host.evaluate(() => {
    const { conn, peer } = window.__room;
    conn.close = conn.send = () => {};
    conn.removeAllListeners("data");
    const ws = peer.socket._socket;
    ws.close = () => {};
    ws.onclose({});
  });
  const noticed = await until(host, /^(?!✅)/, 30);
  const seconds = await until(host, /^✅/, 120);
  const all = (noticed ?? 30) + (seconds ?? 120);
  report(noticed !== null && all < limit ? "✅" : "❌", `al que creó la sala se le corta sin aviso y vuelve${seconds === null ? `: ${await state(host)}` : ` en ${all.toFixed(1)} s`}`);
}

// Los dos se mandan `n` líneas al ritmo del juego (unas 15 por segundo). Devuelve cuántas llegaron a cada uno, y si en orden
async function traffic(pages, n = 150) {
  for (const p of pages) await p.evaluate(() => (window.__room.onLine = (line) => (window.__got ??= []).push(line)));
  const send = (n) => {
    let i = 0;
    const timer = setInterval(() => (i < n ? window.__room.sendLine(`${i++} ${"prueba ".repeat(8)}`) : clearInterval(timer)), 66);
  };
  for (const p of pages) await p.evaluate(send, n);
  await pages[0].waitForTimeout(n * 66 + 4000);
  const count = () => {
    const got = (window.__got || []).map((line) => Number(line.split(" ")[0]));
    return got.length + (got.every((v, i) => v === i) ? "" : " (desordenadas)");
  };
  return Promise.all(pages.map((p) => p.evaluate(count)));
}

// Chat: lo que escribe uno le aparece al otro sobre el juego y queda en el historial de los dos. Y lo que se escribe durante un
// corte llega cuando vuelve la conexión, una sola vez
async function chat(host, guest, indent = "") {
  const say = async (page, text) => {
    await page.click("#chatbtn");
    await page.fill("#chattext", text);
    await page.click("#chatsend");
    await page.click("#chatclose");
  };
  const pops = (page, text) => page.waitForFunction((t) => document.getElementById("chatpops").textContent.includes(t), text, { timeout: 30000 }).then(() => true, () => false);
  const history = async (page) => {
    await page.click("#chatbtn");
    const list = await page.evaluate(() => [...document.querySelectorAll("#chatlist > div")].map((d) => `${d.className}: ${d.querySelector("span").textContent}${/⏳/.test(d.textContent) ? " (sin entregar)" : ""}`));
    await page.click("#chatclose");
    return list.join(" | ");
  };
  await guest.evaluate(() => document.getElementById("roompanel").hidden || document.getElementById("roomclose").click());
  await host.evaluate(() => document.getElementById("roompanel").hidden || document.getElementById("roomclose").click());
  await say(host, "¿Vamos al Bosque Verde? ñandú 🙂");
  const first = await pops(guest, "¿Vamos al Bosque Verde? ñandú 🙂");
  await say(guest, "Dale");
  const second = await pops(host, "Dale");
  await guest.evaluate(() => {
    const room = window.__room;
    room.conn.close = room.conn.send = () => {};
    room.lost("prueba");
  });
  await say(guest, "se me cortó");
  const third = await pops(host, "se me cortó");
  const texts = ["¿Vamos al Bosque Verde? ñandú 🙂", "Dale", "se me cortó"];
  const want = [["mine", "theirs", "theirs"], ["theirs", "mine", "mine"]].map((who) => texts.map((t, i) => `${who[i]}: ${t}`).join(" | "));
  // Las confirmaciones: por el puente, si se pierde algo se vuelve a pedir, y tarda unos segundos
  let lists;
  for (let i = 0; i < 10; i++) {
    await host.waitForTimeout(1000);
    lists = [await history(host), await history(guest)];
    if (lists.every((l, k) => l === want[k])) break;
  }
  const ok = first && second && third && lists[0] === want[0] && lists[1] === want[1];
  report(ok ? "✅" : "❌", `${indent}chat: ${ok ? "ida y vuelta, y lo escrito durante un corte llegó una vez" : `${[first, second, third]} · ${lists.join(" ‖ ")}`}`);
}

// «Emulador → Controles», sin sala ni juego: cambiar una tecla y un botón del mando (de mentira), el tamaño de los botones de
// la pantalla y esconderlos. Todo tiene que quedar guardado al recargar y poder volver a lo de siempre
const controls = (title, browser, options) =>
  within(120, `«Controles» en ${title}`, async (at) => {
    const wrong = [];
    const check = (what, ok) => {
      at.step = what;
      ok || wrong.push(what);
    };
    const context = await browser.newContext(options);
    await context.addInitScript(() => {
      const pads = [];
      navigator.getGamepads = () => pads;
      window.__pad = () => {
        const pad = { id: "Xbox 360 Controller (STANDARD GAMEPAD)", index: 0, connected: true, mapping: "standard", axes: [0, 0, 0, 0], buttons: Array.from({ length: 17 }, () => ({ pressed: false, value: 0 })) };
        pads[0] = pad;
        const event = new Event("gamepadconnected");
        event.gamepad = pad;
        window.dispatchEvent(event);
        return pad;
      };
    });
    try {
      const page = await context.newPage();
      page.on("pageerror", (e) => /Wake Lock/i.test(e.message) || wrong.push(e.message));
      await page.goto(PAGE);
      const open = async (view) => {
        await page.click("#emubtn");
        await page.click("#emuctrl");
        if (view) await page.click(view);
      };
      const row = (name) => page.locator(".ctrlrow").filter({ hasText: name }).first();
      const chip = (name, text) => row(name).getByRole("button", { name: text, exact: true });
      const text = (name) => row(name).locator(".ctrlchips").textContent();
      const again = async (view) => {
        await page.reload();
        await open(view);
      };

      await open("#ctrlkeys");
      await chip("Aceptar", "C").click();
      await page.keyboard.press("KeyJ");
      check("cambiar una tecla", (await text("Aceptar")).startsWith("JEnter"));
      await again("#ctrlkeys");
      check("la tecla queda guardada", (await text("Aceptar")).startsWith("JEnter"));
      await page.click("#ctrlreset");
      check("volver a las teclas de siempre", (await text("Aceptar")).startsWith("CEnter"));
      await page.click("#ctrlback");

      await page.click("#ctrlpad");
      await page.evaluate(() => (window.pad = window.__pad()));
      await chip("Aceptar", "B").click();
      await page.evaluate(() => (window.pad.buttons[0] = { pressed: true, value: 1 }));
      await page.waitForTimeout(300);
      await page.evaluate(() => (window.pad.buttons[0] = { pressed: false, value: 0 }));
      check(`cambiar un botón del mando (${await text("Aceptar")})`, (await text("Aceptar")).startsWith("A"));
      await again("#ctrlpad");
      check("el botón del mando queda guardado", (await text("Aceptar")).startsWith("A"));
      await page.click("#ctrlreset");
      await page.click("#ctrlback");

      const box = (id) => page.evaluate((i) => (({ left, top, right, bottom, width }) => ({ left, top, right, bottom, width }))(document.getElementById(i).getBoundingClientRect()), id);
      const size = (id, value) => page.locator(`[data-size=${id}]`).fill(String(value));
      const { width, height } = page.viewportSize();
      const inside = (b) => b.left >= -1 && b.top >= -1 && b.right <= width + 1 && b.bottom <= height + 1;
      await page.click("#ctrlsize");
      const before = await box("dpad");
      await size("dpad", 130);
      await size("actions", 130);
      const after = await box("dpad");
      check(`agrandar la cruceta (${before.width} → ${after.width})`, Math.abs(after.width / before.width - 1.3) < 0.03);
      check("los botones agrandados entran en la pantalla", [after, await box("actions"), await box("keys")].every(inside));
      await again("#ctrlsize");
      check("el tamaño queda guardado", Math.abs((await box("dpad")).width - after.width) < 1);
      await page.click("#ctrlsizereset");
      check("volver al tamaño de siempre", Math.abs((await box("dpad")).width - before.width) < 1);
      await page.click("#ctrlback");

      await page.click("#ctrlhide");
      await again();
      check("esconder los botones", /Mostrar/.test(await page.textContent("#ctrlhide")));
      await page.click("#ctrlhide");
      await again();
      check("volver a mostrarlos", /Esconder/.test(await page.textContent("#ctrlhide")));
      await page.click("#ctrlback");

      const me = async () => {
        await page.click("#emubtn");
        await page.click("#emume");
      };
      await me();
      await page.click('#mecolors [title="Celeste"]');
      check("el color del nombre se ve en la muestra", /28, 158, 232/.test(await page.evaluate(() => getComputedStyle(document.getElementById("mename")).textShadow)));
      const hats = await page.evaluate(() =>
        [...document.querySelectorAll("#mehats canvas, #mepokehats canvas")].filter((c) => c.getContext("2d").getImageData(0, 0, c.width, c.height).data.some((v) => v)).length,
      );
      check(`se ven los dibujos de los gorros (${hats})`, hats === 31);
      await page.click('#mepokehats button:has-text("Pikachu")');
      await page.click('#meshirts [title="Verde"]');
      await page.reload();
      await page.waitForSelector("#emubtn");
      await me();
      check("el color del nombre queda guardado", (await page.getAttribute('#mecolors [aria-pressed="true"]', "title")) === "Celeste");
      const worn = await page.evaluate(() => ["mehats", "mepokehats", "meshirts", "mepants"].map((id) => [...document.querySelectorAll(`#${id} [aria-pressed="true"]`)].map((b) => b.title || b.textContent).join()).join("|"));
      check(`el disfraz queda guardado (${worn})`, worn === "|Pikachu|Verde|Original");
    } catch (e) {
      wrong.push(String(e.message || e).split("\n")[0]);
    }
    await context.close();
    report(wrong.length ? "❌" : "✅", `«Controles» en ${title}: ${wrong.length ? wrong.join(" · ") : "teclas, mando, tamaños, esconder los botones, color del nombre y disfraz"}`);
  });

// `query`: para los dos, o [el que crea, el que entra]
const pair = async (title, hostBrowser, guestBrowser, more, query, before) => {
  const [forHost, forGuest] = [query].flat().length === 2 ? query : [query, query];
  console.log(`\n==================== ${title} ====================`);
  await within(240, title, async () => {
    try {
      const host = await newPlayer(hostBrowser, "crea", forHost);
      const guest = await newPlayer(guestBrowser, "entra", forGuest);
      await before?.(host, guest);
      const c = await connect(host, guest);
      if (c.error) return report("❌", `${title}: ${c.error}`);
      report("✅", `${title}: conectados en ${c.seconds.toFixed(1)} s · demora ${c.ping} ms`);
      await more?.(host, guest, c.code);
      await host.context().close();
      await guest.context().close();
    } catch (e) {
      report("❌", `${title}: ${String(e.message || e).split("\n")[0]}`);
    }
  });
};

// Sin esta opción Chromium esconde la dirección local y dos páginas de la misma máquina pueden no encontrarse
const chrome = await chromium.launch({ args: ["--disable-features=WebRtcHideLocalIpsWithMdns"] });
const phone = ({ defaultBrowserType, ...options }) => options;
await controls("Chromium, en la compu", chrome, { viewport: { width: 1280, height: 720 } });
await controls("Chromium, en un Android", chrome, phone(devices["Pixel 7 landscape"]));
await pair("Chromium con Chromium", chrome, chrome, async (host, guest, code) => {
  const third = await newPlayer(chrome, "tercero");
  await third.fill("#joincode", code);
  await third.click("#roomjoin");
  const refused = await until(third, /ya tiene dos jugadores/, 25);
  const still = /Conectado/.test(await state(host));
  report(refused !== null && still ? "✅" : "❌", `un tercero no entra${refused === null ? `: ${await state(third)}` : ""}${still ? "" : " · y se cortó a los que estaban"}`);
  await third.context().close();

  await chat(host, guest);
  await comeBack(guest, 7);
  await hostComesBack(host, 25);
  for (const [name, page] of [["el que entró", guest], ["el que creó la sala", host]]) {
    await page.reload();
    const back = await until(page, /Conectado/, 60);
    report(back !== null ? "✅" : "❌", `${name} recarga la página y vuelve solo a la sala${back === null ? `: ${await state(page)}` : ` en ${back.toFixed(1)} s`}`);
  }
  await openPanel(guest);
  await guest.click("#roomleave");
  await guest.reload();
  await guest.waitForTimeout(3000);
  const out = await guest.evaluate(() => !document.getElementById("roomsetup").hidden);
  report(out ? "✅" : "❌", "si sale de la sala y recarga, no vuelve a entrar");
  await guest.goto(`http://localhost:${PORT}/index.html#sala=${code}`);
  await guest.waitForSelector("#invited", { state: "visible", timeout: 10000 });
  await guest.goto(PAGE);
  const came = await until(guest, /Conectado/, 30);
  report(came !== null ? "✅" : "❌", `con el enlace de la invitación entra sin escribir nada${came === null ? `: ${await state(guest)}` : ` en ${came.toFixed(1)} s`}`);
});

// Por el puente. `servers`: solo por esos, para saber cómo anda cada uno. Devuelve los que usó
async function throughBridge(title, hostBrowser, guestBrowser, servers) {
  let used = [];
  const only = (page) => servers && page.evaluate((list) => (window.__room.bridges = list), servers);
  await pair(
    title,
    hostBrowser,
    guestBrowser,
    async (host, guest) => {
      const links = () => guest.evaluate(() => window.__room.conn.links.map((l) => [l.url, l.met]));
      const got = await traffic([host, guest]);
      const list = got.every((n) => n === "150") ? await links() : [];
      report(list.length ? "✅" : "❌", `   llegaron ${got.join(" y ")} de 150 líneas${list.map(([url, met]) => ` · ${met ? "✓" : "✗"} ${url}`).join("")}`);
      used = list.map(([url]) => url);
      if (!servers) await chat(host, guest, "   ");
      await comeBack(guest, servers ? 20 : 15, "   "); // (alguno solo tarda 7 s en atender, y hace falta dos veces)
      await host.reload(); // (el otro se tiene que enterar enseguida)
      const seconds = await until(guest, /^(?!✅)/, 15);
      report(seconds !== null && seconds < 5 ? "✅" : "❌", `   si uno se va, el otro se entera en ${seconds?.toFixed(1) ?? "más de 15"} s`);
    },
    INDIRECT,
    (host, guest) => Promise.all([only(host), only(guest)]),
  );
  return used;
}
const used = await throughBridge("Sin conexión directa, por el puente", chrome, chrome);
for (const url of used) await throughBridge(`Sin conexión directa, solo por ${new URL(url).host}`, chrome, chrome, [url]);

for (const [who, query] of [["ninguno de los dos llega", NO_MEETING], ["no llega el que crea", [NO_MEETING, ""]], ["no llega el que entra", ["", NO_MEETING]]])
  await pair(`Sin el servidor de encuentro (${who})`, chrome, chrome, undefined, query);

const safari = await webkit.launch().catch((e) => console.log("WebKit no arrancó:", e.message.split("\n")[0]));
if (safari) {
  for (const [title, device] of [["parado", "iPhone 14 Plus"], ["acostado", "iPhone 14 Plus landscape"]]) await controls(`WebKit, en un iPhone ${title}`, safari, phone(devices[device]));
  let rtc;
  await within(60, "WebKit: abrir la página", async () => {
    const probe = await (await safari.newContext()).newPage();
    await probe.goto(PAGE);
    rtc = await probe.evaluate(() => typeof RTCPeerConnection);
  });
  if (rtc === "undefined") {
    report("➖", "WebKit con Chromium: el WebKit de estas pruebas no trae WebRTC (el Safari del iPhone sí), no se puede probar acá");
  } else {
    await pair("WebKit (crea) con Chromium (entra)", safari, chrome);
    await pair("Chromium (crea) con WebKit (entra)", chrome, safari);
    await throughBridge("Sin conexión directa, por el puente, WebKit (crea) con Chromium (entra)", safari, chrome);
  }
}
console.log("\n==================== RESUMEN ====================\n" + results.join("\n"));
process.exit(0); // (cierra los navegadores y el servidor, contesten o no)
