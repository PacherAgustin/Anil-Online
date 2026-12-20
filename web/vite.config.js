import { resolve } from "node:path";
import { defineConfig } from "vite";

// Sitio multi-página. `base: ""` = rutas relativas (sirve igual en
// https://pacheragustin.github.io/anil-web-lab/ —el laboratorio— que en un servidor local).
export default defineConfig({
  base: "",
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
