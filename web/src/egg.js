// AÑIL ONLINE: la pantalla de carga (pedido del usuario), en pixel art y sin palabras. Un huevo se va rajando mientras carga el
// juego, con una barrita abajo de lo que lleva cargado, y cuando está listo sale un Pokémon al azar (hatchling.js). Recién ahí
// aparece el juego, que esperó en su primer cuadro (`hatch` en zz-anil-web.rb).

const SIZE = 32; // puntos de lado del huevo (4 px de la página cada uno: play.css)
const BAR = 34; // fila de la barrita
const TICK = 80; // ms por cuadro
const LIGHT = 8; // cuadro en que el huevo se vuelve luz, desde que el juego está listo
const OUT = 13; // cuadro en que aparece el Pokémon
const END = 36;
export const HATCH = (END * TICK) / 1000; // s

const near = (x, y, cx, cy, r) => (x - cx) ** 2 + (y - cy) ** 2 < r * r;
const SHAKE = [0.1, 0.17, 0.1, -0.1, -0.17, -0.1];
const SPOTS = [[-3.6, -3.4, 2.3], [3.4, 0.6, 2.7], [-2.6, 5.4, 2.1], [2.6, -7, 1.6]];
const STARS = [[5, 9, 0], [27, 6, 3], [25, 19, 6]]; // dónde y cuándo
const HOP = [0, 8, 16, 20, 20, 16, 8, 0, 0, 0, 8, 16, 16, 8]; // px de los saltitos

// De qué color es cada punto del huevo (nada: transparente), girado `a` alrededor de su base y rajado hasta `wide` del medio
function shell(x, y, a, wide, lit) {
  const [dx, dy, c, s] = [x - 16, y - 27.5, Math.cos(a), Math.sin(a)];
  const u = dx * c + dy * s;
  const v = dy * c - dx * s + 11;
  const rim = (u / (8.4 + 0.17 * v)) ** 2 + (v / 11) ** 2;
  if (rim > 1) return ground(x, y);
  if (lit) return "fffbe0";
  const crack = v + 1.5 + [0, 1, 2, 1][((Math.floor(u) % 4) + 4) % 4] * 1.1;
  if (Math.abs(u) < wide && crack > 0 && crack < 1.15) return "4c3b2a";
  if (rim > 0.8) return u + v > 2 ? "b59d6c" : "d9c795";
  for (const [su, sv, r] of SPOTS) if (near(u, v, su, sv, r)) return u + v > 3 ? "4f9d5f" : "72c47c";
  return near(u, v, -3.4, -6, 1.5) ? "ffffff" : u + v > 6 ? "e0d0a0" : "f8f0d2";
}
const ground = (x, y) => (((x - 16) / 8) ** 2 + ((y - 28.5) / 1.5) ** 2 < 1 ? "1f212c" : "");

// La luz: el huevo entero, después rayos que se abren, y estrellitas alrededor del Pokémon
function light(x, y, t) {
  const k = (t - LIGHT) / 8;
  const [dx, dy] = [Math.abs(x - 16), Math.abs(y - 16)];
  const d = Math.hypot(dx, dy);
  const from = k < 0.5 ? 13 : 4 + 9 * k;
  if (k > 0.2 && k < 1.1 && (dx < 1 || dy < 1 || Math.abs(dx - dy) < 1) && d > from && d < Math.min(16.5, from + 5)) return k > 0.7 ? "f6de72" : "fffbe0";
  if (k < 0.5) return shell(x, y, 0, 0, true);
  if (d < 11 * (1 - k)) return "fffbe0";
  for (const [sx, sy, at] of STARS) {
    const age = t - OUT - 2 - at;
    const [w, h] = [Math.abs(x - 0.5 - sx), Math.abs(y - 0.5 - sy)];
    if (age < 0 || age > 7 || Math.min(w, h) > 0.5) continue;
    if (w + h < 0.5) return "fffbe0";
    if (w + h < (age < 2 || age > 5 ? 1.5 : 2.5)) return "f6de72";
  }
  return ground(x, y);
}

/**
 * Pone el huevo en esa caja (dos <canvas>: el huevo y el Pokémon). `share`: cuánto lleva cargado, de 0 a 1. `pokemon`: el que va
 * a salir ({ frames, unit, foot }, hatchling.js). Devuelve { hatch, stop }: el juego está listo (promesa: ya salió) y sacarlo.
 */
export function startEgg(box, share, pokemon) {
  const [egg, creature] = box.querySelectorAll("canvas");
  const g = egg.getContext("2d");
  let from = Date.now();
  let born = null; // el que sale, y a quién avisarle que ya salió
  let last = -1;

  const draw = () => {
    const t = Math.floor((Date.now() - from) / TICK);
    if (t === last) return;
    last = t;
    if (born && t >= END) return born.done();
    const loaded = born ? 1 : share();
    const beat = t % 24;
    const shaking = born || loaded > 0.8 ? t % 6 : beat > 13 && beat < 20 && loaded > 0.4 ? beat - 14 : beat - 6;
    const wide = born || loaded > 0.7 ? 10 : loaded > 0.45 ? 6.4 : loaded > 0.2 ? 3.6 : 0;
    g.clearRect(0, 0, egg.width, egg.height);
    const paint = (x, y, color) => {
      g.fillStyle = "#" + color;
      g.fillRect(x, y, 1, 1);
    };
    for (let y = 0; y < SIZE; y++) {
      for (let x = 0; x < SIZE; x++) {
        const color = born && t >= LIGHT ? light(x + 0.5, y + 0.5, t) : shell(x + 0.5, y + 0.5, SHAKE[shaking] || 0, wide);
        if (color) paint(x, y, color);
      }
    }
    const filled = Math.round(SIZE * loaded);
    if (!born || t < OUT) for (let x = 0; x < SIZE; x++) paint(x, BAR, x >= filled ? "3d3d3d" : x === filled - 1 && t % 4 < 2 ? "e4ffd0" : "99d770");
    if (born && t >= OUT) step(born.who, t - OUT);
  };
  const step = ({ frames, unit, foot }, t) => {
    const frame = frames[Math.floor(t / 2) % frames.length];
    if (creature.hidden) {
      Object.assign(creature, { width: frame.width, height: frame.height, hidden: false });
      Object.assign(creature.style, { width: `${frame.width * unit}px`, left: `${64 - foot.x * unit}px`, top: `${110 - foot.y * unit}px` });
    }
    const p = creature.getContext("2d");
    p.clearRect(0, 0, creature.width, creature.height);
    p.drawImage(frame, 0, 0);
    creature.style.transform = `translateY(${-(HOP[t - 3] || 0)}px)`;
    creature.style.filter = t < 2 ? "brightness(0) invert(1)" : ""; // (primero, de luz)
  };

  creature.hidden = true;
  box.hidden = false;
  draw();
  const timer = setInterval(draw, TICK / 4); // (el cuadro sale del reloj: si la página estuvo tapada, sigue por donde va)
  const stop = () => {
    clearInterval(timer);
    box.hidden = true;
  };
  return {
    stop,
    hatch: () =>
      new Promise((resolve) => {
        born = {
          who: pokemon(),
          done: () => {
            stop();
            resolve();
          },
        };
        from = Date.now();
      }),
  };
}
