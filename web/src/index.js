import "./common.css";
import "./home.css";
import { isStandalone, IS_APPLE } from "./app-mode.js";
import { buildBackup, rememberBackup } from "./backup.js";
import { shareOrDownload } from "./share.js";
import { APP_VERSION } from "./version.js";
import { invitedTo, FRIEND_CODE, ACTIVE_ROOM } from "./online.js";
import { ICONS, ICON_KEY } from "./app-icon.js";

const $ = (id) => document.getElementById(id);
const DEVICE = IS_APPLE ? "ios" : /Android/.test(navigator.userAgent) ? "android" : "pc";

document.body.classList.toggle("is-apple", IS_APPLE);
$("version").textContent = APP_VERSION;
document.body.addEventListener("touchstart", () => {}, { passive: true }); // (sin esto, en el iPhone los botones no se hunden al tocarlos)

// El título: las letras saltan de a una (home.css)
const title = document.querySelector("h1 b");
title.replaceChildren(
  ...[...title.textContent].map((letter, i) => {
    const span = document.createElement("span");
    span.textContent = letter;
    span.style.setProperty("--n", i);
    return span;
  }),
);

// Los cuadros: se cierran con su botón de abajo o tocando afuera
for (const box of document.querySelectorAll("dialog")) box.onclick = (e) => (e.target === box || e.target.closest("[data-close]")) && box.close();
$("optionsopen").onclick = () => $("options").showModal();

/** En ese cuadro, lo que va para ese aparato */
function only(box, device) {
  for (const d of box.querySelectorAll("[data-on]")) d.hidden = d.dataset.on !== device;
}

// «Ícono»: al elegir uno la página se carga otra vez, porque Safari lee el ícono cuando carga
const app = IS_APPLE && isStandalone(); // (en el iPhone, el ícono ya puesto no se puede cambiar: se elige desde Safari)
let icon = "";
try {
  icon = localStorage.getItem(ICON_KEY) || "";
} catch {
  $("iconopen").hidden = true; // (sin localStorage no hay dónde guardarlo)
}
$("iconlist").hidden = $("iconname").hidden = app;
$("iconhow").hidden = isStandalone() || DEVICE === "pc";
$("iconname").textContent = ICONS[icon];
only($("icons"), app ? "app" : DEVICE);
$("iconopen").onclick = () => $("icons").showModal();
$("iconhow").onclick = showFull;
for (const [name, label] of Object.entries(ICONS)) {
  const b = document.createElement("button");
  const img = document.createElement("img");
  img.src = name ? `icons/${name}-180.png` : "icons/apple-touch-icon.png";
  img.alt = b.title = label;
  img.loading = "lazy";
  b.type = "button";
  b.append(img);
  b.setAttribute("aria-pressed", name === icon);
  b.autofocus = name === icon;
  b.onclick = () => {
    localStorage.setItem(ICON_KEY, name);
    history.replaceState("icons", "");
    location.reload();
  };
  $("iconlist").append(b);
}
if (history.state === "icons") {
  history.replaceState(null, "");
  $("options").showModal();
  $("icons").showModal();
}

// «Pantalla completa» (en la app de la pantalla de inicio no hace falta)
const full = $("full");
$("fullopen").hidden = isStandalone();
$("fullopen").onclick = showFull;
for (const b of full.querySelectorAll("[data-for]")) b.onclick = () => explain(b.dataset.for);

function showFull() {
  explain(DEVICE);
  full.showModal();
  if (IS_APPLE) offerSaves();
}

function explain(device) {
  for (const b of full.querySelectorAll("[data-for]")) b.setAttribute("aria-pressed", b.dataset.for === device);
  only(full, device);
}

// En el iPhone la app tiene su propio almacenamiento: si acá hay partidas, el primer paso es guardarlas para llevarlas.
// El .zip se arma al abrir el cuadro: Safari exige que la hoja de compartir se abra enseguida después del toque.
async function offerSaves() {
  let built = null;
  try {
    built = await buildBackup("");
  } catch (e) {
    console.warn("No se pudieron leer las partidas:", e?.message || e);
  }
  for (const el of full.querySelectorAll(".saves")) el.hidden = !built?.count;
  if (!built?.count) return;
  const msg = $("exportmsg");
  $("export").onclick = async () => {
    try {
      const how = await shareOrDownload(built.file);
      if (how === "cancel") return (msg.textContent = "Cancelado: tocá el botón otra vez.");
      rememberBackup({ name: built.file.name, files: built.count });
      console.log(`Respaldo para la app: ${built.file.name} · ${built.count} archivo(s)`);
      msg.textContent = how === "share" ? `✅ Listo: ${built.file.name}` : `✅ Descargado: ${built.file.name}`;
    } catch (e) {
      msg.textContent =
        e.name === "NotAllowedError" ? "Tocá el botón otra vez." : "❌ No se pudo compartir: " + (e?.message || e);
    }
  };
}

// Vino con el enlace de «📤 Mandar el código»: al abrir el juego entra solo en esa sala
function invited() {
  const code = invitedTo(location.hash);
  if (!code) return;
  $("invited").hidden = false;
  $("invitedcode").textContent = code;
  try {
    localStorage.setItem(FRIEND_CODE, code);
    localStorage.setItem(ACTIVE_ROOM, JSON.stringify(["guest", code, Date.now()]));
  } catch {
    /* sin localStorage: hay que escribir el código */
  }
}
addEventListener("hashchange", invited);
invited();
