// Log visible en pantalla (en el iPhone no hay consola de desarrollador).
const lines = [];
const MAX = 2000;
let pre = null;

function fmt(a) {
  if (a instanceof Error) return a.stack || String(a);
  if (typeof a === "object") {
    try { return JSON.stringify(a); } catch { return String(a); }
  }
  return String(a);
}

export function addLog(level, ...args) {
  const t = new Date().toISOString().slice(11, 23);
  lines.push(`${t} ${level === "log" ? "" : level.toUpperCase() + " "}${args.map(fmt).join(" ")}`);
  if (lines.length > MAX) lines.splice(0, lines.length - MAX);
  if (pre && !pre.closest("[hidden]")) pre.textContent = lines.join("\n");
}

export function getLog() {
  return lines.join("\n");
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

  pre = document.getElementById("logtext");
  const box = document.getElementById("log");
  document.getElementById("logbtn").onclick = () => {
    box.hidden = false;
    pre.textContent = getLog();
    pre.scrollTop = pre.scrollHeight;
  };
  document.getElementById("logclose").onclick = () => (box.hidden = true);
  document.getElementById("logcopy").onclick = async () => {
    try {
      await navigator.clipboard.writeText(getLog());
      document.getElementById("logcopy").textContent = "¡Copiado!";
    } catch {
      prompt("Copiá el log:", getLog().slice(-20000));
    }
  };
}
