// AÑIL ONLINE: el puente, para cuando la red no deja conectar directo (pasa sobre todo con datos móviles).
//
// Los dos se conectan a servidores públicos de mensajes (MQTT por WebSocket) y se hablan por un canal con nombre al azar.
// Esos servidores ven solo textos cifrados (AES-GCM): el nombre del canal y la clave los inventa el que entra a la sala, y
// viajan con su pedido de conexión por el servidor de encuentro. Son servidores para pruebas, sin garantía, así que todo se
// manda por todos a la vez y el que recibe descarta lo repetido: si uno falla, la partida ni se entera.
// Para room.js es igual que un canal de PeerJS.
//
// (broker.emqx.io no sirve: deja pasar unos 10 mensajes y después los frena. mqtt.eclipseprojects.io no responde:
// dic-2026. Se ven en la prueba de la sala del CI.)
const SERVERS = [
  "wss://broker.hivemq.com:8884/mqtt",
  "wss://test.mosquitto.org:8081/mqtt",
  // En el puerto de las páginas comunes, por si la red bloquea los otros. (Ese usuario y esa contraseña son de todos: están
  // en su documentación)
  "wss://public:public@public.cloud.shiftr.io",
];
const ALIVE_EVERY = 30000;
const MAX_PACKET = 100000;
const HISTORY = 300; // los últimos mensajes, para el servidor que termina de conectar después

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

// Un servidor: lo justo de MQTT para escribir en un canal y escuchar en otro. `farewell` queda guardado allá: el servidor
// lo manda por nosotros si esta página se cierra de golpe.
class Link {
  constructor(url, mine, theirs, farewell, bridge) {
    Object.assign(this, { url, mine, theirs, bridge });
    const { protocol, host, pathname, username, password } = new URL(url);
    const account = username ? [text(username), text(password)] : [];
    this.host = host;
    this.ready = false;
    this.met = false; // el otro jugador también está en este servidor
    this.rest = new Uint8Array(0);
    this.ws = new WebSocket(`${protocol}//${host}${pathname}`, "mqtt");
    this.ws.binaryType = "arraybuffer";
    this.ws.onopen = () =>
      this.raw(packet(0x10, text("MQTT"), [4, username ? 0xc6 : 6, 0, 90], text("anil" + hex(8)), text(mine), field(farewell), ...account));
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
    this.history = [];
    this.got = 0;
    this.early = new Map(); // los que llegaron antes que otro anterior
    // Cifrar y descifrar no es inmediato: todo lo que lo necesita se hace de a uno, en orden
    this.work = Promise.resolve();
    this.step(async () => {
      const raw = Uint8Array.from(k.match(/../g), (x) => parseInt(x, 16));
      this.key = await crypto.subtle.importKey("raw", raw, "AES-GCM", false, ["encrypt", "decrypt"]);
      this.farewell = await this.seal("X");
      if (!this.closed) this.links = servers.map((url) => new Link(url, this.mine, this.theirs, this.farewell, this));
    });
    this.timer = setInterval(() => this.links.forEach((l) => l.alive()), ALIVE_EVERY);
  }

  on(event, fn) {
    this.handlers[event] = fn;
  }

  send(message) {
    const plain = `${++this.sent} ${message}`;
    this.step(async () => {
      const box = await this.seal(plain);
      this.history.push(box);
      if (this.history.length > HISTORY) this.history.shift();
      for (const l of this.links) l.publish(box);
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

  async seal(plain) {
    const iv = crypto.getRandomValues(new Uint8Array(12));
    const box = await crypto.subtle.encrypt({ name: "AES-GCM", iv, additionalData: encoder.encode(this.mine) }, this.key, encoder.encode(plain));
    return join(iv, new Uint8Array(box));
  }

  greet(link) {
    this.step(async () => link.publish(await this.seal("H")));
  }

  // Se cortó con un servidor
  gone(link) {
    this.links = this.links.filter((l) => l !== link);
    this.unmet(link);
  }

  // El otro jugador ya no está en ese servidor. Si no queda ninguno en común, se terminó
  unmet(link) {
    link.met = false;
    if (!this.links.length || (this.open && !this.links.some((l) => l.met))) this.close();
  }

  incoming(link, box) {
    this.step(async () => {
      const plain = await crypto.subtle
        .decrypt({ name: "AES-GCM", iv: box.slice(0, 12), additionalData: encoder.encode(this.theirs) }, this.key, box.slice(12))
        .catch(() => null); // (no lo mandó el otro jugador)
      if (plain && !this.closed) this.receive(link, decoder.decode(plain));
    });
  }

  receive(link, plain) {
    if (plain === "X") return this.unmet(link);
    if (plain === "H") {
      if (link.met) return;
      link.met = true;
      this.greet(link); // (el saludo nuestro pudo haber salido antes de que el otro escuchara)
      this.step(() => this.history.forEach((old) => link.publish(old)));
      if (this.open) return;
      this.open = true;
      return this.handlers.open?.();
    }
    const cut = plain.indexOf(" ");
    const n = Number(plain.slice(0, cut));
    // Si uno se pierde en todos lados no se entrega nada más: la sala nota el silencio y vuelve a conectar
    if (n > this.got && n < this.got + HISTORY) this.early.set(n, plain.slice(cut + 1));
    while (this.early.has(this.got + 1)) {
      const message = this.early.get(++this.got);
      this.early.delete(this.got);
      this.handlers.data?.(message);
    }
  }
}
