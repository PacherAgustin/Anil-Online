# PLAN — Reproductor web de Pokémon Añil (RPG Maker XP / Essentials) para Safari en iPhone

> **Al empezar cada sesión: leer este archivo completo primero.**
> Estado actual: **Etapa 1 terminada ✅ y verificada en el iPhone 14 Plus (Safari)** — esperando el OK del
> usuario para empezar la Etapa 2.
> URL: **https://pacheragustin.github.io/Anil-web/** · Próxima: **Etapa 2 (Essentials)** — Opus, esfuerzo alto.

---

## 0. Reglas de trabajo (obligatorias en todas las sesiones)

1. **Una etapa por vez.** Al terminar cada etapa, **detenerse** y esperar el OK del usuario antes de seguir.
2. **Actualizar este PLAN.md** al final de cada etapa (y cuando cambie algo importante): estado actual,
   qué está hecho, qué funciona, qué falta, problemas conocidos.
3. **Dar la URL de prueba** (GitHub Pages) al terminar cada etapa, con qué probar y qué reportar.
4. **Recomendar modelo y esfuerzo** (p. ej. "Opus, esfuerzo alto") para la siguiente etapa.
5. **Versiones fijadas** (ver `versions.env` y la sección "Versiones fijadas"): **no actualizar mkxp-z
   (ni RetroArch / emsdk / WASI SDK) sin avisar antes al usuario** y esperar su OK.
6. Se trabaja directamente sobre **`main`** (GitHub Pages publica desde `main` vía GitHub Actions).
7. **Nunca** subir archivos del juego (Añil, Essentials, RTP) al repo ni a la página.
8. El usuario solo tiene un iPhone (sin PC): todo se compila en GitHub Actions, y las pruebas y
   diagnósticos tienen que poder leerse y copiarse desde la pantalla del teléfono.
9. **Hablarle siempre en español** al usuario (todos los mensajes, sin excepción).

## Versiones fijadas

Definidas en [`versions.env`](versions.env) (las lee el workflow). **No actualizar sin avisar.**

| Componente | Repo | Commit / versión | Notas |
|---|---|---|---|
| **mkxp-z** | `white-axe/mkxp-z` | **`a77623ac2f2df6a9c1c2a220e24e6fc3fac3c365`** | Rama `libretro-syntax-transform` (= `libretro` + transformación de sintaxis Ruby 1.8), commit del 17-dic-2026. Mismo commit que usa la demo oficial `white-axe/mkxp-z-libretro-emscripten` @ `6491d54`. Ruby MRI 3.3 (WASI). |
| RetroArch | `libretro/RetroArch` | `69a4f0ea1e8aaf442ae4858f2e7f2b31a1776576` | Mismo commit que la demo. |
| Emscripten SDK | — | 4.0.8 | Igual que el CI de mkxp-z. |
| WASI SDK | — | 30 | Igual que el CI de mkxp-z. |
| Nostalgist.js | npm | 0.20.2 | Igual que la demo (en `web/package-lock.json`). |
| coi-serviceworker | npm | 0.1.7 | |

---

## 1. Resumen de la investigación (Etapa 0)

### 1.1 Pokémon Añil
- Añil hoy se distribuye como **Pokémon Añil 4.x** (la ex "Definitive Edition" de Skyflyer y DPertierra,
  con permiso de EricLostie). El repo público `Pokemon-Fan-Games/AnilDefinitiveEdition-Releases`
  tiene tags hasta **v4.1.1**. Descarga oficial: blog de Sky Fangames (y el blog de Lostie Fangames).
- Su README dice que el juego se pasó "a una versión más actualizada del programa" (= Pokémon Essentials
  moderno). Varias fichas dicen **"MKXP-Z implementado"** y un error conocido se arregla borrando el
  `mkxp.json` → **el juego ya corre sobre mkxp-z**. Esto implica Essentials **v20/v21** (las que exigen
  mkxp-z y Ruby 3). La versión exacta se confirma en la Etapa 3 leyendo `Data/Scripts.rxdata`
  (constante `Essentials::VERSION`) con el juego que subas.
- Funciones de Añil 4.x que **no pueden andar en el navegador** y habrá que desactivar con stubs:
  - **Modo online** (combates/intercambios en los Centros Pokémon) → usa red (HTTP/sockets).
  - **Actualizador del juego** (consulta si hay versión nueva) → usa HTTP.
- **Acelerador propio**: los comentarios de jugadores y guías mencionan un modo **"Turbo" con la tecla
  ALT** (alterna velocidad). Hay que confirmar en los scripts (Etapa 3) qué velocidades usa
  (probablemente x1/x2/x3 o similar) para que el botón de velocidad de la Etapa 4 use las mismas.
- Formato de descarga oficial: no pude abrir las páginas oficiales desde acá (el proxy de esta
  sesión bloquea blogspot). Lo vemos cuando lo descargues: soportaremos `.zip`, `.rar` y `.7z`.

### 1.2 Motores / ports web existentes
| Opción | Estado | Veredicto |
|---|---|---|
| **mkxp-web** (pulsejet) | Fork del mkxp *original* (no mkxp-z), usa **mruby**; sin cambios desde abr-2023. Requiere "portar" los juegos (mruby no soporta Fibers ni toda la sintaxis de Ruby). | **Descartado**: Essentials v20/v21 necesita Ruby MRI 3.x. Solo reutilizamos ideas. |
| **mkxp-z upstream** (`mkxp-z/mkxp-z`, rama `dev`) | Windows/Linux/macOS. Sin target web. | Base de referencia (scripts `preload/`, Win32API wrap). |
| **mkxp-z libretro** (PR #255 de white-axe, rama `libretro` / `libretro-syntax-transform`) | **Muy activo** (último commit 17-dic-2026). Compila a WebAssembly con Emscripten. Usa **Ruby MRI 3.3 real** (compilado a WASI → `wasm2c` → C, ejecutado como "sandbox" con corrutinas, sin threads ni excepciones). Ya tiene CI que genera el core Emscripten + RetroArch web. Demo pública: `white-axe.github.io/mkxp-z-libretro-emscripten` (corre juegos de RMXP/VX/VXAce sin modificar, incluido uno con Win32API). | **ELEGIDO como base.** Es exactamente "mkxp-z + Ruby MRI en WebAssembly", ya resuelto por el autor de mkxp-z. Nos ahorra la parte más difícil de la Etapa 1. |

Datos técnicos clave del core libretro (revisados en el código):
- Acepta como contenido: `Game.ini`, `mkxp.json`, carpeta, o un archivo `.zip/.7z/.mkxpz`
  (se monta con PhysFS; si es zip, conviene que esté **sin compresión** ("store") por rendimiento).
- Soporta `preloadScript` de `mkxp.json` → **podemos inyectar nuestro script Ruby de compatibilidad**
  (stubs de Win32API, HTTP, online, etc.) sin tocar los archivos del juego.
- `Win32API` existe pero **lanza RuntimeError** en builds libretro → hay que reemplazarlo con
  `win32_wrap.rb` (incluido en mkxp-z) + nuestros stubs.
- El módulo `System` está casi completo (`data_directory`, `platform`, `is_libretro?`, `user_name`…).
  Falta `HTTPLite` (red) → stub.
- Dos variantes Emscripten:
  - **threaded** (+ **OPFS vía WasmFS**): el juego se lee directo del disco del navegador, **no se
    carga entero en RAM**. Necesita `SharedArrayBuffer` → página "cross-origin isolated" →
    en GitHub Pages se logra con `coi-serviceworker` (ya lo usa la demo).
  - **unthreaded**: más simple, pero el juego entero va a la RAM (MEMFS). Con un juego de cientos de MB
    es muy probable que Safari en iPhone cierre la pestaña.
- Frontend de la demo: **Nostalgist.js** (envoltorio de RetroArch web; MIT) + OPFS + Dexie.
  Tiene `pressDown/pressUp` para botones → sirve para nuestros controles táctiles propios.

### 1.3 Licencias
mkxp-z: GPL v2+. RetroArch: GPL v3. → el sitio completo queda **GPL v3**; el repo es público, OK.
**Nunca** se suben archivos del juego al repo ni a la página.

---

## 2. Arquitectura propuesta

```
iPhone Safari / PWA (GitHub Pages, HTTPS)
│
├─ coi-serviceworker.js      → habilita cross-origin isolation (SharedArrayBuffer) + caché offline
├─ index.html + app.js       → nuestra UI: subir juego, progreso, partidas, controles, aviso de girar
│    ├─ Worker de descompresión (zip: streaming con zip.js/fflate; rar/7z: libarchive en wasm)
│    │     └─ escribe los archivos extraídos en OPFS:  /anil/game/...   (no en RAM)
│    ├─ Saves: OPFS /anil/saves/...  ← exportar/importar como .zip
│    └─ Nostalgist.js → RetroArch (Emscripten) + core mkxp-z libretro (wasm)
│             └─ Ruby MRI 3.3 (sandbox) ejecuta los scripts de Essentials/Añil
│                   └─ preload: anil-web-compat.rb (stubs Win32API, HTTP, online, actualizador)
└─ manifest.webmanifest + íconos (PWA standalone/fullscreen)
```

Compilación: **todo en GitHub Actions** (vos no tenés PC). El workflow:
1. Clona `white-axe/mkxp-z` en un **commit fijo** (no seguir la rama, para que no se rompa sola).
2. Compila el sandbox Ruby (WASI SDK 30) → core Emscripten (emsdk 4.0.8, igual que su CI) → RetroArch
   web con el core enlazado.
3. Arma el sitio (frontend + wasm) y lo publica en **GitHub Pages**.

---

## 3. Riesgos principales (y plan B)

| # | Riesgo | Prob. | Mitigación / Plan B |
|---|---|---|---|
| R1 | **Memoria en Safari iOS.** WebAssembly con memoria compartida (threads) y un máximo grande puede fallar al reservar en iOS ("Out of memory"). | Media | Fijar `MAXIMUM_MEMORY` moderado (512 MB–1 GB) y medir. Usar OPFS para no cargar el juego en RAM. Plan B: build unthreaded + archivos "lazy" (leer cada archivo del juego bajo demanda). |
| R2 | **coi-serviceworker en iOS** (y en modo PWA de pantalla de inicio). Requiere una recarga extra la primera vez. | Media-baja | Probarlo en la Etapa 1 antes que nada. Plan B: build unthreaded. Alternativa: hosting con cabeceras COOP/COEP reales (Cloudflare Pages / Netlify, gratis). |
| R3 | **Rendimiento**: Ruby interpretado dentro de wasm (vía wasm2c) en el A15 del iPhone 14 Plus. Essentials v21 + Pokémon visibles en el mapa pueden bajar de 60 fps. | Media | Medir FPS en Etapa 2. Opciones: `frameSkip`, bajar efectos, desactivar en Añil la opción de Pokémon en el mapa si es pesada. |
| R4 | **PR #255 no está mergeado** en mkxp-z; puede cambiar. | Baja | Fijar commit. Actualizar solo a propósito. |
| R5 | **Scripts de Añil** que usen Win32API, red, `Graphics`/`Bitmap` no implementados, o diferencias Ruby 3.1→3.3. | Alta (esperable) | Script de compatibilidad en `preloadScript`; corregir caso por caso en Etapa 3 (Opus). |
| R6 | **Descomprimir `.rar`/`.7z` grande en el iPhone** sin agotar la RAM (libarchive.js suele cargar el archivo entero). | Media | `.zip`: lectura por partes (bajo consumo). `.rar/.7z`: libarchive wasm leyendo el `File` por trozos desde un Worker. Si falla, recomendar re-subir como zip. |
| R7 | **Safari borra datos** de sitios no usados (7 días) y OPFS puede perderse. | Media | `navigator.storage.persist()`, usarlo como PWA (las apps de pantalla de inicio no tienen el borrado de 7 días), y **exportar partidas** (prioridad). |
| R8 | Audio: iOS exige un toque antes de reproducir sonido; MIDI no soportado sin soundfont. | Baja | Pantalla "Tocá para empezar". Essentials usa OGG, no MIDI. |
| R9 | El acelerador de RetroArch (fast-forward) podría no acelerar el juego porque el core usa reloj real (frame-time callback). | Media | Usar el turbo propio de Añil (ALT) o, si no existe, cambiar `Graphics.frame_rate`/ejecutar varios frames desde el preload. |
| R10 | ~~GitHub Pages: publicar desde la rama de trabajo~~ | — | **Resuelto**: se trabaja sobre `main` y Pages está en "Source: GitHub Actions". |

---

## 4. Etapas (orden fijo; me detengo al final de cada una)

### Etapa 1 — Motor mínimo
- Workflow de GitHub Actions: compilar sandbox Ruby + core mkxp-z libretro (Emscripten, **threaded** y
  **unthreaded**) + RetroArch web. Cachear lo posible (la 1ª compilación puede tardar ~1 h).
- Página mínima en GitHub Pages con Nostalgist.js + coi-serviceworker.
- **Proyecto de prueba propio** (sin RTP ni nada con copyright): `Game.ini` + `Data/Scripts.rxdata`
  generado por nosotros, que muestre texto, un sprite que se mueve con las flechas, FPS, versión de
  Ruby y un test de guardar/cargar archivo.
- Página de diagnóstico: `crossOriginIsolated`, OPFS, memoria wasm, WebGL2, AudioWorklet.
- Prueba en tu iPhone: ¿arranca? ¿cuál variante (threaded/unthreaded)? ¿FPS?

### Etapa 2 — Essentials
- Probar con **Pokémon Essentials v21.1 limpio** (o la versión que use Añil) — se descarga
  en el CI desde su fuente pública si está disponible, si no, lo subís vos por la misma vía que Añil.
- `anil-web-compat.rb` (preload): `win32_wrap.rb` de mkxp-z + stubs de Win32API faltantes
  (GetAsyncKeyState, GetPrivateProfileString, ShowCursor, GetSystemMetrics, MessageBox…),
  `HTTPLite` falso, etc.
- Medir rendimiento y memoria en el iPhone.

### Etapa 3 — Añil
- Botón "Subir juego" (`.zip/.rar/.7z`), descompresión en Worker con barra de progreso, guardado en OPFS.
- Detectar versión de Essentials/Añil. "Reemplazar juego" sin tocar las partidas.
- Partidas en OPFS + **Exportar / Importar** (.zip). Aviso si el almacenamiento no es persistente.
- Corregir scripts de Añil que fallen (online, actualizador, Win32API, etc.).
- Confirmar el turbo propio de Añil (tecla y velocidades).

### Etapa 4 — Controles y pantalla
- Cruceta en "+", botones A, B, Correr (y los que Añil use), "MENÚ", velocidad x1/x2/x3.
- Multitáctil, deslizar entre direcciones, vibración leve (si iOS la permite: en Safari la API
  `navigator.vibrate` **no existe**; se evaluará la alternativa del `<input type=checkbox switch>` de
  iOS 18 que produce un "tick" háptico), sin zoom ni selección.
- Aviso "Girá el teléfono" en vertical, zonas seguras (notch), PWA (manifest + meta de Apple) y guía
  de "Agregar a pantalla de inicio" que se muestra una vez.

### Etapa 5 — Retoques finales
- Tamaño/posición/estilo en iPhone 14 Plus (926×428 pt en horizontal; notch a un costado).

---

## 5. Qué está hecho / qué funciona / qué falta

### Etapa 1 — hecho
- `versions.env` con todo fijado (mkxp-z `a77623ac`, ver "Versiones fijadas").
- `.github/workflows/build.yml` (se dispara con push a `main` o a mano):
  1. **Sandbox Ruby** (WASI SDK 30) → caché por commit de mkxp-z.
  2. **Core mkxp-z Emscripten** threaded y unthreaded + **RetroArch web** (emsdk 4.0.8) → caché.
  3. **Sitio** (Vite) + juego de prueba + `build-info.json` → **GitHub Pages**.
  - Tiempos de la 1ª compilación: sandbox ~19 min, core threaded ~17 min, core unthreaded ~55 min
    (el enlace con Asyncify es lento). Con caché (sin tocar `versions.env` ni `CORE_RECIPE`) solo se
    rearma la página: unos pocos minutos.
  - Tamaños: threaded `.wasm` 42 MB (+ `.js` 258 KB); unthreaded `.wasm` 54 MB (+ `.js` 297 KB).
- `web/index.html`: inicio con versión (commits) y enlaces.
- `web/diag.html`: diagnóstico copiable (HTTPS, crossOriginIsolated, SharedArrayBuffer, wasm threads/
  BigInt/SIMD, reserva de memoria wasm 2 GB/1 GB/512 MB, WebGL2, WebGL2/WebGL1 en OffscreenCanvas (Worker)
  y con canvas transferido (como RetroArch), AudioWorklet, OPFS con createWritable y con
  createSyncAccessHandle, almacenamiento/persistencia) +
  prueba opcional de crecer memoria hasta 1.5 GB.
- `web/play.html?v=threaded|unthreaded`: carga el motor con Nostalgist.js.
  - threaded: coi-serviceworker (recarga sola para activar crossOriginIsolated), juego copiado a
    **OPFS** con un Worker (createSyncAccessHandle) y montado vía WasmFS; partidas en OPFS.
  - unthreaded: juego en memoria; partidas copiadas a **IndexedDB** (`web/src/save-sync.js`).
  - Controles táctiles **mínimos** (cruceta que sigue al dedo, A, B, X, Correr) — los definitivos son la Etapa 4.
  - `&opfs=0` (threaded): juego en memoria, sin OPFS (para aislar problemas; en CI se usa en WebKit).
  - **Log en pantalla** (botón "Log" → "Copiar log"), porque en el iPhone no hay consola. El panel muestra
    una foto fija (botón "Actualizar"), oculta las líneas repetidas del motor y guarda el principio y el
    final si la sesión es larga. "Copiar log" confirma con "✅ Copiado (N líneas)".
  - Memoria del motor threaded: la crea la página (`Module.wasmMemory`, compartida, mínimo 128 MB) con
    **máximo 1 GB**, y si Safari no puede, reintenta con 768/512/384 MB (ver error corregido 10).
    `&mem=N` fuerza un máximo de N MB.
- `test-game/`: proyecto RMXP **propio** (sin RTP): `build.rb` genera `Data/Scripts.rxdata` y lo empaqueta
  como `.mkxpz` (zip "store"). Muestra versión de Ruby, `System.platform`, Fiber, Zlib, Win32API,
  FPS (medido con reloj real), contador de **arranques** (prueba de persistencia), sprite movible y una
  pelota, y un **menú de pausa como el de Essentials** (B abre, A elige): "Guardar partida" / "Cargar
  partida" (posición del cuadrado y de la pelota, con `Marshal` en `System.data_directory` = "/Save/",
  con sonido WAV generado) y "300 sprites" (prueba de rendimiento).

### Funciona (verificado)
- La compilación completa en GitHub Actions y la publicación en Pages.
- **Prueba automática en el CI** (`web/scripts/smoke.mjs`, Playwright, job "Prueba automática del motor",
  que corre **en paralelo** con la publicación; el log completo se lee en el log de ese job): sirve el sitio con COOP/COEP reales,
  corre el diagnóstico y abre `play.html` en Chromium y WebKit: toca "empezar", mueve el cuadrado, abre el
  menú → "Guardar partida", recarga y verifica "Arranques: 2" (persistencia) y colores de la captura.
  Resultado (commit `9223d1b`): ✅ chromium/threaded, ✅ chromium/unthreaded, ✅ webkit/unthreaded
  (Ruby **3.3.10**, ~60 FPS, guardar/leer archivo OK, Win32API responde vía el shim de mkxp-z).
  ❌ webkit/threaded: el WebKit de Playwright para Linux no tiene WebGL en hilos ni OPFS (en el iPhone
  sí) → no bloquea. También prueba que "Copiar log" confirme la copia.
- Diagnóstico en el iPhone (Safari y Brave): todo ✅ tras el arreglo de COEP.
- **Prueba final en el iPhone 14 Plus** (Safari, iOS 18.7, sitio `9223d1b`):
  - Diagnóstico: todo ✅, incluido WebGL1/WebGL2 en Worker y con canvas transferido, y OPFS con
    createSyncAccessHandle. Almacenamiento: cuota ~39 GB, persistente: false (esperable fuera de la PWA).
  - **threaded + OPFS: ✅** arranca ~2 s después del toque (WebGL 2.0, AudioWorklet 48 kHz),
    **60 FPS estables** (bajadas de 0–1) **con y sin 300 sprites**, el menú → "Guardar partida" anda y
    la partida **persiste** (Arranques sube al salir y volver a entrar).
  - **unthreaded: ✅** 60 FPS sin carga, **~48 FPS con 300 sprites** y moviéndose mucho (Asyncify),
    guardar/cargar anda y **persiste** (IndexedDB).
  - **Conclusión: la variante objetivo es threaded + OPFS**; unthreaded queda de reserva para navegadores
    sin `crossOriginIsolated`.

### Persistencia de partidas (verificación final de la Etapa 1)
| Variante | Dónde se guarda | iPhone (usuario) | CI (sitio `b3f5a6f`, Chromium/WebKit) |
|---|---|---|---|
| **threaded + OPFS** | OPFS (disco privado del sitio), directo desde el motor | ✅ Arranques 2 → 3 → 4 al salir y entrar, y tras cerrar Safari | ✅ "Arranques: 2" + partida leída tras recargar (6 de 6 en Chromium) |
| **unthreaded** | IndexedDB (`save-sync.js` copia cada 2 s y al salir) | ✅ "Arranques: 2" tras salir y entrar | ✅ "Arranques: 2" + partida leída, en Chromium y WebKit |

Las dos variantes **no comparten** partidas (cada una tiene su contador). Se borran si el usuario borra los
datos de Safari o tras ~7 días sin usar la página fuera de la PWA (ver R7).

### Errores encontrados y corregidos en la Etapa 1
1. coi-serviceworker usaba `COEP: credentialless` en Safari → nunca se aislaba (ver abajo).
2. Los Blob del core no tenían tipo MIME → los hilos (module workers) no cargaban y el motor threaded
   se colgaba en "emscripten preRun" sin error.
3. Nostalgist renombra el canvas a `id="canvas"` → el CSS por id dejaba de aplicar y RetroArch dibujaba
   en 64×64. Ahora el canvas se llama `canvas` desde el HTML.
4. `display:flex` en el panel de Log pisaba el atributo `hidden` → el log tapaba la pantalla
   (regla global `[hidden]{display:none!important}`).
5. Sin `mkxp.json`, mkxp-z ejecuta los juegos RMXP en **compatibilidad Ruby 1.8**
   (`syntaxTransform: 2`). Añil trae su propio `mkxp.json` (→ Ruby 3 puro); el juego de prueba ahora
   también trae uno con `"syntaxTransform": 0`. **Ojo en la Etapa 2/3**: si se borra el `mkxp.json` del
   juego, se activaría el modo 1.8 y Essentials v20/21 fallaría.
6. Cruceta: cada flecha "capturaba" el dedo → al deslizar no cambiaba de dirección. Ahora la cruceta
   es una sola zona que calcula la dirección según la posición del dedo (4 direcciones, zona muerta central).
7. unthreaded sin IDBFS → las partidas no persistían. Ahora `web/src/save-sync.js` copia la carpeta de
   partidas a **IndexedDB** cada 2 s y al salir de la página, y la restaura antes de arrancar
   (verificado en CI: "Arranques: 2" tras recargar, en Chromium y WebKit).
8. **threaded en Safari/iPhone: pantalla negra.** Reproducido en el WebKit del CI con `?opfs=0`:
   `[EMSCRIPTEN/WebGL] Failed to initialize webgl` — RetroArch estaba compilado para **WebGL1**
   (`HAVE_OPENGLES3=0`) y WebKit no crea ese contexto desde el hilo de RetroArch (canvas transferido).
   Arreglo: threaded compilado con `HAVE_OPENGLES3=1` (WebGL2; el diagnóstico del iPhone confirmó WebGL2
   en OffscreenCanvas). El diagnóstico ahora prueba también WebGL1/WebGL2 con canvas transferido.
   **No se puede verificar en el CI**: el WebKit de Playwright para Linux no crea WebGL (ni 1 ni 2) en
   Workers ni tiene OPFS → webkit/threaded siempre falla ahí. Se verifica solo en el iPhone.
   Si el motor threaded no puede iniciar WebGL, ahora lo dice en pantalla (no queda negro).
   **Confirmado en el iPhone**: con WebGL2 el motor threaded anda a 60 FPS.
9. **"Copiar log" en el iPhone**: el panel reemplazaba el texto con cada línea nueva (cada pocos
   segundos) → se perdía la selección y no se podía copiar a mano; además era larguísimo (RetroArch
   repite ~40 líneas negociando el contexto de OpenGL, y todo salía con "WARN" delante). Ahora: foto fija
   del log + "Actualizar", `textarea` de solo lectura (permite "Seleccionar todo"), copia con
   `execCommand` y, si falla, con `navigator.clipboard`, con confirmación en el botón; repetidas ocultas.
10. **"Out of memory" en el iPhone** (riesgo R1, threaded, sitio `0ab9771`): después de varias pruebas,
    `new WebAssembly.Memory` falló al preparar el motor. El core pedía memoria compartida con máximo
    **2 GB** (default de Emscripten); Safari reserva todo el máximo de una memoria compartida y no libera
    enseguida la de cargas anteriores. Ahora la página crea la memoria con máximo 1 GB (y menos si falla) y,
    si no puede, pide cerrar la pestaña/Safari. **Ojo Etapa 2**: medir cuánta memoria usa Essentials; si
    1 GB no alcanza, el juego fallaría al crecer la memoria (malloc sin memoria).
    Verificado en CI (2 veces, con recarga) y en el iPhone (video del usuario: threaded a 60 FPS con 300 sprites).
11. **Lupa de selección de texto / zoom al tocar dos veces los controles en iOS**: cancelar solo los
    eventos de puntero no alcanza; ahora se cancelan `touchstart/touchmove/touchend` sobre `#pad` y el
    canvas (los eventos de puntero siguen llegando) + `user-select/touch-callout: none` en los controles.
    **Confirmado en el iPhone.**
12. **Controles como en Rojo Fuego / Essentials** (pedido del usuario): sin botón "Correr" ni "X";
    **mantener B = correr** y botón **"Menú"** para guardar/cargar. Verificado en el código público de
    Essentials (Maruno17/pokemon-essentials, `Game_Player#can_run?` usa `Input::BACK`; `Scene_Map#update_input`
    abre el menú con `Input::ACTION` = `Input::A`, y no caminando). En mkxp-z libretro `Input::A` = botón X
    de RetroArch → el botón "Menú" manda ese. **Confirmado en el iPhone.** **Etapa 3**: confirmar que Añil no cambió estas teclas.

Prueba del usuario en el iPhone (video, commit `450bb28`): unthreaded ✅ (52–60 FPS, se mueve, guarda y
carga en la sesión); threaded ❌ pantalla negra (punto 8). El usuario aclaró que en Añil la partida se
guarda desde el **menú** ("Guardar partida"), no con un botón: el juego de prueba ahora tiene un menú de
pausa (B abre, A elige) igual que Essentials. En la prueba final (sitio `9223d1b`) el usuario preguntó si
era normal que "Cargar partida" no devolviera la pelota verde a su lugar: el juego de prueba solo
guardaba el cuadrado; ahora guarda los dos.

### Falta
- Etapa 1: nada. **Sonido confirmado en el iPhone** (se oyen los efectos al guardar/cargar). Ojo: con el
  iPhone en modo silencio, Safari no reproduce Web Audio (si molesta, existe `navigator.audioSession.type = "playback"`).
- Etapas 2 a 5.
- (Para más adelante) cachear el motor (~42–54 MB) en el dispositivo para no bajarlo en cada visita
  (hoy depende de la caché HTTP del navegador); se resuelve con la PWA (Etapa 4).

### Problemas conocidos
- Las partidas de cada variante están en lugares distintos (threaded: OPFS; unthreaded: IndexedDB) y no
  se comparten. En la Etapa 3 (partidas + exportar/importar) hay que unificarlas.
- unthreaded baja a ~48 FPS con mucha carga en el iPhone (threaded no): usar threaded salvo que no haya
  `crossOriginIsolated`.
- En vertical la imagen 4:3 queda chica arriba de los controles (el aviso de "girá el teléfono" es Etapa 4).
- **Cuelgue ocasional en el CI** (Chromium, threaded): 2 de 20 cargas con nuestra memoria de 1 GB se
  quedaron sin que arranque el hilo principal (sin error; la 2ª vez después de "[OPFS] Mount OPFS"),
  0 de 12 con la memoria del core (`&wasmmem=0`). Ambas fueron el primer caso de la tanda → no concluyente.
  En el iPhone el usuario entró/salió y cerró Safari muchas veces sin que pase. Se deja 1 GB (arregla el
  "Out of memory"); la prueba automática sigue comparando ambos. Si vuelve a pasar: sospechar del arranque
  de hilos (OPFS de WasmFS crea su propio hilo) y agregar un reintento automático.
- La fuente "Arial" no existe → mkxp-z usa su fuente incluida (Liberation Sans). Añil trae sus fuentes.
- (**Resuelto**) Safari y Brave en iPhone daban `crossOriginIsolated: false` con el service worker activo:
  coi-serviceworker 0.1.7 usa por defecto `COEP: credentialless` en todo navegador sin
  `window.chrome`/`window.netscape` (Safari y todos los de iOS) y WebKit no lo soporta. Arreglo:
  `window.coi = { coepCredentialless: () => false }` antes del script → `require-corp` (todo el sitio es
  del mismo origen). Confirmado en el iPhone (commit `770ed29`) en Safari y Brave.
- Ver Riesgos (sección 3). Pendiente confirmar versión exacta de Essentials de Añil.
- El core unthreaded tarda ~55 min en compilarse la primera vez (solo vuelve a pasar si cambian versiones).

### Lecciones de la Etapa 1 (revisar antes de tocar el motor en las etapas siguientes)
Resumen de los errores 1–12 de arriba, como reglas:
1. **Safari/iOS + coi-serviceworker**: siempre `window.coi = { coepCredentialless: () => false }` antes del
   script. Sin eso `crossOriginIsolated` queda en `false` y no hay hilos.
2. **Todo Blob que cargue código lleva tipo MIME** (`text/javascript`, `application/wasm`); si no, los
   workers de los hilos no arrancan y el motor se cuelga sin error.
3. **Nostalgist renombra el canvas a `id="canvas"`**: no usar otro id ni CSS por id.
4. **`mkxp.json` decide Ruby 3 vs. compatibilidad 1.8**: nunca correr un juego Essentials v20+ sin su
   `mkxp.json` (o sin `"syntaxTransform": 0`).
5. **WebGL en Safari desde un hilo = WebGL2**: el RetroArch threaded se compila con `HAVE_OPENGLES3=1`.
   El WebKit del CI no puede probar esto (no tiene WebGL en workers ni OPFS): lo threaded se verifica
   en Chromium (CI) y en el iPhone.
6. **Memoria**: el motor threaded usa memoria compartida creada por la página con máximo 1 GB
   (reintenta con menos). Si un juego necesita más, falla al crecer → medir en la Etapa 2.
7. **iOS táctil**: cancelar `touchstart/touchmove/touchend` sobre controles y canvas (no alcanza con los
   eventos de puntero); `user-select/touch-callout: none`; la cruceta es una sola zona que sigue al dedo.
8. **Log para el usuario**: foto fija + "Copiar log" con confirmación; nunca reescribir el texto mientras
   lo lee. Todo error del motor tiene que verse en pantalla (no dejar pantalla negra muda).
9. **Teclas de Essentials** (código público): USE = `Input::C` (A), BACK = `Input::B` (B; mantenido =
   correr), ACTION = `Input::A` (botón "Menú", abre el menú de pausa si no camina).
10. **Desde la sesión de desarrollo no se pueden bajar artefactos ni abrir github.io** (proxy): la
    verificación es con la prueba automática del CI (`web/scripts/smoke.mjs`) y su log, más el iPhone.

### Variante elegida para las etapas siguientes: **threaded + OPFS**
- **Rendimiento**: en el iPhone mantiene **60 FPS con 300 sprites**; unthreaded baja a ~48 FPS (todo el
  código pasa por Asyncify, que es más lento). Essentials/Añil con mapas, eventos y Pokémon en el mapa
  van a exigir más que el juego de prueba.
- **Memoria**: el juego se lee **desde OPFS** a medida que se necesita; en unthreaded el juego entero va a
  la RAM (MEMFS). Añil pesa cientos de MB → en unthreaded es muy probable que Safari cierre la pestaña.
- **Partidas**: se escriben directo en OPFS (persisten sin copias periódicas a IndexedDB).
- **Requisito**: `crossOriginIsolated` (funciona en Safari y Brave de iPhone con el arreglo de COEP).
- **unthreaded queda solo de reserva** (navegadores sin `crossOriginIsolated`); no se le agregan
  funciones nuevas salvo que haga falta.

## 6. Próxima etapa: **Etapa 2 — Essentials** (después del OK del usuario)
Modelo recomendado: **Opus, esfuerzo alto** (compatibilidad de scripts Ruby + Win32API, depuración sin
consola en el iPhone).

A tener en cuenta al empezar:
- Usar la variante **threaded + OPFS** (la Etapa 1 mostró que es la que mejor anda en el iPhone).
- **Regla 7**: Essentials tampoco se puede publicar en la página ni subir al repo. Si existe una fuente
  pública, el CI puede bajarlo solo para la prueba automática (sin publicarlo). Para probarlo en el
  iPhone, el usuario tendrá que cargarlo desde el teléfono → la Etapa 2 tiene que definir cómo
  (probablemente adelantando una versión simple del botón "Subir juego" de la Etapa 3).
- El `mkxp.json` del juego decide la compatibilidad Ruby 1.8 (ver error corregido 5).
- Si algo falla en el iPhone: "Log" → "Copiar log" → pegar en el chat.

## 7. Referencias
- mkxp-z: https://github.com/mkxp-z/mkxp-z (PR #255: https://github.com/mkxp-z/mkxp-z/pull/255)
- Rama libretro: https://github.com/white-axe/mkxp-z/tree/libretro
- Demo web libretro: https://white-axe.github.io/mkxp-z-libretro-emscripten/ (código: https://github.com/white-axe/mkxp-z-libretro-emscripten)
- mkxp-web: https://github.com/pulsejet/mkxp-web
- Nostalgist.js: https://nostalgist.js.org/
- coi-serviceworker: https://github.com/gzuidhof/coi-serviceworker
- Añil 4.x releases: https://github.com/Pokemon-Fan-Games/AnilDefinitiveEdition-Releases
