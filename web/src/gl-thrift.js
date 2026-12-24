// Menos trabajo para el navegador en cada cuadro, con la misma imagen (o sea: menos calor en el teléfono).
//
// El motor (mkxp-z) dibuja cada cuadrito del piso por separado —en un pueblo son unos 390 por cuadro— y por cada uno le pide
// al navegador que vuelva a poner lo que ya estaba puesto: la textura, sus cuatro ajustes, su tamaño… Son unas 4.700 órdenes
// por cuadro; a 60 cuadros, casi 300.000 por segundo, y en el iPhone cada una viaja a otro proceso. Acá:
//   - se recuerda cómo quedó todo y solo pasa lo que cambia algo;
//   - los dibujos seguidos que son un rectángulo derecho y que comparten todo lo demás (los cuadritos del piso con la misma
//     lámina) se juntan y salen en una sola orden, en el mismo orden. Solo si sus esquinas caen justo en el borde de un
//     píxel: así la cuenta da exactamente lo mismo que haciéndola la placa;
//   - los cuadros repetidos no se dibujan otra vez (abajo, «Cuadros repetidos»).
// Cualquier otra orden primero saca lo que estaba juntado y después pasa como vino.
//
// play.js pega este archivo, tal cual, delante del código del motor: el motor pide su contexto WebGL y le llega ya envuelto.
// Se apaga con ?lab=dibujo:0 (o en el panel del laboratorio).
function thriftyGL(gl) {
  const TRIANGLES = 4;
  const USHORT = 0x1403;
  const FLOAT = 0x1406;
  const STREAM_DRAW = 0x88e0;
  const TEXTURE0 = 0x84c0;
  const TEXTURE_2D = 0x0de1;
  const CORNERS = 0x8892; // ARRAY_BUFFER
  const INDICES = 0x8893; // ELEMENT_ARRAY_BUFFER
  const CORNERS_BINDING = 0x8894;
  const INDICES_BINDING = 0x8895;
  const VAO_BINDING = 0x85b5;
  const READ_FRAMEBUFFER = 0x8ca8;
  const RECT = [0, 1, 2, 2, 3, 0]; // las esquinas de los dos triángulos de un rectángulo, como las numera el motor
  const RECT_BYTES = 128; // un rectángulo del motor: 4 esquinas de 8 números (lugar, lugar en la textura y color)
  const MOST = 1024; // rectángulos juntos
  // Órdenes a las que no les importan ni el VAO ni los búferes
  const ALONE = /^(uniform|blend|clear|texImage|texSubImage|texStorage|copyTex|pixelStorei|stencil|depth|color|framebuffer|bindFramebuffer|bindRenderbuffer|viewport|scissor|enable$|disable$)/;
  // Órdenes que por sí solas no cambian lo que se ve
  const QUIET = /^(viewport|clearColor$|disable$|blend|enableVertexAttribArray|get|is)/;
  const real = {};
  for (let proto = gl; proto && proto !== Object.prototype; proto = Object.getPrototypeOf(proto)) {
    for (const name of Object.getOwnPropertyNames(proto)) {
      if (name === "constructor" || real[name]) continue;
      const { value } = Object.getOwnPropertyDescriptor(proto, name);
      if (typeof value === "function") real[name] = value;
    }
  }
  if (!real.bindVertexArray) return gl; // (WebGL 1: queda como estaba)

  // Lo que pidió el motor y, si se dejó para después, lo que de verdad tiene puesto el navegador
  let unit = 0;
  const textures = []; // la de cada unidad
  let program = null;
  let vao = null;
  let vaoNow = null;
  const none = {}; // (sin VAO)
  let buffer = null; // ARRAY_BUFFER
  let bufferNow = null;

  // Lo juntado
  let count = 0;
  let first = null; // el VAO del primero
  const firstPlace = new Float32Array(16);
  const corners = new Float32Array(MOST * 16);
  let joined = null; // nuestro VAO
  let joinedBuffer = null;
  const STILL = new Float32Array([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]);

  // Cuadros repetidos: si el juego va a menos FPS que la pantalla, entre un cuadro y el siguiente RetroArch vuelve a dibujar
  // el mismo en la página. Si desde el último no cambió nada y lo pide exactamente igual, no se manda: la página sigue
  // mostrando el que tiene, y ni la placa ni el navegador tienen que volver a armar la pantalla.
  let page = true; // lo que se dibuja va a la página (y no a una lámina)
  let news = true; // cambió algo desde el último cuadro que se mandó
  let wipe = 0; // la página está por borrarse: se manda junto con el dibujo
  let again = false; // este cuadro era repetido
  const asked = []; // cómo pidió RetroArch el último
  let at = 0;
  const note = (...values) => {
    for (const value of values) {
      if (asked[at] !== value) {
        asked[at] = value;
        news = true;
      }
      at++;
    }
  };
  const change = () => {
    news = true;
    if (wipe === 0) return;
    real.clear.call(gl, wipe);
    wipe = 0;
  };

  const useVao = (v) => v !== vaoNow && real.bindVertexArray.call(gl, (vaoNow = v));
  const useBuffer = (b) => b !== bufferNow && real.bindBuffer.call(gl, CORNERS, (bufferNow = b));
  // Un rectángulo que el motor cambió y todavía no se mandó: hace falta solo si se dibuja con su propio búfer
  const send = (b) => {
    if (!b || !b.late) return;
    useBuffer(b);
    real.bufferSubData.call(gl, CORNERS, 0, b.rect);
    b.late = false;
  };
  // spriteMat: dónde va el dibujo
  const setPlace = (place, m) => {
    const now = place.now;
    for (let i = 0; i < 16; i++) {
      if (now[i] !== m[i]) {
        now.set(m);
        real.uniformMatrix4fv.call(gl, place, false, m);
        return;
      }
    }
  };
  const prepare = () => {
    joined = real.createVertexArray.call(gl);
    joinedBuffer = real.createBuffer.call(gl);
    const all = new Uint16Array(MOST * 6);
    for (let i = 0; i < all.length; i++) all[i] = Math.floor(i / 6) * 4 + RECT[i % 6];
    useVao(joined);
    real.bindBuffer.call(gl, INDICES, real.createBuffer.call(gl));
    real.bufferData.call(gl, INDICES, all, 0x88e4 /* STATIC_DRAW */);
    useBuffer(joinedBuffer);
    real.enableVertexAttribArray.call(gl, 0);
    real.enableVertexAttribArray.call(gl, 1);
    real.vertexAttribPointer.call(gl, 0, 2, FLOAT, false, 16, 0);
    real.vertexAttribPointer.call(gl, 1, 2, FLOAT, false, 16, 8);
  };
  const flush = () => {
    if (count === 0) return;
    const n = count;
    count = 0;
    change();
    if (n === 1) {
      // (uno solo: como lo pidió el motor)
      setPlace(program.place, firstPlace);
      send(first.rect);
      useVao(first);
    } else {
      if (!joined) prepare();
      setPlace(program.place, STILL);
      useVao(joined);
      useBuffer(joinedBuffer);
      real.bufferData.call(gl, CORNERS, corners, STREAM_DRAW, 0, n * 16);
    }
    real.drawElements.call(gl, TRIANGLES, n * 6, USHORT, 0);
  };
  const settle = () => {
    flush();
    if (vao) send(vao.rect);
    send(buffer);
    useVao(vao);
    useBuffer(buffer);
  };

  for (const name in real) {
    const call = real[name];
    if (name === "isContextLost") continue;
    const before = ALONE.test(name) ? flush : settle;
    const quiet = QUIET.test(name);
    gl[name] = function () {
      before();
      if (!quiet) change();
      else if (page) note(name, ...arguments);
      return call.apply(gl, arguments);
    };
  }

  // --- La página ---
  gl.bindFramebuffer = (target, f) => {
    flush();
    if (wipe !== 0) change();
    if (target !== READ_FRAMEBUFFER) {
      page = !f;
      again = false;
      at = 0;
    }
    real.bindFramebuffer.call(gl, target, f);
  };
  gl.clear = (mask) => {
    flush();
    if (wipe !== 0 || !page) change();
    if (page) wipe = mask;
    else real.clear.call(gl, mask);
  };
  gl.drawArrays = (mode, from, n) => {
    const whole = page && wipe !== 0;
    if (whole) {
      note(mode, from, n, wipe, program, textures[unit]);
      if (!news) {
        wipe = 0;
        again = true;
        return;
      }
    }
    if (again) {
      news = true; // (un cartel de RetroArch encima de un repetido: salen los dos en el próximo)
      return;
    }
    settle();
    change();
    real.drawArrays.call(gl, mode, from, n);
    if (whole) news = false;
  };
  // Cambiarle el tamaño a la página, aunque sea al mismo, la borra
  for (const side of ["width", "height"]) {
    const { get, set } = Object.getOwnPropertyDescriptor(Object.getPrototypeOf(gl.canvas), side);
    Object.defineProperty(gl.canvas, side, {
      configurable: true,
      get,
      set(size) {
        set.call(this, size);
        news = true;
      },
    });
  }

  // --- Texturas ---
  gl.activeTexture = (which) => {
    if (which - TEXTURE0 === unit) return;
    flush();
    unit = which - TEXTURE0;
    real.activeTexture.call(gl, which);
  };
  gl.bindTexture = (target, texture) => {
    texture ||= null;
    if (target === TEXTURE_2D) {
      if (textures[unit] === texture) return;
      flush();
      textures[unit] = texture;
    } else flush();
    real.bindTexture.call(gl, target, texture);
  };
  gl.deleteTexture = (texture) => {
    flush();
    real.deleteTexture.call(gl, texture);
    textures.forEach((t, i) => t === texture && (textures[i] = null));
  };
  gl.texParameteri = (target, name, value) => {
    const t = target === TEXTURE_2D && textures[unit];
    if (t) {
      const known = (t.known ||= {});
      if (known[name] === value) return;
      known[name] = value;
    }
    flush();
    change();
    real.texParameteri.call(gl, target, name, value);
  };
  gl.texParameterf = (target, name, value) => {
    const t = target === TEXTURE_2D && textures[unit];
    if (t && t.known) delete t.known[name];
    flush();
    change();
    real.texParameterf.call(gl, target, name, value);
  };

  // --- Programas y sus valores ---
  gl.useProgram = (p) => {
    p ||= null;
    if (p === program) return;
    flush();
    program = p;
    real.useProgram.call(gl, p);
  };
  gl.getUniformLocation = (p, name) => {
    const place = real.getUniformLocation.call(gl, p, name);
    if (place && name === "spriteMat") {
      place.now = new Float32Array(16).fill(NaN); // lo que tiene puesto (todavía no se sabe)
      place.asked = new Float32Array(16);
      p.place = place;
    }
    return place;
  };
  gl.uniformMatrix4fv = function (place, transpose, data, from, length) {
    if (place && place.asked && place === program?.place && !transpose && length === 16) {
      const asked = place.asked;
      for (let i = 0; i < 16; i++) asked[i] = data[from + i];
      return;
    }
    flush();
    change();
    if (place && program && place === program.place) program.place = null; // (puesta de otra forma: ese programa queda afuera)
    real.uniformMatrix4fv.apply(gl, arguments);
  };
  gl.uniform2f = (place, x, y) => {
    if (place) {
      if (place.x === x && place.y === y) return;
      place.x = x;
      place.y = y;
    }
    flush();
    change();
    real.uniform2f.call(gl, place, x, y);
  };
  gl.uniform2fv = function (place) {
    if (place) place.x = undefined;
    flush();
    change();
    real.uniform2fv.apply(gl, arguments);
  };

  // --- Rectángulos (VAO y búferes) ---
  gl.bindVertexArray = (v) => {
    vao = v || null;
  };
  gl.deleteVertexArray = (v) => {
    settle();
    real.deleteVertexArray.call(gl, v);
    if (v && v === vaoNow) vao = vaoNow = null;
  };
  gl.vertexAttribPointer = (index, size, type, normalized, stride, offset) => {
    settle();
    if (page) note(buffer, index, size, type, stride, offset);
    real.vertexAttribPointer.call(gl, index, size, type, normalized, stride, offset);
    if (!vao || index > 1) return;
    const fits = size === 2 && type === FLOAT && stride === 32 && offset === index * 8;
    vao[index] = fits ? buffer : null;
    vao.rect = vao[0] && vao[0] === vao[1] ? vao[0] : null;
  };
  gl.disableVertexAttribArray = (index) => {
    settle();
    real.disableVertexAttribArray.call(gl, index);
    if (vao && index < 2) vao[index] = vao.rect = null;
  };
  gl.bindBuffer = (target, b) => {
    b ||= null;
    if (target === CORNERS) {
      buffer = b;
      return;
    }
    if (target === INDICES) {
      settle();
      (vao || none).indices = b;
    } else send(b);
    real.bindBuffer.call(gl, target, b);
  };
  gl.deleteBuffer = (b) => {
    settle();
    real.deleteBuffer.call(gl, b);
    if (!b) return;
    if (b === buffer) buffer = bufferNow = null;
    const v = vao || none;
    if (v.indices === b) v.indices = null;
    if (v[0] === b || v[1] === b) v[0] = v[1] = v.rect = null;
  };
  gl.bufferData = function (target, data, usage, at, length) {
    settle();
    change();
    real.bufferData.apply(gl, arguments);
    if (target === CORNERS && buffer) {
      buffer.rect = data === RECT_BYTES ? new Float32Array(RECT_BYTES / 4) : null;
      buffer.late = false;
    } else if (target === INDICES) {
      const b = (vao || none).indices;
      if (b) b.rects = length >= 12 && at % 2 === 0 && new Uint16Array(data.buffer, data.byteOffset + at, 6).every((v, i) => v === RECT[i]);
    }
  };
  let heap = null;
  gl.bufferSubData = function (target, to, data, at, length) {
    if (target === CORNERS && buffer && buffer.rect) {
      if (to === 0 && length === RECT_BYTES && data.BYTES_PER_ELEMENT === 1 && (data.byteOffset + at) % 4 === 0) {
        if (count === 1 && first.rect === buffer) flush();
        if (heap === null || heap.buffer !== data.buffer) heap = new Float32Array(data.buffer);
        const rect = buffer.rect;
        const from = (data.byteOffset + at) / 4;
        for (let i = 0; i < 32; i++) rect[i] = heap[from + i];
        buffer.late = true;
        return;
      }
      settle();
      buffer.rect = null; // (cambiado de a pedazos: ese rectángulo queda afuera)
    } else settle();
    change();
    if (target === INDICES && (vao || none).indices) (vao || none).indices.rects = false;
    real.bufferSubData.apply(gl, arguments);
  };
  gl.readPixels = function (x, y, width, height, format, type, data, at) {
    if (lost) return data.fill(0, at, at + width * height * 4);
    settle();
    change();
    real.readPixels.apply(gl, arguments);
  };
  gl.getParameter = (name) => {
    if (name === VAO_BINDING) return vao;
    if (name === INDICES_BINDING) return (vao || none).indices || null;
    if (name === CORNERS_BINDING) return buffer;
    settle();
    return real.getParameter.call(gl, name);
  };

  gl.drawElements = (mode, n, type, offset) => {
    const place = program !== null && program.place;
    if (place) {
      const m = place.asked;
      const rect = vao !== null && vao.rect && vao.rect.rect;
      if (
        rect && n === 6 && mode === TRIANGLES && type === USHORT && offset === 0 && vao.indices && vao.indices.rects &&
        m[1] === 0 && m[4] === 0 && m[2] === 0 && m[3] === 0 && m[6] === 0 && m[7] === 0 && m[14] === 0 && m[15] === 1
      ) {
        if (count === MOST) flush();
        let whole = true;
        for (let from = 0, to = count * 16; from < 32; from += 8, to += 4) {
          const x = m[0] * rect[from] + m[12];
          const y = m[5] * rect[from + 1] + m[13];
          whole &&= x === Math.floor(x) && y === Math.floor(y);
          corners[to] = x;
          corners[to + 1] = y;
          corners[to + 2] = rect[from + 2];
          corners[to + 3] = rect[from + 3];
        }
        if (whole) {
          if (count === 0) {
            first = vao;
            firstPlace.set(m);
          }
          count++;
          return;
        }
      }
    }
    settle();
    change();
    if (place) setPlace(place, place.asked);
    real.drawElements.call(gl, mode, n, type, offset);
  };

  // --- Si el navegador corta los gráficos (pasa al volver de otra app, o si el proceso que dibuja se cae) ---
  // Se pierde todo lo que había en la placa. Cuando los devuelve, el motor pide el contexto otra vez y vuelve a cargar todo.
  let lost = false;
  gl.canvas?.addEventListener?.("webglcontextlost", () => (lost = true));
  gl.fresh = () => {
    lost = again = false;
    page = news = true;
    unit = wipe = count = textures.length = asked.length = at = 0;
    program = vao = vaoNow = buffer = bufferNow = first = joined = joinedBuffer = null;
    for (const name in none) delete none[name];
  };
  return gl;
}

// El motor pide el contexto con getContext: le llega envuelto. Y sin profundidad ni plantilla en el canvas (las pide pero
// no las usa: son casi 12 MB que la placa guardaba y volvía a leer en cada cuadro)
for (const Canvas of [globalThis.OffscreenCanvas, globalThis.HTMLCanvasElement]) {
  if (!Canvas) continue;
  const { getContext } = Canvas.prototype;
  Canvas.prototype.getContext = function (kind, options) {
    if (kind === "webgl2") options = { ...options, depth: false, stencil: false };
    const context = getContext.call(this, kind, options);
    if (kind !== "webgl2" || !context) return context;
    if (!context.fresh) return thriftyGL(context);
    context.fresh();
    return context;
  };
}
