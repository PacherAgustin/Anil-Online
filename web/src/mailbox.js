// AÑIL ONLINE: «buzón» de la página al juego (core-patches/mkxp-z-0003-buzon-de-la-pagina.patch).
//
// El motor reserva un bloque en una dirección fija de su memoria y la anuncia en el log ("[anil-web] »n <dir> <tamaño>").
// La página escribe líneas ahí y Ruby las lee en cada cuadro. Es memoria compartida: un solo escritor (la página) y un
// solo lector (el hilo del motor), con dos contadores de bytes que nunca vuelven a cero.
//   [0] marca "ANIL"  [1] tamaño  [2] escritos (página)  [3] leídos (motor)  [16…] datos
const MAGIC = 0x4c494e41;
const HEADER = 16;

export class Mailbox {
  constructor(memory, addr, size) {
    this.memory = memory;
    this.addr = addr;
    this.size = size;
    this.pending = [];
    const h = this.header();
    if (h[0] !== MAGIC || h[1] !== size) throw new Error(`el buzón no está en ${addr}`);
  }

  header() {
    return new Int32Array(this.memory.buffer, this.addr, 4);
  }

  // Agrega una línea. Si no entra (el juego está cargando y no lee), espera en `pending` hasta flush().
  send(line) {
    this.pending.push(new TextEncoder().encode(line.replace(/[\r\n]/g, " ") + "\n"));
    this.flush();
  }

  flush() {
    const h = this.header();
    while (this.pending.length) {
      const bytes = this.pending[0];
      const head = Atomics.load(h, 2) >>> 0;
      const used = (head - (Atomics.load(h, 3) >>> 0)) >>> 0;
      if (bytes.length > this.size) this.pending.shift();
      else if (bytes.length > this.size - used) return false;
      else {
        const data = new Uint8Array(this.memory.buffer, this.addr + HEADER, this.size);
        const start = head & (this.size - 1);
        const first = Math.min(bytes.length, this.size - start);
        data.set(bytes.subarray(0, first), start);
        if (first < bytes.length) data.set(bytes.subarray(first), 0);
        Atomics.store(h, 2, (head + bytes.length) | 0);
        this.pending.shift();
      }
    }
    return true;
  }
}
