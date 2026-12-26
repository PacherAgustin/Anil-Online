# Añil Online

> Copia de `anil-web-lab` (el laboratorio de Añil Web), como proyecto aparte. Se publica en
> https://pacheragustin.github.io/Anil-Online/ y guarda todo con el prefijo «online» (carpeta `online/` de OPFS,
> `online-…` en IndexedDB/localStorage/caché y service worker `online-coi-serviceworker.min.js`), así no toca el juego
> ni las partidas del original ni del laboratorio, que están en el mismo dominio. Estado inicial: tag `online-base`
> (ver [PLAN.md](PLAN.md)). Experimentos heredados del laboratorio: [OPTIMIZACIONES.md](OPTIMIZACIONES.md).

Reproductor web (Safari en iPhone) para juegos de RPG Maker XP / Pokémon Essentials, pensado para
**Pokémon Añil**. Usa [mkxp-z](https://github.com/mkxp-z/mkxp-z) compilado a WebAssembly (core libretro
con Ruby MRI 3.3) + RetroArch web vía [Nostalgist.js](https://nostalgist.js.org/).

- Página: https://pacheragustin.github.io/Anil-Online/
- Plan, estado y reglas de trabajo: [PLAN.md](PLAN.md)
- Cambios del emulador, de donde sale la versión: [CAMBIOS.md](CAMBIOS.md)
- Versiones fijadas del motor: [versions.env](versions.env)

Este repositorio **no** contiene ni distribuye archivos de ningún juego. Licencia del sitio: GPL v3
(mkxp-z es GPL v2+, RetroArch GPL v3).

Botones para jugar (`web/src/art-pad.txt`): adaptación del pack [Buttons](https://greenpixels.itch.io/pixel-art-asset-3) de
greenpixels_, con licencia [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/deed.es).

Letra de la página: [Jersey 10](https://github.com/scfried/soft-type-jersey), con licencia
[OFL 1.1](web/public/jersey-10-OFL.txt). Los íconos son propios (`web/src/fonts/icons.txt`).

## Estructura
- `.github/workflows/build.yml` — compila todo en GitHub Actions y publica en GitHub Pages.
- `web/` — la página (Vite): `index.html`, `play.html` (el juego: elegir el .zip y jugar), `diag.html` (diagnóstico).
- `web/compat/zz-anil-web.rb` — script de compatibilidad que el motor carga antes del juego (Win32API, HTTPLite).
- `test-game/` — proyecto de prueba propio (genera `Data/Scripts.rxdata` y lo empaqueta como `.mkxpz`).
