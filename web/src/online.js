// AÑIL ONLINE: dónde guarda sus datos esta página (https://pacheragustin.github.io/Anil-Online/).
//
// El original (/Anil-web/) y el laboratorio (/anil-web-lab/) están en el MISMO dominio, así que el navegador les da a
// los tres el MISMO disco privado (OPFS), IndexedDB, localStorage, sessionStorage y Cache Storage. Para no tocar
// NUNCA el juego ni las partidas de los otros dos, todo lo de esta página lleva el prefijo «online» (solo ASCII):
//   - OPFS: todo vive dentro de la carpeta online/ (online/game.mkxpz, online/saves/…, online/system/…, online/games/…).
//   - IndexedDB, localStorage, sessionStorage y Cache Storage: nombres que empiezan con «online-».
//   - Service worker: online-coi-serviceworker.min.js (su alcance es /Anil-Online/, aparte de los otros dos).
// El formato de las partidas y de los respaldos .zip es el mismo que el de los otros dos (no se cambia).
export const ONLINE_DIR = "online";
export const onlineKey = (name) => `online-${name}`;

// Código de una sala de a dos, y la invitación: un enlace al Inicio que ya lo lleva (…/Anil-Online/#sala=ABCDE)
export const CODE_LENGTH = 5;
export const cleanCode = (t) => t.toUpperCase().replace(/[^A-Z0-9]/g, "").slice(0, CODE_LENGTH);
export const FRIEND_CODE = onlineKey("sala-amigo"); // la última sala a la que se entró
export const ACTIVE_ROOM = onlineKey("sala-activa"); // [papel, código, hora]: al abrir el juego se entra sin tocar nada
export const WHO = onlineKey("quien"); // al azar, de esta pestaña (sessionStorage: sigue igual al recargar)
export const invitation = (code) => new URL(`./#sala=${code}`, location.href).href;
export function invitedTo(hash) {
  const code = cleanCode(/^#sala=(\w+)$/.exec(hash)?.[1] || "");
  return code.length === CODE_LENGTH ? code : "";
}

// Carpeta online/ de OPFS (se crea si no existe).
export async function onlineRoot() {
  const root = await navigator.storage.getDirectory();
  return root.getDirectoryHandle(ONLINE_DIR, { create: true });
}
