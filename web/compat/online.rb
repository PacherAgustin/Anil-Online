# ---------------------------------------------------------------------------------------------
# AÑIL ONLINE — jugar de a dos (la página pega este archivo al final de zz-anil-web.rb).
#
# Etapa O1: ver al otro jugador (y al Pokémon que lo sigue) caminando en el mapa. No choca, no interactúa y no
# guarda nada en la partida.
#
# Canal con la página (ella maneja la conexión con el otro teléfono; acá no hay red):
#   - de la página a Ruby: «buzón» del motor (core-patches/mkxp-z-0003): $stdin.sysread(65536) devuelve líneas, o
#     "\n" si no hay nada nuevo. "L\t…" las escribe la página de este teléfono; "R\t…" vienen del otro jugador (no
#     son de confianza: se revisa cada dato antes de usarlo).
#   - de Ruby a la página: líneas del log "[anil-web] »o …" (van al otro jugador) y "»e …" (respuesta de medición).
# Mensajes entre jugadores (campos separados por tabulador):
#   H <protocolo> <versión del juego> <nombre> <1 si es respuesta>      saludo
#   P <mapa> <x> <y> <dirección> <gráfico> <tono> <ms por cuadro> <oculto> <actividad>
#     <mapa> <x> <y> <dirección> <gráfico> <tono>                       lo mismo del Pokémon que sigue (o nada)
#   M <nombre del mapa>
# ---------------------------------------------------------------------------------------------
module AnilOnline
  PROTO = 1
  READ = 65_536 # tamaño que reconoce el buzón del motor: no cambiar sin cambiar el parche
  HEARTBEAT = 2.0 # s: cada cuánto se repite la posición aunque no cambie
  IDLE_EVERY = 15 # sin conexión, el buzón se mira cada tantos cuadros

  @on = false
  @off = false # el motor no tiene buzón
  @rest = String.new
  @n = 0
  @friend = nil
  @figures = {}
  @sprites = {}

  class << self
    attr_reader :friend, :figures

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

    # Una vez por cuadro (Graphics.update), en cualquier pantalla del juego
    def tick
      return if @off
      @n += 1
      return if !@on && @n % IDLE_EVERY != 1
      receive
      send_state if @on
    rescue StandardError => e
      AnilWeb.log_once("online:#{e.class}:#{e.message}", "online: #{e.class}: #{e.message} (#{(e.backtrace || [])[0]})")
    end

    def receive
      @buf ||= String.new(capacity: READ)
      begin
        STDIN.sysread(READ, @buf)
      rescue EOFError, SystemCallError, IOError => e
        @off = true
        log("este motor no tiene buzón (#{e.class}): no se puede jugar de a dos")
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
      when "C"
        @on = a[0] == "1"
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
        @friend = { name: a[2].to_s[0, 16], version: ver }
        log("el otro jugador es «#{@friend[:name]}» (juego #{ver}, protocolo #{a[0]})")
        log("⚠️ versiones distintas: acá #{game_version}, allá #{ver}") if ver != game_version && !ver.empty? && !game_version.empty?
        @sprites.each_value(&:relabel)
        hello(true) unless a[3] == "1"
      when "P"
        place(:player, a[0, 9])
        a.size >= 15 ? place(:follower, a[9, 6] + [a[6], "0", "0"]) : @figures.delete(:follower)
      end
    end

    def forget
      @friend = nil
      @figures.clear
      @last = nil
      @last_map = nil
      dispose_sprites
    end

    def game_version
      @version ||= (defined?(Settings::GAME_VERSION) ? Settings::GAME_VERSION : "").to_s
    end

    def in_game?
      defined?($player) && $player && $game_map && $game_player && $map_factory ? true : false
    end

    def hello(reply)
      name = ($player.name if in_game?).to_s
      @said_name = name
      out("o", "H", PROTO, game_version, name, reply ? 1 : 0)
      @last = nil
      @last_map = nil
    end

    def activity
      return 0 unless $game_temp
      return 2 if $game_temp.in_battle
      return 1 if $game_temp.in_menu
      0
    rescue StandardError
      0
    end

    def body(c)
      [c.map.map_id, c.x, c.y, c.direction, c.character_name, c.character_hue.to_i]
    end

    # Pokémon que sigue al jugador (Following Pokemon EX), si se ve
    def follower_body
      return nil unless defined?(FollowingPkmn) && FollowingPkmn.respond_to?(:get_event) && FollowingPkmn.active?
      ev = FollowingPkmn.get_event
      return nil if !ev || ev.transparent || ev.character_name.to_s.empty? || !ev.map
      body(ev)
    rescue StandardError
      nil
    end

    def send_state
      return unless in_game?
      # El nombre se elige después de empezar una partida nueva: se vuelve a saludar cuando cambia
      return hello(true) if $player.name.to_s != @said_name
      c = $game_player
      ms = ((c.instance_variable_get(:@move_time) || 0.25) * 1000).round
      st = body(c) + [ms, c.transparent || c.opacity.to_i == 0 ? 1 : 0, activity] + (follower_body || [])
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

    def place(key, a)
      map = int(a[0], 1..999)
      x = int(a[1], -50..999)
      y = int(a[2], -50..999)
      dir = int(a[3], 2..8)
      name = a[4].to_s
      hue = int(a[5], 0..360) || 0
      ms = int(a[6], 20..2000) || 250
      return unless map && x && y && dir && dir.even?
      return if name.size > 80 || name =~ /\.\.|[\\:\0]|\A\//
      (@figures[key] ||= Figure.new(key)).go(map, x, y, dir, name, hue, ms, a[7] == "1", int(a[8], 0..9) || 0)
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
    rescue StandardError => e
      AnilWeb.log_once("online:draw:#{e.class}:#{e.message}", "online (dibujo): #{e.class}: #{e.message} (#{(e.backtrace || [])[0]})")
      dispose_sprites
    end

    def dispose_sprites
      @sprites.each_value(&:dispose)
      @sprites.clear
    end

    # Se llama cada tanto (con los ajustes de la sección 10) hasta que el juego definió sus clases
    def install
      return if @installed || !defined?(Scene_Map) || !defined?(Spriteset_Map) || !Spriteset_Map.respond_to?(:viewport)
      return unless Scene_Map.method_defined?(:updateSpritesets) && Scene_Map.method_defined?(:disposeSpritesets)
      @installed = true
      AnilWeb.wrap(Scene_Map, :updateSpritesets, "online") do |orig, args, blk|
        r = __send__(orig, *args, &blk)
        AnilOnline.draw
        r
      end
      AnilWeb.wrap(Scene_Map, :disposeSpritesets, "online") do |orig, args, blk|
        AnilOnline.dispose_sprites
        __send__(orig, *args, &blk)
      end
      log("listo para mostrar al otro jugador (juego #{game_version})")
    end
  end

  # Un personaje del otro teléfono: camina de casilla en casilla hacia donde está allá.
  class Figure
    attr_reader :key, :map_id, :x, :y, :dir, :name, :hue, :hidden, :activity, :pattern

    MAX_WALK = 3 # casillas: si está más lejos, aparece directamente ahí
    GRACE = 0.09 # s sin pasos nuevos antes de quedarse quieto (para que no parpadee entre un paso y otro)

    def initialize(key)
      @key = key
      @queue = []
      @pattern = 0
      @anim = 0.0
      @still = 1.0
    end

    def go(map, x, y, dir, name, hue, ms, hidden, activity)
      @name = name
      @hue = hue
      @hidden = hidden
      @activity = activity
      cross(map, x, y) if @map_id && map != @map_id
      last = @queue.last || [@x, @y, @dir, 0]
      if @map_id != map || (last[0] - x).abs + (last[1] - y).abs > MAX_WALK
        @map_id = map
        @queue.clear
        @seg = nil
        @x = @from_x = x
        @y = @from_y = y
        @dir = dir
      elsif last[0] != x || last[1] != y || last[2] != dir
        @queue << [x, y, dir, ms]
      end
    end

    # Pasó caminando a un mapa vecino: la posición actual se traduce a las coordenadas del mapa nuevo
    def cross(map, x, y)
      return unless $map_factory && $map_factory.areConnected?(@map_id, map)
      px, py = (@queue.last || [@x, @y])
      dx, dy = $map_factory.getRelativePos(@map_id, px, py, map, x, y)
      return if dx.abs + dy.abs > MAX_WALK || (dx == 0 && dy == 0)
      @map_id = map
      @queue.clear
      @seg = nil
      @x = @from_x = x - dx
      @y = @from_y = y - dy
    end

    def moving?
      @seg || @still < GRACE
    end

    # Posición en casillas, con decimales mientras camina
    def pos
      return [@x, @y] unless @seg
      t = @seg_t.clamp(0.0, 1.0)
      [@from_x + (@x - @from_x) * t, @from_y + (@y - @from_y) * t]
    end

    def update(dt)
      left = dt
      20.times do
        unless @seg
          break if @queue.empty?
          x, y, dir, ms = @queue.shift
          @dir = dir
          next if x == @x && y == @y
          @from_x = @x
          @from_y = @y
          @x = x
          @y = y
          @seg = [ms / 1000.0, (x - @from_x).abs + (y - @from_y).abs].inject(:*)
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
      if moving? || @key == :follower # (el Pokémon que sigue se mueve siempre en el lugar, como en el juego)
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

  class FigureSprite
    LABEL_W = 160
    LABEL_H = 22
    ACTIVITY = { 1 => " (menú)", 2 => " (combate)" }

    def initialize(viewport, fig)
      @fig = fig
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

    def dispose
      @bush&.dispose
      @anim&.dispose
      @bush = @anim = nil
      @sprite.dispose
      return unless @label
      @label.bitmap.dispose
      @label.dispose
    end

    def load_graphic
      return if @name == @fig.name && @hue == @fig.hue
      @name = @fig.name
      @hue = @fig.hue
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
      @anim = AnimatedBitmap.new(path, @hue)
      @cw = @anim.width / 4
      @ch = @anim.height / 4
      @sprite.ox = @cw / 2
      @sprite.oy = @name =~ /offset/i ? @ch - 16 : @ch
    end

    def update
      load_graphic
      map = $map_factory.maps.find { |m| m.map_id == @fig.map_id }
      show = map && @anim && !@fig.hidden
      @sprite.visible = show ? true : false
      @label.visible = @sprite.visible if @label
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
      @sprite.y = zoomed(sy, Graphics.height, TilemapRenderer::ZOOM_Y)
      pbDayNightTint(@sprite)
      update_label if @label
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
      @label.y = @sprite.y - @ch * @sprite.zoom_y + 4
      text = ((AnilOnline.friend || {})[:name].to_s + ACTIVITY[@fig.activity].to_s).strip
      return if text == @text
      @text = text
      b = @label.bitmap
      b.clear
      return if text.empty?
      b.font.name = MessageConfig.pbGetSmallFontName if defined?(MessageConfig) && MessageConfig.respond_to?(:pbGetSmallFontName)
      b.font.size = 20
      b.font.color = Color.new(20, 24, 48)
      [[-1, 0], [1, 0], [0, -1], [0, 1]].each { |dx, dy| b.draw_text(dx, dy, LABEL_W, LABEL_H, text, 1) }
      b.font.color = Color.new(255, 255, 255)
      b.draw_text(0, 0, LABEL_W, LABEL_H, text, 1)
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
