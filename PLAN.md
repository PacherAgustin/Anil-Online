# PLAN — Reproductor web de Pokémon Añil (RPG Maker XP / Essentials) para Safari en iPhone

> ## AÑIL ONLINE — qué es este repositorio (`PacherAgustin/Anil-Online`)
> Copia de `anil-web-lab` (el laboratorio), tomada en su versión 1.0 estable (commit `7900661`). Es un proyecto
> aparte: **el original (`Anil-web`) y el laboratorio (`anil-web-lab`) no se tocan** desde acá.
> - **URL**: https://pacheragustin.github.io/Anil-Online/ (con esas mayúsculas). Las rutas del sitio son relativas
>   (`base: ""` en Vite); la única ruta absoluta es el `id` del manifiesto, `/Anil-Online/`: con el `"./"` de antes el
>   navegador lo resolvía a la raíz del dominio y las tres páginas eran «la misma app».
> - **Almacenamiento** (las tres páginas comparten dominio, así que comparten OPFS, IndexedDB, etc.): todo lo de acá
>   lleva el prefijo **`online`** (`web/src/online.js`): carpeta `online/` de OPFS, `online-anil-diag`, IndexedDB
>   `online-anil-partidas`, localStorage `online-anil-ultimo-respaldo`, sessionStorage
>   `online-anil-coi-reloads` y `online-anil-coi-fix`, service worker `online-coi-serviceworker.min.js`. Cache Storage
>   no se usa (si se usa, `online-…`). Empieza vacío: no lee las partidas del laboratorio; se traen con un respaldo
>   .zip (el formato es el mismo).
> - **Nombres**: el Inicio se llama «Emulador para Pokémon Añil» y no lleva cartel (pedido del usuario, 26-dic-2026; antes,
>   «Añil Online» y «ONLINE»). El ícono instalado, el log y el diagnóstico siguen diciendo «Añil Online». En rutas, archivos
>   y almacenamiento, **solo ASCII** (`Anil-Online`, `online`).
> - **Lo que sigue diciendo «laboratorio»** a propósito: las mejoras de rendimiento (`lab-opts.js`, `?lab=…`,
>   `AnilWebLab`, líneas «laboratorio …» del log) y el banco del juego de prueba (`lab_*`). Son nombres internos, no
>   datos guardados.
> - **Estado inicial: tag `online-base`** (commit `aefd22c897c0142b05d411e1dac96f4f68d60f43`) = la copia del laboratorio + esta preparación (nombres, rutas y
>   almacenamiento), sin ninguna función nueva. Para volver:
>   - mirarlo o seguir desde ahí en otra rama: `git switch -c desde-base online-base`
>   - dejar la rama actual igual que ese estado, sin borrar la historia:
>     `git read-tree -u --reset online-base && git commit -m "Volver a online-base"`
>   - el tag se creó en la sesión, pero el proxy no deja subir tags (403, igual que con `lab-base`): **falta crearlo en
>     GitHub** (`git tag online-base aefd22c && git push origin online-base`, o Releases → «Draft a new release»).
>     Mientras no esté, usar `aefd22c` en lugar de `online-base` en los comandos de arriba.
>   - **No volver a `7900661`** (la copia sin tocar) para publicar: usa el prefijo «lab» y compartiría el juego y las
>     partidas con el laboratorio.
> - **Forma de trabajo** (pedido del usuario, 22-dic-2026: «Tú haz lo que tengas que hacer para que todo funcione bien y
>   se pueda jugar entre dos»): las etapas del modo de a dos se hacen de corrido. Cada una se publica en `main` cuando su
>   prueba automática sale bien (leer el RESUMEN) y se le avisa qué cambió y cómo probarlo. Lo que no sea de ese modo
>   espera sus instrucciones. El «modo autónomo» de abajo era del laboratorio.
> - **La versión cuenta los cambios** (pedido del usuario, 26-dic-2026): v`estable`.`grandes`.`medianos`.`chicos`. Cada cambio
>   que se publica agrega su línea en [CAMBIOS.md](CAMBIOS.md), en el mismo commit; el número sale solo de contarlas
>   (`web/vite.config.js`). Estable es «jugable sin lag ni bajones grandes de fps», y lo decide el usuario: la v1.0.0.0 es la
>   que pidió como «versión final estable» el 21-dic-2026.
> - **Avisarle con una notificación al teléfono** (pedido del usuario, 23-dic-2026) cada vez que haya algo para que pruebe,
>   algo que tenga que confirmar, o cuando se termine y no quede nada por hacer.
>
> **Estado (23-dic-2026)**: publicadas en `main` la versión base (`4a419a2`), la **O1** (sala y verse) con el teclado
> (`bdf0823`), la **O2** (colisión e intercambios), la **O3** (traba de gimnasios), el arreglo de la traba al arrancar y la
> **O4** (batallas dobles juntos; `24abbbf`, run 51225830911), la **O5** (pulido) con el arreglo de la traba jugando
> (`f4cda99`, run 51238944023), el **puente** y la vuelta sola a la sala (`328f851`, run 51273411788), el **enlace de la
> invitación** con el **segundo lugar de encuentro** (`53dae77`), que los entrenadores **esperen al amigo que se ve en la
> pantalla** (`220891a`), que los comunes **no vuelvan a parar al que ayudó** (`3b53a03`), que al amigo se lo vea **subir
> escaleras de costado, saltar y surfear** (`29801e0`, run 51301795587), que **la pantalla no se apague** mientras la sala
> está abierta (`4159ff5`, run 51308034912), que **se vuelvan a encontrar rápido** cuando a uno le cambia la red (`76b156e`,
> run 51325223452), que **la partida no pueda quedar cortada** (abajo), el **tercer servidor del puente**, que además vuelve a
> entrar solo, y **«📤 Mandar log»** (los tres en `61f7660`, run 51355448730), y la **décima tanda** (combates amistosos, chat,
> «Controles», dinero, y pelear juntos en modo aleatorio; `cee468b`, run 51401444585), y enseguida el arreglo de pelear juntos
> en nuzlocke (`zz-anil-web.rb` v15; `0ccd6af`, run 51410171905), y la **undécima tanda** (regalos, el amigo en el mapa y
> mirar combates en vivo; `f4c60f0`, run 51466999685), y **menos calor** en el teléfono en tres partes: el dibujo (`a73ff22`,
> run 51477551132), el mapa (`4432248`, run 51504225420) y la pantalla (`1930c92`, run 51516143041). **Falta que prueben la
> décima y la undécima el usuario y su amigo**: los dos tienen que recargar la página (protocolo 5).
> - **Pedidos del 24-dic-2026** (el usuario: «Sigue indefinidamente hasta terminar todos los pedidos»). En orden de trabajo:
>   1. **«FPS (web)»** en Opciones, en lugar de «Modo ahorro (web)»: 30, 40, 60 y más, hasta los que dé la pantalla (`fps=` en
>      `anil-web-ajustes.txt`; la página le dice al juego los refrescos con `L\tH\t<hz>`). De fábrica quedan los de siempre, 60.
>      La velocidad del juego no cambia y la partida no se entera. A menos FPS que la pantalla, los cuadros repetidos no se
>      vuelven a dibujar (OPTIMIZACIONES.md, E29).
>   2. **Contorno de color en los nombres** de los jugadores (`me.js`): «Emulador → 🎨 Mi personaje». Cada uno elige el suyo entre 12
>      y el otro lo ve arriba del personaje y en el chat. Va en el saludo (`H`), en un campo más: el protocolo sigue siendo 5.
>   3. **Reglas iguales para los dos** (`online-rules.rb`): lo que uno elige en la PC (nuzlocke, random, monotype, VGC, inverso, sin
>      grindeo) le queda también al otro, con su libro de reglas. Vale la última elección (lleva su fecha y queda en la partida). A
>      quien todavía no tiene Pokémon le quedan solas; con la partida empezada se le pregunta: las de uno, las del otro o cada uno
>      con las suyas. Las vidas ya perdidas no vuelven. Mensaje `B`: reglas con nombre, de una lista cerrada, nunca código.
>   4. **«UltraRandom»** (`online-ultra.rb`), una opción más del modo random, debajo de «Generaciones permitidas»: «se habilitan
>      pokemones legendarios de las generaciones que se eligió», «puede salir un mewtwo en pueblo paleta»; apagada, «los spawns
>      son normales». Son los marcados legendarios, singulares o ultraentes en los datos del juego, sin mirar las medallas. Salen
>      tantos como les toca entre todas las especies elegidas (5 de 151 en la primera), con un máximo de 1 cada 15 salvajes. Solo
>      cambian los que aparecen al andar, surfear o pescar. Ojo: en Añil `rand` sin nada da 0 o 1; para un decimal, `Random.rand`.
>      Los puntos 1 a 4, publicados el 24-dic-2026 (`5891a68`, corrida 51524390668, página publicada verificada).
>   5. **Los mismos salvajes visibles para los dos** (`online-wild.rb`), con «Ver salvajes» en Sí en los dos: «si me sale un
>      charmander en un cuadro, a mi amigo también le tiene que salir lo mismo, si le doy batalla a ese pokemon él ya no puede
>      iniciar batalla con ese pokemon». Cada juego hace aparecer los suyos y a los que quedan cerca del otro se los cuenta: el
>      mismo Pokémon entero (shiny, ataques…) en la misma casilla. De cada uno es dueño un solo juego, que lo mueve; el otro tiene
>      un reflejo que copia los pasos. Pelea el dueño: para pelear un reflejo se lo pide, y de los dos lo consigue uno solo. Si el
>      dueño está en un combate, en el menú o lejos, se lo pasa al otro. Mensaje `V`. Probado con un robot en cada juego, 130 ms
>      de demora y 11 cortes de conexión en 9 minutos: de 344 combates, ninguno fue de los dos con el mismo.
>   6. **Bonus por estar juntos**: «un poquitito más de probabilidad de que salgan shinies». Conectados y en el mismo mapa, 1,5 veces
>      más (`LUCK` en `online-wild.rb`: de 1 en 1000 a 1 en 667), se vean o no los salvajes en el mapa. La página muestra un ✨
>      al lado de los ms.
>   7. **Gestos**: «emojis desde cero con la temática de pokemon como: risa, enojar, llorar, serio (😐), etc. hazlos como pokemones
>      pixelarts». Son 18 caras dibujadas a mano en texto (`art-emotes.txt`; las leen `online-art.rb` en el juego y `art.js` en la
>      página). Salen 3 s arriba del personaje en los dos juegos (`online-emotes.rb`). Se eligen con el botón de la cara al lado
>      del chat, la tecla G o View/Select del mando (`emotes.js`). Mensaje `E`.
>   8. **Reacciones en vivo**, «que no sean molestas para el que está en batalla concentrado»: son los mismos gestos. A quien está en
>      un combate, en el menú o en otro mapa le salen chiquitos en una esquina de la página, sin sonido y sin tapar el combate.
>   9. **Avisos del otro** (`online-news.rb`, mensaje `N`), con el mismo cartelito que el chat: primera elección, evolución, shiny que
>      aparece o que atrapa, captura de un legendario o pseudolegendario, muerte en nuzlocke, derrota, medalla y Liga. No quedan
>      en el historial.
>      Los puntos 5 a 9, publicados el 24-dic-2026 (`8e99a65`, corrida 51537367923, página publicada verificada). De paso se arregló
>      algo que encontró la prueba: por el puente, un mensaje del chat podía quedar «sin entregar» aunque hubiera llegado, porque
>      los primeros mensajes podían adelantarse a la respuesta al saludo (`begin` en `bridge.js`).
>   10. **Disfraces** (`online-outfit.rb`): «gorros de pokemones, gorros de colores, ropas de colores»; no de entrenadores. Son 6
>       gorros de 14 colores y 25 de Pokémon, dibujados a mano de frente, de lado y de atrás (`art-hats.txt`), y 14 colores para la
>       remera y el pantalón. Se eligen en «Emulador → 🎨 Mi personaje», que muestra cómo queda, y se guardan en el navegador, como
>       el color del nombre. No agregan trabajo por cuadro: se arma una sola vez una hoja del personaje ya vestida y el juego la
>       usa en lugar de la suya. La cabeza y la ropa se buscan en la hoja de cualquier personaje, también corriendo, en bicicleta,
>       surfeando y pescando; el log dice qué encontró en cada una (`disfraz: …`). Viaja en el saludo (`H`), en un campo más.
>       Probado con dos robots haciendo de todo 7 minutos (75 cambios de ropa, 21 combates) sin errores. Publicados el 24-dic-2026
>       (`468bb0b`, corrida 51549167627, página publicada verificada).
>       El log del 26-dic mostró que con el personaje del usuario (hoja de 64×64, de piel muy clara) no se encontraba la cara ni la
>       ropa: los colores no cambiaban nada. Desde la v1.16.26.30 la piel se busca por el lugar (lo que más hay donde va la cara y no
>       arriba, donde va el pelo o la gorra) y no por el tono, y la ropa, por mitades del cuerpo, sin confundirla con la piel, el pelo
>       ni el contorno. Con 16.254 personajes inventados (16 formas, 14 pieles, 6 pelos, 10 colores de ropa) algo falla en 98; con lo
>       de antes, en 14.676. **Falta verlo con los personajes de verdad**: el log dice qué colores encontró en cada uno y, si algo
>       falta, los que hay en cada parte.
>   11. **Efectos épicos al caminar** (`online-steps.rb`), «ganables solo cuando derrotamos a un entrenador, a cada uno de los
>       jugadores le tiene que salir uno distinto, no se pueden repetir, por lo que tienes que hacer muchos (tampoco hagas 100)». Son
>       51 recetas que combinan 140 dibujos hechos a mano (`art-steps.txt`). El primer entrenador vencido da uno seguro, y también
>       los líderes, el Alto Mando y el campeón; con los demás la suerte crece con cada victoria sin premio (`ODDS`: uno cada 12
>       entrenadores, más o menos). Si pelean juntos y a uno le sale, le sale también al otro. Cada uno elige primero de su mitad de
>       la lista, así no les toca el mismo aunque ganen a la vez o sin conexión; si igual se repite (lo ganaron antes de
>       encontrarse), al que no es dueño de esa mitad le toca otro. Quedan en la partida. El que se usa se elige en «Emulador → 🎨
>       Mi personaje». Mensaje `F`. Cada uno agrega entre 0,3 y 1 ms de Ruby por cuadro al caminar, y nada quieto. Publicados el
>       24-dic-2026 (`e096d20`, corrida 51541962102, página publicada verificada).
>   12. **Repaso general** («Sigue hasta dejar todo súper bien hecho»), con todos los pedidos ya publicados:
>       - **Si el navegador le corta los gráficos al juego, vuelve a dibujarse** (`online-redraw.rb`). En un celular puede pasar al
>         volver de otra app: la pantalla quedaba negra para siempre, con el juego andando. El motor ya sabía recuperarse, pero con
>         hilos no se enteraba: esperaba el aviso en el lienzo de la página y llega al hilo que dibuja (se corrige al cargarlo, en
>         `play.js`). Vuelve a cargar solo las imágenes que salen de un archivo; lo que el juego armó mientras se jugaba queda en
>         blanco, y se dibuja otra vez cuando la página avisa (`L\tB`): el mapa entero, los textos, los datos y menús de un combate,
>         el equipo, la mochila, las cajas, los disfraces y los efectos. El menú de pausa se cierra y se abre solo. Si los gráficos
>         no vuelven en 8 s, un aviso ofrece «Recargar». Si el corte cae justo en el medio segundo en que el motor arma sus
>         programas de dibujo (al abrir), no se puede recuperar: a los 35 s sale el aviso de siempre. Comprobado cortándolos en 11
>         pantallas: vuelve la misma imagen, salvo un cartelito del equipo y otro de la mochila (hasta reabrirlos) y los textos de
>         las cajas (hasta mover el cursor); y de a dos: en el mapa, en un combate doble y mirando el del otro. La prueba automática
>         lo controla siempre (`smoke.mjs`, «corte»).
>       - **Aviso con «Recargar» si el juego se traba en cualquier parte de la carga** (35 s sin novedades), no solo al montar el
>         disco. Se buscó la causa de la única vez que no abrió: 294 aperturas seguidas, ninguna falló.
>       - **Aguante**: media hora de los dos jugando con robots, con 18 cortes de conexión: sin errores, y la memoria no crece.
>       - De paso: «Mi personaje» muestra el nombre del jugador, y un combate que no salió de un evento del mapa ya no falla si los
>         dos se invitan a la vez.
>       - **Las 26 pruebas de a dos otra vez, con lo que se publicó**: todas bien (combates juntos y amistosos turno por turno,
>         intercambios, regalos, mirar, salvajes, reglas, UltraRandom, gestos, avisos, efectos, historia, guardar y volver).
>       - **Rendimiento**: lo agregado después de «menos calor» no se nota al comparar las dos versiones (varía más una medición a
>         otra). Medido adentro: todo el modo de a dos se lleva unos 2 ms de los 14 de Ruby por cuadro de la máquina de pruebas
>         (mandar mi estado 0,5 · leer el buzón 0,3 · dibujar al otro y a su Pokémon 0,9), de los que gestos, avisos, salvajes,
>         disfraces y efectos sin poner son 0,2; con un efecto puesto cada uno, 0,8 más. Ojo con el banco: reemplaza
>         `pbResolveBitmap`, eso apaga el atajo de rutas (`lab_paths`) y el Pokémon que sigue tarda ~60 ms por paso cerca del agua;
>         en el juego de verdad el atajo está prendido (se ve en el log del iPhone) y son 2 ms.
>       - **Internet lento**: las 18 pruebas de a dos que más dependen de la conexión, con 200 a 500 ms de demora por mensaje y, de
>         vez en cuando, 2 s de más: todas bien (combates amistosos y juntos, intercambios con cortes, regalos, mirar, salvajes,
>         reglas, historia, avisos, efectos, gestos y nombres). Así, los dos juegos tardan en coincidir: un gesto 0,5–2 s, los
>         efectos sin repetir 1 s, los salvajes 2 s al volver de un corte y 1–5 s al volver al mapa. De 88 combates con salvajes,
>         ninguno lo pelearon los dos. Con demora, un robot que mira a un tiempo fijo da fallas que no son del juego: tiene que
>         esperar a que los dos coincidan.
>       - Y otra vez, con lo publicado: mando, chat, «Controles», disfraces y el aviso de «se trabó», todo bien.
>       - Publicado el 24-dic-2026 (`8a63134`, corrida 51599056192), con la página publicada verificada de a dos.
>   13. **Inicio más limpio** (pedido del 26-dic-2026). Quedan el título, «Cargar juego», «Pantalla completa» y, abajo en el medio,
>       la versión, un poco más oscura que el fondo. Se fueron el cartel «ONLINE», la explicación de qué es la página, «1. Tu
>       juego», «La primera vez…», «2. Pruebas del motor», el cuadro «Versión» y la guía larga del iPhone.
>       - **«Pantalla completa»** (`web/src/home.css`, `web/src/index.js`) abre un cuadro con lo que hay que hacer en iPhone, Android
>         y PC (F11), en el del aparato que se está usando. En el iPhone, si hay partidas guardadas, el primer paso es «📤 Guardar
>         mis partidas en Archivos» (la app del ícono guarda aparte). Adentro de la app, el botón no aparece.
>       - **El juego de prueba (`play.html?game=prueba`) y el diagnóstico (`diag.html`) siguen andando** por su dirección: los usan
>         las pruebas automáticas. No hay enlaces.
>       - Los nombres de los botones los pidió «más de emulador serio». Prueba automática: «Inicio en …».
>       - Publicado el 26-dic-2026 (`348c016`).
>   14. **Botones para jugar en pixel art** (pedido del 26-dic-2026, con una imagen del pack
>       [Buttons](https://greenpixels.itch.io/pixel-art-asset-3) de greenpixels_). Están en `web/src/art-pad.txt`, letra por letra, y
>       los pone `web/src/pad-art.js`.
>       - A, B, la cruceta y «Menú» están redibujados punto por punto a partir de la imagen, sin la marca de agua; la velocidad y
>         W A S D no estaban en ella y se hicieron con el mismo estilo. La licencia, según el buscador (la página no deja entrar a
>         los programas), es CC BY 4.0: se puede usar y adaptar **nombrando al autor**, así que el crédito tiene que quedar, al pie de
>         «🎮 Controles» y en el README.
>       - Al tocar una dirección, ese brazo se pone rojo. Con el teléfono acostado, el grupo de botones que cae encima de la imagen
>         del juego va un poco transparente (`seeThrough`), para que se lean los textos de abajo.
>       - **La velocidad se ve en el botón ⏩**: sin color la normal, una flechita en la del medio y las dos en la más rápida. El juego
>         avisa apenas cambia (`show_speed` en `zz-anil-web.rb`, línea «»t»), así que también vale con el teclado, con el mando, o
>         cuando la saca solo al terminar un combate.
>   15. **Pantalla de carga: el huevo** (pedido del 26-dic-2026; de 8 ideas animadas que se le mandaron eligió esta, y pidió que las
>       otras no estuvieran). Sin palabras: un huevo que se va rajando, abajo una barrita de un punto de alto con lo que lleva
>       cargado (sin el número) y, cuando el juego está listo, sale un Pokémon al azar. **Recién ahí aparece el juego.**
>       - `web/src/egg.js` lo dibuja. El juego lo espera adentro de su primer cuadro, en negro (`@hatch` en `zz-anil-web.rb`): 2,9 s.
>       - `web/src/hatchling.js`: el Pokémon es un ícono del juego que cada uno tiene guardado en su aparato, leído del archivo de
>         OPFS; no se sube ni se guarda nada. Si no se puede leer, sale un Ditto dibujado acá.
>       - `web/src/load-progress.js`: la barrita usa las señales del motor (las fases y cada script, unas 770 en Añil) y lo que tardó
>         cada una **la vez pasada en ese aparato**, así avanza pareja. La primera vez usa los tiempos de un iPhone.
>       - Prueba automática: «pantalla de carga: …» (el juego de prueba trae dos íconos hechos en `test-game/build.rb`).
>       - Publicado el 26-dic-2026 (`1ced65a`), junto con el punto 14 (`c3dd7a6`).
>   16. **Todo el emulador en pixel art** (pedido del 26-dic-2026: «todo lo que sea del emulador […] tiene que ser igual que los
>       botones, tipo pixelart con pequeñas animaciones, colores parecidos a los de los botones para que sea lindo»).
>       - **La base** está en `web/src/common.css`: los colores de los botones para jugar, un botón de teclas (al tocarlo baja un punto
>         y se pone rojo, como la cruceta), los cuadros con marco y los campos hundidos. `home.css` es el Inicio y `play.css` el resto.
>       - **La letra** es Jersey 10 (licencia OFL). Cada punto suyo mide 1 px a 18,667 px, que es el tamaño de la página: usar 1rem,
>         2rem o 3rem, porque en el medio se ve borrosa.
>       - **Los emojis** son dibujos propios: están en `web/src/fonts/icons.txt`, letra por letra, y `web/scripts/make-icon-font.py`
>         arma con ellos una fuente de colores. En los textos se escribe el emoji de siempre y sale el dibujo; si falta uno, sale el
>         del teléfono. Para agregar otro: dibujarlo ahí y volver a armarla.
>       - **Animaciones**: el fondo del Inicio que se corre, las letras del título y los íconos que saltan de a ratos, los cuadros que
>         se abren desde el medio y los botones que se hunden. Mientras se juega no hay ninguna andando, para no calentar el teléfono.
>       - Las preguntas («¿Ir al menú principal?») son un cuadro de la página (`ask`, en `web/src/ui.js`), no el del navegador.
>       - El ícono de la app (`web/scripts/make-icons.mjs`) también: A y B. En un ícono ya puesto en la pantalla de inicio del iPhone
>         no cambia hasta agregarlo de nuevo.
>       - **Cómo mirarlo en el motor de Safari**: cada corrida de la rama saca fotos de las pantallas con el tamaño de un iPhone
>         (`web/scripts/capturas.mjs`) y las deja en «capturas», en la corrida. Conviene verlas antes de publicar algo que se note.
>   17. **Sin el panel «Laboratorio: interruptores»** (pedido del 26-dic-2026: «ya no creo que lo usemos»). Las mejoras quedan
>       siempre prendidas, con el valor que midió mejor (`web/src/lab-opts.js`). Se fueron también los valores guardados en el
>       navegador y el motor «rápido» (`nucleo`), que solo se elegía desde ahí. Las pruebas automáticas las apagan por la
>       dirección (`?lab=…`) para comparar.
>   18. **El modo «de a dos» se llama «Cooperativo»** (pedido del 26-dic-2026): en el menú «Emulador», en la sala y en la invitación.
>       Lo anterior de este archivo lo sigue nombrando como antes.
>       - Publicado el 26-dic-2026 (`ccc1e31`), junto con los puntos 16 y 17.
>   19. **Las «Opciones» del juego no se traban** (pedido del 26-dic-2026: «se laguea al entrar en las opciones del juego», con su
>       log: 140–330 ms por movimiento del cursor). Los textos y los recuadros se dibujan con 10 a 15 veces menos órdenes, y también
>       mejoran los mensajes, la mochila, guardar y los combates. Es `textos=1` (secciones 16 l y m de `zz-anil-web.rb`); qué se vio, qué se
>       cambió y las mediciones, en OPTIMIZACIONES.md (ronda 7).
>       - De paso, elegir un gorro o una ropa ya no da un tirón: la hoja vestida se arma tres veces más rápido y repartida en varios
>         cuadros (E32).
>   20. **El Inicio queda fijo** (pedido del 26-dic-2026: «que no se mueva la pantalla de arriba a abajo»). La página no se desplaza ni
>       rebota (`web/src/home.css`). Entra todo hasta en un iPhone chico acostado; solo con una invitación y poco alto se desplaza lo
>       de adentro. Prueba automática: «Inicio en … sin moverse».
>   21. **«Opciones» en el Inicio** (pedido del 26-dic-2026: el ícono «tiene que estar escondido entre las opciones del emulador, junto con
>       pantalla completa»). Cada uno elige el ícono de su aparato entre el de siempre y los 10 dibujos que se le mandaron.
>       - Los dibujos están en `web/scripts/icons-art.txt`, letra por letra; `make-icons.mjs` hace los PNG, y `vite.config.js` un manifiesto
>         por cada uno. La lista con los nombres es `web/src/app-icon.js`. Para agregar otro: dibujarlo, sumarlo a la lista y correr
>         `make-icons.mjs`.
>       - La elección queda en el navegador (`online-icono`), y la aplica el comienzo de `index.html` y de `play.html`. Al elegir, la página se
>         carga otra vez, porque Safari lee el ícono al cargar.
>       - En el iPhone, un ícono ya puesto no cambia: hay que agregarlo otra vez, y el viejo tiene sus propias partidas (el cuadro lo avisa).
>       - **El de siempre (A y B) sigue siendo el que viene puesto** hasta que el usuario diga cuál le gusta más. Cuando lo diga: que
>         `make-icons.mjs` haga con ese dibujo `apple-touch-icon`, `icon-192` e `icon-512`, y que el de A y B pase a tener su nombre en la lista.
>   - Los puntos 19 a 21 se publicaron el 26-dic-2026 (`6699daf`, corrida 51915951098, página publicada verificada).
>     Después, el mismo día, los gorros sin tirones con los servidores nuevos del puente (`ff702e0`, corrida 51920964555) y la ropa que
>     anda con cualquier personaje (`d6eabd8`, corrida 51926142299).
>   - Ideas que **no** le gustaron, para no volver a proponerlas: copia de seguridad cruzada, ver el equipo del amigo, amistosas con
>     reglas, concurso de captura, Soul Link, líderes de a dos, aparecer al lado del amigo, frases rápidas, foto juntos, marcador,
>     Pokédex de los dos, marcar un lugar, premio diario, voz, salvajes de a dos, jefes de a dos, apuestas, timbre.
> - **Primera partida de los dos** (23-dic-2026, `61f7660`, iPhone + PC con mando, 32 minutos, con el log de cada uno): conexión
>   directa sin un solo corte, 10–65 ms, sin errores ni trabas. Los dos juegan en **modo aleatorio**, y ahí los combates
>   juntos estaban apagados. Después de jugar pidieron la **décima tanda** (abajo): combates amistosos, chat, «Controles» y más
>   dinero de los entrenadores.
> - **Lo que mostraron esos logs** (arreglado en la décima tanda, `zz-anil-web.rb` v14): la primera vez que se entra al
>   laboratorio del profesor, el juego leía del archivo el mismo tileset seis veces seguidas, una por cada tile distinto que usan
>   los eventos (0,7 s en el iPhone, 0,9 s en la PC); ahora se recortan del que ya dibuja el mapa (`tilex_cut`, 67 de 67 tiles
>   idénticos). Y después de recibir el inicial, buscar en cada cuadro dónde podría aparecer un salvaje recorría dos veces todos
>   los eventos del mapa antes de mirar si ahí hay hierba (`lab_spawn`, misma respuesta). El iPhone va de a poco más lento
>   aunque no se haga nada: todas las partes suben por igual y la memoria no, así que es el teléfono que se calienta.
> - **La partida no puede quedar cortada** (punto 17 de `zz-anil-web.rb`). La encontró la maratón de intercambios recargando
>   la página en los peores momentos; también pasaba jugando solo. Essentials vacía el archivo de la partida y lo escribe de a
>   ~1 KB: si la página se cierra ahí, queda por la mitad y el juego no abre más (EOFError, y Añil espera un
>   `Marshal::RestoreError` que en Ruby no existe). Ahora se arma en memoria y se escribe de una vez, primero en
>   `Partida 1.rxdata.copia` y después en su archivo: siempre hay una entera. Al leerla, si la copia empieza igual y es más
>   larga, a la partida le falta el final y se usa la copia (una partida completa nunca es el comienzo de otra). De paso,
>   guardar tarda la cuarta parte (237 → 61 ms con 254 KB). Probado en el motor real: 12 de 12 cortadas a propósito, y
>   recargando en pleno guardado.
> - **Menos calor** (pedido del usuario, 23-dic-2026: el iPhone se calienta; «si no tiene arreglo mejor déjalo así no más, si se
>   puede arreglar sin romper el juego mejor»). **No quiere bajar a 30**: «me gusta jugar a 60 o por lo menos lo más alto que se
>   pueda». Entonces, mismo dibujo, mismo juego y 60 cuadros, haciendo menos trabajo por cuadro (OPTIMIZACIONES.md, ronda 6):
>   - **El dibujo** (`gl-thrift.js`, E25): un filtro entre el motor y el navegador que no repite las órdenes que ya están puestas y
>     junta los cuadritos del piso: ≈4.700 órdenes por cuadro → 160–650. Interruptor `dibujo`.
>   - **El juego** (`zz-anil-web.rb` v17, sección 16 f, E26): los eventos quietos y los personajes a los que no les cambió nada ya
>     no repiten su recorrido entero en cada cuadro: en los pueblos y las cuevas, un 30–40 % menos de trabajo del mapa.
>     Interruptor `eventos`.
>   - **La pantalla** (`canvas-fit.js`, E27): RetroArch dibujaba en un lienzo de toda la pantalla (1284 × 2247 en el iPhone) aunque
>     el juego sea de 512 × 384, y el navegador lo copiaba entero en cada cuadro. Ahora el lienzo mide lo que el juego y lo
>     agranda el navegador, sin suavizar y en el mismo lugar: misma imagen punto por punto. Interruptor `lienzo`.
>   - El motor ya no frena en cada cuadro a preguntarle a la página por el mando (E28): del mando se ocupa la página.
>   - Si algo se viera raro, se apaga sin publicar nada: `play.html?lab=dibujo:0,eventos:0,lienzo:0`.
>   - **Cómo se comprueba que un atajo no cambia el juego** (sirve para cualquier otro): dos partidas gemelas sin pantalla, con y
>     sin el atajo, el mismo azar y el mismo robot, comparando todo el estado en cada cuadro, en todos los mapas; después, con
>     cambios al azar («caos»); y rompiendo el atajo a propósito, para saber que la comparación se da cuenta. El banco usa los
>     archivos del juego y queda afuera del repositorio.
> - **Límite de este motor, para no volver a tropezar**: si `Marshal.load` falla y el error se atrapa ahí mismo, la pila queda
>   desalineada y el motor se cae en la siguiente función propia (`b.stack_ptr % WASMSTACKALIGN == 0`). De 25 errores
>   distintos, pasa solo con ese. No pasa si el error sale por un cierre hecho en C (`File.open` o `StringIO.open` con
>   bloque): por eso el punto 9 lee así.
> - **Otro para tener en cuenta**: `zz-anil-web.rb` corre de arriba a abajo mientras se carga, y la revisión de los scripts
>   (punto 6) ya usa `Marshal.load`. Lo que use tiene que estar definido antes; si no, el log dice «scripts del juego: 0
>   secciones» y se apagan los tiles rápidos. La prueba del motor lo detecta.
> - **El log** (`log.js`): «📋 Log» → «📤 Mandar log» lo manda como archivo de texto (hoja de compartir del teléfono, o se
>   descarga). Empieza con las últimas 300 líneas de la sesión anterior, por si la página se recargó o el teléfono la cerró, y
>   de lo que descarta del medio conserva las líneas importantes. Con la sala abierta anota la demora una vez por minuto.
> - **Traba jugando** (la página entera se congelaba de golpe, muy de vez en cuando; había que recargar), arreglada. No era
>   del modo de a dos: apareció en las pruebas largas de combates, pero puede pasar jugando solo. Causa: Emscripten 4.0.8,
>   `system/lib/pthread/proxying.c`, `emscripten_proxy_finish()`. El hilo del juego le pide algo a la página y espera (RetroArch
>   lo hace en cada cuadro para leer el mando); los datos del pedido están en la pila del que espera. La página, al terminar,
>   soltaba el candado y **después** avisaba: si el juego ya había visto «listo» y seguido de largo, el aviso tocaba memoria
>   reusada y la página quedaba girando para siempre en `lock()`. Arreglo: avisar con el candado tomado
>   (`emsdk-patches/0002-aviso-entre-hilos.patch`; mismo costo, ~29 µs por llamada). El CI recompila `libc-mt` y corre
>   `emsdk-patches/prueba-0002.c`, que sin el arreglo se cae a los pocos segundos.
>   Cómo se encontró (sirve para otra traba): Chromium con `--js-flags="--perf-basic-prof --interpreted-frames-native-stack"`
>   deja los nombres en `/tmp/perf-<pid>.map`; con `gdb` se sacan las direcciones de cada hilo. V8 numera las funciones
>   contando las importadas; `wasm-dis`, no.
> - **Traba al arrancar** («El motor se trabó al arrancar»), arreglada. Causa: Emscripten 4.0.8,
>   `system/lib/wasmfs/thread_utils.h`, clase `ProxyWorker` (la usa `wasmfs_create_opfs_backend()`): `std::thread thread`
>   estaba declarado antes que `bool started = false`, `mutex` y `cond`; el hilo podía avisar «arranqué» antes de que se
>   pusiera `started = false`, el aviso se perdía y el motor esperaba para siempre. Arreglo, igual al que ya hizo Emscripten
>   en su rama `main`: `emsdk-patches/0001-hilo-de-opfs.patch`. El CI lo aplica al emsdk, borra `libwasmfs-mt*.a` de su caché
>   para que se vuelva a compilar, y el parche cuenta en la clave de la caché del motor. No cambia versiones.
>   Motor real en la sesión: 8 trabas en 24 arranques con el motor de antes, **0 en 23** con el nuevo.
> - **Caché del CI**: la de una rama no la ve `main`; la de `main` sí la ven las ramas. Si cambia algo del motor, la primera
>   corrida de `main` lo compila otra vez (~40 min); si solo cambia la página, publicar tarda ~3 min.
>
> ### Modo de a dos (pedido del usuario, 22-dic-2026)
> Lo que quiere: jugar Añil con un amigo (**máximo 2 conectados**, los dos con la misma versión): verse en el mapa, chocar
> entre jugadores, intercambiar, y pelear juntos en dobles (cada uno maneja los suyos; el otro tiene que estar al lado para
> que empiece; las individuales las juega uno solo). **Progreso compartido**; si trae demasiados errores, se pasa a
> progreso individual (tiene que poder apagarse).
>
> Reglas del usuario para el progreso (22-dic-2026, reemplazan lo que diga distinto más abajo):
> - **Gimnasios**: nadie pasa al siguiente hasta que el otro haya vencido al anterior; jugando solo no se avanza de gimnasio.
> - **De cada uno**: equipo, PC, personaje, nombre y Pokémon inicial. **Objetos del suelo y objetos clave: cada uno agarra
>   el suyo** en su partida (no se reparten solos).
> - **Historia entre gimnasios** (decidido, opción A): cada uno hace sus escenas en su partida; no se le completa nada al
>   otro. Los dos empiezan partida nueva. La O3 queda en la traba de gimnasios.
> - **Líderes de gimnasio: de a uno** (pedido del usuario, 22-dic: «no tienen que ser de a dos, a menos que esté bien
>   balanceado»; entre dos llevan 6 a 8 Pokémon contra 3 o 4). Vale para los tipos de entrenador `LIDER…` (también revanchas
>   y «exóticos»), `ALTOMANDO…` y `CAMPEON`. Si algún día se quieren de a dos, la idea para equilibrarlo es que cada uno entre
>   con la mitad de los Pokémon que tenga el líder.
> - **Barra de arriba** (pedido del usuario, 22-dic): los FPS se ven como «60 fps», sin el objetivo, y la demora con el
>   amigo («👥 45 ms») con el mismo fondo, transparencia y colores que los FPS: verde hasta 80 ms, rojo desde 300
>   (`web/src/tone.js`).
> - El amigo usa **Android**: juega en esta misma página (Chrome), no en el juego oficial. Hay que adaptar los textos, que
>   hoy hablan solo de iPhone/Safari, y probar en su teléfono.
>   Log de su teléfono (22-dic, en la página del LABORATORIO, no en esta): Chrome 159, app instalada, motor con hilos +
>   OPFS, mismo .zip que el usuario (26 535 archivos, 704 MB), 541 MB de memoria, primer cuadro a los 14,9 s, 48–58 FPS
>   en Ciudad Verde, sin errores. Almacenamiento persistente concedido.
>   **Teclado de la compu** (pedido del usuario, 22-dic: el amigo puede jugar en la PC; siempre los dos en la página):
>   las teclas de Añil en PC, que son las que trae mkxp-z para RGSS1: C/Enter/Espacio = USE, X/Esc/0 del numérico =
>   BACK (en el mapa abre el menú), Z/Shift izq. = ACTION (mantenida corre), Q o Alt = turbo, A S D W = las de Añil.
>   Lo hace `web/src/keyboard.js`: toma las teclas físicas y aprieta los botones de la página; al motor no le llega
>   ninguna directa. En «Emulador» → «🎮 Controles» se cambian y se esconden los botones de la pantalla (se recuerda). F8
>   (captura de pantalla en PC) no hace nada en la web. Probado también dentro del juego, con teclas de verdad: caminar,
>   correr, abrir y cerrar el menú y el turbo.
>
> Revisado en los archivos del juego que pasó el usuario (solo en la sesión, nunca en el repositorio):
> - El .zip dice versión **4.1.1** (`Settings::GAME_VERSION`); en este plan figuraba como 4.14. 450 secciones, 52 plugins.
> - Solo **16 de unos 332** eventos con entrenador están marcados como dobles; además Essentials arma una doble si dos
>   entrenadores te ven a la vez. Por eso la propuesta: con el amigo al lado, los entrenadores con 2 o más Pokémon también
>   se vuelven dobles.
> - Essentials ya sabe pelear con un compañero (`$PokemonGlobal.partner`, lo usa Azul en el Bosque Celeste) manejado por la
>   IA. Hay que reemplazar esa IA por las órdenes del otro teléfono.
> - Cable Club sirve para enviar Pokémon completos (`write_pkmn`/`parse_pkmn`) y la escena de intercambio. Usa `TCPSocket` a
>   un servidor propio de Añil: no se puede desde el navegador. En `009_RNG_Patch` pone `@battleRNG = nil` y después llama a
>   `battleRNG.srand` (en Ruby da NoMethodError): no copiar su sincronización de combate sin revisarla.
> - Azar: hay decenas de `rand`/`sample`/`shuffle` sueltos en el combate y sus plugins. Tienen que salir todos del mismo
>   sorteo en los dos teléfonos, o mandar un solo teléfono.
> - Progreso: los eventos cambian 261 interruptores y 84 variables, y hay 1749 órdenes de self switch, 422 páginas
>   automáticas y 178 paralelas. Algunas variables son de cada jugador o temporales (sexo, etnia, inicial, cursores,
>   coordenadas) y no se comparten.
>
> Dónde se traba el avance: las 8 medallas se dan con `$player.badges[n] = true` en los mapas 42 (0), 57 (1), 56 (2),
> 81 (3), 125 (4), 127 (5), 131 (6) y 182 (7).
>
> **Cómo está hecha la O1** (aprobada por el usuario):
> - `web/src/room.js`: sala con código de 5 letras. Los teléfonos se encuentran con el servicio gratis de PeerJS y después
>   hablan directo por WebRTC. Máximo 2; reconecta solo y recuerda el código. `web/src/online-ui.js`: el cuadro «Jugar de
>   a dos».
> - Con la sala abierta, si la página se recarga (o el teléfono la cierra y se vuelve a abrir antes de 15 min) **vuelve sola a
>   la sala**: `online-sala-activa` en localStorage, que se borra con «Salir de la sala».
> - **Invitación**: «📤 Mandar el código» manda el enlace del Inicio con `#sala=CÓDIGO`. El Inicio muestra «Te invitaron a
>   jugar de a dos» y, al abrir el juego, entra solo a esa sala (también si lo abre desde el ícono).
> - **Si el servidor de PeerJS no responde** (o la red de uno lo bloquea), a los 15 s se buscan además por los servidores
>   del puente, en un canal que sale del código de la sala (PBKDF2). Ahí el que entra manda un canal y una clave nuevos, al
>   azar, y siguen por ese. Sin PeerJS la conexión tarda ~20 s.
> - **Si a uno se le corta sin aviso** (pasa de wifi a datos, un túnel), los dos se dan cuenta a los 9 s y vuelven solos. El
>   que entra manda con su pedido un nombre al azar de su pestaña (`online-quien`, sessionStorage): si vuelve antes de que el
>   que creó la sala note el corte, este lo reconoce y cambia la conexión, en vez de rechazarlo por sala completa. El que creó
>   la sala se anota otra vez en PeerJS con ese nombre como `token`: con otro, el servidor da la sala por ocupada hasta un
>   minuto. Tardan 4 a 14 s con conexión directa y 9 a 19 s por el puente (antes, hasta 95 s).
> - **El puente** (`web/src/bridge.js`), para cuando la red de alguno no permite la conexión directa (algunos datos móviles).
>   Los servidores de reenvío (TURN) que trae PeerJS **ya no existen** (sus nombres no tienen dirección) y los gratis sin
>   cuenta tampoco contestan: se comprobó en el CI el 23-dic-2026. Si en 8 s no conectan directo, los dos se hablan por
>   servidores públicos de mensajes (MQTT por WebSocket): **NATS, HiveMQ, Coreflux y TBMQ**. Cada mensaje va numerado por dos
>   a la vez (los otros quedan de repuesto) y el que recibe descarta el repetido, así que vale el que llega primero, y si uno
>   falla la partida ni se entera. Si un servidor corta, se vuelve a entrar y se repite lo que faltó; si un mensaje no llega, al
>   segundo se pide de nuevo ese. Coreflux y TBMQ van por el puerto 443, el de las páginas comunes, por si la red bloquea los
>   otros. Esos servidores ven las IP y textos cifrados (AES-GCM); el canal y la clave son al azar en cada intento y viajan con
>   el pedido de conexión por el servidor de PeerJS. Son servidores para pruebas, sin garantía: si algún día fallan todos, la
>   salida es un TURN con cuenta propia (gratis: ExpressTURN, Metered) en `ICE`, en `room.js`.
> - **Cómo se eligieron** (26-dic-2026): en una partida de verdad el puente tardaba 700 ms en ir y volver, y de los tres servidores
>   de entonces andaba uno. `web/scripts/puentes.mjs` prueba los que se le digan, desde el CI: al lanzar el workflow, en `puentes`
>   van las direcciones separadas por comas (o «todos»), y no corre nada más. Demora de un jugador a otro, con los dos en
>   Estados Unidos: `demo.nats.io` (Dallas) 26 ms; los de Europa, 130 a 150 (`broker.hivemq.com`, `iot.coreflux.cloud`,
>   `demo.tbmq.io`). Se descartaron `test.mosquitto.org` (caído desde el 24-dic), `public.cloud.shiftr.io` (agrega medio segundo y
>   corta a los 5 minutos), `broker.emqx.io` (después de unos 10 mensajes frena el resto) y `mqtt.eclipseprojects.io` (no
>   responde). El log dice ahora cómo se ve la red desde afuera cuando no se puede conectar directo (`watchDoors`, en `room.js`).
> - Para las pruebas, solo en localhost: `?salas=9000` y `?puente=9001,9002` usan servidores de esta máquina, y `?directo=0`
>   se porta como una red que no deja conectar directo.
> - De la página a Ruby: **buzón** de 64 KB en la memoria del motor (`core-patches/mkxp-z-0003-…`, `web/src/mailbox.js`);
>   Ruby lo lee con `$stdin.sysread`. Ojo: el motor usa WASI **p2** (`stream_read_impl`), no `fd_read` de preview1.
>   De Ruby a la página: líneas `»o` del log, que la página no muestra.
> - `web/compat/online.rb`: manda la posición y dibuja al otro con su acompañante y su nombre. Lo que llega del otro
>   se valida siempre. Lo que viaja es la casilla; lo que el juego dibuja corrido de ella (las escaleras de costado del plugin
>   «Marin Side Stairs», que son 748 en 38 mapas, los saltos y la montura al surfear) va en un campo al final del mensaje,
>   solo cuando hace falta. Una página de una versión anterior lo ignora: por eso no cambió `PROTO`.
> - Al compilar el motor en una sesión: hace falta wasm-opt nuevo (el de emsdk; el de Ubuntu 24.04 no conoce
>   `--no-inline` y falla sin avisar) y un archivo de swap de ~20 GB para el enlace con LTO (pide ~14 GB). Varias
>   bibliotecas vienen de sitios bloqueados: están con el mismo hash en tarballs.nixos.org y en los releases de
>   mesonbuild/wrapdb. El motor así compilado no encuentra solo la biblioteca estándar de Ruby (`require 'set'` falla; el
>   de Actions sí): en el juego de prueba, `$LOAD_PATH.unshift("/Dist/lib/ruby/3.3.0")`.
> - Demora página → juego → página medida con el juego andando: ~12-20 ms conectado (un cuadro), ~230 ms sin conexión (ahí
>   se mira cada 15 cuadros). La primera respuesta tarda 1-14 s porque incluye el arranque: no sirve como medida (la
>   prueba automática la usaba y daba ❌; ahora usa `window.__onlineMeasure`). Ojo: el trabajo «Prueba automática» queda
>   en verde aunque haya ❌: **leer siempre el RESUMEN** antes de publicar.
> - Probado en la sesión con los scripts de Añil y gráficos inventados (nada de eso está en el repositorio): dos páginas
>   conectadas, cada una ve al otro, su nombre y su Pokémon en la casilla correcta.
> - El CI tiene la **«Prueba de la sala cooperativa»** (`web/scripts/sala.mjs`) con los servicios de verdad (la red de las
>   sesiones no deja pasar WebSocket): Chromium y WebKit, un tercero rechazado, volver solo después de recargar y el puente,
>   servidor por servidor. Al publicar corre además la **«Prueba de la página publicada»** (`web/scripts/publicada.mjs`): dos
>   navegadores en la dirección real, con el juego de prueba andando. Quedan en verde aunque haya ❌: leer su RESUMEN.
> - En las ramas corre también la **«Prueba a distancia»** (`web/scripts/lejos.mjs`): dos parejas de máquinas de Actions, cada
>   una en su red, juegan de a dos con los servicios de verdad: una como venga (directo si se puede) y otra solo por el puente.
>   El 23-dic-2026, 10 minutos cada una: 4800 de 4800 líneas las dos, sin cortes, 30 ms directo y 274 ms por el puente (se
>   elige cuánto con `minutos` al lanzar el workflow). Con `safari` marcado, otra pareja usa el Safari de una Mac: **todavía no
>   se pudo correr**: ni el 23 ni el 24-dic hubo una libre (`mac`: `macos-latest`, `macos-26-intel` y `macos-15-intel`).
>   Safari de verdad en el modo de a dos lo probó la primera partida de los dos (iPhone con Chrome en una PC: directa, sin un
>   corte). Falta verlo por el puente (sí con su motor, WebKit, en Linux).
> - Un push hecho desde la sesión no inicia Actions: hay que lanzar el workflow a mano (también para `main`).
>
> **Cómo están hechas la O2 y la O3**:
> - **Protocolo 2** (`PROTO` en `online.rb`): los dos tienen que tener la misma versión de la página y del juego; si no, sale
>   un aviso y no se ofrece nada. Mensajes: `H` (versión, nombre, id, medallas), `P` (posición y qué está haciendo), `M`
>   (nombre del mapa), `T …` (intercambio).
> - **Colisión** (`online.rb`): la casilla del amigo está ocupada para el jugador. Si los dos quedan en la misma casilla
>   (los dos entraron a la vez, o uno apareció ahí), se puede salir. No frena a los personajes del juego.
> - **Hablarle**: mirando al amigo, el botón A abre «Intercambiar Pokémon».
> - **Intercambio** (`online-trade.rb`): cada uno elige, los dos ven los dos Pokémon y confirman. No usa los archivos
>   de Cable Club (su `RecordWriter#escape!` rompe textos con comas): escritor propio (`pack`/`unpack`), y al recibir
>   se arma un Pokémon nuevo dato por dato (nunca `Marshal.load` de lo que manda el otro). Ida y vuelta idéntica en
>   1519 de 1519 especies y formas. **Para no perder ni duplicar** decide uno solo, el que invitó: con los dos «ok»
>   hace su parte, guarda la partida con el aviso «done» pendiente adentro y recién ahí avisa. Si el aviso no llega
>   (corte, cierre de golpe), lo repite cada vez que se encuentran hasta que el otro lo aplicó y pudo guardar («ack»).
>   Probado con dos juegos sin pantalla, cortes, cierres de golpe y guardados que fallan en momentos al azar; las tres
>   fallas puestas a propósito se detectan. En el motor real, con las pantallas del juego, un robot apretando botones
>   y la página recargándose o sin red en los peores momentos (casi dos horas entre todas las maratones): ningún
>   Pokémon perdido ni repetido. «Ver el de X» muestra una copia: en esa pantalla se puede cambiar el orden de los
>   movimientos, y lo que llega tiene que ser lo que salió.
> - **Traba de gimnasios** (`online-gyms.rb`), solo en una partida que ya jugó de a dos: para desafiar un gimnasio, el otro
>   tiene que haber ganado todos los anteriores y hay que estar conectados. Jugando solo se puede ganar únicamente un
>   gimnasio que el otro ya ganó (el que quedó atrás lo alcanza cuando quiera). La Liga cuenta como un gimnasio más (pide
>   las 8 medallas del otro). Lo que se frena es el evento que da la medalla (`$player.badges[n]=true`), no la puerta; un
>   mensaje explica qué falta. Con 7 días sin jugar juntos se puede sacar la traba. Una partida que nunca se conectó juega
>   como siempre.
> - **Probado después, en el motor real**: Misty no acepta el desafío mientras al amigo le falta la medalla de Brock, y lo
>   acepta apenas la gana; con versiones distintas de la página, los dos ven el aviso y el combate es individual.
> - En Añil no hay mapas unidos por el borde (`map_connections.dat` está vacío): siempre se pasa por una entrada. No hay que
>   probar colisión entre mapas.
>
> **Cómo está hecha la O4** (`online-state.rb`: copiar y comparar el estado; `online-duo.rb`: el combate; protocolo 4):
> - **Cuándo se pelea de a dos**: el entrenador tiene 2 o más Pokémon y el amigo está al lado (3 casillas o menos). Si no está
>   al lado pero **se lo ve en la pantalla**, el entrenador lo espera, y a él le sale un cartel arriba («¡X te espera para
>   pelear! Ponte a su lado.»). Los de 1 Pokémon, los salvajes, los líderes y la Liga son individuales. En los que el juego ya
>   hace dobles se lo espera esté donde esté. Con B se puede pelear sin él (pregunta antes, por si fue un toque de más). Si a
>   los dos los desafían a la vez, se pelea primero el del número más chico, estén o no al lado (ninguno puede caminar); si
>   era el mismo entrenador, no se repite.
> - Los dos teléfonos corren **el mismo combate**, desde el mismo lado y con el mismo dado (se renueva en cada turno). Viajan
>   solo las decisiones: órdenes, quién entra, a quién se revive y, después de la experiencia, cómo quedaron los de cada
>   uno. La IA de los rivales corre solo en el teléfono del desafiado. El combate lo arma el juego (`TrainerBattle.start_core`);
>   solo se cambian el equipo y la clase del combate (`Fight`, con las reglas del juego y otras respuestas a «quién decide»).
> - En cada turno se comparan los dos combates (un número calculado con todo el estado). Si no coinciden, el desafiado manda
>   el combate entero, el otro lo copia y elige de nuevo.
> - **Cortes**: lo que se dicen va numerado; al volver la conexión se sigue desde donde quedó. Si el otro no vuelve, el botón
>   B pregunta si seguir sin él y sus Pokémon los maneja la IA.
> - **Ganar vale para los dos**: cada uno cobra, gana su experiencia y evoluciona en su partida. Al que se sumó, ese
>   entrenador le queda vencido en el momento si es de los comunes (su evento solo habla, pelea y queda vencido: 239 de 319,
>   `Duo.common?`). Si hace algo más —una escena de la historia, un premio—, se anota en la partida (`saved["beaten"]`: mapa,
>   tipo y nombre) y cuando lo desafía ve la escena y recibe lo suyo sin pelear. Se anota sin el evento porque 17 combates de
>   la historia se disparan desde varias casillas, cada una con el suyo (Menio en el puente de Ciudad Celeste, los rivales).
>   Si pierden, cada uno vuelve a su Centro Pokémon.
> - **Modos distintos** (protocolo 4): también se pelea de a dos en modo aleatorio, y aunque uno juegue «sin grindeo» y el otro
>   no. En modo aleatorio las habilidades, los tipos y los movimientos salen de los sorteos de cada partida: cada Pokémon viaja
>   con los suyos ya puestos, y los del rival son los de quien fue desafiado. Lo que cada uno aprende o evoluciona se decide en
>   su partida y al otro le llega el resultado.
> - Si un combate de entrenador va solo, el log dice por qué («combate: va solo (…)»), y también cuándo se espera o se llama al
>   otro.
> - **Lecciones**: `Zlib::Inflate#inflate` con bloque traba el motor WASM (usar `<<`). `Pokemon#level` puede estar sin
>   calcular justo después de cambiar la experiencia. El orden del segundo entrenador de cada lado lo calcula mal la IA
>   avanzada del juego: se rehace en `pbSetUpSides`.
> - **Probado**: sin pantalla, con los scripts de Añil, más de 200 combates al azar comparados turno por turno, sin
>   diferencias; 60 con cortes y desajustes a propósito; 78 en que uno se va. En el motor real, con dos páginas, los mapas del
>   juego y un entrenador de la Ruta 3: ganar, perder, evolucionar, los dos desafiados a la vez, corte de conexión en
>   pleno combate, uno que recarga la página, y el que ya estaba vencido. Brock, de a uno.
> - **Arreglado después** (las encontraron las pruebas largas):
>   - Evolucionar en pleno combate («010_Evo en combate») le crea al Pokémon objetos de movimiento nuevos: la orden ya elegida
>     apuntaba al viejo y los PP se descontaban solo en el teléfono del dueño. Ahora `pbGainExp` vuelve a enlazar la orden.
>   - Si a uno le terminaba el combate un turno antes, el otro tiraba ese aviso por viejo y esperaba para siempre (hasta B).
>   - Una orden imposible del otro teléfono (objetivo u objeto que no corresponde) se rechaza al llegar.
>
> **Cómo está hecha la décima tanda** (pedidos del usuario del 23-dic-2026):
> - **Combates amistosos** (`online-duel.rb`): mirando al amigo, A → «Combate amistoso»: individual o doble, con los niveles de
>   cada uno o todos al 50, y el otro acepta o no. Lo pidió para jugar nuzlocke sin perder nada: pelean **copias** curadas de los
>   dos equipos, armadas en los dos teléfonos, y el combate no es de los «de verdad» (`internalBattle = false`), así que los
>   Pokémon, la experiencia, los objetos y el dinero quedan como estaban. El modo desafío (nuzlocke) se apaga mientras dura y
>   después se repone todo: vidas, puntos y contadores.
>   Cada teléfono lo corre **desde su lado** (cada uno se ve abajo) con el mismo dado y el mismo orden interno: al que se suma, la
>   lista de luchadores (`Mirror`) y el resumen de cada turno (`State.flip`) se le dan vuelta. Rendirse es la pregunta del
>   juego. Si se corta y el otro no vuelve, termina sin resultado.
> - **Chat** (`chat.js`): el botón 💬 de arriba (tecla T en la compu) abre el historial, para leer y escribir. Lo que llega con el
>   chat cerrado sale un rato sobre el juego en letra chica, y los toques lo atraviesan. Va por la sala, sin pasar por el
>   juego: funciona también en la pantalla de título. Lo escrito sin conexión llega cuando vuelve, una sola vez. El historial (200
>   mensajes) queda en `online-chat` de cada uno; al log solo va que llegó un mensaje, no lo que dice.
> - **«Emulador» → «🎮 Controles»** (`controls.js`): cambiar las teclas (`online-teclas`), los botones del mando
>   (`online-mando`), el tamaño de los botones de la pantalla (`online-tamanos`, uno para el teléfono parado y otro acostado) y
>   esconderlos o mostrarlos (`online-teclado`). Dar una tecla que ya usaba otra acción las intercambia. **El mando ya no lo lee
>   el motor** sino la página (`gamepad.js`), para poder cambiarle los botones; de paso, Start y el gatillo derecho abren el menú
>   del juego.
> - **Dinero** (`online.rb`, `RICHER`): los entrenadores pagan el doble con menos de tres medallas y la mitad más con tres o más.
>   Con eso el premio típico del principio pasa de unos $600–1000 a unos $1300–2000 (una Poké Ball cuesta $200 y una Super Ball
>   $600). Es para el que gana, también jugando solo; no toca lo que se pierde.
> - **Combates juntos en nuzlocke** (`State::Guest`, `Duo.after`): la muerte permanente es de la partida de cada uno
>   (`@anil_own[:mortal]`), y cada uno gasta vidas solo por los suyos. Antes, en el teléfono del otro, un Pokémon que se debilitaba
>   megaevolucionado volvía con algún punto de vida (el juego recalcula sus características) y el combate se corregía en cada
>   turno. Al corregir, las muertes y las vidas se recuentan (`load_snapshot`). Si ganan pero a uno se le murió el equipo entero,
>   pasa lo del juego: sigue con los de la PC o pierde el desafío (`start_again`). Un Pokémon muerto no se puede intercambiar.
>   Ojo: con «permalocke» el juego descuenta dos vidas por cada caído, una al caer y otra al final del combate
>   (`permalocke_remove_fainted`); es así también jugando solo.
> - **Probado**: sin pantalla, con los scripts de Añil, más de 200 amistosos y 60 combates juntos en modo aleatorio, con cortes y
>   modos distintos, sin una diferencia entre los dos. En el motor real, con dos páginas: amistosos individual y doble de punta a
>   punta (los equipos quedaron igual), combates juntos con los dos en modo aleatorio, y el mando, las teclas cambiadas y el chat
>   encima del juego. La prueba de la sala del CI manda mensajes con cortes y recorre «Controles» en Chrome y en WebKit (como un
>   iPhone parado y acostado). Juntos en nuzlocke: 138 combates sin pantalla (uno o los dos con muerte permanente, con y sin
>   «permalocke», con cortes y desajustes a propósito, y con uno que pierde el equipo entero) y 17 en el motor real (10 de
>   ellos también en modo aleatorio), con las muertes y las vidas iguales en los dos; en uno, el que perdió el equipo entero
>   sacó otro de la PC y la escena siguió. Y un amistoso con el nuzlocke puesto: equipo, vidas y muertos quedaron igual.
>
> **Cómo está hecha la undécima tanda** (lo que eligió el usuario el 23-dic-2026: «regalar objetos y dinero», «mostrar dónde
> está mi amigo en el mapa» y «mirar el combate del otro en vivo»; protocolo 5, `zz-anil-web.rb` v16):
> - **Regalos** (`online-gift.rb`): mirando al amigo, A → «Regalar algo». Sin tope: todo lo que uno tenga, menos objetos clave y
>   MO. El dinero sube de a 100 hasta 5.000, de a 1.000 hasta 10.000, de a 10.000 hasta 100.000, y así (`Gift.step`). El otro no
>   acepta nada: le llega apenas queda libre en el mapa. Va con acuse y queda anotado en la partida hasta que el otro confirma
>   que lo guardó (`Delivery`, lo mismo que cierra los intercambios): con cortes o cerrando la página no se pierde ni se repite.
> - **El amigo en el mapa de la región** (`online-map.rb`): figura y nombre en violeta, y se mueve mientras se mira. Vale para el
>   mapa del menú que viaja a los Centros Pokémon: se elige a mano el más cercano al amigo.
> - **Mirar en vivo** (`online-watch.rb`): se entra hablándole al amigo mientras pelea, o con el 👁 de arriba (tecla V en la compu),
>   que aparece solo si él está en un combate que se puede mirar; en los importantes sale además un cartel. Se sale con B.
>   No se repite el combate: el que pelea manda cada pedido que el combate le hace a su pantalla con lo que cambió desde el
>   anterior, y el que mira tiene un combate de adorno que copia eso y le pide lo mismo a la suya. El que pelea nunca espera, y
>   al que mira no le cambia nada en su partida (ni la Pokédex: `State.as_told`). Si se atrasa, apura las animaciones o salta al
>   turno más nuevo. Costo para el que pelea: unos 5 ms por paso (no por cuadro) y nada si no lo miran.
>   Lo que se elige en los menús (mochila, equipo) no se ve: dice «X está mirando su equipo…».
> - **Un arreglo de los combates de a dos y amistosos**: si la conexión se cortaba justo en el último turno, el «bye» del que
>   terminó podía llegar antes que su última orden, y al otro el combate le quedaba «sin resultado». Ahora el «bye» dice cuántos
>   mensajes mandó, y lo que falta se pide (`Link#told_bye`).
> - **Probado**: sin pantalla, comparando en cada paso el combate y **todos los dibujos** de las dos pantallas: cientos de
>   combates (salvajes, entrenadores, dobles, líderes y jefes con guion, modo aleatorio, nuzlocke, evoluciones en medio), con
>   cortes, celular lento, la página tapada y entrando y saliendo; y el combate del que pelea es idéntico lo miren o no. En el
>   motor real, con dos páginas: líder, salvaje, doble y con guion.
>
> **Cómo se prueba el modo de a dos en una sesión, sin teléfonos** (las herramientas no están acá: usan los datos del juego que
> mandó el usuario —`Data.zip`, `PBS.zip`, `Game.ini`, `mkxp.json`—; si hacen falta, pedírselos):
> - *La conexión*: ver `?salas`, `?puente` y `?directo` en la O1. El servidor del puente, para probar, es un MQTT 3.1.1 mínimo
>   (paquetes `ws` y `mqtt-packet` de npm): sirve para ponerle demora, partir o juntar paquetes, perder mensajes o no contestar.
> - *En el motor real*: un .zip con ese `Data/`, gráficos inventados con los nombres que pide el juego y, en `Scripts.rxdata`,
>   antes del último script, uno de prueba que arranca en un mapa con un equipo dado y contesta los menús solo (sirve para una
>   maratón de combates contra entrenadores al azar). Dos páginas de Chromium (`--use-angle=swiftshader
>   --enable-unsafe-swiftshader`) con `web/dist` servido con COOP/COEP y el motor en `cores/threaded/`. Servidor de salas propio:
>   paquete `peer` de npm en el puerto 9000 y `play.html?salas=9000`.
> - *Sin pantalla*, para probar mucho y rápido: los scripts de Añil en Ruby de escritorio con un RGSS mínimo de mentira, dos
>   juegos en el mismo proceso, equipos al azar, cortes y desajustes a propósito.
> - En los dos casos se compara `AnilOnline::State.digest` de los dos juegos en cada turno.
>
> Etapas:
> 1. **O1 — Conexión y verse**: publicada.
> 2. **O2 — Colisión e intercambios**: publicada.
> 3. **O3 — Traba de gimnasios** según las medallas de los dos: publicada.
> 4. **O4 — Dobles juntos**: publicada (ver «Cómo está hecha la O4»).
> 5. **O5 — Pulido**: publicada. En la sala, ayuda plegada («¿Cómo se juega de a dos?») cuando están conectados, y «Salir de
>    la sala» y «Cerrar» siempre a la vista con el teléfono acostado. Traba jugando (arriba). Vuelta sola a la sala y puente.
>    Probado en el motor real con los datos del juego: maratón de 58 combates juntos (637 turnos) sin una sola diferencia, 11
>    con evoluciones en pleno combate y 10 por el puente con 500 ms de demora; dos parejas de robots recorriendo mapas al azar
>    y apretando botones, con cortes de conexión (también en medio de un combate: sigue donde estaba); y el camino de verdad: título, partida nueva, introducción, guardar, recargar
>    y continuar, siempre con la sala conectada. La introducción no cuenta como partida abierta (`AnilOnline.in_game?`): sus
>    mapas hacen de menú y los dos están parados en la misma casilla.
>    Los 27 combates importantes de la historia (rivales, Atlas, Giovanni…), de a dos y con su guion, iguales en los dos juegos.
>    Dos robots que siguen la historia juntos: del Bosque Verde a la Medalla Roca (Brock, cada uno el suyo), Ruta 3, Monte Moon,
>    el rival y el puente de Ciudad Celeste, la escena de Misty en la Ruta 21 y su gimnasio (cada uno su combate), sin
>    correcciones ni errores.
>    **La pantalla no se apaga** mientras la sala está abierta (`stay-awake.js`): esperando al otro se pasan ratos sin tocarla, y
>    si el teléfono se bloquea se corta la conexión. El motor ya lo pedía, pero una sola vez, al arrancar: el navegador lo
>    suelta al salir de la página, y Safari solo lo da en respuesta a un toque.
>
> ---
> **Todo lo que sigue es la historia heredada del laboratorio y del original**: donde dice «este repositorio», «lab»,
> `lab/` o `lab-…`, habla de `anil-web-lab`. El motor, las lecciones y las reglas de la sección 0 siguen valiendo.
>
> **LABORATORIO (`PacherAgustin/anil-web-lab`)**: copia de Añil Web solo para optimizaciones de
> rendimiento. URL: **https://pacheragustin.github.io/anil-web-lab/** (el original, que no se toca:
> https://pacheragustin.github.io/Anil-web/). Todo lo que guarda lleva el prefijo «lab» (carpeta `lab/` de OPFS,
> `lab-…` en IndexedDB/localStorage, service worker `lab-coi-serviceworker.min.js`): no toca el juego ni las
> partidas del original, que está en el mismo dominio. Cartel «LAB» en el Inicio (en el juego ya no: ver abajo,
> versión 1.0).
> **Modo autónomo** (solo en este repositorio, reemplaza la regla 1 «una etapa por vez»): se trabaja de corrido
> y se anota cada decisión y cada experimento (hipótesis, cambio, medición antes/después, conservado o
> descartado) en [OPTIMIZACIONES.md](OPTIMIZACIONES.md). Experimentos en ramas `claude/**`; a `main` solo pasa lo
> que midió mejor y no rompió la prueba automática. Tag `lab-base` = preparación sin optimizaciones (commit
> `2d01de8`; el tag no se pudo crear desde la sesión, es opcional).
>
> **VERSIÓN 1.0 (ESTABLE) — 21-dic-2026** (pedido del usuario: «Convierte esta versión del emulador en la versión
> final estable»). `web/src/version.js` (`Añil Web LAB 1.0 (estable)`, también `package.json` 1.0.0); se ve en el
> menú «Emulador», en el Inicio («Versión») y en el log (`Versión: …`). (En Añil Online es la v1.0.0.0, y desde ahí se
> cuenta: ver arriba.) Es la versión de referencia: de acá en
> adelante, cambios solo si el usuario los pide. Con esta versión, también pedido por el usuario:
> - **Mientras se juega, arriba solo el botón «Emulador» y los FPS**: sin el cartel «LAB», sin el botón «Log» y
>   **sin la ✕** (el botón «Emulador» está donde estaba la ✕, arriba a la izquierda, con los FPS al lado).
> - **Menú «Emulador»** (`#emumenu`, `web/play.html` / `web/src/play.js` / `web/src/play.css`): «📋 Log» (el panel de
>   siempre, con «Actualizar», «Copiar log» y «Cerrar»), la versión (página, commit del sitio y fecha, mkxp-z,
>   RetroArch y motor), «🏠 Ir al menú principal» (al Inicio; con el juego andando pregunta antes, porque lo que no
>   se guardó en el juego se pierde) y «Cerrar» (o tocar afuera del cuadro). El juego no se pausa con el menú
>   abierto (como el panel del log). **Mantener apretados los FPS ya no abre nada.** Con un error de carga el log
>   sigue abriéndose con «📋 Ver el log» y desde los avisos.
> - Prueba automática: barra solo con «Emulador» (arriba a la izquierda) y FPS; el menú abre y cierra («Cerrar» y
>   tocar afuera); «📋 Log» abre el log y «Copiar log» copia; la versión dice «1.0 (estable)», el sitio y RetroArch;
>   mantener los FPS 2,5 s no abre nada; «🏠 Ir al menú principal» pregunta (Cancelar se queda) y va al Inicio.
>
> **Estado del laboratorio (21-dic-2026): rondas 1 a 5** (la 3, con logs del iPhone: arreglo de `tiles` para los
> tiles de eventos, oscuridad del Túnel Roca ~2 veces más rápida con `oscuro=1`, y más detalle en los tirones; la 4,
> con el log de la partida del usuario en el Túnel Roca: **los tirones de 1-2 s al aparecer salvajes eran el
> randomizer** sorteando movimientos — `aleatorio=1`, mismo sorteo, ~140 veces menos — y mapas con muchos eventos
> (Ciudad Celeste, Túnel Roca) −14/16 % de Ruby con `eventos=1`, mismo resultado; la 5, con el log de Ciudad
> Celeste: menús — página de datos de la Pokédex ~6 veces más rápida con `pokedex=1`, imágenes y sonidos que ya se
> buscaron sin ir al disco con `rutas=1`, mochila sin redibujar lo que no cambió con `mochila=1` (mover el cursor
> 141-155 → 37-46 ms; abrir el equipo 1261 → ~580 ms), el **randomizer con todas las especies** pedido por el
> usuario (`especies=1`, cambia el juego) y el **arreglo del sonido mudo al volver de otra app**, sin interruptor).
> En `main`:
> caché de imágenes (`img=4`), limpieza rápida en RPG::Cache.clear (`gc=rapida`), precalentar efectos (`pre=1`),
> **guardar el tileset y los autotiles del mapa anterior (`tiles=1`, ronda 2, medido con Añil real: volver a un
> mapa por una puerta 554 → ≤169 ms)**, `oscuro=1`, `eventos=1`, `aleatorio=1`, `pokedex=1`, `rutas=1`,
> `mochila=1`, `especies=1` y, opcional y apagado, el motor «rápido» (`nucleo=rapido`). El log descuenta
> los fundidos (`Graphics.transition`) de los tirones y anota las limpiezas de memoria en la línea de FPS
> («GC N (completas M)»). Interruptores en el panel «🧪 Laboratorio» de play.html o con `?lab=…`; «como antes» =
> `?lab=gc:full,img:0,pre:0,tiles:0,oscuro:0,eventos:0,aleatorio:0,pokedex:0,rutas:0,mochila:0,especies:0`.
> Banco dentro del motor: `?game=prueba&lab=banco:1`. Actions y Pages ya
> corren (el usuario los activó). El usuario **todavía no quiere llevar nada al original** («quiero dejar todo
> pulido primero»). Falta del lado del usuario: crear el tag `lab-base` (el proxy de la sesión no
> deja subir tags) y comparar en el iPhone. Detalle en OPTIMIZACIONES.md. Los archivos de Añil que pasó el usuario
> se usaron solo dentro de la sesión (nunca en el repositorio ni en la página) y se borraron al terminar.
>
> **Partidas guardadas: exportar / importar un .zip** (pedido del usuario, 21-dic-2026; solo en el laboratorio):
> antes de jugar, debajo de «▶ Jugar», el botón **«💾 Partidas guardadas: exportar / importar (.zip)»** abre
> «📤 Exportar mis partidas (.zip)» (arma el .zip con la carpeta `saves/` al abrir el botón y abre la hoja de
> compartir de iOS → «Guardar en Archivos»; si el navegador no comparte, se descarga), «📥 Importar partidas desde un
> .zip» (pide confirmación, guarda antes las partidas de ahora en `respaldo-previo.zip` y escribe las del .zip) y
> «↩ Volver a las partidas de antes de importar». Usa `web/src/backup.js` (el mismo formato que «Guardar mis partidas
> en Archivos» del Inicio y que la página original: `saves/…` + `anil-respaldo.json`). **No está en la barra de
> arriba** (el usuario pidió sacar de ahí «Respaldar» e «Importar» en la Etapa 4). Los archivos se copian tal cual: no
> cambia el formato de las partidas. Si el motor ya estaba andando (pantalla de error), la importación se aplica al
> recargar. La pantalla de antes de jugar ahora se desplaza si no entra (teléfono horizontal con los paneles abiertos).
> Prueba automática (app limpia con el .zip subido): exportar trae la partida; importar el .zip de antes →
> «Arranques: 2» (sin importar sería 3); importar otra vez y «↩» → «Arranques: 3».
>
> **Al empezar cada sesión: leer este archivo completo primero.**
> Estado actual: **Etapa 5 (retoques finales) cerrada el 20-dic-2026** (el usuario: «se ve bien»; «se ve bien la
> pantalla de carga»). **Las 5 etapas del plan están terminadas.** (En el laboratorio, desde la versión 1.0: barra
> de arriba solo con «Emulador» y los FPS, y el log en el menú «Emulador»; ver arriba.) Carga con «Cargando.»
> «Cargando..» «Cargando...». Ver «Etapa 5 —
> hecho» (sección 5) y la sección 6 (qué queda, solo si el usuario lo pide).
> URL: **https://pacheragustin.github.io/Anil-web/** → «🎮 Mi juego».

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

> **Cambio de plan (18-dic-2026, pedido del usuario):** se dejó de buscar la descarga completa de Essentials
> (el repo oficial `Maruno17/pokemon-essentials` solo trae scripts, PBS y fuentes; no gráficos ni mapas) y
> **las Etapas 2 y 3 se unieron**: la prioridad es que el usuario suba su **Añil v4.14 (.zip, 604 MB)** desde
> el iPhone y lo arranque con el motor con hilos. Ver "Etapas 2+3 — hecho" en la sección 5.

### Etapa 2 — Essentials (unida a la 3)
- Probar con **Pokémon Essentials v21.1 limpio** (o la versión que use Añil) — se descarga
  en el CI desde su fuente pública si está disponible, si no, lo subís vos por la misma vía que Añil.
- `anil-web-compat.rb` (preload): `win32_wrap.rb` de mkxp-z + stubs de Win32API faltantes
  (GetAsyncKeyState, GetPrivateProfileString, ShowCursor, GetSystemMetrics, MessageBox…),
  `HTTPLite` falso, etc.
- Medir rendimiento y memoria en el iPhone.

### Etapa 3 — Añil (unida a la 2; cerradas las dos el 19-dic-2026)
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
- **Ya hecho en las etapas 2+3**: cruceta en "+" que deja deslizar entre direcciones, A, B, «Menú», «Correr»,
  ⏩ (turbo de Añil: x1/x2/x3 con su propio cartel) y W A S D; multitáctil (eventos de puntero), sin zoom ni
  selección, zonas seguras (notch) y vertical con las teclas en una fila (no hace falta el aviso "Girá el
  teléfono": en vertical se juega).
- **Pedidos del usuario (19-dic-2026)**: los botones le gustan como están, salvo: quitar «Correr» (B mantenido
  ya corre), A y B «un poquito más grandes, no mucho», y quitar «Respaldar» e «Importar». **No quiere mando
  Bluetooth.** No pidió poder mover los botones (no se hace salvo que lo pida).
- **Hecho en la Etapa 4** (ver la sección 5): lo pedido + app en la pantalla de inicio (pantalla completa).
- **Cerrada el 19-dic-2026**: el usuario confirmó botones, FPS de colores y pantalla completa (app de la
  pantalla de inicio, con almacenamiento persistente). Vibración leve: pregunta pendiente para la Etapa 5.

### Etapa 5 — Retoques finales
- Tamaño/posición/estilo en iPhone 14 Plus (926×428 pt en horizontal; notch a un costado).
- **Pedido del usuario (19-dic-2026)**: al final de la Etapa 5 quitar de la pantalla del juego el texto
  «threaded + OPFS» y el botón «Log» (ya no los va a necesitar). Propuesta para no quedarse sin diagnóstico
  si algo falla más adelante: dejar una forma escondida de abrir el log (p. ej. mantener apretado el
  contador de FPS 2 s). Preguntarle también si quiere quitar los MB de memoria de arriba.
- **Respuestas del usuario (19-dic-2026)**, ver la sección 6: sin vibración; quitar «threaded + OPFS», los MB
  de memoria y el botón «Log»; el log se abre manteniendo apretado los FPS, bien escondido; el resto del HUD
  queda como está.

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
11. **Rendimiento: medir dentro del motor antes de publicar** (compatibilidad v10). Un banco local con un
    motor falso cuenta llamadas, pero no dice cuánto cuestan: una llamada simple al motor (`Sprite#x=`) cuesta
    ~0,25–0,5 µs en el navegador, igual o menos que unas pocas instrucciones de Ruby en WebAssembly. Lo que
    pesa en el mapa es el Ruby del juego; lo que ayuda es hacer menos trabajo de Ruby (como los tiles:
    5,01 → 0,72 ms), no envolver métodos del motor. Agregar siempre al juego de prueba una medición con y
    sin el cambio (como `Tiles rápidos: … original X ms, rápido Y ms`).

### Etapas 2+3 — hecho (primera versión, rama `claude/epic-babbage-cmr7xa` → `main`)
- **«🎮 Mi juego»** (`play.html?v=threaded`): si no hay juego, botón **«📦 Elegir el .zip del juego»** (app Archivos).
  - `web/src/unzip-worker.js`: descomprime en un Worker con **zip.js 2.27.0** (BSD-3) leyendo el .zip en tramos de
    8 MB (no lo carga entero) y escribiendo cada archivo en **OPFS `game/`** con `createSyncAccessHandle`.
    Busca la carpeta menos profunda con `Game.ini` (o `mkxp.json`) y la usa como raíz; saltea `.exe`, `.dll`,
    `__MACOSX`, `.DS_Store`. Avisa si hay nombres con acentos/ñ. Pide `wakeLock` (pantalla encendida) y
    `storage.persist()`. Barra de progreso con MB y tiempo restante.
  - `web/src/game-store.js`: `anil-game.json` en OPFS (título, entrada, archivos, MB) se escribe **solo si la
    descompresión terminó bien** → si se corta, al volver pide el .zip otra vez. «Cambiar de juego» borra `game/`
    y el marcador; **las partidas (`saves/`) no se tocan**.
  - El motor abre `/anil/opfs/game/Game.ini` (el core monta la carpeta; `valid_extensions` incluye `ini|json`).
  - Medido en local (Chromium, sin motor): .zip falso de 601 MB / 1 135 archivos → **7,4 s**; 12 000 archivos
    chicos (34 MB) → 27 s (el costo es por archivo). En el iPhone va a tardar más: falta medirlo.
- **Script de compatibilidad `web/compat/zz-anil-web.rb`** (precarga): la página lo copia a
  `system/mkxp-z/Scripts/Preload/` en OPFS y lo activa con la opción del core
  `mkxp-z_preload-<nombre en hex>` = `enabled` (el core lista esa carpeta; `win32_wrap.rb` y `kgl2_wrap.rb`
  vienen activados por defecto; el nombre "zz-" hace que corra después de `win32_wrap.rb`). Contiene:
  - `HTTPLite` falso (lanza "Sin conexión"; Essentials lo atrapa con `rescue`).
  - Win32API extra: `GetPrivateProfileString(A/W)` (lee el Game.ini del juego), `WritePrivateProfileString`,
    `GetTickCount`, `QueryPerformanceCounter/Frequency`, `Sleep` (no bloquea), idioma = español,
    `MultiByteToWideChar`/`WideCharToMultiByte` (UTF-8↔UTF-16), `GetSystemMetrics`, `MessageBox(A/W)` (al log),
    ventana (`GetForegroundWindow`, `FindWindow`, `GetWindowRect`, `SetWindowPos`… sin efecto),
    `GetUserName`, `ShellExecute` (al log). Lo no imitado devuelve 0 y se anota una vez (`win32_wrap`).
  - `[anil-web] FPS …` en el log cada 10 s (FPS reales del juego).
- **Cuadros de mensaje del juego en pantalla**: mkxp-z libretro no muestra `print`/`msgbox` (solo escribe
  `[mkxp-z msgbox] …` en el log, ahí salen también los errores de scripts de Essentials) → la página los muestra.
- **Memoria**: `Memoria wasm: N MB` en el log cada vez que sube, y en la barra de arriba.
- `?debug=1` activa `$DEBUG` (core option `mkxp-z_debug`; Essentials recompila los PBS si son más nuevos).
- Juego de prueba de la Etapa 1: ahora en `play.html?v=threaded&game=prueba` (también verifica la precarga,
  `GetPrivateProfileString` y el `HTTPLite` falso).
- CI: el workflow corre también en ramas `claude/**` (compila y prueba, **sin publicar**). La prueba automática
  arma un .zip del juego de prueba "como lo sube el usuario" (con carpeta adentro y un `Game.exe` falso), lo sube
  con el botón, y verifica que arranque desde OPFS y que persista la partida.
- Revisado en el código de mkxp-z (`src/core.cpp`, `binding-sandbox/wasi.cpp`, `src/config.cpp`):
  - Los nombres de archivo **no distinguen mayúsculas** (`pathCache`, activado por defecto) → OK para juegos
    hechos en Windows.
  - Un `mkxp.json` **sin** `syntaxTransform` usa 0 (Ruby 3 puro); solo sin `mkxp.json` se usa el modo 1.8.
  - Las partidas van a `saves/mkxp-z/Saves/<título del juego>/` (OPFS) y esa carpeta también se monta sobre
    `/Game`, así que lo que el juego escriba "en su carpeta" va ahí y no toca los archivos descomprimidos.
  - Essentials v21.1 (scripts oficiales) **no usa Win32API**; la red solo en `pbPostData`/`pbDownloadData`.

- **Primera prueba con Añil v4.14 en el iPhone** (19-dic, sitio `ce1e683`): .zip de 604 MB → **26 535 archivos,
  704 MB, descomprimido en ~16 s** ✅; título «Pokémon Añil 4.0», entrada `Game.ini`; el motor arrancó
  (WebGL2/GLES3, memoria 128 MB) pero **se quedó en «Loading path cache...»** con pantalla negra.
  - **Causa** (leyendo el código de WasmFS 4.0.8 `opfs_backend.cpp` / `libwasmfs_opfs.js` y de RetroArch
    `vfs_implementation.c`): con OPFS cada archivo que el motor consulta o abre es una operación **asíncrona**
    (`getChild` → `getFileHandle`, `stat` → `getFile().size`, abrir en solo lectura → `getFile()` y cada lectura →
    `blob.slice().arrayBuffer()`). El `pathCache` de mkxp-z hace `PHYSFS_stat` de **cada** archivo del juego →
    26 535 × varias operaciones asíncronas = minutos.
  - **Arreglo** (sin tocar el motor): el .zip ya no se descomprime en archivos sueltos sino que se copia a
    **OPFS `game.mkxpz`, un zip SIN compresión** con la carpeta raíz quitada (cabeceras escritas por nosotros,
    CRC del .zip original, nombres UTF-8). El core monta archivos `.mkxpz` con PhysFS: el índice (directorio central)
    se arma en memoria y cada archivo del juego se lee dentro del mismo archivo (lecturas con el búfer de stdio).
    Es como ya corría el juego de prueba. Límite actual: < 65 535 archivos y < 4 GB (sin ZIP64).
    El formato viejo (carpeta `game/`) se borra solo y se pide el .zip otra vez.
  - Indicador **«Cargando el juego… N s»** después de «Jugar», con la fase (índice de archivos → Ruby → scripts →
    primer cuadro) y `Carga: «…» tardó X s` en el log (el script de precarga avisa el primer `Graphics.update`).
  - Prueba automática nueva: el juego de prueba **con 26 000 archivos de relleno** (como Añil), mide copia, índice
    y tiempo hasta el primer cuadro con el motor real.
  - **Primera medición en el CI** (commit `b61b228`, Chromium en Linux sin GPU): copia 41 s, abrir el archivo 14.8 s,
    índice de archivos 26.2 s → **42 s hasta el primer cuadro**. Leyendo PhysFS 3.2.0 y el core: (1) `ZIP_stat`
    lee el encabezado local de cada archivo (un seek + lectura por archivo), (2) al abrir el zip se hace un seek por
    entrada del directorio central (cada seek tira el búfer de stdio → una lectura OPFS por archivo) y (3) la carpeta
    de partidas está montada **delante** del juego en `/Game`, así que cada `stat` falla primero en OPFS.
  - **Primer parche propio del motor**: `core-patches/mkxp-z-0001-carga-rapida.patch` (el CI lo aplica con
    `git apply` sobre el commit fijado; no cambia versiones). Arma el índice antes de montar las partidas sobre
    `/Game` y agrega a PhysFS `physfs-anil-web-zip-speed.patch` (stat sin leer el encabezado local; sin seek si ya
    está en la entrada siguiente). Probado en Linux con PhysFS 3.2.0 y un zip de 26 001 archivos: mismos resultados
    de `stat`/lectura, 260 000 lecturas y 26 000 seeks menos. La caché del motor en el CI incluye el hash de
    `core-patches/`.
  - **Resultado en el CI** (commit `272be06`): abrir el archivo 14.8 → **2.4 s**, índice 26.2 → **0.8 s**, total hasta
    el primer cuadro 42 → **5.5 s**. El resto de la prueba automática sigue igual (✅). La copia del .zip en el CI
    varía mucho (41–77 s para 26 000 archivos chicos); en el iPhone la descompresión de Añil tardó ~16 s.
  - **Vigía del arranque**: en una corrida del CI el motor se trabó para siempre justo después de
    `[OPFS] Mount OPFS` (dentro de `wasmfs_create_opfs_backend()` de RetroArch, antes de su cartel). Pasó 1 vez en
    ~20 arranques; causa no encontrada todavía. Si en 15 s no aparece el cartel de RetroArch, la página avisa y
    ofrece **«🔄 Recargar»**; la prueba automática recarga una vez y lo anota como ⚠️.
- **Segunda prueba con Añil v4.14 en el iPhone** (sitio `149b7e1`, iOS 18.7): copia del .zip a `game.mkxpz`
  **9.7 s** (704 MB, 26 535 archivos, 73 MB/s); abrir el juego 3.1 s; índice **0.2 s**; Ruby 2.9 s → total 6.2 s hasta
  los scripts (antes: trabado para siempre). Memoria 184 → 283 MB. Essentials v21.1 + Hotfixes 1.0.9 arranca
  (avisa que fue hecho para mkxp-z `d13f35c`, es solo un aviso) y **se cae en el primer plugin con red**:
  `[Cable Club] … require 'socket'` → `LoadError: cannot load such file -- socket.so` (el Ruby web de mkxp-z no
  trae `socket`, `openssl`, `io/wait`, `io/console` ni `fiddle`; sí trae zlib, json, digest, date, stringio,
  strscan, bigdecimal, psych, nkf, pathname, fiber, monitor…). Essentials muestra el error y llama a
  `Kernel.exit!`, que en el motor web mata Ruby sin escribir nada: pantalla negra con «Cargando los scripts…».
- **Compatibilidad v2** (`web/compat/zz-anil-web.rb`, verificada en el CI en el commit `2e7b5de`):
  - `require "socket"`, `"io/wait"`, `"io/nonblock"`, `"io/console"` cargan **versiones falsas**: las clases
    existen (TCPSocket, Socket::Constants…) y conectarse lanza `Errno::ECONNREFUSED` ("sin conexión"), que es lo
    que los plugins online atrapan. Si falta otra biblioteca se anota `falta la biblioteca "…"`.
  - `Kernel.exit!` → `exit`: el juego se cierra normalmente, mkxp-z escribe "Game exited" y la página avisa
    («El juego se cerró por un error… mandame el Log») en vez de quedar en negro.
  - **Revisión de scripts y plugins** al arrancar: lee `Data/Scripts.rxdata` y `Data/PluginScripts.rxdata` y
    anota la lista de plugins, todos los `require` (marcando los que faltan en la web) y las funciones de
    Win32API que todavía no están imitadas. Así un solo log muestra todos los arreglos pendientes.
  - Juego de prueba: un plugin propio en `Data/PluginScripts.rxdata` (require socket/io/wait + una Win32API sin
    imitar), evaluado como lo hace Essentials; la prueba automática verifica el socket falso y la revisión.
- **Tercera prueba con Añil** (sitio `1e4739f`): el socket falso funciona (Cable Club carga). La revisión encontró
  450 secciones + **52 plugins** (320 archivos, 10 MB de código), `require` solo de socket/io/wait y ninguna
  `Win32API.new` con nombres literales. Después de Cable Club la memoria sube 283 → 573 MB en 5 s y el juego
  **queda cargando para siempre** sin escribir nada más (ni error ni primer cuadro).
  - Leyendo mkxp-z: en el sandbox el **reloj monotónico** (`Process.clock_gettime`, `System.uptime`, `times()`)
    es el tiempo de cuadros de libretro: **no avanza dentro de un cuadro**. Toda la carga de Essentials ocurre
    antes del primer `Graphics.update` (un solo cuadro), así que un bucle que espere a ese reloj no termina.
    `sleep` está resuelto por mkxp-z (planificador propio de hilos); los hilos de Ruby son cooperativos
    (no hay forma de interrumpir un bucle desde otro hilo).
- **Compatibilidad v3 — seguimiento de la carga** (para ver dónde se traba sin depurador):
  - `TracePoint(:script_compiled)` avisa cada sección y archivo de plugin que empieza a correr; `load_data`,
    `File.open` y `Dir.glob` también. Van a la página como líneas `[anil-web] »s/»f …` que **no** se guardan en
    el log: la página muestra el script actual debajo de «Cargando…» y, si el motor no escribe nada en
    20/60/180/600 s, anota `⏳ … último script: «…» · último archivo: «…»`.
  - En el log: scripts que tardan > 2 s, las primeras 25 excepciones (aunque el juego las atrape), un resumen de
    actividad cada 5 s (scripts, load_data, imágenes, archivos, excepciones), el primer uso de cada Win32API,
    `sleep` y `Thread.new` (con el lugar), y en la revisión: usos de Thread.new, sleep, Fiddle, system(),
    Process.clock_gettime y Win32API con nombres no literales.
  - GetTickCount / QueryPerformanceCounter usan el reloj de pared (el monotónico se congela durante la carga).
- **Cuarta prueba con Añil** (sitio `ba5b448`): la revisión y el seguimiento funcionan. Carga los 450 scripts y
  los plugins hasta el 48 de 52; `«449:Main» tardó 2.6 s`; excepción atrapada `NameError: MiniFFI` en el plugin de Discord (sin efecto:
  el plugin la atrapa y queda apagado). **Se traba en `[Box Auto-Sort] 002_BoxIntegration.rb`** (plugin 48),
  memoria 404 MB, último archivo `open /Save/errorlog.txt`. Causas (las dos encontradas leyendo los scripts del
  usuario, que quedan solo en la sesión, fuera del repo):
  1. **Error mío de la v3**: el gancho de `Thread.new`/`sleep` llamaba `caller(1, 1)`, pero el motor web reemplaza
     `Kernel#caller` por una versión **sin argumentos** (`binding-sandbox.cpp`; la de escritorio acepta argumentos
     y los ignora) → `ArgumentError` dentro del `Thread.new` de Box Auto-Sort → Essentials lo trató como error de
     plugin. Además el plugin Cable Club hace `caller(1, 1)` en su parche de RNG (solo en combates online).
  2. Después del error, `PluginManager.pluginErrorMsg` (y también `pbPrintException`, el cartel de cualquier
     error) espera 0,5 s con `until System.uptime - t >= 0.5; Input.update; …` **sin `Graphics.update`**: con el
     reloj de cuadros congelado esa espera **no termina nunca** → el juego queda colgado sin avisar.
  - Hilos en el motor web (leído en `mkxp-sandbox.c`): los hilos de Ruby avanzan solo cuando el juego dibuja
    (`Graphics.update` llama a `mkxp_sandbox_pump_threads`) y `sleep` usa el reloj de cuadros. El `Thread.new {
    sleep(2); …prepend… }` de Box Auto-Sort termina ~2 s después de que aparece el título (sin problema).
    `sleep` en el hilo principal termina bien (cede cuadros).
- **Compatibilidad v4**:
  - Ganchos de diagnóstico seguros: el lugar de la llamada sale de `caller_locations` y nunca lanzan excepciones.
  - **`caller` acepta argumentos** otra vez (sin argumentos devuelve lo mismo que el motor; con argumentos, lo
    que da Ruby).
  - **`System.uptime` no se congela** dentro de un cuadro largo: si en el mismo cuadro pasaron más de 0,1 s
    reales, suma el tiempo real (en los cuadros normales devuelve exactamente lo del motor; nunca va hacia atrás).
    Las esperas activas de Essentials terminan, el cartel de error aparece y el juego sigue (o se cierra avisando).
    La primera vez se anota `espera con System.uptime dentro de un cuadro … desde <script:línea>`.
  - Revisado en los scripts de Añil: el actualizador (`network_available?` atrapa el HTTPLite falso → no busca
    actualizaciones), Discord (MiniFFI no existe → queda apagado), Opciones (reiniciar por vsync: solo Windows),
    `Compiler.main` (no corre sin `$DEBUG`). Las únicas esperas activas sin `Graphics.update` son las dos de error.
  - Juego de prueba: el plugin propio ahora también crea un hilo con `sleep` (como Box Auto-Sort) y llama a
    `caller(1, 1)`; `main.rb` hace una espera activa con `System.uptime`. La prueba automática verifica los tres.
  - **Verificado en el CI** (commit `230a29e`, run 50439113192): ✅ `caller con argumentos: OK da online.rb:23`,
    ✅ `Espera sin cuadros (System.uptime): OK terminó en 0.4 s` (y el log anota `espera con System.uptime dentro de
    un cuadro … desde 000:main:70`), ✅ `Hilo con sleep (como Box Auto-Sort): terminó`, en chromium threaded
    (con y sin .zip subido), unthreaded y webkit unthreaded. El resto igual (webkit threaded ❌ esperable; una vez
    se trabó el montaje de OPFS y el vigía lo resolvió recargando). Juego grande: 5.0 s hasta el primer cuadro.
  - Para la Etapa 4 (controles), leído en los scripts de Añil: el **turbo** (`425_Turbo.rb`) se cambia con
    `Input::ALT` o `Input::AUX1` (velocidades ×1, ×2, ×2,5; redefine `System.uptime` encima del nuestro, sin
    problema) y los nombres se escriben con `Input.text_input` (teclado) → en el iPhone hará falta otra forma.
- **Quinta prueba con Añil** (sitio `34598b6`, compatibilidad v4): **pasa todos los plugins** (Box Auto-Sort ya
  no falla) y entra a `Game.initialize`. Dos problemas:
  1. `load_data Data/PkmnAnimations.rxdata tardó 41.5 s` (y `Animations.rxdata` 1.6 s, la revisión de scripts
     4.9 s). Leyendo `wasi.cpp` del motor: **cada lectura** de Ruby hace `PHYSFS_seek` + `PHYSFS_readBytes`; el
     seek llega a `fseek`, que tira el búfer de stdio → cada lectura es una operación de OPFS. `Marshal.load`
     de un archivo lee de a ~1 KB (BUFSIZ de wasi-libc) → decenas de miles de operaciones por archivo.
  2. Error al crear las opciones (`PokemonSystem#vsync_initial_value?`, 312:UI_Options): `HTTPLite::JSON.parse`
     de `mkxp.json` → `NameError: uninitialized constant HTTPLite::JSON` (nuestro HTTPLite falso no lo tenía; en
     escritorio existe y es JSON5). El cartel de error **se mostró** (la espera con `System.uptime` de la v4
     terminó, vía el turbo de Añil) y el juego se cerró avisando.
- **Compatibilidad v5**:
  - **`Marshal.load` de un archivo lo lee entero de una vez** (`File#read` → una sola lectura) y carga desde un
    `StringIO`; el archivo queda en la posición en que lo dejaría Marshal (sirve para varios objetos seguidos).
    `load_data` del motor llama a `Marshal.load`, así que también se acelera (y la revisión de scripts).
  - **`HTTPLite::JSON`** (`parse` JSON5: comentarios, comas de más, comillas simples, claves sin comillas;
    `stringify`; `ParserError`), propio y sin `require "json"` (no define `::JSON` ni cambia nada del juego).
  - El HTTPLite falso lanza `AnilWeb::NoNetworkError` (un `RuntimeError`) y **`rescue MKXPError` también lo
    atrapa** (como en escritorio, donde la falta de red da `MKXPError`); el aviso del log sale una vez por URL.
  - El aviso `espera con System.uptime …` saltea los métodos que envuelven `System.uptime` (el turbo de Añil)
    y muestra el script que espera.
  - Juego de prueba: `mkxp.json` con comentarios (leído con `HTTPLite::JSON`), `rescue MKXPError` alrededor de
    `HTTPLite.get` y `Data/PruebaGrande.rxdata` (~2 MB, generado) leído con `load_data` y cronometrado.
  - **Verificado en el CI** (commit `b21ba00`, run 50441619335): ✅ HTTPLite falso atrapado por `rescue MKXPError`,
    ✅ `HTTPLite::JSON` lee el `mkxp.json` con comentarios (`vsync=true`), ✅ `load_data` de 2 MB en 0.66–0.84 s
    (threaded/OPFS) y 1.2 s (unthreaded, desde memoria: o sea que ese tiempo ya es casi todo CPU de Ruby, no
    lectura). Todo lo demás igual (webkit threaded ❌ esperable; el montaje de OPFS se trabó una vez y recargó).
- **Sexta prueba con Añil** (sitio `08cca58`, compatibilidad v5): **el juego arranca** (revisión de scripts 3.8 s,
  `PkmnAnimations.rxdata` 2.3 s en vez de 41.5 s, primer cuadro a los 14.3 s; memoria 541 MB). Problemas:
  1. «Tamaño Pantalla» achica la imagen cada vez más: `Graphics.scale=` en el motor web llama a `request_resize`
     y cambia el tamaño de la imagen que sale del motor (RetroArch no lo acompaña).
  2. No se puede poner nombre: con «Entrada de Texto: Teclado» (valor por defecto de Añil) Essentials usa
     `Input.gets`, y el core libretro **descarta los caracteres** del teclado (solo guarda qué tecla está
     apretada). Lo mismo con `pbFreeText` (buscar en la PC, en la Bolsa y la Pokédex, regalo misterioso): sin
     teclado físico el juego queda esperando para siempre.
  3. «VSync» reescribe `mkxp.json` (en la carpeta de partidas: persiste) y cierra el juego con `Kernel.exit!`
     para "reiniciar". Además la regla de Añil deja **dos comas seguidas** (`"syncToRefreshrate": false,,`) →
     `HTTPLite::JSON::ParserError … (posición 985)` en el arranque siguiente (atrapado por el juego).
  4. Se siente a 10–15 FPS. El log decía `FPS 39.6–39.9 (objetivo 40)`: el motor web usa 40 (RGSS1) e ignora
     `syncToRefreshrate`/`fixedFramerate` de `mkxp.json` (en escritorio Añil corre a 60). El contador de la v5
     medía con el reloj del motor, y además aparecían `FPS 2148` en los bucles entre `Graphics.freeze` y
     `transition` (`Graphics.update` vuelve sin dibujar). RetroArch tiene `fps_show` pero no se ve en pantalla.
- **Compatibilidad v6**:
  - **Cuadros por segundo como en escritorio**: se lee `mkxp.json` del juego (`syncToRefreshrate: true` → 60;
    `fixedFramerate` → ese número; si el JSON está roto se buscan las dos claves a mano) y se fija
    `Graphics.frame_rate`; si un script lo cambia se ignora (en escritorio, con esas opciones, tampoco cambia la
    velocidad real).
  - `Graphics.scale=` y `Graphics.resize_window` **sin efecto** (la página ya ajusta la imagen a la pantalla).
  - Essentials, después de cargar los scripts (se revisa en los cuadros 1, 30, 120 y 600): se **quitan del menú**
    «Tamaño Pantalla», «VSync» y «Entrada de Texto» (`MenuHandlers.remove`); `PokemonSystem#update_vsync` no hace
    nada; **escribir texto usa la grilla de letras** (`PokemonEntryScene.new` → `PokemonEntryScene2`, y
    `pbFreeText`/`pb_free_text_with_on_input` → `pbEnterText` con el texto del mensaje como título).
  - El lector de JSON5 ignora comas dobles en objetos (el `mkxp.json` que dejó la opción VSync vuelve a leerse).
  - **FPS reales**: por cada `Graphics.update` se mide con el reloj real el tiempo de Ruby (desde el update
    anterior) y el del motor (dentro del update); los cuadros se cuentan con `Graphics.frame_count` (incluye
    transiciones). Cada 1 s va a la página (línea `»p`, no se guarda) y se muestra **arriba a la izquierda**
    («58 FPS / 60», en rojo si baja del 75 %); cada 10 s al log: `FPS 58.9 (objetivo 60) · Ruby 9.1 ms por cuadro
    (máx 40) · motor 7.8 ms · tirones (>100 ms) 0 · updates sin cuadro N`. La página anota los **Hz de la
    pantalla** (requestAnimationFrame; Safari en bajo consumo baja a 30).
  - Menos costo por cuadro: `System.uptime` mira el reloj real una vez por cuadro y luego cada 64 llamadas (el reloj
    real del motor hace `gmtime`+`mktime` en cada lectura); después de 25 excepciones solo se cuentan.
  - Juego de prueba: `mkxp.json` con `"syncToRefreshrate": true` y `Graphics.frame_rate = 40` en `main.rb` (debe
    quedar en 60), `Graphics.scale = 2` sin efecto. La prueba automática verifica eso y el FPS de la barra.
  - **Verificado en el CI** (commit `8467118`, run 50446074184): ✅ `Cuadros por segundo (syncToRefreshrate): OK 60`
    (y el log: `Graphics.frame_rate = 40: se mantiene 60`), ✅ `Graphics.scale sin efecto: OK sigue en 1.0`,
    ✅ barra «60 FPS / 60» y log `FPS 59.7 (objetivo 60) · Ruby 0.3 ms por cuadro (máx 6) · motor 16.4 ms ·
    tirones (>100 ms) 0` en chromium threaded (con y sin .zip subido); unthreaded y webkit unthreaded también ✅
    (en el CI la primera ventana de 10 s incluye el arranque lento: 28–44 FPS; después ~57–60). Todo lo demás igual
    (webkit threaded ❌ esperable; el montaje de OPFS se trabó una vez y el vigía recargó). Las opciones quitadas,
    la grilla de letras y `update_vsync` se probaron con un Essentials simulado (no hay Essentials en el CI).
- **Séptima prueba con Añil** (sitio `6488e85`, compatibilidad v6): **se juega** (nombre con la grilla, mapa,
  eventos). En el log, sin grabar: `FPS 51–56 (objetivo 60) · Ruby 7–11 ms por cuadro · motor 9–12 ms`, pantalla
  58 Hz, memoria 573 MB. En el video (grabando la pantalla, que también gasta) la barra marcaba 26–50, casi
  siempre 35–41; el video muestra cuadros de 1 y 2 refrescos mezclados (tirones). Problemas:
  1. Se cerró en el **primer combate** (vs Azul): `NoMethodError: undefined method 'exists?' for class File`
     (`190:Battle_Scene:314`). Escritorio trae **Ruby 3.1**; la web, **3.3**, y Ruby 3.2 quitó `File.exists?`.
  2. «B» abre el menú y «Menú» no hace nada. En Essentials v21 (`012_Input`, `037_Scene_Map`, `051_Game_Player`):
     BACK (B) cancela y **en el mapa abre el menú** (como X/Esc en el teclado), y ACTION (`Input::A`, el botón que
     yo había llamado «Menú») **mantenido es correr**. El juego de prueba imitaba un mapeo viejo.
  3. "Pocos FPS". Simulando la regla del core (`frame_time_remainder >= referencia`) con las variaciones normales
     del navegador (±1–2 ms a 60 Hz): saltea 2–5 % de los refrescos (1–3 tirones por segundo) aunque haya tiempo.
     El resto es costo real: Ruby en WebAssembly sin JIT (7–11 ms por cuadro en Añil) + dibujo y espera del
     refresco; cuando un cuadro pasa de 16,7 ms queda dos refrescos en pantalla.
- **Compatibilidad v7** (+ parche del core 0002):
  - **Ruby 3.1 → 3.3**: vuelven `File.exists?`, `Dir.exists?`, `FileTest.exists?`, `taint`/`trust` (no hacen nada),
    `Object#=~` (nil), `Fixnum`/`Bignum` (= Integer) y `Random::DEFAULT`, como en 3.1. La revisión de scripts los
    anota (`Ruby 3.1 en los scripts …`: en Añil, `File/Dir.exists?` en Battle_Scene, Map Exporter y el
    actualizador) y el primer uso desde cada lugar se anota en el log. Revisado en los scripts de Añil: no usan
    `Fixnum`, `taint`, `lambda(&…)`, `Regexp.new` con 3 argumentos ni `Encoding#replicate`.
  - **Botones** (adelanto de la Etapa 4): «Menú» → BACK (abre el menú en el mapa; B hace lo mismo, como en
    escritorio), **«Correr»** (ACTION, mantener) y **«⏩»** (AUX1 = `Input::L`: el turbo propio de Añil, ×1 → ×2 →
    ×2,5). `fps_show` de RetroArch apagado (no se veía y costaba un poco por cuadro).
  - **Parche `mkxp-z-0002-ritmo-de-cuadros.patch`** (`retro_run`): el core corre un cuadro del juego cuando hay
    **medio cuadro** de tiempo acumulado (antes, uno entero); el saldo puede quedar negativo (a la larga nunca
    supera `Graphics.frame_rate`) y se limita a medio cuadro (sin ráfagas después de un cuadro largo). En la
    simulación: con ±1 ms pasa de 2,3 % a 0,3 % de refrescos salteados; con ±2 ms, de 4,6 % a 1,2 %.
  - Log de FPS: `cuadros dobles N %` (cuadros que tardaron 2 refrescos o más) y `System.uptime N por cuadro`.
  - Juego de prueba con el mapeo de Essentials v21 (BACK abre el menú, ACTION corre), `File.exists?` en el plugin
    y en `main.rb`, y registro de los botones ⏩ y Correr; la prueba automática los verifica.
  - **Hallazgo en el CI** (commit `b7da7e9`, run 50480863727): el motor **ya trae** `File.exists?`,
    `Dir.exists?`, `FileTest.exists?` y `Kernel#=~`, pero **ocultas** salvo que mkxp.json pida `syntaxTransform`
    (parches "syntax-transform" del Ruby de mkxp-z: el método existe —`method_defined?` dice que sí— y al
    llamarlo da `NoMethodError`). La imitación preguntaba con `method_defined?`, así que no se instalaba y el
    combate se seguía cerrando. Ahora se prueba **llamándolas** (`AnilWeb.missing? { … }`) y se definen encima.
    El banco local imita esas funciones ocultas (con la versión anterior reproduce la falla). No se activó el
    `syntaxTransform` del motor (Ruby 3.1 "custom"): cambia el parser de todos los scripts y Añil no lo pide.
  - Contador de FPS: cuenta los cuadros dibujados en cada `Graphics.update` (y los de transiciones entre
    updates); si el juego cambia `Graphics.frame_count` (Essentials lo hace al cargar la partida) el salto no
    cuenta. En el log del usuario aparecía «FPS 1510.1» por eso.
  - **Verificado en el CI** (commit `89dc8f4`, run 50485227363): ✅ `Ruby 3.1 (File.exists?, Fixnum): OK sí`
    (también `FileTest.exists?` y `5 =~ /x/`) y el plugin con `File.exists?` arranca; el log anota
    `File.exists? (Ruby 3.1; en la web se imita) desde [Prueba Online] …` · ✅ botones ⏩ y Correr · ✅ 60 FPS
    (chromium con hilos: 55–59 FPS, cuadros dobles 2–7 %) · ✅ chromium sin hilos · ✅ webkit sin hilos ·
    ❌ webkit con hilos (esperable). El montaje de OPFS se trabó 3 veces y el vigía lo recuperó al recargar.
- **Octava prueba con Añil** (sitio `3f7b1c8`, compatibilidad v7): **el juego funciona normal** (combate con Azul
  pasado; `File.exists? (Ruby 3.1; en la web se imita) desde 190:Battle_Scene:314`). Log del iPhone: en combate
  `FPS 54–58 · Ruby 1,6–3,5 ms`; **en el mapa** `FPS 30–53 · Ruby 6–22 ms · motor 10–16 ms · cuadros dobles 13–94 %`
  (Ruby + motor pasan de 16,7 ms → un cuadro cada dos refrescos), `System.uptime` 35–87 llamadas por cuadro,
  memoria 541 MB, scripts 9,7 s. Problemas que reportó:
  1. **El celular se calienta un poco.**
  2. **Faltan botones para los atajos del menú de pausa** (`43_PauseMenuDP`: «[S] Volar», «[A] Vial», «[D] Radar»,
     y W = repelente) y para **tirar una Poké Ball** en combate («INFO A», «BALL S» de `[DBK] Enhanced Battle UI`).
     Son las letras del teclado de escritorio: A = `Input::X` (JUMPUP), S = `Input::Y` (JUMPDOWN), D = `Input::Z`
     (SPECIAL), W = `Input::R` (AUX2). «[F1] Controles» es la ventana de controles de mkxp-z de escritorio: no
     existe en la web y el usuario pidió no ponerla.
  3. **B y «Menú» abren los dos el menú** (lo marcó otra vez como problema): quiere la convención de Game Boy.
- **Compatibilidad v8**:
  - **Teclas [W] [A] [S] [D]** en la página (a la izquierda, sobre la cruceta, con forma de tecla para no
    confundirlas con los botones redondos A y B; en vertical, en una fila). Mapeo en `retroarchConfig`:
    y = "a" (`Input::X`), l3 = "s" (`Input::Y`), r3 = "d" (`Input::Z`), r = "w" (`Input::R`); «Correr» pasa de
    "s" a "shift" (`Input::A`). Las teclas coinciden con lo que el core ya entiende del teclado
    (`input-retro.cpp`: A→X, S→Y, D→Z, W→R, LShift→A, Z→C, X→B), así el estado de teclas crudas
    (`Input.pressex?`) coincide con el botón. Select de RetroArch → "nul" (traía "rshift").
  - **B y «Menú» como en Game Boy**: «Menú» manda `r2 b` (`Input::SHIFT` como marca + BACK; se aprietan en ese
    orden y se sueltan al revés). En la precarga (sección 12), `Scene_Map#call_menu` se cancela si BACK se apretó
    sin la marca; `Game_Player#can_run?` toma B mantenido (sin la marca) como ACTION. En menús y combates B y
    «Menú» siguen siendo BACK. `Input::SHIFT` no lo usa Añil en el juego (solo el compilador de DBK).
  - **Opción «Modo ahorro (web)»** en Opciones (`MenuHandlers`, `EnumOption`; desde la v18 es «FPS (web)»): 30 cuadros por segundo. Essentials
    v21 y el turbo de Añil (`425_Turbo`: escala `System.uptime`) miden el tiempo con el reloj, así que el juego va
    a la misma velocidad, solo menos suave. Se guarda en la carpeta de partidas (`anil-web-ajustes.txt`,
    `ahorro=1`; Multi Save solo mira `Partida N.rxdata`) y se aplica desde el arranque.
  - **Perfil del mapa** en el log cada 10 s: `mapa (ms de Ruby por cuadro): total · eventos (updateMaps) · sprites
    (updateSpritesets; tiles = TilemapRenderer, on_frame_update) · jugador · resto · eventos en el mapa`. Descarta
    lo que abarca más de un `Graphics.update` (combates y menús corren dentro de `Scene_Map#update`).
  - Los métodos del juego se envuelven con **alias** (no `prepend`): con prepend, un `alias` posterior del mismo
    método entra en un bucle infinito (lo encontró el banco local).
  - Juego de prueba: imita `Scene_Map#call_menu`, `Game_Player#can_run?`, `MenuHandlers`/`EnumOption`; la prueba
    automática toca los botones reales de la página (`pointerdown`/`pointerup`): ⏩, Correr, W A S D, B solo,
    B mantenido + derecha, «Menú» → Guardar partida; y prueba el modo ahorro (30 → 60) y el perfil del mapa.
  - **Verificado en el CI** (commit `8501955`, run 50494878717): ✅ teclas [W] [A] [S] [D] (`Tecla A (Input::X): OK`…)
    · ✅ `Mapa: B solo no abre el menú: OK`, `Mapa: B mantenido corre: OK`, `Mapa: «Menú» abre el menú: OK` y después
    Guardar partida · ✅ `Modo ahorro (opción de la web): OK 30 → 60` · ✅ línea `mapa (ms de Ruby por cuadro)` · en
    chromium con y sin hilos y webkit sin hilos; ❌ webkit con hilos (esperable).
- **Novena prueba con Añil** (sitio `5e3b918`, compatibilidad v8, iPhone iOS 18.7): **«Funciona todo»** (teclas
  W A S D, B/«Menú» como en Game Boy, B mantenido corre, modo ahorro, `File.exists?` desde `Battle_Scene`). Log:
  - Mapa a 60: `FPS 40–53 · Ruby 9–10 ms`. Perfil: total 8,9–10,1 ms; **sprites 8–10 ms (tiles 4,7–6,3 ms)**,
    eventos 1,4–2 ms, jugador 0,5 ms → lo que más pesa es el `TilemapRenderer` de Essentials (663 sprites de
    tiles; cada llamada al motor pasa por el sandbox de Ruby: corrutinas + varias llamadas de vuelta).
  - Modo ahorro: 28–30 FPS estables, pero Ruby en el mapa sube a 11–17 ms (probablemente iOS baja el reloj de la
    CPU a 30 FPS); combate: Ruby 1–5 ms, con tirones al cargar por primera vez imágenes y sonidos.
  - Las partes del perfil sumaban más que el total: los cuadros de mensajes/menús (`miniupdate` llama a
    `updateSpritesets` fuera de `Scene_Map#update`) se contaban en las partes y no en el total.
  - «Excepciones #1–#10» del log eran las pruebas de funciones de Ruby 3.1 (`missing?`), no errores del juego.
- **Compatibilidad v9** (tiles más rápidos):
  - **Sección 13, `TilemapRenderer#update` equivalente**: el mismo resultado que el de Essentials v21.1 pero sin
    las llamadas al motor que no cambian nada. Si nada se movió (ni mapas, ni datos del mapa —se cuentan las
    escrituras a `Table`—, ni puente, ni tono, ni viewport) recorre solo la lista guardada de tiles visitados:
    nada en cuadros quietos (salvo los autotiles animados cuando cambian de cuadro), solo `x`/`y` al caminar.
    Cuando la pantalla cambia de tile hace la pasada completa con las mismas condiciones que el original
    (`refresh_tile`, `refresh_tile_z` si cambió la fila o el puente) y no vuelve a "vaciar" los tiles fuera del
    mapa que ya están vacíos (en mapas chicos el original lo hacía en cada cuadro). Llamadas al motor por cuadro
    (banco local): caminando 3–6 veces menos, quieto 4–7, mapas chicos 10–34, mapas conectados 2–4.
  - **Solo se activa si el código es el de Essentials v21.1**: compara una huella (CRC32) del texto de los 8
    métodos que reemplaza/usa (`update`, `check_if_screen_moved`, `refresh_tile*`) y `TileSprite#set_bitmap`,
    tomado de los scripts del juego (`Scripts.rxdata`/plugins, por `source_location`). Añil = v21.1 en esa parte
    (su único cambio en ese archivo es `AutotileBitmaps`, que no se toca). Si no coincide: "tiles: se deja el
    dibujo original"; si algo falla en el juego: vuelve al original para siempre y lo anota.
  - **Perfil del mapa** sin cuadros de mensajes/menús (cuenta solo lo medido dentro de un `Scene_Map#update` sin
    `Graphics.update` en el medio); agrega `personajes` (Spriteset_Map) y `tiles rápidos: X % quietos, Y %
    moviendo, Z % completos`.
  - Las pruebas de Ruby 3.1 (`missing?`) ya no se anotan como excepciones.
  - **Pruebas**: banco local (motor falso con el `077_TilemapRenderer` de Añil): 36 escenarios por semilla
    (mapa grande/chico/conectados/superpuestos, caminar/quieto/mezcla, viajes a mapas nuevos, puente, tono,
    temblor, cambios del mapa), 600 cuadros, estado de todos los sprites idéntico (semillas 1–13); 7 variantes
    rotas a propósito son detectadas. **En el CI dentro del motor**: el job baja el `001_TilemapRenderer.rb`
    oficial de v21.1 (raw.githubusercontent, con sha256) **fuera del repo y del sitio**, `build.rb` lo agrega
    (`ANIL_TILEMAP_OFICIAL`) solo al .zip privado de la prueba, y `test-game/scripts/0_prueba_tiles.rb` (código
    propio) corre el original y el rápido lado a lado con un mundo falso (720 cuadros, 120 comparaciones de
    todos los sprites) y mide los dos. El juego de prueba publicado no lo trae ("sin TilemapRenderer").
  - **Verificado en el CI** (commit `373e6bb`, run 50506633556): ✅ `tiles: dibujo rápido activado` y
    `Tiles rápidos: OK · 720 cuadros iguales (120 comparaciones de todos los sprites) · caminando: original 5.01
    ms/cuadro, rápido 0.72 ms/cuadro` (en el run anterior: 6,17 → 0,97 ms) con el archivo oficial de v21.1 · ✅ el
    juego de prueba publicado dice `sin TilemapRenderer` · ✅ todo lo anterior (teclas, B/Menú, modo ahorro,
    perfil, respaldar/importar) en chromium con y sin hilos y webkit sin hilos; ❌ webkit con hilos (esperable).
    La prueba de tiles tarda ~11 s sin dibujar: va antes del bucle del juego de prueba (en el 1er intento corría
    mientras la prueba automática tocaba botones). La sesión de restaurar ahora también recarga si el montaje de
    OPFS se trabó (pasó en ese run: lo anotó el vigía y ya no hizo fallar la prueba).
- **Décima prueba con Añil** (sitio `7b1c43c`, compatibilidad v9, iPhone): **«Funciona mejor. El mapa se ve
  bien, pasar de una ruta a otra baja los fps un momento y luego se vuelve a estabilizar»**. Log:
  - `tiles: dibujo rápido activado`; tiles 0,1–2,9 ms por cuadro (antes 4,7–6,3): ya no es lo que más pesa.
  - Mapa de 81 eventos a 60: FPS 48–54 · Ruby 9–11 ms (**personajes 3,7–4,3 ms**, eventos 2,0–2,4, jugador
    0,9–1,5) · motor ~10 ms · cuadros dobles 8–19 %. Mapa de 40 eventos: FPS 56–59 · Ruby ~5 ms. Modo ahorro:
    30 estables. `System.uptime` se pedía ~97 veces por cuadro (cada evento lo pide).
  - Lo que más pesa ahora son los sprites de personajes: `Sprite_Character#update` asigna x, y, z, ox, oy,
    src_rect, opacity, tono… en **cada cuadro aunque no cambien**, y Overworld Shadows EX (`418`) actualiza la
    sombra de **todos** los eventos aunque estén fuera de pantalla; más los reflejos (`067`). Banco local con
    ese código de Añil (81 sprites, 11 en pantalla): 1694 llamadas al motor por cuadro (después se midió que
    son baratas: lo caro es el Ruby de esos scripts; ver la compatibilidad v10).
  - Al pasar de una ruta a otra: «resto» hasta 34 ms por cuadro de promedio y tirones de 400–700 ms. En 10 s
    hay hasta 13 `load_data` (Map004 y Map006 una y otra vez: el `MapFactory` carga los mapas conectados que
    entran en rango y suelta los que salen) y ~170 imágenes cargadas (`Spriteset_Map` nuevos; en los traslados
    por puertas Essentials además vacía la caché de imágenes, `RPG::Cache.clear`, y carga todo de nuevo). El
    plugin de huellas (Marin's Footprints) hace `Bitmap.new("Graphics/Characters/steps…")` (lee y decodifica
    el archivo) **en cada paso**. El log no decía en qué se iba cada tirón → sección 14 de la compatibilidad v10.
- **Compatibilidad v10** (tirones medidos):
  - **Sección 14, tirones anotados**: si entre dos cuadros pasan más de 100 ms (sin contar los cuadros que el
    motor dibujó a propósito, p. ej. transiciones o `Graphics.wait`), el log dice en qué se fue el tiempo:
    `tirón de 540 ms en Scene_Map (motor 12 ms): Game_Map#setup 1 (310 ms, mapa 6) · imágenes 14 (120 ms, última
    Graphics/Characters/…) · load_data 2 (…) · Spriteset_Map.new 1 (…) · audio 1 (…) · limpieza de memoria de
    Ruby (GC) 3`. Mide `Game_Map#setup`, el `$map_factory` (cambio de mapa), `Spriteset_Map` (crear/liberar),
    `Sprite_Character.new`, `Game_Event.new`, los tilesets/autotiles del `TilemapRenderer`, `load_data`, cada
    imagen cargada de archivo, la música/sonidos, el GC de Ruby (solo cuántas veces: en la web Ruby no puede
    medir su tiempo, `GC.stat(:time)` queda en 0) y las excepciones. Lo de adentro también cuenta en lo de
    afuera. Como mucho 1 línea por segundo y 80 por sesión (las demás se cuentan). Solo mide, no cambia nada.
  - Prueba: el juego de prueba provoca un cuadro de 0,2 s con un `load_data` adentro y la prueba automática
    revisa que aparezca `tirón de … ms en …: load_data 1 (… ms, último Data/PluginScripts.rxdata)`.
  - **Probado y descartado: «sprites sin llamadas repetidas al motor»** (commits `9f68597`…`bd469bc`). Una capa
    sobre `Sprite`/`Rect`/`Tone`/`Color`/`Bitmap` que no volvía a mandar al motor un valor que no cambió (con
    las mismas reglas que mkxp-z; estado idéntico con y sin la capa en 3415 valores de borde + 2500 operaciones
    al azar dentro del motor, y 200 semillas en el banco local). El banco local (motor falso) prometía 1694 →
    ~30 llamadas por cuadro, **pero medida dentro del motor la capa es más lenta**: cuadro típico de 80
    personajes con sombra, sin la capa **0,53 ms**, con la capa **1,02 ms** (Chromium con hilos); 1,43 contra
    3,47 ms en WebKit (sin hilos). Una llamada simple al motor (`x=`) cuesta ~0,25–0,5 µs, menos que el Ruby
    extra de la capa. Tampoco se dejó "System.uptime una vez por cuadro": ~97 llamadas × ≤0,5 µs = <0,05 ms.
  - **Verificado en el CI** (commit `3a9357e`, run 50520274503): ✅ `tirones anotados` (`tirón de 217 ms en sin
    escena (motor 16 ms): load_data 1 (… ms, último Data/PluginScripts.rxdata)`) en chromium con y sin hilos,
    con el .zip subido y webkit sin hilos · ✅ `Tiles rápidos: OK · … original 3.52 ms/cuadro, rápido 0.50
    ms/cuadro` · ✅ todo lo anterior (teclas, B/Menú, modo ahorro, perfil, respaldar/importar); ❌ webkit con
    hilos (esperable). Dos tropiezos de la prueba en el camino: el reloj monotónico de Ruby no avanza dentro
    de un cuadro (la espera de 0,2 s del juego de prueba no terminaba: se usa `AnilWeb.wall`), y el límite de
    una línea por segundo salteaba el tirón provocado justo después de la prueba de tiles.
- **Undécima prueba con Añil** (sitio `cab2de6`, compatibilidad v10, iPhone iOS 18.7, con hilos, 60 Hz):
  **«Sinceramente está funcionando de maravilla. Cuando está en velocidad x3 y corro, el pokemon que me está
  siguiendo se queda en un lugar hasta que dejo de correr y camino y vuelve a mi lado»**. Log (~35 min):
  - Mapas comunes (23–40 eventos): FPS 55–59 · Ruby 3,4–9 ms por cuadro · motor 10–12 ms. Mapas de 71–83
    eventos: Ruby 8–19 ms (personajes lo que más pesa) y FPS 41–50. Combates bien.
  - **Tirones al cambiar de mapa**: 250–670 ms. Casi todo es `Spriteset_Map.new` (130–310 ms): cargar
    tileset/autotiles 9 veces (100–230 ms; después de cada traslado se cargan de nuevo), imágenes 9–30
    (120–300 ms, adentro: tiles, seguidores `Graphics/Characters/Followers/…`, transiciones) y
    `Sprite_Character.new` 26–50 (35–200 ms). `Game_Map#setup`, `load_data` y el `$map_factory` pesan poco
    (5–27 ms). Uno de 205 ms fue del motor (172 ms), no de Ruby.
  - **Turbo de Añil** (`425_Turbo.rb`): después de cambiar de velocidad, su `Graphics.update` hace
    `Bitmap.new("Graphics/Pictures/TurboN")` (leer y decodificar el archivo) **en cada cuadro durante 150
    cuadros** para mostrar el cartel: ~+144 imágenes cargadas por cada cambio. Candidato a arreglar.
  - Al pasar la app a segundo plano: `InvalidStateError: Failed to start the audio device` (Safari no deja
    reanudar el audio sin tocar la pantalla; el juego siguió bien al volver). Solo se anota.
  - **Causa del acompañante quieto**: Añil corre a velocidad 5,5 (un paso = 0,044 s del juego; caminar, 3,5 =
    0,177 s) y el turbo multiplica `System.uptime` (`SPEEDUP_STAGES = [1, 2, 2.5]`; «x3» en pantalla = x2,5):
    un paso corriendo dura **17,7 ms reales**. `Game_Character#update` empieza el paso (`update_command`) y lo
    avanza (`update_move`) en el mismo update; si el cuadro dura más de 17,7 ms el paso empieza y termina ahí
    mismo. `Game_Player#update` solo llama a `move_followers` si al final del update el jugador `moving?` →
    el acompañante no recibe la orden. En escritorio el cuadro dura 16,7 ms justos (2 cuadros por paso); en la
    web el tiempo de cada cuadro varía (16–18 ms, 33 ms en un cuadro doble). Caminando (pasos de varios
    cuadros) vuelve a recibir órdenes y `fancy_moveto` lo teletransporta al lado.
- **Compatibilidad v11** (acompañante con turbo):
  - **Sección 15**: si en un `Game_Player#update` empezó un paso (`increase_steps`) que ya terminó, justo antes
    de actualizar a los acompañantes (`Game_FollowerFactory#update`) se llama a `move_followers` y se vuelven
    a mostrar los acompañantes ocultos tras cruzar una puerta (lo mismo que Essentials hace con un paso en
    curso). La velocidad del jugador no cambia; con pasos de más de un cuadro no hace nada. El estado va en
    el módulo `AnilWeb` (nada nuevo en la partida guardada). La línea `[anil-web] mapa …` agrega
    `· pasos de un solo cuadro N` cuando pasó.
  - **Simulación local con los scripts reales de Añil** (Ruby 3.3 nativo; `049`–`054`, Following Pokemon EX,
    el `Game_FollowerFactory#update` de Marin Side Stairs; mapa, entrada y reloj falsos; 240 cuadros
    corriendo a la derecha): sin el arreglo, turbo x2,5 con cuadros de 18 ms → el jugador avanza 235 casillas
    y **el acompañante queda a 236** (no se movió nunca); con cuadros de 16,7 ± 2 ms queda hasta 4 casillas
    atrás. Con el arreglo: **siempre a 1 casilla**, el jugador avanza lo mismo. Sin turbo o con cuadros de
    16,7 ms justos: igual con y sin el arreglo (0 pasos de un solo cuadro).
  - Prueba: el juego de prueba imita `Game_Player#update` / `Game_FollowerFactory` de Essentials y revisa
    que un paso de un cuadro dé 1 orden, uno de varios cuadros 1 (no 2) y sin paso 0 (`Acompañante con
    turbo: OK 1 orden por paso`).
  - **Verificado en el CI** (commit `0e36031`, run 50529598201): ✅ `acompañante con turbo` en chromium con y
    sin hilos (con el .zip subido, juego de prueba con y sin memoria propia) y webkit sin hilos · ✅ todo lo
    anterior (tiles rápidos, tirones, teclas, B/Menú, modo ahorro, perfil, respaldar/importar); ❌ webkit con
    hilos (esperable).
- **Duodécima prueba con Añil** (sitio `746c789`, compatibilidad v11, iPhone iOS 18.7, con hilos, 58 Hz):
  **«Yo creo que está todo bien ya»** → **Etapas 2+3 cerradas**. Log (~13 min: rutas, pueblo, Centro
  Pokémon, combates contra entrenadores y salvajes, mochila, una evolución):
  - **Acompañante ✅**: `pasos de un solo cuadro` 74, 16, 20 y 13 en las líneas `mapa` (corriendo con turbo);
    el usuario no vio que se quedara atrás.
  - FPS: mapa de 38–42 eventos 45–59 (Ruby 6–10 ms, motor 10–14 ms); mapas de 28–32 eventos 55–59;
    combates 55–59; mochila 47–50.
  - `Almacenamiento persistente (al abrir): no`: Safari puede borrar los datos de un sitio que no se abre en 7
    días (juego y partidas); las apps agregadas a la pantalla de inicio no tienen esa regla → Etapa 4.
  - **Tirones que quedan** (ninguno impide jugar; para más adelante, midiendo **dentro del motor**):
    - **Limpieza de memoria de Ruby (GC)**: tirones de 1,0–1,5 s donde lo único anotado es `GC 3–4`
      (después de la evolución, en el Centro Pokémon), y antes de los combates contra entrenadores 0,8–2,3 s
      con `GC 1–7` y solo 48 ms de música medidos. En la web Ruby no puede medir el tiempo del GC; con ~540 MB
      de memoria cada limpieza completa parece costar cientos de ms. Ideas: medirlo con el reloj real
      alrededor de cada cuadro según `GC.stat(:major_gc_count)`, ajustar los límites del GC, o adelantar la
      limpieza a una transición en negro.
    - **Pokémon salvajes visibles** (Visible Overworld Wild Encounters): cuando aparece uno, tirones de
      0,4–1,8 s (`Sprite_Character.new 1 · Game_Event.new 1`; el resto es Ruby sin medir + `GC 2–3`); en esos
      ratos `on_frame_update` sube a 7–8,5 ms por cuadro.
    - **Mochila** (Bag Screen with Party): carga `overlay_lv.png` del archivo una y otra vez (8–11 tirones
      de 100–300 ms cada 10 s).
    - **Después de los combates**: 470–500 ms con 58 imágenes (`Graphics/Pictures/expicon.png` muchas veces).
    - **En combate**: tirones de ~210 ms con 170–190 ms dentro del motor (no Ruby), varios por combate
      (¿`Graphics.snap_to_bitmap`, que en WebGL espera a la GPU? Sin confirmar).
    - Cambio de mapa: como en la v10 (`Spriteset_Map.new` 250–280 ms; tiles 9 cargas, ~205 ms).
- **Respaldo de partidas** (pedido del usuario, prioritario) — `web/src/backup.js`. **En la Etapa 4 el usuario
  pidió quitar los botones**: el código quedó para llevar las partidas a la app de la pantalla de inicio.
  - Botón **«💾 Respaldar»** siempre visible arriba (antes y durante el juego): arma un .zip con toda la carpeta
    `saves/` de OPFS + `anil-respaldo.json` (fecha, juego, lista de archivos) y abre la **hoja de compartir de iOS**
    (Web Share API, `navigator.share({files})`) → «Guardar en Archivos» / iCloud Drive. Nombre con fecha y hora
    local: `anil-partida-2026-12-18-2030.zip` (no se pisan). Si el navegador no comparte archivos, se descarga.
    Safari exige llamar a `share()` enseguida después del toque: si se "vence" mientras se arma el .zip
    (`NotAllowedError`), aparece un botón «📤 Compartir» que lo completa con un toque más.
  - Botón **«📥 Importar»**: elegir el respaldo .zip → se restaura en un paso. Valida que tenga `saves/`, guarda
    antes las partidas actuales en OPFS `respaldo-previo.zip` y escribe los archivos. **Con el juego andando** los
    archivos abiertos por el motor quedan bloqueados para escribir (no para leer; probado en Chromium): el .zip se
    deja en OPFS `importar-pendiente.zip`, la página se recarga y lo aplica antes de abrir el motor.
  - **Almacenamiento persistente**: `navigator.storage.persist()` al abrir, al jugar, al respaldar y al importar;
    si Safari dice que no, la pantalla de inicio avisa que conviene respaldar seguido (y muestra el último respaldo,
    guardado en `localStorage`). Solo para el motor con hilos (OPFS); el sin hilos guarda en IndexedDB y no tiene respaldo.
  - **Verificado en el CI** (commit `1137322`): respaldar con el juego andando (el .zip trae
    `saves/mkxp-z/mkxp-z/Saves/<título>-/PruebaAnil.rxdata` + manifiesto), e importarlo en un navegador limpio
    antes de jugar y con el juego andando (recarga) → la partida vuelve ("Arranques: 2"). La hoja de compartir de
    iOS no se puede probar en el CI (ahí se descarga): **se verifica en el iPhone**.

**Verificado en el CI** (rama `claude/epic-babbage-cmr7xa`, commit `cf1328a`, run 50410284264):
✅ chromium/threaded **subiendo el .zip** (descomprime a OPFS, abre `/anil/opfs/game/Game.ini`, precarga cargada,
`GetPrivateProfileString` lee el título del Game.ini, `HTTPLite` falso, ~59 FPS, guarda y la partida persiste al
recargar sin volver a pedir el .zip) · ✅ chromium/threaded juego de prueba (con y sin memoria propia) ·
✅ chromium/unthreaded · ✅ webkit/unthreaded · ❌ webkit/threaded (esperable, ver error 8 de la Etapa 1).
Memoria del juego de prueba: 128 → 184 MB.

**Falta (Etapas 2+3):**
- **Decimotercera prueba del usuario** (Etapa 4): ver «Etapa 4 — hecho» (la app anda; arreglo del respaldo elegido como juego).
- **Tirones de la duodécima prueba** (GC de Ruby, Pokémon salvajes visibles, mochila, `expicon.png`, ~190 ms
  del motor en combate): ver arriba. Para la Etapa 5 o antes si molestan.
- **Tirones al cambiar de mapa** (250–670 ms, ver la undécima prueba): lo que pesa es `Spriteset_Map.new`:
  cargar tileset/autotiles (100–230 ms), imágenes y `Sprite_Character.new`. Candidatos, midiendo **dentro
  del motor**: no vaciar toda la caché de imágenes en cada traslado (`RPG::Cache.clear`) si la memoria
  alcanza (los tilesets y seguidores se volverían a usar sin leerlos), que las huellas (Marin's Footprints)
  no lean `steps*.png` del disco en cada paso, y recordar los últimos mapas que soltó el `MapFactory`.
- **Cartel del turbo**: `425_Turbo.rb` carga `Graphics/Pictures/TurboN` de archivo en cada cuadro durante 150
  cuadros después de cambiar de velocidad (~144 imágenes de más): cargarlo una vez y reusarlo.
- **Mapa de 81 eventos a ~50 FPS** (Ruby 9–11 ms, motor ~10 ms): lo que pesa es el **Ruby** de Añil (las
  llamadas simples al motor son baratas, ver la capa descartada en la compatibilidad v10). Ideas, siempre
  midiendo **dentro del motor** antes de publicar: reemplazos equivalentes de métodos de Añil que hacen
  trabajo de más (como los tiles), p. ej. Overworld Shadows EX (`418`) actualiza la sombra de todos los
  eventos aunque estén fuera de pantalla; ver cuánto es dibujo del motor (~10 ms); y, más riesgoso, quitar
  los chequeos de límites de memoria del runtime de wasm2c (todo Ruby más rápido).
- Tirones en combate al cargar imágenes/sonidos por primera vez (el log muestra búsquedas con varias extensiones,
  p. ej. `SLEEP.gif`, «GUI sel decision»): ver si conviene recordar lo que no existe o precargar.
- Idea a futuro (riesgosa): el runtime de wasm2c del motor revisa los límites de memoria en cada acceso
  (`WASM_RT_MEMCHECK_GUARD_PAGES` sin definir); quitarlo aceleraría todo Ruby, pero un error de Ruby podría
  corromper memoria en vez de cerrarse. No se hizo.
- Teclado de verdad para escribir: parche del core para pasar los caracteres de libretro a `Input.gets`
  (`retro_keyboard_callback` ya recibe `character`) + un campo de texto de la página que abra el teclado del iPhone.
- Si las lecturas de imágenes/sonido (lado C++ del motor) también resultan lentas: parche del motor para no
  descartar el búfer en cada lectura (p. ej. `PHYSFS_setBuffer` en los archivos que abre `wasi.cpp`, o no hacer
  `PHYSFS_seek` si ya está en esa posición).
- Corregir lo que falle de Añil (scripts, Win32API, online/actualizador, memoria > 1 GB…).
- `.rar`/`.7z` (hoy solo `.zip`; en el iPhone, Archivos → mantener apretado → «Comprimir» arma un .zip).
- Respaldo/importación para el motor sin hilos (IndexedDB), si hace falta.
- Prueba automática con los scripts oficiales de Essentials v21.1 (del repo público; armar los datos mínimos) —
  quedó en pausa por el cambio de plan (hoy el CI baja solo `001_TilemapRenderer.rb` para probar los tiles).
- Acelerar la descompresión con muchos archivos chicos (~2 ms por archivo en Chromium) si en el iPhone es lenta.

**Problemas conocidos / riesgos nuevos:**
- Si el .zip trae nombres con acentos o ñ codificados en una página de códigos rara (zips hechos en Windows sin
  UTF-8), zip.js los lee como CP437; se avisa en el log ("letras no ASCII").
- "Mi juego" solo existe en el motor con hilos (necesita OPFS). El motor sin hilos sigue solo con el juego de prueba.
- Si iOS suspende la página durante la descompresión (pantalla bloqueada, cambiar de app), hay que volver a elegir
  el .zip (no se reanuda).

### Etapa 4 — hecho (rama `claude/epic-babbage-cmr7xa` → `main`)
- **FPS al lado de la ✕** (pedido del usuario): letra de 12 px, 75 % de opacidad, y el color va de **verde**
  cerca del objetivo (≥ 57 de 60) pasando por amarillo (~45) hasta **rojo** con la mitad o menos (≤ 30):
  tono HSL `140 × (fps/objetivo − 0,5) / 0,45`. Con «Modo ahorro» el objetivo es 30, así que 30 se ve verde.
- **Botones** (pedido del usuario): sin «Correr» (B mantenido corre, como en Game Boy; la tecla Shift del motor
  sigue siendo `Input::A`), A y B de 60 → **68 px** (y letra de 20 px), y sin «💾 Respaldar» ni «📥 Importar»
  en la barra de arriba (quedan ✕, FPS y Log).
- **Pantalla completa = app en la pantalla de inicio**: en el iPhone Safari no deja pantalla completa en una
  página (la API Fullscreen no existe para páginas en iPhone); una página agregada a la pantalla de inicio se
  abre sin las barras de Safari. `web/public/manifest.webmanifest` («Añil», `display: standalone`,
  `start_url: ./play.html?v=threaded`), ícono propio (`web/scripts/make-icons.mjs`: fondo añil, cruceta y dos
  botones; nada de Pokémon) y metas de Apple (`apple-mobile-web-app-capable`, título «Añil», barra de estado
  `black-translucent`) en `index.html` y `play.html`. `web/src/app-mode.js` detecta la app
  (`navigator.standalone` / `display-mode: standalone`); el log dice `Modo: app de la pantalla de inicio`.
- **Almacenamiento aparte**: en el iPhone la app de la pantalla de inicio guarda sus datos aparte de Safari →
  adentro hay que elegir el .zip otra vez y traer las partidas. Sin botones durante el juego:
  - En Safari, el Inicio muestra la guía **«📲 Pantalla completa»** (no aparece en la app): 1) «📤 Guardar mis
    partidas en Archivos» (arma el .zip al abrir el Inicio, así la hoja de compartir se abre enseguida
    después del toque; si no hay partidas dice que el paso no hace falta), 2) Compartir → «Agregar a
    inicio», 3) abrir la app, elegir el .zip y traer las partidas.
  - En la app, mientras no tenga partidas, el menú del juego muestra **«📥 Traer mis partidas de Safari»**
    (se va después de traerlas). Ya no se importa con el juego andando (se quitó la recarga con importación
    pendiente; si quedó una de antes, se aplica igual al abrir).
  - En Safari, si no hay almacenamiento persistente, el menú del juego avisa que Safari puede borrar todo a
    los 7 días sin abrir la página y sugiere la pantalla de inicio. En la app se espera `Almacenamiento
    persistente: sí` (para confirmar en el iPhone).
- Prueba automática: botones (sin Correr ni respaldo arriba, A y B de 68 px), manifest e íconos servidos,
  «Guardar mis partidas» desde el Inicio (se descarga el .zip), y en un navegador limpio con
  `navigator.standalone = true`: el Inicio sin la guía, «Traer mis partidas» en el menú del juego, que se
  vaya al traerlas y que el juego diga «Arranques: 2».
- **Verificado en el CI** (commit `9c7fc61`, run 50549347685): ✅ manifest e íconos (3/3 + apple-touch-icon) ·
  ✅ botones (sin Correr ni respaldo arriba, A y B de 68 px) en todas las variantes que arrancan · ✅ guardar
  partidas desde el Inicio (`anil-partida-….zip`) · ✅ app: el Inicio sin la guía · ✅ app: «Traer mis
  partidas de Safari» (botón sí → se va · Arranques: 2) · ✅ todo lo anterior con el .zip subido.
  ❌ webkit con hilos (esperable) y ❌ chromium juego de prueba con hilos: **el montaje de OPFS se trabó dos
  veces seguidas** (el vigía avisó, recargó y volvió a trabarse). Es una falla intermitente del Chromium del
  CI que ya había aparecido (run 50529598201: en el juego grande; este run: también en el .zip subido, que
  al recargar arrancó); ese camino no cambió en esta etapa. Si se vuelve frecuente: investigar el montaje
  de OPFS del core (en el iPhone nunca pasó).
- **Verificado en el CI y publicado** (commit `fc022c8`, run 50550563535, con los FPS al lado de la ✕ y su
  color): ✅ todas las variantes (incluido el juego de prueba con hilos: la traba de OPFS del run anterior
  fue intermitente) y ✅ los chequeos nuevos; ❌ solo webkit con hilos (esperable).

- **Decimotercera prueba del usuario** (19-dic-2026, sitio `96c1c4a`, desde la app de la pantalla de inicio):
  ✅ `Modo: app de la pantalla de inicio (pantalla completa)` y ✅ `Almacenamiento persistente (al abrir): sí`
  (en la app el iPhone no borra los datos a los 7 días). En el primer intento el juego no arrancó: en
  «📦 Elegir el .zip del juego» se eligió por error un **respaldo de partidas** (`anil-partida-2026-12-19-2015.zip`,
  6 archivos, 1 MB, con `saves/mkxp.json`) y la página lo aceptó como juego (la raíz se elegía solo por tener
  Game.ini o mkxp.json) → el motor: `Failed to parse mkxp.json`, `Could not read Game.ini`, `Errno::EINVAL` en
  Marshal y «Game threw an exception». El usuario eligió después el .zip correcto: **«Ya funciona»**.
- **Arreglo preparado, NO publicado y descartado** (el usuario pidió no seguir arreglando lo que ya anda y
  después decidió no incluirlo): commit `a919128` de la rama `claude/epic-babbage-cmr7xa`, deshecho en el commit
  siguiente. Recuperarlo con `git checkout a919128 -- web/src/unzip-worker.js web/src/play.js
  web/scripts/smoke.mjs`. Qué hace: la raíz del juego tiene que tener Game.ini (o mkxp.json) **y** los datos
  del juego (`Data/*.rxdata`/`.rvdata`/`.rvdata2` o `Game.rgssad`/`.rgss2a`/`.rgss3a`); un respaldo de partidas
  (`anil-respaldo.json`, o todo bajo `saves/`) se rechaza con «es un respaldo de partidas, no el juego» y qué
  elegir; otro .zip, con «no parece un juego de RPG Maker / Essentials». El rechazo pasa antes de escribir
  nada. Prueba automática: en la app, elegir el respaldo como juego se rechaza y después el .zip del juego
  anda. Probado en Chromium local; en el CI (run 50553401481) el job terminó bien, pero no se revisó el
  RESUMEN.
- **Actualizaciones en la app de la pantalla de inicio**: la app abre la página de internet cada vez (el
  service worker solo agrega las cabeceras de aislamiento, no guarda copias), así que se actualiza sola: no
  hay que volver a agregarla. Para tomar una versión nueva: cerrarla del todo (deslizar hacia arriba en el
  selector de apps) y abrirla; GitHub Pages puede tardar hasta ~10 min en servir lo nuevo (caché de 10 min).
  **No borrar el ícono**: en iOS borrar la app de la pantalla de inicio borra sus datos (juego y partidas).
  El log dice la versión en `Sitio <commit>`.

### Etapa 5 — hecho (rama `claude/peaceful-babbage-d9pxul` → `main`)
- **Barra de arriba** (`web/play.html`): solo la ✕ y los FPS. Se quitaron `#variant` («threaded + OPFS»), `#mem`
  (MB de memoria) y `#logbtn`. La variante y la memoria siguen en el log (`Variante: …`, `Memoria wasm: N MB`).
- **Log escondido**: mantener apretado el contador de FPS **2 s** abre el panel de siempre (con «Copiar log»);
  un toque corto no hace nada y no hay nada en pantalla que lo delate. `#fps` con `user-select: none`,
  `-webkit-touch-callout: none`, `touch-action: none` y sus `touchstart/move/end` cancelados (sin lupa ni menú
  de iOS); zona de toque un poco más grande e invisible (`::after`, sin tapar la ✕). `openLog()` en `log.js`.
- **Sin FPS no hay gesto** (antes de jugar o si el motor falla al arrancar): con un mensaje de error
  (`setStatus` que empieza con «❌») aparece **«📋 Ver el log»** debajo; el aviso de «el juego se cerró» y el del
  vigía del arranque traen su botón «📋 Log». Los textos que decían «Tocá «Log» (arriba a la derecha)» ahora
  nombran ese botón. Nada de esto se ve jugando normalmente.
- Sin vibración (el usuario no la quiere) y el HUD igual (botones, FPS, ✕).
- Prueba automática: `barra de arriba: solo ✕ y FPS` y `log escondido: se abre manteniendo apretados los FPS 2 s`
  (toque corto de 0,3 s → no abre; a 1,2 s sigue cerrado; a 2,5 s abierto), después «Copiar log» como antes.
  Probado en Chromium local (sin motor).
- **Pantalla de carga** (pedido del usuario, 20-dic-2026, después de ver la Etapa 5 publicada en `d9ee13d`): después
  de «Jugar», el cuadro de carga muestra **solo «Cargando.» → «Cargando..» → «Cargando...»** en bucle (cada 0,5 s,
  ancho fijo) hasta el primer cuadro. Se quitaron de la pantalla la fase, los segundos y el script actual; la fase
  y cuánto tardó cada una siguen en el log (`Carga: «…» tardó X s`). Prueba automática: `pantalla de carga: solo
  «Cargando.» «Cargando..» «Cargando...» en orden` (anota todo texto que muestre el cuadro). Las pantallas de antes
  de «Jugar» (descargar/preparar el motor) no cambiaron. **Verificado en el CI** (commit `0a073b8`, run 50559833429:
  la prueba ahora mira el cuadro desde antes del toque) y **por el usuario en el iPhone** (sitio `c10aa71`). En Añil Online la
  reemplazó el huevo (arriba, punto 15).
- **Cerrada el 20-dic-2026**: el usuario confirmó la barra, el log escondido y la pantalla de carga.
- **Verificado en el CI** (commit `87bb97e`, run 50555857610): ✅ `barra de arriba: solo ✕ y FPS («✕ 60 FPS / 60»)`,
  ✅ `log escondido … (OK)` y ✅ `copiar log` en chromium con hilos (con el .zip subido y el juego de prueba con y
  sin memoria propia), chromium sin hilos y webkit sin hilos · ✅ todo lo anterior; ❌ webkit con hilos (esperable).

### Variante elegida para las etapas siguientes: **threaded + OPFS**
- **Rendimiento**: en el iPhone mantiene **60 FPS con 300 sprites**; unthreaded baja a ~48 FPS (todo el
  código pasa por Asyncify, que es más lento). Essentials/Añil con mapas, eventos y Pokémon en el mapa
  van a exigir más que el juego de prueba.
- **Memoria**: el juego se lee **desde OPFS** a medida que se necesita; en unthreaded el juego entero va a
  la RAM (MEMFS). Añil pesa cientos de MB → en unthreaded es muy probable que Safari cierre la pestaña.
- **Partidas**: se escriben directo en OPFS (persisten sin copias periódicas a IndexedDB).
- **Requisito**: `crossOriginIsolated` (funciona en Safari y Brave de iPhone con el arreglo de COEP).
- **unthreaded queda solo de reserva** (navegadores sin `crossOriginIsolated`); no se le agregan
  funciones nuevas salvo que haga falta. El usuario confirmó (19-dic-2026) que casi no la usa: solo el motor
  con hilos. En la prueba automática se mantiene para que no se rompa, sin invertir más en ella.

## 6. Próximo paso: **ninguno fijo — las 5 etapas están cerradas** (20-dic-2026)
Solo si el usuario lo pide: los tirones pendientes (sección 5, «Falta (Etapas 2+3)»: GC de Ruby, Pokémon salvajes
visibles, mochila, cambio de mapa, cartel del turbo), teclado de verdad para escribir, `.rar`/`.7z`, o la pantalla
de antes de «Jugar» con «Cargando…» (hoy dice «Descargando el motor…», «Listo»). Modelo recomendado para los
tirones: **Opus, esfuerzo alto** (hay que medir dentro del motor); para retoques de la página: **Opus, esfuerzo medio**.

### Lo que se pidió para la Etapa 5 (hecho)
Modelo recomendado: **Opus, esfuerzo medio** (página, CSS y app de la pantalla de inicio; rarezas de iOS).

**Lo que pidió el usuario para la Etapa 5** (19-dic-2026; quiere cambios chicos y directos, pocos tokens):
1. **Sin vibración** al tocar los botones: no la quiere (no hacer nada).
2. **El HUD está perfecto** («el hud está perfecto»): no cambiar botones, FPS (posición, color, fondo) ni la
   ✕.
3. **Quitar de la barra de arriba**: el texto «threaded + OPFS» (`#variant`), los **MB de memoria** (`#mem`)
   y el botón **«Log»**. Basta con ocultarlos (el log se sigue juntando en memoria para poder copiarlo).
4. **Log escondido**: se abre **manteniendo apretado el contador de FPS** (~2 s). Palabras del usuario:
   «abrir manteniendo presionado los fps pero sin un cuadro, que esté bien escondido» → nada en la pantalla
   que delate que existe (ni botón, ni ícono, ni aviso, ni pista al tocar los FPS normalmente). Al abrirse,
   la ventana del log puede ser la de siempre (con «Copiar log»). Cuidar que mantener apretado no seleccione
   texto ni abra el menú de iOS (lupa/copiar): `user-select: none`, `-webkit-touch-callout: none`.
5. **Arreglo del respaldo: NO incluirlo** (el usuario, 19-dic-2026: «No lo incluyas»). No recuperar el
   commit `a919128` ni volver a proponerlo.
6. Al terminar: prueba automática (ajustar los chequeos que buscan `#variant`, `#mem` o el botón Log), CI,
   PLAN.md, publicar, y darle al usuario qué probar en el iPhone (cerrar la app del todo y abrirla).

Opcional, solo si el usuario lo pide: los tirones pendientes (sección 5, «Falta»).

Actualizaciones en la app de la pantalla de inicio: se actualiza sola (cerrarla del todo y abrirla; Pages
tarda hasta ~10 min). No hace falta volver a agregarla; **no borrar el ícono** (se borran el juego y las
partidas).

Pasos si hay que volver a cargar el juego (en Safari o en la app):
1. Abrir la página (o la app) → **«Cargar juego»** (la 1ª vez se recarga sola una vez).
2. **«📦 Elegir el .zip del juego»** → Examinar → el .zip de Añil en Archivos. Esperar con la pantalla encendida
   (no cambiar de app) hasta que diga «Listo».
3. **«▶ Jugar «…»»**. Las próximas veces entra directo (el juego queda guardado en el iPhone).
4. Reportar: cuánto tardó la descompresión, si arranca, FPS (arriba), cualquier mensaje que aparezca en
   pantalla, y el log (mantener apretados los FPS 2 s, o «📋 Ver el log» si hubo un error → «Copiar log»).

A tener en cuenta:
- **Regla 7**: nada de Añil/Essentials en el repo ni en la página. Para probar Essentials en el CI se puede bajar
  el repo oficial (`Maruno17/pokemon-essentials`, tag `v21.1`: scripts + PBS) dentro del job, sin publicarlo.
- Desde la sesión de desarrollo **no** se pueden crear releases ni disparar el workflow a mano: para iterar,
  subir a la rama `claude/**` (el CI compila y corre la prueba automática sin publicar) y leer el log del job
  "Prueba automática del motor" con `gh api …/actions/jobs/<id>/logs`.
- Para probar la descompresión sin el motor: armar un .zip falso y abrir `play.html` con Playwright (ver la
  sección "Etapas 2+3 — hecho").

## 7. Referencias
- mkxp-z: https://github.com/mkxp-z/mkxp-z (PR #255: https://github.com/mkxp-z/mkxp-z/pull/255)
- Rama libretro: https://github.com/white-axe/mkxp-z/tree/libretro
- Demo web libretro: https://white-axe.github.io/mkxp-z-libretro-emscripten/ (código: https://github.com/white-axe/mkxp-z-libretro-emscripten)
- mkxp-web: https://github.com/pulsejet/mkxp-web
- Nostalgist.js: https://nostalgist.js.org/
- coi-serviceworker: https://github.com/gzuidhof/coi-serviceworker
- Añil 4.x releases: https://github.com/Pokemon-Fan-Games/AnilDefinitiveEdition-Releases
