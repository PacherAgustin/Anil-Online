// AÑIL ONLINE: «👥 Jugar de a dos» (en el menú «Emulador») y el paso de mensajes entre el juego y la sala.
import { Mailbox } from "./mailbox.js";
import { Room, newCode } from "./room.js";
import { onlineKey, cleanCode, invitation, CODE_LENGTH, FRIEND_CODE, ACTIVE_ROOM, WHO } from "./online.js";
import { stayAwake } from "./stay-awake.js";
import { setupChat } from "./chat.js";
import { tone } from "./tone.js";
import { setupMe, myColor, myOutfit, showSteps, showView } from "./me.js";
import { setupEmotes } from "./emotes.js";
import { setText } from "./ui.js";

const $ = (id) => document.getElementById(id);
const log = (t) => console.log("[online] " + t);
const MY_CODE = onlineKey("sala-propia"); // el que crea la sala usa siempre el mismo código
const BACK_WITHIN = 15 * 60000;
const GOOD_MS = 80; // hasta acá la demora se ve en verde
const BAD_MS = 300; // desde acá, en rojo

const store = {
  get(k) {
    try {
      return localStorage.getItem(k) || "";
    } catch {
      return "";
    }
  },
  set(k, v) {
    try {
      localStorage.setItem(k, v);
    } catch {
      /* sin localStorage: hay que volver a escribir el código */
    }
  },
};

// Con esto el que creó la sala reconoce a su amigo cuando vuelve
function whoAmI() {
  const id = crypto.randomUUID();
  try {
    if (!sessionStorage.getItem(WHO)) sessionStorage.setItem(WHO, id);
    return sessionStorage.getItem(WHO);
  } catch {
    return id;
  }
}

let mailbox = null;
let room = null;
let chat = null;
let emotes = null;
let last = { role: null, connected: false };
const NOBODY = { name: "", proto: "", version: "", map: "", badges: 0, playing: false, color: "" };
let friend = NOBODY;
let mine = NOBODY; // lo que dice nuestro juego en su saludo
let engineOn = false; // al juego ya se le avisó que hay conexión
let together = false; // los dos en el mismo mapa (los shiny salen un poquito más seguido)

// Para la prueba automática: manda `n` mediciones seguidas (con el juego andando) y devuelve las demoras en ms.
// Con `on`, el juego se comporta como conectado (mira el buzón en cada cuadro) aunque no haya nadie.
const echoes = [];
window.__onlineMeasure = async (on, n = 20, every = 150, wait = 5000) => {
  if (!mailbox) return null;
  const pretend = on && !engineOn;
  if (pretend) mailbox.send("L\tC\t1");
  const from = echoes.length;
  for (let i = 0; i < n; i++) {
    mailbox.send("L\tE\t" + performance.now());
    await new Promise((r) => setTimeout(r, every));
  }
  const end = performance.now() + wait;
  while (echoes.length < from + n && performance.now() < end) await new Promise((r) => setTimeout(r, 50));
  if (pretend) mailbox.send("L\tC\t0");
  return echoes.slice(from).map(Math.round);
};

// "»o …": del juego para el otro jugador. "»e …": respuesta de la medición. "»w …": qué hacer con el botón 👁. "»a …": aviso de
// algo que hizo el otro. "»j …": ¿están en el mismo mapa? "»r …": un gesto que no se puede ver en el mapa. "»k …": los efectos al
// caminar que gané. "»n …": dónde está el buzón.
export function onlineLine(kind, text, getMemory) {
  if (kind === "o") {
    if (text.startsWith("H\t")) {
      mine = hello(NOBODY, text.split("\t"));
      render();
    }
    return room?.sendLine(text);
  }
  if (kind === "e") {
    const ms = performance.now() - Number(text);
    echoes.push(ms);
    // La primera sale cuando el juego todavía está arrancando: incluye esa espera, no es la demora al jugar
    if (echoes.length === 1) log(`canal con el juego: primera respuesta a los ${ms.toFixed(0)} ms (con el arranque)`);
    return;
  }
  if (kind === "w") return watchable(Number(text));
  if (kind === "a") return chat.news(text);
  if (kind === "r") return emotes.corner(text[0] === "1", text.slice(2));
  if (kind === "k") return showSteps(text.split("\t"));
  if (kind === "v") return showView(text.split("\t"));
  if (kind === "j") return (together = text === "1"), render();
  const [addr, size] = text.split(" ").map(Number);
  try {
    mailbox = new Mailbox(getMemory(), addr, size);
    log(`buzón del motor listo (${size / 1024} KB)`);
    mailbox.send("L\tE\t" + performance.now());
    if (screenRate) mailbox.send("L\tH\t" + screenRate);
    tellColor();
    mailbox.send("L\tO\t" + myOutfit());
    tellGame();
  } catch (e) {
    log("⚠️ no se pudo usar el buzón del motor: " + e.message);
  }
}

setInterval(() => mailbox?.pending.length && mailbox.flush(), 50);

// El botón 👁, para mirar en vivo el combate del amigo (online-watch.rb): se ve mientras hay uno (1), o mientras se lo mira (2)
function watchable(state) {
  const b = $("watchbtn");
  b.hidden = !state;
  b.classList.toggle("on", state === 2);
  b.ariaLabel = state === 2 ? "Dejar de mirar" : "Mirar el combate de tu amigo";
}
export const watchFriend = () => !$("watchbtn").hidden && mailbox?.send("L\tW");

// Refrescos por segundo de la pantalla, para la opción «FPS (web)» del juego
let screenRate = 0;
export function tellScreen(rate) {
  if (rate === screenRate) return;
  screenRate = rate;
  mailbox?.send("L\tH\t" + rate);
}

// El navegador le devolvió los gráficos al juego, vacíos: que dibuje todo otra vez (online-redraw.rb)
export const drawAgain = () => mailbox?.send("L\tB");

const tellColor = () => mailbox?.send("L\tN\t" + myColor());

function tellGame() {
  if (!mailbox || engineOn === last.connected) return;
  engineOn = last.connected;
  if (!engineOn) mailbox.pending.length = 0;
  mailbox.send("L\tC\t" + (engineOn ? 1 : 0));
}

// Saludo del juego (online.rb): H <protocolo> <versión del juego> <nombre> <es respuesta> <id> <medallas, un bit cada una> <clase>
// <color del nombre>
function hello(who, f) {
  let badges = 0;
  for (let b = Number(f[6]) & 0xff; b; b &= b - 1) badges++;
  const color = /^[\da-f]{6}$/.test(f[8]) ? f[8] : "";
  return { ...who, proto: f[1] || "", version: (f[2] || "").slice(0, 20), name: (f[3] || "").slice(0, 16), playing: !!Number(f[5]), badges, color };
}

function fromFriend(line) {
  const f = line.split("\t");
  if (f[0] === "E" && (document.hidden || !mailbox)) return emotes.corner(false, f[1]);
  if (f[0] === "H") friend = hello(friend, f);
  if (f[0] === "M") friend = { ...friend, map: (f[1] || "").slice(0, 40) };
  if (f[0] === "D" && f[1] === "ask") called();
  if (f[0] !== "P") render();
  // Con el juego en pausa o cargando no se acumulan posiciones viejas: el que vuelve recibe las nuevas
  if (mailbox && (f[0] !== "P" || mailbox.pending.length < 200)) mailbox.send("R\t" + line);
}

// El amigo espera para un combate doble (lo repite cada 1,5 s mientras espera): se avisa aunque el juego esté en un menú
let calling = 0;
function called() {
  clearTimeout(calling);
  calling = setTimeout(() => ((calling = 0), render()), 3500);
}

// Con versiones distintas se ven, pero no pueden intercambiar ni pelear juntos: hay que decir qué hacer
function mismatch() {
  if (!mine.proto || !friend.proto) return "";
  if (mine.proto !== friend.proto) return "\n⚠️ Tienen versiones distintas de esta página: recarguen los dos y vuelvan a entrar.";
  if (mine.version !== friend.version) return `\n⚠️ Tienen versiones distintas de Añil (acá ${mine.version || "?"}, tu amigo ${friend.version || "?"}): los dos tienen que usar la misma.`;
  return "";
}

function render() {
  const { role, code, connected, bridged, ping, message } = last;
  $("roomsetup").hidden = !!role;
  $("roomon").hidden = !role;
  $("roomcode").textContent = code || "";
  $("roomshare").hidden = role !== "host" || connected;
  $("roomhint").hidden = role !== "host" || connected;
  $("roomhelp").hidden = !connected;
  const who = friend.name ? `«${friend.name}»` : "tu amigo";
  const where = friend.map ? ` · está en ${friend.map}` : "";
  const badges = mine.playing && friend.playing ? `\nMedallas: vos ${mine.badges}, ${who} ${friend.badges}` : "";
  $("roomstate").textContent = connected ? `✅ Conectado con ${who}${where}${ping != null ? `\nDemora: ${ping} ms${bridged ? " (a través de un servidor: no se pudo directo)" : ""}` : ""}${mailbox ? "" : "\nFalta empezar el juego acá."}${badges}${mismatch()}` : message || "";
  const chip = $("roomchip");
  chip.hidden = !role;
  chip.textContent = !connected ? "👥 …" : calling ? `⚔️ ¡${friend.name || "Tu amigo"} te espera!` : `👥${together ? "✨" : ""} ${ping ?? "…"} ms`;
  chip.classList.toggle("calling", !!connected && !!calling);
  // Los mismos colores que los FPS (pedido del usuario); sin conexión todavía, amarillo
  chip.style.color = tone(!connected ? 0.4 : (BAD_MS - (ping ?? GOOD_MS)) / (BAD_MS - GOOD_MS));
}

function remember() {
  if (last.role) store.set(ACTIVE_ROOM, JSON.stringify([last.role, last.code, Date.now()]));
}
setInterval(remember, 20000);

// La página se recargó (o el teléfono la cerró) con la sala abierta, o se vino desde una invitación: se entra sin tocar nada
function comeBack() {
  try {
    const [role, code, at] = JSON.parse(store.get(ACTIVE_ROOM) || "[]");
    if (!role || cleanCode(code) !== code || Date.now() - at > BACK_WITHIN) return;
    log("se vuelve a la sala");
    role === "host" ? room.host(code) : room.join(code);
  } catch {
    /* no era nuestro formato */
  }
}

function onState(s) {
  const was = last;
  last = s;
  if (was.role !== s.role || was.code !== s.code) remember();
  if (was.connected && !s.connected) friend = { ...friend, map: "" };
  if (!s.role) friend = NOBODY;
  if (!was.role !== !s.role) stayAwake(!!s.role);
  if (was.connected !== s.connected) {
    tellGame();
    emotes.ready(s.connected);
  }
  if (was.role !== s.role || was.connected !== s.connected) chat.state({ inRoom: !!s.role, connected: s.connected });
  render();
}

export const openChat = () => chat.open();
export const openEmotes = () => emotes.open();
export const useEmotes = (action) => emotes.use(action);

export function setupOnline(params) {
  chat = setupChat({ wire: (kind, text) => room.sendChat(kind, text), who: () => friend.name || "Tu amigo", color: () => friend.color, log });
  setupMe({ tell: tellColor, send: (line) => mailbox?.send("L\t" + line) });
  emotes = setupEmotes({
    send(name) {
      room.sendLine("E\t" + name);
      mailbox ? mailbox.send("L\tG\t" + name) : emotes.corner(true, name);
    },
    who: (me) => (me ? [mine.name || "Vos", myColor()] : [friend.name || "Tu amigo", friend.color]),
  });
  // Solo para las pruebas: servidor de encuentro (?salas=9000) y puente (?puente=9001,9002) en esta misma máquina, y una
  // red que no deja conectar directo (?directo=0)
  const local = (k) => (["localhost", "127.0.0.1"].includes(location.hostname) ? params.get(k) : null);
  const server = {};
  if (local("salas")) Object.assign(server, { host: "localhost", port: Number(local("salas")), path: "/", secure: false, config: { iceServers: [] } });
  if (local("directo") === "0") server.config = { iceServers: [], iceTransportPolicy: "relay" };
  const bridges = local("puente")?.split(",").map((p) => "ws://localhost:" + Number(p));
  room = new Room({ onState, onLine: fromFriend, onChat: chat.receive, log, me: whoAmI(), server, bridges });
  window.__room = room; // para la prueba automática

  const panel = $("roompanel");
  const open = () => {
    $("emumenu").hidden = true;
    panel.hidden = false;
    render();
  };
  const close = () => {
    $("joincode").blur();
    panel.hidden = true;
  };
  $("emuroom").onclick = open;
  $("roomchip").onclick = open;
  $("watchbtn").onclick = watchFriend;
  $("roomclose").onclick = close;
  panel.addEventListener("click", (e) => e.target === panel && close());
  // Con el teléfono acostado la ayuda queda debajo de los botones: al abrirla se desliza hasta ella
  $("roomhelp").ontoggle = () => $("roomhelp").open && $("roomhelp").scrollIntoView({ block: "start" });

  $("roomcreate").onclick = () => {
    const code = store.get(MY_CODE) || newCode();
    store.set(MY_CODE, code);
    room.host(code);
  };
  const input = $("joincode");
  input.value = store.get(FRIEND_CODE);
  const check = () => ($("roomjoin").disabled = input.value.length !== CODE_LENGTH);
  input.oninput = () => {
    input.value = cleanCode(input.value);
    check();
  };
  check();
  $("roomform").onsubmit = (e) => {
    e.preventDefault();
    if (input.value.length !== CODE_LENGTH) return;
    input.blur();
    store.set(FRIEND_CODE, input.value);
    room.join(input.value);
  };
  $("roomleave").onclick = () => {
    room.leave();
    store.set(ACTIVE_ROOM, "");
  };
  $("roomshare").onclick = async () => {
    const text = `Entrá a mi sala de Añil Online con el código ${last.code}: ${invitation(last.code)}`;
    try {
      if (navigator.share) await navigator.share({ text });
      else {
        await navigator.clipboard.writeText(text);
        setText($("roomshare"), "✅ Copiado");
        setTimeout(() => setText($("roomshare"), "📤 Mandar el código"), 1500);
      }
    } catch {
      /* se canceló */
    }
  };
  render();
  comeBack();
}
