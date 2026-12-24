// AÑIL ONLINE: dibujos hechos a mano, en texto (compat/art-*.txt): cada letra es un punto de un color. El juego los dibuja con
// compat/online-art.rb.

/** El texto → Map: nombre → { colors, rows } */
export function readArt(text) {
  const list = new Map();
  let last;
  for (const line of text.split("\n")) {
    if (!line || line[0] === "#") continue;
    if (line[0] !== "=") {
      last.rows.push(last.half ? line + [...line].reverse().join("") : line);
      continue;
    }
    const [name, ...colors] = line.slice(1).split(" ");
    const like = colors[0]?.[0] === "@" && list.get(colors.shift().slice(1)); // los mismos puntos, con otros colores
    last = { half: name.endsWith("|"), colors: { ...like?.colors, ...Object.fromEntries(colors.map((c) => c.split(":"))) }, rows: like?.rows || [] };
    list.set(name.replace("|", ""), last);
  }
  return list;
}

/** Un <canvas> con el dibujo, de un punto por punto (se agranda con CSS). `edge`: con un contorno de ese color por fuera. */
export function picture({ colors, rows }, edge = "") {
  const pad = edge ? 1 : 0;
  const c = document.createElement("canvas");
  c.width = rows[0].length + 2 * pad;
  c.height = rows.length + 2 * pad;
  const g = c.getContext("2d");
  const paint = (dx, dy, color) =>
    rows.forEach((row, y) =>
      [...row].forEach((letter, x) => {
        if (letter === ".") return;
        g.fillStyle = "#" + (color || colors[letter]);
        g.fillRect(x + pad + dx, y + pad + dy, 1, 1);
      }),
    );
  if (edge) for (const [dx, dy] of [[-1, 0], [1, 0], [0, -1], [0, 1]]) paint(dx, dy, edge);
  paint(0, 0);
  return c;
}
