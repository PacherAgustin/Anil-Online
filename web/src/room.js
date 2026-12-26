// AÑIL ONLINE: la sala del modo cooperativo. Conecta DIRECTO los dos teléfonos (WebRTC) con un código de 5 letras.
//
// Para encontrarse usan el servidor público y gratuito de PeerJS (0.peerjs.com): solo ve el código de la sala y los
// datos para conectar (entre ellos, la IP de cada uno). Lo que pasa en el juego va directo de un teléfono al otro,
// cifrado. Si la red no lo permite (algunos datos móviles), pasa por servidores públicos, también cifrado: bridge.js.
// Si pasa un rato y no se encuentran (el de PeerJS está caído, o alguna red lo bloquea), se buscan además en esos.
// (Los servidores de reenvío que trae PeerJS, eu-0 y us-0.turn.peerjs.com, no existen más: dic-2026.)
//
// Máximo 2 jugadores: el que crea la sala acepta a uno solo y rechaza a los demás. Si se corta (en el iPhone pasa al
// cambiar de app) los dos vuelven a intentar solos hasta que se toca «Salir».
import { Peer } from "peerjs";
import { Bridge, isBridge, newBridge, bridgeFor } from "./bridge.js";
import { CODE_LENGTH } from "./online.js";

const PREFIX = "anil-online-1-";
const LETTERS = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"; // sin I, O, 0 ni 1, que se confunden
const PING_EVERY = 2000;
const DEAD_AFTER = 9000; // ms sin noticias del otro → se da por cortada
const RETRY_AFTER = 3000;
const OPEN_TIMEOUT = 15000;
const DIRECT_TIMEOUT = 8000; // si no conectan directo en este tiempo, van por el puente
const DIRECT_AGAIN = 4000; // lo mismo, cuando la vez anterior ya hizo falta
const MEET_AFTER = 15000; // solo este tiempo → se lo busca también en los servidores del puente
const ICE = { iceServers: [{ urls: ["stun:stun.l.google.com:19302", "stun:stun.cloudflare.com:3478"] }] };
const MAX_LINE = 8192;
const NOTE_EVERY = 30; // cada cuántas mediciones de la demora (un minuto) se anota cómo viene

export function newCode() {
  const r = crypto.getRandomValues(new Uint8Array(CODE_LENGTH));
  return [...r].map((n) => LETTERS[n % LETTERS.length]).join("");
}

const ERRORS = {
  "peer-unavailable": "No hay ninguna sala abierta con ese código. Tu amigo la tiene que tener abierta.",
  network: "No se pudo llegar al servidor que conecta a los jugadores. ¿Hay internet?",
  "server-error": "El servidor que conecta a los jugadores no responde.",
  "socket-error": "Se cortó la comunicación con el servidor que conecta a los jugadores.",
  "socket-closed": "Se cortó la comunicación con el servidor que conecta a los jugadores.",
  "unavailable-id": "Esa sala figura abierta en otro lado.",
  "browser-incompatible": "Este navegador no puede conectar a dos jugadores.",
};

const NO_SERVER = ["network", "server-error", "socket-error", "socket-closed"];

// Cómo se ve esta red desde afuera, para entender después por qué no se pudo conectar directo. Si cada servidor de ICE la ve en
// un puerto distinto (pasa con algunos datos móviles), el otro jugador no tiene adónde llamar.
function watchDoors({ peerConnection }) {
  const seen = new Set();
  peerConnection?.addEventListener("icecandidate", ({ candidate }) => {
    const [, , , , address, port, , type] = candidate?.candidate.split(" ") || [];
    if (type === "srflx") seen.add(`${address} ${port}`);
  });
  return () => {
    const six = [...seen].filter((s) => s.includes(":")).length;
    const four = seen.size - six;
    return `IPv4 ${four > 1 ? `por ${four} puertos distintos` : four ? "por un solo puerto" : "cerrada"}, IPv6 ${six ? "sí" : "no"}`;
  };
}

export class Room {
  // onState({ role, code, connected, bridged, ping, message }) · onLine(texto) · onChat(tipo, texto) · log(texto) · me: quién
  // es este jugador
  // Para las pruebas: server (opciones de PeerJS) y bridges (servidores del puente)
  constructor({ onState, onLine, onChat, log, me, server, bridges }) {
    Object.assign(this, { onState, onLine, onChat, log, me, server, bridges });
    this.indirect = false; // la última vez no se pudo directo
    this.reset();
    this.timer = 0;
    addEventListener("online", () => this.role && !this.connected && this.restart("volvió internet"));
    // Si la página se cierra o se recarga, el otro se entera ya (algunos navegadores tardan en cortar la conexión)
    addEventListener("pagehide", () => this.conn?.close());
    document.addEventListener("visibilitychange", () => {
      if (document.hidden || !this.role) return;
      // Al volver de otra app la conexión puede estar muerta sin aviso: se pregunta ya
      if (this.connected) this.seenAt = Math.max(this.seenAt, Date.now() - DEAD_AFTER + 3000), this.ping();
      else this.restart("se volvió a la página");
    });
  }

  reset() {
    this.role = null;
    this.code = "";
    this.peer = null;
    this.conn = null;
    this.connected = false;
    this.pingMs = null;
    this.pings = [];
    this.message = "";
    this.retryAt = 0;
    this.meeting = null; // el otro lugar donde encontrarse
    this.down = false; // no se llega al servidor de encuentro
    this.friend = undefined; // el `me` del que entró
    this.aloneAt = Date.now();
  }

  host(code) {
    this.start("host", code);
  }

  join(code) {
    this.start("guest", code);
  }

  start(role, code) {
    this.leave();
    this.role = role;
    this.code = code;
    this.log(`sala ${code}: ${role === "host" ? "creada" : "entrando"}`);
    this.timer = setInterval(() => this.check(), 1000);
    this.open();
  }

  leave() {
    clearInterval(this.timer);
    if (this.role) this.log(`sala ${this.code}: salir`);
    const { conn, peer, meeting } = this;
    if (this.connected) this.raw("Q");
    meeting?.close();
    this.reset();
    this.emit("");
    // (un momento para que salga el aviso de despedida)
    setTimeout(() => {
      conn?.close();
      peer?.destroy();
    }, 150);
  }

  emit(message) {
    if (message !== undefined) this.message = message;
    const { role, code, connected, pingMs, down, meeting } = this;
    const bridged = this.conn instanceof Bridge;
    const elsewhere = down && meeting && !bridged && "El servidor que conecta a los jugadores no responde. Buscando a tu amigo por otro…";
    this.onState({ role, code, connected, bridged, ping: pingMs, message: elsewhere || this.message });
  }

  open() {
    this.retryAt = 0;
    this.openedAt = Date.now();
    const { peer: old, conn } = this;
    this.peer = this.conn = null;
    conn?.close();
    old?.destroy();
    this.emit(this.role === "host" ? "Abriendo la sala…" : "Buscando la sala…");
    // Con el mismo `token` el servidor deja que esta pestaña retome su sala aunque no se haya enterado de que se le cortó.
    // (Al retomarla no avisa: no llega "open", pero los pedidos de conexión sí)
    const opts = { debug: 0, config: ICE, token: this.me, ...this.server };
    const peer = this.role === "host" ? new Peer(PREFIX + this.code, opts) : new Peer(opts);
    this.peer = peer;
    const mine = (fn) => (...a) => peer === this.peer && fn(...a);
    peer.on("open", mine(() => {
      this.down = false;
      if (this.conn instanceof Bridge) return; // (mientras tanto se encontraron en el otro lado)
      if (this.role === "host") this.emit("Esperando a tu amigo…");
      else this.attach(peer.connect(PREFIX + this.code, { reliable: true, serialization: "raw", metadata: this.keys() }));
    }));
    peer.on("connection", (conn) => {
      if (peer !== this.peer || this.role !== "host") return conn.close();
      const { me } = conn.metadata || {};
      // El mismo amigo que vuelve (recargó la página, cambió de wifi a datos…) antes de que acá se note el corte
      if (this.connected && me && me === this.friend) this.lost("el otro jugador volvió a entrar");
      if (this.connected) {
        // Ya hay dos jugadores. (Si es el amigo en otra pestaña, la conexión vieja se da por cortada en unos segundos y
        // su teléfono vuelve a intentar.)
        this.log("se rechazó a otro jugador: la sala está completa");
        conn.on("open", () => {
          conn.send("F");
          setTimeout(() => conn.close(), 500);
        });
        return this.ping();
      }
      this.friend = me;
      this.attach(conn);
    });
    // Sin el servidor de encuentro la partida sigue; hace falta solo para volver a encontrarse
    const met = () => this.connected || this.conn instanceof Bridge;
    peer.on("disconnected", mine(() => !met() && this.retry()));
    peer.on("error", mine((e) => {
      this.log(`error de conexión: ${e.type || e.name}: ${e.message}`);
      this.down ||= NO_SERVER.includes(e.type);
      if (!met()) this.retry(ERRORS[e.type] || "No se pudo conectar.");
    }));
  }

  // Lo que viaja con el pedido de conexión del que entra
  keys() {
    return { ...newBridge(), me: this.me };
  }

  attach(conn) {
    const old = this.conn;
    this.conn = conn;
    this.doors = watchDoors(conn);
    if (old !== conn) old?.close();
    this.retryAt = 0;
    this.openedAt = Date.now();
    const mine = (fn) => (...a) => conn === this.conn && fn(...a);
    conn.on("open", mine(() => {
      this.connected = true;
      this.meeting?.close();
      this.indirect = conn instanceof Bridge;
      this.retryAt = 0;
      this.seenAt = Date.now();
      this.log("conectado con el otro jugador");
      this.emit("");
      this.ping();
      this.route(conn);
    }));
    conn.on("data", mine((d) => this.receive(d)));
    conn.on("close", mine(() => (this.connected ? this.lost("se cerró la conexión") : this.detour())));
    conn.on("error", mine((e) => {
      this.log(`error del canal: ${e.type || e.name}: ${e.message}`);
      if (!this.connected) this.detour();
    }));
  }

  // No conectaron directo: los dos pasan al puente (con qué encontrarse ya viajó en el pedido de conexión)
  detour() {
    const { metadata } = this.conn;
    if (this.conn instanceof Bridge || !isBridge(metadata)) {
      this.log("la conexión con el otro jugador no se completó");
      return this.lost("no se completó", "No se pudo conectar con tu amigo. Probando de nuevo… (si pasa siempre, prueben los dos con wifi)");
    }
    this.indirect = true;
    this.log(`la red no deja conectar directo: se prueba por el puente (la de acá: ${this.doors()})`);
    this.attach(new Bridge(metadata, this.role === "host", this.bridges));
    this.emit("La red no deja conectar directo. Probando a través de un servidor…");
  }

  // El que entra manda por acá con qué encontrarse en un canal nuevo (lo que normalmente viaja con el pedido de conexión)
  async meet() {
    const { code, role } = this;
    this.aloneAt = Infinity;
    const keys = await bridgeFor(code);
    if (this.connected || this.role !== role || this.code !== code) return;
    this.log("se busca al otro jugador también en los servidores del puente");
    const m = (this.meeting = new Bridge(keys, role === "host", this.bridges));
    const cross = (metadata) => {
      if (m !== this.meeting || !isBridge(metadata) || this.connected) return;
      this.log("apareció en los servidores del puente");
      this.friend = metadata.me;
      this.attach(new Bridge(metadata, role === "host", this.bridges));
      this.emit("Conectando a través de un servidor…");
    };
    m.on("open", () => {
      if (role === "host") return;
      const metadata = this.keys();
      m.send(JSON.stringify(metadata));
      cross(metadata);
    });
    m.on("data", (d) => {
      try {
        if (role === "host") cross(JSON.parse(d));
      } catch {
        /* no era nuestro formato */
      }
    });
    m.on("close", () => {
      if (m !== this.meeting) return;
      this.meeting = null;
      this.aloneAt = Date.now();
    });
  }

  // Si hace falta, dentro de un rato se lo busca de nuevo
  unmeet() {
    this.meeting?.close();
    this.aloneAt = Date.now();
  }

  // Anota si la conexión es directa o pasa por servidores, y por cuáles (para entender demoras)
  async route(conn) {
    const bridged = conn instanceof Bridge;
    try {
      await new Promise((r) => setTimeout(r, bridged ? 10000 : 1500)); // (algún servidor tarda en atender)
      if (conn !== this.conn) return;
      if (bridged) return this.log(`conexión por el puente (la red no permite la directa): ${conn.route()}`);
      const stats = await conn.peerConnection.getStats();
      const all = [...stats.values()];
      const pair = all.find((s) => s.type === "candidate-pair" && s.state === "succeeded" && (s.nominated || s.selected));
      const type = (id) => all.find((s) => s.id === id)?.candidateType || "?";
      if (!pair) return;
      const relay = [type(pair.localCandidateId), type(pair.remoteCandidateId)].includes("relay");
      this.log(relay ? "conexión a través de un servidor (la red no permite la directa)" : "conexión directa entre los dos");
    } catch {
      /* solo informativo */
    }
  }

  // En el log, cómo viene la demora (para entender después qué pasó)
  note(ms) {
    this.pings.push(ms);
    if (this.pings.length < NOTE_EVERY) return;
    const sorted = this.pings.sort((a, b) => a - b);
    this.pings = [];
    const route = this.conn instanceof Bridge ? ` · ${this.conn.route()}` : "";
    this.log(`demora: ${sorted[NOTE_EVERY >> 1]} ms, la mayor ${sorted.at(-1)} ms${route}`);
  }

  receive(d) {
    if (typeof d !== "string" || d.length > MAX_LINE) return;
    this.seenAt = Date.now();
    const kind = d[0];
    const rest = d.slice(1);
    if (kind === "G") this.onLine(rest);
    else if (kind === "C" || kind === "c") this.onChat(kind, rest);
    else if (kind === "p") this.raw("q" + rest);
    else if (kind === "q") {
      const ms = performance.now() - Number(rest);
      if (ms >= 0 && ms < 60000) {
        this.pingMs = Math.round(ms);
        this.note(this.pingMs);
        this.emit();
      }
    } else if (kind === "F") {
      this.lost("la sala está completa", "La sala ya tiene dos jugadores.");
    } else if (kind === "Q") this.lost("el otro jugador salió", "Tu amigo salió de la sala.");
  }

  raw(text) {
    try {
      if (this.conn?.open) this.conn.send(text);
    } catch (e) {
      this.log("no se pudo enviar: " + e.message);
    }
  }

  // Una línea del juego para el otro jugador
  sendLine(text) {
    if (this.connected) this.raw("G" + text);
  }

  // Lo del chat (chat.js)
  sendChat(kind, text) {
    if (this.connected) this.raw(kind + text);
  }

  ping() {
    this.raw("p" + performance.now());
  }

  lost(why, message = "Se cortó la conexión. Volviendo a conectar…") {
    const was = this.connected;
    const conn = this.conn;
    this.conn = null;
    this.connected = false;
    this.unmeet();
    this.pingMs = null;
    conn?.close();
    if (was) this.log("conexión cortada: " + why);
    if (!this.role) return;
    // El que creó la sala sigue anotado en el servidor: con esperar alcanza
    if (this.role === "host" && this.peer?.open && !this.peer.disconnected) this.emit(message);
    else this.retry(message);
  }

  retry(message) {
    if (!this.role || this.retryAt) return;
    this.retryAt = Date.now() + RETRY_AFTER;
    this.emit(message);
  }

  restart(why) {
    this.log("volver a conectar: " + why);
    const conn = this.conn;
    this.conn = null;
    conn?.close();
    this.unmeet();
    this.open();
  }

  check() {
    const now = Date.now();
    if (this.connected && now - this.seenAt > DEAD_AFTER) {
      this.lost("sin noticias del otro jugador");
      if (this.role === "host") this.open(); // (quizás cambió la red de este lado: se anota de nuevo)
      return;
    }
    if (this.connected) {
      if (now - (this.pingAt || 0) >= PING_EVERY) {
        this.pingAt = now;
        this.ping();
      }
      return;
    }
    if (now - this.aloneAt > MEET_AFTER) this.meet();
    if (this.retryAt) {
      if (now >= this.retryAt) this.open();
    } else if (this.conn) {
      const limit = this.conn instanceof Bridge ? OPEN_TIMEOUT : this.indirect ? DIRECT_AGAIN : DIRECT_TIMEOUT;
      if (now - this.openedAt > limit) this.detour();
    } else if (!this.peer?.open && now - this.openedAt > OPEN_TIMEOUT) {
      this.retry(ERRORS["server-error"]);
    }
  }
}
