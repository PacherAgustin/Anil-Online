// AÑIL ONLINE: lo que comparten los cuadros de la página, en pixel art (common.css).

/** Pone ese texto. Si empieza con un emoji, va como dibujito (fonts/icons.txt). */
export function setText(el, text) {
  const [, char, rest] = text.match(/^(\p{Extended_Pictographic}\uFE0F?) (.*)$/su) || [];
  if (!char) return (el.textContent = text);
  const icon = document.createElement("i");
  icon.textContent = char;
  el.replaceChildren(icon, " " + rest);
}

/** Pregunta en un cuadro de la página, en lugar del `confirm` del navegador. Promesa: ¿aceptó? */
export function ask(text, yes) {
  const box = document.createElement("dialog");
  box.className = "ask";
  const answers = document.createElement("div");
  for (const [name, value] of [["Cancelar", ""], [yes, "yes"]]) {
    const b = document.createElement("button");
    b.textContent = name;
    b.onclick = () => box.close(value);
    answers.append(b);
  }
  box.append(text, answers);
  document.body.append(box);
  box.showModal();
  return new Promise((resolve) => {
    box.onclose = () => {
      box.remove();
      resolve(box.returnValue === "yes");
    };
  });
}
