// AÑIL ONLINE: chat de texto entre los dos (pedido del usuario). El botón 💬 abre el historial, para leer y para escribir. Lo que
// llega con el chat cerrado aparece un rato sobre el juego, en letra chica y sin molestar: los toques lo atraviesan.
//
// Va por la sala (room.js) y no pasa por el juego: C [número, texto] · c <número> = me llegó. Lo que no llegó a mandarse (se cortó
// la conexión, o el otro todavía no entró) sale solo cuando vuelve la conexión, y si llega repetido se descarta por el número.
import { onlineKey } from "./online.js";
import { outline } from "./me.js";
import { setText } from "./ui.js";

const $ = (id) => document.getElementById(id);
const STORE = onlineKey("chat");
const KEEP = 200; // mensajes en el historial
const MAX = 300; // letras por mensaje
const POPS = 3; // cuántos se ven a la vez sobre el juego
const clean = (t) => String(t).replace(/\p{Cc}+/gu, " ").trim().slice(0, MAX);

let list = []; // { id, me, who, text, at, ok }
let unread = 0;
let link = { inRoom: false, connected: false };
let colorOf = () => ""; // el del contorno del nombre del otro

function restore() {
  try {
    const old = JSON.parse(localStorage.getItem(STORE) || "[]");
    if (Array.isArray(old)) list = old.filter((m) => typeof m?.id === "string" && typeof m.text === "string").slice(-KEEP);
  } catch {
    /* no era nuestro formato */
  }
}

function add(m) {
  list = [...list, m].slice(-KEEP);
  store();
}

function store() {
  try {
    localStorage.setItem(STORE, JSON.stringify(list));
  } catch {
    /* sin localStorage: el historial dura hasta cerrar la página */
  }
}

function when(at) {
  const d = new Date(at);
  const time = d.toLocaleTimeString("es", { hour: "2-digit", minute: "2-digit", hourCycle: "h23" });
  return d.toDateString() === new Date().toDateString() ? time : `${d.getDate()}/${d.getMonth() + 1} ${time}`;
}

// El nombre del otro, como se lo ve en el juego
function signed(who, after) {
  const name = document.createElement("b");
  name.textContent = who;
  outline(name, colorOf());
  return [name, after];
}

function draw() {
  const isOpen = !$("chatpanel").hidden;
  if (isOpen) unread = 0;
  $("chatbtn").hidden = !link.inRoom;
  setText($("chatbtn"), `💬 ${unread || ""}`);
  $("chatbtn").classList.toggle("unread", unread > 0);
  if (!isOpen) return;
  $("chatlist").replaceChildren(
    ...list.map((m) => {
      const row = document.createElement("div");
      row.className = m.me ? "mine" : "theirs";
      const text = document.createElement("span");
      text.textContent = m.text;
      const small = document.createElement("small");
      small.append(...(m.me ? [`${when(m.at)} ${m.ok ? "✓" : "⏳"}`] : signed(m.who, ` · ${when(m.at)}`)));
      row.append(text, small);
      return row;
    }),
  );
  $("chatlist").scrollTop = $("chatlist").scrollHeight;
  const waiting = list.some((m) => m.me && !m.ok);
  $("chathint").textContent = !link.connected ? "Sin conexión con tu amigo: lo que escribas le llega cuando vuelva." : list.length || waiting ? "" : "Todavía no hay mensajes. ¡Escribile algo!";
}

// Sobre el juego, unos segundos (más, si es largo). Con la página tapada espera a que se la vuelva a ver.
function pop({ who, text, news }) {
  const box = document.createElement("div");
  box.append(...signed(who, (news ? " " : ": ") + text));
  const pops = $("chatpops");
  pops.append(box);
  while (pops.childElementCount > POPS) pops.firstElementChild.remove();
  const go = () => {
    if (document.hidden) return;
    document.removeEventListener("visibilitychange", go);
    setTimeout(() => box.classList.add("bye"), 5000 + text.length * 70);
    setTimeout(() => box.remove(), 5600 + text.length * 70);
  };
  document.addEventListener("visibilitychange", go);
  go();
}

/** `wire(tipo, texto)` manda por la sala; `who()` y `color()`: cómo se llama el otro, y el color de su nombre */
export function setupChat({ wire, who, color, log }) {
  colorOf = color;
  restore();
  const panel = $("chatpanel");
  const input = $("chattext");
  input.maxLength = MAX;
  const deliver = (m) => link.connected && wire("C", JSON.stringify([m.id, m.text]));

  // Con el teclado del teléfono abierto, el cuadro ocupa solo lo que queda a la vista
  const view = window.visualViewport;
  const fit = () => {
    if (!view || panel.hidden) return;
    panel.style.top = `${view.offsetTop}px`;
    panel.style.height = `${view.height}px`;
    panel.classList.toggle("short", view.height < 260);
    $("chatlist").scrollTop = $("chatlist").scrollHeight;
  };
  view?.addEventListener("resize", fit);
  view?.addEventListener("scroll", fit);

  const open = () => {
    if (!link.inRoom) return;
    panel.hidden = false;
    $("chatpops").replaceChildren();
    draw();
    fit();
    // En la compu se puede escribir ya. En el teléfono se abriría el teclado encima del historial.
    if (matchMedia("(pointer: fine)").matches) input.focus();
  };
  const close = () => {
    input.blur();
    panel.hidden = true;
    draw();
    scrollTo(0, 0); // (el iPhone corre la página para que se vea el cuadro donde se escribe)
  };
  $("chatbtn").onclick = open;
  $("chatclose").onclick = close;
  panel.addEventListener("click", (e) => e.target === panel && close());
  // (sin esto, al tocar «Enviar» el teclado del teléfono se cierra)
  $("chatsend").addEventListener("pointerdown", (e) => e.preventDefault());
  $("chatform").onsubmit = (e) => {
    e.preventDefault();
    const text = clean(input.value);
    input.value = "";
    if (!text) return;
    const m = { id: crypto.randomUUID().slice(0, 13), me: true, text, at: Date.now(), ok: false };
    add(m);
    deliver(m);
    draw();
  };
  // (se anota antes que keyboard.js, así este Esc no abre además el menú del juego)
  addEventListener(
    "keydown",
    (e) => {
      if (panel.hidden || e.code !== "Escape" || e.isComposing) return;
      e.stopImmediatePropagation();
      close();
    },
    true,
  );

  return {
    open,
    /** Aviso de algo que hizo el otro («ganó la Medalla Roca»): se ve igual que un mensaje, y no queda en el historial */
    news: (text) => pop({ who: who(), text, news: true }),
    state(next) {
      const back = next.connected && !link.connected;
      link = next;
      if (!link.inRoom && !panel.hidden) close();
      if (back) list.filter((m) => m.me && !m.ok).forEach(deliver);
      draw();
    },
    receive(kind, data) {
      if (kind === "c") {
        const m = list.find((x) => x.me && x.id === data);
        if (m) m.ok = true;
        store();
        return draw();
      }
      let id, text;
      try {
        [id, text] = JSON.parse(data);
      } catch {
        return; // no era nuestro formato
      }
      if (typeof id !== "string" || !/^[\w-]{1,20}$/.test(id) || typeof text !== "string") return;
      wire("c", id);
      text = clean(text);
      if (!text || list.some((m) => !m.me && m.id === id)) return;
      const m = { id, me: false, who: who(), text, at: Date.now() };
      add(m);
      log(`chat: llegó un mensaje (${text.length} letras)`); // (lo que dice no va al log: el log se comparte)
      if (panel.hidden) {
        unread++;
        pop(m);
      }
      draw();
    },
  };
}
