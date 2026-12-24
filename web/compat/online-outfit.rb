# ---------------------------------------------------------------------------------------------
# AÑIL ONLINE — disfraces (pedido de los jugadores: «gorros de pokemones, gorros de colores, ropas de colores»; no de entrenadores).
# Se eligen en la página («Emulador → 🎨 Mi personaje») y los ven los dos. Los gorros están dibujados en art-hats.txt.
#
# No hay nada más para dibujar en cada cuadro: se arma una hoja del personaje ya vestida (los mismos 16 dibujos, con lugar para el
# gorro) y el juego la usa en lugar de la suya. Para eso hay que encontrar la cabeza y la ropa en la hoja de cualquier personaje:
#   - la cabeza: lo primero ancho que aparece desde arriba. El gorro tapa sus primeros renglones.
#   - la piel: el color de piel más usado de la cara. Donde termina, empieza la ropa.
#   - la remera y el pantalón: el color más usado de cada mitad del cuerpo, con sus sombras.
#
# Con la página:   "L\tO\t<gorro>\t<su color>\t<remera>\t<pantalón>" (vacío: como es); "L\tO" pide verse   ·   "»v <vista> <colores>
#   <renglones>…": cómo quedé, en el formato de art-*.txt. Al otro le llega en el saludo (H).
# ---------------------------------------------------------------------------------------------
module AnilOnline
  module Outfit
    HEAD = 14 # ancho de la cabeza para la que están dibujados los gorros, y su medio en el dibujo (de 26 puntos)
    MIDDLE = 13
    FOREHEAD = 7 # a cuántos renglones empieza la frente (si el personaje ya trae una gorra puede ser más abajo)
    VIEWS = %w[frente lado lado atras].freeze # por renglón de la hoja (el tercero es el espejo del segundo)
    SHEETS = /\APOKEMONTRAINER/ # las hojas de los personajes que se pueden elegir

    Look = Struct.new(:hat, :tint, :shirt, :pants) do
      # Lo que mandó la página, o el otro
      def self.read(fields)
        hat, *colors = Array(fields).map(&:to_s)
        new(Art["#{hat}.frente"] && hat, *Array.new(3) { |i| colors[i].to_s[/\A\h{6}\z/] })
      end

      def plain?
        none?
      end
    end

    class << self
      def rgb(hex)
        hex.to_i(16) << 8 | 255
      end

      # Un color por esa cantidad de luz (más de 1: se acerca al blanco)
      def light(color, k)
        3.times.sum do |i|
          v = color >> 8 * (3 - i) & 255
          v = k > 1 ? v + (255 - v) * (k - 1) : v * k
          v.round.clamp(0, 255) << 8 * (3 - i)
        end | 255
      end

      # [tono 0..360, saturación 0..1, brillo 0..1]
      def hsv(color)
        r, g, b = [24, 16, 8].map { |n| (color >> n & 255) / 255.0 }
        max = [r, g, b].max
        d = max - [r, g, b].min
        return [0, 0, max] if d == 0
        h = max == r ? (g - b) / d % 6 : max == g ? (b - r) / d + 2 : (r - g) / d + 4
        [h * 60, d / max, max]
      end

      def luma(color)
        (color >> 24 & 255) * 0.3 + (color >> 16 & 255) * 0.59 + (color >> 8 & 255) * 0.11
      end

      def skin?(color)
        h, s, v = hsv(color)
        h.between?(8, 42) && s.between?(0.15, 0.68) && v > 0.45
      end

      def near?(color, other)
        [24, 16, 8].sum { |n| ((color >> n & 255) - (other >> n & 255)).abs } < 110 && color & 255 > 127
      end

      # Los puntos de un dibujo, con el color elegido: los que se tiñen son a (más claro), b, c (más oscuro) y o (el contorno)
      def drawing(name, tint)
        colors, rows = Art[name]
        colors = colors.transform_values { |c| rgb(c) if c =~ /\A\h{6}\z/ }
        { "a" => 1.35, "b" => 1, "c" => 0.74, "o" => 0.36 }.each { |k, n| colors[k] = light(rgb(tint), n) } if tint && Art[name][0]["tinte"]
        [rows.map { |r| r.each_char.map { |c| colors[c] } }, Art[name][0]["alto"].to_i]
      end
    end

    # La hoja de un personaje: 4 × 4 dibujos
    class Sheet
      attr_reader :cw, :ch, :unit

      # raw: los puntos como los da el motor. Los del dibujo suelen ocupar 2 × 2: se trabaja de a uno.
      def initialize(raw, width, height)
        lines = Array.new(height) { |y| raw.byteslice(y * width * 4, width * 4) }
        double = width % 8 == 0 && height % 8 == 0 && lines.each_slice(2).all? { |a, b| a == b && a.unpack("Nx4" * (width / 2)) == a.unpack("x4N" * (width / 2)) }
        @unit = double ? 2 : 1
        lines = lines.each_slice(2).map { |a, _| a.unpack("Nx4" * (width / 2)) } if double
        @rows = lines.map { |l| (double ? l : l.unpack("N*")).map { |c| c & 255 == 0 ? 0 : c } }
        @zoom = 2 / @unit # lo que ocupa acá un punto de los gorros
        @cw = @rows[0].size / 4
        @ch = @rows.size / 4
      end

      def frame(row, col)
        @rows[row * @ch, @ch].map { |r| r[col * @cw, @cw] }
      end

      # El tramo pintado más largo de un renglón: [desde, hasta]
      def run(row)
        best = [0, 0]
        from = nil
        (row + [0]).each_with_index do |c, x|
          next from ||= x if c & 255 > 127
          best = [from, x] if from && x - from > best[1] - best[0]
          from = nil
        end
        best
      end

      # La cabeza en un dibujo: [primer renglón, el doble de la columna del medio, ancho], o nada si no se la encuentra
      def head(row, col)
        (@heads ||= {})[[row, col]] ||= begin
          f = frame(row, col)
          runs = Hash.new { |all, y| all[y] = run(f[y]) }
          wide = ->(y) { runs[y][1] - runs[y][0] }
          top = (0..@ch - 8 * @zoom).find { |y| (0..3).all? { |i| wide[y + i * @zoom] >= (5 + i) * @zoom } }
          crown = (top + @zoom...top + 4 * @zoom).map { |y| runs[y] } if top
          top ? [top, crown.map(&:first).min + crown.map(&:last).max, (top...top + 5 * @zoom).map(&wide).max] : []
        end
      end

      # La cara, de frente: [color de la piel, renglones de la cabeza hasta la frente, y hasta la ropa], o nada si no se la encuentra
      def face
        @face ||= begin
          top, twice, = head(0, 0)
          body = frame(0, 0)
          z = @zoom
          middle = ->(y, half) { body[y][[twice / 2 - half * z, 0].max...twice / 2 + half * z] }
          skin = (top + 6 * z...top + 13 * z).flat_map { |y| middle[y, 4] }.tally.select { |c, _| c & 255 > 127 && Outfit.skin?(c) }.max_by(&:last)&.first if top
          seen = skin ? (top...[top + 16 * z, @ch].min).select { |y| middle[y, 2].count(skin) >= 2 * z } : []
          seen.empty? ? [] : [skin, seen.first - top, seen.last + 1 - top]
        end
      end

      # Los colores de la ropa, { el de siempre => cuánta luz tiene respecto del más usado }: los de la remera y los del pantalón
      def clothes
        @clothes ||= begin
          top, twice, = head(0, 0)
          _, _, neck = face
          body = frame(0, 0)
          from = top + neck if neck
          feet = body.rindex { |r| r.any? { |c| c & 255 > 127 } }
          middle = ->(rows) { rows.flat_map { |r| r[[twice / 2 - 6 * @zoom, 0].max...twice / 2 + 6 * @zoom] }.select { |c| c & 255 > 127 }.tally }
          if from && feet > from + 3 * @zoom
            waist = from + (feet + 1 - from) * 6 / 10
            shirt = shades(middle[body[from...waist]], {})
            [shirt, shades(middle[body[waist...feet]], shirt)]
          else
            [{}, {}]
          end
        end
      end

      # De los colores de una zona, el más usado y sus sombras. No cuentan la piel ni el contorno (oscuro, y sin color propio).
      def shades(colors, except)
        line = frame(0, 0)[head(0, 0)[0]].find { |c| c & 255 > 127 }
        colors = colors.reject do |c, _|
          c == line || except[c] || Outfit.near?(c, face[0]) || (Outfit.luma(c) <= Outfit.luma(line) + 8 && Outfit.hsv(c)[1] < 0.35)
        end
        base = colors.max_by(&:last)&.first or return {}
        h, s, = Outfit.hsv(base)
        same = colors.keys.select do |c|
          h2, s2, = Outfit.hsv(c)
          s < 0.2 || s2 < 0.2 ? s < 0.2 && s2 < 0.2 : ((h - h2 + 180) % 360 - 180).abs < 28
        end
        same.to_h { |c| [c, Outfit.luma(c) / Outfit.luma(base)] }
      end

      # Es el personaje de otra hoja (la de caminar), corriendo o en bicicleta: su ropa tiene los mismos colores. Si se los buscara
      # solo acá, podría cambiar de tono al correr, o teñirse la bicicleta. more: aceptar también las sombras que solo estén acá.
      def like(face, clothes, more)
        @face = face if self.face.empty?
        here = @rows.flatten.tally
        return unless clothes.any? { |colors| colors.any? { |c, _| here[c] } }
        @clothes = clothes.zip(self.clothes).map do |known, found|
          next known if !more || (known.keys & found.keys).empty?
          found.to_h { |c, _| [c, Outfit.luma(c) / Outfit.luma(known.key(1.0))] }.merge(known)
        end
      end

      # Para el log
      def to_s
        "#{@cw * @unit}x#{@ch * @unit}/#{@unit} cabeza #{head(0, 0).join(",")} cara #{face[1, 2].to_a.join(",")} ropa #{clothes.map(&:size).join("+")}"
      end

      # Los renglones de la hoja vestida. Los dibujos quedan más altos y más anchos si hace falta para el gorro.
      def dress(look)
        z = @zoom
        hats = look.hat ? VIEWS.map { |v| Outfit.drawing("#{look.hat}.#{v}", look.tint) } : []
        # Si el personaje ya trae una gorra, el gorro va más abajo, hasta la frente: que no asome
        drop = ((face[1] || 0) - FOREHEAD * z).clamp(0, 4 * z)
        drop += (FOREHEAD - 1 - low(hats[0][0]) + hats[0][1]) * z if drop > 0 && look.hat
        tops = Array.new(16) { |i| head(i / 4, i % 4)[0] }.compact
        hats = [] if tops.empty?
        up = hats.empty? ? 0 : [hats.map(&:last).max * z - drop, 0].max
        room = [up - tops.min.to_i, 0].max
        side = hats.empty? ? 0 : [15 * z - @cw / 2, 0].max
        wide = @cw + 2 * side
        dye = {}
        [look.shirt, look.pants].zip(clothes) { |new, old| old.each { |c, k| dye[c] = Outfit.light(Outfit.rgb(new), k) } if new }
        4.times.flat_map do |row|
          rows = Array.new(room + @ch) { [] }
          4.times do |col|
            top, twice, = head(row, col)
            f = frame(row, col).each_with_index.map do |r, y|
              r = r.map { |c| dye[c] || c } if top && face[2] && y >= top + face[2] && !dye.empty?
              Array.new(side, 0) + r + Array.new(side, 0)
            end
            f = Array.new(room) { Array.new(wide, 0) } + f
            put(f, *hats[row], row, room + top, drop, twice / 2 + side) if top && hats[row]
            f.each_with_index { |r, y| rows[y].concat(r) }
          end
          rows
        end
      end

      # El gorro en un dibujo: middle es la columna del medio de la cabeza, top su primer renglón, y drop cuánto más abajo va
      def put(f, lines, up, row, top, drop, middle)
        z = @zoom
        wide = head(0, 0)[2]
        extra = wide <= 12 * z ? -1 : ((wide - 16 * z) / (2.0 * z)).ceil.clamp(0, 2) # puntos de más de cada lado, según la cabeza
        lines = widen(row == 2 ? lines.map(&:reverse) : lines, extra)
        left = middle - (MIDDLE + extra) * z
        start = top + drop - up * z
        # Hasta donde el gorro tapa todo el ancho, se borra lo que asoma de la cabeza (y de costado, todo lo de adelante: una visera)
        half = wide / 2 + 3 * z
        area = (row == 1 ? 0 : middle - half).clamp(0, nil)...(row == 2 ? f[0].size : middle + half).clamp(0, f[0].size)
        (top...start + (low(lines) + 1) * z).each do |y|
          line = y < start ? [] : lines[(y - start) / z]
          first = line.index(&:itself)
          inside = first ? left + first * z...left + (line.rindex(&:itself) + 1) * z : 0...0
          area.each { |x| f[y][x] = 0 unless inside.cover?(x) }
        end
        lines.each_with_index do |line, i|
          z.times do |k|
            y = start + i * z + k
            next if y < 0 || y >= f.size
            line.each_with_index { |c, x| z.times { |n| f[y][left + x * z + n] = c if (left + x * z + n).between?(0, f[y].size - 1) } if c }
          end
        end
      end

      # El último renglón en que tapa todo el ancho de la cabeza
      def low(lines)
        lines.rindex { |l| l.count(&:itself) >= HEAD } || -1
      end

      # Un dibujo más ancho o más angosto: se repite o se saca una columna de cada lado, la que menos cambia respecto de la de al lado
      # (las dos del medio no: sería borrar una nariz o un pico)
      def widen(lines, extra)
        return lines if extra == 0
        last = 2 * MIDDLE - 1
        a = (MIDDLE - 6..MIDDLE - 2).min_by { |x| lines.sum { |l| (l[x] == l[x + 1] ? 0 : 1) + (l[last - x] == l[last - x - 1] ? 0 : 1) } }
        lines.map { |l| l[0...a] + [l[a]] * (extra + 1) + l[a + 1...last - a] + [l[last - a]] * (extra + 1) + l[last - a + 1..] }
      end

      # Para raw_data
      def pack(rows)
        return rows.map { |r| r.pack("N*") }.join if @unit == 1
        rows.map { |r| r.zip(r).flatten.pack("N*") * 2 }.join
      end
    end

    # La hoja vestida, con lo que el juego le pide a un AnimatedBitmap. El juego la suelta y la vuelve a pedir cada vez que se empieza
    # o se deja de correr: queda guardada mientras alguno de los dos vaya vestido así.
    class Suit
      attr_reader :bitmap, :over # (lo que queda vacío arriba de cada dibujo, en píxeles)

      def initialize(sheet, look)
        rows = sheet.dress(look)
        @over = rows.index { |r| r.any?(&:positive?) }.to_i * sheet.unit
        @users = 0
        @bitmap = Bitmap.new(rows[0].size * sheet.unit, rows.size * sheet.unit)
        @bitmap.raw_data = sheet.pack(rows)
      end

      def width = @bitmap.width
      def height = @bitmap.height
      def length = 1
      def currentIndex = 0
      def update = nil
      def disposed? = @bitmap.disposed?

      def take
        @users += 1
        self
      end

      def dispose
        @users -= 1
      end

      # Ya nadie se viste así
      def free
        @users <= 0 && (@bitmap.dispose || true)
      end
    end

    # Mi personaje: cada vez que el juego le cambia la hoja, se le pone la vestida
    module Worn
      def refresh_graphic
        was = @charbitmap
        super
        put_suit unless @charbitmap.equal?(was)
      end

      def put_suit
        suit = @charbitmap && @character_name && Outfit.suit(@character_name, @character_hue, Outfit.mine) or return
        @charbitmap.dispose
        @charbitmap = suit
        @cw = suit.width / 4
        @ch = suit.height / 4
        self.ox = @cw / 2
      end
    end

    class << self
      # Como elegí verme (en la página)
      def mine
        @mine ||= Look.new
      end

      # De la página: así quiero verme. Sin nada: quiere ver cómo quedo.
      def asked(fields)
        look = fields.empty? ? mine : Look.read(fields)
        if look != mine
          @mine = look
          sprite = $scene.is_a?(Scene_Map) && $scene.spritesetGlobal&.playersprite
          sprite.instance_variable_set(:@character_name, nil) if sprite && !sprite.disposed? # (la vuelve a cargar)
          AnilOnline.introduce if AnilOnline.connected?
        end
        show if AnilOnline.in_game?
      end

      # La hoja vestida así, o nada si va como es
      def suit(name, hue, look)
        return if !look || look.plain? || !name.match?(SHEETS)
        tidy
        return @suits[[name, hue, look]]&.take if @suits.key?([name, hue, look])
        # (también la de correr, o la de caminar: que no haya que armarla justo cuando empieza a correr)
        walk = name.delete_suffix("_run")
        [walk, walk + "_run"].each do |n|
          @suits[[n, hue, look]] ||= (Suit.new(sheet(n, hue), look) if pbResolveBitmap("Graphics/Characters/" + n))
        end
        @suits[[name, hue, look]]&.take
      rescue StandardError => e
        @suits[[name, hue, look]] = nil
        AnilOnline.report("disfraz", e)
        nil
      end

      def sheet(name, hue)
        anim = AnimatedBitmap.new("Graphics/Characters/" + name, hue)
        sheet = Sheet.new(anim.bitmap.raw_data, anim.width, anim.height)
        @known ||= {} # [cara, ropa] de cada personaje, de su hoja de caminar
        walk = name.sub(/_(?:run|bike|surf|fish_offset)\z/, "")
        if walk == name
          AnilOnline.log("disfraz: #{name} #{sheet}") unless @known[[name, hue]]
          @known[[name, hue]] ||= [sheet.face, sheet.clothes]
        elsif pbResolveBitmap("Graphics/Characters/" + walk)
          sheet(walk, hue) unless @known[[walk, hue]]
          sheet.like(*@known[[walk, hue]], name.end_with?("_run"))
        end
        sheet
      ensure
        anim&.dispose
      end

      # Las que ya no usa ninguno
      def tidy
        @suits ||= {}
        now = [mine, (AnilOnline.friend || {})[:look]]
        @suits.delete_if { |(_, _, look), s| !now.include?(look) && (s.nil? || s.free) }
      end

      # Quedaron en blanco, y ya nadie las tiene puestas (online-redraw.rb)
      def forget_pictures
        @suits&.each_value { |s| s&.bitmap&.dispose }
        @suits = {}
      end

      # Cómo quedo, para la página: de frente, de lado y de atrás
      def show
        name = GameData::PlayerMetadata.get($player.character_ID).walk_charset
        rows = sheet(name, 0).dress(mine)
        w = rows[0].size / 4
        h = rows.size / 4
        views = [0, 1, 3].map { |i| rows[i * h, h].map { |r| r[0, w] } }
        used = views.flatten(1)
        top = (0...h).find { |y| views.any? { |v| v[y].any?(&:positive?) } } or return
        left = used.filter_map { |r| r.index(&:positive?) }.min
        right = used.filter_map { |r| r.rindex(&:positive?) }.max
        letters = [*"a".."z", *"A".."Z", *"0".."9", *"!#$%&*+-/<=>?@^_~".chars]
        names = Hash.new { |all, c| all[c] = c & 255 < 128 ? "." : letters.shift || all.keys.last && all.values.last }
        views.each_with_index do |v, i|
          text = v[top..].map { |r| r[left..right].map { |c| names[c] }.join }
          AnilOnline.out("v", i, names.filter_map { |c, l| "#{l}:#{(c >> 8).to_s(16).rjust(6, "0")}" if l != "." }.join(" "), *text)
        end
      end

      def install
        AnilWeb.wrap(Spriteset_Global, :initialize, "disfraz") do |orig, args, blk|
          r = __send__(orig, *args, &blk)
          @playersprite.extend(Worn)
          if @playersprite.put_suit
            @playersprite.update
          end
          r
        end
      end
    end
  end
end
