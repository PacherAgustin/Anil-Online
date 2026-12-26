import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { defineConfig } from "vite";
import { ICONS } from "./src/app-icon.js";

// La versión cuenta los cambios de CAMBIOS.md desde la última estable: v<estable>.<grandes>.<medianos>.<chicos>
function appVersion() {
  const count = { Grandes: 0, Medianos: 0, Chicos: 0 };
  let stable, size;
  for (const line of readFileSync(resolve(import.meta.dirname, "../CAMBIOS.md"), "utf8").split("\n")) {
    const since = line.match(/^## Desde la v(\d+)\.0\.0\.0$/);
    if (since && stable) break; // (la más nueva está arriba)
    if (since) stable = since[1];
    else if (line.startsWith("### ")) size = line.slice(4);
    if (stable && line.startsWith("- ") && !(size in count)) throw new Error(`CAMBIOS.md: «${size}» no es Grandes, Medianos ni Chicos`);
    if (stable && line.startsWith("- ")) count[size]++;
  }
  if (!stable) throw new Error("CAMBIOS.md: falta «## Desde la vN.0.0.0»");
  return `v${stable}.${count.Grandes}.${count.Medianos}.${count.Chicos}`;
}

// Un manifiesto por cada ícono que se puede elegir: igual al de siempre (public/manifest.webmanifest), con sus dibujos
const iconManifests = {
  name: "icon-manifests",
  generateBundle() {
    const text = readFileSync(resolve(import.meta.dirname, "public/manifest.webmanifest"), "utf8");
    for (const icon of Object.keys(ICONS).filter(Boolean)) this.emitFile({ type: "asset", fileName: `manifest-${icon}.webmanifest`, source: text.replaceAll("icons/icon-", `icons/${icon}-`) });
  },
};

// Sitio multi-página. `base: ""` = rutas relativas (sirve igual en
// https://pacheragustin.github.io/Anil-Online/ que en un servidor local).
export default defineConfig({
  base: "",
  plugins: [iconManifests],
  define: { __APP_VERSION__: JSON.stringify(appVersion()) },
  build: {
    target: "es2022",
    rollupOptions: {
      input: {
        index: resolve(import.meta.dirname, "index.html"),
        play: resolve(import.meta.dirname, "play.html"),
        diag: resolve(import.meta.dirname, "diag.html"),
      },
    },
  },
  server: {
    headers: {
      "Cross-Origin-Opener-Policy": "same-origin",
      "Cross-Origin-Embedder-Policy": "require-corp",
    },
  },
});
