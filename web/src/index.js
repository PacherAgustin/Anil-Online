import "./common.css";
import { getBuildInfo, short } from "./build-info.js";
import { isStandalone, IS_APPLE, BROWSER } from "./app-mode.js";
import { buildBackup, rememberBackup } from "./backup.js";
import { shareOrDownload } from "./share.js";
import { APP_LABEL } from "./version.js";
import { invitedTo, FRIEND_CODE, ACTIVE_ROOM } from "./online.js";

const $ = (id) => document.getElementById(id);

document.body.classList.toggle("is-apple", IS_APPLE);
// «📲 Pantalla completa»: solo en Safari. En la app de la pantalla de inicio no hace falta.
if (isStandalone()) $("inapp").hidden = false;
else setupInstall();

// Paso 1 de la guía: llevar las partidas a la app (en el iPhone la app tiene su propio almacenamiento).
// El .zip se arma al abrir la página: Safari exige que la hoja de compartir se abra enseguida después del toque.
async function setupInstall() {
  $("install").hidden = false;
  let built = null;
  try {
    built = await buildBackup("");
  } catch (e) {
    console.warn("No se pudieron leer las partidas:", e?.message || e);
  }
  if (!built?.count) {
    $("install-saves").textContent = `No hay partidas guardadas en ${BROWSER}: este paso no hace falta.`;
    return;
  }
  const msg = $("exportmsg");
  msg.textContent = `${built.count} archivo(s) de partidas.`;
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

const info = await getBuildInfo();
document.getElementById("info").textContent = info
  ? [
      `Versión:   ${APP_LABEL}`,
      `Sitio:     ${short(info.site_commit)} (${info.built_at})`,
      `mkxp-z:    ${short(info.mkxpz_commit)} (${info.mkxpz_repo})`,
      `RetroArch: ${short(info.retroarch_commit)}`,
      `emsdk ${info.emsdk_version} · WASI SDK ${info.wasi_sdk_version}`,
    ].join("\n")
  : `Versión:   ${APP_LABEL}\nbuild-info.json no disponible (¿modo desarrollo?)`;
