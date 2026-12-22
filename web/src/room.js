// AÑIL ONLINE: sala de a dos. Conecta DIRECTO los dos teléfonos (WebRTC) con un código de 5 letras.
//
// Para encontrarse usan el servidor público y gratuito de PeerJS (0.peerjs.com): solo ve el código de la sala y los
// datos para conectar (entre ellos, la IP de cada uno). Lo que pasa en el juego va directo de un teléfono al otro,
// cifrado; si la red no lo permite (algunos datos móviles), PeerJS lo reenvía por un servidor suyo, también cifrado.
//
// Máximo 2 jugadores: el que crea la sala acepta a uno solo y rechaza a los demás. Si se corta (en el iPhone pasa al
// cambiar de app) los dos vuelven a intentar solos hasta que se toca «Salir».
import { Peer } from "peerjs";

const PREFIX = "anil-online-1-";
const LETTERS = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"; // sin I, O, 0 ni 1, que se confunden
export const CODE_LENGTH = 5;
const PING_EVERY = 2000;
const DEAD_AFTER = 9000; // ms sin noticias del otro → se da por cortada
const RETRY_AFTER = 3000;
const OPEN_TIMEOUT = 15000;
const MAX_LINE = 8192;

export function newCode() {
  const r = crypto.getRandomValues(new Uint8Array(CODE_LENGTH));
  return [...r].map((n) => LETTERS[n % LETTERS.length]).join("");
}

export const cleanCode = (t) => t.toUpperCase().replace(/[^A-Z0-9]/g, "").slice(0, CODE_LENGTH);

const ERRORS = {
  "peer-unavailable": "No hay ninguna sala abierta con ese código. Tu amigo la tiene que tener abierta.",
  network: "No se pudo llegar al servidor que conecta a los jugadores. ¿Hay internet?",
  "server-error": "El servidor que conecta a los jugadores no responde.",
  "socket-error": "Se cortó la comunicación con el servidor que conecta a los jugadores.",
  "socket-closed": "Se cortó la comunicación con el servidor que conecta a los jugadores.",
  "unavailable-id": "Esa sala figura abierta en otro lado.",
  "browser-incompatible": "Este navegador no puede conectar a dos jugadores.",
};

export class Room {
  // onState({ role, code, connected, ping, message }) · onLine(texto) · log(texto) · server: opciones de PeerJS (pruebas)
  constructor({ onState, onLine, log, server }) {
    Object.assign(this, { onState, onLine, log, server });
    this.reset();
    this.timer = 0;
    addEventListener("online", () => this.role && !this.connected && this.restart("volvió internet"));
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
    this.message = "";
    this.retryAt = 0;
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
    const conn = this.conn;
    const peer = this.peer;
    if (this.connected) this.raw("Q");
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
    const { role, code, connected, pingMs } = this;
    this.onState({ role, code, connected, ping: pingMs, message: this.message });
  }

  open() {
    this.retryAt = 0;
    this.openedAt = Date.now();
    const old = this.peer;
    this.peer = null;
    old?.destroy();
    this.emit(this.role === "host" ? "Abriendo la sala…" : "Buscando la sala…");
    const opts = { debug: 0, ...this.server };
    const peer = this.role === "host" ? new Peer(PREFIX + this.code, opts) : new Peer(opts);
    this.peer = peer;
    const mine = (fn) => (...a) => peer === this.peer && fn(...a);
    peer.on("open", mine(() => {
      if (this.role === "host") this.emit("Esperando a tu amigo…");
      else this.attach(peer.connect(PREFIX + this.code, { reliable: true, serialization: "raw" }));
    }));
    peer.on("connection", (conn) => {
      if (peer !== this.peer || this.role !== "host") return conn.close();
      if (this.connected) {
        // Ya hay dos jugadores. (Si es el mismo amigo que volvió, la conexión vieja se da por cortada en unos segundos
        // y su teléfono vuelve a intentar.)
        this.log("se rechazó a otro jugador: la sala está completa");
        conn.on("open", () => {
          conn.send("F");
          setTimeout(() => conn.close(), 500);
        });
        return this.ping();
      }
      this.attach(conn);
    });
    // Sin el servidor de encuentro la partida sigue (la conexión es directa); hace falta solo para volver a encontrarse
    peer.on("disconnected", mine(() => !this.connected && this.retry()));
    peer.on("error", mine((e) => {
      this.log(`error de conexión: ${e.type || e.name}: ${e.message}`);
      if (this.connected) return;
      this.retry(ERRORS[e.type] || "No se pudo conectar.");
    }));
  }

  attach(conn) {
    if (this.conn && this.conn !== conn) this.conn.close();
    this.conn = conn;
    this.openedAt = Date.now();
    const mine = (fn) => (...a) => conn === this.conn && fn(...a);
    conn.on("open", mine(() => {
      this.connected = true;
      this.retryAt = 0;
      this.seenAt = Date.now();
      this.log("conectado con el otro jugador");
      this.emit("");
      this.ping();
      this.route(conn);
    }));
    conn.on("data", mine((d) => this.receive(d)));
    conn.on("close", mine(() => this.lost("se cerró la conexión")));
    conn.on("error", mine((e) => this.log(`error del canal: ${e.type || e.name}: ${e.message}`)));
  }

  // Anota si la conexión es directa o pasa por un servidor (para entender demoras)
  async route(conn) {
    try {
      await new Promise((r) => setTimeout(r, 1500));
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

  receive(d) {
    if (typeof d !== "string" || d.length > MAX_LINE) return;
    this.seenAt = Date.now();
    const kind = d[0];
    const rest = d.slice(1);
    if (kind === "G") this.onLine(rest);
    else if (kind === "p") this.raw("q" + rest);
    else if (kind === "q") {
      const ms = performance.now() - Number(rest);
      if (ms >= 0 && ms < 60000) {
        this.pingMs = Math.round(ms);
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

  ping() {
    this.raw("p" + performance.now());
  }

  lost(why, message = "Se cortó la conexión. Volviendo a conectar…") {
    const was = this.connected;
    const conn = this.conn;
    this.conn = null;
    this.connected = false;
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
    this.open();
  }

  check() {
    const now = Date.now();
    if (this.connected) {
      if (now - this.seenAt > DEAD_AFTER) return this.lost("sin noticias del otro jugador");
      if (now - (this.pingAt || 0) >= PING_EVERY) {
        this.pingAt = now;
        this.ping();
      }
    } else if (this.retryAt) {
      if (now >= this.retryAt) this.open();
    } else if (this.conn && now - this.openedAt > OPEN_TIMEOUT) {
      this.log("la conexión con el otro jugador no se completó");
      this.lost("no se completó", "No se pudo conectar directo con tu amigo. Probando de nuevo… (si pasa siempre, prueben los dos con wifi)");
    } else if (!this.peer?.open && now - this.openedAt > OPEN_TIMEOUT) {
      this.retry(ERRORS["server-error"]);
    }
  }
}
