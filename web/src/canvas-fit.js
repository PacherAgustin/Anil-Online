// El lienzo del juego, del tamaño del juego: la misma imagen con mucho menos trabajo por cuadro (OPTIMIZACIONES.md, E27).
//
// RetroArch pide un lienzo del tamaño de toda la pantalla y en el medio agranda la imagen del juego. En un iPhone son
// 1284 × 2247 puntos por cuadro, que el navegador copia varias veces hasta la pantalla, para un juego de 512 × 384. Acá se le
// contesta que su lienzo mide lo mismo que el juego; de agrandarlo se ocupa el navegador al componer la pantalla, que igual lo
// tiene que hacer, y con el mismo resultado: cada punto repetido, sin suavizar (image-rendering: pixelated). El lienzo queda
// justo donde RetroArch ponía la imagen, con su misma cuenta.
//
// Se apaga con ?lab=lienzo:0. Hasta que el motor dice cuánto mide el juego, o si la imagen no lleva la proporción de sus
// puntos, todo queda como siempre: el lienzo, de toda la pantalla.

// Dónde pone RetroArch la imagen en una pantalla de W × H puntos (video_viewport_get_scaled_aspect2, con sus números de 32
// bits; él cuenta desde abajo)
export function placeOf(W, H, game) {
  const f = Math.fround;
  const device = f(f(W) / f(H));
  const wanted = f(f(game.width) / f(game.height));
  if (Math.abs(f(device - wanted)) < 0.0001) return { x: 0, y: 0, width: W, height: H };
  const share = (ratio) => f(f(f(ratio - 1) / 2) + 0.5);
  if (device > wanted) {
    const part = share(f(wanted / device));
    return { x: Math.round(f(W * f(0.5 - part))), y: 0, width: Math.round(f(f(2 * W) * part)), height: H };
  }
  const part = share(f(device / wanted));
  const height = Math.round(f(f(2 * H) * part));
  return { x: 0, y: H - Math.round(f(H * f(0.5 - part))) - height, width: W, height };
}

// stage: el elemento que ocupa toda la pantalla, con el lienzo adentro. moved: se llama cuando el lienzo cambia de lugar.
// Devuelve la función que recibe las líneas del motor.
export function fitCanvas(canvas, stage, moved) {
  const Observer = window.ResizeObserver;
  if (!Observer || !CSS.supports("image-rendering", "pixelated")) return () => {};
  let game = null; // lo que mide el juego
  let full = null; // lo que mide la pantalla, en puntos de verdad, y cuántos son por cada uno de la página
  let size = null; // lo que mide el lienzo (nada: como siempre, toda la pantalla)

  // RetroArch se entera de lo que mide su lienzo con un ResizeObserver: acá se le contesta `size`
  const watching = new Map(); // cada ResizeObserver que mira el lienzo → lo último que se le contestó
  window.ResizeObserver = class extends Observer {
    constructor(callback) {
      super((entries, me) => {
        if (!watching.has(me)) return callback(entries, me);
        const contentRect = canvas.getBoundingClientRect();
        const ratio = size && size.width / contentRect.width;
        const now = size ? `${size.width}x${size.height} ${ratio.toFixed(4)}` : "";
        if (now && now === watching.get(me)) return; // (que no vuelva a armar el lienzo si no cambió nada)
        watching.set(me, now);
        if (!size) return callback(entries, me);
        const box = [{ inlineSize: size.width, blockSize: size.height }];
        withRatio(ratio, () => callback([{ target: canvas, contentRect, devicePixelContentBoxSize: box }], me));
      });
    }
    observe(target, options) {
      if (target === canvas && !watching.has(this)) watching.set(this, "");
      super.observe(target, options);
    }
  };

  const update = () => {
    if (!full?.width || !full.height) return;
    const place = game && placeOf(full.width, full.height, game);
    // (si la imagen se ve más chica que el juego, el lienzo mide lo que se ve, como siempre)
    size = place && (place.width < game.width || place.height < game.height ? place : game);
    const px = (n) => (place ? `${n / full.ratio}px` : "");
    Object.assign(canvas.style, {
      inset: place ? "auto" : "",
      left: px(place?.x),
      top: px(place?.y),
      width: px(place?.width),
      height: px(place?.height),
      imageRendering: "pixelated",
    });
    moved();
  };
  const screen = new Observer((entries) => {
    const { devicePixelContentBoxSize: box, contentRect: page } = entries[entries.length - 1];
    const ratio = window.devicePixelRatio;
    const width = box ? box[0].inlineSize : Math.round(page.width * ratio);
    const height = box ? box[0].blockSize : Math.round(page.height * ratio);
    // (con la densidad simulada de Chrome no coinciden: manda lo que mide)
    full = { width, height, ratio: Math.abs(width - page.width * ratio) < 1.5 ? ratio : width / page.width };
    update();
  });
  try {
    screen.observe(stage, { box: "device-pixel-content-box" }); // (así también avisa si cambia el zoom)
  } catch {
    screen.observe(stage);
  }
  // Tocar lo negro de los costados sigue siendo tocar el juego (RetroArch le da el foco a su lienzo)
  stage.addEventListener("pointerdown", () => canvas.focus());

  // «[INFO] [Core] Geometry: 640x480, Aspect: 1.333, …» y después «[INFO] [Environ] SET_GEOMETRY: 512x384, Aspect: 1.333.»
  return (line) => {
    const m = /\[(?:Core|Environ)\] (?:Geometry|SET_GEOMETRY|SET_SYSTEM_AV_INFO): (\d+)x(\d+), Aspect: (\d+\.\d+)/.exec(line);
    if (!m) return;
    const [width, height, aspect] = m.slice(1).map(Number);
    game = width > 0 && height > 0 && Math.abs(width / height - aspect) < 0.01 ? { width, height } : null;
    update();
    // (que vuelva a preguntar, aunque el lienzo ocupe lo mismo)
    for (const watcher of watching.keys()) {
      watcher.unobserve(canvas);
      watcher.observe(canvas);
    }
  };
}

// RetroArch multiplica el lugar del mouse por window.devicePixelRatio: con el lienzo del tamaño del juego, es lo que va de la
// página al lienzo
function withRatio(ratio, run) {
  const own = Object.getOwnPropertyDescriptor(window, "devicePixelRatio");
  try {
    Object.defineProperty(window, "devicePixelRatio", { configurable: true, get: () => ratio });
  } catch {
    // (si el navegador no deja, solo queda corrido el mouse, que el juego no usa)
  }
  try {
    run();
  } finally {
    if (own) Object.defineProperty(window, "devicePixelRatio", own);
    else delete window.devicePixelRatio;
  }
}
