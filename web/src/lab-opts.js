// LABORATORIO: interruptores de las optimizaciones (ver OPTIMIZACIONES.md).
//
// Cada optimización que toca el juego real queda detrás de un interruptor, para poder compararla en el iPhone
// con y sin ella. Los valores se guardan en este navegador (localStorage «online-interruptores») y se cambian en el
// panel «🧪 Laboratorio» de la pantalla de inicio del motor, o por una vez con la dirección:
//   play.html?lab=gc:full,img:0      (los que no se nombran quedan como estén guardados)
// La página le pasa los valores al script de compatibilidad (module AnilWebLab, OPTS) y el log los anota al
// empezar («[anil-web] laboratorio: …»); cada optimización anota además sus tiempos.
import { onlineKey } from "./online.js";

const STORE = onlineKey("interruptores");

// def: valor por defecto. Solo pasan a main con un valor por defecto que midió mejor (OPTIMIZACIONES.md).
export const LAB_SWITCHES = [
  {
    id: "gc",
    name: "Limpieza de memoria al cambiar de mapa y antes de combatir (RPG::Cache.clear)",
    def: "rapida",
    values: {
      full: "completa de una vez (como antes)",
      inc: "completa, repartida en varios cuadros",
      rapida: "solo la rápida (objetos nuevos)",
      no: "no forzarla (Ruby limpia cuando le hace falta)",
    },
  },
  {
    id: "img",
    name: "Caché de imágenes ya leídas (megapíxeles; 0 = sin caché)",
    def: "4",
    values: { 0: "sin caché (como antes)", 2: "2", 4: "4", 8: "8" },
  },
  {
    id: "pre",
    name: "Precalentar los efectos de dibujo al empezar (sin que se vea)",
    def: "1",
    values: { 0: "no (como antes)", 1: "sí" },
  },
  {
    id: "tiles",
    name: "Guardar el tileset y los autotiles del mapa anterior (puertas y vuelta de los combates)",
    def: "1",
    values: { 0: "no (como antes)", 1: "1 mapa anterior", 2: "2 mapas anteriores" },
  },
  {
    id: "oscuro",
    name: "Oscuridad de las cuevas oscuras (Túnel Roca): círculos de luz más rápidos (mismo dibujo)",
    def: "1",
    values: { 0: "no (como antes)", 1: "sí" },
  },
  {
    id: "eventos",
    name: "El mapa sin repetir trabajo: eventos quietos, personajes que no cambiaron, sombras, huellas y escaleras (mismo resultado)",
    def: "1",
    values: { 0: "no (como antes)", 1: "sí" },
  },
  {
    id: "aleatorio",
    name: "Randomizer: movimientos al azar sin tirones al aparecer salvajes de especies nuevas (mismo sorteo)",
    def: "1",
    values: { 0: "no (como antes)", 1: "sí" },
  },
  {
    id: "pokedex",
    name: "Pokédex: página de datos sin esperar segundos al cambiar de especie (mismas listas)",
    def: "1",
    values: { 0: "no (como antes)", 1: "sí" },
  },
  {
    id: "rutas",
    name: "Recordar qué imágenes y sonidos existen (mochila, equipo, menús y sonidos sin buscarlos en el disco cada vez)",
    def: "1",
    values: { 0: "no (como antes)", 1: "sí" },
  },
  {
    id: "mochila",
    name: "Mochila: no volver a dibujar los paneles del equipo que no cambiaron al mover el cursor (mismo dibujo)",
    def: "1",
    values: { 0: "no (como antes)", 1: "sí" },
  },
  {
    id: "especies",
    name: "Randomizer: todas las especies desde el principio, legendarios y pseudolegendarios incluidos (mismas generaciones y niveles; CAMBIA EL JUEGO, pedido)",
    def: "1",
    values: { 0: "no (como el juego: especies según medallas)", 1: "sí" },
  },
  {
    id: "dibujo",
    name: "Dibujo: no repetirle al navegador lo que ya está puesto y juntar los cuadritos del piso (misma imagen, menos calor; se aplica al recargar la página)",
    def: "1",
    values: { 0: "no (como antes)", 1: "sí" },
  },
  {
    id: "lienzo",
    name: "Lienzo del tamaño del juego, que agranda el navegador (misma imagen, menos calor; se aplica al recargar la página)",
    def: "1",
    values: { 0: "no: de toda la pantalla (como antes)", 1: "sí" },
  },
  {
    id: "nucleo",
    name: "Motor (se aplica al recargar la página)",
    def: "normal",
    values: {
      normal: "normal (como antes)",
      rapido: "rápido: Ruby sin controles de límites de memoria (~25 % más rápido; menos protegido ante errores internos)",
    },
  },
  {
    id: "banco",
    name: "Banco de medición (solo el juego de prueba)",
    def: "0",
    values: { 0: "no", 1: "sí: mide al empezar y lo anota en el log" },
  },
];

function parse(text) {
  const out = {};
  for (const part of String(text || "").split(/[,;\s]+/)) {
    const m = /^([a-z]+)[:=](.+)$/.exec(part.trim());
    if (m) out[m[1]] = m[2];
  }
  return out;
}

function valid(sw, v) {
  return v != null && Object.prototype.hasOwnProperty.call(sw.values, String(v));
}

function loadSaved() {
  try {
    return JSON.parse(localStorage.getItem(STORE) || "{}") || {};
  } catch {
    return {};
  }
}

// Valores efectivos: dirección (?lab=…) > guardados > por defecto
export function labOptions(search = location.search) {
  const saved = loadSaved();
  const url = parse(new URLSearchParams(search).get("lab"));
  const opts = {};
  for (const sw of LAB_SWITCHES) {
    const v = valid(sw, url[sw.id]) ? url[sw.id] : valid(sw, saved[sw.id]) ? saved[sw.id] : sw.def;
    opts[sw.id] = String(v);
  }
  return opts;
}

export function saveLabOptions(opts) {
  const keep = {};
  for (const sw of LAB_SWITCHES) if (valid(sw, opts[sw.id])) keep[sw.id] = String(opts[sw.id]);
  localStorage.setItem(STORE, JSON.stringify(keep));
}

export function describeLabOptions(opts) {
  return LAB_SWITCHES.map((sw) => `${sw.id}=${opts[sw.id]}${opts[sw.id] === sw.def ? "" : " (cambiado)"}`).join(" · ");
}

// Las opciones van al principio del script de compatibilidad (después de la línea de codificación), como
// constante de Ruby. Solo letras y números: nada que se pueda escapar del texto.
export function compatWithLab(compatRb, opts) {
  const pairs = LAB_SWITCHES.map((sw) => `"${sw.id}" => "${String(opts[sw.id]).replace(/[^A-Za-z0-9_.-]/g, "")}"`);
  const head = `module AnilWebLab\n  OPTS = { ${pairs.join(", ")} }.freeze\nend\n`;
  const nl = compatRb.indexOf("\n");
  return compatRb.slice(0, nl + 1) + head + compatRb.slice(nl + 1);
}

// Panel «🧪 Laboratorio» (antes de jugar): un selector por interruptor. onChange recibe los valores nuevos.
export function mountLabPanel(container, opts, onChange) {
  const box = document.createElement("details");
  box.id = "labpanel";
  const sum = document.createElement("summary");
  sum.textContent = "🧪 Laboratorio: interruptores";
  box.append(sum);
  for (const sw of LAB_SWITCHES) {
    const row = document.createElement("label");
    row.className = "labrow";
    const name = document.createElement("span");
    name.textContent = sw.name;
    const sel = document.createElement("select");
    sel.dataset.sw = sw.id;
    for (const [v, text] of Object.entries(sw.values)) {
      const o = document.createElement("option");
      o.value = v;
      o.textContent = text + (v === sw.def ? " ← por defecto" : "");
      sel.append(o);
    }
    sel.value = opts[sw.id];
    sel.onchange = () => {
      opts[sw.id] = sel.value;
      saveLabOptions(opts);
      onChange?.(opts);
    };
    row.append(name, sel);
    box.append(row);
  }
  const reset = document.createElement("button");
  reset.type = "button";
  reset.className = "btn secondary";
  reset.textContent = "Volver a los valores por defecto";
  reset.onclick = () => {
    for (const sw of LAB_SWITCHES) opts[sw.id] = sw.def;
    saveLabOptions(opts);
    for (const sel of box.querySelectorAll("select")) sel.value = opts[sel.dataset.sw];
    onChange?.(opts);
  };
  box.append(reset);
  container.append(box);
  return box;
}
