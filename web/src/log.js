// Log visible en pantalla (en el iPhone no hay consola de desarrollador).
//
// - Se guarda siempre el principio (el arranque, lo más útil) y el final; si una sesión larga
//   junta demasiadas líneas, se descartan las del medio, menos las que ayudan a entender un problema.
// - El final queda anotado en el navegador: si la página se recarga o el teléfono la cierra, el log
//   siguiente empieza con lo último que pasó en la sesión anterior.
// - Las líneas del motor que se repiten igualitas (p. ej. RetroArch probando una docena de
//   contextos de OpenGL) se muestran 2 veces y después solo se cuentan. La salida del juego
//   ("[mkxp-z stdout]") y nuestras propias líneas no se ocultan nunca.
// - El panel muestra una FOTO del log al abrirlo: no se actualiza solo, porque reemplazar el texto
//   cada pocos segundos borraba la selección del usuario y no lo dejaba copiar.
import { onlineKey } from "./online.js";
import { shareOrDownload, fileStamp } from "./share.js";
import { setText } from "./ui.js";

const HEAD_MAX = 400;
const TAIL_MAX = 1600;
const KEPT_MAX = 1200;
const IMPORTANT = /\[online\]|online: |⚠️|❌|ERROR|WARN|msgbox|Fase:|cortada/;
const head = [];
const kept = []; // las importantes de las descartadas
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
    const old = tail.shift();
    if (kept.length < KEPT_MAX && IMPORTANT.test(old)) kept.push(old);
    else droppedMiddle++;
  }
}

// --- El final de la sesión anterior ---
const LAST_LOG = onlineKey("log-anterior");
const LAST_LINES = 300;
const LAST_CHARS = 60000;
let before = "";
let savedAt = 0;

function readLast() {
  try {
    before = localStorage.getItem(LAST_LOG) || "";
  } catch {
    /* sin localStorage */
  }
}

function saveLast() {
  if (savedAt === total) return;
  savedAt = total;
  const text = [...head, ...tail].slice(-LAST_LINES).join("\n").slice(-LAST_CHARS);
  try {
    localStorage.setItem(LAST_LOG, `${new Date().toISOString().slice(0, 10)}\n${text}`);
  } catch {
    /* sin lugar: no se guarda */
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
  const out = before ? ["=== Final de la sesión anterior ===", before, `=== Esta sesión === ${new Date().toISOString().slice(0, 10)}`] : [];
  out.push(...head);
  if (droppedMiddle) out.push(`(… ${droppedMiddle} líneas del medio descartadas para que el log no sea enorme${kept.length ? "; quedan las importantes" : ""} …)`);
  if (kept.length) out.push(...kept, "(… desde acá, completo …)");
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

const flashing = new Map();
function flash(btn, msg, ms = 4000) {
  const { text, timer } = flashing.get(btn) || { text: btn.textContent };
  clearTimeout(timer);
  setText(btn, msg);
  flashing.set(btn, { text, timer: setTimeout(() => setText(btn, text), ms) });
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
  if (legacyCopy(text)) return flash(copyBtn, okMsg);
  try {
    await navigator.clipboard.writeText(text);
    return flash(copyBtn, okMsg);
  } catch (e) {
    console.warn("No se pudo copiar el log automáticamente:", e?.message || e);
  }
  // Último recurso: dejar todo el texto seleccionado para copiarlo a mano.
  ta.focus();
  ta.setSelectionRange(0, text.length);
  flash(copyBtn, "Mantené apretado el texto → Copiar", 8000);
}

// Como archivo de texto: entero es demasiado largo para un mensaje de WhatsApp
async function sendLog(e) {
  const btn = e.currentTarget;
  const device = /iPhone|iPad/.test(navigator.userAgent) ? "iphone" : /Android/.test(navigator.userAgent) ? "android" : "compu";
  const file = new File([showSnapshot()], `anil-log-${device}-${fileStamp()}.txt`, { type: "text/plain" });
  try {
    if ((await shareOrDownload(file)) === "download") flash(btn, "✅ Descargado");
  } catch (err) {
    console.warn("No se pudo mandar el log:", err?.message || err);
    flash(btn, "No se pudo: usá «Copiar log»");
  }
}

export function openLog() {
  box.hidden = false;
  showSnapshot();
}

export function installLog() {
  readLast();
  setInterval(saveLast, 5000);
  addEventListener("pagehide", saveLast);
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
  document.getElementById("logrefresh").onclick = () => showSnapshot();
  document.getElementById("logclose").onclick = () => (box.hidden = true);
  copyBtn.onclick = copyLog;
  document.getElementById("logsend").onclick = sendLog;
}
