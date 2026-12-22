import "./common.css";
import { bigInt, exceptions, simd, threads } from "wasm-feature-detect";
import { getBuildInfo, short } from "./build-info.js";

const tbody = document.getElementById("results");
const lines = [];

function row(status, name, detail = "") {
  const icon = { ok: "✅", bad: "❌", warn: "⚠️", info: "ℹ️" }[status];
  const tr = document.createElement("tr");
  tr.innerHTML = `<td>${icon}</td><td><b></b><br><span class="muted"></span></td>`;
  tr.querySelector("b").textContent = name;
  tr.querySelector("span").textContent = detail;
  tbody.append(tr);
  lines.push(`${icon} ${name}${detail ? ": " + detail : ""}`);
}

const MB = 1024 * 1024;
const PAGE = 65536;

async function main() {
  const info = await getBuildInfo();
  row("info", "Sitio", info ? `${short(info.site_commit)} · mkxp-z ${short(info.mkxpz_commit)}` : "sin build-info");
  row("info", "Navegador", navigator.userAgent);
  row(
    "info",
    "Dispositivo",
    `CPU lógicas: ${navigator.hardwareConcurrency ?? "?"} · pantalla ${screen.width}×${screen.height} @${devicePixelRatio}x · ` +
      `PWA: ${matchMedia("(display-mode: standalone)").matches || navigator.standalone ? "sí" : "no"}`,
  );

  row(window.isSecureContext ? "ok" : "bad", "Contexto seguro (HTTPS)", String(window.isSecureContext));
  row(
    window.crossOriginIsolated ? "ok" : "bad",
    "crossOriginIsolated (necesario para la variante threaded)",
    `${window.crossOriginIsolated} · service worker: ${navigator.serviceWorker?.controller ? "activo" : "no activo"}`,
  );
  row(typeof SharedArrayBuffer === "function" ? "ok" : "bad", "SharedArrayBuffer", typeof SharedArrayBuffer);

  const feats = { threads: await threads(), simd: await simd(), bigInt: await bigInt(), exceptions: await exceptions() };
  row(feats.threads ? "ok" : "bad", "WebAssembly threads", String(feats.threads));
  row(feats.bigInt ? "ok" : "bad", "WebAssembly BigInt", String(feats.bigInt));
  row("info", "WebAssembly SIMD / excepciones", `${feats.simd} / ${feats.exceptions}`);

  // Reserva de memoria (sin usarla): el motor pide 128 MB iniciales con máximo 2 GB.
  for (const shared of [true, false]) {
    if (shared && typeof SharedArrayBuffer !== "function") continue;
    const res = [];
    for (const maxMB of [2048, 1024, 512]) {
      try {
        new WebAssembly.Memory({ initial: (128 * MB) / PAGE, maximum: (maxMB * MB) / PAGE, shared });
        res.push(`${maxMB} MB ✓`);
      } catch (e) {
        res.push(`${maxMB} MB ✗ (${e.name})`);
      }
    }
    const allOk = res.every((r) => r.includes("✓"));
    row(allOk ? "ok" : "warn", `Reservar memoria wasm ${shared ? "compartida" : "normal"} (128 MB, máx …)`, res.join(" · "));
  }

  // WebGL2 en el hilo principal
  try {
    const gl = document.createElement("canvas").getContext("webgl2");
    row(
      gl ? "ok" : "bad",
      "WebGL2",
      gl ? `máx. textura ${gl.getParameter(gl.MAX_TEXTURE_SIZE)} · ${gl.getParameter(gl.VERSION)}` : "no disponible",
    );
  } catch (e) {
    row("bad", "WebGL2", String(e));
  }

  // Audio
  const AC = window.AudioContext || window.webkitAudioContext;
  row(
    AC && "audioWorklet" in AC.prototype ? "ok" : "bad",
    "AudioWorklet (audio de la variante threaded)",
    AC ? ("audioWorklet" in AC.prototype ? "disponible" : "no disponible") : "sin AudioContext",
  );

  // OPFS en el hilo principal
  try {
    const root = await navigator.storage.getDirectory();
    const dir = await root.getDirectoryHandle("online-anil-diag", { create: true }); // prefijo «online» (ver online.js)
    const fh = await dir.getFileHandle("w.txt", { create: true });
    let detail = "getDirectory OK";
    if (typeof fh.createWritable === "function") {
      const w = await fh.createWritable();
      await w.write("hola");
      await w.close();
      detail += " · createWritable OK (" + (await (await fh.getFile()).text()) + ")";
    } else {
      detail += " · createWritable NO existe (se usa un Worker para escribir)";
    }
    await dir.removeEntry("w.txt");
    row("ok", "OPFS (disco privado del sitio)", detail);
  } catch (e) {
    row("bad", "OPFS (disco privado del sitio)", String(e));
  }

  // Pruebas en Worker
  try {
    const w = new Worker(new URL("./diag-worker.js", import.meta.url), { type: "module" });
    const out = await new Promise((resolve, reject) => {
      const t = setTimeout(() => reject(new Error("timeout")), 10000);
      w.onmessage = (ev) => {
        clearTimeout(t);
        resolve(ev.data);
      };
      w.onerror = (ev) => {
        clearTimeout(t);
        reject(new Error(ev.message || "error en worker"));
      };
      // Dos <canvas> transferidos al hilo, igual que hace RetroArch (uno para WebGL1, otro para WebGL2)
      let c1, c2;
      try {
        c1 = document.createElement("canvas").transferControlToOffscreen();
        c2 = document.createElement("canvas").transferControlToOffscreen();
      } catch {
        /* sin transferControlToOffscreen */
      }
      w.postMessage(c1 ? { c1, c2 } : null, c1 ? [c1, c2] : []);
    });
    w.terminate();
    row(out.offscreenWebgl2 === "OK" ? "ok" : "bad", "WebGL2 en OffscreenCanvas (Worker)", out.offscreenWebgl2);
    row(out.offscreenWebgl1 === "OK" ? "ok" : "warn", "WebGL1 en OffscreenCanvas (Worker)", out.offscreenWebgl1);
    row(
      out.transferredWebgl2 === "OK" ? "ok" : "bad",
      "Canvas transferido a un hilo (como RetroArch): WebGL2 / WebGL1",
      `${out.transferredWebgl2 ?? "sin transferControlToOffscreen"} / ${out.transferredWebgl1 ?? "-"}`,
    );
    row(out.opfsSync.startsWith("OK") ? "ok" : "bad", "OPFS con createSyncAccessHandle (Worker)", out.opfsSync);
  } catch (e) {
    row("bad", "Pruebas en Worker", String(e));
  }

  // Almacenamiento
  try {
    const est = await navigator.storage.estimate();
    const persisted = await navigator.storage.persisted?.();
    row(
      persisted ? "ok" : "warn",
      "Almacenamiento",
      `usado ${(est.usage / MB).toFixed(1)} MB de ${(est.quota / MB).toFixed(0)} MB · persistente: ${persisted}`,
    );
  } catch (e) {
    row("warn", "Almacenamiento", String(e));
  }

  const copy = document.getElementById("copy");
  copy.disabled = false;
  copy.onclick = async () => {
    const text = "Diagnóstico Añil Online\n" + lines.concat(extra.length ? ["", ...extra] : []).join("\n");
    try {
      await navigator.clipboard.writeText(text);
      copy.textContent = "¡Copiado!";
    } catch {
      prompt("Copiá este texto:", text);
    }
  };
}

const extra = [];
const extraPre = document.getElementById("extra");
function log(s) {
  extra.push(s);
  extraPre.textContent = extra.join("\n");
}

document.getElementById("grow").onclick = async () => {
  if (typeof SharedArrayBuffer !== "function") return log("Sin SharedArrayBuffer: no se puede probar memoria compartida.");
  try {
    const mem = new WebAssembly.Memory({ initial: (128 * MB) / PAGE, maximum: (2048 * MB) / PAGE, shared: true });
    log("Memoria compartida creada: 128 MB (máx. 2 GB)");
    for (const target of [256, 512, 768, 1024, 1536]) {
      await new Promise((r) => setTimeout(r, 50));
      const cur = mem.buffer.byteLength / MB;
      mem.grow((target - cur) * (MB / PAGE));
      // Tocar la memoria para que se reserve de verdad
      const view = new Uint8Array(mem.buffer);
      for (let i = 0; i < view.length; i += 4096) view[i] = 1;
      log(`  creció a ${target} MB ✓`);
    }
    log("Prueba de memoria terminada sin errores.");
  } catch (e) {
    log("  falló: " + e);
  }
};

document.getElementById("persist").onclick = async () => {
  try {
    const ok = await navigator.storage.persist();
    log("navigator.storage.persist() → " + ok + (ok ? "" : " (en iPhone suele ser true solo si el sitio está agregado a la pantalla de inicio)"));
  } catch (e) {
    log("persist() falló: " + e);
  }
};

main().catch((e) => row("bad", "Error inesperado", String(e?.stack || e)));
