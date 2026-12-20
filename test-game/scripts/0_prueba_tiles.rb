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

  def self.state(r)
    out = []
    r.instance_variable_get(:@tiles).each do |col|
      col.each do |coord|
        coord.each do |t|
          sr = t.src_rect
          tn = t.tone
          cl = t.color
          out << [t.x, t.y, t.z, t.bitmap.object_id, sr.x, sr.y, sr.width, sr.height, t.zoom_x, t.zoom_y, t.visible,
                  tn.red, tn.green, tn.blue, tn.gray, cl.red, cl.green, cl.blue, cl.alpha,
                  t.filename, t.tile_id, t.is_autotile, t.animated, t.priority, t.shows_reflection, t.bridge, t.need_refresh]
        end
      end
    end
    out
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

  # Estado completo de un TilesetBitmaps/AutotileBitmaps (los Bitmaps por identidad)
  def self.snap(o)
    o.instance_variables.sort.map do |v|
      x = o.instance_variable_get(v)
      x = x.transform_values { |y| y.is_a?(Bitmap) ? [:bitmap, y.object_id, y.disposed?] : y } if x.is_a?(Hash)
      [v, x]
    end
  end

  # Tilesets y autotiles guardados entre mapas (laboratorio, interruptor tiles, sección 16 d de la precarga):
  # al sacar y volver a pedir el mismo, el estado tiene que quedar exactamente como estaba (mismo Bitmap).
  def self.parking_check
    return "sin TilemapRenderer de Essentials (se prueba en el CI con el archivo oficial)" unless defined?(::TilemapRenderer)
    keep = defined?(::AnilWeb::TILES_KEEP) ? ::AnilWeb::TILES_KEEP : 0
    return "sin probar (tiles=0)" if keep <= 0
    tk = TilemapRenderer::TilesetBitmaps
    ak = TilemapRenderer::AutotileBitmaps
    unless tk.method_defined?(:anil_web_lab_remove) && tk.method_defined?(:anil_web_lab_add) && ak.method_defined?(:anil_web_labauto_add)
      return "FALLA: la precarga no envolvió TilesetBitmaps/AutotileBitmaps"
    end
    install_world_helpers
    t = tk.new
    t.add("PruebaGuardarA")
    a0 = snap(t)
    t.remove("PruebaGuardarA")
    return "FALLA: el tileset sigue cargado después de sacarlo" if t["PruebaGuardarA"]
    t.add("PruebaGuardarA")
    return "FALLA: el tileset reutilizado no quedó igual: #{snap(t).inspect} · antes #{a0.inspect}" unless snap(t) == a0
    t.add("PruebaGuardarA")
    t.remove("PruebaGuardarA")
    return "FALLA: con dos usos se guardó antes de tiempo" unless snap(t) == a0
    u = ak.new
    u.add("PruebaGuardarWater")
    b0 = snap(u)
    u.remove("PruebaGuardarWater")
    return "FALLA: el autotile sigue cargado después de sacarlo" if u["PruebaGuardarWater"]
    u.add("PruebaGuardarWater")
    return "FALLA: el autotile reutilizado no quedó igual: #{snap(u).inspect} · antes #{b0.inspect}" unless snap(u) == b0
    t.remove("PruebaGuardarA")
    u.remove("PruebaGuardarWater")
    extra = ""
    # Con el RPG::Cache de Essentials: el tileset que estaba en RPG::Cache (como lo deja pbGetTileset) vuelve a
    # quedar ahí al reutilizarlo, para que los eventos con gráfico de tile no relean el archivo
    if ::RPG::Cache.respond_to?(:setKey) && ::RPG::Cache.respond_to?(:fromCache)
      key = ::AnilWeb.tiles_cache_key("PruebaGuardarC")
      return "FALLA: clave del tileset en RPG::Cache #{key.inspect}" unless key == "Graphics/Tilesets/PruebaGuardarC"
      t.add("PruebaGuardarC")
      bm = t["PruebaGuardarC"]
      ::RPG::Cache.setKey(key, bm)
      t.remove("PruebaGuardarC")
      ::RPG::Cache.clear
      return "FALLA: RPG::Cache.clear no vació el caché" if ::RPG::Cache.fromCache(key)
      t.add("PruebaGuardarC")
      return "FALLA: el tileset reutilizado no es el mismo" unless t["PruebaGuardarC"].equal?(bm)
      return "FALLA: el tileset reutilizado no volvió a RPG::Cache" unless ::RPG::Cache.fromCache(key).equal?(bm)
      t.remove("PruebaGuardarC")
      ::RPG::Cache.clear
      extra = "; vuelve a RPG::Cache"
    end
    park = ::AnilWeb.instance_variable_get(:@tiles_park)
    n = park[:t].size + park[:a].size
    ::AnilWeb.tiles_trim(:t, 0)
    ::AnilWeb.tiles_trim(:a, 0)
    "OK (tiles=#{keep}: tileset y autotile reutilizados con el mismo estado#{extra}; #{n} guardados al final)"
  rescue StandardError => e
    "FALLA: #{e.class}: #{e.message} (#{(e.backtrace || [])[0, 3].join(' < ')})"
  end

  def self.pixels(b)
    a = []
    b.height.times do |y|
      b.width.times do |x|
        c = b.get_pixel(x, y)
        a << [c.red.to_i, c.green.to_i, c.blue.to_i, c.alpha.to_i]
      end
    end
    a
  end

  # Tiles de eventos (laboratorio tiles, sección 16 d' de la precarga): después de RPG::Cache.clear, un tile ya
  # recortado se arma de nuevo sin leer el tileset, con los mismos píxeles (también tono y alfa) y el mismo estado
  # en RPG::Cache que el RPG::Cache.tileEx oficial de Essentials v21.1 (el CI lo agrega al .zip privado).
  def self.tilex_check
    unless defined?(::BitmapWrapper) && ::RPG::Cache.respond_to?(:tileEx) && ::RPG::Cache.respond_to?(:setKey)
      return "sin RPG::Cache.tileEx de Essentials (se prueba en el CI con el archivo oficial)"
    end
    keep = defined?(::AnilWeb::TILES_KEEP) ? ::AnilWeb::TILES_KEEP : 0
    return "sin probar (tiles=0)" if keep <= 0
    return "FALLA: la precarga no envolvió RPG::Cache.tileEx" unless ::RPG::Cache.respond_to?(:anil_web_lab_tileEx)
    src = ::BitmapWrapper.new(256, 128)
    16.times do |i|
      x = (i % 8) * 32
      y = (i / 8) * 32
      src.fill_rect(x, y, 32, 32, Color.new(10 + i * 13, 200 - i * 9, (i * 37) % 256, 60 + i * 12))
      src.fill_rect(x + 3, y + 5, 7, 4, Color.new(255, i * 15, 0, 255))
      src.set_pixel(x + 31, y + 31, Color.new(0, 0, 255, 128))
    end
    lecturas = 0
    blk = proc { |_f| lecturas += 1; src.addRef; src }
    casos = [[384 + 9, 0, 1, 1], [384 + 12, 40, 1, 2], [384 + 3, 0, 2, 1]]
    ::RPG::Cache.clear
    ref = casos.map do |id, hue, w, h|
      b = ::RPG::Cache.anil_web_lab_tileEx("PruebaTileEx", id, hue, w, h, &blk)
      [pixels(b), b.width, b.height]
    end
    ::RPG::Cache.clear
    lecturas = 0
    first = casos.map { |id, hue, w, h| ::RPG::Cache.tileEx("PruebaTileEx", id, hue, w, h, &blk) }
    return "FALLA: la 1ª vez leyó el tileset #{lecturas} veces (tenían que ser 3)" unless lecturas == 3
    again = casos.map { |id, hue, w, h| ::RPG::Cache.tileEx("PruebaTileEx", id, hue, w, h, &blk) }
    return "FALLA: con el tile en RPG::Cache no devolvió el mismo" unless again.zip(first).all? { |a, b| a.equal?(b) }
    ::RPG::Cache.clear
    lecturas = 0
    copias = casos.map { |id, hue, w, h| ::RPG::Cache.tileEx("PruebaTileEx", id, hue, w, h, &blk) }
    return "FALLA: después de RPG::Cache.clear volvió a leer el tileset #{lecturas} veces" unless lecturas.zero?
    casos.each_with_index do |(id, hue, w, h), i|
      c = copias[i]
      return "FALLA: tile #{id}: no es un BitmapWrapper nuevo" unless c.instance_of?(::BitmapWrapper) && !c.equal?(first[i])
      return "FALLA: tile #{id}: refcount #{c.refcount}" unless c.refcount == 1
      return "FALLA: tile #{id}: tamaño #{c.width}x#{c.height}" unless [c.width, c.height] == ref[i][1, 2]
      return "FALLA: tile #{id}: píxeles distintos" unless pixels(c) == ref[i][0]
      return "FALLA: tile #{id}: no quedó en RPG::Cache" unless ::RPG::Cache.fromCache(["PruebaTileEx", id, hue, w, h]).equal?(c)
    end
    ::RPG::Cache.clear
    src.dispose
    "OK (tiles=#{keep}: #{casos.size} tiles de eventos copiados sin leer el tileset, mismos píxeles y mismo estado en RPG::Cache)"
  rescue StandardError => e
    "FALLA: #{e.class}: #{e.message} (#{(e.backtrace || [])[0, 3].join(' < ')})"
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
