# encoding: utf-8
# Prueba de los tiles rápidos (sección 13 de la precarga) dentro del motor web.
# Solo corre si el juego trae el TilemapRenderer de Essentials v21.1: la prueba automática del CI lo
# baja del repositorio oficial (Maruno17/pokemon-essentials, tag v21.1) y lo agrega al .zip de prueba
# que NO se publica. El juego de prueba publicado no lo trae (no se suben archivos de Essentials).
# Con un mundo falso (mapas, mapas conectados, viajes, puentes, tonos, cambios del mapa) corre el
# dibujo original y el rápido lado a lado y compara el estado de todos los sprites de tiles.
# Es código propio (no de Essentials): en el juego de prueba publicado, sin ese archivo, no hace nada.

class Game_Map
  TILE_WIDTH = 32 unless const_defined?(:TILE_WIDTH)
  TILE_HEIGHT = 32 unless const_defined?(:TILE_HEIGHT)
  X_SUBPIXELS = 4 unless const_defined?(:X_SUBPIXELS)
  Y_SUBPIXELS = 4 unless const_defined?(:Y_SUBPIXELS)
end

module PruebaTiles
  TerrainTag = Struct.new(:shows_reflections, :bridge)
  TAGS = { 0 => TerrainTag.new(false, false), 1 => TerrainTag.new(true, false), 2 => TerrainTag.new(false, true) }
  Flags = Struct.new(:autotile_animations, :bridge)
  @bmps = {}

  def self.bitmap(key, w, h)
    @bmps[key] ||= Bitmap.new(w, h)
  end

  class Mapa
    attr_accessor :map_id, :width, :height, :data, :origin, :tileset_name, :autotile_names, :tileset_id
    attr_reader :terrain_tags, :priorities

    def initialize(rng, id, w, h, origin)
      @rng = rng
      @map_id, @width, @height, @origin = id, w, h, origin
      @tileset_name = "TS#{id % 2}"
      @tileset_id = id % 2
      @autotile_names = ["Water[4]", "Path", "", "Sea", "Flowers", "", ""]
      @data = Table.new(w, h, 3)
      w.times { |x| h.times { |y| 3.times { |l| @data[x, y, l] = rand_tile(l) } } }
      @terrain_tags = Table.new(384 + 512)
      @priorities = Table.new(384 + 512)
      (384 + 512).times do |t|
        @terrain_tags[t] = [0, 0, 0, 0, 1, 2][t % 6]
        @priorities[t] = [0, 0, 1, 2, 0][t % 5]
      end
    end

    def rand_tile(layer)
      r = @rng.rand
      return 0 if layer > 0 && r < 0.6
      return (48 * (1 + @rng.rand(7))) + @rng.rand(48) if r < 0.75
      384 + @rng.rand(512)
    end

    def display_x
      PruebaTiles.world[0] - (@origin[0] * 128)
    end

    def display_y
      PruebaTiles.world[1] - (@origin[1] * 128)
    end
  end

  class Fabrica
    attr_accessor :maps

    def getRelativePos(a, ax, ay, b, bx, by)
      ma = PruebaTiles.all[a]
      mb = PruebaTiles.all[b]
      [ma.origin[0] - mb.origin[0] + bx - ax, ma.origin[1] - mb.origin[1] + by - ay]
    end
  end

  class << self
    attr_accessor :world, :all, :connected, :clock
  end

  def self.install_world_helpers
    unless defined?(::GameData)
      Object.const_set(:GameData, Module.new)
    end
    unless ::GameData.const_defined?(:TerrainTag)
      tt = Class.new
      tt.define_singleton_method(:try_get) { |t| PruebaTiles::TAGS[t] }
      ::GameData.const_set(:TerrainTag, tt)
    end
    unless defined?(::MapFactoryHelper)
      m = Module.new
      m.define_singleton_method(:hasConnections?) { |id| PruebaTiles.connected.include?(id) }
      Object.const_set(:MapFactoryHelper, m)
    end
    unless TilemapRenderer.const_defined?(:AutotileExpander)
      ae = Module.new
      # Los dos dibujos comparten el mismo bitmap expandido por nombre (el original se libera al expandir)
      ae.define_singleton_method(:expand) do |bmp|
        name = PruebaTiles.instance_variable_get(:@names)[bmp].to_s
        frames = name =~ /Water|Sea|Flowers/ ? 4 : 1
        PruebaTiles.bitmap("x:#{name}", 32 * frames, name =~ /Flowers/ ? 32 : 48 * 32)
      end
      TilemapRenderer.const_set(:AutotileExpander, ae)
    end
    @names = {}
    Object.send(:define_method, :nil_or_empty?) { |s| s.nil? || (s.respond_to?(:empty?) && s.empty?) } unless Object.private_method_defined?(:nil_or_empty?) || Object.method_defined?(:nil_or_empty?)
    Object.send(:define_method, :pbGetTileset) { |name| PruebaTiles.bitmap("t:#{name}", 256, 2048) } unless Object.private_method_defined?(:pbGetTileset) || Object.method_defined?(:pbGetTileset)
    unless Object.private_method_defined?(:pbGetAutotile) || Object.method_defined?(:pbGetAutotile)
      Object.send(:define_method, :pbGetAutotile) do |name|
        b = Bitmap.new(96, 128)
        PruebaTiles.instance_variable_get(:@names)[b] = name
        b
      end
    end
  end

  def self.build_world(rng, kind)
    @all = {}
    @connected = []
    case kind
    when :chico
      @all[1] = Mapa.new(rng, 1, 9 + rng.rand(5), 7 + rng.rand(4), [0, 0])
    when :conectados
      @all[1] = Mapa.new(rng, 1, 30, 25, [0, 0])
      @all[2] = Mapa.new(rng, 2, 20, 30, [30, 3])
      @all[3] = Mapa.new(rng, 3, 30, 15, [-5, -15])
      @connected = [1, 2, 3]
    else
      @all[1] = Mapa.new(rng, 1, 40, 40, [0, 0])
    end
    $game_map = @all[1]
    $map_factory = Fabrica.new
    $map_factory.maps = @connected.empty? ? [$game_map] : @connected.map { |i| @all[i] }
    @world = [kind == :chico ? -128 : rng.rand(8) * 128, kind == :chico ? -64 : rng.rand(8) * 128]
  end

  def self.new_renderer
    r = TilemapRenderer.new(Viewport.new(0, 0, Graphics.width, Graphics.height))
    @all.each_value do |m|
      r.add_tileset(m.tileset_name)
      m.autotile_names.each { |a| r.add_autotile(a) }
    end
    # Reloj falso para la animación del agua y las flores: dentro de un cuadro del motor el reloj
    # no avanza, y así los dos dibujos ven exactamente el mismo instante
    auto = r.autotiles
    auto.define_singleton_method(:set_current_frame) do |filename|
      frames = frame_count(filename)
      @current_frames[filename] = frames < 2 ? 0 : (PruebaTiles.clock / @frame_durations[filename]).floor % frames
    end
    r
  end

  # Estado de los sprites leído del motor (con la sección 14 activa, por los métodos originales: así la
  # comparación no pasa por lo que recuerda la capa)
  def self.state(r)
    out = []
    raw = Sprite.method_defined?(:anil_web_sget_x)
    r.instance_variable_get(:@tiles).each do |col|
      col.each do |coord|
        coord.each do |t|
          out << (raw ? raw_state(t) : [t.x, t.y, t.z, t.bitmap.object_id, *t.src_rect.then { |sr| [sr.x, sr.y, sr.width, sr.height] },
                                        t.zoom_x, t.zoom_y, t.visible, *t.tone.then { |tn| [tn.red, tn.green, tn.blue, tn.gray] },
                                        *t.color.then { |cl| [cl.red, cl.green, cl.blue, cl.alpha] }]) +
                 [t.filename, t.tile_id, t.is_autotile, t.animated, t.priority, t.shows_reflection, t.bridge, t.need_refresh]
        end
      end
    end
    out
  end

  def self.raw_state(t)
    sr = t.anil_web_sget_src_rect
    tn = t.anil_web_sget_tone
    cl = t.anil_web_sget_color
    [t.anil_web_sget_x, t.anil_web_sget_y, t.anil_web_sget_z, t.anil_web_sget_bitmap.object_id,
     sr.anil_web_vget_x, sr.anil_web_vget_y, sr.anil_web_vget_width, sr.anil_web_vget_height,
     t.anil_web_sget_zoom_x, t.anil_web_sget_zoom_y, t.anil_web_sget_visible,
     tn.anil_web_vget_red, tn.anil_web_vget_green, tn.anil_web_vget_blue, tn.anil_web_vget_gray,
     cl.anil_web_vget_red, cl.anil_web_vget_green, cl.anil_web_vget_blue, cl.anil_web_vget_alpha]
  end

  # Un cuadro del mundo falso: caminar, viajes, mapas conectados, puente, tono, temblor, cambios del mapa
  def self.step(rng, kind, ra, rb)
    @clock += 1.0 / 60
    @dir = [[1, 0], [0, 1], [-1, 0], [0, -1]][rng.rand(4)] if @dir.nil? || rng.rand < 0.04
    if rng.rand < 0.8
      sp = [4, 8, 16][rng.rand(3)]
      @world[0] += @dir[0] * sp
      @world[1] += @dir[1] * sp
    end
    if rng.rand < 0.006
      id = 10 + rng.rand(1000)
      small = rng.rand < 0.5
      m = Mapa.new(rng, id, small ? 6 + rng.rand(8) : 20 + rng.rand(20), small ? 5 + rng.rand(6) : 20 + rng.rand(20), [0, 0])
      @all[id] = m
      @connected = []
      $game_map = m
      $map_factory.maps = [m]
      @world = [small ? -rng.rand(5) * 128 : rng.rand(10) * 128, small ? -rng.rand(5) * 128 : rng.rand(10) * 128]
      [ra, rb].each { |r| r.add_tileset(m.tileset_name); m.autotile_names.each { |a| r.add_autotile(a) } }
    end
    $game_map = @all[@connected[rng.rand(@connected.size)]] if !@connected.empty? && rng.rand < 0.05
    $PokemonGlobal.bridge = ($PokemonGlobal.bridge == 0 ? 1 : 0) if rng.rand < 0.01
    if rng.rand < 0.01
      ra.tone = Tone.new(rng.rand(50), 0, 0, 0)
      rb.tone = ra.tone.clone
    end
    if rng.rand < 0.01
      v = [0, 2, -2][rng.rand(3)]
      ra.viewport.ox = v
      rb.viewport.ox = v
    end
    if rng.rand < 0.02
      m = $game_map
      m.data[rng.rand(m.width), rng.rand(m.height), rng.rand(3)] = m.rand_tile(rng.rand(3))
    end
    if rng.rand < 0.005
      ra.refresh
      rb.refresh
    end
  end

  # Sin TilemapRenderer#dispose: liberaría los bitmaps, que acá se comparten entre los dos dibujos
  def self.dispose_renderer(r)
    r.instance_variable_get(:@tiles).each { |col| col.each { |coord| coord.each(&:dispose) } }
    r.viewport.dispose
    vp = r.instance_variable_get(:@self_viewport)
    vp.dispose if vp && !vp.equal?(r.viewport)
  end

  # Reloj de pared (dentro de un cuadro del motor el monotónico no avanza)
  def self.wall
    return AnilWeb.wall if defined?(::AnilWeb) && ::AnilWeb.respond_to?(:wall)
    Process.clock_gettime(Process::CLOCK_REALTIME)
  end

  def self.run
    return "sin TilemapRenderer de Essentials (se prueba en el CI con el archivo oficial)" unless defined?(::TilemapRenderer)
    return "FALLA: la precarga no activó el dibujo rápido" unless TilemapRenderer.method_defined?(:anil_web_stock_update)
    saved = [$game_map, $map_factory, $PokemonGlobal, $PokemonSystem]
    start = wall
    $PokemonGlobal = Flags.new(0, 0)
    $PokemonSystem = Flags.new(0, 0)
    install_world_helpers
    frames = 0
    checks = 0
    %i[normal chico conectados].each_with_index do |kind, n|
      rng = Random.new(7 + n)
      build_world(rng, kind)
      @dir = nil
      @clock = 0.0
      ra = new_renderer
      rb = new_renderer
      240.times do |f|
        step(rng, kind, ra, rb)
        ra.anil_web_stock_update
        rb.update
        frames += 1
        next unless f % 6 == 5 || f == 239
        checks += 1
        sa = state(ra)
        sb = state(rb)
        next if sa == sb
        i = (0...sa.size).find { |q| sa[q] != sb[q] }
        return "FALLA en #{kind}, cuadro #{f}, tile #{i}: original #{sa[i].inspect} · rápido #{sb[i].inspect}"
      end
      dispose_renderer(ra)
      dispose_renderer(rb)
    end
    # Tiempo: caminando por un mapa grande (sin comparar)
    times = {}
    [[:original, :anil_web_stock_update], [:rapido, :update]].each do |name, meth|
      rng = Random.new(99)
      build_world(rng, :normal)
      @dir = [1, 0]
      @clock = 0.0
      r = new_renderer
      r.__send__(meth)
      t = wall
      300.times do |f|
        @world[0] += 4 * (f % 64 < 32 ? 1 : -1)
        @world[1] += 4 if f % 80 >= 60
        @clock += 1.0 / 60
        r.__send__(meth)
      end
      times[name] = (wall - t) * 1000 / 300
      dispose_renderer(r)
    end
    format("OK · %d cuadros iguales (%d comparaciones de todos los sprites) · caminando: original %.2f ms/cuadro, rápido %.2f ms/cuadro · la prueba tardó %.1f s",
           frames, checks, times[:original], times[:rapido], wall - start)
  rescue StandardError => e
    "FALLA: #{e.class}: #{e.message} (#{(e.backtrace || [])[0, 3].join(' < ')})"
  ensure
    $game_map, $map_factory, $PokemonGlobal, $PokemonSystem = saved if saved
  end
end
