// AÑIL ONLINE: que la pantalla no se apague mientras hay una sala abierta. Esperando al otro jugador se pasan ratos sin
// tocarla, y si el teléfono se bloquea se corta la conexión.
//
// El motor también lo pide, pero una sola vez, al arrancar. El navegador lo suelta cada vez que se sale de la página (para
// mandar el código, por ejemplo) y Safari solo lo da en respuesta a un toque: por eso se pide al volver y en cada toque,
// hasta tenerlo.
let wanted = false;
let lock = null;
let asking = false;
let told = "";

async function ask() {
  if (!wanted || lock || asking || document.hidden || !navigator.wakeLock) return;
  asking = true;
  let result = "la pantalla no se apaga mientras la sala esté abierta";
  try {
    const got = await navigator.wakeLock.request("screen");
    lock = got;
    got.addEventListener("release", () => lock === got && (lock = null));
    if (!wanted) got.release();
  } catch (e) {
    result = `la pantalla se puede apagar sola (${e?.message || e}); se vuelve a pedir al tocar`;
  }
  asking = false;
  if (result !== told) console.log("[online] " + (told = result));
}

export function stayAwake(on) {
  wanted = on;
  if (on) ask();
  else lock?.release();
}

document.addEventListener("visibilitychange", ask);
for (const ev of ["touchend", "pointerup", "click", "keydown"]) addEventListener(ev, ask, { capture: true, passive: true });
