import "./common.css";
import "./play.css";
import { Nostalgist } from "nostalgist";
import { getBuildInfo, short } from "./build-info.js";
import { installLog, openLog } from "./log.js";
import { restoreSaves, startSaveSync } from "./save-sync.js";
import { getInstalledGame, installedFile, installGame, forgetGame } from "./game-store.js";
import { listSaveFiles, readBackup, applyBackup, takePendingImport, buildBackup, rememberBackup, lastBackup, previousBackup, savePendingImport } from "./backup.js";
import { shareOrDownload } from "./share.js";
import { isStandalone, IS_APPLE, DEVICE } from "./app-mode.js";
import { ONLINE_DIR, onlineKey, onlineRoot } from "./online.js";
import { labOptions, compatWithLab, describeLabOptions, mountLabPanel } from "./lab-opts.js";
import { installAudioResume, audioContexts, resumeAudio, frozenAudio } from "./audio-resume.js";
import { APP_LABEL } from "./version.js";
import { drawPad, seeThrough, showSpeed } from "./pad-art.js";
import { startEgg, HATCH } from "./egg.js";
import { ditto, randomPokemon } from "./hatchling.js";
import { measureLoad } from "./load-progress.js";
// Script de compatibilidad (precarga de mkxp-z): ver compat/zz-anil-web.rb
import compatRb from "../compat/zz-anil-web.rb?raw";
// AÑIL ONLINE: jugar de a dos (los scripts van pegados al final del de compatibilidad)
import onlineRb from "../compat/online.rb?raw";
import tradeRb from "../compat/online-trade.rb?raw";
import giftRb from "../compat/online-gift.rb?raw";
import mapRb from "../compat/online-map.rb?raw";
import gymsRb from "../compat/online-gyms.rb?raw";
import ultraRb from "../compat/online-ultra.rb?raw";
import rulesRb from "../compat/online-rules.rb?raw";
import stateRb from "../compat/online-state.rb?raw";
import wildRb from "../compat/online-wild.rb?raw";
import artRb from "../compat/online-art.rb?raw";
import emotesTxt from "../compat/art-emotes.txt?raw";
import stepsRb from "../compat/online-steps.rb?raw";
import stepsTxt from "../compat/art-steps.txt?raw";
import emotesRb from "../compat/online-emotes.rb?raw";
import outfitRb from "../compat/online-outfit.rb?raw";
import redrawRb from "../compat/online-redraw.rb?raw";
import hatsTxt from "../compat/art-hats.txt?raw";
import newsRb from "../compat/online-news.rb?raw";
import duoRb from "../compat/online-duo.rb?raw";
import duelRb from "../compat/online-duel.rb?raw";
import watchRb from "../compat/online-watch.rb?raw";
// Va pegado delante del código del motor: menos órdenes de dibujo para el navegador, con la misma imagen
import thriftJs from "./gl-thrift.js?raw";
import { fitCanvas } from "./canvas-fit.js";
import { setupOnline, onlineLine, openChat, openEmotes, useEmotes, watchFriend, tellScreen, drawAgain } from "./online-ui.js";
import { tone } from "./tone.js";
import { setupKeyboard } from "./keyboard.js";
import { setupGamepad } from "./gamepad.js";
import { setupControls, makePresser, actionOf, taken } from "./controls.js";

installLog();
// Antes de cargar el motor: así se anotan los AudioContext que crea (sonido al volver de otra app)
installAudioResume();
window.__labAudio = { contexts: audioContexts, resume: resumeAudio, frozen: frozenAudio }; // para la prueba automática

const params = new URLSearchParams(location.search);
const VARIANT = params.get("v") === "unthreaded" ? "unthreaded" : "threaded";
const THREADED = VARIANT === "threaded";
// ?mem=1024 → fuerza el máximo de memoria de WebAssembly (en MB) del motor threaded (riesgo R1).
const MEM_MB = parseInt(params.get("mem") || "", 10) || 0;
let MEM_MAX_MB = 0; // máximo de memoria que se pudo reservar (para el informe de memoria)
// ?opfs=0 (solo threaded): no usar OPFS; el juego va en memoria. Sirve para aislar problemas.
const USE_OPFS = THREADED && params.get("opfs") !== "0";
// ?game=prueba → juego de prueba propio (Etapa 1). Si no, el juego que subió el usuario (.zip → OPFS),
// que solo se puede con OPFS (motor con hilos).
const USER_GAME = USE_OPFS && params.get("game") !== "prueba";
const TEST_GAME_FILE = "anil-prueba.mkxpz";
const COMPAT_NAME = "zz-anil-web.rb";
// Opción del core que activa un script de precarga: "mkxp-z_preload-" + nombre en hexadecimal.
const COMPAT_OPTION = "mkxp-z_preload-" + [...COMPAT_NAME].map((c) => c.charCodeAt(0).toString(16).padStart(2, "0")).join("");
// LABORATORIO: interruptores de las optimizaciones (lab-opts.js). Van dentro del script de compatibilidad, que se
// vuelve a escribir al tocar «Jugar» (por si se cambiaron en el panel «🧪 Laboratorio»).
const LAB = labOptions();
const drawings = `AnilOnline::Art.add(<<'ART')\n${emotesTxt}\n${stepsTxt}\n${hatsTxt}\nART`;
const compatText = () => compatWithLab([compatRb, onlineRb, tradeRb, giftRb, mapRb, gymsRb, ultraRb, rulesRb, stateRb, duoRb, duelRb, watchRb, wildRb, newsRb, artRb, drawings, emotesRb, stepsRb, outfitRb, redrawRb, `AnilWeb.hatch = ${HATCH}`].join("\n"), LAB);

// Directorios dentro del sistema de archivos de RetroArch.
// Con OPFS: la raíz de OPFS se monta en PERSIST (necesita ≥ 2 niveles de carpeta) y todo persiste solo.
// Sin OPFS: disco en memoria + copia de las partidas a IndexedDB (save-sync.js).
// AÑIL ONLINE: todo lo de esta página va en la carpeta online/ de OPFS (BASE), aparte de los datos del original y del
// laboratorio, que están en el mismo dominio (ver online.js). Las rutas de OPFS de acá son relativas a online/.
const PERSIST = USE_OPFS ? "/anil/opfs" : "/anil/mem";
const BASE = USE_OPFS ? `${PERSIST}/${ONLINE_DIR}` : PERSIST;
const SAVE_DIR = BASE + "/saves";
const STATE_DIR = BASE + "/states";
const SYSTEM_DIR = USE_OPFS ? BASE + "/system" : "/home/web_user/retroarch/userdata/system";

const $ = (id) => document.getElementById(id);
// Con un mensaje de error aparece «📋 Ver el log» (antes de jugar no hay contador de FPS para abrirlo).
const setStatus = (t) => {
  $("status").textContent = t;
  $("logopen").hidden = !t.startsWith("❌");
};
const setProgress = (f) => ($("bar").style.width = `${Math.round(Math.max(0, Math.min(1, f)) * 100)}%`);

// Fases de carga: se registran en el log y un "perro guardián" avisa si una fase se cuelga.
let phaseName = "inicio";
let phaseStart = Date.now();
const T0 = Date.now();
function phase(name) {
  phaseName = name;
  phaseStart = Date.now();
  window.__anilPhase = name;
  console.log(`Fase: ${name} (t=${((Date.now() - T0) / 1000).toFixed(1)} s)`);
}
setInterval(() => {
  if (phaseName === "jugando" || phaseName === "error" || phaseName === "esperando toque") return;
  console.log(`… sigue en «${phaseName}» hace ${Math.round((Date.now() - phaseStart) / 1000)} s`);
}, 10000);

function fail(msg, err) {
  phase("error");
  setStatus("❌ " + msg + "\n\nTocá «📋 Ver el log» y copiámelo.");
  $("progress").hidden = true;
  console.error(msg, err ?? "");
  throw new Error(msg);
}

// Menú «Emulador» (pedido del usuario): arriba a la izquierda, donde estaba la ✕, con los FPS al lado. Adentro:
// «📋 Log» (el panel de siempre, con «Copiar log» y «📤 Mandar log»), la versión, «🏠 Ir al menú principal» y «Cerrar» (o tocar afuera
// del cuadro). Mientras se juega no se ve nada más: sin el cartel «ONLINE» ni el botón «Log». Los FPS ya no abren
// nada al mantenerlos apretados. Con un error de carga el log también se abre desde «📋 Ver el log» o el aviso.
$("logopen").onclick = openLog;
const closeEmuMenu = () => ($("emumenu").hidden = true);
$("emubtn").onclick = () => ($("emumenu").hidden = false);
$("emuclose").onclick = closeEmuMenu;
$("emumenu").addEventListener("click", (e) => e.target === $("emumenu") && closeEmuMenu());
// «🎮 Controles». El teclado y el mando andan siempre, estén escondidos o no los botones de la pantalla.
setupControls();
let presser = null; // el que aprieta los botones del juego, cuando ya empezó
const busy = () => ["overlay", "emumenu", "mepanel", "ctrlpanel", "roompanel", "chatpanel", "log"].some((id) => !$(id).hidden);
setupGamepad({
  actionOf: (s) => actionOf("pad", s),
  taken: (s) => taken("pad", s),
  presser: () => presser,
  busy,
  log: (t) => console.log(t),
});
$("emulog").onclick = () => {
  closeEmuMenu();
  openLog();
};
$("emuhome").onclick = () => {
  // Con el juego andando se pregunta: lo que no se guardó en el juego se pierde al salir
  if (engineStarted && !confirm("¿Ir al menú principal?\nLo que no guardaste en el juego se pierde.")) return;
  console.log("Menú del emulador: ir al menú principal");
  location.href = "./";
};

// Versión en el menú «Emulador»: la de la página y la del motor (commits de build-info.json)
function showVersion(info) {
  const when = (iso) => new Date(iso).toLocaleString("es-AR", { dateStyle: "short", timeStyle: "short", hourCycle: "h23" });
  const lines = [`Versión: ${APP_LABEL}`];
  if (info) {
    lines.push(`Sitio ${short(info.site_commit)}${info.built_at ? " · " + when(info.built_at) : ""}`);
    lines.push(`mkxp-z ${short(info.mkxpz_commit)} · RetroArch ${short(info.retroarch_commit)}`);
  }
  lines.push(`Motor: ${THREADED ? "con hilos" : "sin hilos"}${USE_OPFS ? " + OPFS" : ""}${THREADED && LAB.nucleo === "rapido" ? " (rápido)" : ""}`);
  $("emuversion").textContent = lines.join("\n");
}
showVersion(null); // hasta leer build-info.json
setupOnline(params);

// Evitar que el "back-forward cache" de Safari restaure una página a medio cargar
addEventListener("pageshow", (ev) => ev.persisted && location.reload());
// Sin menú contextual ni zoom con doble toque sobre el juego (pero sí en el panel de Log, para poder copiar).
const outsideLog = (e) => !e.target?.closest?.("#log");
document.addEventListener("contextmenu", (e) => outsideLog(e) && e.preventDefault());
document.addEventListener("dblclick", (e) => outsideLog(e) && e.preventDefault(), { passive: false });
// iOS muestra la lupa de selección de texto / zoom al tocar dos veces o mantener apretado un botón:
// eso viene de los eventos táctiles "nativos" (no alcanza con cancelar los de puntero). Sobre los
// controles y la imagen del juego se cancelan touchstart/touchmove/touchend; los eventos de puntero
// (que usa la cruceta y los botones) siguen llegando igual.
const onGame = (e) => e.target?.closest?.("#pad, #stage");
for (const ev of ["touchstart", "touchmove", "touchend"]) {
  document.addEventListener(ev, (e) => onGame(e) && e.cancelable && e.preventDefault(), { passive: false });
}

// ---------- 1. Aislamiento (SharedArrayBuffer) para la variante threaded ----------
function ensureIsolation() {
  const KEY = onlineKey("anil-coi-reloads");
  if (!THREADED || window.crossOriginIsolated) {
    sessionStorage.removeItem(KEY);
    return true;
  }
  if (!window.isSecureContext) fail("La página no está en HTTPS.");
  if (!("serviceWorker" in navigator)) {
    fail("Este navegador no permite service workers (¿navegación privada?). Probá la variante sin hilos.");
  }
  const tries = Number(sessionStorage.getItem(KEY) || 0);
  if (tries >= 3) {
    sessionStorage.removeItem(KEY);
    fail("No se pudo activar crossOriginIsolated (coi-serviceworker). Probá la variante sin hilos.");
  }
  sessionStorage.setItem(KEY, String(tries + 1));
  setStatus("Activando el modo aislado…\n(la página se recarga sola)");
  console.log("crossOriginIsolated=false; recargando (intento " + (tries + 1) + ")");
  setTimeout(() => location.reload(), navigator.serviceWorker.controller ? 300 : 4000);
  return false;
}

// ---------- 2. Descargas con progreso ----------
// `type` importa: los hilos del motor se cargan como "module workers" desde este Blob, y un
// módulo sin tipo MIME de JavaScript no carga (el motor se quedaba colgado sin error).
async function fetchBlob(url, onBytes, type) {
  const res = await fetch(url);
  if (!res.ok) throw new Error(`${url}: HTTP ${res.status}`);
  if (!res.body) {
    const b = await res.blob();
    onBytes(b.size);
    return new Blob([b], { type });
  }
  const reader = res.body.getReader();
  const chunks = [];
  for (;;) {
    const { done, value } = await reader.read();
    if (done) break;
    chunks.push(value);
    onBytes(value.length);
  }
  return new Blob(chunks, { type });
}

// Memoria de WebAssembly del motor threaded, creada por nosotros (Module.wasmMemory).
// El core la pediría con máximo 2 GB, y como es memoria COMPARTIDA, Safari reserva todo ese máximo de una:
// después de unas cuantas recargas Safari no la libera a tiempo y falla con "Out of memory" (riesgo R1).
// Pedimos 1 GB y, si falla, menos. El mínimo (128 MB) tiene que ser el que declara el core (INITIAL_HEAP).
const WASM_INITIAL_MB = 128;
function createSharedMemory() {
  const tries = MEM_MB ? [MEM_MB] : [1024, 768, 512, 384];
  const errors = [];
  for (const mb of tries) {
    try {
      const mem = new WebAssembly.Memory({ initial: (WASM_INITIAL_MB * 1024 * 1024) / 65536, maximum: (mb * 1024 * 1024) / 65536, shared: true });
      MEM_MAX_MB = mb;
      console.log(`Memoria wasm: compartida, máximo ${mb} MB` + (errors.length ? ` (antes falló: ${errors.join(", ")})` : ""));
      return mem;
    } catch (e) {
      errors.push(`${mb} MB: ${e.message}`);
    }
  }
  throw new Error("El navegador no pudo reservar memoria para el motor (" + errors.join(" · ") + ")");
}

// ---------- 3. OPFS ----------
// Rutas relativas a la carpeta online/ de OPFS (ver online.js).
async function opfsDir(path) {
  let dir = await onlineRoot();
  for (const p of path.split("/").filter(Boolean)) dir = await dir.getDirectoryHandle(p, { create: true });
  return dir;
}

async function opfsWrite(path, blob) {
  try {
    return await opfsWriteWorker(path, blob);
  } catch (e) {
    console.warn("OPFS desde Worker falló (" + e.message + "); pruebo createWritable");
    const parts = path.split("/").filter(Boolean);
    const dir = await opfsDir(parts.slice(0, -1).join("/"));
    const fh = await dir.getFileHandle(parts.at(-1), { create: true });
    const w = await fh.createWritable();
    await w.write(blob);
    await w.close();
    return (await fh.getFile()).size;
  }
}

async function opfsWriteWorker(path, blob) {
  const w = new Worker(new URL("./opfs-write-worker.js", import.meta.url), { type: "module" });
  try {
    const res = await new Promise((resolve, reject) => {
      w.onmessage = (e) => resolve(e.data);
      w.onerror = (e) => reject(new Error(e.message || "error en el worker de OPFS"));
      w.postMessage({ path: `${ONLINE_DIR}/${path}`, blob }); // el worker usa rutas desde la raíz de OPFS
    });
    if (!res.ok) throw new Error(res.error);
    return res.size;
  } finally {
    w.terminate();
  }
}

// ---------- 4. Controles táctiles mínimos (los definitivos son la Etapa 4) ----------
drawPad(); // (también se ven antes de jugar, al elegir el tamaño en «Controles»)
function setupPad(nostalgist) {
  // Botones de acción y teclas de Añil: cada uno por separado (multitáctil). Un botón puede mandar
  // varios (data-b="r2 b": «Menú» = marca + BACK): se aprietan en orden y se sueltan al revés, así la
  // marca ya está apretada cuando el juego ve el BACK.
  for (const btn of document.querySelectorAll("#actions button, #keys button")) {
    const bs = btn.dataset.b.split(" ");
    let active = false;
    const down = (e) => {
      e.preventDefault();
      if (active) return;
      active = true;
      btn.classList.add("on");
      for (const b of bs) nostalgist.pressDown(b);
    };
    const up = (e) => {
      e.preventDefault();
      if (!active) return;
      active = false;
      btn.classList.remove("on");
      for (const b of [...bs].reverse()) nostalgist.pressUp(b);
    };
    btn.addEventListener("pointerdown", down);
    for (const ev of ["pointerup", "pointercancel", "pointerleave"]) btn.addEventListener(ev, up);
  }

  // Cruceta: una sola zona que sigue al dedo; al deslizar cambia de dirección sin levantar el dedo.
  const dpad = $("dpad");
  const buttons = Object.fromEntries([...dpad.querySelectorAll("button")].map((b) => [b.dataset.b, b]));
  let current = null;
  let pointer = null;
  const setDir = (dir) => {
    if (dir === current) return;
    if (current) {
      nostalgist.pressUp(current);
      buttons[current].classList.remove("on");
    }
    current = dir;
    if (dir) {
      nostalgist.pressDown(dir);
      buttons[dir].classList.add("on");
    }
  };
  const dirAt = (e) => {
    const r = dpad.getBoundingClientRect();
    const dx = e.clientX - (r.left + r.width / 2);
    const dy = e.clientY - (r.top + r.height / 2);
    if (Math.hypot(dx, dy) < r.width * 0.12) return null; // zona muerta en el centro
    return Math.abs(dx) > Math.abs(dy) ? (dx > 0 ? "right" : "left") : dy > 0 ? "down" : "up";
  };
  dpad.addEventListener("pointerdown", (e) => {
    e.preventDefault();
    pointer = e.pointerId;
    dpad.setPointerCapture?.(e.pointerId);
    setDir(dirAt(e));
  });
  dpad.addEventListener("pointermove", (e) => {
    if (e.pointerId !== pointer) return;
    e.preventDefault();
    setDir(dirAt(e));
  });
  for (const ev of ["pointerup", "pointercancel", "lostpointercapture"]) {
    dpad.addEventListener(ev, (e) => {
      if (e.pointerId !== pointer) return;
      pointer = null;
      setDir(null);
    });
  }
  $("pad").hidden = false;
}

// Error del motor ya iniciado: mostrarlo en pantalla en vez de dejarla en negro.
function engineError(msg) {
  phase("error");
  console.error(msg);
  setStatus("❌ " + msg);
  $("progress").hidden = true;
  $("start").hidden = true;
  $("pad").hidden = true;
  $("overlay").hidden = false;
}

let engineLines = 0; // líneas que escribió el motor (para detectar si se quedó sin arrancar)

// ---------- 5. Cuadros de mensaje del juego (print / msgbox) ----------
// mkxp-z en libretro no muestra los cuadros de mensaje: solo los escribe en el log como
// "[mkxp-z msgbox] …" (ahí aparecen también los errores de los scripts). Los mostramos en pantalla.
let toastLines = [];
document.getElementById("toastclose").onclick = () => ($("toast").hidden = true);
let toastTimer = 0;
// Mientras carga, después de «Jugar»: el huevo y su barrita (egg.js); la fase (según lo que escribe el motor) y cuánto tardó cada
// una van al log.
const LOAD_STEPS = [
  [/Loading path cache/, "Armando el índice de archivos del juego…"],
  [/Path cache completed/, "Iniciando Ruby…"],
  [/\[anil-web\] compatibilidad/, "Cargando los scripts del juego…"],
  [/\[anil-web\] primer cuadro/, null],
];
let loadT0 = 0;
let loadLast = 0;
let loadPhase = "";
let loaded = null; // cuánto lleva (load-progress.js)
let egg = null;
let hatchling = null; // el Pokémon que va a salir
async function chooseHatchling(game) {
  try {
    const t = performance.now();
    hatchling = await randomPokemon(await game);
    console.log(`Huevo: va a salir ${hatchling.name} (uno de ${hatchling.of}, ${Math.round(performance.now() - t)} ms)`);
  } catch (e) {
    console.warn(`Huevo: no se pudo leer un Pokémon del juego (${e.message}); sale el de reserva`);
  }
}
function startLoading() {
  loadT0 = loadLast = lastEngineAt = Date.now();
  loadPhase = "Abriendo el juego…";
  loaded = measureLoad();
  egg = startEgg($("loading"), loaded.share, () => hatchling || ditto());
}
function loadingStep(t) {
  if (!loadT0) return;
  for (const [re, text] of LOAD_STEPS) {
    if (!re.test(t)) continue;
    const now = Date.now();
    console.log(`Carga: «${loadPhase}» tardó ${((now - loadLast) / 1000).toFixed(1)} s (total ${((now - loadT0) / 1000).toFixed(1)} s)`);
    loadLast = now;
    loaded.signal();
    if (text) loadPhase = text;
    else {
      loaded.end();
      loadT0 = 0;
      unstick();
      egg.hatch(); // (el juego espera en su primer cuadro a que termine)
    }
  }
}

// Vigía del arranque: si el motor deja de dar señales mientras carga, la pantalla quedaría cargando para siempre. Pasó en
// las pruebas al montar el disco del sitio (OPFS) y, una vez, más adelante. Se avisa y se ofrece recargar: al recargar arranca bien.
const SILENCE = 35; // s sin señales, con la página a la vista
const SILENCE_MOUNT = 15; // lo mismo al montar el disco, que tarda un instante
let mounting = false;
let silent = 0;
let stuck = false;
function watchMount(t) {
  if (/\[OPFS\] Mount OPFS/.test(t)) mounting = true;
  else if (/RetroArch \d/.test(t)) mounting = false;
}
function watchStart(quiet) {
  if (quiet < 2) unstick();
  silent = quiet < 2 || document.hidden ? 0 : silent + 1; // (con la página tapada el motor no avanza: ese rato no cuenta)
  const limit = mounting ? SILENCE_MOUNT : SILENCE;
  if (stuck || silent < limit) return;
  stuck = true;
  console.warn(`⚠️ El motor se trabó al ${mounting ? "montar el disco del sitio (OPFS)" : "arrancar"}: ${limit} s sin respuesta`);
  notice("El juego se trabó al abrir (pasa pocas veces). Tocá «Recargar» y después «Jugar» otra vez. Tu partida está guardada.", [
    { label: "🔄 Recargar", onClick: () => location.reload() },
    { label: "📋 Log", onClick: openLog },
  ]);
}
// (siguió solo)
function unstick() {
  if (stuck) $("notice").hidden = true;
  stuck = false;
}

// Seguimiento de la carga (script de compatibilidad, sección 7): líneas "[anil-web] »s <script>" y
// "[anil-web] »f <archivo>" que NO van al log (serían cientos). Se muestra la última debajo del indicador
// de carga y, si el motor deja de escribir, se anota en el log dónde quedó.
let sharedMemory = null; // memoria del motor con hilos (para el buzón: mailbox.js)
let lastScript = "";
let lastFile = "";
let scriptCount = 0;
let lastEngineAt = Date.now();
function quietLine(t) {
  lastEngineAt = Date.now();
  const m = /\[anil-web\] »([sfptneowajrkvb]) (.*)$/.exec(t);
  if (!m) return false;
  if (m[1] === "p") {
    showFps(m[2]);
    return true;
  }
  if (m[1] === "t") {
    showSpeed(Number(m[2]));
    return true;
  }
  if (m[1] === "b") {
    notice("El navegador le había cortado los gráficos al juego, y ya volvieron. Si algo quedó en blanco, cerrá ese menú y volvé a abrirlo.", [], 8000);
    return true;
  }
  if ("neowajrkv".includes(m[1])) {
    onlineLine(m[1], m[2], () => sharedMemory);
    return true;
  }
  if (m[1] === "s") {
    lastScript = m[2];
    scriptCount++;
    if (loadT0) loaded.signal();
  } else lastFile = m[2];
  return true;
}
const STALL_MARKS = [20, 60, 180, 600]; // segundos sin novedades del motor en los que se anota
let stallNext = 0;
setInterval(() => {
  if (!loadT0) return;
  const quiet = (Date.now() - lastEngineAt) / 1000;
  watchStart(quiet);
  if (quiet < 5) stallNext = 0;
  if (stallNext < STALL_MARKS.length && quiet >= STALL_MARKS[stallNext]) {
    console.warn(
      `⏳ El motor no escribe nada hace ${STALL_MARKS[stallNext]} s · último script: «${lastScript || "?"}» (${scriptCount} scripts) · último archivo: «${lastFile || "?"}»`,
    );
    stallNext++;
  }
}, 1000);

// El juego terminó (lo escribe mkxp-z): sin esto la pantalla queda negra y el indicador de carga sigue contando.
const GAME_END = /Game exited; terminating|Game threw an exception; terminating|Fatal error: |Ruby VM terminated/;
let gameEnded = false;
function onGameEnd(t) {
  if (gameEnded) return;
  gameEnded = true;
  const error = !/Game exited; terminating/.test(t) || toastLines.length > 0 || !$("toast").hidden;
  console.log(`Fase: el juego se cerró${error ? " con un error" : ""} (${((performance.now()) / 1000).toFixed(1)} s desde que se abrió la página)`);
  egg?.stop();
  loadT0 = 0;
  notice(
    error
      ? "El juego se cerró por un error (el mensaje está arriba).\nMandame el log: «📋 Log» → «📤 Mandar log»."
      : "El juego se cerró.",
    [
      { label: "📋 Log", onClick: openLog },
      { label: "🔄 Recargar", onClick: () => location.reload() },
    ],
  );
}

// El navegador le puede cortar los gráficos al juego, sobre todo en el celular al volver de otra app. El motor se queda quieto
// hasta que se los devuelve: ahí carga otra vez las imágenes, y el juego dibuja lo demás (online-redraw.rb).
const GRAPHICS_WAIT = 8; // s a la vista sin que vuelvan
let graphicsTimer = 0;
function watchGraphics(t) {
  if (/WebGL context lost/.test(t)) {
    console.warn("⚠️ Gráficos: el navegador se los cortó al juego");
    let dark = 0;
    clearInterval(graphicsTimer);
    graphicsTimer = setInterval(() => {
      if (document.hidden || ++dark < GRAPHICS_WAIT) return;
      clearInterval(graphicsTimer);
      console.warn(`⚠️ Gráficos: no volvieron en ${GRAPHICS_WAIT} s`);
      notice("El navegador le cortó los gráficos al juego y no se los devolvió. Tocá «Recargar» y después «Jugar»: seguís desde donde guardaste.", [
        { label: "🔄 Recargar", onClick: () => location.reload() },
        { label: "📋 Log", onClick: openLog },
      ]);
    }, 1000);
  } else if (/WebGL context restored/.test(t)) {
    console.log("Gráficos: el navegador se los devolvió");
    clearInterval(graphicsTimer);
    drawAgain();
  }
}

// El lienzo, del tamaño del juego (el motor dice cuánto mide): la misma imagen con mucho menos trabajo por cuadro
const canvasLine = LAB.lienzo === "0" ? () => {} : fitCanvas($("canvas"), $("stage"), seeThrough);
function onEngineLine(t) {
  canvasLine(t);
  watchMount(t);
  watchGraphics(t);
  if (GAME_END.test(t)) onGameEnd(t);
  loadingStep(t);
  const m = /\[mkxp-z msgbox\] ?(.*)$/.exec(t);
  if (!m) return;
  toastLines.push(m[1]);
  if (toastLines.length > 14) toastLines = toastLines.slice(-14);
  $("toasttext").textContent = toastLines.join("\n");
  $("toast").hidden = false;
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => (toastLines = []), 1500); // líneas seguidas = el mismo mensaje
}

// ---------- 6. Memoria (para medir cuánto usa el juego) ----------
let memTimer = 0;
// FPS del juego (los manda zz-anil-web.rb cada 1 s: "»p <fps> <objetivo>") y Hz de la pantalla
// (requestAnimationFrame de la página: en modo de bajo consumo Safari lo baja a 30).
let screenHz = 0;
function showFps(text) {
  const [fps, target] = text.split(" ").map(Number);
  if (!Number.isFinite(fps)) return;
  const el = $("fps");
  el.textContent = `${fps.toFixed(0)} fps`; // (pedido del usuario: sin el objetivo; se nota por el color)
  // Color según qué tan cerca está del objetivo (pedido del usuario): verde cerca de 60, pasando por amarillo,
  // hasta rojo a la mitad o menos.
  const r = target ? fps / target : 1;
  el.style.color = tone((r - 0.5) / 0.45);
  el.title = screenHz ? `pantalla ${screenHz} Hz` : "";
}
// Refrescos por segundo de la pantalla, aunque la página haya perdido alguno: el tiempo más común entre dos seguidos
function refreshRate(gaps) {
  const common = gaps.sort((a, b) => a - b)[gaps.length >> 1];
  const like = gaps.filter((g) => Math.abs(g / common - 1) < 0.25);
  return Math.round((1000 * like.length) / like.reduce((a, b) => a + b, 0));
}
function startScreenHzReport() {
  let frames = 0;
  let t0 = performance.now();
  let logged = 0;
  let last = 0;
  let gaps = [];
  let rates = [];
  const tick = (t) => {
    frames++;
    if (last && t > last) gaps.push(t - last);
    last = t;
    if (t - t0 >= 5000) {
      // (hay teléfonos que bajan los refrescos cuando nadie toca la pantalla: vale lo más alto de los últimos 20 s)
      if (gaps.length > 20) rates = [...rates.slice(-3), refreshRate(gaps)];
      gaps = [];
      if (rates.length) tellScreen(Math.max(...rates));
      screenHz = Math.round((frames * 1000) / (t - t0));
      if (Math.abs(screenHz - logged) >= 5) {
        console.log(`Pantalla: ${screenHz} Hz (requestAnimationFrame de la página)`);
        logged = screenHz;
      }
      frames = 0;
      t0 = t;
    }
    requestAnimationFrame(tick);
  };
  requestAnimationFrame(tick);
}

function startMemoryReport(mem) {
  if (!mem || memTimer) return;
  let peak = 0;
  const report = () => {
    const mb = Math.round(mem.buffer.byteLength / 1048576);
    if (mb > peak) {
      peak = mb;
      console.log(`Memoria wasm: ${mb} MB (máximo permitido ${MEM_MAX_MB} MB)`);
    }
  };
  report();
  memTimer = setInterval(report, 5000);
}

// ---------- 7. Juego del usuario: elegir el .zip ----------
const fmtMB = (b) => `${(b / 1048576).toFixed(0)} MB`;

// Muestra el menú del juego instalado (o "elegí tu .zip") y resuelve cuando hay un juego instalado.
async function chooseGame() {
  phase("menú del juego");
  $("progress").hidden = true;
  let error = "";
  for (;;) {
    const game = await getInstalledGame();
    if (game) return game;
    phase("menú del juego");
    setStatus(
      (error ? "❌ " + error + "\n\nProbá de nuevo. Si vuelve a fallar, tocá «📋 Ver el log» y copiámelo.\n\n" : "Todavía no cargaste ningún juego.\n\n") +
        "Elegí el .zip del juego (por ejemplo, Pokémon Añil)" + (IS_APPLE ? " desde la app Archivos" : "") + ".\n" +
        `Se descomprime una sola vez y queda guardado en ${DEVICE}.`,
    );
    $("pick").hidden = false;
    await new Promise((resolve) => ($("file").onchange = resolve));
    $("pick").hidden = true;
    const file = $("file").files?.[0];
    $("file").value = "";
    if (file) error = await runInstall(file);
  }
}

// Devuelve "" si salió bien, o el mensaje de error.
async function runInstall(file) {
  phase("descomprimiendo");
  $("progress").hidden = false;
  setProgress(0);
  setStatus(`Descomprimiendo ${file.name} (${fmtMB(file.size)})…\nNo bloquees la pantalla ni cambies de app hasta que termine.`);
  let wake = null;
  try {
    wake = await navigator.wakeLock?.request("screen");
  } catch {
    /* sin wake lock */
  }
  const t0 = Date.now();
  try {
    const info = await installGame(file, ({ done, total, name }) => {
      setProgress(total ? done / total : 0);
      const secs = (Date.now() - t0) / 1000;
      const eta = done > 0 && total > done ? Math.round(((total - done) * secs) / done) : 0;
      setStatus(
        `Descomprimiendo ${file.name}…\n${fmtMB(done)} de ${fmtMB(total)}` +
          (eta ? ` · faltan ~${eta} s` : "") +
          `\n${name ? name.slice(-60) : ""}\nNo bloquees la pantalla ni cambies de app hasta que termine.`,
      );
    });
    console.log(`Juego instalado: «${info.title}» · ${info.files} archivos · ${fmtMB(info.bytes)} · ${info.seconds.toFixed(1)} s`);
    try {
      const persisted = await navigator.storage.persist?.();
      const est = await navigator.storage.estimate?.();
      console.log(`Almacenamiento persistente: ${persisted} · usado ${est ? fmtMB(est.usage) : "?"} de ${est ? fmtMB(est.quota) : "?"}`);
    } catch {
      /* nada */
    }
    return "";
  } catch (e) {
    console.error("Falló la descompresión:", e?.message || e);
    $("progress").hidden = true;
    return String(e?.message || e);
  } finally {
    wake?.release?.().catch?.(() => {});
  }
}

// ---------- 8. Partidas: pasarlas a la app de la pantalla de inicio ----------
// En el iPhone la app de la pantalla de inicio tiene su propio almacenamiento, separado del de Safari: las
// partidas se llevan con un .zip. En Safari se guardan desde el Inicio («Pantalla completa» →
// «📤 Guardar mis partidas en Archivos», index.js); en la app, mientras no tenga partidas, el menú del juego
// muestra «📥 Traer mis partidas de Safari». Durante el juego no hay botones de respaldo.
let currentTitle = "";

// Avisos de la página: un cartel con texto y botones opcionales.
function notice(text, buttons = [], ms = 0) {
  $("noticetext").textContent = text;
  const box = $("noticebtns");
  box.replaceChildren(
    ...[...buttons, { label: "Cerrar", onClick: () => ($("notice").hidden = true) }].map(({ label, onClick }) => {
      const b = document.createElement("button");
      b.textContent = label;
      b.onclick = onClick;
      return b;
    }),
  );
  $("notice").hidden = false;
  clearTimeout(notice.timer);
  if (ms) notice.timer = setTimeout(() => ($("notice").hidden = true), ms);
}

// Pedir almacenamiento persistente: así Safari no borra solo los datos del sitio (juego y partidas).
// Safari decide por su cuenta (en la app de pantalla de inicio suele decir que sí); se vuelve a pedir en cada toque.
let persisted = null;
async function requestPersist(when) {
  try {
    if (!navigator.storage?.persist) return;
    const was = persisted;
    persisted = (await navigator.storage.persisted?.()) || (await navigator.storage.persist());
    if (persisted !== was) console.log(`Almacenamiento persistente (${when}): ${persisted ? "sí" : "no"}`);
  } catch (e) {
    console.warn("storage.persist falló:", e?.message || e);
  }
  updateSaveInfo();
}

function updateSaveInfo() {
  if (!USE_OPFS) return;
  $("saveinfo").textContent =
    !isStandalone() && persisted === false
      ? IS_APPLE
        ? "Safari puede borrar el juego y las partidas si no abrís esta página durante 7 días.\n" +
          "Para que no pase, agregala a la pantalla de inicio: en el Inicio, «Pantalla completa»."
        : "Si el teléfono se queda sin espacio, el navegador puede borrar el juego y las partidas.\n" +
          "Exportá tus partidas cada tanto («💾 Partidas guardadas»)."
      : "";
}

async function doImport(file) {
  requestPersist("traer partidas");
  let backup;
  try {
    backup = await readBackup(file);
  } catch (e) {
    console.error(e);
    return notice("❌ " + (e?.message || e));
  }
  const when = backup.manifest?.created ? new Date(backup.manifest.created).toLocaleString("es-AR", { dateStyle: "short", timeStyle: "short", hourCycle: "h23" }) : file.name;
  console.log(`Traer partidas: ${file.name} · ${backup.entries.length} archivo(s) · creado ${when}`);
  try {
    const n = await applyBackup(backup, opfsWrite);
    console.log(`Respaldo restaurado: ${n} archivo(s)`);
    $("bring").hidden = true;
    notice(`✅ Partidas traídas (guardadas el ${when}).`, [], 8000);
  } catch (e) {
    console.error("No se pudo restaurar:", e);
    notice("❌ No se pudieron traer las partidas: " + (e?.message || e));
  }
}

// En la app de la pantalla de inicio, mientras no tenga partidas: «📥 Traer mis partidas de Safari».
async function setupSavesUi() {
  if (!USE_OPFS) return; // las partidas del motor sin hilos están en IndexedDB
  console.log(`Modo: ${isStandalone() ? "app de la pantalla de inicio (pantalla completa)" : "Safari / navegador"}`);
  updateSaveInfo();
  requestPersist("al abrir");
  if (!USER_GAME || !isStandalone() || !IS_APPLE) return;
  try {
    const saves = await listSaveFiles();
    if (saves.length) return;
  } catch {
    return;
  }
  $("bring").hidden = false;
  $("bringfile").onchange = () => {
    const f = $("bringfile").files?.[0];
    $("bringfile").value = "";
    if (f) doImport(f);
  };
}

// Importación que quedó pendiente de una versión anterior (se importaba con el juego andando y recargaba).
async function applyPendingImport() {
  if (!USE_OPFS) return;
  try {
    const file = await takePendingImport();
    if (!file) return;
    const backup = await readBackup(file);
    const n = await applyBackup(backup, opfsWrite);
    console.log(`Respaldo restaurado al recargar: ${n} archivo(s)`);
  } catch (e) {
    console.error("No se pudo restaurar el respaldo pendiente:", e);
  }
}

// ---------- 8b. Partidas guardadas: exportar / importar un .zip (pedido del usuario) ----------
// Un botón antes de jugar, «💾 Partidas guardadas» (no en la barra de arriba: el usuario pidió sacar de ahí
// «Respaldar» e «Importar»). Exportar arma un .zip con la carpeta de partidas (OPFS `saves/`) y abre la hoja de
// compartir de iOS («Guardar en Archivos»); si el navegador no comparte archivos, se descarga. Importar elige un
// .zip, pide confirmación y escribe esos archivos en `saves/`; antes guarda las partidas de ahora en
// `respaldo-previo.zip`, que «↩ Volver a las partidas de antes de importar» vuelve a poner. Los archivos se copian
// tal cual: no cambia el formato de las partidas. Sirve el .zip de «Guardar mis partidas en Archivos» del Inicio
// y el de la página original (mismas rutas `saves/…`).
let exportReady = null; // .zip armado al abrir el panel: Safari exige compartir enseguida después del toque
let exportBuilding = null;
let engineStarted = false; // después de «▶ Jugar» los archivos que abrió el motor quedan bloqueados para escribir

const fmtSize = (b) => (b < 1048576 ? `${Math.max(1, Math.round(b / 1024))} KB` : `${(b / 1048576).toFixed(1).replace(".", ",")} MB`);
const fmtWhen = (iso) => new Date(iso).toLocaleString("es-AR", { dateStyle: "short", timeStyle: "short", hourCycle: "h23" });

function savesMsg(text) {
  $("savesmsg").textContent = text;
}

function prepareExport() {
  exportReady = null;
  const p = (exportBuilding = buildBackup(currentTitle).then(
    (b) => {
      if (exportBuilding === p) exportReady = b;
      return b;
    },
    (e) => {
      console.warn("No se pudieron leer las partidas:", e?.message || e);
      return null;
    },
  ));
  return p;
}

async function refreshSavesPanel() {
  const built = await prepareExport();
  const last = lastBackup();
  const lines = [];
  if (!built) lines.push("No se pudieron leer las partidas.");
  else if (!built.count) lines.push("Todavía no hay partidas guardadas (guardá desde el menú del juego).");
  else lines.push(`${built.count} archivo(s) de partidas · ${fmtSize(built.bytes)}`);
  if (last?.at) lines.push(`Último .zip exportado: ${fmtWhen(last.at)}`);
  $("savesinfo").textContent = lines.join("\n");
  $("saveexport").disabled = !built?.count;
  $("saveundo").hidden = !(await previousBackup());
}

async function exportSaves() {
  let built = exportReady;
  if (!built) {
    savesMsg("Armando el .zip…");
    built = await (exportBuilding || prepareExport());
  }
  if (!built?.count) return savesMsg("No hay partidas para exportar.");
  try {
    const how = await shareOrDownload(built.file);
    if (how === "cancel") return savesMsg("Cancelado.");
    rememberBackup({ name: built.file.name, files: built.count });
    console.log(`Partidas exportadas: ${built.file.name} · ${built.count} archivo(s) · ${fmtSize(built.bytes)} (${how === "share" ? "compartido" : "descargado"})`);
    savesMsg(how === "share" ? `✅ Listo: ${built.file.name}` : `✅ Descargado: ${built.file.name}`);
    refreshSavesPanel();
  } catch (e) {
    if (e?.name === "NotAllowedError") return savesMsg("El .zip ya está listo: tocá «📤 Exportar» otra vez.");
    console.error("No se pudo exportar:", e);
    savesMsg("❌ No se pudo compartir: " + (e?.message || e));
  }
}

// Escribe el respaldo en saves/. Si el motor ya arrancó (pantalla de error: sus archivos quedan bloqueados para
// escribir), no escribe nada ahora: lo deja pendiente y recarga la página, y se aplica al abrir, antes del motor.
async function importSaves(file, { undo = false } = {}) {
  requestPersist("importar partidas");
  savesMsg("Leyendo el .zip…");
  let backup;
  try {
    backup = await readBackup(file);
  } catch (e) {
    console.error(e);
    return savesMsg("❌ " + (e?.message || e));
  }
  const when = backup.manifest?.created ? fmtWhen(backup.manifest.created) : "";
  const what = undo ? "las partidas de antes de la última importación" : `las partidas de «${file.name}»`;
  const ok = confirm(
    `¿Poner ${what}${when ? ` (del ${when})` : ""}?\n` +
      `${backup.entries.length} archivo(s): reemplazan a los que tengan el mismo nombre.\n` +
      "Las partidas de ahora quedan en una copia: «↩ Volver a las partidas de antes de importar» las vuelve a poner.",
  );
  if (!ok) return savesMsg("Cancelado: no se cambió nada.");
  console.log(`${undo ? "Volver a las partidas de antes" : "Importar partidas"}: ${file.name} · ${backup.entries.length} archivo(s)${when ? " · creado " + when : ""}`);
  if (engineStarted) {
    try {
      await savePendingImport(file, opfsWrite);
      console.log("El motor ya arrancó: las partidas se ponen al recargar la página");
      savesMsg("Se aplica al recargar la página…");
      setTimeout(() => location.reload(), 600);
    } catch (e) {
      console.error("No se pudo importar:", e);
      savesMsg("❌ No se pudieron importar las partidas: " + (e?.message || e));
    }
    return;
  }
  try {
    const n = await applyBackup(backup, opfsWrite);
    console.log(`Partidas importadas: ${n} archivo(s)`);
    $("bring").hidden = true;
    savesMsg(undo ? `✅ Volvieron las partidas de antes (${n} archivo(s)).` : `✅ Partidas importadas (${n} archivo(s)). Ya podés jugar.`);
  } catch (e) {
    console.error("No se pudo importar:", e);
    savesMsg("❌ No se pudieron importar las partidas: " + (e?.message || e));
  }
  refreshSavesPanel();
}

function setupSavesPanel() {
  if (!USE_OPFS) return; // las partidas del motor sin hilos están en IndexedDB
  const panel = $("savespanel");
  panel.hidden = false;
  panel.addEventListener("toggle", () => {
    if (panel.open) refreshSavesPanel();
  });
  $("saveexport").onclick = exportSaves;
  $("saveimportfile").onchange = () => {
    const f = $("saveimportfile").files?.[0];
    $("saveimportfile").value = "";
    if (f) importSaves(f);
  };
  $("saveundo").onclick = async () => {
    const prev = await previousBackup();
    if (!prev) return savesMsg("No hay una copia de antes de importar.");
    importSaves(prev, { undo: true });
  };
}

// ---------- Principal ----------
async function main() {
  if (!ensureIsolation()) return;

  console.log(`Variante: ${VARIANT} · juego: ${USER_GAME ? "del usuario" : "de prueba"} · crossOriginIsolated=${window.crossOriginIsolated} · UA: ${navigator.userAgent}`);
  console.log("Laboratorio: " + describeLabOptions(LAB));
  const info = await getBuildInfo();
  if (!info) fail("No se encontró build-info.json (¿el sitio terminó de publicarse?).");
  console.log(`Sitio ${short(info.site_commit)} · mkxp-z ${short(info.mkxpz_commit)} · RetroArch ${short(info.retroarch_commit)}`);
  console.log(`Versión: ${APP_LABEL}`);
  showVersion(info);
  await applyPendingImport();
  await setupSavesUi();
  setupSavesPanel();

  let game = null;
  if (USER_GAME) {
    try {
      game = await chooseGame();
    } catch (e) {
      fail("No se pudo usar el disco del navegador (OPFS): " + (e?.message || e), e);
    }
    currentTitle = game.title;
    console.log(`Juego: «${game.title}» (${game.zipName}, ${game.files} archivos, ${fmtMB(game.bytes)}, entrada ${game.entry})`);
  }

  // LABORATORIO (interruptor nucleo): motor con hilos «rápido» (cores/threaded-rapido), si el sitio lo trae
  let coreDir = VARIANT;
  if (THREADED && LAB.nucleo === "rapido") {
    if (info.files?.["cores/threaded-rapido/mkxp-z_libretro.wasm"]) coreDir = "threaded-rapido";
    else console.warn("Laboratorio: el sitio no trae el motor «rápido»; se usa el normal");
  }
  console.log(`Laboratorio: motor ${coreDir}`);
  const files = {
    js: `cores/${coreDir}/mkxp-z_libretro.js`,
    wasm: `cores/${coreDir}/mkxp-z_libretro.wasm`,
    ...(USER_GAME ? {} : { game: `games/${TEST_GAME_FILE}` }),
  };
  const total = Object.values(files).reduce((s, f) => s + (info.files?.[f]?.size || 0), 0);
  let loaded = 0;
  phase("descargando el motor");
  $("progress").hidden = false;
  setProgress(0);
  setStatus(`Descargando el motor (${(total / 1048576).toFixed(1)} MB)…`);
  const onBytes = (n) => {
    loaded += n;
    setProgress(total ? loaded / total : 0);
  };
  const url = (f) => `${f}?h=${(info.files?.[f]?.sha256 || info.site_commit || "").slice(0, 16)}`;
  let coreJs, coreWasm, testGame;
  try {
    [coreJs, coreWasm, testGame] = await Promise.all([
      fetchBlob(url(files.js), onBytes, "text/javascript"),
      fetchBlob(url(files.wasm), onBytes, "application/wasm"),
      files.game ? fetchBlob(url(files.game), onBytes, "application/octet-stream") : null,
    ]);
  } catch (e) {
    fail("Falló la descarga: " + e.message, e);
  }
  console.log(`Descargado: js ${coreJs.size} B, wasm ${coreWasm.size} B` + (testGame ? `, juego de prueba ${testGame.size} B` : ""));
  // RetroArch espera el aviso de que el navegador le cortó los gráficos en el lienzo de la página, pero con hilos le llega al que
  // dibuja: que lo espere ahí. Sin esto la pantalla quedaba negra para siempre, con el juego andando.
  const engineText = (await coreJs.text()).replace(/(function _PlatformEmscriptenGLContextEventInit\(\)\{if\(ENVIRONMENT_IS_PTHREAD)\)/, "$1&&!Module.canvas?.addEventListener)");
  coreJs = new Blob([LAB.dibujo !== "0" ? thriftJs : "", "\n", engineText], { type: "text/javascript" });

  phase("descargas listas");
  chooseHatchling(testGame || installedFile(game));
  if (USE_OPFS) {
    setStatus("Preparando el disco del navegador (OPFS)…");
    try {
      for (const d of [SAVE_DIR, STATE_DIR, SYSTEM_DIR]) await opfsDir(d.slice(BASE.length));
      // Script de compatibilidad: carpeta de precarga de mkxp-z dentro de la carpeta "system" de RetroArch
      await opfsWrite(SYSTEM_DIR.slice(BASE.length) + "/mkxp-z/Scripts/Preload/" + COMPAT_NAME, new Blob([compatText()]));
      if (testGame) {
        const size = await opfsWrite("games/" + TEST_GAME_FILE, testGame);
        console.log(`OPFS: ${ONLINE_DIR}/games/${TEST_GAME_FILE} escrito (${size} B)`);
      }
    } catch (e) {
      fail("No se pudo usar OPFS: " + e.message, e);
    }
  }

  let wasmMemory;
  // ?wasmmem=0: que el core cree su memoria (máximo 2 GB), como antes. Solo para comparar.
  if (THREADED && params.get("wasmmem") !== "0") {
    try {
      wasmMemory = createSharedMemory();
      sharedMemory = wasmMemory;
    } catch (e) {
      fail(
        e.message +
          "\n\nCerrá esta pestaña (y otras de esta página), o cerrá el navegador del todo, y volvé a abrirla." +
          "\nSi sigue pasando, probá «Motor sin hilos».",
        e,
      );
    }
  }

  setStatus("Preparando el motor…\n(la primera vez puede tardar)");
  phase("Nostalgist.prepare");
  let nostalgist;
  try {
    nostalgist = await Nostalgist.prepare({
      element: "#canvas",
      core: { name: "mkxp-z", js: coreJs, wasm: coreWasm },
      rom: USE_OPFS ? undefined : { fileName: TEST_GAME_FILE, fileContent: testGame },
      emscriptenModule: {
        ...(wasmMemory ? { wasmMemory } : {}),
        preRun: [
          (m) => {
            phase("emscripten preRun");
            if (USE_OPFS) m.ENV.OPFS_MOUNT = PERSIST;
          },
        ],
        onRuntimeInitialized: () => phase("emscripten runtime inicializado"),
        setStatus: (t) => t && console.log("[emscripten] " + t),
        print: (t) => {
          engineLines++;
          if (quietLine(t)) return;
          console.log(t);
          onEngineLine(t);
        },
        // RetroArch escribe todo su log por stderr y cada línea ya dice [INFO]/[WARN]/[ERROR]:
        // se registra como línea normal (antes salía todo con un "WARN" delante).
        printErr: (t) => {
          engineLines++;
          if (quietLine(t)) return;
          console.log(t);
          onEngineLine(t);
          if (/Failed to initialize webgl/i.test(t)) {
            engineError(
              "El motor no pudo iniciar los gráficos (WebGL) desde su hilo.\n" +
                "Probá «Motor sin hilos» y mandame el log («📋 Ver el log»).",
            );
          }
        },
        onAbort: (what) => {
          console.error("El motor abortó:", what);
          setStatus("❌ El motor se detuvo: " + what + "\n\nTocá «📋 Ver el log» y copiámelo.");
          $("overlay").hidden = false;
        },
      },
      retroarchConfig: {
        savefile_directory: SAVE_DIR,
        savestate_directory: STATE_DIR,
        system_directory: SYSTEM_DIR,
        log_verbosity: true,
        libretro_log_level: 1,
        frontend_log_level: 1,
        fps_show: false, // (no se ve en la web y cuesta un poco por cuadro: los FPS los muestra la barra de arriba)
        // Teclas internas: son las que manda la página al apretar cada botón. El teclado físico no llega acá: lo
        // reparte keyboard.js, con las teclas de Añil en PC.
        input_player1_a: "z", // Input::C = USE en Essentials (aceptar) → botón "A"
        input_player1_b: "x", // Input::B = BACK (cancelar) → botones "B" y "Menú"
        input_player1_x: "shift", // Input::A = ACTION (en Essentials, mantenido = correr; en la página corre B mantenido)
        input_player1_y: "a", // Input::X = JUMPUP → tecla [A] (Vial, INFO en combate)
        input_player1_l3: "s", // Input::Y = JUMPDOWN → tecla [S] (Volar, BALL en combate)
        input_player1_r3: "d", // Input::Z = SPECIAL → tecla [D] (Radar, menú rápido)
        input_player1_l: "q", // Input::L = AUX1: turbo de Añil → botón "⏩"
        input_player1_r: "w", // Input::R = AUX2 → tecla [W] (repelente, nombre de la caja)
        input_player1_l2: "ctrl",
        input_player1_r2: "rshift", // Input::SHIFT: marca del botón "Menú" (en el mapa abre el menú; B no)
        input_player1_start: "alt", // Input::ALT
        input_player1_select: "nul", // (RetroArch le pone "rshift", que acá es la marca de "Menú")
        input_menu_toggle: "f1",
      },
      retroarchCoreConfig: {
        "mkxp-z_saveStateSize": "256",
        [COMPAT_OPTION]: "enabled", // activa zz-anil-web.rb
        ...(params.get("debug") === "1" ? { "mkxp-z_debug": "enabled" } : {}),
      },
    });
  } catch (e) {
    fail("Falló la preparación del motor: " + (e?.message || e), e);
  }

  phase("Nostalgist.prepare terminó");
  if (USE_OPFS) {
    const module = nostalgist.getEmscripten().Module;
    module.arguments = [USER_GAME ? `${BASE}/${game.archive}` : `${BASE}/games/${TEST_GAME_FILE}`];
    console.log("Contenido: " + module.arguments[0]);
  } else {
    try {
      const fs = nostalgist.getEmscriptenFS();
      fs.mkdirTree(SYSTEM_DIR + "/mkxp-z/Scripts/Preload");
      fs.writeFile(SYSTEM_DIR + "/mkxp-z/Scripts/Preload/" + COMPAT_NAME, compatText());
      fs.mkdirTree(SAVE_DIR);
      fs.mkdirTree(STATE_DIR);
      const n = await restoreSaves(fs, SAVE_DIR);
      console.log(`Partidas: ${n} archivo(s) restaurado(s) desde IndexedDB`);
      startSaveSync(fs, SAVE_DIR);
    } catch (e) {
      console.warn("Partidas en IndexedDB no disponibles (no se guardarán al recargar):", e);
    }
  }
  window.__nostalgist = nostalgist; // para la prueba automática del CI

  setProgress(1);
  $("progress").hidden = true;
  setStatus(USER_GAME ? `Listo: «${game.title}»` : "Listo.");
  phase("esperando toque");
  $("start").textContent = USER_GAME ? `▶ Jugar «${game.title}»` : "▶ Tocá para empezar";
  $("start").hidden = false;
  if (USER_GAME) {
    $("change").hidden = false;
    $("change").onclick = async () => {
      if (!confirm(`¿Borrar «${game.title}» de ${DEVICE} y elegir otro .zip?\nLas partidas guardadas NO se borran.`)) return;
      await forgetGame();
      location.reload();
    };
  }
  if (!USER_GAME) currentTitle = "Juego de prueba";
  mountLabPanel($("overlay"), LAB, (o) => console.log("Laboratorio (cambiado en el panel): " + describeLabOptions(o)));
  $("start").onclick = async () => {
    requestPersist("al jugar");
    // LABORATORIO: el script de compatibilidad con los interruptores que quedaron elegidos
    try {
      if (USE_OPFS) await opfsWrite(SYSTEM_DIR.slice(BASE.length) + "/mkxp-z/Scripts/Preload/" + COMPAT_NAME, new Blob([compatText()]));
      else nostalgist.getEmscriptenFS().writeFile(SYSTEM_DIR + "/mkxp-z/Scripts/Preload/" + COMPAT_NAME, compatText());
    } catch (e) {
      console.warn("Laboratorio: no se pudo reescribir el script de compatibilidad:", e);
    }
    console.log("Laboratorio: " + describeLabOptions(LAB));
    engineStarted = true;
    $("overlay").hidden = true;
    $("notice").hidden = true;
    startLoading();
    phase("Nostalgist.start");
    try {
      const before = engineLines;
      // (con el juego cerrado ya no hay a quién mandarle las teclas: que no quede un error por cada una)
      for (const name of ["pressDown", "pressUp"]) {
        const press = nostalgist[name].bind(nostalgist);
        nostalgist[name] = (b) => {
          try {
            press(b);
          } catch (e) {
            if (!gameEnded) throw e;
          }
        };
      }
      // (antes de iniciar: así ve las teclas físicas antes que el motor)
      presser = makePresser({ press: (b) => nostalgist.pressDown(b), release: (b) => nostalgist.pressUp(b), page: { chat: openChat, emote: openEmotes, watch: watchFriend }, use: useEmotes });
      setupKeyboard({ actionOf: (code) => actionOf("keys", code), presser, busy });
      await nostalgist.start();
      phase("jugando");
      startMemoryReport(wasmMemory);
      startScreenHzReport();
      setTimeout(() => {
        if (engineLines === before) console.warn("El motor no escribió nada 15 s después de empezar (¿hilo principal sin arrancar?)");
      }, 15000);
      setupPad(nostalgist);
    } catch (e) {
      $("overlay").hidden = false;
      $("start").hidden = true;
      fail("Falló al iniciar: " + (e?.message || e), e);
    }
  };
}

main().catch((e) => {
  if (!$("status").textContent.startsWith("❌")) fail(String(e?.message || e), e);
});
