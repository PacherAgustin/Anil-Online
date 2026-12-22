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

// Carpeta online/ de OPFS (se crea si no existe).
export async function onlineRoot() {
  const root = await navigator.storage.getDirectory();
  return root.getDirectoryHandle(ONLINE_DIR, { create: true });
}
