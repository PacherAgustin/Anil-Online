// Las mejoras de rendimiento, cada una con el valor que midió mejor (OPTIMIZACIONES.md). En la página ya no se cambian (pedido del
// usuario, 26-dic-2026): solo las pruebas, por una vez y con la dirección, para comparar con y sin ellas: play.html?lab=img:0,pre:0
export const LAB = { gc: "rapida", img: "4", pre: "1", tiles: "1", oscuro: "1", eventos: "1", aleatorio: "1", pokedex: "1", rutas: "1", mochila: "1", especies: "1", dibujo: "1", lienzo: "1", textos: "1", banco: "0" };
for (const [, name, value] of (new URLSearchParams(location.search).get("lab") || "").matchAll(/([a-z]+):(\w+)/g)) if (name in LAB) LAB[name] = value;

/** El script de compatibilidad con esos valores (module AnilWebLab), después de su primera línea, que es la de codificación */
export function withLab(compat) {
  const values = Object.entries(LAB).map(([name, value]) => `"${name}" => "${value}"`);
  return compat.replace("\n", `\nmodule AnilWebLab\n  OPTS = { ${values.join(", ")} }.freeze\nend\n`);
}
