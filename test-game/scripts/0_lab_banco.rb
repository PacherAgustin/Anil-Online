# encoding: utf-8
# LABORATORIO (anil-web-lab): banco de medición DENTRO del motor.
# Corre solo con el interruptor banco=1 (panel «🧪 Laboratorio» o play.html?game=prueba&lab=banco:1), antes del bucle
# del juego de prueba, y anota todo en el log con «[lab] banco …». Mide con el reloj real (AnilWeb.wall), porque el
# monotónico del motor web solo avanza entre cuadros.
#   ruby     — velocidad de Ruby (bucle de cuentas, arrays, hashes y textos): para comparar opciones de compilación.
#   imágenes — Bitmap.new("Graphics/Pictures/…") leído del archivo contra el caché de imágenes (interruptor img), y que la
#              copia del caché sea idéntica píxel por píxel a la imagen leída del archivo.
#   gc       — con ~1 millón de objetos viejos (como los datos de Añil en memoria): RPG::Cache.clear con la limpieza
#              completa de una vez (full), repartida (inc) y sin forzarla (no), y los cuadros que siguen.
#   efectos  — cuánto tarda el primer cuadro que dibuja cada efecto (tono, color, mezclas, transición…) contra el segundo.
#   oscuro   — la oscuridad de las cuevas (laboratorio oscuro): fill_rect angostos con y sin un Color.new cada uno, y un
#              círculo de luz con el drawCircle de prueba contra la versión rápida de la precarga.
module LabBanco
  def self.on?
    defined?(AnilWebLab) && AnilWebLab::OPTS["banco"] == "1" && defined?(AnilWeb)
  end

  def self.log(msg)
    $stdout.puts("[lab] banco #{msg}")
    $stdout.flush
  rescue StandardError
    nil
  end

  def self.wall
    AnilWeb.wall
  end

  def self.ms(t)
    format("%.1f", t * 1000)
  end

  def self.run
    return unless on?
    t0 = wall
    log("inicio · interruptores: #{AnilWebLab::OPTS.map { |k, v| "#{k}=#{v}" }.join(' ')}")
    %i[ruby ganchos imagenes mapa gc efectos oscuro].each do |part|
      begin
        send(part)
      rescue Exception => e # (un error en una parte no corta las demás)
        log("#{part}: ERROR #{e.class}: #{e.message[0, 120]}")
      end
      Graphics.update
    end
    log(format("fin (%.1f s)", wall - t0))
  end

  # --- ruby ---
  def self.ruby_loop
    x = 0
    a = nil
    h = nil
    150_000.times do |i|
      x += (i * 7) % 13
      a = [i, i + 1, i.to_s]
      h = { k: i, v: a }
      x += h[:v].size
    end
    x
  end

  def self.ruby
    best = nil
    3.times do
      Graphics.update
      t = wall
      ruby_loop
      dt = wall - t
      best = dt if best.nil? || dt < best
    end
    log("ruby: #{ms(best)} ms (mejor de 3)")
  end

  # --- ganchos: lo que agrega la precarga a cada Graphics.update (FPS, tirones, GC) ---
  def self.ganchos
    n = 3000
    t1 = wall
    fc = Graphics.frame_count
    AnilWeb.lf_end(t1, t1, fc, fc)
    t = wall
    n.times { AnilWeb.perf_frame(t1, t1, fc, fc) }
    perf = (wall - t) / n
    t = wall
    n.times { AnilWeb.lf_end(t1, t1, fc, fc) }
    lf = (wall - t) / n
    log(format("ganchos por cuadro: FPS %.3f ms · tirones/GC %.3f ms · total %.3f ms (%.1f %% de un cuadro de 16,7 ms)",
               perf * 1000, lf * 1000, (perf + lf) * 1000, 100.0 * (perf + lf) / (1 / 60.0)))
  end

  # --- imágenes ---
  IMGS = %w[lab_chico lab_mochila lab_alto lab_turbo1 lab_turbo2 lab_turbo3].freeze

  def self.load_times(name, n)
    path = "Graphics/Pictures/#{name}"
    times = []
    n.times do
      t = wall
      b = Bitmap.new(path)
      times << wall - t
      b.dispose
    end
    times
  end

  # Igual píxel por píxel (paso: compara uno de cada `step` píxeles en cada fila)
  def self.same_pixels?(a, b, step = 1)
    return [false, 0] unless a.width == b.width && a.height == b.height
    n = 0
    (0...a.height).each do |y|
      x = y % step
      while x < a.width
        ca = a.get_pixel(x, y)
        cb = b.get_pixel(x, y)
        va = [ca.red.to_i, ca.green.to_i, ca.blue.to_i, ca.alpha.to_i]
        vb = [cb.red.to_i, cb.green.to_i, cb.blue.to_i, cb.alpha.to_i]
        return [false, n, "#{x},#{y}: #{va.join(',')} ≠ #{vb.join(',')}"] unless va == vb
        n += 1
        x += step
      end
    end
    [true, n]
  end

  def self.imagenes
    had = AnilWeb.img_on
    rows = []
    [false, true].each do |cache|
      next if cache && !had && AnilWeb::IMG_BUDGET <= 0
      AnilWeb.img_clear
      AnilWeb.img_on = cache
      IMGS.each do |name|
        Graphics.update
        times = load_times(name, 11)
        first = times.shift
        rows << [name, cache, first, times.sum / times.size]
      end
    end
    AnilWeb.img_on = had
    by = rows.group_by { |r| r[0] }
    parts = by.map do |name, rs|
      off = rs.find { |r| !r[1] }
      on = rs.find { |r| r[1] }
      s = "#{name} leída #{ms(off[3])} ms"
      s += format(" · caché %s ms (%.0f×)", ms(on[3]), off[3] / [on[3], 1e-6].max) if on
      s
    end
    log("imágenes (promedio de 10 cargas; la 1ª aparte): " + parts.join(" | "))
    off_sum = rows.reject { |r| r[1] }.sum { |r| r[3] }
    on_rows = rows.select { |r| r[1] }
    if on_rows.any?
      on_sum = on_rows.sum { |r| r[3] }
      log(format("imágenes total (una de cada): leída %s ms · caché %s ms · mejora %.0f %%", ms(off_sum), ms(on_sum), 100.0 * (off_sum - on_sum) / off_sum))
      # Copia exacta: la del caché contra la leída del archivo
      AnilWeb.img_clear
      AnilWeb.img_on = true
      checks = { "lab_chico" => 1, "lab_turbo1" => 1, "lab_mochila" => 5, "lab_alto" => 7 }.map do |name, step|
        path = "Graphics/Pictures/#{name}"
        Bitmap.new(path).dispose # (la guarda)
        h0 = AnilWeb.img_stats[:hit]
        from_cache = Bitmap.new(path)
        hit = AnilWeb.img_stats[:hit] == h0 + 1
        AnilWeb.img_on = false
        from_file = Bitmap.new(path)
        AnilWeb.img_on = true
        ok, n, why = same_pixels?(from_cache, from_file, step)
        from_cache.dispose
        from_file.dispose
        "#{name} #{hit ? '' : '(¡no vino del caché!) '}#{ok && hit ? 'idéntica' : 'DISTINTA ' + why.to_s} (#{n} px)"
      end
      AnilWeb.img_on = had
      AnilWeb.img_clear
      log("imágenes copia exacta: " + checks.join(" · "))
    end
  end

  # --- mapa: volver a un mapa (como Scene_Map#transfer_player: RPG::Cache.clear y crear los sprites de nuevo) ---
  def self.mapa_vuelta
    t = wall
    RPG::Cache.clear
    sprites = Array.new(30) do |i|
      sp = Sprite.new
      sp.bitmap = RPG::Cache.load_bitmap("Graphics/Pictures/", IMGS[i % IMGS.size])
      sp
    end
    dt = wall - t
    Graphics.update
    sprites.each(&:dispose)
    dt
  end

  def self.mapa
    return log("mapa: sin RPG::Cache") unless defined?(RPG::Cache) && RPG::Cache.respond_to?(:load_bitmap)
    had = AnilWeb.img_on
    res = {}
    [false, true].each do |cache|
      next if cache && AnilWeb::IMG_BUDGET <= 0
      AnilWeb.img_clear
      AnilWeb.img_on = cache
      first = mapa_vuelta
      backs = Array.new(3) { mapa_vuelta }
      res[cache] = [first, backs.sum / backs.size]
    end
    AnilWeb.img_on = had
    AnilWeb.img_clear
    off = res[false]
    on = res[true]
    msg = format("mapa (RPG::Cache.clear + 30 sprites con 6 imágenes): sin caché 1ª vez %s ms, al volver %s ms", ms(off[0]), ms(off[1]))
    msg += format(" · con caché 1ª vez %s ms, al volver %s ms (%.0f %% menos)", ms(on[0]), ms(on[1]), 100.0 * (off[1] - on[1]) / off[1]) if on
    log(msg)
  end

  # --- gc ---
  def self.frames_after(n, garbage)
    worst = 0.0
    long = 0
    last = wall
    t = last
    n.times do
      garbage.times { |i| [i, "x#{i}"] } # (basura como la de un cuadro del juego)
      Graphics.update
      now = wall
      gap = now - last
      worst = gap if gap > worst
      long += 1 if gap > 0.05
      last = now
    end
    [worst, long, wall - t]
  end

  def self.gc
    Graphics.update
    t = wall
    $lab_heap = Array.new(200_000) { |i| ["dato#{i}", i, { k: i, s: "x" * (i % 20) }, [i * 0.5]] }
    t_build = wall - t
    GC.start
    GC.start
    live = (GC.stat(:heap_live_slots) rescue 0)
    old = (GC.stat(:old_objects) rescue 0)
    Graphics.update
    t = wall
    GC.start
    t_full = wall - t
    t = wall
    GC.start(full_mark: false)
    t_minor = wall - t
    log(format("gc: montón de %d objetos vivos (%d viejos; armado %.0f ms) · GC.start completo %s ms · GC rápido (solo nuevos) %s ms",
               live, old, t_build * 1000, ms(t_full), ms(t_minor)))
    unless defined?(RPG::Cache) && RPG::Cache.respond_to?(:clear) && AnilWeb.respond_to?(:gc_clear_wrapped)
      log("gc: sin RPG::Cache.clear medido (falta la sección 16 de la precarga)")
      return
    end
    res = %w[full inc rapida no].map do |mode|
      frames_after(30, 2000) # (asentar)
      prev = AnilWeb.gc_mode
      AnilWeb.gc_mode = mode
      t = wall
      RPG::Cache.clear
      t_clear = wall - t
      Graphics.update
      t_frame = wall - t
      AnilWeb.gc_mode = prev
      worst, long, total = frames_after(120, 2000)
      [mode, t_clear, t_frame, worst, long, total]
    end
    log("gc RPG::Cache.clear (con el mismo montón): " + res.map { |m, c, f, w, l, tot|
      format("%s: clear %s ms, su cuadro %s ms, peor de los 120 siguientes %s ms (%d de más de 50 ms; total %.2f s)", m, ms(c), ms(f), ms(w), l, tot)
    }.join(" | "))
    worst = res.map { |r| [r[0], [r[2], r[3]].max] }.to_h
    log("gc pausa máxima (su cuadro o los 120 siguientes): " + worst.map { |m, w|
      m == "full" ? "full #{ms(w)} ms" : format("%s %s ms (%+.0f %%)", m, ms(w), 100.0 * (w - worst["full"]) / worst["full"])
    }.join(" · "))
    $lab_heap = nil
  end

  # --- efectos ---
  def self.frame_time
    t = wall
    Graphics.update
    wall - t
  end

  def self.efectos
    src = Bitmap.new(64, 64)
    src.fill_rect(0, 0, 64, 64, Color.new(200, 120, 40, 200))
    tests = {
      "sprite" => ->(s) {},
      "opacidad" => ->(s) { s.opacity = 128 },
      "tono" => ->(s) { s.tone = Tone.new(40, -20, 10, 80) },
      "color" => ->(s) { s.color = Color.new(255, 0, 0, 120) },
      "mezcla suma" => ->(s) { s.blend_type = 1 },
      "mezcla resta" => ->(s) { s.blend_type = 2 },
      "arbusto" => ->(s) { s.bush_depth = 16 },
      "onda" => ->(s) { s.wave_amp = 4 if s.respond_to?(:wave_amp=) },
      "zoom+giro" => ->(s) { s.zoom_x = 1.5; s.angle = 30 },
    }
    out = []
    tests.each do |name, setup|
      s = Sprite.new
      s.bitmap = src
      s.x = 560
      s.y = 400
      s.z = 9999
      setup.call(s)
      a = frame_time
      b = frame_time
      s.dispose
      out << format("%s %s→%s", name, ms(a), ms(b))
    end
    vp = Viewport.new(0, 0, 640, 480)
    vp.z = 9998
    sv = Sprite.new(vp)
    sv.bitmap = src
    vp.tone = Tone.new(-30, -30, 0, 50)
    a = frame_time
    b = frame_time
    out << format("viewport tono %s→%s", ms(a), ms(b))
    vp.flash(Color.new(255, 255, 255, 128), 10)
    a = frame_time
    b = frame_time
    out << format("destello %s→%s", ms(a), ms(b))
    sv.dispose
    vp.dispose
    blur = Bitmap.new(128, 128)
    t = wall
    blur.blur if blur.respond_to?(:blur)
    out << format("Bitmap#blur %s ms", ms(wall - t))
    t = wall
    blur.hue_change(90)
    out << format("hue_change %s ms", ms(wall - t))
    blur.dispose
    2.times do |i|
      t = wall
      Graphics.freeze
      Graphics.transition(8)
      out << format("transición %d (8 cuadros) %s ms", i + 1, ms(wall - t))
    end
    src.dispose
    log("efectos (1er cuadro→2º, ms; pre=#{AnilWebLab::OPTS['pre']}): " + out.join(" · "))
  end

  # --- oscuro ---
  # (cada parte se repite R veces: el reloj del motor web tiene 1 ms de resolución)
  def self.oscuro
    w = 512
    h = 384
    n = 600
    r = 20
    bmp = Bitmap.new(w, h)
    out = []
    2.times do |vuelta|
      Graphics.update
      t = wall
      r.times do
        bmp.clear
        bmp.fill_rect(0, 0, w, h, Color.new(0, 0, 0, 245))
        n.times { |i| bmp.fill_rect((i * 2) % w, 40, 2, 200 + i % 50, Color.new(0, 0, 0, 163.3)) }
      end
      t_dib = (wall - t) / r
      Graphics.update
      t = wall
      r.times { n.times { Color.new(0, 0, 0, 163.3) } }
      t_col = (wall - t) / r
      Graphics.update
      c = Color.new(0, 0, 0, 163.3)
      t = wall
      r.times { n.times { |i| bmp.fill_rect((i * 2) % w, 40, 2, 200 + i % 50, c) } }
      t_uno = (wall - t) / r
      t_c = t_f = 0.0
      if defined?(DarknessSprite) && DarknessSprite.method_defined?(:anil_web_lab_drawCircle) && defined?(AnilWeb::DARK_ON)
        s = DarknessSprite.new
        s.visible = false
        Graphics.update
        t = wall
        r.times { (1..3).each { |f| s.anil_web_lab_drawCircle(256, 192, 3, f, 200) } }
        t_c = (wall - t) / r
        t = wall
        r.times { (1..3).each { |f| AnilWeb.dark_fast(bmp, 256, 192, 3, f, 200) } }
        t_f = (wall - t) / r
        s.dispose
      end
      Graphics.update
      out << format("%d: %d fill_rect con su Color.new %.2f ms (los Color.new solos %.2f ms; con un solo Color %.2f ms) · " \
                    "círculo de radio 200 (3 tonos): drawCircle %.2f ms, rápido %.2f ms",
                    vuelta + 1, n + 1, t_dib * 1000, t_col * 1000, t_uno * 1000, t_c * 1000, t_f * 1000)
    end
    bmp.dispose
    log("oscuro (#{w}×#{h}): " + out.join(" | "))
  end
end
