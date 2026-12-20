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

## Experimentos

(Se completa a medida que se mide. Formato: **Hipótesis** · **Cambio** · **Interruptor** · **Medición
antes/después** (dentro del motor; banco del juego de prueba en el CI y líneas del log en el iPhone) ·
**Resultado**: conservado / descartado, y por qué.)

## Decisiones tomadas solo (modo autónomo)

- Prefijo «lab» con carpeta `lab/` en OPFS (y no `lab-…` en la raíz): así el laboratorio ocupa una sola entrada en
  la raíz del OPFS compartido y nunca puede pisar ni borrar algo del original.
- `lab-base` = preparación sin optimizaciones (no el commit `4e021c2`), porque el «antes» de cada medición tiene que
  correr con las mismas rutas y el mismo log que el «después».

## Recomendaciones (no aplicadas)

(Versiones nuevas u otros cambios que no se pueden hacer acá.)
