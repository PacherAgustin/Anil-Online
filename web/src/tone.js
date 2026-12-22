// Color de los indicadores de arriba (FPS y demora con el amigo): verde si va bien, pasando por amarillo, hasta rojo.
// good: 1 o más = bien, 0 o menos = mal. Tono HSL: 140 = verde, 0 = rojo.
export const tone = (good) => `hsl(${Math.round(140 * Math.min(1, Math.max(0, good)))} 75% 62%)`;
