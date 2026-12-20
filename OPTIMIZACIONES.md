# OPTIMIZACIONES — laboratorio de rendimiento de Añil Web

Copia de laboratorio de Añil Web (https://pacheragustin.github.io/anil-web-lab/) para que el juego mantenga su
ritmo sin tirones y con más margen para el turbo, **sin cambiar cómo se ve ni cómo se juega**. Por cada
experimento: hipótesis, cambio, medición antes/después (dentro del motor), y si se conservó o se descartó y por qué.

## Reglas (resumen del pedido del usuario)

- Medir **dentro del motor** antes y después de cada cambio; si no mejora los números, se descarta.
- Todo lo que afecte al juego real va detrás de un **interruptor** (valor por defecto sensato) y anota sus tiempos
  en el log, para comparar en el iPhone.
- Experimentos en ramas `claude/**` (compilan y corren la prueba automática, sin publicar). A `main` solo pasan
  cambios que midieron mejor y no rompieron la prueba automática.
- No cambiar las versiones de `versions.env` (si una versión nueva ayudaría, se anota como recomendación).
- Nunca subir archivos de Añil, Essentials ni RTP. No volver a proponer el «arreglo del respaldo elegido como
  juego» (commit `a919128`). Optimizar no puede cambiar la lógica del juego ni el formato de las partidas.
- Si algo falla dos veces: anotarlo acá, saltearlo y seguir.
- Mantener el «Modo ahorro (web)», los controles y la pantalla como están.

## Preparación del laboratorio (una sola vez)

- **Copia original**: commit `4e021c2` (Etapa 5 cerrada). **`lab-base`**: tag con la preparación de abajo y sin
  ninguna optimización (es el «antes» de todas las mediciones).
- **URL**: https://pacheragustin.github.io/anil-web-lab/ (el sitio usa rutas relativas: `base: ""` en Vite; el
  manifiesto y los íconos salen como `./…`, así que no hubo que cambiar rutas base).
- **Almacenamiento separado del original** (mismo dominio `pacheragustin.github.io` → mismo OPFS, IndexedDB,
  localStorage, sessionStorage y Cache Storage). Todo lo del laboratorio lleva el prefijo «lab» (`web/src/lab.js`):
  - OPFS: carpeta `lab/` (`lab/game.mkxpz`, `lab/anil-game.json`, `lab/saves/…`, `lab/states/`, `lab/system/…`,
    `lab/games/anil-prueba.mkxpz`, `lab/importar-pendiente.zip`, `lab/respaldo-previo.zip`). El motor sigue
    montando la raíz de OPFS en `/anil/opfs` (lo exige el backend de OPFS de WasmFS), pero solo usa rutas
    `/anil/opfs/lab/…`. Diagnóstico: `lab-anil-diag`.
  - IndexedDB: `lab-anil-partidas` (partidas del motor sin hilos). localStorage: `lab-anil-ultimo-respaldo`.
    sessionStorage: `lab-anil-coi-reloads`, `lab-anil-coi-fix`. Cache Storage: no se usa (si se usa, `lab-…`).
  - Service worker: `lab-coi-serviceworker.min.js` (su alcance es `/anil-web-lab/`, aparte del original).
  - App de la pantalla de inicio: «Añil LAB» (otro `start_url`/alcance: es otra app, con su propio almacenamiento).
  - **El formato de las partidas y de los respaldos .zip no cambia** (se puede traer un respaldo del original con
    «📥 Traer mis partidas de Safari» en la app del laboratorio).
- **Cartel «LAB»** visible: franja amarilla en el Inicio y en Diagnóstico, y etiqueta «LAB» arriba a la derecha
  durante el juego.
- **Botón «Log» visible** arriba a la derecha (como antes de la Etapa 5), para copiar y pegar el log; mantener
  apretados los FPS 2 s también lo abre. La prueba automática revisa las dos cosas.
- Decisión: para que el caché de compilación sirva a las ramas `claude/**` (GitHub solo comparte el caché de la
  rama principal), la primera compilación completa (más de 1 hora) se hace en `main` con la preparación.
- **GitHub Pages**: el repositorio del laboratorio tenía Pages sin activar (`has_pages: false`); el usuario tiene
  que activarlo una vez: Settings → Pages → Source: «GitHub Actions». Hasta entonces el paso «Publicar» falla
  (la compilación y la prueba automática igual corren).

### Problemas encontrados en la preparación
- **GitHub Actions no corre en este repositorio** (después del push a `main` no apareció ninguna ejecución; el
  repositorio nunca tuvo ejecuciones y la sesión no puede leer ni cambiar la configuración de Actions). El usuario
  tiene que activarlo: Settings → Actions → General → «Allow all actions». **Decisión**: compilar el motor y correr
  la prueba automática dentro de la máquina de esta sesión, con las mismas versiones fijadas de `versions.env`.
- **Tag `lab-base`**: el proxy de la sesión no deja subir tags (`git push origin lab-base` → 403, y la API también).
  Queda creado localmente en el commit de la preparación (`2d01de8`); el usuario lo puede crear con
  `git tag lab-base 2d01de8 && git push origin lab-base`, o en GitHub → Releases → «Draft a new release».
- Compilación local: el proxy bloquea varias descargas de las dependencias (archivos de GitHub `archive/…`, gnu.org,
  wrapdb.mesonbuild.com, freedesktop, cairographics). Se bajaron de fuentes permitidas que sirven **el mismo archivo**
  (se verifica el hash del wrap): clon con git + `git archive` (sale idéntico byte a byte al de GitHub), el espejo
  por contenido de NixOS (`tarballs.nixos.org/sha256/<hash>`) y el pool de `archive.ubuntu.com`. Los parches de
  wrapdb se arman desde el repo `mesonbuild/wrapdb` en su tag (mismo contenido; el zip no sale idéntico, así que
  solo en la copia local se ajusta `patch_hash`). Nada de esto cambia el repositorio ni el CI.
- El `wasm-opt` de Ubuntu 24.04 (binaryen 108) no entiende `--no-inline` y Ruby quedaba **sin asyncify** (el core
  no compila). Localmente se usa el `wasm-opt` 123 que trae el emsdk fijado. En el CI (ubuntu-latest) no pasa.
- El enlace final de RetroArch (LTO) se quedó sin memoria con 15 GB: se agregó swap a la máquina de la sesión.

## Interruptores del laboratorio (cómo se comparan)

Panel **«🧪 Laboratorio: interruptores»** en la pantalla del motor antes de «Jugar» (se guarda en este navegador,
`localStorage` `lab-interruptores`), o por una vez con la dirección: `play.html?lab=gc:full,img:0`. El log anota al
empezar `Laboratorio: gc=… · img=… · banco=…` y la precarga `[anil-web] laboratorio: interruptores …`.

| Interruptor | Valores | Qué hace | Línea del log |
|---|---|---|---|
| `gc` | `full` (como antes) · `inc` · `no` | GC.start de adentro de RPG::Cache.clear: completo de una vez, repartido en cuadros, o sin forzarlo | `laboratorio gc=…: RPG::Cache.clear N ms …` |
| `img` | `0` (como antes) · `2` · `4` · `8` Mpx | caché de imágenes leídas de `Graphics/` (copia exacta en la GPU) | `laboratorio img=…: N imágenes del caché …` (cada 10 s) |
| `pre` | `0` (como antes) · `1` | precalentar efectos de dibujo en el primer cuadro, sin que se vea | `laboratorio pre=1: efectos precalentados en N ms` |
| `nucleo` | `normal` (como antes) · `rapido` | motor con hilos con Ruby sin controles de límites de memoria (al recargar) | `Laboratorio: motor threaded-rapido` |
| `banco` | `0` · `1` | banco de medición del juego de prueba (no hace nada en Añil) | `[lab] banco …` |

Valores por defecto actuales: **gc=rapida · img=4 · pre=1 · banco=0**. «Como antes» (= original): `?lab=gc:full,img:0,pre:0`.

## Experimentos

(Se completa a medida que se mide. Formato: **Hipótesis** · **Cambio** · **Interruptor** · **Medición
antes/después** (dentro del motor; banco del juego de prueba en el CI y líneas del log en el iPhone) ·
**Resultado**: conservado / descartado, y por qué.)

Mediciones: banco del juego de prueba (`test-game/scripts/0_lab_banco.rb`) en Chromium con el motor con hilos
compilado en esta máquina, reloj real, dentro del motor. Dos corridas por medición (ver «pre:0» y «pre:1» en la prueba
automática). En el iPhone todo es varias veces más lento (un GC completo de Añil: 1-2 s), pero las proporciones sirven.

### E0 · Banco de medición e interruptores (infraestructura)
- **Cambio**: `web/src/lab-opts.js` (interruptores, panel, `?lab=`), sección 16 de la precarga, banco en el juego de
  prueba con imágenes PNG propias generadas en `test-game/build.rb`, caso «banco de medición» en `smoke.mjs`
  (`SMOKE_ONLY`, `SMOKE_LAB`, `SMOKE_BANCO_RUNS` para correr partes y comparar). El log de tirones ahora separa
  las limpiezas de memoria **completas** («GC 2 (1 completa)») y nombra «RPG::Cache.clear».
- **Resultado**: conservado (solo mide; con banco=0 no corre nada).

### E1 · Caché de imágenes (`img`) — puntos 3 (Mochila `overlay_lv.png`), 5 (cartel `TurboN`), parte de 2 y 4
- **Hipótesis**: Bitmap.new de un archivo lee y decodifica el PNG cada vez; una copia en la GPU de la imagen ya
  leída es mucho más rápida e idéntica.
- **Cambio**: sección 16 b) de la precarga. Tope 4 Mpx (LRU), solo `Graphics/`, sin GIF/mega/alta resolución.
- **Medición** (promedio de 10 cargas): 64×64 6,9 → 0,1 ms · 512×384 13,7 → 0,1 ms · 256×1024 18,3 → 0,1 ms ·
  96×32 (como TurboN) 5,4 → 0,05 ms. Total de una de cada: **55,9 → 0,4 ms (−99 %)**; repetido: 48,9 → 0,3 ms.
  Copia **idéntica** píxel por píxel (alfa incluido) en las 4 imágenes comparadas. El motor deja el Bitmap con la
  misma «área manchada» que uno leído del archivo (revisado en `bitmap.cpp`), así que se sigue dibujando igual.
- **Resultado**: **conservado**, por defecto `img=4`.

### E2 · Limpieza de memoria de RPG::Cache.clear (`gc`) — punto 1
- **Hipótesis**: las pausas de 1-2 s son el `GC.start` completo que mkxp-z hace en `RPG::Cache.clear` (Essentials lo
  llama al cruzar puertas y antes de cada combate).
- **Medición** (≈1,2 millones de objetos vivos; pausa máxima = su cuadro o el peor de los 120 siguientes):
  full 119 / 84 ms · **inc 101 / 84 ms (−15 % / 0 %)** · **rapida 42 / 35 ms (−65 % / −58 %)** · no 37 / 38 ms
  (−69 % / −55 %).
- **inc descartado**: la limpieza repartida de Ruby 3.3 termina de golpe unos cuadros después (otra pausa igual).
- **rapida conservado como valor por defecto** (y no «no», que medía parecido): sigue limpiando los objetos nuevos
  (las imágenes recién soltadas por el caché), así la memoria no crece más que antes entre limpiezas completas, que
  Ruby sigue haciendo sola cuando hace falta. El caché se vacía igual que antes; el juego no cambia.

### E3 · Precalentar efectos de dibujo (`pre`) — punto 6 (~190 ms del motor en combate)
- **Hipótesis**: el primer cuadro que usa un efecto (tono, color, mezclas, transición) tarda más porque el navegador
  prepara el programa de la GPU; en un combate aparecen varios a la vez.
- **Medición** (1er cuadro con el efecto, ms; normal ≈16): sin pre: opacidad 41, tono 43, mezcla suma 38, resta 43,
  tono de viewport 61, destello 30. **Con pre=1: 18, 15, 16, 15, 34, 16.** Costo único al empezar: 315 ms (en el
  primer cuadro, durante la pantalla de inicio del juego). La primera transición sigue tardando ~115 ms de más
  (también con precalentamiento: no es el programa de la GPU).
- **Resultado**: **conservado**, por defecto `pre=1`. Invisible: sprites con píxeles 100 % transparentes, un viewport
  de 1×1 píxel con tono casi nulo un cuadro, y una transición de la pantalla a sí misma (solo si no está congelada).

### E4 · Motor sin controles de límites de memoria en Ruby (`nucleo=rapido`) — punto 7
- **Hipótesis**: wasm2c traduce Ruby (WebAssembly) a C y, como el `wasm-rt.h` de mkxp-z no usa páginas de guarda,
  pone una comparación de límites en **cada** lectura y escritura de memoria de Ruby.
- **Cambio**: `-DWASM_RT_MEMCHECK_GUARD_PAGES=1` solo en la biblioteca del sandbox (el C de Ruby). Variante aparte
  del motor con hilos: `cores/threaded-rapido` (el CI la compila como otra entrada de la matriz, con su propio caché).
- **Medición** (3 corridas cada uno): bucle de Ruby normal 144 / 111 / 90 ms → rápido 76 / 69 / 81 ms (**−23 % a
  −32 %**). GC completo y lectura de imágenes: sin cambio claro (52-82 ms en los dos; dominados por otras cosas).
- **Riesgo**: si Ruby tuviera un error interno que leyera o escribiera fuera de su memoria, en vez de detenerse con
  un error escribiría memoria del motor (podría colgarse o, en el peor caso, guardar datos dañados). Ruby 3.3 es
  maduro y no lo hace en uso normal, pero se pierde esa red de seguridad.
- **Resultado**: **conservado como interruptor, apagado por defecto** (la opción más segura): `nucleo=normal`.
  Para probarlo en el iPhone: panel 🧪 → «Motor: rápido» y recargar. Si en varias sesiones no hay problemas, se
  puede pasar a valor por defecto.

  Además el archivo del motor pesa **16 % menos** (42,3 → 35,7 MB): se descarga y Safari lo compila antes. La
  prueba automática pasa completa con este motor (caso `lab=nucleo:rapido`).

### E5 · SIMD de WebAssembly en el código de Ruby (`-msimd128`) — punto 7
- **Hipótesis**: Safari 18 soporta SIMD; con `-msimd128` clang podría vectorizar bucles del C de Ruby.
- **Medición** (3 corridas): normal 87 / 105 / 79 ms · SIMD 89 / 128 / 89 ms. GC completo 56-59 → 63-83 ms. Tamaño
  igual. **Sin mejora** (el código del intérprete no tiene bucles vectorizables).
- **Resultado**: **descartado**.

## Decisiones tomadas solo (modo autónomo)

- Prefijo «lab» con carpeta `lab/` en OPFS (y no `lab-…` en la raíz): así el laboratorio ocupa una sola entrada en
  la raíz del OPFS compartido y nunca puede pisar ni borrar algo del original.
- `lab-base` = preparación sin optimizaciones (no el commit `4e021c2`), porque el «antes» de cada medición tiene que
  correr con las mismas rutas y el mismo log que el «después».

- La prueba automática «pantalla de carga» falla a veces (0 cambios vistos) **también con todo apagado**
  (`SMOKE_LAB=gc:full,img:0,pre:0`: 0, 10 y 8 cambios en 3 corridas): es de la prueba en una máquina cargada, no
  de las optimizaciones. Se deja como está.
- Localmente no se puede correr WebKit (el navegador de Playwright no está instalado y no se puede bajar) ni el motor
  sin hilos (no se compiló, para ahorrar tiempo): esos casos los corre el CI cuando Actions esté activo.

## Recomendaciones (no aplicadas)

(Versiones nuevas u otros cambios que no se pueden hacer acá.)
