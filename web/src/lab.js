// LABORATORIO: copia de Añil Web solo para optimizaciones de rendimiento (https://pacheragustin.github.io/anil-web-lab/).
//
// El original (https://pacheragustin.github.io/Anil-web/) está en el MISMO dominio, así que el navegador le da al
// laboratorio el MISMO disco privado (OPFS), IndexedDB, localStorage, sessionStorage y Cache Storage. Para no tocar
// NUNCA el juego ni las partidas del original, todo lo del laboratorio lleva el prefijo «lab»:
//   - OPFS: todo vive dentro de la carpeta lab/ (lab/game.mkxpz, lab/saves/…, lab/system/…, lab/games/…).
//   - IndexedDB, localStorage, sessionStorage y Cache Storage: nombres que empiezan con «lab-».
//   - Service worker: lab-coi-serviceworker.min.js (su alcance es /anil-web-lab/, aparte del original).
// El formato de las partidas y de los respaldos .zip es el mismo que el del original (no se cambia).
export const LAB_DIR = "lab";
export const labKey = (name) => `lab-${name}`;

// Carpeta lab/ de OPFS (se crea si no existe).
export async function labRoot() {
  const root = await navigator.storage.getDirectory();
  return root.getDirectoryHandle(LAB_DIR, { create: true });
}
