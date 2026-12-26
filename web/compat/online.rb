# ---------------------------------------------------------------------------------------------
# AÑIL ONLINE — el modo cooperativo (la página pega este archivo al final de zz-anil-web.rb).
#
# Etapa O1: ver al otro jugador (y al Pokémon que lo sigue) caminando en el mapa.
# Etapa O2: choca con el otro jugador, se le puede hablar (A) y se intercambian Pokémon (online-trade.rb).
# Etapa O3: nadie pasa de gimnasio sin el otro (online-gyms.rb), y los dos juegan con las mismas reglas (online-rules.rb).
# Etapa O4: batallas dobles juntos (online-duo.rb y online-state.rb) y combates amistosos (online-duel.rb).
# Y además: regalarse objetos y dinero (online-gift.rb), verse en el mapa de la región (online-map.rb), mirar en vivo el
# combate del otro (online-watch.rb), los mismos salvajes en el mapa de los dos (online-wild.rb) y disfraces (online-outfit.rb).
# Si el navegador le corta los gráficos al juego, online-redraw.rb dibuja todo otra vez cuando vuelven.
#
# Canal con la página (ella maneja la conexión con el otro teléfono; acá no hay red):
#   - de la página a Ruby: «buzón» del motor (core-patches/mkxp-z-0003): $stdin.sysread(65536) devuelve líneas, o
#     "\n" si no hay nada nuevo. "L\t…" las escribe la página de este teléfono; "R\t…" vienen del otro jugador (no
#     son de confianza: se revisa cada dato antes de usarlo).
#   - de Ruby a la página: líneas del log "[anil-web] »o …" (van al otro jugador), "»e …" (respuesta de medición), "»w …"
#     (botón 👁: 0 no hay nada para mirar, 1 el otro está en un combate, 2 mirando), "»a …" (aviso del otro: la página lo
#     muestra un rato sobre el juego, con su nombre adelante) "»j …" (1: los dos en el mismo mapa), "»r …" (un gesto),
#     "»k …" (los efectos al caminar que tengo), "»v …" (cómo quedo con mi disfraz) y "»b" (se dibujó todo otra vez con un
#     menú abierto).
# Mensajes entre jugadores (campos separados por tabulador):
#   H <protocolo> <versión del juego> <nombre> <1 si es respuesta> <id de entrenador> <medallas> <clase de entrenador> <color>
#     <disfraz>
#     saludo; se repite si cambia algo (medallas: un bit por cada una; id 0: todavía no abrió su partida; color: el del
#     contorno de su nombre, RRGGBB, o nada; disfraz: gorro,su color,remera,pantalón)
#   P <mapa> <x> <y> <dirección> <gráfico> <tono> <ms por cuadro> <oculto> <actividad>
#     <mapa> <x> <y> <dirección> <gráfico> <tono>                       lo mismo del Pokémon que sigue (o nada)
#     <escalera>;<salto>;<montura>;<escalera>;<salto>                   cómo se los dibuja (o nada): ver AnilOnline#look
#   M <nombre del mapa>
#   B …                                                                 reglas de la partida (online-rules.rb)
#   T …                                                                 intercambio (online-trade.rb)
#   G …                                                                 regalo (online-gift.rb)
#   D …                                                                 combate juntos (online-duo.rb) o amistoso (online-duel.rb)
#   W …                                                                 mirar el combate del otro (online-watch.rb)
#   V …                                                                 los salvajes que se ven en el mapa (online-wild.rb)
#   E <cara>                                                            un gesto (online-emotes.rb)
#   N …                                                                 algo que le pasó al otro (online-news.rb)
#   F …                                                                 los efectos al caminar (online-steps.rb)
# ---------------------------------------------------------------------------------------------
module AnilOnline
  PROTO = 5 # si cambia lo que se mandan, los dos tienen que tener la misma versión de la página
  READ = 65_536 # tamaño que reconoce el buzón del motor: no cambiar sin cambiar el parche
  HEARTBEAT = 2.0 # s: cada cuánto se repite la posición aunque no cambie
  IDLE_EVERY = 15 # sin conexión, el buzón se mira cada tantos cuadros
  PUSH_THROUGH = 1.5 # s empujando al otro jugador para poder pasar (si tapa un pasillo, nadie queda encerrado)
  FREE, MENU, BATTLE, BUSY, TRADING, WATCHING = 0, 1, 2, 3, 4, 5 # actividad
  RICHER = [2, 2, 2, 1.5].freeze # cuánto más pagan los entrenadores, según las medallas (después, lo último)

  @on = false
  @session = 0 # cambia con cada conexión
  @off = false # el motor no tiene buzón
  @rest = String.new
  @n = 0
  @friend = nil
  @figures = {}
  @sprites = {}
  @notice = nil

  class << self
    attr_reader :friend, :figures, :session
    attr_accessor :doing # actividad mientras hay una conversación abierta con el otro jugador

    def log(msg)
      AnilWeb.log("online: #{msg}")
    end

    def connected?
      @on
    end

    def out(kind, *fields)
      text = fields.map { |f| f.to_s.gsub(/[\t\r\n]/, " ") }.join("\t")
      $stdout.puts("[anil-web] »#{kind} #{text}")
      $stdout.flush rescue nil
    end

    # Aviso de algo que hizo el otro, sin cortar el juego. Empieza con el verbo: el nombre lo pone la página.
    def news(text)
      out("a", text)
    end

    # Una vez por cuadro (Graphics.update), en cualquier pantalla del juego
    def tick
      return if @off
      @n += 1
      Watch.tick
      Outfit.tick
      return if !@on && @n % IDLE_EVERY != 1
      receive
      return unless @on
      send_state
      Wild.tick if @n % Wild::EVERY == 0
    rescue StandardError => e
      AnilWeb.log_once("online:#{e.class}:#{e.message}", "online: #{e.class}: #{e.message} (#{(e.backtrace || [])[0]})")
    end

    def receive
      @buf ||= String.new(capacity: READ)
      begin
        STDIN.sysread(READ, @buf)
      rescue EOFError, SystemCallError, IOError => e
        @off = true
        log("este motor no tiene buzón (#{e.class}): no se puede jugar en cooperativo")
        return
      end
      return if @buf == "\n" && @rest.empty?
      @rest << @buf.b
      while (i = @rest.index("\n".b))
        line = @rest.slice!(0, i + 1).chomp.force_encoding("UTF-8")
        next if line.empty?
        handle(line.scrub("?").split("\t", -1))
      end
    end

    def handle(f)
      case f[0]
      when "L" then local(f[1], f[2..-1] || [])
      when "R" then remote(f[1], f[2..-1] || []) if @on
      end
    end

    def local(kind, a)
      case kind
      when "E" then out("e", a[0])
      when "W" then Watch.clicked
      when "G" then Emotes.show(:me, a[0])
      when "F" then Steps.asked(a)
      when "O" then Outfit.asked(a)
      when "H" then AnilWeb.screen_hz = a[0].to_i
      when "B" then Redraw.asked
      when "N"
        @color = a[0].to_s
        introduce if @on
      when "C"
        @on = a[0] == "1"
        @session += 1
        forget
        return log("sin conexión con el otro jugador") unless @on
        log("conectado con el otro jugador")
        hello(false)
      end
    end

    def remote(kind, a)
      case kind
      when "H"
        ver = a[1].to_s[0, 20]
        was = @friend
        type = a[6].to_s =~ /\A\w{1,60}\z/ && GameData::TrainerType.exists?(a[6].to_sym) ? a[6].to_sym : nil
        @friend = { name: a[2].to_s.delete("\\\\<>")[0, 16], version: ver, proto: a[0].to_i, id: a[4].to_i, badges: a[5] ? a[5].to_i & 0xFF : nil, type: type,
                    color: a[7].to_s[/\A\h{6}\z/], look: Outfit::Look.read(a[8].to_s.split(",")) }
        log("el otro jugador es «#{@friend[:name]}» (juego #{ver}, protocolo #{a[0]}, medallas #{@friend[:badges].to_i.digits(2).sum})")
        log("⚠️ versiones distintas de la página: acá protocolo #{PROTO}, allá #{a[0]}") if @friend[:proto] != PROTO
        log("⚠️ versiones distintas: acá #{game_version}, allá #{ver}") if ver != game_version && !ver.empty? && !game_version.empty?
        @sprites.each_value(&:relabel)
        hello(true) unless a[3] == "1"
        Trade.repeat_pending
        Gift.repeat_pending
        Duo.greeted
        Watch.greeted
        Gyms.remember if in_game?
        News.badges(was)
      when "B" then Rules.receive(a)
      when "T" then Trade.receive(a)
      when "G" then Gift.receive(a)
      when "D" then Duo.receive(a)
      when "W" then Watch.receive(a)
      when "E" then Emotes.show(:player, a[0])
      when "N" then News.receive(a)
      when "F" then Steps.receive(a)
      when "V" then Wild.receive(a)
      when "P"
        look = a.size == 10 || a.size == 16 ? a.pop.split(";") : []
        place(:player, a[0, 9], look[0, 3])
        a.size >= 15 ? place(:follower, a[9, 6] + [a[6], "0", "0"], look[3, 2]) : @figures.delete(:follower)
      end
    end

    def forget
      @friend = nil
      @figures.clear
      @last = nil
      @last_map = nil
      Watch.forget
      Rules.forget
      Wild.forget
      Emotes.dispose
      Steps.forget
      dispose_sprites
    end

    def game_version
      @version ||= (defined?(Settings::GAME_VERSION) ? Settings::GAME_VERSION : "").to_s
    end

    # Hay una partida abierta. La introducción no cuenta (elegir aspecto, nombre y modo de juego, en mapas que hacen de
    # menú): ahí el juego deshabilita su menú, y todavía no hay nada que compartir.
    def in_game?
      return false unless defined?($player) && $player && $game_map && $game_player && $map_factory
      !$game_system.menu_disabled && $game_map.map_id != $data_system.start_map_id
    end

    # Quién soy: nombre, id, medallas (sin una partida abierta: nadie) y, elegidos en la página, el color de mi nombre y mi disfraz
    def me
      (in_game? ? [$player.name.to_s, $player.id, Gyms.mask, $player.trainer_type] : ["", 0, 0, ""]) << @color.to_s << Outfit.mine.to_a.join(",")
    end

    # Si algo cambió desde el último saludo, se saluda ya (el otro contesta con lo que le haya quedado pendiente)
    def introduce
      hello(true) if me != @said
    end

    def hello(reply)
      @said = me
      out("o", "H", PROTO, game_version, @said[0], reply ? 1 : 0, *@said[1..])
      Rules.tell
      Steps.tell
      @last = nil
      @last_map = nil
    end

    # (si se corta la conexión en medio de algo, se sigue sabiendo con quién era)
    def friend_name
      n = (@friend || {})[:name].to_s
      @last_name = n unless n.empty?
      @last_name || "tu amigo"
    end

    # Las dos páginas y los dos juegos son la misma versión (para intercambiar hace falta)
    def compatible?
      @friend && @friend[:proto] == PROTO && @friend[:version] == game_version
    end

    def activity
      return FREE unless $game_temp
      return WATCHING if Watch.view
      return BATTLE if $game_temp.in_battle
      return @doing if @doing
      return MENU if $game_temp.in_menu
      return BUSY if !$scene.is_a?(Scene_Map) || $game_temp.message_window_showing || $game_temp.player_transferring ||
                     pbMapInterpreterRunning? || $game_player.move_route_forcing || $PokemonGlobal.forced_movement?
      FREE
    rescue StandardError
      FREE
    end

    def body(c)
      [c.map.map_id, c.x, row(c)[0], c.direction, c.character_name, c.character_hue.to_i]
    end

    # Fila en la que está un personaje, y cuántos píxeles más abajo se lo dibuja. En las escaleras de costado (Marin Side
    # Stairs) el juego lo deja en la fila de la que salió y solo corre el dibujo, en línea recta desde la mitad de la primera
    # casilla hasta la mitad de la última; recién ahí le cambia la fila (acá, en cuanto va a esa casilla).
    def row(c)
      return [c.y, 0] unless c.respond_to?(:on_stair?) && c.on_stair?
      down = c.stair_end_y - c.stair_start_y
      steps = (c.stair_end_x - c.stair_start_x).abs
      done = (c.x - c.stair_start_x) * (c.stair_end_x <=> c.stair_start_x)
      return [c.y, 0] if done <= 0
      return [c.y + down, 0] if done >= steps
      [c.y, down * Game_Map::TILE_HEIGHT * (2 * done - 1) / (2 * steps - 2)]
    end

    # Pokémon que sigue al jugador (Following Pokemon EX), si se ve
    def follower
      return nil unless defined?(FollowingPkmn) && FollowingPkmn.respond_to?(:get_event) && FollowingPkmn.active?
      ev = FollowingPkmn.get_event
      !ev || ev.transparent || ev.character_name.to_s.empty? || !ev.map ? nil : ev
    rescue StandardError
      nil
    end

    # Lo que se dibuja distinto de «en su casilla»: «escalera;salto;montura;escalera y salto del Pokémon que lo sigue». Va en
    # un campo al final (las páginas de una versión anterior no lo miran), y solo cuando hay algo de eso.
    def look(c, pet)
      l = [row(c)[1], hop(c), mount, pet ? row(pet)[1] : 0, pet ? hop(pet) : 0]
      l.all?(0) ? [] : [l.join(";")]
    end

    # Altura del salto que está dando (los escalones, subirse al agua…), en píxeles
    def hop(c)
      c.jumping? ? c.instance_variable_get(:@jump_peak).to_i : 0
    end

    # Va surfeando (o buceando): cuál de las monturas (FigureSprite::MOUNTS). Mientras se sube o se baja, ninguna.
    def mount
      return 0 if $game_temp.surf_base_coords
      $PokemonGlobal.surfing ? 1 : $PokemonGlobal.diving ? 2 : 0
    end

    def send_state
      return unless in_game?
      # Se vuelve a saludar cuando cambia algo: abrió otra partida, eligió el nombre o ganó una medalla
      return hello(true) if (@said.nil? || @n % 30 == 0) && me != @said
      c = $game_player
      ms = ((c.instance_variable_get(c.jumping? ? :@jump_time : :@move_time) || 0.25) * 1000).round
      pet = follower
      st = body(c) + [ms, c.transparent || c.opacity.to_i == 0 ? 1 : 0, activity] + (pet ? body(pet) : []) + look(c, pet)
      now = AnilWeb.wall
      return if st == @last && now - @last_at < HEARTBEAT
      @last = st
      @last_at = now
      out("o", "P", *st)
      return if @last_map == st[0]
      @last_map = st[0]
      out("o", "M", ($game_map.name rescue ""))
    end

    def int(v, range)
      return nil unless v.to_s =~ /\A-?\d{1,6}\z/
      n = v.to_i
      range.cover?(n) ? n : nil
    end

    def place(key, a, look = nil)
      map = int(a[0], 1..999)
      x = int(a[1], -50..999)
      y = int(a[2], -50..999)
      dir = int(a[3], 2..8)
      name = a[4].to_s
      hue = int(a[5], 0..360) || 0
      ms = int(a[6], 20..2000) || 250
      return unless map && x && y && dir && dir.even?
      return if name.size > 80 || name =~ /\.\.|[\\:\0]|\A\//
      rise, hop, mount = [-3200..3200, 0..200, 0..9].each_with_index.map { |r, i| int((look || [])[i], r) || 0 }
      (@figures[key] ||= Figure.new(key)).go(map, x, y, rise, dir, name, hue, ms, a[7] == "1", int(a[8], 0..9) || 0, hop, mount)
    end

    # --- Choque: la casilla del otro jugador no se puede pisar -------------------------------------------------

    # ¿El otro jugador está en esta casilla (de este mapa o del vecino)?
    def friend_at?(map, x, y)
      fig = @on && @figures[:player]
      return false if !fig || fig.hidden || !fig.map_id
      fx, fy = fig.tile
      return fx == x && fy == y if fig.map_id == map
      return false unless $map_factory.areConnected?(map, fig.map_id)
      $map_factory.getRelativePos(map, x, y, fig.map_id, fx, fy) == [0, 0]
    end

    # Lo pregunta Game_Player#passable?. En las escenas del juego no choca (una ruta automática no puede quedar trabada) y
    # empujando un rato se pasa.
    def blocks?(player, x, y, dir)
      return false if @figures.empty? || player.through || player.move_route_forcing || pbMapInterpreterRunning?
      nx = x + (dir == 6 ? 1 : dir == 4 ? -1 : 0)
      ny = y + (dir == 2 ? 1 : dir == 8 ? -1 : 0)
      return false unless friend_at?(player.map.map_id, nx, ny)
      now = AnilWeb.wall
      @push_from = now if !@push_last || now - @push_last > 0.6 || now < @push_last
      @push_last = now
      now - @push_from < PUSH_THROUGH
    rescue StandardError => e
      AnilWeb.log_once("online:choque:#{e.message}", "online (choque): #{e.class}: #{e.message}")
      false
    end

    # --- Hablarle al otro jugador ------------------------------------------------------------------------------

    def facing_friend?
      return false if !@on || !in_game? || @doing || !@figures[:player]
      tile = $map_factory.getFacingTile
      tile ? friend_at?(*tile) : false
    end

    # A mirando al otro jugador (antes que las demás cosas que se activan con A en el mapa)
    def talk
      @doing = BUSY
      name = friend_name
      return say("No se puede: tienen versiones distintas de la página o del juego. Recarguen los dos la página.") unless compatible?
      act = @figures[:player].activity
      log("le hablé al otro jugador#{act == FREE ? '' : " (ocupado: #{act})"}")
      case act
      when MENU then return say("#{name} está en el menú.")
      when BATTLE then return Watch.offer
      when BUSY, TRADING, WATCHING then return say("#{name} no puede atenderte ahora.")
      end
      what = pbMessage("¿Qué quieres hacer con #{name}?", ["Intercambiar Pokémon", "Regalar algo", "Combate amistoso", "Nada"], 4)
      return say("Se cortó la conexión con #{name}.") if what != 3 && !friend
      case what
      when 0 then Trade.invite
      when 1 then Gift.offer
      when 2 then Duel.invite
      end
    rescue StandardError => e
      trouble("hablar", e)
    ensure
      @doing = nil
    end

    # Un error nuestro no tiene que cerrar el juego: queda en el log
    def report(where, e)
      $game_temp.message_window_showing = false if $game_temp
      AnilWeb.log_once("online:#{where}:#{e.class}:#{e.message}",
                       "⚠️ online (#{where}): #{e.class}: #{e.message} (#{(e.backtrace || [])[0, 3].join(" ← ")})")
    end

    def trouble(where, e)
      @doing = nil
      report(where, e)
    end

    def say(text)
      pbMessage(text)
      nil
    end

    # Ventana de espera: sigue hasta que el bloque devuelve algo. Con B se cancela (devuelve :cancel).
    # sure: [pregunta, seguir esperando, cancelar], para lo que no se puede cancelar sin querer (hay quien pasa los diálogos
    # apretando B, y se le va un toque de más).
    def wait_for(text, cancel: "cancelar", sure: nil)
      win = shown = two = step = nil
      hint = cancel ? "\n(B: #{cancel})" : ""
      loop do
        unless win
          win = pbCreateMessageWindow
          win.letterbyletter = false
          two = win.height
          step = shown = nil
        end
        if step != (now = (AnilWeb.wall * 3).to_i)
          step = now
          now = text.respond_to?(:call) ? text.call : text
          # La ventana del juego muestra dos renglones: si hacen falta más, crece
          if now != shown
            shown = now
            win.resizeHeightToFit("#{now}...#{hint}", win.width)
            win.height = [win.height, two].max
            win.y = Graphics.height - win.height
          end
          win.text = now + "." * (step % 3 + 1) + hint
        end
        Graphics.update
        Input.update
        win.update
        pbUpdateSceneMap
        r = yield
        return r if r
        next unless cancel && Input.trigger?(Input::BACK)
        return :cancel unless sure
        pbDisposeMessageWindow(win)
        win = nil
        return :cancel if pbMessage(sure[0], sure[1..2], 1) == 1
      end
    ensure
      pbDisposeMessageWindow(win) if win
      Input.update
    end

    # Cada cuadro en el mapa (después de Scene_Map#update): lo que espera a que el jugador esté libre
    def on_map
      return if @doing || !in_game?
      return if activity != FREE || $game_player.moving?
      Gyms.on_map
      Rules.on_map
      News.on_map
      Steps.on_map
      Trade.on_map
      Gift.on_map
      Duel.on_map
      Duo.on_map
      Watch.on_map
    rescue StandardError => e
      trouble("mapa", e)
    end

    # Los entrenadores pagan más que en el juego (pedido de los jugadores: con los salvajes al azar puede salir cualquiera y
    # se van muchísimas Poké Balls): el doble hasta la tercera medalla, y después la mitad más.
    def richer(money)
      (money * RICHER[$player.badge_count.clamp(0, RICHER.size - 1)]).round
    end

    # Lo que se guarda dentro de la partida. Solo tipos básicos: así la abre también el juego original.
    def saved
      h = $PokemonGlobal.instance_variable_get(:@anil_online)
      $PokemonGlobal.instance_variable_set(:@anil_online, h = {}) unless h.is_a?(Hash)
      h
    end

    # Guarda la partida en su archivo (o en uno nuevo, si nunca se guardó). Devuelve si se pudo.
    def save_game
      slot = $player.save_slot if $player.respond_to?(:save_slot)
      slot ||= SaveData.get_new_manual_slot if SaveData.respond_to?(:get_new_manual_slot)
      ok = slot ? Game.save(slot) : Game.save
      log("⚠️ no se pudo guardar la partida") unless ok
      ok
    rescue StandardError => e
      log("⚠️ no se pudo guardar la partida: #{e.class}: #{e.message}")
      false
    end

    # Después de dibujar el mapa (Scene_Map#updateSpritesets)
    def draw
      return dispose_sprites if !@on || @figures.empty? || !in_game?
      now = AnilWeb.wall
      dt = (now - (@drawn_at || now)).clamp(0.0, 0.25)
      @drawn_at = now
      @figures.each_value { |fig| fig.update(dt) }
      @sprites.each_key.to_a.each { |k| @sprites.delete(k).dispose unless @figures[k] }
      @figures.each do |key, fig|
        spr = (@sprites[key] ||= FigureSprite.new(Spriteset_Map.viewport, fig))
        spr.update
      end
      notice(*(Duo.notice || Watch.notice))
    rescue StandardError => e
      AnilWeb.log_once("online:draw:#{e.class}:#{e.message}", "online (dibujo): #{e.class}: #{e.message} (#{(e.backtrace || [])[0]})")
      dispose_sprites
    end

    # Cartel arriba de la pantalla, sin cortar el juego. Si es por algo nuevo (id), además el «!» con su sonido.
    def notice(id = nil, text = nil)
      return if @notice&.text == text
      @notice&.dispose
      @notice = nil
      return unless text
      @notice = Notice.new(text)
      return if @noticed == id
      @noticed = id
      $scene.spriteset&.addUserAnimation(Settings::EXCLAMATION_ANIMATION_ID, $game_player.x, $game_player.y, false, 2)
    end

    # Letra chica del juego, en blanco (el color se copia: guardar b.font.color y volver a ponerlo no sirve)
    def small_font(bitmap, size)
      f = bitmap.font
      f.name = MessageConfig.pbGetSmallFontName if defined?(MessageConfig) && MessageConfig.respond_to?(:pbGetSmallFontName)
      f.size = size
      f.color = Color.new(255, 255, 255)
    end

    # Dónde termina, arriba, lo que se dibuja del otro jugador (nada: no se lo ve)
    def figure_top
      @sprites[:player]&.top
    end

    # Su dibujo y sus pies, para lo que lo acompaña (online-steps.rb)
    def figure_body
      @sprites[:player]&.body
    end

    def dispose_sprites
      @sprites.each_value(&:dispose)
      @sprites.clear
      @notice&.dispose
      @notice = nil
    end

    # Se llama cada tanto (con los ajustes de la sección 10) hasta que el juego definió sus clases
    def install
      return if @installed || !defined?(Scene_Map) || !defined?(Spriteset_Map) || !Spriteset_Map.respond_to?(:viewport)
      return unless Scene_Map.method_defined?(:updateSpritesets) && Scene_Map.method_defined?(:disposeSpritesets)
      @installed = true
      AnilWeb.wrap(Scene_Map, :updateSpritesets, "online") do |orig, args, blk|
        if $scene.equal?(self)
          AnilOnline::Redraw.frame(self)
          AnilOnline::Wild.frame
        end
        r = __send__(orig, *args, &blk)
        AnilOnline.draw
        AnilOnline::Steps.draw
        AnilOnline::Emotes.draw if AnilOnline.connected?
        r
      end
      AnilWeb.wrap(Scene_Map, :disposeSpritesets, "online") do |orig, args, blk|
        AnilOnline::Emotes.dispose
        AnilOnline::Steps.dispose
        AnilOnline.dispose_sprites
        __send__(orig, *args, &blk)
      end
      AnilWeb.wrap(Scene_Map, :update, "online") do |orig, args, blk|
        r = __send__(orig, *args, &blk)
        AnilOnline.on_map if $scene.equal?(self)
        r
      end
      AnilWeb.wrap(Game_Player, :passable?, "online") do |orig, args, blk|
        r = __send__(orig, *args, &blk)
        r && !AnilOnline.blocks?(self, args[0], args[1], args[2])
      end
      AnilWeb.wrap(Game_Event, :start, "online") do |orig, args, blk|
        AnilOnline::Gyms.blocked?(self) ? nil : __send__(orig, *args, &blk)
      end
      AnilWeb.wrap(EventHandlers.singleton_class, :trigger, "online") do |orig, args, blk|
        args[0] == :on_player_interact && AnilOnline.facing_friend? ? AnilOnline.talk : __send__(orig, *args, &blk)
      end
      AnilWeb.wrap(NPCTrainer, :base_money, "online") { |orig, args, blk| AnilOnline.richer(__send__(orig, *args, &blk)) }
      MapPin.install
      Rules.install
      Duo.install
      Duel.install
      Watch.install
      Wild.install
      News.install
      Outfit.install
      log("listo para mostrar al otro jugador (juego #{game_version})")
    end
  end

  # Entregas que un corte no puede perder ni duplicar (intercambios y regalos). Quien entrega guarda su partida con el aviso
  # pendiente adentro, lo manda («done»), y lo repite cada vez que se encuentran hasta que el otro contesta «ack». Quien recibe
  # lo aplica una sola vez (recuerda los ids ya hechos) y contesta recién cuando pudo guardar.
  # El módulo que lo usa define `tell`, y OUTBOX e INBOX: con qué nombre se guardan los pendientes y los ids.
  module Delivery
    KEEP = 300 # ids que se recuerdan
    RETRY = 30 # s entre un intento de guardar y el siguiente

    def outbox
      AnilOnline.saved[self::OUTBOX] ||= []
    end

    def done_ids
      AnilOnline.saved[self::INBOX] ||= []
    end

    # Aplicados acá pero sin poder guardar todavía: el otro los sigue repitiendo
    def unsaved
      @unsaved ||= []
    end

    # Con mi parte ya hecha: guarda y avisa. Si no se pudo guardar devuelve false, y hay que deshacerla.
    def deliver(id, to, *what)
      outbox << [id, to, *what]
      unless AnilOnline.save_game
        outbox.pop
        return false
      end
      tell("done", id, to, *what)
      true
    end

    # Se encontraron, o se volvieron a encontrar
    def repeat_pending
      return unless AnilOnline.in_game?
      outbox.each { |id, to, *what| tell("done", id, to, *what) if to == AnilOnline.friend[:id] }
    end

    def acked(id)
      outbox.reject! { |d| d[0] == id } if AnilOnline.in_game?
    end

    # ¿Este aviso ya se aplicó? (repetido: el «ack» se perdió, o sale cuando se pueda guardar)
    def already?(id)
      return false unless done_ids.include?(id)
      tell("ack", id) unless unsaved.include?(id)
      true
    end

    def applied(id)
      done_ids << id
      done_ids.shift while done_ids.size > KEEP
      unsaved << id
    end

    # La partida se guardó con esas entregas adentro: recién ahora el otro puede dejar de repetirlas
    def confirm_saved
      unsaved.each { |id| tell("ack", id) if done_ids.include?(id) }
      unsaved.clear
    end

    def retry_save
      return if unsaved.empty? || AnilWeb.wall < (@retry_at || 0)
      @retry_at = AnilWeb.wall + RETRY
      confirm_saved if AnilOnline.save_game
    end
  end

  # Un personaje del otro teléfono: camina de casilla en casilla hacia donde está allá.
  class Figure
    attr_reader :key, :map_id, :x, :y, :dir, :name, :hue, :hidden, :activity, :pattern, :mount

    MAX_WALK = 3 # casillas: si está más lejos, aparece directamente ahí
    GRACE = 0.09 # s sin pasos nuevos antes de quedarse quieto (para que no parpadee entre un paso y otro)
    BOB = 1.5 # s que dura el vaivén de quien surfea (Game_Player::SURF_BOB_DURATION)

    def initialize(key)
      @key = key
      @queue = []
      @pattern = 0
      @anim = 0.0
      @still = 1.0
    end

    def go(map, x, y, rise, dir, name, hue, ms, hidden, activity, hop, mount)
      @name = name
      @hue = hue
      @hidden = hidden
      @activity = activity
      @mount = mount
      cross(map, x, y) if @map_id && map != @map_id
      lx, ly, lrise, ldir, lhop = @queue.last || [@x, @y, @rise, @dir, @hop]
      if @map_id != map || (lx - x).abs + (feet(ly, lrise) - feet(y, rise)).abs > MAX_WALK
        put(map, x, y, rise)
        @dir = dir
        @hop = hop
      elsif [lx, ly, lrise, ldir, lhop] != [x, y, rise, dir, hop]
        @queue << [x, y, rise, dir, hop, ms]
      end
    end

    def put(map, x, y, rise)
      @map_id = map
      @queue.clear
      @seg = nil
      @x = x
      @y = y
      @rise = rise
      @hop = 0
    end

    # Pasó caminando a un mapa vecino: la posición actual se traduce a las coordenadas del mapa nuevo
    def cross(map, x, y)
      return unless $map_factory && $map_factory.areConnected?(@map_id, map)
      px, py = (@queue.last || [@x, @y])
      dx, dy = $map_factory.getRelativePos(@map_id, px, py, map, x, y)
      put(map, x - dx, y - dy, 0) unless dx.abs + dy.abs > MAX_WALK || (dx == 0 && dy == 0)
    end

    # Casilla en la que está allá (acá quizás todavía está llegando)
    def tile
      last = @queue.last
      last ? [last[0], last[1]] : [@x, @y]
    end

    def moving?
      @seg || @still < GRACE
    end

    # Fila en la que se lo dibuja (en una escalera de costado, entre dos)
    def feet(y = @y, rise = @rise)
      y + rise / Game_Map::TILE_HEIGHT.to_f
    end

    # Posición en casillas, con decimales mientras camina (una escalera de costado empieza y termina en la mitad de la casilla)
    def pos
      return [@x, feet] unless @seg
      t = @seg_t.clamp(0.0, 1.0)
      climbed = t
      climbed = (2 * t - 1).clamp(0.0, 1.0) if @from_rise == 0 && @rise != 0
      climbed = (2 * t).clamp(0.0, 1.0) if @from_rise != 0 && @rise == 0
      [@from_x + (@x - @from_x) * t, @from_feet + (feet - @from_feet) * climbed]
    end

    # Cuánto más arriba se lo dibuja: el salto que está dando, menos el vaivén de la montura (píxeles)
    def lift
      return @mount > 0 && @pattern >= 2 ? -2 : 0 if !@seg || @hop == 0
      (@hop * (1 - 4 * (@seg_t.clamp(0.0, 1.0) - 0.5)**2)).round
    end

    def update(dt)
      left = dt
      20.times do
        unless @seg
          break if @queue.empty?
          x, y, rise, @dir, hop, ms = @queue.shift
          jumps = hop > 0 && hop != @hop # (también en el lugar)
          @hop = hop
          next if x == @x && y == @y && rise == @rise && !jumps
          steps = (x - @x).abs + (rise == @rise ? (y - @y).abs : 0) # (en una escalera, cada casilla es un paso)
          @from_x = @x
          @from_feet = feet
          @from_rise = @rise
          @x = x
          @y = y
          @rise = rise
          @seg = ms / 1000.0 * [steps, 1].max
          @seg_ms = ms
          @seg_t = 0.0
        end
        # Si se juntaron pasos (turbo del otro, demora de la red) camina más rápido hasta alcanzarlo
        rate = (1 + @queue.size).to_f / @seg
        need = (1.0 - @seg_t) / rate
        if left < need
          @seg_t += left * rate
          left = 0
          break
        end
        left -= need
        @seg = nil
        @still = 0.0
      end
      @still += dt unless @seg
      animate(dt)
    end

    def animate(dt)
      if @mount > 0
        @anim = (@anim + dt) % BOB
        @pattern = (@anim * 4 / BOB).to_i
      elsif moving? || @key == :follower # (el Pokémon que sigue se mueve siempre en el lugar, como en el juego)
        step = moving? ? (@seg_ms || 250) / 2000.0 : 0.125
        @anim += dt
        while @anim >= step
          @anim -= step
          @pattern = (@pattern + 1) % 4
        end
      else
        @pattern = 0
        @anim = 0.0
      end
    end
  end

  class Notice
    LINE = 26
    TOP = 32 # (con el teléfono acostado, más arriba lo tapan los botones de la página)
    attr_reader :text

    # (z: debajo de los mensajes, los menús y el nombre del mapa)
    def initialize(text, z = 99_000)
      @text = text
      w, h = Graphics.width, LINE * text.split("\n").size + 8
      @viewport = Viewport.new(0, TOP, w, h)
      @viewport.z = z
      @sprite = Sprite.new(@viewport)
      @sprite.bitmap = Bitmap.new(w, h)
      draw
    end

    def draw
      b = @sprite.bitmap
      b.clear
      b.fill_rect(0, 0, b.width, b.height, Color.new(20, 24, 48, 200))
      AnilOnline.small_font(b, 24)
      @text.split("\n").each_with_index { |l, i| b.draw_text(0, 4 + i * LINE, b.width, LINE, l, 1) }
    end

    def disposed?
      @sprite.disposed?
    end

    def dispose
      @sprite.bitmap.dispose
      @sprite.dispose
      @viewport.dispose
    end
  end

  class FigureSprite
    LABEL_W = 160
    LABEL_H = 26
    # Contornos del nombre: hasta dónde llega cada uno
    EDGES = (0..3).map { |r| (-r..r).flat_map { |x| [[x, r - x.abs], [x, x.abs - r]] }.uniq }.freeze
    ACTIVITY = { MENU => " (menú)", BATTLE => " (combate)", TRADING => " (intercambio)", WATCHING => " (mirando)" }
    MOUNTS = { 1 => "base_surf", 2 => "base_dive" }

    def initialize(viewport, fig)
      @fig = fig
      @viewport = viewport
      @sprite = Sprite.new(viewport)
      @sprite.zoom_x = TilemapRenderer::ZOOM_X
      @sprite.zoom_y = TilemapRenderer::ZOOM_Y
      return unless fig.key == :player
      @label = Sprite.new(viewport)
      @label.bitmap = Bitmap.new(LABEL_W, LABEL_H)
      @label.ox = LABEL_W / 2
      @label.oy = LABEL_H
      @label.z = 2900 # (arriba de árboles y techos; la niebla está en 3000)
    end

    def relabel
      @text = nil
    end

    def top
      [@sprite.x, @label.y - LABEL_H + 4] if @sprite.visible
    end

    def body
      Steps::Trail.body(@sprite, @sprite.x, @sprite.y + @fig.lift, @fig.dir, $game_map) if @sprite.visible && @sprite.bitmap
    end

    def dispose
      @bush&.dispose
      @anim&.dispose
      @bush = @anim = nil
      @sprite.dispose
      drop_mount
      return unless @label
      @label.bitmap.dispose
      @label.dispose
    end

    def load_graphic
      look = (AnilOnline.friend || {})[:look] if @label
      return if @name == @fig.name && @hue == @fig.hue && @look == look
      @name = @fig.name
      @hue = @fig.hue
      @look = look
      @bush&.dispose
      @bush = nil
      @bush_depth = 0
      @anim&.dispose
      @anim = nil
      @sprite.bitmap = nil
      return if @name.empty?
      path = "Graphics/Characters/" + @name
      unless pbResolveBitmap(path)
        return AnilWeb.log_once("online:gr:#{@name}", "online: falta el gráfico «#{@name}» del otro jugador")
      end
      suit = Outfit.suit(@name, @hue, look)
      @anim = suit || AnimatedBitmap.new(path, @hue)
      @over = suit ? suit.over : 4 # lo que queda vacío arriba de la cabeza (o del gorro): ahí va el nombre
      @cw = @anim.width / 4
      @ch = @anim.height / 4
      @sprite.ox = @cw / 2
      @sprite.oy = @name =~ /offset/i ? @ch - 16 : @ch
    end

    def load_mount
      return if @mount == @fig.mount
      drop_mount
      @mount = @fig.mount
      path = "Graphics/Characters/#{MOUNTS[@mount]}"
      return unless MOUNTS[@mount] && pbResolveBitmap(path)
      @mount_anim = AnimatedBitmap.new(path)
      @mount_sprite = Sprite.new(@viewport)
      @mount_sprite.zoom_x = @sprite.zoom_x
      @mount_sprite.zoom_y = @sprite.zoom_y
    end

    def drop_mount
      @mount_sprite&.dispose
      @mount_anim&.dispose
      @mount_sprite = @mount_anim = nil
    end

    def update
      load_graphic
      load_mount
      map = $map_factory.maps.find { |m| m.map_id == @fig.map_id }
      show = map && @anim && !@fig.hidden
      @sprite.visible = show ? true : false
      @label.visible = @sprite.visible if @label
      @mount_sprite.visible = @sprite.visible if @mount_sprite
      return unless show
      @anim.update
      bitmap = bush_bitmap(map) || @anim.bitmap
      @sprite.bitmap = bitmap unless @sprite.bitmap.equal?(bitmap)
      @sprite.src_rect.set(@fig.pattern * @cw, (@fig.dir - 2) / 2 * @ch, @cw, @ch)
      x, y = @fig.pos
      tw = Game_Map::TILE_WIDTH
      th = Game_Map::TILE_HEIGHT
      sx = ((x * Game_Map::REAL_RES_X - map.display_x) / Game_Map::X_SUBPIXELS.to_f).round + tw / 2
      sy = ((y * Game_Map::REAL_RES_Y - map.display_y) / Game_Map::Y_SUBPIXELS.to_f).round + th
      @sprite.z = sy + (@ch > th ? th - 1 : 0)
      @sprite.x = zoomed(sx, Graphics.width, TilemapRenderer::ZOOM_X)
      @sprite.y = zoomed(sy - @fig.lift, Graphics.height, TilemapRenderer::ZOOM_Y)
      pbDayNightTint(@sprite)
      update_mount(sy) if @mount_sprite
      update_label if @label
    end

    # La montura, debajo de quien surfea (como Sprite_SurfBase, que solo dibuja la del jugador)
    def update_mount(sy)
      b = @mount_anim.bitmap
      w = b.width / 4
      h = b.height / 4
      @mount_sprite.bitmap = b unless @mount_sprite.bitmap.equal?(b)
      @mount_sprite.src_rect.set((4 * System.uptime / Game_Player::SURF_BOB_DURATION).to_i % 4 * w, (@fig.dir - 2) / 2 * h, w, h)
      @mount_sprite.ox = w / 2
      @mount_sprite.oy = h - 16
      @mount_sprite.x = @sprite.x
      @mount_sprite.y = @sprite.y
      @mount_sprite.z = sy + (h > Game_Map::TILE_HEIGHT ? Game_Map::TILE_HEIGHT - 1 : 0) - 1
      pbDayNightTint(@mount_sprite)
    end

    # En el pasto se tapan los pies igual que los del jugador (mismo recorte que Sprite_Character)
    def bush_bitmap(map)
      depth = 0
      if map.valid?(@fig.x, @fig.y)
        if map.deepBush?(@fig.x, @fig.y)
          depth = Game_Map::TILE_HEIGHT
        elsif !@fig.moving? && map.bush?(@fig.x, @fig.y)
          depth = 12
        end
      end
      if depth != @bush_depth
        @bush&.dispose
        @bush = depth > 0 ? BushBitmap.new(@anim, false, depth) : nil
        @bush_depth = depth
      end
      @bush&.bitmap
    end

    def zoomed(v, size, zoom)
      zoom == 1 ? v : (v - size / 2) * zoom + size / 2
    end

    def update_label
      @label.x = @sprite.x
      @label.y = @sprite.y - (@sprite.oy - @over) * @sprite.zoom_y + 2
      friend = AnilOnline.friend || {}
      text = (friend[:name].to_s + ACTIVITY[@fig.activity].to_s).strip
      return if text == @text
      @text = text
      b = @label.bitmap
      b.clear
      return if text.empty?
      AnilOnline.small_font(b, 20)
      dark = Color.new(20, 24, 48)
      mine = Color.new(*friend[:color].scan(/../).map(&:hex)) if friend[:color]
      # (el color que eligió, y por fuera uno oscuro para que se lea sobre cualquier fondo)
      edges = mine ? [[3, dark], [2, mine], [1, mine]] : [[1, dark]]
      (edges << [0, Color.new(255, 255, 255)]).each do |r, color|
        b.font.color = color
        EDGES[r].each { |dx, dy| b.draw_text(dx, dy, LABEL_W, LABEL_H, text, 1) }
      end
    end
  end
end

module Graphics
  class << self
    alias_method(:anil_online_update, :update) unless method_defined?(:anil_online_update)

    def update(*args)
      r = anil_online_update(*args)
      AnilOnline.tick
      r
    end
  end
end

# Los ajustes de la sección 10 se repiten hasta que cargó el juego: ahí se enganchan también las clases del mapa
module AnilWeb
  class << self
    alias_method(:anil_online_adjust_game, :adjust_game) unless method_defined?(:anil_online_adjust_game)

    def adjust_game
      anil_online_adjust_game
      AnilOnline.install
    end
  end
end
