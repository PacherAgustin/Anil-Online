// AÑIL ONLINE: el Pokémon que sale del huevo de la pantalla de carga (egg.js): uno al azar cada vez, con el ícono que trae el juego
// guardado en este aparato. No se sube nada: solo se lee ese archivo. Es un .zip sin comprimir (unzip-worker.js): el índice está
// al final, y cada archivo del juego, tal cual, en el lugar que dice el índice.
import { picture, readArt } from "./art.js";

const ICON = /Graphics\/Pokemon\/Icons\/((?!0)\w+)\.png/gi;
const WIDTH = 128; // px de la página que ocupa un cuadro del ícono

/** Un Pokémon al azar de ese juego: { name, of, frames, unit, foot }. Falla si no tiene. */
export async function randomPokemon(game) {
  const read = async (from, size) => new DataView(await game.slice(from, from + size).arrayBuffer());
  const end = await read(game.size - 22, 22);
  const index = await read(end.getUint32(16, true), end.getUint32(12, true));
  const icons = [...new TextDecoder("latin1").decode(index).matchAll(ICON)];
  if (!icons.length) throw new Error("el juego no trae íconos de Pokémon");
  const icon = icons[Math.floor(Math.random() * icons.length)];
  const entry = icon.index - 46;
  const at = index.getUint32(entry + 42, true);
  const header = await read(at, 30);
  const start = at + 30 + header.getUint16(26, true) + header.getUint16(28, true);
  const image = await createImageBitmap(game.slice(start, start + index.getUint32(entry + 24, true), "image/png"));
  // Los cuadros vienen uno al lado del otro, y son cuadrados
  const side = image.height;
  const frames = Array.from({ length: Math.max(1, Math.floor(image.width / side)) }, (_, i) => {
    const frame = Object.assign(document.createElement("canvas"), { width: Math.min(side, image.width), height: side });
    frame.getContext("2d").drawImage(image, -i * side, 0);
    return frame;
  });
  return { name: icon[1], of: icons.length, frames, unit: WIDTH / side, foot: footOf(frames) };
}

// Dónde se apoya: el medio y lo más bajo de lo que está dibujado
function footOf(frames) {
  const { width, height } = frames[0];
  let [left, right, bottom] = [width, 0, 0];
  for (const frame of frames) {
    const { data } = frame.getContext("2d").getImageData(0, 0, width, height);
    for (let i = 3; i < data.length; i += 4) {
      if (data[i] < 128) continue;
      const x = (i >> 2) % width;
      left = Math.min(left, x);
      right = Math.max(right, x + 1);
      bottom = Math.max(bottom, Math.floor((i >> 2) / width) + 1);
    }
  }
  return { x: (left + right) / 2, y: bottom };
}

// De reserva, por si el juego no los trae: un Ditto hecho acá
const DITTO = `
=quieto o:583870 m:cca4dc l:ecd0f4 d:9c74b4 k:382050
.......ooo..........
.....oollmoo..oo....
....ollmmmmmoolmo...
....olmmmmmmmmmmo...
...olmmmmmmmmmmmo...
...ommkmmmmmkmmmmo..
...ommkmmmmmkmmmmo..
..olmmmmmmmmmmmmmo..
..ommmmkkkkkmmmmmmo.
.olmmmmmmmmmmmmmmmo.
.ommmmmmmmmmmmmmmddo
ommddmmmmmmmmmmddddo
odddddddddddddddddo.
.ooooooooooooooooo..
=estirado @quieto
....................
......oooo..........
....oollmmoo..ooo...
...ollmmmmmmoolmmo..
...olmmmmmmmmmmmmo..
..olmmkmmmmmkmmmmo..
..ommmkmmmmmkmmmmmo.
..ommmmmmmmmmmmmmmo.
.olmmmmkkkkkmmmmmmmo
.ommmmmmmmmmmmmmmmmo
olmmmmmmmmmmmmmmmddo
ommddmmmmmmmmmmddddo
odddddddddddddddddo.
.ooooooooooooooooo..
`;
export function ditto() {
  const frames = [...readArt(DITTO).values()].map((art) => picture(art));
  return { name: "Ditto", of: 0, frames, unit: 4, foot: footOf(frames) };
}
