// AÑIL ONLINE: cuánto lleva cargado el juego, para la barrita de la pantalla de carga. El motor da una señal en cada paso (las fases
// y cada script que lee, unas 770 en Añil): lo que vale cada una es lo que tardó en llegar la vez pasada, en este aparato.
import { onlineKey } from "./online.js";

const KEY = onlineKey("carga");
// Para la primera vez: lo que tardó un iPhone, en ms
const FIRST = { at: [2400, 2650, 5550, ...Array.from({ length: 770 }, (_, i) => 5550 + 11 * i)], total: 14250 };

export function measureLoad() {
  const last = lastLoad();
  const start = Date.now();
  const at = []; // cuándo llegó cada señal esta vez
  let most = 0;
  let covered = false; // con la página tapada el motor se frena: esos tiempos no sirven para la próxima
  const cover = () => (covered = true);
  document.addEventListener("visibilitychange", cover);
  return {
    signal: () => at.push(Date.now() - start),
    // De 0 a 1. Entre una señal y otra avanza con el reloj, sin pasarse de la que viene; nunca vuelve para atrás.
    share() {
      const from = at.length ? last.at[Math.min(at.length, last.at.length) - 1] : 0;
      const to = last.at[at.length] ?? last.total;
      const now = from + Math.min(to - from, Date.now() - start - (at[at.length - 1] || 0));
      most = Math.max(most, Math.min(1, now / last.total));
      return most;
    },
    end() {
      document.removeEventListener("visibilitychange", cover);
      if (covered) return;
      try {
        localStorage.setItem(KEY, JSON.stringify({ at, total: Date.now() - start }));
      } catch {
        // (sin lugar: la próxima se mide con lo que había)
      }
    },
  };
}

function lastLoad() {
  try {
    const { at, total } = JSON.parse(localStorage.getItem(KEY));
    return Array.isArray(at) && at.length && total > 0 ? { at, total } : FIRST;
  } catch {
    return FIRST;
  }
}
