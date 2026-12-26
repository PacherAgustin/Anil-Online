// AÑIL ONLINE: el puente, para cuando la red no deja conectar directo (pasa sobre todo con datos móviles).
//
// Los dos se conectan a servidores públicos de mensajes (MQTT por WebSocket) y se hablan por un canal con nombre al azar.
// Esos servidores ven solo textos cifrados (AES-GCM): el nombre del canal y la clave los inventa el que entra a la sala, y
// viajan con su pedido de conexión por el servidor de encuentro. Son servidores para pruebas, sin garantía, así que todo se
// manda por dos a la vez y el que recibe descarta lo repetido: vale el que llega primero, y si uno falla, la partida ni se
// entera. Los otros quedan de repuesto. Si un servidor corta, se vuelve a entrar y se repite lo que faltó.
// Para room.js es igual que un canal de PeerJS.
//
// Lo que se dicen por adentro, además de los mensajes («<número> <mensaje>»): N <número> <quién> [1] = hasta cuál recibí (y
// 1 = te estoy contestando el saludo) · H = estoy en este servidor · R <números> = me faltan esos · W = se me cortó este
// servidor (lo avisa él) · X = me fui
//
// Los servidores, en el orden en que se los usa. Se eligieron probando muchos (scripts/puentes.mjs, dic-2026): el primero está en
// Estados Unidos y los demás en Europa. No sirven: broker.emqx.io (deja pasar unos 10 mensajes y después los frena),
// public.cloud.shiftr.io (agrega medio segundo y corta a los 5 minutos), test.mosquitto.org (caído desde el 24-dic) ni
// mqtt.eclipseprojects.io (no responde).
export const SERVERS = [
  "wss://demo.nats.io:8443/mqtt",
  "wss://broker.hivemq.com:8884/mqtt",
  // En el puerto de las páginas comunes, por si la red bloquea los otros. (Ese usuario es de todos: está en su documentación)
  "wss://iot.coreflux.cloud/mqtt",
  "wss://demo:demo@demo.tbmq.io/mqtt",
];
const ALIVE_EVERY = 30000;
const STEADY = 60000; // el que duró esto andaba bien: si corta, se vuelve a entrar ya
const AGAIN_AFTER = 15000; // si no, se prueba de nuevo después de este rato
const MISSING = 1000; // si falta un mensaje y no aparece en este tiempo, se lo pide de nuevo (después, cada dos segundos)
const MAX_PACKET = 100000;
const HISTORY = 300; // los últimos mensajes, para el servidor que conecta después o vuelve de un corte

const encoder = new TextEncoder();
const decoder = new TextDecoder();
const byte = (b) => b.toString(16).padStart(2, "0");
const hex = (size) => [...crypto.getRandomValues(new Uint8Array(size))].map(byte).join("");

// Lo que necesitan los dos para encontrarse: el nombre del canal y la clave
export const newBridge = () => ({ t: hex(12), k: hex(16) });
// Lo mismo, sacado del código de la sala: el canal donde se buscan los dos cuando no se encuentran en el otro servidor
export async function bridgeFor(code) {
  const base = await crypto.subtle.importKey("raw", encoder.encode(code), "PBKDF2", false, ["deriveBits"]);
  const how = { name: "PBKDF2", hash: "SHA-256", salt: encoder.encode("anil-online"), iterations: 100000 };
  const all = [...new Uint8Array(await crypto.subtle.deriveBits(how, base, 28 * 8))].map(byte).join("");
  return { t: all.slice(0, 24), k: all.slice(24) };
}
export const isBridge = (b) => !!b && /^[0-9a-f]{24}$/.test(b.t) && /^[0-9a-f]{32}$/.test(b.k);

function join(...parts) {
  const out = new Uint8Array(parts.reduce((n, p) => n + p.length, 0));
  let at = 0;
  for (const p of parts) {
    out.set(p, at);
    at += p.length;
  }
  return out;
}

// Un dato con su largo adelante, y un paquete entero, como los pide MQTT 3.1.1
const field = (data) => join([data.length >> 8, data.length & 255], data);
const text = (t) => field(encoder.encode(t));

function packet(type, ...parts) {
  const body = join(...parts);
  const size = [];
  let n = body.length;
  do {
    size.push((n & 127) | (n > 127 ? 128 : 0));
    n >>= 7;
  } while (n);
  return join([type], size, body);
}

// Un servidor: lo justo de MQTT para escribir en un canal y escuchar en otro. `will` queda guardado allá: el servidor lo
// manda por nosotros si se corta.
class Link {
  constructor(url, bridge) {
    const { mine, theirs, will } = bridge;
    Object.assign(this, { url, mine, theirs, bridge });
    const { protocol, host, pathname, username, password } = new URL(url);
    const account = username ? [text(username), text(password)] : [];
    this.host = host;
    this.since = Date.now();
    this.ready = false;
    this.failed = false;
    this.met = false; // el otro jugador también está en este servidor
    this.answer = false; // el saludo que viene es la respuesta al nuestro
    this.rest = new Uint8Array(0);
    this.ws = new WebSocket(`${protocol}//${host}${pathname}`, "mqtt");
    this.ws.binaryType = "arraybuffer";
    this.ws.onopen = () =>
      this.raw(packet(0x10, text("MQTT"), [4, username ? 0xc6 : 6, 0, 90], text("anil" + hex(8)), text(mine), field(will), ...account));
    this.ws.onmessage = ({ data }) => this.read(new Uint8Array(data));
    this.ws.onclose = () => bridge.gone(this);
  }

  publish(box) {
    if (this.ready) this.raw(packet(0x30, text(this.mine), box));
  }

  alive() {
    this.raw(packet(0xc0));
  }

  close() {
    this.raw(packet(0xe0));
    this.ws.close();
  }

  raw(data) {
    if (this.ws.readyState === 1) this.ws.send(data);
  }

  read(chunk) {
    this.rest = join(this.rest, chunk);
    for (;;) {
      const b = this.rest;
      let size = 0;
      let at = 1;
      do {
        if (at >= b.length) return;
        size |= (b[at] & 127) << (7 * (at - 1));
      } while (b[at++] & 128 && at < 5);
      if (size > MAX_PACKET) return this.ws.close();
      if (b.length < at + size) return;
      this.rest = b.slice(at + size);
      this.take(b[0] >> 4, b.slice(at, at + size));
    }
  }

  take(type, body) {
    if (type === 2) {
      if (body[1] !== 0) return this.ws.close();
      this.raw(packet(0x82, [0, 1], text(this.theirs), [0]));
    } else if (type === 9) {
      if (body[2] & 128) return this.ws.close();
      this.ready = true;
      this.bridge.greet(this);
    } else if (type === 3) this.bridge.incoming(this, body.slice(2 + (body[0] << 8) + body[1]));
  }
}

export class Bridge {
  constructor({ t, k }, host, servers = SERVERS) {
    this.open = false;
    this.closed = false;
    this.handlers = {};
    this.links = [];
    this.mine = `anil-online/${t}/${host ? 1 : 2}`;
    this.theirs = `anil-online/${t}/${host ? 2 : 1}`;
    this.sent = 0;
    this.history = []; // [número, mensaje cifrado]
    this.got = 0;
    this.has = 0; // hasta cuál recibió el otro, según dijo
    this.me = hex(4);
    this.other = ""; // el `me` del otro
    this.early = new Map(); // los que llegaron antes que otro anterior
    this.asking = 0;
    // Cifrar y descifrar no es inmediato: todo lo que lo necesita se hace de a uno, en orden
    this.work = Promise.resolve();
    this.step(async () => {
      const raw = Uint8Array.from(k.match(/../g), (x) => parseInt(x, 16));
      this.key = await crypto.subtle.importKey("raw", raw, "AES-GCM", false, ["encrypt", "decrypt"]);
      this.farewell = await this.seal("X");
      this.will = await this.seal("W");
      if (!this.closed) this.links = servers.map((url) => new Link(url, this));
    });
    this.timer = setInterval(() => this.links.forEach((l) => l.alive()), ALIVE_EVERY);
  }

  on(event, fn) {
    this.handlers[event] = fn;
  }

  send(message) {
    const n = ++this.sent;
    this.step(async () => {
      const box = await this.seal(`${n} ${message}`);
      this.history.push([n, box]);
      if (this.history.length > HISTORY) this.history.shift();
      for (const l of this.ways()) l.publish(box);
    });
  }

  // Por dónde pasan los mensajes, para el registro: «✓ servidor» si los dos jugadores están ahí
  route() {
    return this.links.map((l) => `${l.met ? "✓" : "✗"} ${l.host}`).join(" · ") || "ningún servidor";
  }

  close() {
    if (this.closed) return;
    this.closed = true;
    this.open = false;
    clearInterval(this.timer);
    clearTimeout(this.asking);
    for (const l of this.links) {
      l.publish(this.farewell); // (ya estaba cifrada: si la página se está cerrando no hay tiempo de más)
      l.close();
    }
    this.handlers.close?.();
  }

  // --- De acá para abajo, solo adentro ---

  step(fn) {
    this.work = this.work.then(fn).catch(() => this.close());
  }

  // Por dónde se manda: dos servidores donde están los dos
  ways() {
    const met = this.links.filter((l) => l.met);
    return met.length > 1 ? met.slice(0, 2) : this.links;
  }

  async seal(plain) {
    const iv = crypto.getRandomValues(new Uint8Array(12));
    const box = await crypto.subtle.encrypt({ name: "AES-GCM", iv, additionalData: encoder.encode(this.mine) }, this.key, encoder.encode(plain));
    return join(iv, new Uint8Array(box));
  }

  greet(link, answer = "") {
    this.tell([link], "H", answer);
  }

  tell(links, what, more = "") {
    this.step(async () => {
      const boxes = [await this.seal(`N ${this.got} ${this.me}${more}`), await this.seal(what)];
      for (const l of links) boxes.forEach((box) => l.publish(box));
    });
  }

  repeat(link, wanted) {
    this.step(() => this.history.forEach(([n, box]) => (wanted ? wanted.has(n) : n > this.has) && link.publish(box)));
  }

  // Pide los que faltan entre los que ya llegaron
  ask(wait = MISSING) {
    this.asking = setTimeout(() => {
      this.asking = 0;
      if (this.closed || !this.early.size) return;
      const missing = [];
      for (let n = Math.max(...this.early.keys()); n > this.got; n--) if (!this.early.has(n)) missing.unshift(n);
      this.tell(this.ways(), `R ${missing.join(" ")}`);
      this.ask(2 * MISSING); // (si la red está lenta, insistir seguido la empeora)
    }, wait);
  }

  // Se cortó con un servidor, o no se pudo entrar
  gone(link) {
    if (this.closed) return;
    link.met = false;
    link.failed = !link.ready || Date.now() - link.since < STEADY;
    if (this.links.every((l) => l.failed)) return this.close();
    const back = () => !this.closed && (this.links[this.links.indexOf(link)] = new Link(link.url, this));
    setTimeout(back, link.failed ? AGAIN_AFTER : 200);
  }

  incoming(link, box) {
    this.step(async () => {
      const plain = await crypto.subtle
        .decrypt({ name: "AES-GCM", iv: box.slice(0, 12), additionalData: encoder.encode(this.theirs) }, this.key, box.slice(12))
        .catch(() => null); // (no lo mandó el otro jugador)
      if (plain && !this.closed) this.receive(link, decoder.decode(plain));
    });
  }

  begin() {
    if (this.open) return;
    this.open = true;
    this.handlers.open?.();
  }

  receive(link, plain) {
    if (plain === "W") return void (link.met = false);
    if (plain === "X") {
      link.met = false;
      if (this.open && !this.links.some((l) => l.met)) this.close();
      return;
    }
    if (plain.startsWith("N ")) {
      const [, got, other, answer] = plain.split(" ");
      link.answer = answer === "1";
      // Empezó de nuevo sin despedirse (su página se cerró de golpe): sus mensajes también vuelven a empezar
      if (this.other && this.other !== other) {
        this.got = this.has = 0;
        this.early.clear();
      }
      this.other = other;
      return void (this.has = Math.max(this.has, Number(got) || 0));
    }
    if (plain.startsWith("R ")) return this.repeat(link, new Set(plain.slice(2).split(" ").map(Number)));
    if (plain === "H") {
      const { answer, met } = link;
      Object.assign(link, { answer: false, met: true });
      if (answer && met) return;
      if (!answer) this.greet(link, " 1"); // (el saludo nuestro pudo haber salido antes de que el otro escuchara)
      this.repeat(link);
      return this.begin();
    }
    this.begin(); // (si ya manda mensajes es porque nos escuchó: su respuesta al saludo viene por otro servidor, más lento)
    const cut = plain.indexOf(" ");
    const n = Number(plain.slice(0, cut));
    // Hasta que no llega el que falta no se entrega nada más: si no aparece, la sala nota el silencio y vuelve a conectar
    if (n > this.got && n < this.got + HISTORY) this.early.set(n, plain.slice(cut + 1));
    const before = this.got;
    while (this.early.has(this.got + 1)) {
      const message = this.early.get(++this.got);
      this.early.delete(this.got);
      this.handlers.data?.(message);
    }
    if (this.closed || (this.asking && this.got === before)) return;
    clearTimeout(this.asking);
    this.asking = 0;
    if (this.early.size) this.ask();
  }
}
