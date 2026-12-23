// AÑIL ONLINE: el puente, para cuando la red no deja conectar directo (pasa sobre todo con datos móviles).
//
// Los dos se conectan a un servidor público de mensajes (MQTT por WebSocket) y se hablan por un canal con nombre al azar.
// Ese servidor ve solo textos cifrados (AES-GCM): el nombre del canal y la clave los inventa el que entra a la sala, y
// viajan con su pedido de conexión por el servidor de encuentro. Para room.js es igual que un canal de PeerJS.
const SERVERS = ["wss://broker.emqx.io:8084/mqtt", "wss://broker.hivemq.com:8884/mqtt", "wss://test.mosquitto.org:8081/mqtt"];
const ALIVE_EVERY = 30000;
const MAX_PACKET = 100000;

const encoder = new TextEncoder();
const decoder = new TextDecoder();
const hex = (size) => [...crypto.getRandomValues(new Uint8Array(size))].map((b) => b.toString(16).padStart(2, "0")).join("");

// Lo que necesitan los dos para encontrarse. El número elige el servidor: si uno no anda, el próximo intento va a otro.
export const newBridge = (n) => ({ s: n % 100, t: hex(12), k: hex(16) });
export const isBridge = (b) => !!b && Number.isInteger(b.s) && b.s >= 0 && /^[0-9a-f]{24}$/.test(b.t) && /^[0-9a-f]{32}$/.test(b.k);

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

export class Bridge {
  constructor({ s, t, k }, host, servers = SERVERS) {
    this.url = servers[s % servers.length];
    this.open = false;
    this.closed = false;
    this.handlers = {};
    this.mine = `anil-online/${t}/${host ? 1 : 2}`;
    this.theirs = `anil-online/${t}/${host ? 2 : 1}`;
    this.sent = 0;
    this.got = 0;
    this.early = new Map(); // los que llegaron antes que otro anterior
    this.rest = new Uint8Array(0);
    // Cifrar y descifrar no es inmediato: todo lo que lo necesita se hace de a uno, en orden
    const key = Uint8Array.from(k.match(/../g), (x) => parseInt(x, 16));
    this.work = crypto.subtle.importKey("raw", key, "AES-GCM", false, ["encrypt", "decrypt"]).then((made) => (this.key = made));
    this.ws = new WebSocket(this.url, "mqtt");
    this.ws.binaryType = "arraybuffer";
    this.ws.onopen = () => this.step(() => this.hello());
    this.ws.onmessage = ({ data }) => this.read(new Uint8Array(data));
    this.ws.onclose = () => this.close();
    this.timer = setInterval(() => this.raw(packet(0xc0)), ALIVE_EVERY);
  }

  on(event, fn) {
    this.handlers[event] = fn;
  }

  send(message) {
    this.put(`${++this.sent} ${message}`);
  }

  close() {
    if (this.closed) return;
    this.closed = true;
    clearInterval(this.timer);
    // (primero sale lo que quedaba por mandar)
    if (this.open) this.put("X");
    this.open = false;
    this.step(() => {
      this.raw(packet(0xe0));
      this.ws.close();
    });
    this.handlers.close?.();
  }

  // --- De acá para abajo, solo adentro ---

  raw(data) {
    if (this.ws.readyState === 1) this.ws.send(data);
  }

  step(fn) {
    this.work = this.work.then(fn).catch(() => this.close());
  }

  async seal(plain) {
    const iv = crypto.getRandomValues(new Uint8Array(12));
    const box = await crypto.subtle.encrypt({ name: "AES-GCM", iv, additionalData: encoder.encode(this.mine) }, this.key, encoder.encode(plain));
    return join(iv, new Uint8Array(box));
  }

  put(plain) {
    this.step(async () => this.raw(packet(0x30, text(this.mine), await this.seal(plain))));
  }

  // Al entrar se le deja al servidor la despedida («X»): la manda él si esta página se cierra de golpe
  async hello() {
    this.raw(packet(0x10, text("MQTT"), [4, 6, 0, 90], text("anil" + hex(8)), text(this.mine), field(await this.seal("X"))));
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
      if (size > MAX_PACKET) return this.close();
      if (b.length < at + size) return;
      this.rest = b.slice(at + size);
      this.take(b[0] >> 4, b.slice(at, at + size));
    }
  }

  take(type, body) {
    if (type === 2) {
      if (body[1] !== 0) return this.close();
      this.raw(packet(0x82, [0, 1], text(this.theirs), [0]));
    } else if (type === 9) {
      if (body[2] & 128) return this.close();
      this.put("H");
    } else if (type === 3) {
      const box = body.slice(2 + (body[0] << 8) + body[1]);
      this.step(async () => {
        const plain = await crypto.subtle
          .decrypt({ name: "AES-GCM", iv: box.slice(0, 12), additionalData: encoder.encode(this.theirs) }, this.key, box.slice(12))
          .catch(() => null); // (no lo mandó el otro jugador)
        if (plain && !this.closed) this.receive(decoder.decode(plain));
      });
    }
  }

  receive(plain) {
    if (plain === "X") return this.close();
    if (plain === "H") {
      if (this.open) return;
      this.put("H"); // (el nuestro pudo haber salido antes de que el otro escuchara)
      this.open = true;
      return this.handlers.open?.();
    }
    const cut = plain.indexOf(" ");
    const n = Number(plain.slice(0, cut));
    // Si uno se pierde no se entrega nada más: la sala nota el silencio y vuelve a conectar
    if (n > this.got && n < this.got + 500) this.early.set(n, plain.slice(cut + 1));
    while (this.early.has(this.got + 1)) {
      const message = this.early.get(++this.got);
      this.early.delete(this.got);
      this.handlers.data?.(message);
    }
  }
}
