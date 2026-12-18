// Log visible en pantalla (en el iPhone no hay consola de desarrollador).
//
// - Se guarda siempre el principio (el arranque, lo más útil) y el final; si una sesión larga
//   junta demasiadas líneas, se descartan las del medio.
// - Las líneas del motor que se repiten igualitas (p. ej. RetroArch probando una docena de
//   contextos de OpenGL) se muestran 2 veces y después solo se cuentan. La salida del juego
//   ("[mkxp-z stdout]") y nuestras propias líneas no se ocultan nunca.
// - El panel muestra una FOTO del log al abrirlo: no se actualiza solo, porque reemplazar el texto
//   cada pocos segundos borraba la selección del usuario y no lo dejaba copiar.
const HEAD_MAX = 400;
const TAIL_MAX = 1600;
const head = [];
const tail = [];
let droppedMiddle = 0;
let total = 0; // líneas agregadas en total (para mostrar "+N nuevas")

const seen = new Map();
let hiddenRepeats = 0;

let box, ta, info, copyBtn;
let shownTotal = 0;

function fmt(a) {
  if (a instanceof Error) return a.stack || String(a);
  if (typeof a === "object" && a !== null) {
    try {
      return JSON.stringify(a);
    } catch {
      return String(a);
    }
  }
  return String(a);
}

function push(line) {
  total++;
  if (head.length < HEAD_MAX) return head.push(line);
  tail.push(line);
  if (tail.length > TAIL_MAX) {
    tail.shift();
    droppedMiddle++;
  }
}

// Líneas del motor (empiezan con "[") repetidas: se muestran 2 veces y el resto se cuenta.
function isRepeat(msg) {
  if (!msg.startsWith("[") || /stdout\]|stderr\]|msgbox\]/.test(msg)) return false;
  if (seen.size > 5000) seen.clear();
  const n = (seen.get(msg) || 0) + 1;
  seen.set(msg, n);
  return n > 2;
}

const stamp = () => new Date().toISOString().slice(11, 23);
const repeatsLine = (n) => `${stamp()} (… ${n} línea${n === 1 ? "" : "s"} repetida${n === 1 ? "" : "s"} del motor, ocultas)`;

export function addLog(level, ...args) {
  const msg = args.map(fmt).join(" ").replace(/\s+$/, "");
  if (!msg || /^\.+$/.test(msg.trim())) return; // RetroArch imprime un "." suelto después de los logs de shaders
  if (isRepeat(msg)) {
    hiddenRepeats++;
    return;
  }
  if (hiddenRepeats) {
    push(repeatsLine(hiddenRepeats));
    hiddenRepeats = 0;
  }
  push(`${stamp()} ${level === "log" ? "" : level.toUpperCase() + " "}${msg}`);
  if (box && !box.hidden) updateInfo();
}

export function getLog() {
  const out = head.slice();
  if (droppedMiddle) out.push(`(… ${droppedMiddle} líneas del medio descartadas para que el log no sea enorme …)`);
  out.push(...tail);
  if (hiddenRepeats) out.push(repeatsLine(hiddenRepeats));
  return out.join("\n");
}

function updateInfo() {
  const nuevas = total - shownTotal;
  info.textContent = nuevas > 0 ? `+${nuevas} línea${nuevas === 1 ? "" : "s"} nueva${nuevas === 1 ? "" : "s"}` : "";
}

function showSnapshot() {
  const text = getLog();
  ta.value = text;
  shownTotal = total;
  updateInfo();
  ta.scrollTop = ta.scrollHeight;
  return text;
}

let flashTimer = 0;
function flash(msg, ms = 4000) {
  copyBtn.textContent = msg;
  clearTimeout(flashTimer);
  flashTimer = setTimeout(() => (copyBtn.textContent = "Copiar log"), ms);
}

// Método viejo (textarea oculto + execCommand): es sincrónico y en Safari de iOS anda dentro del toque.
function legacyCopy(text) {
  const tmp = document.createElement("textarea");
  tmp.value = text;
  tmp.setAttribute("readonly", "");
  tmp.style.cssText = "position:fixed;top:0;left:-9999px;font-size:16px;-webkit-user-select:text;user-select:text;";
  document.body.appendChild(tmp);
  let ok = false;
  try {
    tmp.select();
    tmp.setSelectionRange(0, text.length);
    ok = document.execCommand("copy");
  } catch {
    ok = false;
  }
  tmp.remove();
  getSelection()?.removeAllRanges();
  return ok;
}

async function copyLog() {
  const text = showSnapshot(); // lo que se ve en el panel = lo que se copia
  const lines = text.split("\n").length;
  const okMsg = `✅ Copiado (${lines} líneas)`;
  if (legacyCopy(text)) return flash(okMsg);
  try {
    await navigator.clipboard.writeText(text);
    return flash(okMsg);
  } catch (e) {
    console.warn("No se pudo copiar el log automáticamente:", e?.message || e);
  }
  // Último recurso: dejar todo el texto seleccionado para copiarlo a mano.
  ta.focus();
  ta.setSelectionRange(0, text.length);
  flash("Mantené apretado el texto → Copiar", 8000);
}

export function installLog() {
  for (const level of ["log", "info", "warn", "error", "debug"]) {
    const orig = console[level].bind(console);
    console[level] = (...args) => {
      orig(...args);
      addLog(level, ...args);
    };
  }
  addEventListener("error", (e) => addLog("error", "window.onerror:", e.message, `${e.filename}:${e.lineno}`));
  addEventListener("unhandledrejection", (e) => addLog("error", "promesa rechazada:", e.reason));

  box = document.getElementById("log");
  ta = document.getElementById("logtext");
  info = document.getElementById("loginfo");
  copyBtn = document.getElementById("logcopy");
  document.getElementById("logbtn").onclick = () => {
    box.hidden = false;
    showSnapshot();
  };
  document.getElementById("logrefresh").onclick = () => showSnapshot();
  document.getElementById("logclose").onclick = () => (box.hidden = true);
  copyBtn.onclick = copyLog;
}
