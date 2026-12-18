# Añil Web

Reproductor web (Safari en iPhone) para juegos de RPG Maker XP / Pokémon Essentials, pensado para
**Pokémon Añil**. Usa [mkxp-z](https://github.com/mkxp-z/mkxp-z) compilado a WebAssembly (core libretro
con Ruby MRI 3.3) + RetroArch web vía [Nostalgist.js](https://nostalgist.js.org/).

- Página: https://pacheragustin.github.io/Anil-web/
- Plan, estado y reglas de trabajo: [PLAN.md](PLAN.md)
- Versiones fijadas del motor: [versions.env](versions.env)

Este repositorio **no** contiene ni distribuye archivos de ningún juego. Licencia del sitio: GPL v3
(mkxp-z es GPL v2+, RetroArch GPL v3).

## Estructura
- `.github/workflows/build.yml` — compila todo en GitHub Actions y publica en GitHub Pages.
- `web/` — la página (Vite): `index.html`, `play.html` (motor; «Mi juego» = elegir el .zip del juego), `diag.html` (diagnóstico).
- `web/compat/zz-anil-web.rb` — script de compatibilidad que el motor carga antes del juego (Win32API, HTTPLite).
- `test-game/` — proyecto de prueba propio (genera `Data/Scripts.rxdata` y lo empaqueta como `.mkxpz`).
