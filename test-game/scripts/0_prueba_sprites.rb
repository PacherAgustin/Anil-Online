# encoding: utf-8
# Prueba de los sprites sin llamadas repetidas (sección 14 de la precarga) dentro del motor web.
# Cada operación al azar se hace dos veces: en un sprite A con la capa (como lo usa el juego) y en un
# sprite B llamando directo al motor (los métodos originales, anil_web_*). Después compara:
# - el estado real en el motor de A y de B (tienen que ser iguales: saltear una llamada no cambia nada);
# - lo que A contesta con la capa contra lo que contesta el motor (mismo valor y tipo).
# Al final mide cuánto cuesta una llamada al motor y una que la capa evita.
# Es código propio (no de Essentials).

module PruebaSprites
  SC = %i[x y z ox oy zoom_x zoom_y angle mirror bush_depth bush_opacity opacity blend_type visible].freeze
  VALS = [0, 1, 2, 5, -3, 255, 256, 300, -1, 1.0, 1.5, 0.5, -0.0, 0.05, 1.05, 180.0, 2**24 + 1, 2**31, 2**30,
          Float::NAN, Float::INFINITY, 1e10, true, false, nil, "s", :sym, 7, 7.0, 1.25, -7, 0.0].freeze
  SMALL = [0, 1, 2, 5, 7, 255, 1.0, 1.5, 7.0, 0.5, true, false, nil, 3].freeze
  NUMS = [0, 1, 2, 5, 7, 255, 1.0, 1.5, 7.0, 0.5, -3, 32, 48, 0.0, -0.0].freeze
  # Valores de borde por tipo de valor (cómo los guarda el motor)
  POS = [0, 1, 5, -3, 2**24 + 1, 2**24, 2**24 - 1, -(2**24) - 1, 1.5, 7.9, -0.0].freeze
  INT = [0, 1, 5, -3, 2**30, 1.5, 2**31 - 1].freeze
  FLT = [0, 0.0, -0.0, 1, 1.0, 0.5, 1.05, 180.0, 2**24 + 1, 16384.0, 0.0009765625, 1e-10, 2, 1e-50, -1e-50].freeze
  NORM = [0, 255, 256, -1, 128, 300, 1.5, 254.9].freeze
  BLEND = [0, 1, 2, 3, -1, 1.0, 2.5].freeze
  BOOL = [true, false, nil, 0, 1].freeze
  KIND = { x: POS, y: POS, z: INT, ox: INT, oy: INT, zoom_x: FLT, zoom_y: FLT, angle: FLT, mirror: BOOL,
           bush_depth: INT, bush_opacity: NORM, opacity: NORM, blend_type: BLEND, visible: BOOL }.freeze
  COMPS = { Rect => %i[x y width height], Tone => %i[red green blue gray], Color => %i[red green blue alpha] }.freeze

  def self.wall
    return AnilWeb.wall if defined?(::AnilWeb) && ::AnilWeb.respond_to?(:wall)
    Time.now.to_f
  end

  # Dibuja un cuadro cada 50 ms: sin esto la página no responde mientras dura la prueba (en el motor sin
  # hilos el juego corre en el hilo de la página y la prueba tarda ~20 s). No cambia el estado de los sprites.
  def self.breathe
    t = wall
    return if @breath && t - @breath < 0.05
    Graphics.update
    @breath = wall
  end

  def self.rv
    @rng.rand < 0.75 ? SMALL[@rng.rand(SMALL.size)] : VALS[@rng.rand(VALS.size)]
  end

  def self.pick(a)
    a.empty? ? nil : a[@rng.rand(a.size)]
  end

  # Mismo valor y mismo tipo (0.0 y -0.0 distintos; NaN igual a NaN)
  def self.same?(x, y)
    return false unless x.class == y.class
    if x.is_a?(Float)
      return true if x.nan? && y.nan?
      return x == y && (x != 0 || (1.0 / x) == (1.0 / y))
    end
    x.equal?(y) || x == y
  end

  def self.res
    [:ok, yield]
  rescue StandardError => e
    [:error, e.class]
  end

  # Un resultado de A y uno de B se comparan llevando los objetos de B a su par de A
  def self.map_b(r)
    return r unless r[0] == :ok
    v = r[1]
    case v
    when Rect, Tone, Color
      pair = @objs.find { |o| o[1].equal?(v) }
      [:ok, pair ? pair[0] : v]
    else r
    end
  end

  def self.same_res?(ra, rb)
    rb = map_b(rb)
    return false unless ra[0] == rb[0]
    return ra[1] == rb[1] if ra[0] == :error
    a, b = ra[1], rb[1]
    return a.equal?(b) if a.is_a?(Rect) || a.is_a?(Tone) || a.is_a?(Color) || a.is_a?(Bitmap)
    same?(a, b)
  end

  # Valores de un Rect/Tone/Color en el motor (sin la capa)
  def self.vals(o)
    COMPS.find { |k, _| o.is_a?(k) }[1].map { |c| res { o.send(:"anil_web_vget_#{c}") } }
  end

  def self.truth(s)
    out = SC.map { |p| res { s.send(:"anil_web_sget_#{p}") } }
    out << res { s.anil_web_sget_bitmap }
    %i[src_rect tone color].each do |w|
      o = s.send(:"anil_web_sget_#{w}")
      out << (o ? vals(o) : nil)
    end
    out << s.disposed?
    out
  end

  def self.same_list?(a, b)
    return same?(a, b) unless a.is_a?(Array)
    return false unless b.is_a?(Array) && a.size == b.size
    a.each_index.all? { |i| same_list?(a[i], b[i]) }
  end

  # A contra B en el motor, y lo que contesta la capa en A contra el motor
  def self.check(i, why)
    a, b = @sprites[i]
    ta = truth(a)
    tb = truth(b)
    return "estado distinto en el motor (sprite #{i}, #{why}): A #{ta.inspect[0, 300]} · B #{tb.inspect[0, 300]}" unless same_list?(ta, tb)
    return nil if a.disposed?
    SC.each do |p|
      c = res { a.send(p) }
      e = res { a.send(:"anil_web_sget_#{p}") }
      return "la capa contesta #{p} = #{c[1].inspect} y el motor #{e[1].inspect} (#{why})" unless same_res?(c, e)
    end
    unless a.bitmap.equal?(a.anil_web_sget_bitmap)
      return "la capa contesta otro bitmap (#{why})"
    end
    %i[src_rect tone color].each do |w|
      o = a.send(w)
      return "la capa contesta otro #{w} (#{why})" unless o.equal?(a.send(:"anil_web_sget_#{w}"))
      err = check_obj(o, "#{w} del sprite #{i}, #{why}")
      return err if err
    end
    nil
  end

  def self.check_obj(o, why)
    COMPS.find { |k, _| o.is_a?(k) }[1].each do |c|
      v = res { o.send(c) }
      e = res { o.send(:"anil_web_vget_#{c}") }
      return "la capa contesta #{why}.#{c} = #{v[1].inspect} y el motor #{e[1].inspect}" unless same_res?(v, e)
    end
    nil
  end

  # Objeto de B para un objeto de A
  def self.b_of(o)
    pair = @objs.find { |x| x[0].equal?(o) }
    pair ? pair[1] : o
  end

  def self.add_obj(a, b)
    @objs << [a, b] unless @objs.any? { |x| x[0].equal?(a) }
  end

  def self.new_untracked(k, args)
    return k.new(*args) if k == Rect
    o = k.allocate
    o.send(:anil_web_vinit, *args)
    o
  end

  def self.op
    n = @rng.rand(100)
    case n
    when 0..3
      return nil if @sprites.size >= 24
      vp = @rng.rand < 0.5 ? @vp : nil
      @sprites << [Sprite.new(vp), Sprite.new(vp)]
      return [@sprites.size - 1, "new"]
    when 4..5
      return nil if @bitmaps.size >= 10
      @bitmaps << Bitmap.new(pick([16, 32, 64]), pick([16, 24, 64]))
      return nil
    when 6
      bm = pick(@bitmaps)
      return nil unless bm && @rng.rand < 0.5
      return nil if bm.disposed?
      bm.width
      bm.dispose
      [[res { bm.width }, res { bm.anil_web_bwidth }], [res { bm.height }, res { bm.anil_web_bheight }]].each do |ra, rb|
        @fail ||= "Bitmap#width/height de un bitmap eliminado: capa #{ra.inspect} · motor #{rb.inspect}" unless ra == rb
      end
      return nil
    when 7..8
      bm = pick(@bitmaps)
      return nil unless bm
      ra = res { [bm.width, bm.height] }
      rb = res { [bm.anil_web_bwidth, bm.anil_web_bheight] }
      @fail ||= "Bitmap#width/height: capa #{ra.inspect} · motor #{rb.inspect}" unless ra == rb
      return nil
    end
    i = @rng.rand(@sprites.size)
    a, b = @sprites[i]
    @also = nil
    why =
      case n
      when 9..38
        p = pick(SC)
        v = @rng.rand < 0.5 ? pick(KIND[p]) : rv
        if @rng.rand < 0.5
          cmp(res { a.send(:"#{p}=", v) }, res { b.send(:"anil_web_sset_#{p}", v) }, "#{p}= #{v.inspect}")
        else
          cmp(res { a.send(p) }, res { b.send(:"anil_web_sget_#{p}") }, p.to_s)
        end
      when 39..50
        if @rng.rand < 0.65
          bm = @rng.rand < 0.85 ? pick(@bitmaps) : nil
          cmp(res { a.bitmap = bm }, res { b.anil_web_sset_bitmap(bm) }, "bitmap=")
        else
          cmp(res { a.bitmap }, res { b.anil_web_sget_bitmap }, "bitmap")
        end
      when 51..56
        w = pick(%i[src_rect tone color])
        oa = a.send(w)
        ob = b.send(:"anil_web_sget_#{w}")
        add_obj(oa, ob) unless a.disposed?
        "get #{w}"
      when 57..74
        pair = pick(@objs)
        return nil unless pair
        oa, ob = pair
        comps = COMPS.find { |k, _| oa.is_a?(k) }[1]
        case @rng.rand(4)
        when 0
          c = pick(comps)
          v = @rng.rand < 0.8 ? pick(NUMS) : rv
          cmp(res { oa.send(:"#{c}=", v) }, res { ob.send(:"#{c}=", v) }, "#{oa.class}.#{c}= #{v.inspect}")
        when 1
          c = pick(comps)
          cmp(res { oa.send(c) }, res { ob.send(c) }, "#{oa.class}.#{c}")
        when 2
          k = @rng.rand(10)
          if k == 0
            other = pick(@objs)
            cmp(res { oa.set(other[0]) }, res { ob.set(other[1]) }, "#{oa.class}.set(otro)")
          else
            args = Array.new(oa.is_a?(Rect) ? 4 : pick([3, 4, 4])) { @rng.rand < 0.9 ? pick(NUMS) : rv }
            cmp(res { oa.set(*args) }, res { ob.set(*args) }, "#{oa.class}.set(#{args.inspect})")
          end
        else
          if oa.is_a?(Rect)
            cmp(res { oa.empty }, res { ob.empty }, "Rect.empty")
          else
            da = oa.dup
            db = ob.dup
            @objs << [da, db]
            "dup"
          end
        end
      when 75..82
        w = pick(%i[src_rect tone color])
        k = { src_rect: Rect, tone: Tone, color: Color }[w]
        src = pick(@objs.select { |x| x[0].is_a?(k) })
        return nil unless src
        cmp(res { a.send(:"#{w}=", src[0]) }, res { b.send(:"anil_web_sset_#{w}", src[1]) }, "#{w}=")
      when 83..86
        k = pick([Tone, Color, Rect])
        args = k == Rect ? pick([[], Array.new(4) { pick(NUMS) }]) : Array.new(pick([0, 3, 4, 4])) { pick(NUMS) }
        @objs << [k.new(*args), new_untracked(k, args)]
        "#{k}.new"
      when 87..88
        if @rng.rand < 0.3
          a.dispose
          b.anil_web_sdispose
          # (los Rect/Tone/Color de un sprite eliminado no se usan más)
          own = [a.anil_web_sget_src_rect, a.anil_web_sget_tone, a.anil_web_sget_color]
          @objs.reject! { |x| own.any? { |o| o.equal?(x[0]) } }
          # Después de dispose: la capa no recuerda nada y el motor da el error de siempre
          cmp(res { a.bitmap }, res { b.anil_web_sget_bitmap }, "bitmap después de dispose")
          bm = a.anil_web_sget_bitmap
          cmp(res { a.bitmap = bm }, res { b.anil_web_sset_bitmap(bm) }, "bitmap= igual después de dispose")
          @fail ||= "src_rect después de dispose: la capa contesta otro objeto" unless a.src_rect.equal?(a.anil_web_sget_src_rect)
          cmp(res { a.src_rect = a.anil_web_sget_src_rect }, res { b.anil_web_sset_src_rect(b.anil_web_sget_src_rect) },
              "src_rect= después de dispose")
          cmp(res { a.x = 3 }, res { b.anil_web_sset_x(3) }, "x= después de dispose")
          cmp(res { a.x }, res { b.anil_web_sget_x }, "x después de dispose")
        end
        "dispose"
      when 89..91
        t = pick(@objs.select { |x| x[0].is_a?(Tone) })
        return nil unless t && !a.disposed?
        cmp(res { a.tone.set(t[0].red, t[0].green, t[0].blue, t[0].gray) },
            res { b.anil_web_sget_tone.set(t[1].red, t[1].green, t[1].blue, t[1].gray) }, "tone.set(otro.red…)")
      when 92..94
        return nil if a.disposed?
        args = [pick([0, 16, 32]), pick([0, 24]), 16, 24]
        cmp(res { a.src_rect.set(*args) }, res { b.anil_web_sget_src_rect.set(*args) }, "src_rect.set")
      when 95..97
        j = @rng.rand(@sprites.size)
        c, d = @sprites[j]
        return nil if a.disposed? || c.disposed?
        ra = res { c.src_rect = a.src_rect; c.tone = a.tone; c.zoom_x = a.zoom_x; c.x = a.x - a.ox; c.bitmap = a.bitmap; nil }
        rb = res do
          d.anil_web_sset_src_rect(b.anil_web_sget_src_rect); d.anil_web_sset_tone(b.anil_web_sget_tone)
          d.anil_web_sset_zoom_x(b.anil_web_sget_zoom_x); d.anil_web_sset_x(b.anil_web_sget_x - b.anil_web_sget_ox)
          d.anil_web_sset_bitmap(b.anil_web_sget_bitmap); nil
        end
        @also = j
        cmp(ra, rb, "copiar de un sprite a otro")
      else
        cmp(res { a.update }, res { b.update }, "update")
      end
    [i, why]
  end

  # Todas las transiciones entre valores de borde (de v1 a v2) de cada valor, con y sin la capa
  ZEROS = [0, 0.0, -0.0, 1, 1.0, 255, 0.5].freeze

  def self.bordes
    a = Sprite.new(@vp)
    b = Sprite.new(@vp)
    n = 0
    SC.each do |p|
      vals = KIND[p]
      vals.each do |v1|
        vals.each do |v2|
          [v1, v2].each do |v|
            cmp(res { a.send(:"#{p}=", v) }, res { b.send(:"anil_web_sset_#{p}", v) }, "#{p}= #{v.inspect}")
            ta = res { a.send(:"anil_web_sget_#{p}") }
            tb = res { b.send(:"anil_web_sget_#{p}") }
            @fail ||= "#{p} de #{v1.inspect} a #{v2.inspect}: motor con la capa #{ta.inspect}, sin #{tb.inspect}" unless same_res?(ta, tb)
            c = res { a.send(p) }
            @fail ||= "#{p} de #{v1.inspect} a #{v2.inspect}: la capa contesta #{c.inspect}, el motor #{ta.inspect}" unless same_res?(c, ta)
            return @fail if @fail
            n += 1
            breathe
          end
        end
      end
    end
    # Tone/Color: el del sprite y uno creado con new (guardan el número tal cual: -0.0 no es 0)
    [[a.tone, b.anil_web_sget_tone], [a.color, b.anil_web_sget_color],
     [Tone.new(0, 0, 0, 0), new_untracked(Tone, [0, 0, 0, 0])], [Color.new(0, 0, 0), new_untracked(Color, [0, 0, 0])],
     [a.src_rect, b.anil_web_sget_src_rect]].each do |oa, ob|
      c0 = COMPS.find { |k, _| oa.is_a?(k) }[1][0]
      ZEROS.each do |v1|
        ZEROS.each do |v2|
          [[v1, v1, v1, v1], [v2, v1, v1, v1], [v2, v2, v2, v2]].each do |args|
            cmp(res { oa.set(*args) }, res { ob.set(*args) }, "#{oa.class}.set(#{args.inspect})")
            @fail ||= "#{oa.class}.set de #{v1.inspect} a #{v2.inspect}: distinto en el motor" unless same_list?(vals(oa), vals(ob))
            @fail ||= check_obj(oa, "#{oa.class} (bordes)")
            return @fail if @fail
            n += 1
            breathe
          end
          cmp(res { oa.send(:"#{c0}=", v2) }, res { ob.send(:"#{c0}=", v2) }, "#{oa.class}.#{c0}= #{v2.inspect}")
          @fail ||= "#{oa.class}.#{c0}= de #{v1.inspect} a #{v2.inspect}: distinto en el motor" unless same_list?(vals(oa), vals(ob))
          @fail ||= check_obj(oa, "#{oa.class} (bordes)")
          return @fail if @fail
        end
      end
    end
    a.dispose
    b.anil_web_sdispose
    @bordes = n
    nil
  end

  def self.cmp(ra, rb, why)
    @fail ||= "resultado distinto en #{why}: capa #{ra.inspect[0, 120]} · motor #{rb.inspect[0, 120]}" unless same_res?(ra, rb)
    why
  end

  def self.run(steps = 2500)
    return "FALLA: la precarga no activó la capa" unless defined?(::AnilWeb) && AnilWeb.respond_to?(:fast_sprites) && AnilWeb.fast_sprites
    start = wall
    @rng = Random.new(11)
    @vp = Viewport.new(0, 0, 64, 64)
    @vp.visible = false # se dibujan cuadros en el medio (breathe): que no se vean los sprites de la prueba
    @breath = nil
    @bitmaps = Array.new(4) { |q| Bitmap.new(16 * (q + 1), 8 * (q + 2)) }
    @sprites = Array.new(4) { [Sprite.new(@vp), Sprite.new(@vp)] }
    @objs = []
    @fail = nil
    err = bordes
    return "FALLA: #{err} (valores de borde)" if err
    ops = 0
    steps.times do |s|
      r = op
      ops += 1
      breathe
      return "FALLA: #{@fail} (operación #{s})" if @fail
      if r
        err = check(r[0], r[1]) || (@also && check(@also, r[1]))
        return "FALLA: #{err} (operación #{s})" if err
      end
      next unless s % 50 == 49
      @sprites.each_index do |q|
        err = check(q, "repaso")
        return "FALLA: #{err} (operación #{s})" if err
      end
      @objs.each do |pair|
        next unless pair[0].instance_variable_get(:@__aw_o)
        err = check_obj(pair[0], "#{pair[0].class} suelto")
        return "FALLA: #{err} (operación #{s})" if err
        return "FALLA: #{pair[0].class} suelto distinto en el motor" unless same_list?(vals(pair[0]), vals(pair[1]))
      end
    end
    took = wall - start
    "OK · #{@bordes} valores de borde y #{ops} operaciones al azar iguales con y sin la capa · #{cuadro_tipico} · #{timing} · la prueba tardó #{format('%.1f', took)} s"
  ensure
    (@sprites || []).each { |pa| pa.each { |x| x.dispose unless x.disposed? } }
    (@bitmaps || []).each { |x| x.dispose unless x.disposed? }
    @vp&.dispose
    @sprites = @bitmaps = @objs = nil
  end

  # Un cuadro típico del mapa: 80 personajes con sombra (lo que hacen Sprite_Character y las sombras de
  # Añil en cada cuadro: casi todo igual que en el cuadro anterior; 10 caminan). ms por cuadro sin y con la capa.
  def self.cuadro_tipico(frames = 60)
    bm = Bitmap.new(128, 192)
    sh = Bitmap.new(32, 16)
    a = Array.new(160) { Sprite.new(@vp) }
    b = Array.new(160) { Sprite.new(@vp) }
    capa = lambda do |f|
      80.times do |e|
        c = a[2 * e]
        w = e < 10 ? f % 32 : 0
        x = 16 + (e % 20) * 32 + w
        y = 48 + (e / 20) * 32
        c.bitmap = bm
        c.visible = true
        c.src_rect.set((w / 8) * 32, 0, 32, 48)
        c.x = x
        c.y = y
        c.z = y + 32
        c.zoom_x = 1.0
        c.zoom_y = 1.0
        c.opacity = 255
        c.blend_type = 0
        c.bush_depth = 0
        c.ox = 16
        c.oy = 48
        c.tone.set(-20, -20, 0, 0)
        d = a[2 * e + 1]
        d.bitmap = sh
        d.visible = true
        d.x = x
        d.y = y - 4
        d.z = y + 31
        d.opacity = 160
        d.ox = 16
        d.oy = 8
      end
    end
    motor = lambda do |f|
      80.times do |e|
        c = b[2 * e]
        w = e < 10 ? f % 32 : 0
        x = 16 + (e % 20) * 32 + w
        y = 48 + (e / 20) * 32
        c.anil_web_sset_bitmap(bm)
        c.anil_web_sset_visible(true)
        c.anil_web_sget_src_rect.anil_web_vset((w / 8) * 32, 0, 32, 48)
        c.anil_web_sset_x(x)
        c.anil_web_sset_y(y)
        c.anil_web_sset_z(y + 32)
        c.anil_web_sset_zoom_x(1.0)
        c.anil_web_sset_zoom_y(1.0)
        c.anil_web_sset_opacity(255)
        c.anil_web_sset_blend_type(0)
        c.anil_web_sset_bush_depth(0)
        c.anil_web_sset_ox(16)
        c.anil_web_sset_oy(48)
        c.anil_web_sget_tone.anil_web_vset(-20, -20, 0, 0)
        d = b[2 * e + 1]
        d.anil_web_sset_bitmap(sh)
        d.anil_web_sset_visible(true)
        d.anil_web_sset_x(x)
        d.anil_web_sset_y(y - 4)
        d.anil_web_sset_z(y + 31)
        d.anil_web_sset_opacity(160)
        d.anil_web_sset_ox(16)
        d.anil_web_sset_oy(8)
      end
    end
    best = { motor => nil, capa => nil }
    3.times do
      [motor, capa].each do |fn|
        breathe
        t = wall
        frames.times { |f| fn.call(f) }
        dt = (wall - t) / frames
        best[fn] = dt if best[fn].nil? || dt < best[fn]
      end
    end
    format("cuadro típico (80 personajes con sombra): sin la capa %.2f ms, con la capa %.2f ms", best[motor] * 1000, best[capa] * 1000)
  ensure
    (a || []).each(&:dispose)
    (b || []).each(&:dispose)
    bm&.dispose
    sh&.dispose
  end

  # µs por llamada: al motor (método original) y con la capa cuando no hace falta llamarlo
  def self.timing
    s = Sprite.new(@vp)
    s.x = 5
    n = 4000
    t = wall
    n.times { s.anil_web_sset_x(5) }
    motor_set = wall - t
    t = wall
    n.times { s.x = 5 }
    capa_set = wall - t
    t = wall
    n.times { s.anil_web_sget_x }
    motor_get = wall - t
    t = wall
    n.times { s.x }
    capa_get = wall - t
    s.dispose
    us = ->(v) { format("%.2f", v * 1e6 / n) }
    "motor x= #{us[motor_set]} µs, x #{us[motor_get]} µs · con la capa x= #{us[capa_set]} µs, x #{us[capa_get]} µs"
  end
end
