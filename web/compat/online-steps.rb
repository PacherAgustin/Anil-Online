# ---------------------------------------------------------------------------------------------
# AÑIL ONLINE — efectos al caminar (pedido de los jugadores: «épicos», «ganables solo cuando derrotamos a un entrenador, a cada uno
# de los jugadores le tiene que salir uno distinto, no se pueden repetir»). Los dibujos están en art-steps.txt.
#
# Cada efecto: nombre, el dibujo que lo muestra en la página, y sus partes. Una parte va soltando dibujos a medida que se camina:
#   art: los dibujos · play: cómo se usan (:any: uno cualquiera · :life: repartidos en lo que dura · número: esos por segundo)
#   every: cada cuántos píxeles caminados (un paso son 32) · n: cuántos juntos · life: s que dura
#   x:, y:, h: de dónde sale: al costado, en profundidad y a qué altura · vx:, up:, back: velocidad al costado, para arriba y
#   para atrás · g: gravedad · bounce: rebota · sway: se hamaca · spin: gira (grados por segundo) ·
#   tilt: inclinado de cualquier manera
#   zoom: [al salir, al irse] · tall: estirado para arriba · fade: s que tarda en irse · glow: suma luz · edge: contorno blanco
#   on: :floor (en el piso) o :front (delante de todos) · body: pegado al personaje · land: qué partes (por su número) salen donde
#   termina · ring: tantos para todos lados, a speed: por segundo
# Un número suelto en x:, y:, vx: es «hasta tanto para cada lado»; un rango, entre esos dos.
# Y hay partes que acompañan al personaje: around: n dibujos dan vueltas (r: radio, turn: s por vuelta) · wings: alas ·
# ghost: siluetas de colores que quedan atrás · pool: luz en el piso.
#
# Mensajes entre jugadores:   F <el que usa, o nada> <los que tiene>…   ·   F ! <combate>: ganamos juntos y me salió uno
# Con la página:   "L\tF" pide la lista; "L\tF\t<efecto, o ->" se pone ese   ·   "»k <cuántos hay (0: sin partida abierta)> <mi nombre>
#   <el que uso> <efecto> <nombre> <dibujo> …"
# ---------------------------------------------------------------------------------------------
module AnilOnline
  module Steps
    EMBERS = { every: 12, art: %w[brasa brasa2], play: :any, life: 0.4..0.8, x: 10, h: 4..16, vx: 14, up: 30..70, glow: true }.freeze
    STARS = { every: 14, art: %w[chispa1 chispa2], play: 9, life: 0.4..0.7, x: 16, h: 4..40, up: 10, glow: true }.freeze
    ROCKS = { every: 32, n: 3, art: %w[roca1 roca2], play: :any, life: 0.6, x: 8, vx: 60, up: 90..150, g: 460, spin: 300 }.freeze

    LIST = {
      "llamas" => ["Llamas", "llama1", { pool: "e86010" },
                   { every: 15, art: %w[llama1 llama2 llama3], play: 10, life: 0.8, x: 6, zoom: [1.6, 0.6], up: 8 }, EMBERS],
      "azul" => ["Anillo de fuego azul", "azul1", { pool: "2050e0" }, { around: 4, r: 25, h: 6, turn: 1.4, art: %w[azul1 azul2 azul3], play: 10 },
                 { every: 14, art: %w[azul1 azul2 azul3], play: :any, life: 0.45, x: 6, zoom: [0.7, 0.2], up: 20, glow: true }],
      "fatuo" => ["Fuegos fatuos", "morada1", { pool: "7020b0" }, { around: 3, r: 27, h: 26, turn: 2.4, art: %w[morada1 morada2 morada3], play: 9, bob: 7 },
                  { every: 12, art: %w[negra1 negra2 negra1], play: :life, life: 0.7, x: 9, h: 2, up: 16, fade: 0.4 }],
      "rayos" => ["Rayos", "rayo1", { every: 44, art: %w[rayo1 rayo2], play: :any, life: 0.22, x: 12, y: 4, fade: 0.05, land: 1 },
                  { art: %w[golpe], life: 0.18, zoom: [0.8, 1.3], glow: true, on: :front, land: 2 },
                  { n: 4, art: %w[chispa1 chispa2], play: :any, life: 0.35, vx: 70, up: 40..90, g: 260, glow: true }, STARS],
      "electricidad" => ["Electricidad", "arco1", { pool: "b0a010" },
                         { every: 4, art: %w[arco1 arco2], play: :any, life: 0.08..0.16, x: 16, h: 6..44, tilt: true, zoom: [1.3, 1.3], body: true, on: :front, fade: 0.03 },
                         { every: 16, art: %w[chispa1 chispa2], play: 14, life: 0.35, x: 6, vx: 50, up: 60, g: 240, glow: true }],
      "hielo" => ["Cristales de hielo", "hielo3", { every: 30, art: %w[placa], life: 1.2, y: -7..-5, zoom: [0.6, 1.1], fade: 0.5, on: :floor },
                  { every: 26, art: %w[hielo1 hielo2 hielo3 hielo3 hielo3], play: :life, life: 0.95, x: 7, fade: 0.05, land: 2 },
                  { n: 5, art: %w[copo1 copo3 hielo1], play: :any, life: 0.4, x: 6, h: 6, vx: 60, up: 30..90, g: 300 }],
      "nevada" => ["Nubecita de nieve", "copo2", { art: %w[nube3], cloud: 72 },
                   { every: 9, art: %w[copo1 copo2 copo3], play: :any, life: 1.1, x: 20, h: 58..64, up: -62, sway: 4, body: true, land: 2 },
                   { art: %w[copo3], life: 0.5, zoom: [1, 0.4], on: :floor }],
      "ondas" => ["Ondas de agua", "onda2", { every: 13, art: %w[onda1 onda2], play: :life, life: 0.6, zoom: [0.6, 1.9], y: -3, on: :floor },
                  { every: 11, art: %w[gota], life: 0.55, x: 5, vx: 38, up: 80..130, g: 420, zoom: [0.8, 0.5] }],
      "geiser" => ["Géiser", "geiser3", { every: 36, art: %w[geiser1 geiser2 geiser3 geiser3 geiser3 geiser2 geiser1], play: :life, life: 0.8, zoom: [1.25, 1.25], fade: 0.1, land: 1 },
                   { art: %w[onda1 onda2], play: :life, life: 0.4, zoom: [0.8, 1.6], on: :floor },
                   { every: 14, n: 2, art: %w[gota], life: 0.6, h: 18, vx: 55, up: 60..120, g: 420, zoom: [0.8, 0.5] }],
      "burbujas" => ["Burbujas", "burbuja1", { every: 12, art: %w[burbuja1 burbuja2], play: :any, life: 0.7..1.4, x: 12, h: 0..14, up: 18..38, sway: 5, zoom: [0.6, 1.2], fade: 0.01, land: 1 },
                     { art: %w[pop], life: 0.14, zoom: [0.8, 1.4] }],
      "hojas" => ["Hojas al viento", "hoja1", { every: 9, art: %w[hoja1 hoja2 otono1 otono2], play: :any, life: 1.0, x: 14, h: 6..34, vx: 30, back: 40, up: 34, g: 70, sway: 6, spin: 260 },
                  { every: 60, art: %w[viento1 viento2], play: 10, life: 0.5, h: 10, body: true, zoom: [0.8, 1.2] }],
      "flores" => ["Flores", "flor3", { every: 17, art: %w[flor1 flor2 flor3 flor3 flor3 flor3], play: :life, life: 1.7, x: 11, y: 5, fade: 0.4 },
                   { every: 21, art: %w[flor1 flor2 flor4 flor4 flor4], play: :life, life: 1.3, x: 13, y: 5, fade: 0.4 },
                   { every: 22, art: %w[petalo], life: 1.0, x: 14, h: 26..40, up: -26, sway: 8, spin: 160 }],
      "mariposas" => ["Mariposas", "mariposa1", { every: 34, art: %w[mariposa1 mariposa2], play: 9, life: 1.7, x: 10, h: 10..24, vx: 26, up: 20, sway: 9, fade: 0.4 },
                      { every: 46, art: %w[mariposaa1 mariposaa2], play: 9, life: 1.7, x: 10, h: 10..24, vx: 26, up: 26, sway: 9, fade: 0.4 },
                      { every: 16, art: %w[luz1], life: 0.6, x: 14, h: 4..30, glow: true }],
      "terremoto" => ["Terremoto", "roca1", { every: 32, art: %w[grieta1 grieta2 grieta2 grieta2], play: :life, life: 1.2, fade: 0.5, y: -5..-3, on: :floor }, ROCKS,
                      { every: 16, art: %w[arena1 arena2], play: :life, life: 0.4, x: 12, up: 14, zoom: [0.6, 1.1] }],
      "arena" => ["Tormenta de arena", "arena3", { every: 10, art: %w[arena1 arena2 arena3], play: :life, life: 0.65, x: 12, back: 40, up: 10, zoom: [0.7, 1.3], fade: 0.35 },
                  { every: 9, art: %w[grano], life: 0.5, x: 18, h: 4..36, back: 120, up: 10 }],
      "humo" => ["Humo ninja", "nube3", { every: 13, art: %w[nube1 nube2 nube3 nube2], play: :life, life: 0.6, x: 9, up: 16, zoom: [0.8, 1.2], fade: 0.25 },
                 { every: 40, art: %w[shuriken], life: 0.7, h: 20, back: 150, spin: 1400 }],
      "toxico" => ["Charco tóxico", "charco", { every: 26, art: %w[charco], life: 1.5, y: -6..-3, zoom: [0.7, 1.1], fade: 0.5, on: :floor },
                   { every: 12, art: %w[burbujat1 burbujat2], play: :any, life: 0.5..1.0, x: 12, up: 16..30, sway: 3, zoom: [0.4, 1], fade: 0.01, land: 2 },
                   { art: %w[popt], life: 0.14, zoom: [0.8, 1.3] }],
      "sombra" => ["Paso de sombra", "negra3", { ghost: %w[281040], every: 16, life: 0.6, alpha: 210 },
                   { every: 11, art: %w[negra1 negra2 negra3 negra2], play: :life, life: 0.65, x: 9, up: 10, fade: 0.3 }],
      "murcielagos" => ["Murciélagos", "murci1", { every: 30, art: %w[murci1 murci2], play: 9, life: 1.4, x: 8, h: 14..30, vx: 45, up: 34, sway: 8, fade: 0.4 },
                        { every: 14, art: %w[negra1 negra2], play: :life, life: 0.5, x: 8, up: 8, fade: 0.3 }],
      "angel" => ["Alas de ángel", "ala2", { wings: [["ala1", 4], ["ala2", 20]], play: 5 },
                  { every: 24, art: %w[pluma1 pluma2], play: 3, life: 1.3, x: 16, h: 22..36, up: -22, sway: 9, fade: 0.5 }, STARS],
      "dragon" => ["Alas de dragón", "dragon2", { wings: [["dragon1", 4], ["dragon2", 20]], play: 4 }, EMBERS,
                   { every: 22, art: %w[llama1 llama2 llama3], play: 10, life: 0.5, x: 6, zoom: [0.8, 0.4], up: 10 }],
      "tornado" => ["Tornado", "viento1", { tower: %w[viento1 viento2], play: 12, layers: [[0, 0.7], [13, 0.95], [27, 1.25], [42, 1.6]] },
                    { every: 9, art: %w[grano hoja2 roca2], play: :any, life: 0.7, x: 16, h: 4..40, vx: 50, up: 40, back: 30, spin: 400 }],
      "psiquico" => ["Ondas psíquicas", "anillo2", { every: 22, art: %w[anillo1 anillo2 anillo3], play: :life, life: 0.6, y: -4, zoom: [0.8, 1.2], on: :floor },
                     { pool: "b03090" }, { ghost: %w[f060d0], every: 26, life: 0.35, alpha: 110 }],
      "runas" => ["Runas antiguas", "runa1", { pool: "3080a0" }, { every: 20, art: %w[runa1 runa2 runa3 runa4], play: :any, life: 1.3, x: 15, y: 4, up: 26, sway: 2, zoom: [0.8, 1.1], fade: 0.5 },
                  { around: 2, r: 26, h: 24, turn: 3.0, art: %w[runa4 runa1], play: 1, bob: 4 }],
      "luciernagas" => ["Luciérnagas", "luz2", { pool: "708018" }, { every: 10, art: %w[luz1 luz2], play: 5, life: 1.2..2.0, x: 26, h: 4..46, vx: 10, up: 8, sway: 6, glow: true, fade: 0.6 }],
      "gemas" => ["Gemas rosas", "gema3", { every: 26, art: %w[gema1 gema2 gema3 gema3 gema3], play: :life, life: 1.1, x: 8, fade: 0.05, land: 1 },
                  { n: 5, art: %w[gema1 chispa2], play: :any, life: 0.45, x: 6, h: 6, vx: 60, up: 40..100, g: 300, zoom: [0.8, 0.4] }, STARS],
      "cristal" => ["Cristal viviente", "gemac3", { around: 5, r: 26, h: 12, turn: 2.2, art: %w[gemac1], bob: 5 }, { pool: "1890a0" },
                    { every: 34, art: %w[gemac1 gemac2 gemac3 gemac3 gemac2 gemac1], play: :life, life: 1.2, x: 9 }],
      "meteoros" => ["Lluvia de meteoros", "meteoro", { every: 42, art: %w[meteoro], life: 0.42, x: 40..64, h: 118, back: 0, dx: -125, up: -280, fade: 0.01, land: [1, 2, 3] },
                     { art: %w[golpe], life: 0.22, zoom: [0.8, 1.6], glow: true }, ROCKS.merge(every: nil),
                     { art: %w[grieta1], life: 1.0, fade: 0.5, on: :floor }],
      "estrellas" => ["Polvo de estrellas", "estrella", { every: 9, art: %w[estrella estrella2 chispa1 chispa2], play: :any, life: 0.9, x: 12, h: 2..26, vx: 22, up: 50, g: 90, spin: 200, zoom: [1, 0.3] },
                      { pool: "a08010" }],
      "luna" => ["Noche estrellada", "luna", { pool: "182878" }, { around: 1, r: 26, h: 38, turn: 4.0, art: %w[luna], bob: 4 }, { around: 3, r: 28, h: 22, turn: 4.0, art: %w[estrella2 chispa1 chispa2], play: 2, bob: 6 }, STARS],
      "engranajes" => ["Engranajes", "engranaje", { around: 3, r: 27, h: 18, turn: 2.6, art: %w[engranaje], spin: 200 },
                       { every: 14, art: %w[chispa1 chispa2], play: 12, life: 0.35, x: 6, vx: 60, up: 60, g: 260, glow: true }],
      "espadas" => ["Danza de espadas", "espada", { around: 4, r: 27, h: 10, turn: 1.5, art: %w[espada], bob: 4 }, STARS],
      "corazones" => ["Corazones", "corazon", { every: 14, art: %w[corazon corazon2 corazon2], play: :any, life: 1.0, x: 13, h: 4..20, up: 34, sway: 4, zoom: [0.5, 1.1], fade: 0.35 }, { pool: "c03060" }],
      "musica" => ["Notas musicales", "nota2", { every: 17, art: %w[nota1 nota2 nota3], play: :any, life: 1.1, x: 14, h: 10..26, up: 28, sway: 7, edge: true, fade: 0.35 }],
      "arcoiris" => ["Arcoíris", "iris1", { every: 14, art: %w[iris1 iris2], play: :way, life: 0.8, h: 8, fade: 0.4 }, { every: 14, art: %w[estrella2 chispa1], play: :any, life: 0.6, x: 12, h: 4..34, spin: 200 }],
      "eco" => ["Eco de colores", "conf3", { ghost: %w[f04040 f0a030 e8e040 40c860 4090f0 a050f0], every: 15, life: 0.8, alpha: 230 }],
      "aura" => ["Aura dorada", "vapor1", { pool: "e0a010" }, { every: 3, art: %w[vapor1 vapor2], play: 12, life: 0.35, x: 17, h: 0..26, up: 70, body: true, tall: 1.5, glow: true }, STARS],
      "oscura" => ["Aura oscura", "vaporo1", { pool: "501088" }, { every: 3, art: %w[vaporo1 vaporo2], play: 12, life: 0.4, x: 17, h: 0..26, up: 60, body: true, tall: 1.5 },
                   { every: 20, art: %w[negra1 negra2], play: :life, life: 0.6, x: 10, up: 14, fade: 0.3 }],
      "confeti" => ["Confeti", "conf1", { every: 12, n: 2, art: %w[conf1 conf2 conf3 conf4 conf5], play: :any, life: 0.95, x: 8, h: 8, vx: 60, up: 110..180, g: 300, spin: 500 }],
      "monedas" => ["Lluvia de monedas", "moneda1", { every: 15, art: %w[moneda1 moneda2 moneda3 moneda2], play: 14, life: 1.0, x: 6, h: 10, vx: 36, up: 110..150, g: 460, bounce: 0.5, fade: 0.2 },
                    { every: 30, art: %w[chispa1 chispa2], play: 10, life: 0.4, x: 14, h: 4..20, glow: true }],
      "planetas" => ["Sistema solar", "saturno", { pool: "302060" }, { around: 1, r: 30, h: 20, turn: 3.4, art: %w[saturno] }, { around: 1, r: 23, h: 30, turn: 2.2, art: %w[tierra] },
                     { around: 1, r: 18, h: 12, turn: 1.5, art: %w[marte] }, STARS],
      "fuegos" => ["Fuegos artificiales", "conf4", { every: 40, art: %w[chispa1 brasa2], play: 20, life: 0.42, x: 16, up: 190, fade: 0.01, glow: true, land: 1 },
                   { ring: 10, speed: 95, art: %w[conf1 conf2 conf3 conf4 conf5 chispa1], play: :any, life: 0.6, g: 90, zoom: [1.6, 0.4] }],
      "telaranas" => ["Telarañas", "telarana", { every: 38, art: %w[telarana], life: 1.7, y: -6..-3, zoom: [0.5, 1.1], fade: 0.5, on: :floor },
                      { every: 34, art: %w[arana], life: 1.2, h: 56, up: -34, x: 18, fade: 0.3 }],
      "pokebolas" => ["Poké Balls", "pokebola", { every: 26, art: %w[pokebola], life: 0.95, x: 4, h: 8, vx: 34, back: 24, up: 130, g: 480, bounce: 0.6, spin: 500, fade: 0.01, land: 1 },
                      { ring: 6, speed: 50, art: %w[estrella2 chispa1], play: :any, life: 0.35, glow: true }],
      "fantasmas" => ["Fantasmitas", "fantasma", { around: 2, r: 28, h: 26, turn: 3.6, art: %w[fantasma], bob: 7, alpha: 210 },
                      { every: 30, art: %w[fantasma], life: 0.9, x: 10, h: 4, up: 40, sway: 7, zoom: [0.4, 0.9], fade: 0.6, alpha: 180 }],
      "error" => ["Error", "glitch1", { every: 11, art: %w[glitch1 glitch2 glitch3], play: 14, life: 0.3, x: 14, h: 0..34, fade: 0.02 },
                  { ghost: %w[a050f0 e8a050 181820], every: 18, life: 0.2, alpha: 160, shift: 9 }],
      "dulces" => ["Dulces", "caramelo", { every: 14, art: %w[caramelo caramelo2 caramelo3], play: :any, life: 0.95, x: 6, h: 8, vx: 44, up: 110..160, g: 420, bounce: 0.45, spin: 320, fade: 0.25 }],
      "portales" => ["Portales", "lazo1", { every: 40, art: %w[lazo1 lazo2], play: 9, life: 1.0, y: -4, zoom: [0.4, 1.3], fade: 0.3, on: :floor },
                     { every: 13, art: %w[luzv luzc], play: :any, life: 0.7, x: 14, up: 46, glow: true }],
      "huellas" => ["Huellas de luz", "pata", { every: 16, art: %w[pata pata2 pata3 pata4], play: :any, life: 1.7, side: 7, y: -5, fade: 0.9, on: :floor }, { pool: "1878a0" }],
      "lava" => ["Lava", "lava2", { every: 30, art: %w[lava1 lava2 lava2 lava2 lava2], play: :life, life: 1.3, y: -5..-3, fade: 0.4, on: :floor },
                 { every: 11, art: %w[brasa2 brasa], play: :any, life: 0.7, x: 9, vx: 26, up: 90..140, g: 320, glow: true }, { pool: "e04008" },
                 { every: 28, art: %w[llama1 llama2 llama3], play: 10, life: 0.6, x: 9, zoom: [0.7, 0.4], up: 8 }],
      "luz" => ["Rayos de luz", "haz", { every: 30, art: %w[haz], life: 0.7, x: 12, y: 3, tall: 24, zoom: [1.1, 0.2], alpha: 130, glow: true, fade: 0.35 }, { every: 12, art: %w[luz1 luz2], play: :any, life: 0.8, x: 16, up: 44, glow: true },
                { pool: "a09040" }]
    }.freeze

    RNG = Random.new # (propio: los dados del juego quedan como estaban)
    SURE = /\A(LIDER|ALTOMANDO|CAMPEON)/ # clases de entrenador que siempre dan uno
    ODDS = 100 # con los demás, la suerte crece con cada uno sin premio: 1 en 100, 2 en 100… (uno cada 12, más o menos)
    STILL = 40 # píxeles: si entre un cuadro y otro se movió más, no caminó, apareció ahí
    LIMIT = 44 # dibujos a la vez, por jugador

    @trails = {} # :me o :player → Trail
    @theirs = nil # el que usa el otro

    class << self
      # --- Lo que ganó cada uno ----------------------------------------------------------------------------------

      # Queda en la partida: «list» los que tengo, «on» el que uso, «misses» cuántos entrenadores vencidos sin premio, «with» con quién
      # juego (su número de entrenador) y «theirs» los que tiene él
      def mine
        h = AnilOnline.saved["steps"]
        return h if h.is_a?(Hash)
        AnilOnline.saved["steps"] = { "list" => [], "on" => nil, "misses" => 0, "with" => 0, "theirs" => [] }
      end

      # Uno que no tenga ninguno de los dos. Cada uno elige primero de su mitad (los pares o los impares): así, aunque ganen a la vez o
      # sin conexión, no les sale el mismo.
      def pick
        free = LIST.keys - mine["list"] - mine["theirs"]
        half = mine["with"] == 0 ? [] : free.select { |id| my_half?(id) }
        list = half.empty? ? free : half
        list[RNG.rand(list.size)] unless list.empty?
      end

      def my_half?(id)
        LIST.keys.index(id).odd? == ($player.id > mine["with"])
      end

      # Le gané a un entrenador. Si peleamos juntos y a uno le sale, le sale también al otro (cada uno el suyo).
      def beat(battle)
        fight = battle.instance_variable_get(:@duo_link)&.id if battle.is_a?(Duo::Shared)
        m = mine
        m["misses"] += 1
        sure = m["list"].empty? || battle.opponent.any? { |t| t.trainer_type.to_s =~ SURE }
        owed = fight && @owed == fight
        @fought = fight
        return unless sure || owed || RNG.rand(ODDS) < m["misses"]
        win(fight)
        AnilOnline.out("o", "F", "!", fight) if fight && !owed
      rescue StandardError => e
        AnilOnline.report("efectos", e)
      end

      def win(fight = nil)
        @paid = fight
        id = pick or return
        m = mine
        m["misses"] = 0
        m["list"] << id
        AnilOnline.log("efectos: gané «#{id}» (tengo #{m["list"].size}, el otro #{m["theirs"].size}, de #{LIST.size})")
        (@prizes ||= []) << [id]
        News.tell("step #{id}")
        tell
      end

      # Con el jugador libre en el mapa: el premio
      def on_map
        return if !@prizes || @prizes.empty?
        list = @prizes
        @prizes = nil
        list.each do |id, other|
          next unless mine["list"].include?(id) # (pudo cargar otra partida)
          name = "\\c[1]#{LIST[id][0]}\\c[0]"
          if other
            AnilOnline.say("#{AnilOnline.friend_name} ya tenía el efecto «#{LIST[other][0]}». El tuyo ahora es: #{name}.")
          else
            AnilOnline.say("\\me[Item get]¡Has ganado un efecto para caminar: #{name}!\\wtnp[40]")
            AnilOnline.say("Los que ganes los tienes en «Emulador», «Mi personaje».") if mine["list"].size == 1
            wear(id) if pbConfirmMessage("¿Quieres ponértelo ahora?")
          end
        end
      end

      # Me lo pongo (nada: ninguno)
      def wear(id)
        return unless id.nil? || mine["list"].include?(id)
        mine["on"] = id
        tell
      end

      # Cómo estoy: al otro y a la página
      def tell
        if AnilOnline.friend && AnilOnline.in_game?
          learn
          AnilOnline.out("o", "F", mine["on"], *mine["list"])
        end
        show_page
      end

      def show_page
        return AnilOnline.out("k", 0) unless AnilOnline.in_game?
        AnilOnline.out("k", LIST.size, $player.name, mine["on"], *mine["list"].filter_map { |id| [id, *LIST[id][0, 2]] if LIST[id] }.flatten)
      end

      # Desde la página: que muestre los que tengo, o ponerse uno
      def asked(a)
        return show_page if a.empty? || !AnilOnline.in_game?
        wear(LIST[a[0]] ? a[0] : nil)
      end

      def receive(a)
        return owed(a[1].to_s) if a[0] == "!"
        on, *@told = a
        @theirs = LIST[on] ? on : nil
        tell if learn
      end

      # Al otro le salió uno en un combate que peleamos juntos
      def owed(fight)
        return if @paid == fight
        @fought == fight ? win(fight) : @owed = fight
      end

      # Lo que tiene el otro queda anotado en mi partida. Los repetidos (los ganamos antes de encontrarnos) se los queda el dueño de
      # esa mitad, y al otro le toca uno distinto. Devuelve si cambió alguno de los míos.
      def learn
        id = (AnilOnline.friend || {})[:id].to_i
        return if !@told || id == 0 || !AnilOnline.in_game?
        m = mine
        m["with"] = id
        m["theirs"] = @told.uniq & LIST.keys
        same = (m["list"] & m["theirs"]).reject { |e| my_half?(e) }
        same.each { |e| swap(e, pick) }
        same.any?
      end

      def swap(id, other)
        m = mine
        AnilOnline.log("efectos: «#{id}» ya lo tenía el otro; el mío ahora es «#{other}»")
        i = m["list"].index(id)
        other ? m["list"][i] = other : m["list"].delete_at(i)
        m["on"] = other if m["on"] == id
        (@prizes ||= []) << [other, id] if other
      end

      def forget
        @theirs = @told = @owed = @fought = nil
        @trails.delete(:player)&.dispose
      end

      # --- En el mapa --------------------------------------------------------------------------------------------

      # Después de dibujar el mapa
      def draw
        h = AnilOnline.saved["steps"] if $PokemonGlobal
        on = h["on"] if h.is_a?(Hash)
        return if !on && !@theirs && @trails.empty?
        now = AnilWeb.wall
        dt = (now - (@drawn_at || now)).clamp(0.0, 0.1)
        @drawn_at = now
        follow(:me, on, dt)
        follow(:player, @theirs, dt)
      rescue StandardError => e
        AnilOnline.report("efectos", e)
        dispose
      end

      def follow(who, id, dt)
        t = @trails[who]
        @trails.delete(who).dispose if t && t.id != id
        return unless LIST[id]
        t = (@trails[who] ||= Trail.new(id, Spriteset_Map.viewport))
        t.update(dt, who == :me ? my_body : AnilOnline.figure_body, $game_map)
      end

      # Los pies, en el piso aunque esté saltando
      def my_body
        s = $scene.is_a?(Scene_Map) && $scene.spritesetGlobal&.playersprite
        return if !s || s.disposed? || !s.visible || !s.bitmap || $game_player.transparent
        ground = $game_player.jumping? ? $game_player.screen_y_ground : s.y
        Trail.body(s, s.x, ground, $game_player.direction, $game_map)
      end

      def dispose
        @trails.each_value(&:dispose)
        @trails.clear
      end

      # --- Dibujos -----------------------------------------------------------------------------------------------

      # Quedaron en blanco (online-redraw.rb)
      def forget_pictures
        [@bitmaps, @lights].compact.each do |h|
          h.each_value(&:dispose)
          h.clear
        end
      end

      # 5: entre -5 y 5 · 3..8: entre 3 y 8 · nada: 0
      def some(v)
        return 0 unless v
        v.is_a?(Range) ? RNG.rand(v) : RNG.rand(-v.abs.to_f..v.abs.to_f)
      end

      def bitmap(name, edge = false)
        @bitmaps ||= {}
        key = edge ? "#{name}|" : name
        b = @bitmaps[key]
        b && !b.disposed? ? b : @bitmaps[key] = Art.bitmap(name, edge ? Color.new(255, 255, 255) : nil)
      end

      # Una luz en el piso: más fuerte en el medio
      def light(color)
        @lights ||= {}
        b = @lights[color]
        return b if b && !b.disposed?
        rgb = color.scan(/../).map(&:hex)
        b = @lights[color] = Bitmap.new(80, 40)
        [[40, 16], [34, 28], [27, 42], [19, 58], [11, 74]].each do |r, force|
          c = Color.new(*rgb, force)
          (-r / 2...r / 2).step(2) do |y|
            half = (Math.sqrt([r * r - 4 * y * y, 0].max) / 2).round * 2
            b.fill_rect(40 - half, 20 + y, 2 * half, 2, c) if half > 0
          end
        end
        b
      end
    end

    # Un dibujo suelto
    class Bit
      def initialize(viewport)
        @s = Sprite.new(viewport)
      end

      # e: la parte · x, y: en el piso, en píxeles del mapa · h: altura · dir: para dónde iba
      def start(e, x, y, h, dir, vx = nil, up = nil)
        @e = e
        @x = x
        @y = y
        @h = h
        back = e[:back] || 0
        @vx = (vx || Steps.some(e[:vx])) + (e[:dx] || 0) + (dir == 4 ? back : dir == 6 ? -back : 0)
        @vy = dir == 8 ? back : dir == 2 ? -back : 0
        @up = up || (e[:up].is_a?(Range) ? Steps.some(e[:up]) : e[:up] || 0)
        @g = e[:g]
        @spin = Steps.some(e[:spin])
        @sway = e[:sway]
        @phase = RNG.rand(0.0..6.28)
        @zoom, zoom = e[:zoom] || [1, 1]
        @grow = zoom - @zoom
        @tall = e[:tall] || 1
        @alpha = e[:alpha] || 255
        # Lo que gira, vuela o está en el piso se dibuja por el medio; lo demás, apoyado
        @middle = e[:spin] || e[:tilt] || e[:h] || e[:on] == :floor || h > 0
        @s.angle = e[:tilt] ? RNG.rand(360) : 0
        @s.mirror = false
        @s.blend_type = e[:glow] ? 1 : 0
        begin_life(e)
        pictures(e, dir)
        self
      end

      def begin_life(e)
        @age = 0.0
        @life = e[:life].is_a?(Range) ? Steps.some(e[:life]) : e[:life]
        @fade = [e[:fade] || 0.2, @life].min
        @play = e[:play]
        @body = e[:body]
        @z = { floor: 1, front: 60 }[e[:on]] || 20
        @s.visible = true
      end

      def pictures(e, dir)
        all = e[:art].map { |n| Steps.bitmap(n, e[:edge]) }
        case @play
        when :any then all = [all[RNG.rand(all.size)]]
        when :way then all = [all[dir == 2 || dir == 8 ? 1 : 0]]
        when Numeric then @from = RNG.rand(all.size)
        end
        @all = all
        show(all[0])
      end

      def show(b)
        return if @s.bitmap.equal?(b)
        @s.bitmap = b
        @s.src_rect.set(0, 0, b.width, b.height)
        @s.ox = b.width / 2
        @s.oy = @middle ? b.height / 2 : b.height
      end

      # Una silueta del personaje, como estaba en ese momento
      def shape(e, body, x, y, color)
        @e = e
        @all = @g = @sway = nil
        @x = x + Steps.some(e[:shift])
        @y = y
        @h = body.lift
        @vx = @vy = @up = @spin = @grow = 0
        @zoom = @tall = 1
        @alpha = e[:alpha]
        begin_life(e)
        @fade = @life
        s = body.sprite
        copy(s.bitmap, s.src_rect)
        @s.bitmap = @copy
        @s.src_rect.set(0, 0, @copy.width, @copy.height)
        @s.ox = s.ox
        @s.oy = s.oy
        @s.angle = 0
        @s.mirror = s.mirror
        @s.blend_type = 0
        @s.color = Color.new(*color.scan(/../).map(&:hex), 210)
        self
      end

      # Devuelve si sigue. bx, by: dónde está el personaje · sx, sy: cuánto se corrió la pantalla
      def update(dt, bx, by, sx, sy)
        @age += dt
        left = @life - @age
        return false if left <= 0
        @up -= @g * dt if @g
        @h += @up * dt
        if @h < 0
          return false unless @e[:bounce] || @up >= 0
          @h = 0
          @up *= -(@e[:bounce] || 0)
        end
        @x += @vx * dt
        @y += @vy * dt
        t = @age / @life
        case @play
        when :life then show(@all[(t * @all.size).to_i])
        when Numeric then show(@all[(@from + @age * @play).to_i % @all.size])
        end
        s = @s
        s.zoom_x = @zoom + @grow * t
        s.zoom_y = s.zoom_x * @tall
        s.angle = (@age * @spin) % 360 if @spin != 0
        s.opacity = left < @fade ? @alpha * left / @fade : @alpha
        x = @x - sx
        y = @y - sy
        if @body
          x += bx
          y += by
        end
        x += Math.sin(@age * 5 + @phase) * @sway if @sway
        s.x = x.round
        s.y = (y - @h).round
        s.z = y.round + @z
        true
      end

      # Donde terminó
      def spot
        [@x, @y, [@h, 0].max]
      end

      attr_reader :e

      def rest
        @s.visible = false
        @s.color = CLEAR unless @all
      end

      def dispose
        @copy&.dispose
        @s.dispose
      end

      # (el juego suelta el dibujo del personaje apenas cambia de caminar a correr, así que la silueta necesita el suyo)
      def copy(bitmap, rect)
        if @copy && (@copy.width != rect.width || @copy.height != rect.height)
          @copy.dispose
          @copy = nil
        end
        @copy ? @copy.clear : @copy = Bitmap.new(rect.width, rect.height)
        @copy.blt(0, 0, bitmap, rect)
      end

      CLEAR = Color.new(0, 0, 0, 0)
    end

    # Lo que acompaña al personaje mientras camina: aparece y se va de a poco
    class Company
      def initialize(viewport, e)
        @e = e
        @time = RNG.rand(0.0..3.0)
        art = e[:pool] ? [Steps.light(e[:pool])] : (e[:wings]&.map(&:first) || e[:tower] || e[:art]).map { |n| Steps.bitmap(n) }
        @art = art
        count = e[:around] || (e[:wings] ? 2 : e[:layers]&.size || 1)
        @list = Array.new(count) do |i|
          s = Sprite.new(viewport)
          s.bitmap = art[i % art.size]
          s.ox = s.bitmap.width / 2
          s.oy = s.bitmap.height / 2
          s.blend_type = 1 if e[:pool]
          s.visible = false
          s
        end
      end

      def dispose
        @list.each(&:dispose)
      end

      # show: de 0 a 1 · x, y: los pies, en la pantalla
      def update(dt, show, x, y, dir)
        @time += dt
        return @list.each { |s| s.visible = false } if show <= 0
        @list.each_with_index do |s, i|
          s.visible = true
          s.opacity = show * (@e[:alpha] || 255)
          place(s, i, x, y, dir)
        end
      end

      def place(s, i, x, y, dir)
        e = @e
        if e[:pool]
          s.x = x
          s.y = y - 6
          s.z = y
        elsif e[:around]
          around(s, i, x, y)
        elsif e[:wings]
          wing(s, i, x, y, dir)
        elsif e[:tower]
          h, zoom = e[:layers][i]
          s.bitmap = @art[((@time * e[:play]).to_i + i) % @art.size]
          s.x = x + (Math.sin(@time * 7 + i) * i).round
          s.y = y - 6 - h
          s.z = y + 45
          s.zoom_x = s.zoom_y = zoom
        else # (una nubecita arriba)
          s.x = x + (Math.sin(@time * 2) * 3).round
          s.y = y - e[:cloud]
          s.z = y + 60
        end
      end

      def around(s, i, x, y)
        e = @e
        a = 6.2832 * (@time / e[:turn] + i.to_f / e[:around])
        depth = Math.sin(a)
        s.bitmap = @art[((e[:play].is_a?(Numeric) ? @time * e[:play] : 0).to_i + i) % @art.size]
        s.x = (x + Math.cos(a) * e[:r]).round
        s.y = (y - e[:h] - 8 + depth * e[:r] * 0.35 + (e[:bob] ? Math.sin(@time * 4 + i * 2) * e[:bob] : 0)).round
        s.z = y + (depth > 0 ? 45 : 15)
        s.zoom_x = s.zoom_y = 1 + depth * 0.12
        s.angle = (@time * e[:spin]) % 360 if e[:spin]
      end

      # Dibujadas las de la izquierda. De frente se ven detrás del cuerpo; de espaldas, delante; de costado, una sola.
      def wing(s, i, x, y, dir)
        n = (@time * @e[:play]).to_i % 2
        name, top = @e[:wings][n]
        b = Steps.bitmap(name)
        s.bitmap = b
        side = dir == 4 || dir == 6
        return s.visible = false if side && i == (dir == 4 ? 0 : 1)
        s.mirror = i == 1
        s.ox = i == 1 ? 0 : b.width
        s.oy = top
        gap = side ? 0 : dir == 8 ? 1 : 5
        s.x = x + (i == 1 ? gap : -gap)
        s.y = y - 27
        s.z = y + (dir == 2 ? 25 : 40)
      end
    end

    # El efecto de un jugador
    class Trail
      Body = Struct.new(:x, :y, :dir, :sprite, :lift) # los pies, en píxeles del mapa; el dibujo, y cuánto más arriba está

      attr_reader :id

      # x, y: los pies, en la pantalla
      def self.body(sprite, x, y, dir, map)
        Body.new(x + map.display_x / Game_Map::X_SUBPIXELS.to_f, y + map.display_y / Game_Map::Y_SUBPIXELS.to_f, dir, sprite, y - sprite.y)
      end

      def initialize(id, viewport)
        @id = id
        @viewport = viewport
        parts = LIST[id][2..]
        @with, @loose = parts.partition { |e| e[:pool] || e[:around] || e[:wings] || e[:tower] || e[:cloud] }
        @with.map! { |e| Company.new(viewport, e) }
        @walked = @loose.map { 0.0 }
        @bits = []
        @free = []
        @show = 0.0
        @turns = 0
      end

      # body: nada si no se lo ve
      def update(dt, body, map)
        sx = map.display_x / Game_Map::X_SUBPIXELS.to_f
        sy = map.display_y / Game_Map::Y_SUBPIXELS.to_f
        step = body && @last ? (body.x - @last[0]).abs + (body.y - @last[1]).abs : 0
        step = 0 if step > STILL
        @last = body && [body.x, body.y]
        walking = step > 0
        @idle = walking ? 0.0 : (@idle || 1.0) + dt
        # (entre un paso y el siguiente hay un instante quieto)
        @show = @idle < 0.12 ? [@show + dt * 5, 1.0].min : [@show - dt * 3, 0.0].max
        @show = 0.0 unless body
        @loose.each_with_index { |e, i| walk(e, i, step, body) } if walking
        bx, by = body ? [body.x, body.y] : [0, 0]
        @bits.reject! do |b|
          next false if b.update(dt, bx, by, sx, sy)
          finish(b, bx, by)
          true
        end
        land if @after
        return if @with.empty?
        x = (bx - sx).round
        y = (by - sy).round
        @with.each { |c| c.update(dt, @show, x, y, body&.dir) }
      end

      def walk(e, i, step, body)
        return unless e[:every]
        @walked[i] += step
        return if @walked[i] < e[:every]
        @walked[i] %= e[:every]
        if e[:ghost]
          @turns += 1
          return add { |b| b.shape(e, body, body.x, body.y, e[:ghost][@turns % e[:ghost].size]) }
        end
        x, y = e[:body] ? [0, 0] : [body.x, body.y]
        if e[:side] # una a cada lado, como los pies
          @turns += 1
          shift = @turns.odd? ? e[:side] : -e[:side]
          body.dir == 2 || body.dir == 8 ? x += shift : y += shift / 2
        end
        drop(e, x, y, 0, body.dir)
      end

      def drop(e, x, y, h, dir)
        (e[:n] || 1).times do
          add { |b| b.start(e, x + Steps.some(e[:x]), y - 2 + Steps.some(e[:y]), h + (e[:h].is_a?(Range) ? Steps.some(e[:h]) : e[:h] || 0), dir) }
        end
        return unless e[:ring]
        # Para todos lados a la vez
        e[:ring].times do |k|
          a = 6.2832 * k / e[:ring]
          add { |b| b.start(e, x, y, h, dir, Math.cos(a) * e[:speed], Math.sin(a) * e[:speed] + 20) }
        end
      end

      def add
        return if @bits.size >= LIMIT
        b = @free.pop || Bit.new(@viewport)
        @bits << yield(b)
      end

      def finish(b, bx, by)
        e = b.e
        x, y, h = b.spot
        b.rest
        @free << b
        return unless e[:land]
        x += bx if e[:body]
        y += by if e[:body]
        (@after ||= []) << [e[:land], x, y, h]
      end

      # Lo que sale donde terminó otro (después de recorrer la lista)
      def land
        list = @after
        @after = nil
        list.each { |parts, x, y, h| Array(parts).each { |i| drop(LIST[@id][2 + i], x, y, h, 0) } }
      end

      def dispose
        (@bits + @free + @with).each(&:dispose)
        @bits.clear
        @free.clear
        @with.clear
      end
    end
  end
end
