# OPTIMIZACIONES — laboratorio de rendimiento de Añil Web

> **Heredado de `anil-web-lab`.** Este repositorio es Añil Online: acá la URL es
> https://pacheragustin.github.io/Anil-Online/ y el prefijo de almacenamiento es «online» (ver [PLAN.md](PLAN.md)).
> Lo de abajo describe el laboratorio tal como era; las mediciones siguen valiendo. **Desde el 26-dic-2026 no hay panel de
> interruptores** (pedido del usuario): cada mejora queda con el valor de `web/src/lab-opts.js`, que solo cambian las
> pruebas (`?lab=…`). El motor «rápido» (`nucleo=rapido`, E4 y E13) se sacó.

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
  (la compilación y la prueba automática igual corren). **Actualización**: el usuario activó Actions y Pages; la
  ejecución de `main` (`0b8d28a`) compiló, pasó la prueba automática y publicó la página.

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
`localStorage` `online-interruptores`), o por una vez con la dirección: `play.html?lab=gc:full,img:0`. El log anota al
empezar `Laboratorio: gc=… · img=… · banco=…` y la precarga `[anil-web] laboratorio: interruptores …`.

| Interruptor | Valores | Qué hace | Línea del log |
|---|---|---|---|
| `gc` | `full` (como antes) · `inc` · `rapida` · `no` | GC.start de adentro de RPG::Cache.clear: completo de una vez, repartido en cuadros, solo el rápido, o sin forzarlo | `laboratorio gc=…: RPG::Cache.clear N ms …` |
| `img` | `0` (como antes) · `2` · `4` · `8` Mpx | caché de imágenes leídas de `Graphics/` (copia exacta en la GPU) | `laboratorio img=…: N imágenes del caché …` (cada 10 s) |
| `pre` | `0` (como antes) · `1` | precalentar efectos de dibujo en el primer cuadro, sin que se vea | `laboratorio pre=1: efectos precalentados en N ms` |
| `tiles` | `0` (como antes) · `1` · `2` | guardar el tileset y los autotiles ya armados de 1 o 2 mapas anteriores (puertas, vuelta de los combates) | `laboratorio tiles=…: tileset «X» reutilizado / leído del archivo en N ms` y `autotiles reutilizados N …` |
| `oscuro` | `0` (como antes) · `1` | círculos de luz de la oscuridad de los mapas oscuros (Túnel Roca) con las mismas llamadas a `fill_rect` pero sin rehacer las cuentas | `laboratorio oscuro=1: círculos de luz rápidos N (x ms c/u) …` |
| `eventos` | `0` (como antes) · `1` | el mapa: sombras ocultas, huellas, escaleras laterales y personajes ocultos sin trabajo que no se ve; eventos quietos y personajes a los que no les cambió nada, sin repetir el recorrido entero en cada cuadro (E19 y E26; mismo resultado) | `laboratorio eventos=1: atajos con el mismo resultado …` al empezar; el tiempo en `mapa (ms de Ruby por cuadro)` |
| `aleatorio` | `0` (como antes) · `1` | randomizer: el sorteo de movimientos de cada especie nueva con la lista ya armada (mismo sorteo, mismo movimiento) | `laboratorio aleatorio=…: movimientos al azar N (x ms c/u) …` (cada 10 s) |
| `pokedex` | `0` (como antes) · `1` | página de datos de la Pokédex: las listas de cada especie sin recorrer la Pokédex miles de veces (mismas listas) | `laboratorio pokedex=1: listas de la página de datos N (x ms c/u)` |
| `rutas` | `0` (como antes) · `1` | recordar qué imágenes y sonidos de `Graphics/` y `Audio/` existen (se olvida ante cualquier escritura) | `laboratorio rutas=1: imágenes y sonidos ya buscados N (sin ir al disco) …` |
| `mochila` | `0` (como antes) · `1` | mochila: no volver a dibujar los paneles del equipo ni la lista de objetos que no cambiaron (mismo dibujo) | `laboratorio mochila=1: paneles del equipo sin volver a dibujar N …` |
| `especies` | `0` (como el juego) · `1` | **cambio del juego pedido por el usuario**: randomizer con todas las especies de las generaciones elegidas desde el principio (legendarios y pseudolegendarios incluidos; mismos niveles) | `laboratorio especies=1: …` |
| `dibujo` | `0` (como antes) · `1` | filtro entre el motor y el navegador (`web/src/gl-thrift.js`): no repite lo que ya está puesto y junta los cuadritos del piso en una sola orden (misma imagen; al recargar) | — (la línea `Laboratorio: … dibujo=1`) |
| `lienzo` | `0` (como antes) · `1` | el lienzo mide lo que mide el juego (512 × 384) y lo agranda el navegador, en vez de medir toda la pantalla (`web/src/canvas-fit.js`; misma imagen; al recargar) | `Setting real canvas size: 512 x 384` |
| `nucleo` | `normal` (como antes) · `rapido` | motor con hilos con Ruby sin controles de límites de memoria (al recargar) | `Laboratorio: motor threaded-rapido` |
| `banco` | `0` · `1` | banco de medición del juego de prueba (no hace nada en Añil) | `[lab] banco …` |

Valores por defecto actuales: **gc=rapida · img=4 · pre=1 · tiles=1 · oscuro=1 · eventos=1 · aleatorio=1 · pokedex=1 ·
rutas=1 · mochila=1 · especies=1 · dibujo=1 · nucleo=normal · banco=0**. «Como antes» (= original):
`?lab=gc:full,img:0,pre:0,tiles:0,oscuro:0,eventos:0,aleatorio:0,pokedex:0,rutas:0,mochila:0,especies:0,dibujo:0`.
El arreglo del sonido al volver de otra app (ronda 5) no tiene interruptor: es un arreglo.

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

### E6 · Transición de precalentamiento más larga (8 cuadros en vez de 2)
- **Hipótesis**: la primera transición sigue tardando ~115 ms de más aun con pre=1; quizás hace falta una transición
  de precalentamiento más parecida.
- **Medición** (2 corridas cada una): 1ª transición con 2 cuadros 252 / 216 ms · con 8 cuadros 213 / 212 ms; la 2ª
  transición varía 132-201 ms. Dentro del ruido, y el arranque cuesta hasta 260 ms más.
- **Resultado**: **descartado** (queda en 2 cuadros).

### E7 · Medición: volver a un mapa (puntos 2 y 4) con el caché de imágenes de E1
- **Cambio**: parte «mapa» del banco: RPG::Cache.clear + 30 sprites con 6 imágenes por RPG::Cache.load_bitmap (como
  `Scene_Map#transfer_player` → `createSpritesets`, y como los Pokémon salvajes visibles, que cargan su imagen al
  aparecer).
- **Medición** (4 corridas): al volver al mapa, sin caché 45 / 58 / 54 / 49 ms → con caché 6 / 6 / 4 / 4 ms
  (**−87 % a −93 %**). La primera visita no cambia (hay que leer la imagen una vez).
- **Resultado**: confirma E1 para los puntos 2 y 4 en la parte de **imágenes**. El resto de `Spriteset_Map.new`
  (crear objetos de Ruby de Añil/Essentials) se acelera con `nucleo=rapido` (E4); sin los scripts de Añil no se puede
  medir más fino acá: el log del iPhone lo separa («tirón … Spriteset_Map.new … imágenes N · imágenes del caché N»).

### E8 · Costo de los ganchos de la precarga en cada cuadro
- **Hipótesis**: medir FPS, tirones y GC en cada Graphics.update podría costar una parte visible del cuadro.
- **Medición**: 0,005-0,007 ms por cuadro (0,0 % de 16,7 ms).
- **Resultado**: **nada que optimizar** (sin cambio).

### Condiciones de fin
- a) Los 7 puntos quedaron resueltos o descartados con evidencia (tabla de abajo).
- b) Los últimos 3 experimentos (E5 SIMD, E6 transición, E8 ganchos) no mejoraron. → **Se terminó la ronda.**

| Punto | Qué se hizo | Antes → después (banco, Chromium) | Interruptor |
|---|---|---|---|
| 1. Pausas del GC | GC rápido en RPG::Cache.clear (E2) | pausa máx. 119 / 84 → 42 / 35 ms (−58/−65 %) | `gc=rapida` (por defecto) |
| 2. Pokémon salvajes visibles | caché de imágenes (E1, E7) | imagen repetida 5-18 → 0,05-0,1 ms | `img=4` (por defecto) |
| 3. Mochila `overlay_lv.png` | caché de imágenes (E1) | 13,7 → 0,1 ms por carga (512×384) | `img=4` |
| 4. Cambio de mapa | caché (E7) + motor rápido (E4) | volver a un mapa 45-58 → 4-6 ms (imágenes) | `img=4`, `nucleo=rapido` |
| 5. Cartel `TurboN` | caché de imágenes (E1) | 5,4 → 0,05 ms por cuadro (96×32) | `img=4` |
| 6. ~190 ms en combate | precalentar efectos (E3) | 1er cuadro con efecto 30-61 → 15-18 ms (viewport 61 → 34) | `pre=1` (por defecto) |
| 7. Compilación del motor | sin controles de límites (E4); SIMD (E5) descartado | Ruby −23/−32 %, motor 42,3 → 35,7 MB | `nucleo=rapido` (apagado) |

## Ronda 2 · Añil real (en la máquina de la sesión)

El usuario pasó los archivos de Añil (sin música ni sonidos). **Quedaron solo en una carpeta temporal de la sesión**:
nunca en el repositorio ni en la página, y se borran al terminar. Faltan los `Graphics/Pokemon/Front` y `Back` (muy
pesados): se reemplazaron por la tira de Bulbasaur que pasó el usuario (la misma para las 1534 especies), y las
animaciones de combate. Se arma el `.zip` como lo sube el usuario, se instala en el OPFS de un perfil de Chromium
y se carga una partida guardada.

**Cómo se mide**: Chromium sin pantalla con dibujo por software (SwiftShader): el motor tarda 25-30 ms por cuadro
(~30 FPS), mucho más que en el iPhone, pero **los tiempos de Ruby y de leer archivos sí son representativos**.
Recorrido fijo: cargar la partida → bajar la escalera → salir de la casa → entrar y salir 3 veces (**8 puertas**),
2 corridas por configuración. Se cuentan los tirones del log (solo anota los de más de 100 ms).

### Hallazgos en los scripts de Añil (Essentials v21.1 + ~52 plugins)
- Necesita la carpeta `Ruby Library 3.3.0` (`class Set` hace `require "set"`); sin ella no arranca.
- **Turbo** (`[Turbo]`, Graphics.update): mientras se ve el cartel (150 cuadros cada vez que se toca el turbo) hace
  `Bitmap.new("Graphics/Pictures/TurboN")` **en cada cuadro**, sin liberar el anterior. Lo cubre `img`.
- **Mochila** («Bag with interactuable party»): `overlay_lv` sale por `pbDrawImagePositions` → `AnimatedBitmap` →
  `RPG::Cache.load_bitmap`. Lo cubre `img`.
- Añil no redefine `RPG::Cache.clear` (se usa el de mkxp-z) ni `Bitmap#initialize`/`GC.start`: sin conflictos.
- **Tilesets enormes**: 256 × 14 000-23 370 px. En **cada puerta** `Scene_Map#transfer_player` hace
  `disposeSpritesets` → `RPG::Cache.clear` → `createSpritesets`: el tileset se vuelve a leer del archivo y a
  reacomodar (`TilesetWrapper.wrapTileset`), 130-290 ms, aunque sea el mismo del mapa anterior. Lo mismo antes y
  después de **cada combate** (`pbSceneStandby`). Los autotiles se vuelven a expandir (`AutotileExpander`), 36-45 ms.
- `Graphics.transition` (el fundido de las puertas) dura `duración × frame_rate / 20` cuadros, y el core no cuenta
  esos cuadros en `Graphics.frame_count`: **el log anotaba cada fundido como un tirón** (~800 ms «sin nada medido»).

### E9 · Log: los fundidos ya no cuentan como tirones (medición)
- **Cambio**: la precarga mide el tiempo de `Graphics.transition` y lo descuenta del cuadro en el que pasa (FPS, Ruby
  por cuadro y tirones). Solo mide: no cambia el fundido ni nada del juego.
- **Resultado**: conservado. Ahora «tirón» es una pausa de verdad, y cada puerta muestra qué la hizo lenta.

### E10 · Guardar el tileset y los autotiles de los mapas anteriores (`tiles`) — punto 4
- **Hipótesis**: al cruzar una puerta y volver, o al volver de un combate, se vuelve a pedir el mismo tileset que se
  acaba de liberar. Guardarlo ya armado ahorra leerlo y reacomodarlo (130-290 ms) y expandir los autotiles.
- **Cambio** (sección 16 d de la precarga): `TilemapRenderer::TilesetBitmaps#remove`, cuando nadie más usa el tileset,
  lo guarda en vez de liberarlo; `#add` y `AutotileBitmaps#add`, si lo tienen guardado, usan ese mismo Bitmap y
  arman el resto del estado igual que el original (mismo orden de asignaciones). Los Bitmaps guardados no se
  modifican después de armarlos; si alguien los liberó, se leen de nuevo del archivo. `tiles=N`: además del mapa
  actual se guardan los de N mapas anteriores (el resto se libera como siempre).
- **Dos errores encontrados midiendo** (y corregidos): 1) la primera versión liberaba el tileset viejo al guardar el
  que se iba, así que con `tiles=1` nunca se reutilizaba nada (al cambiar de mapa primero se saca el viejo y después
  se pide el nuevo): ahora se guarda uno más hasta que haga falta leer uno del archivo. 2) Los autotiles se guardaban
  pero no se reutilizaban (`AutotileBitmaps` hereda el alias de `TilesetBitmaps` y el gancho no se instalaba).
- **Medición** (Añil real, Chromium; «volver a un mapa» = las 6 puertas de ida y vuelta de cada corrida, 12 en total;
  las de menos de 100 ms no se anotan y se cuentan como 100):

  | Configuración | Tirón medio por puerta | Entrar a la casa / salir al pueblo | `Spriteset_Map.new` |
  |---|---|---|---|
  | Como antes (`gc=full,img=0,pre=0,tiles=0`, 3 corridas) | **554 ms** | 462 / 646 ms | 292 ms |
  | Ronda 1 por defecto (`gc=rapida,img=4,pre=1,tiles=0`, 4 corridas) | **431 ms** | 297 / 564 ms | 235 ms |
  | + `tiles=1` (solo el tileset) | 176 ms | ≤100-114 / 198-297 ms | 86 ms |
  | **+ `tiles=1` (tileset y autotiles)** | **≤169 ms (−61 % / −69 %)** | ≤100-135 / 104-281 ms | **15-18 ms** al volver |
  | + `tiles=2` (solo el tileset) | 183 ms | — | 114 ms |

  Tileset reutilizado: 0-1 ms (contra 130-290 ms leído del archivo); autotiles: 0,0-0,1 ms (contra 36-45 ms). La
  **primera visita** a un mapa no cambia (580-750 ms: hay que leer los archivos una vez). Lo que queda en una puerta
  al pueblo: `RPG::Cache.clear` 5-130 ms (a veces Ruby decide hacer una limpieza completa), leer el mapa y
  `Game_Map#setup` ~30 ms, 50 `Game_Event.new` ~12 ms, 50 `Sprite_Character.new` ~12 ms.
- **Memoria**: un tileset reacomodado ocupa hasta ~25 MB de la GPU (768 × 8192); `tiles=1` deja uno más que antes
  (y sus autotiles, chicos) mientras se juega en otro mapa o en un combate.
- **Resultado**: **conservado, por defecto `tiles=1`** (`2` no mejoró en ida y vuelta y ocupa más memoria).

### E11 · Caché de imágenes más grande (`img=8`) con Añil real
- **Medición** (con `tiles=2`, ida y vuelta): `img=4` 178 ms por puerta · `img=8` 210 ms. En Añil el caché se llena
  con ~58 imágenes (3,2 de 4 Mpx); los tilesets no entran en ningún caso (3,6-6 Mpx cada uno).
- **Resultado**: **descartado** (queda `img=4`).

### E12 · Cartel del turbo con el plugin real (`img=0` contra `img=4`) — punto 5
- **Medición** (tocar el turbo 6 veces, 2 corridas cada uno; ms de Ruby por cuadro en las ventanas de 10 s con el
  cartel): `img=0` 6,8 / 8,8 / 8,9 y 5,9 / 8,1 / 8,8 ms · `img=4` 4,3 / 4,6 / 4,0 y 4,6 / 4,6 / 4,3 ms
  (**≈ −50 %**). Cada TurboN: 5-8 ms leído del archivo, 0,2-0,3 ms del caché.
- **Resultado**: confirma E1 con el juego real (`img=4`, ya por defecto).

### E13 · Motor «rápido» (`nucleo=rapido`) con Añil real — punto 7
- **Medición** (con `tiles=1`, 2 corridas): puertas de ida y vuelta ≤150 ms (motor normal ≤169 ms, dentro del
  ruido). Partes de Ruby al salir al pueblo, rápido / normal: `Game_Map#setup` 28-38 / 25-38 ms, 50 `Game_Event.new`
  16-18 / 12-20 ms, 50 `Sprite_Character.new` 10-19 / 10-22 ms. Turbo: Ruby por cuadro 3,9-4,3 / 4,0-4,6 ms.
- **Resultado**: **sin mejora clara con Añil real** (la del bucle de Ruby de la ronda 1, −23/−32 %, no se nota en el
  juego: el tiempo se va en otras cosas). Sigue como interruptor **apagado**; ya no se recomienda llevarlo al
  original salvo que en el iPhone mida mejor.

### E14 · `gc=no` contra `gc=rapida` con Añil real (y conteo de limpiezas en el log)
- **Cambio de medición**: la línea de FPS del log (cada 10 s) ahora anota las limpiezas de memoria de Ruby de esa
  ventana: «GC N (completas M)». Solo mide.
- **Medición** (`tiles=1`): con `gc=no` las puertas tardan menos (≤133 contra ≤169 ms por puerta, −21 %), porque
  ya no se limpia nada en `RPG::Cache.clear`. Pero en la misma corrida hubo **3 limpiezas completas fuera de las
  puertas** (en ventanas de 10 s sin tirones: pasaron en cuadros comunes, mientras se camina), contra **0** con
  `gc=rapida`, donde las 2 completas que Ruby necesitó pasaron **dentro** de `RPG::Cache.clear` (83 y 89 ms, con la
  pantalla en negro de la puerta). En la computadora una completa de Añil tarda 80-130 ms; en el iPhone son las
  pausas de 1-2 s del punto 1, así que conviene que caigan en la puerta y no mientras se camina.
- **Resultado**: **`gc=no` descartado**; se confirma `gc=rapida` (la decisión de la ronda 1).

### Log: en qué mapa se está (para buscar las zonas con caídas de FPS)
- La línea de FPS (cada 10 s) y cada «tirón» anotan el mapa donde está el jugador: «mapa 2 «Nombre»». Solo mide.

### No se pudo medir con Añil real acá
- **Combates** y **mochila con equipo**: la partida es nueva (todavía sin Pokémon) y los Pokémon de combate son de
  relleno. **Pokémon salvajes visibles**: no hay hierba cerca del comienzo. Quedan las mediciones de la ronda 1 y el
  log del iPhone (la vuelta de cada combate ahora usa `tiles`: «tileset … reutilizado»).

### Condiciones de fin (ronda 2)
- a) Los 7 puntos siguen resueltos o descartados con evidencia; con Añil real se agregó `tiles` (punto 4) y se
  confirmaron `img` (puntos 3 y 5) y `gc=rapida` (punto 1).
- b) Los últimos 3 experimentos (E11 `img=8`, E13 motor rápido, E14 `gc=no`) no dejaron ninguna mejora conservada.
  → **Se terminó la ronda 2.**

| Con Añil real (Chromium en la máquina de la sesión) | Como antes | Ronda 1 (por defecto) | **Ahora (por defecto)** |
|---|---|---|---|
| Volver a un mapa por una puerta (tirón medio) | 554 ms | 431 ms | **≤169 ms** |
| `Spriteset_Map.new` al volver a un mapa | 292 ms | 235 ms | **15-18 ms** |
| `RPG::Cache.clear` (promedio por puerta) | 112 ms | 31 ms | 21-28 ms |
| Primera visita a un mapa (hay que leer los archivos) | 720-800 ms | 570-650 ms | 580-750 ms (sin cambio) |
| Ruby por cuadro con el cartel del turbo | 5,9-8,9 ms | 4,0-4,6 ms | 4,0-4,6 ms |
| `Scene_Map#update` en Ciudad Celeste (E19, con y sin `eventos`) | 8,74 ms | 8,74 ms | **7,50 ms** |
| `Scene_Map#update` en el Túnel Roca (E19, con y sin `eventos`) | 12,99 ms | 12,99 ms | **10,93 ms** |
| Salvaje de una especie nueva con el randomizer (E20) | 350-1050 ms, 3-8 GC | igual | **4-45 ms, 0-1 GC** |

## Ronda 3 · Logs del iPhone (Monte Moon, Ruta 4, Ciudad Celeste) y la cueva oscura

El usuario pasó dos logs del iPhone (sitio `ae2de96`, valores por defecto) y contó que lo peor fue la cueva donde hay
que «prender la linterna». Lo que mostraban los logs:
- **Monte Moon (mapa 13)**: cada puerta 567-600 ms, con «imágenes 5 (437 ms, última Graphics/Tilesets/Cueva1)».
- **Pokémon salvajes visibles**: un tirón de 1304 ms al aparecer uno. **Entrada a combates**: 728-2702 ms. **Menú del
  equipo**: 366-483 ms. **Mochila** al bajar por la lista: 166-212 ms. En esos casos el log no decía en qué se iba
  el tiempo («nada de lo que se mide»).
- **Ciudad Celeste (mapa 15, 112 eventos)**: 31,8 FPS, Ruby 16,5 ms por cuadro (eventos 4,4 · sprites 8,1, de los
  que personajes 5,5) y motor 14,9 ms.
- Los únicos mapas con oscuridad dinámica de Añil (plugin «Caruban's Dynamic Darkness», metadato `dark_map`) son el
  **Túnel Roca (mapas 25 y 26, con 15 y 19 antorchas)**. El Túnel Diglett (mapa 21) no es oscuro: lo más probable es
  que el usuario se refiera al Túnel Roca (se le pregunta en el informe).

### E15 · Tileset guardado devuelto a RPG::Cache y tiles de eventos copiados (`tiles`) — arreglo de E10, punto 4
- **Hallazgo** (regresión de `tiles=1`): cuando un tileset se reutilizaba de los guardados, ya no estaba en
  RPG::Cache (Essentials lo vacía en cada puerta). Cada evento con gráfico de tile (rocas, árboles, carteles: 103 de
  ~220 mapas los tienen; Monte Moon 4 distintos, el Laboratorio 6) pide su tile con `RPG::Cache.tileEx`, que en un
  fallo lee **el tileset entero del archivo** para recortar 32×32 píxeles. Eso eran los 437 ms de «imágenes» del
  Monte Moon.
- **Cambio** (sección 16 d de la precarga, con `tiles`≥1): 1) el tileset guardado que vuelve a usarse se registra
  otra vez en RPG::Cache con la misma clave que le pone Essentials (si nadie lo puso antes); 2) un tile de evento ya
  recortado se guarda (copia privada, hasta 400) y, después de un `RPG::Cache.clear`, se arma uno nuevo copiando esa
  copia (blt exacto sobre un bitmap nuevo) en vez de leer el tileset: mismo tamaño, mismos píxeles (también tono y
  alfa) y mismo estado en RPG::Cache (un BitmapWrapper nuevo con su contador en 1).
- **Medición**: prueba automática con el RPG_Cache oficial de Essentials v21.1 (que el CI baja de su repositorio):
  «3 tiles de eventos copiados sin leer el tileset» (antes, 3 lecturas del tileset). En el iPhone: la línea «tiles de
  eventos (rocas, árboles…) copiados N (x ms c/u) · sacados del tileset M (y ms c/u, contando leerlo)» y el tirón de
  las puertas del Monte Moon (antes «imágenes 5 (437 ms…)»).
- **Resultado**: **conservado** (es parte de `tiles`; con `tiles=0` no hace nada).

### E16 · Log: en qué se va el tiempo en salvajes visibles, combates y el equipo (medición)
- **Cambio**: los tirones ahora también nombran (si el juego los tiene) el paso del jugador, la aparición del
  salvaje visible (crear el Pokémon, su evento, el grito y la animación), `Pokemon.new`, los sonidos, la captura de
  pantalla y la entrada al combate (animación, preparar el combate salvaje o con entrenador, cargar el entrenador,
  `Battle.new`, la escena), el menú del equipo y sus paneles, y cada evento de Essentials (`EventHandlers.trigger`,
  como «evento on_step_taken»). Agrega «Ruby creó N mil objetos» y «bitmaps nuevos N (X Mpx)». Un método que
  adentro dibuja cuadros (escenas, combates) cuenta solo la parte del cuadro del tirón (prueba automática «medición
  por cuadro: 250 ms de ~250»).
- **Resultado**: conservado (solo mide). Hace falta un log nuevo del iPhone para atacar esos tirones.

### E17 · Oscuridad: guardar las máscaras ya dibujadas y copiarlas — descartado
- **Hipótesis**: la máscara de la oscuridad se repite (quieto, 7 tamaños de la «respiración»): anotar lo que dibuja el
  refresh y, si ya se dibujó igual, copiarla.
- **Medición** (plugin real de Añil con datos falsos, dentro del motor, copia privada que no se subió): píxeles
  idénticos, pero quieto 524 → 488 ms (−7 %), **caminando 418 → 613 ms (+47 %)**, Destello quieto 298 → 289 ms,
  Destello caminando 243 → 371 ms (+53 %). Anotar cada rectángulo cuesta casi lo mismo que dibujarlo, y al caminar
  la máscara siempre es nueva (las antorchas se mueven en la pantalla).
- **Resultado**: **descartado**.

### E18 · Oscuridad: círculos de luz más rápidos con las mismas llamadas (`oscuro`)
- **Hipótesis**: casi todo el tiempo del refresh se va en `DarknessSprite#drawCircle`: por cada columna de 2 píxeles
  de cada círculo (3 tonos por luz) hace una raíz cuadrada, varias cuentas en Ruby, un `Color.new` (otra llamada al
  motor) y un `fill_rect` (~1300 por refresh en el Túnel Roca, unas 6-10 veces por segundo).
- **Cambio** (sección 16 e de la precarga): el `drawCircle` del círculo entero (dir 0; las medias lunas de la
  linterna quedan como estaban) hace las **mismas llamadas a `fill_rect`, con los mismos números y en el mismo
  orden**, pero con las alturas de cada radio ya calculadas (la misma raíz, redondeada igual) y un solo `Color` por
  tono (`fill_rect` copia el color; nadie más lo ve). Solo se activa si el `drawCircle` del juego es el de Añil (misma
  huella del código compilado, `dde51309`) o, si no, si en su primera llamada da exactamente lo mismo que la versión
  rápida en ~80 casos (bordes, radios de 1 a 201); si algo difiere, queda el original.
- **Medición**:
  - Plugin real de Añil en Ruby de escritorio: **146 260 llamadas a `fill_rect` idénticas una por una** (quieto,
    caminando, Destello), `Color.new` de 146 260 a 1584; mismo comportamiento ante errores; mapa con imagen de niebla
    y linterna (mapa 50 de la configuración) igual.
  - Plugin real dentro del motor (copia privada): huella «la de Añil», 0 diferencias de píxeles, **quieto 518 → 237 ms
    (−54 %) · caminando 415 → 195 ms (−53 %) · Destello quieto 320 → 149 ms (−53 %) · Destello caminando 233 → 100 ms
    (−57 %)**.
  - Banco (juego de prueba): un círculo de radio 200 con 3 tonos, 5,3-6,2 → 1,7-1,8 ms (−70 %). Prueba automática
    con un sprite de oscuridad propio: 19 máscaras iguales píxel por píxel; quieto 4,5 → 1,6 ms por máscara.
- **Resultado**: **conservado, por defecto `oscuro=1`**.

## Ronda 4 · Ciudad Celeste (112 eventos) y el Túnel Roca con la partida del usuario

El usuario confirmó que la «cueva de la linterna» es el **Túnel Roca (mapas 25 y 26)** y pasó un log de su partida
original (sitio `4e021c2`, mucho más avanzada): 16-29 FPS, Ruby 18-50 ms por cuadro y, cada 5-10 s, **tirones de 1,2
a 2,4 s** con «Sprite_Character.new 1 · imágenes 1 (Followers/…) · Game_Event.new 1 · limpieza de memoria de Ruby
(GC) 3-9»: la aparición de cada Pokémon salvaje visible. Los Pokémon que aparecían (Honchkrow, Mantine, Machamp,
Scizor, Gliscor, Weavile, Rapidash de Galar…) muestran que juega con el **randomizer** de Añil.

Mediciones con Añil real en copias privadas dentro de la sesión (nunca en el repositorio ni en la página), Chromium
de escritorio, reloj real, dentro del motor. Partida nueva que empieza en cada mapa.

**Dónde se va el tiempo en Ciudad Celeste** (apagando una parte por vez, alternando cada 60 cuadros en el mismo
lugar; `Scene_Map#update` 12,7 ms por cuadro, solo para medir: apagar cambia el juego):

| Parte apagada | Ahorro por cuadro |
|---|---|
| Todos los `Sprite_Character#update` | 5,8 ms |
| Todos los `Game_Event#update` | 4,1 ms |
| La actualización de base de los sprites (`Sprite_Character` de Essentials) | 3,0 ms |
| Sombras de Overworld Shadows EX (`Sprite_OWShadow#update`) | 1,7 ms |
| Huellas de Marin | 1,0 ms |
| Lente de la verdad · tinte de día y noche · disparo automático | 0,3 · 0,3 · 0,1 ms |

En Celeste hay 49 flechas de salida (ocultas salvo la que está al lado del jugador) y ~95 de 112 sombras ocultas;
en el Túnel Roca, 143 eventos con 34 escaleras laterales («Slope») y 58 bloques de tile. Essentials actualiza todos
los eventos en cada cuadro aunque estén lejos (`should_update?` sigue en true una vez que un evento se actualizó):
eso es comportamiento del juego y no se toca.

### E19 · Mapas con muchos eventos: cuatro atajos con el mismo resultado (`eventos`)
- **Hipótesis**: buena parte del trabajo por evento termina en algo que no se ve (un sprite oculto al que se le
  ponen 9 propiedades, una lista de huellas vacía que se recorre, la misma cuenta repetida en cada vuelta).
- **Cambio** (sección 16 f de la precarga): 1) **sombras**: si la sombra va a quedar oculta, solo se oculta (y se
  sigue animando su imagen); el cuadro en que vuelve a verse pasa por el original, que le pone todo antes de
  mostrarla. 2) **huellas**: sin huellas, no se recorre la lista vacía. 3) **escaleras laterales**: el original
  compara cada evento con todas las escaleras del mapa recalculando en cada vuelta si el evento está en una escalera
  y su casilla; acá se calculan una vez (mismas comparaciones, mismo resultado). 4) **personajes ocultos** (flechas
  de salida lejos): la actualización de base hace todo igual y en el mismo orden (animación, gráfico, imagen,
  `visible = false`, `bob_height`), salvo recalcular posición, recorte, origen, z, opacidad y mezcla, que no se ven;
  el cuadro en que el personaje vuelve a verse pasa por el original. Con reflejo, base de surf, animaciones, salto,
  escalera lateral, jugador o Pokémon que te sigue, siempre el original. Cada atajo se instala solo si el código de
  Añil es exactamente el revisado (huella del código compilado del método y de cada método del que depende, 22 en
  total); si no, queda el original y el log dice cuál difiere.
- **Medición** (alternando atajos encendidos y apagados cada 60 cuadros, 294 cuadros por modo, `Scene_Map#update`):

| | Original | Con los 4 atajos | Sombras | Huellas | Escaleras | Ocultos |
|---|---|---|---|---|---|---|
| Ciudad Celeste | 8,74 ms | **7,50 ms (−14 %)** | −0,76 | ±0 | ±0 | −0,35 |
| Túnel Roca (mapa 25) | 12,99 ms | **10,93 ms (−16 %)** | −1,46 | −0,45 | −1,15 | −0,62 |

  Comprobación en el motor: cada 5 cuadros con los atajos, cada sombra visible se recalculó con el original y quedó
  igual (1728 en Celeste y 1152 en el Túnel Roca, 0 diferencias).
- **Resultado**: **conservado, por defecto `eventos=1`**. En el iPhone se compara la línea «mapa (ms de Ruby por
  cuadro)» (eventos, personajes) en Celeste y en el Túnel Roca con `eventos=0` y `eventos=1`.

### E20 · Randomizer: el sorteo de movimientos sin rehacer la lista (`aleatorio`) — los tirones de 1-2 s
- **Hallazgo**: con el randomizer, cada Pokémon de una especie que todavía no salió (salvajes visibles, salvajes de
  combate, entrenadores) sortea su lista de movimientos (~15-20 `find_valid_move`, que a veces repiten). Cada
  `random_move` arma desde cero la lista de candidatos: los ~900 movimientos, sacando los de KO en un golpe (`ohko?`
  crea un texto en minúsculas por movimiento y por cada marca) y filtrando por potencia y tipo, para después elegir
  uno con `sample`: **~19 000 objetos y 25 ms por sorteo** en el escritorio. Con el randomizer, casi cada salvaje es
  de una especie nueva.
- **Cambio** (sección 16 g de la precarga): la lista se arma una vez por combinación de «sin KO en un golpe», potencia
  mínima y tipos (las filtradas, a partir de la lista base: cada movimiento se queda o se va por sí solo, así que da
  la misma lista en el mismo orden) y se guarda en memoria (nunca en la partida). El sorteo es el mismo `sample` sobre
  una lista igual: con la misma semilla sale el mismo movimiento y el azar del juego avanza igual. La opción «sin KO
  en un golpe» se consulta en cada sorteo. Solo con la huella de Añil de `random_move`, `ohko?` y
  `display_max_power`; si no, queda el original (y se sigue midiendo).
- **Medición** (dentro del motor, randomizer con los valores por defecto de Añil):
  - `random_move` suelto, 400 sorteos con 10 combinaciones y semillas fijas: **400/400 iguales** (mismo objeto y
    mismo estado del azar después); 25 ms y 19 340 objetos → 0,03-0,13 ms y 10 objetos por sorteo.
  - Pokémon salvaje entero (`pbGenerateWildPokemon`, misma semilla, mismo caché de movimientos): **12/12 iguales**
    (especie, movimientos, IVs, naturaleza, habilidad, ID personal, objeto, experiencia, el caché de movimientos de
    la partida y el azar después); **en total 9163 ms, 5,1 millones de objetos y 60 limpiezas → 65 ms, 20 mil
    objetos y 0 limpiezas** (por salvaje: 350-1050 ms con 3-8 limpiezas → 4-45 ms).
  - Al empezar la partida (Pokémon iniciales al azar): tirón de 2515 ms → 975 ms.
- **Resultado**: **conservado, por defecto `aleatorio=1`**. En el iPhone: los tirones al aparecer salvajes (antes
  1,2-2,4 s con «GC 3-9») y al entrar a combates, y la línea «laboratorio aleatorio=…».

### E21 · `nucleo=rapido` en Ciudad Celeste — sin cambio
- Ruby por cuadro en Celeste: 10,3-11 ms con `normal` y 11,3 ms con `rapido`. Confirma E13: no se cambia.

### Lo que queda en los eventos
- `Game_Event#update` (~40 µs por evento y por cuadro) es lógica del juego: movimiento, disparadores, procesos en
  paralelo. Saltear eventos lejanos cambiaría el comportamiento. No se toca. (En la ronda 6, E26, los eventos **quietos**
  dejaron de repetir su recorrido entero; hacen lo mismo, y ninguno se saltea.)

## Ronda 5 · Menús (Pokédex, mochila, equipo, resumen), randomizer completo y sonido al volver

El usuario pasó un log de su partida del laboratorio en Ciudad Celeste (sitio `7b480bf`, valores por defecto) y pidió
**no llevar nada al original todavía** («quiero dejar todo pulido primero»). Lo más lento del log, en el iPhone:

| Dónde | iPhone (log del usuario) |
|---|---|
| Página de datos de la Pokédex: cambiar de especie | **2,4-3,6 s** (motor hasta 1 s) |
| Mochila: cada movimiento del cursor | 150-316 ms (motor 50-145 ms, 14-21 imágenes nuevas) |
| Abrir el equipo | ~600 ms (`PokemonPartyPanel.new` ×6 = 458-475 ms) |
| Resumen: cambiar de página | 150-309 ms (~197 imágenes nuevas por página) |
| Puertas repetidas de Monte Moon (11↔13) | 130-160 ms (`Game_Map#setup` 32-40, `load_data` 15-19, `Game_Event.new` ×61 22-30) |
| Ciudad Celeste | Ruby 17,6 + motor 15,9 ms por cuadro (30-39 FPS) |

Mediciones con Añil real en copias privadas dentro de la sesión (nunca en el repositorio ni en la página), Chromium
de escritorio (2-3 veces más rápido que el iPhone), dentro del motor: un script privado abre cada menú en Ciudad
Celeste con un equipo de 6 (uno envenenado y otro con 3 PS), 38 especies capturadas y 25 objetos, y mide cada paso
(llamadas a `draw_text`, `blt`, `Bitmap.new`, búsquedas de archivos…). Cada atajo se verificó contra el original.

### E22 · Página de datos de la Pokédex (`pokedex`)
- **Hallazgo**: `pbGenerateDataLists` ([MUI] Pokedex Data Page) recorre las 1519 especies (con formas) y para cada una
  llama hasta 3 veces a `display_species?`, cuya primera línea busca la especie recorriendo la Pokédex entera (1027
  entradas): 4549 llamadas y **~880 ms por especie** en el escritorio (más `pbSortDataList`, que vuelve a recorrer la
  Pokédex por cada especie de cada lista). Lo mismo en los filtros del submenú (`pbFilterDataList`).
- **Cambio** (sección 16 h): mientras se arman las listas, las especies de la Pokédex se juntan una vez en una tabla
  (solo si todas las entradas son tablas comunes con un símbolo en `:species`; si no, el original) y
  `display_species?` mira la tabla en lugar de recorrer la lista; el resto del método es el original. `pbSortDataList`
  usa la posición de la primera entrada de cada especie (el mismo resultado que el recorrido). Solo con la huella de
  los 4 métodos de Añil.
- **Medición**: armar las listas de una especie **867-916 → 117-155 ms**; la página de datos entera 919-1129 →
  199-285 ms. Las 6 listas de 6 especies dieron **la misma huella** que el original (CATERPIE=425e7d3f,
  METAPOD=b8ea4bc3, WEEDLE=1ddd985c, CHARMELEON=27132fb3, PIDGEY=183c5c3d, EEVEE=2de4477d).
- **Resultado**: **conservado, por defecto `pokedex=1`**. Log: «laboratorio pokedex=1: listas de la página de datos N
  (x ms c/u)».

### E23 · Recordar qué imágenes y sonidos existen (`rutas`)
- **Hallazgo**: `pbResolveBitmap` pregunta al disco por cada imagen (abre el archivo y lee un byte; con `.png` y
  `.gif`) y `RTP.exists?`/`RTP.getPath` buscan cada sonido con 3 a 6 extensiones: **~5 ms por imagen** en el
  escritorio. La mochila lo hacía 15 veces por movimiento del cursor (íconos de los 6 Pokémon, «Nv.», el objeto):
  ~70 de los ~150 ms. Abrir el equipo, ~280 búsquedas (las Poké Balls de cada panel). Cada sonido (el del cursor
  incluido) comprueba 4-6 archivos.
- **Cambio** (sección 16 j): la respuesta para cada nombre relativo bajo `Graphics/` o `Audio/` se recuerda (la
  misma que dio el disco; se devuelve una copia del texto, como el original). Se olvida todo si el juego abre un
  archivo para escribir, borra, renombra, crea o borra una carpeta, guarda una imagen (`to_file`, `save_to_png`),
  baja un archivo o monta otra carpeta. Solo con la huella de `pbResolveBitmap`, `pbTryString`, `pbGetFileChar`,
  `canonicalize` y los 4 métodos de `RTP`.
- **Medición**: movimiento del cursor de la mochila 136-160 → 76-85 ms; abrir el equipo 1261 → 570-585 ms;
  cerrarlo 798 → 463-488 ms; cambiar de página del resumen 139-256 → 46-129 ms.
- **Resultado**: **conservado, por defecto `rutas=1`**. Log: «laboratorio rutas=1: imágenes y sonidos ya buscados N
  (sin ir al disco) · buscados en el disco M (x ms c/u) · ahorro estimado Y ms».

### E24 · Mochila: no volver a dibujar lo que no cambió (`mochila`)
- **Hallazgo**: en cada movimiento del cursor, la mochila vuelve a asignar los 6 Pokémon a sus paneles: cada panel
  recarga el ícono (una imagen que se crea y se tira) y vuelve a escribir PS, nivel y género con contorno (~160
  `draw_text`), aunque nada cambió. La lista de objetos se dibuja **dos veces** por movimiento (una al moverse el
  cursor y otra en `pbRefresh`), igual las dos.
- **Cambio** (sección 16 k): cada vez que un panel escribe su texto se anota lo que dibujó (PS, PS máximos, estado,
  Pokérus, nivel, género, variocolor, huevo, anotación y su color, fuentes) y el ícono que cargó (archivo, tono del
  súper variocolor, debilitado permanente). Si al reasignarlo es el mismo Pokémon y todo es igual, se hace lo mismo
  menos recargar el ícono y reescribir el texto (el objeto equipado, la posición y la animación siguen como en el
  original). Con Pokémon oscuro, ícono GIF animado o algo distinto, el original. La lista de objetos: si las filas
  visibles (objeto, cantidad, registrado, favorito, nombre), el cursor, los colores, la fuente y el tamaño son los
  de la última vez, no se vuelve a dibujar. Solo con la huella de 12 métodos de Añil.
- **Medición**: movimiento del cursor (Ruby, con `rutas=1`) 76-85 → 52-71 ms (paneles) → **37-46 ms** (lista).
  Comprobación píxel a píxel dentro del motor: después de 6 movimientos, de cambiar los PS del primero, de
  devolverlos, de cambiar la cantidad de un objeto visible y de devolverla, cada panel (texto, ícono, origen, tono,
  posición) y la lista quedaron **iguales a como los dibuja el original desde cero** (la huella de la lista cambió
  con la cantidad y volvió al devolverla: la comparación sí detecta cambios).
- **Resultado**: **conservado, por defecto `mochila=1`**. Log: «laboratorio mochila=1: paneles del equipo sin volver
  a dibujar N · dibujados M · lista de objetos sin volver a dibujar K · dibujada L».

### Resumen de la ronda 5 (escritorio, dentro del motor)

| Paso | Antes | Después |
|---|---|---|
| Pokédex: listas de una especie | 867-916 ms | **117-155 ms** |
| Pokédex: página de datos | 919-1129 ms | **199-285 ms** |
| Mochila: mover el cursor (Ruby) | 141-155 ms | **37-46 ms** |
| Mochila: abrir | 592 ms | 539 ms |
| Equipo: abrir · cerrar | 1261-1542 · 736-798 ms | **570-585 · 463-488 ms** |
| Resumen: cambiar de página | 139-256 ms | **46-129 ms** |

### Medido y sin cambio
- **Equipo al cerrarse**: el plugin de Repartir Experiencia vuelve a pegar su ícono en cada actualización del panel
  (en cada cuadro del fundido) aunque no se haya borrado nada. Saltearlo podría cambiar el dibujo (pegar una imagen
  con bordes semitransparentes sobre sí misma la oscurece): no se toca (~30 ms en todo el cierre).
- **Ciudad Celeste**: `Scene_Map#update` 14,5 ms por cuadro en el escritorio = 112 personajes (~38 µs) + 112 eventos
  (~36 µs) + ~1 ms; las barras de entrenadores, 0,3 ms. Lo recortable ya se hizo en la ronda 4 (`eventos`).
- **Puertas repetidas** (`Game_Map#setup`, `Game_Event.new`): lógica del juego; no hay un atajo con el mismo
  resultado que valga la pena.

### Cambio del juego pedido por el usuario: randomizer con todas las especies (`especies`) — no es una optimización
- **Pedido**: «estoy en randomizer de la gen 1 y 2, pero no aparecen legendarios ni pseudos, quiero que sea
  literalmente randomizado … desde el primero hasta el último … pero que tengan el nivel bien hecho».
- **Causa**: la regla «Randomizar progresivo» (encendida por defecto en el Modo Random de Añil) solo deja salir
  especies con estadísticas base totales dentro de un rango según las medallas (0-1 medalla: hasta 400; 2: 440;
  3: 480; 4: 520; 5: 560; 6: 600; 7+: 800, con mínimos desde 3 medallas). Medido: 2000 especies al azar con gen 1-2 y
  0 medallas → 121 distintas, totales 200-400, **0 legendarios y 0 pseudolegendarios**.
- **Cambio** (sección 16 i): con `especies=1`, al elegir la especie no se mira ese rango (`valid_bst?` da siempre sí,
  y los encuentros fijos por ruta eligen entre todas en lugar de entre las de estadísticas parecidas). Se respetan las
  generaciones elegidas (gen 1 y 2, o todas) y la lista negra del juego. **El nivel no cambia**: es el de cada ruta,
  entrenador o regalo. Los movimientos siguen la regla del juego. Los iniciales no cambian. No cambia el formato de
  la partida. Las rutas ya visitadas con encuentros fijos guardan la tabla que ya tenían (está en la partida y no
  se toca); las nuevas salen de todas las especies.
- **Medición**: 2000 especies con gen 1-2 y 0 medallas → **339 distintas, totales 200-734, 91 legendarios y 21
  pseudolegendarios**.
- **Resultado**: por defecto `especies=1` (pedido). `especies=0` = como el juego. También se puede apagar la regla
  del juego al empezar una partida nueva («Configurar mis reglas» → «Randomizar progresivo»).

### Arreglo: el sonido se cortaba al volver de otra app (pedido del usuario)
- **Síntoma** (iPhone): al salir a otra app y volver, el juego seguía sin sonido ni música.
- **Causa**: al salir, Safari suspende el `AudioContext` de la página; al volver, el motor (driver de audio de
  RetroArch con AudioWorklet) pide `resume()` fuera de un toque, y Safari puede rechazarlo: queda mudo.
- **Cambio** (`web/src/audio-resume.js`, sin interruptor: es un arreglo): la página anota los `AudioContext` que crea
  el motor y, mientras está a la vista, reanuda los que no estén sonando al volver a la página y en el próximo toque
  o tecla (que cuenta como gesto del usuario). También cubre otra falla conocida de Safari al volver: el sonido dice
  «running» pero su reloj no avanza; al volver a la página se mira si el reloj avanza y, si no, en el próximo toque
  se lo pausa y se lo reanuda. El driver de audio del motor solo suspende el sonido al cerrarse y, si no tiene
  muestras, el AudioWorklet da silencio: reanudarlo de más no cambia lo que suena. Log: «Sonido: el navegador lo dejó
  en «suspended»…», «Sonido: reanudado (al tocar; …)», «Sonido: dice «running» pero no avanza…» y «Sonido: reiniciado
  (al tocar; …)».
- **Prueba automática**: suspende el sonido como Safari y simula un toque: «✅ sonido al volver de otra app: un toque
  lo reanuda (1 AudioContext: running → suspended → running)»; congela el reloj, simula volver a la página y un toque:
  «✅ sonido «running» con el reloj parado: se detecta al volver y un toque lo reinicia (parados 1 → 0; running)».
  Falta confirmarlo en el iPhone.

## Ronda 6 · Menos calor en el teléfono, siempre a 60 cuadros

Pedido del usuario: el iPhone se calienta; bajar el trabajo **sin tocar la imagen, el juego ni los 60 cuadros** (nada de
modo a 30).

### E25 · Filtro entre el motor y el navegador (`dibujo`)
- **Qué se vio** (contando las órdenes WebGL del motor con Añil real): mkxp-z dibuja **cada cuadrito del piso por separado**
  —≈390 dibujos por cuadro en un pueblo— y por cada uno vuelve a pedir la textura, sus cuatro ajustes, su tamaño, los
  uniformes, el VAO y sube sus esquinas: **≈4.700 órdenes por cuadro, casi 300.000 por segundo**, casi todas para dejar puesto
  lo que ya estaba. En Safari cada orden viaja al proceso de la GPU.
- **Cambio**: `web/src/gl-thrift.js`, pegado por `play.js` delante del código del motor. Recuerda lo que está puesto y solo
  pasa lo que cambia algo; junta los rectángulos derechos seguidos que comparten todo (misma lámina, mismos uniformes) en un
  solo dibujo, en el mismo orden, y únicamente si sus cuatro esquinas caen justo en el borde de un píxel (así la cuenta da
  exactamente lo mismo que haciéndola la placa). Cualquier orden que no conoce saca primero lo juntado y pasa como vino.
  Además el canvas se pide **sin profundidad ni plantilla** (RetroArch las pide y nadie las usa: ≈12 MB que el iPhone
  guardaba y volvía a leer en cada cuadro).
- **Mismo dibujo, comprobado**: prueba «espejo» en la sesión (el mismo juego dibujando a la vez en dos contextos, uno con el
  filtro y otro sin él, y comparando **todos los píxeles** de cada cuadro): ≈28.000 cuadros de ≈60 lugares, con sus climas,
  cuevas oscuras, mar, menús, título y combates con animaciones: **0 distintos**.
- **Medición** (Ciudad Verde, por cuadro): órdenes ≈4.700 → 160–650 · dibujos ≈390 → 13–60. CPU en Chromium, hilo del juego
  más proceso que dibuja: 34,8 → 30,9 y 39,4 → 34,4 ms quieto · 37,7 → 28,6 ms caminando; solo el que recibe las órdenes:
  **102 → 47 ms por segundo**. En Chromium una orden es barata (memoria compartida): en Safari debería notarse más.
- **Resultado**: **conservado**, por defecto `dibujo=1`.

### E26 · Eventos y personajes quietos (`eventos`, tres atajos más)
- **Qué se vio**: en el log del iPhone, Ciudad Verde andaba a 38,9 FPS con 12,9 ms de Ruby por cuadro. En un pueblo casi
  todo está quieto, pero cada evento y cada personaje repite en cada cuadro su recorrido entero (cuatro capas en
  `Game_Event#update` y siete en `Sprite_Character#update`, de Essentials y de los plugins) para volver a poner en cada
  propiedad el valor que ya tiene: con 71 eventos quietos, ≈2.600 llamadas al motor y 2.400 objetos por cuadro.
- **Cambio** (sección 16 f, atajos 5 a 7):
  - **Eventos quietos** (ni caminan, ni saltan, ni esperan; sin ruta obligada ni proceso paralelo; con «ruta propia», solo
    entre un paso y el siguiente): hacen de corrido lo único que el original hace en ese caso, que es sumar el tiempo, animar
    el dibujo y mirar si el jugador los pisa o si están parados en una escalera de costado. La hora se pide una vez para
    todos. `Game_Map#update` se saltea la vuelta de «Auto Weather» si ningún evento del mapa tiene un nombre de clima.
  - **Personajes a los que no les cambió nada**: después de pasar entero por el original se guarda lo que ese recorrido miró
    (26 valores: lugar, dirección, cuadro de la animación, gráfico, opacidad, hierba, sombra, cámara, tono del día…). Mientras
    todo siga igual no se toca nada; si solo se movió la cámara, se cambia su lugar en la pantalla (y nada, si estaba afuera y
    sigue afuera). Con una animación encima, reflejo, sombra dirigida, dibujo de varias imágenes, o si es el jugador o el
    Pokémon que te sigue: siempre el original.
  - **¿Lleva sombra?** (`shows_shadow?(true)`): buscaba 25 palabras en los nombres armando una expresión regular por palabra y
    por vez; el Pokémon que te sigue lo pide en cada cuadro. La respuesta para los mismos nombres se recuerda.
  - Cada uno se instala solo si es exactamente el código de Añil: 68 huellas en total (el método y todo de lo que depende).
- **Mismo resultado, comprobado** (con Añil real, solo en la sesión):
  - **Dos partidas gemelas**: el juego entero sin pantalla, con un robot que camina, habla y pisa; una partida con los atajos y
    otra sin ellos, con las mismas teclas y el mismo azar, comparando **en cada cuadro** todos los datos de eventos, jugador,
    seguidores, mapas, pantalla, interruptores, variables, el azar y cada dibujo a la vista. 426 lugares de 215 mapas, 63.239
    cuadros: **iguales**.
  - **Con «caos»**: lo mismo, cambiando al azar cada pocos cuadros algo de algún evento (rutas obligadas, saltos, gráfico,
    transparencia, páginas, tamaño, animaciones, escaleras, procesos), la cámara, el tono del día y el reloj (cuadros largos y
    pausas); todos los lugares, y una parte también con el turbo del juego (×2 y ×2,5): 86.567 cuadros, **iguales**.
  - **¿Lleva sombra?**: los 4.562 gráficos de personaje y los 497 nombres de evento del juego, 757.260 preguntas: **la misma
    respuesta**.
  - **¿La comparación ve los errores?** Se rompieron los atajos a propósito, 79 veces (casi siempre sacando una condición): las
    que pueden cambiar algo se notaron todas; las que no se notaron son dobles (otra condición ya las cubre).
  - **En el motor de verdad**, recorriendo 69 lugares y recalculando con el original lo que hizo cada atajo: 56.912 eventos,
    82.224 dibujos y 22.545 sombras, **0 diferencias**. (La primera pasada mostró una: en un cuadro de más de 0,1 s, al entrar a
    un mapa, la hora avanza adentro del cuadro y los eventos quietos veían una más vieja. En esos cuadros ahora van todos por
    el original.)
- **Medición** (dentro del motor, Chromium, alternando cada 60 cuadros en el mismo lugar; `Scene_Map#update` por cuadro; el
  «antes» ya tiene los cuatro atajos de E19):

| | Antes | Ahora | Objetos por cuadro |
|---|---|---|---|
| Ciudad Verde, quieto (71 eventos) | 6,58 ms | **4,19 ms** | 2.402 → 964 |
| Ciudad Verde, caminando | 7,73 ms | **5,25 ms** | 2.741 → 1.192 |
| Ciudad Celeste (112) | 8,60 ms | **5,80 ms** | 3.335 → 1.513 |
| Túnel Roca, 1.er piso (143) | 12,33 ms | **6,56 ms** | 4.743 → 1.629 |
| Ruta 1 (25) | 4,36 ms | **3,38 ms** | 1.420 → 762 |

- **Resultado**: **conservado**, por defecto `eventos=1`.

### E27 · Lienzo del tamaño del juego (`lienzo`)
- **Qué se vio**: RetroArch pide un lienzo del tamaño de **toda la pantalla** y en el medio agranda la imagen del juego. En el
  iPhone son 1284 × 2247 = 2,9 millones de puntos por cuadro (3,6 con el teléfono acostado), con los bordes negros incluidos,
  para un juego de 512 × 384 (0,2). Y no es dibujarlos una vez: con el motor en otro hilo, el navegador copia el lienzo entero
  una o dos veces por cuadro hasta que llega a la pantalla.
- **Cambio**: `web/src/canvas-fit.js`. A RetroArch se le contesta que su lienzo mide lo que mide el juego (lo dice el motor en
  el log: `SET_GEOMETRY: 512x384`), y de agrandarlo se ocupa el navegador al componer la pantalla —algo que hace en cada cuadro
  de todos modos— con `image-rendering: pixelated`: cada punto repetido, sin suavizar, que es lo mismo que hacía RetroArch. El
  lienzo va justo donde quedaba la imagen, con la misma cuenta y el mismo redondeo de RetroArch (`placeOf`), en puntos de la
  pantalla. Lo negro de los costados ahora es la página (`#stage`), que cancela los toques igual que antes. Si la imagen se ve
  más chica que el juego (una ventana chica de la compu), o si el juego no lleva la proporción de sus puntos, queda como antes.
- **Misma imagen, comprobado**: la misma escena con un lienzo y con el otro, en Chromium con la densidad de pantalla de verdad,
  comparando **toda la pantalla punto por punto**: 20 tamaños (iPhone y Android parados y acostados, compu con escala de 100,
  110, 125, 150 y 200 %, ventanas chicas), también girando el teléfono y como contesta Safari (sin
  `devicePixelContentBoxSize`). Con una escena del juego y con una pantalla de ruido, donde cada punto es distinto de sus
  vecinos: **0 distintos**. Lo único que cambia son los puntos que caen **justo en el borde** entre dos del juego (hasta el 1 %
  en un teléfono o una compu y el 3 % en una ventana chica), donde los dos valen igual y cada placa de video redondea para
  donde quiere.
- En WebKit (Safari, y todo navegador del iPhone) el agrandado sin suavizar del lienzo sale del mismo lugar para un lienzo común
  y para uno manejado por otro hilo (`RenderLayerBacking::updateContentsScalingFilters` → filtro «nearest» de Core Animation).
- La prueba automática (`smoke.mjs`) compara los dos lienzos en Chromium y en WebKit con el juego de prueba. ¿Se da cuenta? Con
  el lienzo suavizado a propósito, o corrido un punto, avisa.
- **Medición** (Chromium de la sesión con una pantalla de 1284 × 2247; no hay placa de video, así que lo que haría la placa se
  ve como trabajo del procesador; dos vueltas alternadas). En el iPhone lo que baja es lo que se copia: de ≈23 MB a ≈1,6 MB
  por cuadro, si WebKit hace las dos copias:

| | Lienzo de toda la pantalla | Del tamaño del juego |
|---|---|---|
| Ciudad Verde, quieto: procesador por cuadro | 75 ms | **27 ms** |
| Ciudad Verde, quieto: FPS | 15 | **34** |
| Ciudad Verde, caminando: procesador por cuadro | 65 ms | **35 ms** |
| Ciudad Verde, caminando: FPS | 17 | **30** |

- **Resultado**: **conservado**, por defecto `lienzo=1`.

### E28 · El motor ya no frena a preguntar por el mando
- **Qué se vio**: al leer los controles, RetroArch le pregunta a la página cómo están los mandos, en cada cuadro y **esperando la
  respuesta**: el hilo del juego quedaba parado hasta que el hilo de la página se despertara y contestara. Desde que del mando se
  ocupa la página (`gamepad.js`), la respuesta era siempre «no hay ninguno».
- **Cambio**: al motor se le dice que el navegador no maneja mandos (`navigator.getGamepads` vacío; la página se guarda el
  verdadero). Es un caso que RetroArch contempla: no registra el mando y no vuelve a preguntar.
- **Medición** (avisos del motor al hilo de la página, por segundo, en Ciudad Verde): uno por cuadro → **0**. La prueba del mando
  (cruceta, palanca, cambiar botones, desconectarlo apretado, menú, chat) sigue bien.
- **Resultado**: **conservado**, sin interruptor.

### E29 · Cuadros repetidos: no se vuelven a dibujar (`dibujo`)
- **Para qué**: la opción «FPS (web)» deja elegir 30 o 40. RetroArch da una vuelta por cada refresco de la pantalla y, cuando al
  juego todavía no le toca un cuadro nuevo, vuelve a dibujar el mismo en la página; el navegador arma otra vez toda la pantalla
  para mostrar exactamente lo mismo. Pasa también con el juego a 60 en una pantalla de 90, 120 o 144.
- **Cambio** (`gl-thrift.js`): si desde el último cuadro que se mandó no se dibujó ni se cargó nada, y RetroArch lo pide igual (la
  misma lámina, el mismo lugar, el mismo tamaño), no se manda ni el borrado ni el dibujo. La página sigue mostrando el que tiene.
  Si cambia el tamaño del lienzo (al girar el teléfono), el próximo se dibuja siempre.
- **Comprobación**: 85 fotos seguidas de Ciudad Verde a 30, quieto y girando la pantalla cinco veces: ninguna en negro.
- **Medición** (máquina de la sesión, juego de prueba, límite en 30, pantalla de 60 Hz): proceso gráfico 32 % → 26 % de un
  procesador; el del juego, 21 % → 17 %.
- **Resultado**: **conservado**, con el mismo interruptor que el filtro (`dibujo`).

## Ronda 7 · Menús y mensajes sin tirones

Pedido del usuario (26-dic-2026): «Se laguea al entrar en las opciones del juego». En su log del iPhone, **cada movimiento del cursor**
en «Opciones» era un tirón de 140 a 330 ms, casi todo dibujando («motor 114–284 ms»), y abrir el menú, uno de 179 ms.

### E30 · Textos: renglones, moldes y listas una vez por movimiento (`textos`, sección 16 l)
- **Qué se vio** (contando las órdenes WebGL de cada cuadro): un movimiento del cursor eran 10.000–14.000 órdenes y 420–590 textos
  subidos a la placa. Cada texto con sombra son 4 escrituras del motor, y cada una es subir un dibujo y mezclarlo (unas 25 órdenes);
  la lista entera se dibujaba 2 o 3 veces por movimiento (al correrse, al cambiar el elegido y al cambiar un valor); y la
  descripción de abajo se escribía letra por letra, 4 veces cada una.
- **Cambio**: las letras seguidas con el mismo aspecto se escriben juntas, si cada una mide justo lo que avanza (caen en los mismos
  píxeles); un texto que se vuelve a dibujar se guarda ya hecho, con su sombra, en una hoja («molde») y después es una sola copia; y
  varios pedidos de dibujar la misma lista en un movimiento son uno solo. Todo cuelga de las funciones del juego que escriben, con
  su huella: si alguna no es la revisada, queda el original. Si algo falla mientras se juega, también vuelve el original.
- **Mismo dibujo, comprobado adentro del juego** (cada texto con el método viejo y con el nuevo, píxel por píxel, con dos letras
  distintas): 424 comparaciones entre textos sueltos, posicionados, «Opciones» y mensajes. La diferencia más grande es de 2 sobre
  255 en algún borde (redondeo al mezclar).

### E31 · Recuadros: una vez por cuadro y de una copia por lado (`textos`, sección 16 m)
- **Qué se vio**: el borde y el fondo de cada recuadro se arman repitiendo un pedacito de 16×16 (uno grande, más de 400 copias), y se
  rearman enteros cada vez que cambia el ancho, el alto, la imagen o si está activo: 38 veces al abrir «Opciones», 11 por mensaje.
- **Cambio**: el pedacito repetido se guarda en una lámina, y cada lado sale de una copia; y se rearma una sola vez, justo antes de que
  el cuadro se dibuje. Comprobado con 128 fotos de la pantalla (seis marcos inventados de distintos tamaños, transparencias,
  cuadros que se agrandan): misma imagen, con diferencias de hasta 2 sobre 255.
- **Medición** (órdenes del cuadro más pesado, con Añil real):

| | antes | ahora |
|---|---|---|
| «Opciones»: mover el cursor | 10.085–14.144 | 582–1.079 |
| «Opciones»: cambiar un valor | 3.971 | 404 |
| «Opciones»: abrir (la primera vez) · cerrar | 14.425 · 1.737 | 6.407 · 390 |
| Guardar: abrir · cada cuadro después | 18.027 · 4.359 | 8.091 · 1.318 |
| Mochila: abrir | 10.602 | 7.278 |
| Equipo: abrir | 9.211 | 6.901 |
| Combate: el cuadro más pesado de un turno | 11.543 | 3.551 |

- **Resultado**: **conservados** los dos, por defecto `textos=1`. Falta el log del iPhone (en Safari una orden cuesta unos 20 µs).

### E32 · Elegir un gorro o una ropa (`online-outfit.rb`, sin interruptor)
- **Qué se vio**: en el mismo log, abrir «Mi personaje» era un tirón de 150 ms, y elegir algo, de 333 a 349 ms, con 236 mil objetos de
  Ruby creados en un solo cuadro. La hoja vestida se armaba punto por punto con colores de 32 bits, que en el motor web no entran en un
  número chico: cada uno era un objeto. Y la hoja de caminar, la de correr y la vista previa se armaban en el mismo cuadro.
- **Cambio**: los colores van numerados; se copian renglones y tramos enteros en vez de puntos; el gorro se adapta a la cabeza con las
  letras de su dibujo; la vista previa usa la hoja ya armada, y lo que no hace falta en el momento queda para los cuadros siguientes.
- **Mismo dibujo**: 2.581 comparaciones (15 hojas, los 31 gorros, 14 colores de gorro y las vistas previas), iguales byte por byte.
- **Medición** (motor web en Chromium): una hoja, 45 → 14 ms y 37 mil → 6 mil objetos; el cuadro más pesado al elegir, 163 → 53 ms.

## Decisiones tomadas solo (modo autónomo)

- Prefijo «lab» con carpeta `lab/` en OPFS (y no `lab-…` en la raíz): así el laboratorio ocupa una sola entrada en
  la raíz del OPFS compartido y nunca puede pisar ni borrar algo del original.
- `lab-base` = preparación sin optimizaciones (no el commit `4e021c2`), porque el «antes» de cada medición tiene que
  correr con las mismas rutas y el mismo log que el «después».

- La prueba automática «pantalla de carga» falla a veces (0 cambios vistos) **también con todo apagado**
  (`SMOKE_LAB=gc:full,img:0,pre:0`: 0, 10 y 8 cambios en 3 corridas): es de la prueba, no de las optimizaciones.
  **Causa encontrada (versión 1.0)**: pasaba cuando el montaje de OPFS se trababa y la prueba recargaba la página
  (⚠️ «el vigía avisó y al recargar arrancó»): el observador de la pantalla de carga quedaba en la página de antes.
  Arreglado en `smoke.mjs` (se vuelve a instalar después de recargar).
- Localmente no se puede correr WebKit (el navegador de Playwright no está instalado y no se puede bajar) ni el motor
  sin hilos (no se compiló, para ahorrar tiempo): esos casos los corre el CI cuando Actions esté activo.

- `gc=rapida` y no `no` (medían parecido): la opción más segura para la memoria del iPhone.
- `nucleo=rapido` apagado por defecto aunque midió mejor: pierde la protección ante errores internos de Ruby; lo tiene
  que probar el usuario en el iPhone antes de pasarlo a valor por defecto.
- Ronda 2: los archivos de Añil se usaron solo en la carpeta temporal de la sesión (nunca en el repositorio, la
  página ni los commits) y se borraron al terminar. Los Pokémon de combate (`Front`/`Back`) se reemplazaron por una
  sola tira de relleno: no se midieron combates con Añil real.
- `tiles=1` por defecto y no `2`: en ida y vuelta da lo mismo, y cada tileset guardado ocupa hasta ~25 MB de la GPU
  del iPhone.
- La medición de los fundidos (E9) y el conteo de limpiezas en la línea de FPS (E14) quedan siempre activos, sin
  interruptor: solo miden (no cambian nada del juego) y hacen falta para comparar en el iPhone.
- La prueba automática ahora también revisa `tiles` con el TilemapRenderer oficial de Essentials (línea «Tiles
  guardados: OK …»): un tileset y un autotile reutilizados dejan exactamente el mismo estado que antes de sacarlos.
- Ronda 3: el CI baja también el `RPG_Cache` oficial de Essentials v21.1 (con su sha256) para el .zip privado de la
  prueba, como el TilemapRenderer. Nada de eso se publica.
- Ronda 3: la oscuridad se verificó con el plugin real de Añil solo en copias privadas dentro de la sesión (nunca en
  el repositorio); la prueba automática usa un sprite de oscuridad propio. La versión rápida se activa por la huella
  del código de Añil, o comparando en la primera llamada: así, si Añil cambia el plugin, queda el original.
- Ronda 4: `eventos` y `aleatorio` solo se activan con la huella exacta del código de Añil (de cada método y de los
  que usan). La prueba automática no puede probarlos (no se puede subir el código de Añil ni de sus plugins, y las
  versiones públicas de esos plugins no son iguales a las de Añil); se verificaron con Añil real en la sesión. En el
  juego de prueba no se instalan y la prueba automática comprueba que nada se rompe.
- Ronda 4: el atajo de sombras y el de personajes ocultos solo actúan en clases cuyo `screen_z`, `screen_y`, etc.
  son los de `Game_Character` (eventos y salvajes visibles); el jugador y el Pokémon que te sigue siempre pasan por
  el original. Diferencia aceptada: si un evento oculto tuviera un tile fuera de rango, el original daría error al
  calcular la z de la sombra oculta y el atajo no (no pasa en los mapas de Añil).
- Ronda 4: con `aleatorio=0` igual se mide `random_move` (una capa que solo toma el tiempo), para poder comparar.
- Ronda 5: `especies` es un cambio del juego pedido por el usuario y no una optimización: queda en su propio
  interruptor (por defecto encendido, como pidió) y se documenta aparte. No cambia el formato de la partida.
- Ronda 5: `pokedex`, `rutas` y `mochila` solo se activan con la huella exacta del código de Añil; se verificaron con
  Añil real en la sesión (listas con la misma huella, paneles y lista de la mochila iguales píxel a píxel). En el
  juego de prueba no se instalan.
- Ronda 5: `rutas` solo recuerda nombres relativos bajo `Graphics/` y `Audio/` y se olvida ante cualquier escritura
  (diferencia aceptada: si un plugin pidiera una imagen mientras la está escribiendo, entre abrir el archivo y
  escribir el primer byte, se recordaría «no existe» hasta la próxima escritura; no pasa en Añil).
- Versión 1.0 (estable, pedido del usuario): el cartel «LAB» y el botón «Log» de la barra de arriba (que pedía la
  preparación del laboratorio) pasan a estar adentro del menú «Emulador» (el log) o solo en el Inicio (el cartel):
  el usuario quiere la pantalla limpia mientras juega. Los interruptores siguen igual, con sus valores por defecto.
- Ronda 5: el arreglo del sonido no lleva interruptor (es un arreglo, no cambia el sonido) y anota en el log cada
  vez que el navegador suspende el sonido y cada vez que se reanuda.

## Recomendaciones (no aplicadas)

- **Ronda 5**: el usuario prefiere no llevar nada al original todavía. Cuando quiera: el arreglo del **sonido al
  volver de otra app** (`web/src/audio-resume.js`), **`pokedex=1`**, **`rutas=1`** y **`mochila=1`** (secciones 16 h,
  j y k); `especies` solo si lo quiere también en el original (cambia el juego).
- **Llevar al original** (en este orden, después de compararlos en el iPhone): 0) **`aleatorio=1`** (sección 16 g:
  los tirones de 1-2 s al aparecer salvajes y al entrar a combates con el randomizer) y **`eventos=1`** (16 f:
  Celeste y el Túnel Roca, −14/16 % de Ruby en el mapa), 1) guardar el tileset y los autotiles
  del mapa anterior (sección 16 d de la precarga, `tiles=1`: la mejora más grande con Añil real; **con el arreglo de
  la ronda 3**, sin él empeora las puertas de mapas con rocas o árboles como eventos), 2) los círculos de luz rápidos
  de la oscuridad (16 e, `oscuro=1`: el Túnel Roca, ~2 veces más rápido), 3) caché de
  imágenes (16 b, `img=4`), 4) GC rápido en RPG::Cache.clear (16 a, `gc=rapida`), 5) precalentar efectos (16 c,
  `pre=1`), 6) el log que descuenta los fundidos y cuenta las limpiezas (secciones 3 y 14). Todo es de la precarga
  (no hace falta recompilar). Conviene llevarlos con su interruptor, para poder apagarlos. El motor «rápido» ya no
  (con Añil real no mejoró).
- **Idea no probada**: si en el iPhone la línea de FPS muestra «completas» en ventanas sin puertas (pausas mientras
  se camina), en `RPG::Cache.clear` se podría hacer la limpieza completa solo cuando Ruby está cerca de necesitarla
  (`GC.stat`: objetos viejos contra su límite), para que caiga en la pantalla negra de la puerta. Acá no se pudo
  medir: en las corridas con `gc=rapida` no hubo ninguna completa fuera de las puertas.
- **Ajustes del GC de Ruby** (`RUBY_GC_HEAP_INIT_SLOTS`, `RUBY_GC_HEAP_OLDOBJECT_LIMIT_FACTOR`…): mkxp-z solo le pasa
  `HOME` al Ruby del sandbox; habría que agregar variables con un parche del core. Podría espaciar las limpiezas
  completas naturales a cambio de más memoria; no se probó (riesgo de memoria en el iPhone y una compilación más).
- **Versiones**: no se cambió ninguna. El `wasm-opt` 108 de Ubuntu 24.04 rompe la compilación del sandbox (sin
  asyncify); si el CI llegara a correr en 24.04, instalar un binaryen más nuevo (no cambia versiones fijadas).
