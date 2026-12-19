# encoding: utf-8
# zz-anil-web.rb — script de compatibilidad de Añil Web (precarga de mkxp-z).
#
# La página lo copia a <sistema>/mkxp-z/Scripts/Preload/ y lo activa con la opción del core
# "mkxp-z_preload-…". Corre ANTES de los scripts del juego y DESPUÉS de win32_wrap.rb (que viene
# con mkxp-z y ya imita parte de Win32API): por eso el nombre empieza con "zz-".
# No modifica ningún archivo del juego.
#
# Qué hace:
#   1. HTTPLite falso (en el navegador el motor no tiene red): falla como "sin conexión", y los
#      juegos (actualizador, modo online) lo atrapan con `rescue`. Más HTTPLite::JSON (JSON5).
#   2. Más funciones de Win32API que usan los juegos de Essentials (leer Game.ini, tamaño de
#      pantalla, cuadros de mensaje, conversión de texto, temporizadores…).
#   3. Mide los FPS reales (con el reloj real) y los escribe en el log cada 10 s ("[anil-web] FPS …"),
#      con cuánto tarda Ruby en cada cuadro; cada 1 s se los pasa a la página (barra de arriba).
#   4. Bibliotecas nativas que el Ruby web no trae (socket, io/wait, io/console): versiones falsas
#      para que los plugins online (p. ej. Cable Club) carguen; al conectarse fallan como "sin conexión".
#   5. Kernel.exit! → cierre normal (en el motor web exit! mata Ruby y deja la pantalla negra sin aviso).
#   6. Revisa los scripts y plugins del juego y anota en el log qué bibliotecas piden (require) y qué
#      funciones de Win32API usan que todavía no están imitadas (para corregir todo de una vez).
#   7. Seguimiento de la carga (script actual, excepciones, actividad) para encontrar dónde se traba.
#   8. System.uptime que no se congela dentro de un cuadro largo (si no, las esperas activas de
#      Essentials, como la del cartel de error, no terminan nunca y el juego queda colgado).
#      Pide el reloj del motor una sola vez por cuadro (solo cambia al dibujar un cuadro).
#   9. Marshal.load de un archivo lo lee entero de una vez (en la web cada lectura chica es una
#      operación lenta del disco del sitio; un archivo de datos grande tardaba 40 s en el iPhone).
#  11. Funciones que Ruby 3.2 quitó y los juegos todavía usan (en escritorio mkxp-z trae Ruby 3.1; la web,
#      3.3): File.exists?, Dir.exists?, taint, Fixnum… Añil se cerraba en el primer combate por File.exists?.
#  10. Ajustes para la web: los cuadros por segundo como en escritorio (mkxp.json), Graphics.scale
#      sin efecto (achicaba la imagen), y en Essentials: sin las opciones de tamaño de pantalla, VSync
#      y entrada de texto, y los textos (nombres, búsquedas) siempre con la grilla de letras.
#  12. Botones de la página en el mapa (B no abre el menú y mantenido corre; «Menú» lo abre, como en
#      Game Boy), opción «Modo ahorro (web)» (30 cuadros por segundo) y perfil del mapa en el log.
#  13. Tiles del mapa más rápidos: el mismo dibujo de Essentials v21.1, sin las llamadas al motor que no
#      cambian nada (releer el mapa quieto, mover en x y en y cuando solo cambió uno, volver a borrar).
#  14. Sprites sin llamadas repetidas al motor: asignar a un sprite el mismo valor que ya tiene, o leer
#      un valor que no cambió, no cruza al motor (los personajes y sus sombras lo hacen en cada cuadro).
#  15. Tirones: si entre dos cuadros pasan más de 100 ms, anota en el log en qué se fue el tiempo
#      (load_data, imágenes, preparar mapas y sprites, música, limpieza de memoria de Ruby…).

module AnilWeb
  VERSION = "10"
  @logged = {}

  def self.log(msg)
    $stdout.puts("[anil-web] #{msg}")
    $stdout.flush rescue nil
  end

  # Escribe el mensaje una sola vez (para no llenar el log con llamadas repetidas)
  def self.log_once(key, msg)
    return if @logged[key]
    @logged[key] = true
    log(msg)
  end

  def self.now
    Process.clock_gettime(Process::CLOCK_MONOTONIC)
  rescue StandardError
    Time.now.to_f
  end

  START = now

  # Reloj de pared (real). OJO: en el motor web el reloj monotónico (Process.clock_gettime,
  # System.uptime) solo avanza entre cuadros: dentro de una carga larga sin Graphics.update queda
  # congelado. Para medir duraciones y para GetTickCount se usa este.
  def self.wall
    Process.clock_gettime(Process::CLOCK_REALTIME)
  rescue StandardError
    Time.now.to_f
  end

  START_WALL = wall

  def self.screen_size
    [Graphics.width, Graphics.height]
  rescue StandardError
    [512, 384]
  end

  # Lee una clave de un .ini (por defecto Game.ini del juego), sin distinguir mayúsculas.
  def self.ini_value(section, key, file = nil)
    file = "Game.ini" if file.nil? || file.to_s.empty? || file.to_s =~ /(^|[\\\/])game\.ini\z/i
    path = file.to_s.tr("\\", "/").sub(/\A\.\//, "")
    text = File.open(path, "rb") { |f| f.read } rescue (return nil)
    text = text.force_encoding("UTF-8")
    current = nil
    text.each_line do |line|
      line = line.strip
      if line =~ /\A\[(.+)\]\z/
        current = $1.strip.downcase
      elsif current == section.to_s.downcase && line =~ /\A([^=]+)=(.*)\z/ && $1.strip.downcase == key.to_s.downcase
        return $2.strip
      end
    end
    nil
  end

  # Copia bytes a un buffer de Win32API (String mutable que el juego pasó como argumento)
  def self.fill(buf, bytes)
    return 0 unless buf.is_a?(String)
    n = [bytes.bytesize, buf.bytesize].min
    i = 0
    bytes.each_byte do |b|
      break if i >= n
      buf.setbyte(i, b)
      i += 1
    end
    n
  end
end

AnilWeb.log("compatibilidad v#{AnilWeb::VERSION} cargada · Ruby #{RUBY_VERSION}")

# ---------------------------------------------------------------------------------------------
# 1. HTTPLite falso (sin red) + HTTPLite::JSON
#    En escritorio, HTTPLite sin conexión lanza MKXPError (que NO es StandardError). Los juegos lo
#    atrapan de varias formas: `rescue MKXPError`, `rescue => e` o `… rescue ""`. El error de acá
#    (AnilWeb::NoNetworkError) es un RuntimeError y además `rescue MKXPError` también lo atrapa,
#    así sirve para las tres.
#    HTTPLite::JSON existe en escritorio (JSON5: admite comentarios y comas de más); las Opciones de
#    Añil lo usan para leer mkxp.json. Se agrega ParserError (escritorio no lo tiene, pero hay
#    juegos que lo nombran en un `rescue`).
# ---------------------------------------------------------------------------------------------
module AnilWeb
  class NoNetworkError < RuntimeError; end
end

if defined?(MKXPError)
  class << MKXPError
    def ===(other)
      super || other.is_a?(AnilWeb::NoNetworkError)
    end
  end
end

unless defined?(HTTPLite)
  module HTTPLite
    def self.anil_no_network(url)
      AnilWeb.log_once("http:#{url.to_s[0, 120]}", "sin red en la versión web: se ignora #{url.to_s[0, 120]}")
      raise AnilWeb::NoNetworkError, "Sin conexión (versión web)"
    end

    def self.get(url, *_args)
      anil_no_network(url)
    end

    def self.post(url, *_args)
      anil_no_network(url)
    end

    def self.post_body(url, *_args)
      anil_no_network(url)
    end
  end
end

if defined?(HTTPLite) && !HTTPLite.const_defined?(:JSON, false)
  module HTTPLite
    module JSON
      class ParserError < AnilWeb::NoNetworkError; end

      # Lector de JSON5 chico (sin bibliotecas: no define ::JSON ni cambia nada del juego)
      class Reader
        # Trabaja con bytes (los caracteres de JSON son ASCII; los de UTF-8 nunca se confunden con
        # ellos) para que leer por posición sea instantáneo también con acentos.
        def initialize(text)
          @s = text.to_s.b
          @i = @s.start_with?("\xEF\xBB\xBF".b) ? 3 : 0
        end

        def run
          v = value
          skip
          fail_at("sobra texto") if @i < @s.size
          v
        end

        private

        def fail_at(msg)
          raise ParserError, "Failed to parse JSON: #{msg} (posición #{@i})"
        end

        def skip
          loop do
            c = @s[@i]
            if c == " " || c == "\n" || c == "\r" || c == "\t" || c == "\f" || c == "\v"
              @i += 1
            elsif c == "/" && @s[@i + 1] == "/"
              j = @s.index("\n", @i)
              @i = j ? j + 1 : @s.size
            elsif c == "/" && @s[@i + 1] == "*"
              j = @s.index("*/", @i + 2)
              fail_at("comentario sin cerrar") unless j
              @i = j + 2
            else
              break
            end
          end
        end

        def value
          skip
          c = @s[@i]
          case c
          when "{" then object
          when "[" then array
          when "\"", "'" then string
          when nil then fail_at("falta un valor")
          else word
          end
        end

        def object
          @i += 1
          h = {}
          loop do
            skip
            if @s[@i] == "}"
              @i += 1
              return h
            end
            if @s[@i] == ","
              # coma de más («,,»): la opción VSync de Añil la deja al reescribir mkxp.json; se ignora
              @i += 1
              next
            end
            k = (@s[@i] == "\"" || @s[@i] == "'") ? string : ident
            skip
            fail_at("falta ':'") unless @s[@i] == ":"
            @i += 1
            h[k] = value
            skip
            if @s[@i] == ","
              @i += 1
            elsif @s[@i] == "}"
              @i += 1
              return h
            else
              fail_at("falta ',' o '}'")
            end
          end
        end

        def array
          @i += 1
          a = []
          loop do
            skip
            if @s[@i] == "]"
              @i += 1
              return a
            end
            a << value
            skip
            if @s[@i] == ","
              @i += 1
            elsif @s[@i] == "]"
              @i += 1
              return a
            else
              fail_at("falta ',' o ']'")
            end
          end
        end

        ESCAPES = { "b" => "\b", "f" => "\f", "n" => "\n", "r" => "\r", "t" => "\t", "v" => "\v", "0" => "\0" }.freeze

        def string
          q = @s[@i]
          @i += 1
          out = "".b
          loop do
            c = @s[@i]
            fail_at("texto sin cerrar") if c.nil?
            @i += 1
            if c == q
              return out.force_encoding(Encoding::UTF_8)
            elsif c == "\\"
              e = @s[@i]
              @i += 1
              if e == "u"
                cp = @s[@i, 4].to_i(16)
                @i += 4
                if cp.between?(0xD800, 0xDBFF) && @s[@i, 2] == "\\u"
                  lo = @s[@i + 2, 4].to_i(16)
                  if lo.between?(0xDC00, 0xDFFF)
                    cp = 0x10000 + ((cp - 0xD800) << 10) + (lo - 0xDC00)
                    @i += 6
                  end
                end
                out << (cp.between?(0xD800, 0xDFFF) ? 0xFFFD : cp).chr(Encoding::UTF_8).b
              elsif e == "\n"
                nil # línea continuada (JSON5)
              elsif e == "\r"
                @i += 1 if @s[@i] == "\n"
              else
                out << (ESCAPES[e] || e.to_s)
              end
            else
              out << c
            end
          end
        end

        def ident
          m = /\G[A-Za-z_$][\w$]*/n.match(@s, @i)
          fail_at("clave inválida") unless m
          @i = m.end(0)
          m[0].force_encoding(Encoding::UTF_8)
        end

        def word
          m = /\G(?:true|false|null|[+-]?(?:Infinity|NaN)|[+-]?0[xX]\h+|[+-]?(?:\d+\.?\d*|\.\d+)(?:[eE][+-]?\d+)?)/n.match(@s, @i)
          fail_at("valor inválido") unless m
          @i = m.end(0)
          t = m[0]
          case t
          when "true" then true
          when "false" then false
          when "null" then nil
          when /Infinity/ then t.start_with?("-") ? -Float::INFINITY : Float::INFINITY
          when /NaN/ then Float::NAN
          when /0[xX]/ then t.sub(/\A\+/, "").to_i(16)
          when /[.eE]/ then t.to_f
          else t.to_i
          end
        end
      end

      def self.parse(text)
        Reader.new(text).run
      end

      def self.stringify(obj, depth = 0)
        pad = "  " * (depth + 1)
        case obj
        when Hash
          return "{}" if obj.empty?
          "{\n" + obj.map { |k, v| "#{pad}#{k.to_s.inspect}: #{stringify(v, depth + 1)}" }.join(",\n") + "\n#{'  ' * depth}}"
        when Array
          return "[]" if obj.empty?
          "[\n" + obj.map { |v| pad + stringify(v, depth + 1) }.join(",\n") + "\n#{'  ' * depth}]"
        when String, Symbol then obj.to_s.encode("UTF-8").inspect
        when nil then "null"
        when true, false, Numeric then obj.to_s
        else obj.to_s.inspect
        end
      end
    end
  end
end

# ---------------------------------------------------------------------------------------------
# 2. Win32API extra (se suman a las de win32_wrap.rb)
#    win32_wrap busca Win32API_Impl::<Dll>::<Funcion> (primera letra en mayúscula, sin ".dll")
#    y llama a #call(args). Lo que no está imitado devuelve 0 y se anota una vez en el log.
# ---------------------------------------------------------------------------------------------
if defined?(Win32API_Impl)
  module Win32API_Impl
    WINDOW_HANDLE = 42 # el mismo "hwnd" que usa win32_wrap.rb (FindWindowA / GetClientRect)

    module Kernel32
      # GetPrivateProfileString(seccion, clave, defecto, buffer, tamaño, archivo)
      class GetPrivateProfileString
        def call(args)
          section, key, default, buf, size, file = args
          value = AnilWeb.ini_value(section, key, file)
          value = default.to_s if value.nil?
          AnilWeb.log_once("ini:#{section}:#{key}", "GetPrivateProfileString [#{section}] #{key} = #{value.inspect}")
          max = [size.to_i - 1, 0].max
          bytes = value.to_s.b[0, max]
          n = AnilWeb.fill(buf, bytes + "\0")
          [n - 1, 0].max
        end
      end
      GetPrivateProfileStringA = GetPrivateProfileString

      class GetPrivateProfileStringW < GetPrivateProfileString
        def call(args)
          section, key, default, buf, size, file = args
          dec = ->(s) { s.is_a?(String) ? s.dup.force_encoding("UTF-16LE").encode("UTF-8").sub(/\0.*\z/m, "") : s.to_s rescue s.to_s }
          value = AnilWeb.ini_value(dec.(section), dec.(key), dec.(file))
          value = dec.(default) if value.nil?
          wide = (value.to_s[0, [size.to_i - 1, 0].max] + "\0").encode("UTF-16LE").b
          (AnilWeb.fill(buf, wide) / 2) - 1
        end
      end

      class WritePrivateProfileString
        def call(_args)
          1 # se ignora (no se modifica Game.ini)
        end
      end
      WritePrivateProfileStringA = WritePrivateProfileString
      WritePrivateProfileStringW = WritePrivateProfileString

      class GetTickCount
        def call(_args)
          ((AnilWeb.wall - AnilWeb::START_WALL) * 1000).to_i & 0xFFFFFFFF
        end
      end

      class QueryPerformanceFrequency
        def call(args)
          AnilWeb.fill(args[0], [1_000_000].pack("q<"))
          1
        end
      end

      class QueryPerformanceCounter
        def call(args)
          AnilWeb.fill(args[0], [((AnilWeb.wall - AnilWeb::START_WALL) * 1_000_000).to_i].pack("q<"))
          1
        end
      end

      class Sleep
        def call(_args)
          0 # no bloquear el hilo del motor
        end
      end

      class GetUserDefaultLangID
        def call(_args)
          0x2C0A # español (Argentina)
        end
      end
      GetSystemDefaultLangID = GetUserDefaultLangID
      GetUserDefaultUILanguage = GetUserDefaultLangID
      GetSystemDefaultUILanguage = GetUserDefaultLangID
      GetUserDefaultLCID = GetUserDefaultLangID

      class GetCurrentThreadId
        def call(_args)
          1
        end
      end
      GetCurrentProcessId = GetCurrentThreadId

      # MultiByteToWideChar(página, flags, origen, largo, destino, tamaño): UTF-8 → UTF-16
      class MultiByteToWideChar
        def call(args)
          _cp, _flags, src, len, dst, dst_size = args
          s = src.to_s.b
          s = s[0, len] if len.to_i >= 0
          s = s.sub(/\0.*\z/m, "\0") if len.to_i < 0
          s += "\0" if len.to_i < 0 && !s.end_with?("\0")
          wide = s.force_encoding("UTF-8").encode("UTF-16LE", invalid: :replace, undef: :replace).b
          return wide.bytesize / 2 if dst_size.to_i == 0
          AnilWeb.fill(dst, wide[0, dst_size.to_i * 2]) / 2
        end
      end

      # WideCharToMultiByte(página, flags, origen, largo, destino, tamaño, …): UTF-16 → UTF-8
      class WideCharToMultiByte
        def call(args)
          _cp, _flags, src, len, dst, dst_size = args
          w = src.to_s.b
          if len.to_i >= 0
            w = w[0, len.to_i * 2]
          else
            idx = (0...(w.bytesize / 2)).find { |i| w.getbyte(2 * i) == 0 && w.getbyte(2 * i + 1) == 0 }
            w = w[0, (idx ? idx + 1 : w.bytesize / 2) * 2]
          end
          utf8 = w.force_encoding("UTF-16LE").encode("UTF-8", invalid: :replace, undef: :replace).b
          return utf8.bytesize if dst_size.to_i == 0
          AnilWeb.fill(dst, utf8[0, dst_size.to_i])
        end
      end
    end

    module User32
      # GetSystemMetrics: 0/1 = ancho/alto de la pantalla; 16/17 = área de la ventana
      class GetSystemMetrics
        def call(args)
          w, h = AnilWeb.screen_size
          case args[0].to_i
          when 0, 16, 78 then w
          when 1, 17, 79 then h
          else 0
          end
        end
      end

      class MessageBox
        def call(args)
          dec = ->(s) { s.is_a?(String) ? s.dup.force_encoding(self.class.name.end_with?("W") ? "UTF-16LE" : "UTF-8").encode("UTF-8", invalid: :replace, undef: :replace).sub(/\0.*\z/m, "") : s.to_s }
          AnilWeb.log("MessageBox «#{dec.(args[2])}»: #{dec.(args[1])}")
          1 # IDOK
        end
      end
      MessageBoxA = MessageBox
      class MessageBoxW < MessageBox; end

      class GetForegroundWindow
        def call(_args)
          WINDOW_HANDLE
        end
      end
      GetActiveWindow = GetForegroundWindow
      GetFocus = GetForegroundWindow
      GetDesktopWindow = GetForegroundWindow

      class FindWindow
        def call(_args)
          WINDOW_HANDLE
        end
      end
      FindWindowW = FindWindow
      FindWindowEx = FindWindow
      FindWindowExA = FindWindow

      class GetWindowRect
        def call(args)
          w, h = AnilWeb.screen_size
          AnilWeb.fill(args[1], [0, 0, w, h].pack("l4"))
          1
        end
      end

      # Mover/cambiar el tamaño/título de la ventana: no aplica en el navegador
      class Noop1
        def call(_args)
          1
        end
      end
      SetWindowPos = Noop1
      MoveWindow = Noop1
      SetWindowText = Noop1
      SetWindowTextA = Noop1
      SetWindowTextW = Noop1
      ShowWindow = Noop1
      UpdateWindow = Noop1
      SetForegroundWindow = Noop1
      SetCursorPos = Noop1
      ClipCursor = Noop1
      SetWindowLong = Noop1
      SetWindowLongA = Noop1
      GetWindowLong = Noop1
      GetWindowLongA = Noop1

      class GetKeyboardLayout
        def call(_args)
          0x2C0A
        end
      end
    end

    module Advapi32
      # GetUserName(buffer, puntero_al_tamaño)
      class GetUserName
        def call(args)
          name = (System.user_name rescue "Jugador").to_s
          name = "Jugador" if name.empty?
          AnilWeb.fill(args[0], name.b + "\0")
          AnilWeb.fill(args[1], [name.bytesize + 1].pack("L<")) if args[1].is_a?(String)
          1
        end
      end
      GetUserNameA = GetUserName
    end

    module Shell32
      # Abrir una página web / carpeta: se anota en el log
      class ShellExecute
        def call(args)
          AnilWeb.log("ShellExecute ignorado: #{args[2].to_s.sub(/\0.*\z/m, "")[0, 120]}")
          42 # > 32 = "éxito"
        end
      end
      ShellExecuteA = ShellExecute
      ShellExecuteW = ShellExecute
    end
  end
else
  AnilWeb.log("aviso: win32_wrap.rb no está activo (Win32API sin imitar)")
end

# ---------------------------------------------------------------------------------------------
# 3. FPS reales (log cada 10 s; página cada 1 s)
#    Se mide con el reloj real: el del motor no avanza dentro de un cuadro. Por cada Graphics.update:
#    - Ruby: tiempo desde que terminó el update anterior (lo que tarda el juego en armar el cuadro);
#    - motor: tiempo dentro del update (esperando al siguiente cuadro de RetroArch y dibujando);
#    - cuadros: los que el motor dibujó de verdad (Graphics.frame_count; también cuenta transiciones);
#    - sin cuadro: updates que vuelven sin dibujar (entre Graphics.freeze y transition).
# ---------------------------------------------------------------------------------------------
module AnilWeb
  PERF_LOG_EVERY = 10.0 # s reales entre líneas "FPS" del log
  PERF_SHOW_EVERY = 1.0 # s reales entre avisos a la página ("»p", no se guardan en el log)
  LONG_FRAME = 0.1      # s: un cuadro más largo que esto es un tirón
  HAS_FRAME_COUNT = Graphics.respond_to?(:frame_count)
  @pf = nil
  @up_calls = 0 # llamadas a System.uptime (las cuenta la sección 8)

  @gu = 0 # cantidad de Graphics.update (el perfil del mapa descarta lo que abarca más de un cuadro)

  def self.gu
    @gu
  end

  def self.perf_reset(t, fc)
    fr = (Graphics.frame_rate rescue 60).to_f
    @pf = { t0: t, frames: 0, calls: 0, ruby: 0.0, ruby_max: 0.0, eng: 0.0, long: 0, nodraw: 0, double: 0,
            double_gap: 1.5 / (fr > 0 ? fr : 60), up0: @up_calls, st0: t, sframes: 0, last: nil, fc_last: fc }
  end

  # t1/t2: reloj real antes y después del update; fc1/fc2: Graphics.frame_count antes y después
  def self.perf_frame(t1, t2, fc1, fc2)
    @gu += 1
    pf = @pf
    return perf_reset(t2, fc2) unless pf
    # Cuadros dibujados: dentro del update (0 o 1) + entre updates (transiciones, Graphics.wait). Si el
    # juego cambia Graphics.frame_count (Essentials lo hace al cargar la partida) el salto no cuenta.
    drawn = (fc2 - fc1).clamp(0, 2)
    between = fc1 - pf[:fc_last]
    drawn += between if between > 0 && between <= (t1 - (pf[:last] || t1)) * 130 + 1
    pf[:fc_last] = fc2
    pf[:frames] += drawn
    pf[:sframes] += drawn
    if (last = pf[:last])
      ruby = t1 - last
      pf[:ruby] += ruby
      pf[:ruby_max] = ruby if ruby > pf[:ruby_max]
      gap = t2 - last
      pf[:long] += 1 if gap > LONG_FRAME
      pf[:double] += 1 if gap > pf[:double_gap] # (tardó 2 refrescos de pantalla o más)
    end
    pf[:eng] += t2 - t1
    pf[:calls] += 1
    pf[:nodraw] += 1 if fc1 == fc2
    pf[:last] = t2
    if t2 - pf[:st0] >= PERF_SHOW_EVERY
      fps = pf[:sframes] / (t2 - pf[:st0])
      $stdout.puts(format("[anil-web] »p %.1f %d", fps, (Graphics.frame_rate rescue 0)))
      $stdout.flush rescue nil
      pf[:st0] = t2
      pf[:sframes] = 0
    end
    dt = t2 - pf[:t0]
    return if dt < PERF_LOG_EVERY
    n = [pf[:calls], 1].max
    log(format("FPS %.1f (objetivo %d) · Ruby %.1f ms por cuadro (máx %.0f) · motor %.1f ms · cuadros dobles %d%% · " \
               "tirones (>%d ms) %d · System.uptime %d por cuadro%s",
               pf[:frames] / dt, (Graphics.frame_rate rescue 0), pf[:ruby] * 1000 / n, pf[:ruby_max] * 1000,
               pf[:eng] * 1000 / n, (100.0 * pf[:double] / n).round, (LONG_FRAME * 1000).round, pf[:long],
               (@up_calls - pf[:up0]) / n, pf[:nodraw] > 0 ? " · updates sin cuadro #{pf[:nodraw]}" : ""))
    map_profile_flush if respond_to?(:map_profile_flush)
    last = pf[:last]
    perf_reset(t2, fc2)
    @pf[:last] = last
  rescue StandardError
    nil
  end
end

module Graphics
  class << self
    alias_method(:anil_web_update, :update) unless method_defined?(:anil_web_update)

    def update(*args)
      unless @anil_first
        @anil_first = true
        AnilWeb.first_frame
      end
      t1 = AnilWeb.wall
      fc1 = AnilWeb::HAS_FRAME_COUNT ? frame_count : 0
      r = anil_web_update(*args)
      AnilWeb.uptime_stale!
      t2 = AnilWeb.wall
      fc2 = AnilWeb::HAS_FRAME_COUNT ? frame_count : 1
      AnilWeb.perf_frame(t1, t2, fc1, fc2)
      AnilWeb.lf_end(t1, t2, fc1, fc2)
      AnilWeb.adjust_game_tick
      r
    end
  end
end

# ---------------------------------------------------------------------------------------------
# 4. Bibliotecas nativas que faltan en el Ruby web (versiones falsas, sin red)
#    Ruby de mkxp-z para WebAssembly no incluye socket, openssl, io/wait, io/console, fiddle…
#    `require` de las que tienen versión falsa la carga; si falta otra, se anota en el log.
# ---------------------------------------------------------------------------------------------
module AnilWeb
  NO_NET = "Sin conexión (versión web: el navegador no permite conexiones directas)"
  STUBS = %w[socket io/wait io/nonblock io/console].freeze
  @stubs_loaded = {}

  def self.net_error
    defined?(Errno::ECONNREFUSED) ? Errno::ECONNREFUSED.new(NO_NET) : RuntimeError.new(NO_NET)
  end

  def self.stub_name(name)
    n = name.to_s.sub(/\.(so|rb|bundle)\z/, "")
    STUBS.include?(n) ? n : nil
  end

  # Carga la versión falsa (una sola vez). Devuelve true la primera vez, como `require`.
  def self.load_stub(name)
    return false if @stubs_loaded[name]
    @stubs_loaded[name] = true
    case name
    when "socket"
      eval(SOCKET_STUB, TOPLEVEL_BINDING, "anil-web socket falso")
      log("require \"socket\": versión falsa sin red (el modo online no funciona en la web)")
    when "io/wait", "io/nonblock"
      IO.class_eval do
        def ready?; false; end unless method_defined?(:ready?)
        def nread; 0; end unless method_defined?(:nread)
        def nonblock?; false; end unless method_defined?(:nonblock?)
        def nonblock=(v); v; end unless method_defined?(:nonblock=)
        def nonblock(*); block_given? ? yield(self) : self; end unless method_defined?(:nonblock)
      end
      log_once("stub:#{name}", "require \"#{name}\": versión falsa")
    when "io/console"
      IO.class_eval do
        def winsize; [24, 80]; end unless method_defined?(:winsize)
        def raw(*); yield self; end unless method_defined?(:raw)
        def noecho(*); yield self; end unless method_defined?(:noecho)
        def getch(*); nil; end unless method_defined?(:getch)
      end
      IO.define_singleton_method(:console) { |*| nil } unless IO.respond_to?(:console)
      log_once("stub:#{name}", "require \"#{name}\": versión falsa")
    end
    true
  end

  SOCKET_STUB = <<~'RUBY'
    class SocketError < StandardError; end unless defined?(SocketError)
    class BasicSocket < IO
      def self.do_not_reverse_lookup; true; end
      def self.do_not_reverse_lookup=(v); v; end
      def initialize(*)
        AnilWeb.log_once("sock:connect", "conexión a internet pedida por el juego: no disponible en la web")
        raise AnilWeb.net_error
      end
    end
    class IPSocket < BasicSocket
      def self.getaddress(*); raise SocketError, AnilWeb::NO_NET; end
    end
    class TCPSocket < IPSocket
      def self.gethostbyname(*); raise SocketError, AnilWeb::NO_NET; end
    end
    class TCPServer < TCPSocket; end
    class UDPSocket < IPSocket; end
    class UNIXSocket < BasicSocket; end
    class UNIXServer < UNIXSocket; end
    class Socket < BasicSocket
      module Constants
        AF_UNSPEC = 0; AF_INET = 2; AF_INET6 = 10; PF_UNSPEC = 0; PF_INET = 2; PF_INET6 = 10
        SOCK_STREAM = 1; SOCK_DGRAM = 2; IPPROTO_IP = 0; IPPROTO_TCP = 6; IPPROTO_UDP = 17
        SOL_SOCKET = 1; SO_REUSEADDR = 2; SO_KEEPALIVE = 9; SO_LINGER = 13; SO_SNDBUF = 7; SO_RCVBUF = 8
        TCP_NODELAY = 1; MSG_PEEK = 2; MSG_DONTWAIT = 64; INADDR_ANY = 0; AI_PASSIVE = 1
        SHUT_RD = 0; SHUT_WR = 1; SHUT_RDWR = 2
      end
      include Constants
      def self.const_missing(name)
        AnilWeb.log_once("sock:#{name}", "socket falso: Socket::#{name} no existe, se usa 0")
        0
      end
      def self.gethostname; "iphone"; end
      def self.ip_address_list; []; end
      def self.getifaddrs; []; end
      def self.getaddrinfo(*); raise SocketError, AnilWeb::NO_NET; end
      def self.tcp(*); raise AnilWeb.net_error; end
      def self.udp_server_sockets(*); raise AnilWeb.net_error; end
      def self.tcp_server_sockets(*); raise AnilWeb.net_error; end
    end
    class Addrinfo
      def self.tcp(*); raise SocketError, AnilWeb::NO_NET; end
      def self.udp(*); raise SocketError, AnilWeb::NO_NET; end
      def self.getaddrinfo(*); raise SocketError, AnilWeb::NO_NET; end
      def self.foreach(*); raise SocketError, AnilWeb::NO_NET; end
    end
  RUBY
end

module Kernel
  alias_method(:anil_web_require, :require) unless method_defined?(:anil_web_require) || private_method_defined?(:anil_web_require)

  def require(name)
    stub = AnilWeb.stub_name(name)
    return AnilWeb.load_stub(stub) if stub
    begin
      anil_web_require(name)
    rescue LoadError => e
      AnilWeb.log_once("req:#{name}", "falta la biblioteca \"#{name}\" en el Ruby web (#{e.message})")
      raise
    end
  end
  private :require
end

# ---------------------------------------------------------------------------------------------
# 5. Kernel.exit! → cierre normal
#    En el motor web, exit! termina Ruby de golpe y el motor se cae sin escribir nada (pantalla
#    negra). Essentials lo usa después de mostrar un error de plugin. Con `exit` el juego se cierra
#    "bien": el motor escribe "Game exited" y la página avisa.
# ---------------------------------------------------------------------------------------------
module Kernel
  def self.exit!(status = false)
    AnilWeb.log("el juego llamó a Kernel.exit!(#{status.inspect}): se cierra el juego")
    exit(status)
  end

  def exit!(status = false)
    Kernel.exit!(status)
  end
  private :exit!
end

# ---------------------------------------------------------------------------------------------
# 5b. Kernel#caller con argumentos
#    El motor web reemplaza `caller` por una versión que NO acepta argumentos (la de escritorio sí
#    los acepta). Plugins como Cable Club hacen `caller(1, 1)` y fallarían con ArgumentError.
#    Sin argumentos devuelve lo mismo que la versión del motor; con argumentos, lo que da Ruby.
# ---------------------------------------------------------------------------------------------
if Kernel.respond_to?(:_mkxp_kernel_caller_alias, true) &&
   (Kernel.instance_method(:caller).arity == 0 rescue false)
  module Kernel
    # Cuadros: juego → caller (abajo) → anil_web_caller → caller original de Ruby.
    # Desde acá, el caller(1) que pidió el juego es el original con 2 cuadros más.
    def self.anil_web_caller(args)
      if args.empty?
        t = _mkxp_kernel_caller_alias(3)
        return t unless t.is_a?(Array) && !t.empty?
        t.pop # (como el motor: quita el "eval" del fondo)
        t[-1] = t[-1].sub(":in `<main>'", "") unless t.empty?
        return t
      end
      a = args[0]
      if a.is_a?(Range)
        b = (a.begin || 0) + 2
        e = a.end
        e += 2 if e && e >= 0
        _mkxp_kernel_caller_alias(a.exclude_end? ? (b...e) : (b..e))
      else
        _mkxp_kernel_caller_alias(a.to_i + 2, *args[1, 1])
      end
    end

    def self.caller(*args)
      Kernel.anil_web_caller(args)
    end

    def caller(*args)
      Kernel.anil_web_caller(args)
    end
    private :caller
  end
end

# ---------------------------------------------------------------------------------------------
# 6. Revisión de los scripts y plugins del juego (solo lee; no cambia nada)
# ---------------------------------------------------------------------------------------------
module AnilWeb
  NATIVE_MISSING = %w[socket openssl io/wait io/console io/nonblock fiddle win32ole pty readline
                      dbm gdbm syslog].freeze

  # Texto de los scripts → UTF-8 válido (para poder juntarlo en el log)
  def self.utf8(s)
    s = s.to_s.dup.force_encoding("UTF-8")
    s.valid_encoding? ? s : s.scrub("?")
  end

  # Cosas que en la web pueden comportarse distinto (se anotan en qué scripts aparecen)
  USE_PATTERNS = {
    "Win32API (cualquiera)" => /\bWin32API\.new\b/,
    "Thread.new" => /\bThread\.new\b/,
    "sleep" => /^[^#\n]*\bsleep[ (]\s*[\d.]/,
    "Fiddle/DL" => /\b(?:Fiddle|DL)::/,
    "System.launch / system()" => /\bSystem\.launch\b|^[^#\n]*\bsystem\(/,
    "Process.clock_gettime" => /\bProcess\.clock_gettime\b/,
  }.freeze

  # Lo que Ruby 3.2 quitó (la sección 11 lo vuelve a poner)
  OLD_RUBY_PATTERNS = {
    "File/Dir.exists?" => /\b(?:File|Dir|FileTest)\.exists\?/,
    "taint/trust" => /\.(?:un)?(?:taint|trust)\b|\.(?:tainted|untrusted)\?/,
    "Fixnum/Bignum" => /\b(?:Fixnum|Bignum)\b/,
    "Random::DEFAULT" => /\bRandom::DEFAULT\b/,
  }.freeze

  def self.kappa(s)
    s = s.to_s
    s.empty? ? s : s[0].upcase + s[1..-1]
  end

  def self.win32_imitated?(dll, func)
    return false unless defined?(Win32API_Impl)
    d = kappa(dll.to_s.chomp(".dll"))
    f = kappa(func)
    Win32API_Impl.const_defined?(d, false) && Win32API_Impl.const_get(d).const_defined?(f, false)
  rescue NameError
    false
  end

  def self.where(list)
    list = list.uniq
    list.size > 2 ? "#{list[0, 2].join(', ')} y #{list.size - 2} más" : list.join(", ")
  end

  # Texto de las secciones que tocan el dibujo de tiles (para la sección 13), por el nombre con que
  # se ejecutan
  @tilemap_code = {}

  def self.note_tilemap_section(label, code)
    @tilemap_code[label] = code
  end

  def self.scan_game_scripts
    t = wall
    sections = []
    main = (load_data("Data/Scripts.rxdata") rescue nil)
    if main.is_a?(Array)
      # 3.º elemento: el nombre con que mkxp-z ejecuta la sección ("077:TilemapRenderer")
      main.each_with_index do |s, idx|
        next unless s.is_a?(Array) && s[2].is_a?(String)
        sections << [s[1].to_s, s[2], format("%03d:", idx).b + s[1].to_s.b]
      end
    end
    nmain = sections.size
    plugins = (load_data("Data/PluginScripts.rxdata") rescue nil)
    names = []
    if plugins.is_a?(Array)
      plugins.each do |pl|
        next unless pl.is_a?(Array) && pl[2].is_a?(Array)
        names << utf8(pl[0])
        pl[2].each do |scr|
          next unless scr.is_a?(Array) && scr[1].is_a?(String)
          label = "[#{pl[0]}] #{scr[0].to_s.tr('\\', '/').split('/')[-1]}"
          sections << [label, scr[1], label.b, true]
        end
      end
    end
    reqs = {}
    apis = {}
    uses = Hash.new { |h, k| h[k] = [] }
    old = Hash.new { |h, k| h[k] = [] }
    bytes = 0
    sections.each do |label, z, path, plugin|
      code = (Zlib::Inflate.inflate(z) rescue nil)
      next unless code
      code = code.b
      bytes += code.bytesize
      if code.include?("TilemapRenderer")
        # (el PluginManager de Essentials cambia las tabulaciones por dos espacios antes de ejecutar)
        note_tilemap_section(path, plugin ? code.gsub("\t", "  ") : code)
      end
      label = utf8(label)
      code.scan(/^[ \t]*require[ \t(]+["']([^"'\n]+)["']/) { |m| (reqs[utf8(m[0])] ||= []) << label }
      code.scan(/Win32API\.new\(\s*["']([^"'\n]+)["']\s*,\s*["']([^"'\n]+)["']/) { |m| (apis[[utf8(m[0]), utf8(m[1])]] ||= []) << label }
      USE_PATTERNS.each { |name, re| uses[name] << label if code =~ re }
      OLD_RUBY_PATTERNS.each { |name, re| old[name] << label if code =~ re }
    end
    log(format("scripts del juego: %d secciones + %d plugins (%d archivos), %.1f MB de código, revisados en %.1f s",
               nmain, names.size, sections.size - nmain, bytes / 1048576.0, wall - t))
    log("plugins: #{names.join(', ')}") unless names.empty?
    unless reqs.empty?
      list = reqs.map do |name, where_|
        n = name.sub(/\.(so|rb)\z/, "")
        tag = if STUBS.include?(n) then " (falsa)"
              elsif NATIVE_MISSING.include?(n) then " (FALTA en la web)"
              else ""
              end
        "#{name}#{tag} ← #{where(where_)}"
      end
      log("require en los scripts: #{list.join(' · ')}")
    end
    unless uses.empty?
      log("usos a revisar: " + uses.map { |name, w| "#{name} ← #{where(w)}" }.join(" · "))
    end
    unless old.empty?
      log("Ruby 3.1 en los scripts (en la web se imita): " + old.map { |name, w| "#{name} ← #{where(w)}" }.join(" · "))
    end
    missing = apis.reject { |(dll, func), _| win32_imitated?(dll, func) }
    log("Win32API usadas: #{apis.size}, sin imitar: #{missing.size}")
    unless missing.empty?
      log("Win32API sin imitar: " + missing.map { |(dll, func), w| "#{dll}/#{func} ← #{where(w)}" }.join(" · "))
    end
  rescue StandardError, ScriptError => e
    log("no se pudieron revisar los scripts: #{e.class}: #{e.message}")
  end
end

# ---------------------------------------------------------------------------------------------
# 9. Marshal.load de un archivo: leerlo entero de una vez
#    En el motor web cada lectura de un archivo del juego vuelve a posicionarse (eso descarta el
#    búfer) y termina en una operación del disco del sitio (OPFS), que en el iPhone es lenta.
#    Marshal.load (y load_data, que lo usa) lee de a ~1 KB: un archivo de datos de varios MB son
#    decenas de miles de operaciones (en Añil, PkmnAnimations.rxdata tardaba 41 s).
#    Arreglo: si le pasan un archivo abierto, se lee de una vez lo que falta, se carga desde
#    memoria (StringIO) y el archivo queda en la misma posición que habría dejado Marshal (sirve
#    para los juegos que guardan varios objetos seguidos en un archivo).
#    (Está antes de la revisión de scripts para que también la acelere.)
# ---------------------------------------------------------------------------------------------
module AnilWeb
  def self.stringio?
    return @stringio unless @stringio.nil?
    @stringio = begin
      require "stringio" unless defined?(StringIO)
      true
    rescue LoadError, StandardError => e
      log("sin StringIO (#{e.class}): Marshal.load lee como siempre")
      false
    end
  end
end

class << Marshal
  alias_method(:anil_web_load, :load) unless method_defined?(:anil_web_load)

  def load(src, *rest, **kw)
    return anil_web_load(src, *rest, **kw) unless src.is_a?(File) && AnilWeb.stringio?
    begin
      pos = src.pos
      data = src.read
    rescue StandardError
      return anil_web_load(src, *rest, **kw)
    end
    io = StringIO.new(data)
    begin
      anil_web_load(io, *rest, **kw)
    ensure
      (src.pos = pos + io.pos) rescue nil
    end
  end

  alias_method(:restore, :load)
end

AnilWeb.scan_game_scripts

# ---------------------------------------------------------------------------------------------
# 7. Seguimiento de la carga (para encontrar dónde se traba un juego sin poder depurarlo)
#    Mientras el juego carga (antes del primer cuadro):
#    - cada script y archivo de plugin que empieza a correr se avisa a la página con una línea
#      "[anil-web] »s …" (la página no la guarda en el log; muestra la última y la anota si se traba);
#    - cada load_data / File.open / Dir.glob se avisa con "[anil-web] »f …";
#    - los scripts que tardan más de 2 s y las primeras excepciones se anotan en el log;
#    - cada 5 s (si el juego sigue haciendo algo) se anota un resumen de actividad.
#    Después del primer cuadro solo quedan los contadores y las excepciones (sin líneas por script).
# ---------------------------------------------------------------------------------------------
module AnilWeb
  MAX_RAISE_LOG = 25
  @loading = true
  @pr = { script: "(precarga)", t_script: wall, scripts: 0, load_data: 0, last_data: nil, bitmaps: 0,
          last_bitmap: nil, files: 0, last_file: nil, raises: 0, last_raise: nil }
  @beat_t = wall
  @in_hook = false

  class << self
    attr_reader :loading
  end

  def self.quiet(kind, text)
    $stdout.puts("[anil-web] »#{kind} #{text}")
  rescue StandardError
    nil
  end

  def self.short(x, n = 90)
    t = utf8(x)
    t.size > n ? t[0, n] + "…" : t
  end

  def self.beat
    t = wall
    return if t - @beat_t < 5
    @beat_t = t
    pr = @pr
    parts = ["script «#{pr[:script]}» (#{pr[:scripts]} hasta ahora)"]
    parts << "load_data #{pr[:load_data]} (último #{pr[:last_data]})" if pr[:load_data] > 0
    parts << "imágenes #{pr[:bitmaps]} (última #{short(pr[:last_bitmap])})" if pr[:bitmaps] > 0
    parts << "archivos #{pr[:files]} (último #{short(pr[:last_file])})" if pr[:files] > 0
    parts << "excepciones #{pr[:raises]} (última #{pr[:last_raise]})" if pr[:raises] > 0
    log(format("actividad a los %.0f s: ", t - START_WALL) + parts.join(" · "))
  end

  # Lo que pasó desde el último Graphics.update (para explicar los tirones: sección 15)
  # clave => [veces, segundos, último detalle]
  @lf = {}
  def self.lf_add(key, dt, detail = nil)
    e = (@lf[key] ||= [0, 0.0, nil])
    e[0] += 1
    e[1] += dt
    e[2] = detail if detail
  end

  # Llamado desde los ganchos: cuenta y, si cargando, avisa a la página.
  def self.track(kind, what)
    return if @in_hook
    @in_hook = true
    begin
      case kind
      when :data
        @pr[:load_data] += 1
        @pr[:last_data] = short(what)
        quiet("f", "load_data #{@pr[:last_data]}") if @loading
      when :bitmap
        @pr[:bitmaps] += 1
        @pr[:last_bitmap] = what
        return unless (@pr[:bitmaps] & 15).zero? # (frecuente: el reloj se mira cada 16)
      when :file
        @pr[:files] += 1
        @pr[:last_file] = what
        return unless (@pr[:files] & 63).zero? # (muy frecuente: el reloj se mira cada 64)
      when :open
        @pr[:files] += 1
        @pr[:last_file] = short(what)
        quiet("f", "open #{@pr[:last_file]}") if @loading
      end
      beat
    ensure
      @in_hook = false
    end
  end

  def self.on_compiled(path)
    t = wall
    if t - @pr[:t_script] > 2
      log(format("«%s» tardó %.1f s", @pr[:script], t - @pr[:t_script]))
    end
    @pr[:script] = short(path, 120)
    @pr[:t_script] = t
    @pr[:scripts] += 1
    quiet("s", @pr[:script]) if @loading
    beat
  end

  def self.on_raise(e, path, line)
    return if @in_hook
    if @pr[:raises] >= MAX_RAISE_LOG
      # ya no se anotan: solo se cuentan (rápido; hay juegos que lanzan excepciones en cada cuadro)
      @pr[:raises] += 1
      @pr[:last_raise] = e.class
      return
    end
    @in_hook = true
    begin
      @pr[:raises] += 1
      msg = e.is_a?(NameError) ? e.name.to_s : e.message.to_s
      desc = "#{e.class}: #{short(msg, 100)} (#{short(path, 60)}:#{line})"
      @pr[:last_raise] = desc
      log("excepción ##{@pr[:raises]}: #{desc}")
      log("(no se anotan más excepciones; se siguen contando)") if @pr[:raises] == MAX_RAISE_LOG
      beat
    rescue StandardError
      nil
    ensure
      @in_hook = false
    end
  end

  # Dónde se llamó al método enganchado (archivo:línea del juego). Nunca lanza excepciones:
  # un gancho de diagnóstico no puede romper el juego.
  # skip: nombres de métodos que no cuentan (p. ej. los que envuelven a System.uptime, como el turbo)
  def self.called_from(depth = 2, skip = nil)
    locs = caller_locations(depth, skip ? 8 : 1) || []
    loc = skip ? locs.find { |l| !skip.include?(l.base_label.to_s) } : locs.first
    loc ? "#{loc.path}:#{loc.lineno}" : "?"
  rescue StandardError
    "?"
  end

  # depth (para caller_locations desde called_from): 3 = el código del juego que llamó al gancho
  def self.note_call(what, depth = 3, skip = nil)
    return if @in_hook
    @in_hook = true
    begin
      where = called_from(depth, skip)
      log_once("call:#{what}:#{where}", "#{what} desde #{short(where)}")
    rescue StandardError
      nil
    ensure
      @in_hook = false
    end
  end

  def self.first_frame
    t = wall
    @loading = false
    @tp_compiled.disable if @tp_compiled
    log(format("primer cuadro (%.1f s desde la precarga; %d scripts, %d load_data, %d imágenes, %d excepciones)",
               t - START_WALL, @pr[:scripts], @pr[:load_data], @pr[:bitmaps], @pr[:raises]))
  end

  def self.start_tracking
    @tp_compiled = TracePoint.new(:script_compiled) do |tp|
      path = (tp.instruction_sequence.path rescue nil).to_s
      on_compiled(path) if path =~ /\A\d{3}:|\A\[/
    end
    @tp_compiled.enable
    @tp_raise = TracePoint.new(:raise) do |tp|
      on_raise(tp.raised_exception, tp.path, tp.lineno)
    end
    @tp_raise.enable
  rescue StandardError => e
    log("no se pudo activar el seguimiento: #{e.class}: #{e.message}")
  end
end

module Kernel
  if method_defined?(:load_data) || private_method_defined?(:load_data)
    alias_method(:anil_web_load_data, :load_data) unless private_method_defined?(:anil_web_load_data)
    def load_data(*args)
      AnilWeb.track(:data, args[0])
      t = AnilWeb.wall
      r = anil_web_load_data(*args)
      dt = AnilWeb.wall - t
      AnilWeb.lf_add(:datos, dt, args[0])
      AnilWeb.log(format("load_data %s tardó %.1f s", AnilWeb.short(args[0]), dt)) if dt > 1
      r
    end
    private :load_data
  end
end

class << File
  alias_method(:anil_web_open, :open) unless method_defined?(:anil_web_open)
  def open(*args, **kw, &block)
    AnilWeb.track(:open, args[0]) if args[0].is_a?(String)
    anil_web_open(*args, **kw, &block)
  end
  alias_method(:anil_web_exist, :exist?) unless method_defined?(:anil_web_exist)
  def exist?(f)
    AnilWeb.track(:file, f)
    anil_web_exist(f)
  end
end

class << FileTest
  alias_method(:anil_web_exist, :exist?) unless method_defined?(:anil_web_exist)
  def exist?(f)
    AnilWeb.track(:file, f)
    anil_web_exist(f)
  end
end

class << Dir
  alias_method(:anil_web_glob, :glob) unless method_defined?(:anil_web_glob)
  def glob(*args, **kw, &block)
    AnilWeb.track(:open, "Dir.glob #{args[0].inspect}")
    anil_web_glob(*args, **kw, &block)
  end
  alias_method(:anil_web_aref, :[]) unless method_defined?(:anil_web_aref)
  def [](*args, **kw)
    AnilWeb.track(:open, "Dir[] #{args[0].inspect}")
    anil_web_aref(*args, **kw)
  end
end

if defined?(Bitmap)
  class Bitmap
    alias_method(:anil_web_initialize, :initialize) unless private_method_defined?(:anil_web_initialize)
    def initialize(*args)
      return anil_web_initialize(*args) unless args[0].is_a?(String)
      AnilWeb.track(:bitmap, args[0])
      t = AnilWeb.wall
      begin
        anil_web_initialize(*args)
      ensure
        AnilWeb.lf_add(:imagenes, AnilWeb.wall - t, args[0])
      end
    end
  end
end

if defined?(Win32API) && Win32API.method_defined?(:call)
  class Win32API
    alias_method(:anil_web_call, :call) unless method_defined?(:anil_web_call)
    def call(*args)
      AnilWeb.log_once("w32:#{@dll}/#{@func}", "Win32API usada por el juego: #{@dll}/#{@func}")
      anil_web_call(*args)
    end
  end
end

# (OJO: mkxp-z reemplaza Kernel#caller por una versión SIN argumentos; caller(1, 1) da
#  ArgumentError. Por eso se usa AnilWeb.called_from, que usa caller_locations y nunca falla.)
module Kernel
  alias_method(:anil_web_sleep, :sleep) unless private_method_defined?(:anil_web_sleep)
  def sleep(*args)
    AnilWeb.note_call("sleep(#{args.join(', ')})")
    anil_web_sleep(*args)
  end
  private :sleep
end

class << Thread
  alias_method(:anil_web_new, :new) unless method_defined?(:anil_web_new)
  def new(*args, &block)
    AnilWeb.note_call("Thread.new")
    anil_web_new(*args, &block)
  end
end

AnilWeb.start_tracking

# ---------------------------------------------------------------------------------------------
# 8. System.uptime que no se congela dentro de un cuadro largo
#    En el motor web, System.uptime (y el reloj monotónico) es el tiempo de los cuadros de
#    RetroArch: solo avanza cuando el juego llama a Graphics.update. Essentials tiene esperas
#    activas sin Graphics.update, p. ej. al mostrar un error (pbPrintException y el error de
#    plugins esperan 0,5 s con `until System.uptime - t >= 0.5; Input.update; …`): en la web esa
#    espera no termina nunca y el juego queda colgado sin avisar.
#    Arreglo: mientras el reloj del motor no cambia, si dentro del mismo cuadro ya pasaron más de
#    0,1 s reales, System.uptime suma el tiempo real que pasó. En los cuadros normales (que duran
#    mucho menos) devuelve exactamente lo mismo que el motor. Nunca va hacia atrás.
#    Además, el reloj del motor se pide una sola vez por cuadro: solo cambia al dibujar un cuadro
#    (Graphics.update, transition, wait, fadeout, fadein, play_movie), y Essentials lo pide cientos
#    de veces por cuadro (cada evento del mapa), cada una con una llamada cara al motor.
# ---------------------------------------------------------------------------------------------
module AnilWeb
  UPTIME_GRACE = 0.1 # s reales dentro de un mismo cuadro antes de empezar a avanzar
  UPTIME_WRAPPERS = %w[uptime real_uptime unscaled_uptime].freeze # (el turbo de Añil envuelve System.uptime)
  @up_o = nil      # último valor del reloj del motor
  @up_w0 = 0.0     # hora real en que se vio ese valor por primera vez
  @up_off = 0.0    # ajuste acumulado (para no ir nunca hacia atrás)
  @up_last = 0.0   # último valor devuelto
  @up_noted = false
  @up_n = 0
  @up_extra = 0.0

  @up_fresh = false # ¿@up_eng es el reloj del motor de este cuadro?
  @up_eng = 0.0

  def self.uptime_stale!
    @up_fresh = false
  end

  def self.uptime_cached(sys)
    unless @up_fresh
      @up_eng = sys.anil_web_uptime
      @up_fresh = true
    end
    uptime(@up_eng)
  end

  def self.uptime(o)
    @up_calls += 1
    if o != @up_o
      @up_o = o
      @up_n = 0
      @up_w0 = wall # (una vez por cuadro)
      @up_extra = 0.0
      @up_noted = false
      v = o + @up_off
      if v < @up_last
        @up_off += @up_last - v
        v = @up_last
      end
    else
      # Essentials lo llama cientos de veces por cuadro: el reloj real se mira cada 64 llamadas
      @up_n += 1
      if (@up_n & 63).zero?
        extra = wall - @up_w0 - UPTIME_GRACE
        if extra > @up_extra
          @up_extra = extra
          unless @up_noted || @in_hook
            @up_noted = true
            note_call("cuadro largo: el reloj del motor no avanzó en más de #{UPTIME_GRACE} s; System.uptime usa el real", 4, UPTIME_WRAPPERS)
          end
        end
      end
      v = o + @up_off + @up_extra
      v = @up_last if v < @up_last
    end
    @up_last = v
  rescue StandardError
    o
  end
end

if defined?(System) && System.respond_to?(:uptime)
  module System
    class << self
      alias_method(:anil_web_uptime, :uptime) unless method_defined?(:anil_web_uptime)
      def uptime
        AnilWeb.uptime_cached(self)
      end
    end
  end
end

# Lo que dibuja cuadros (además de Graphics.update): después, el reloj del motor es otro
module Graphics
  class << self
    %i[transition wait fadeout fadein play_movie].each do |m|
      orig = :"anil_web_up_#{m}"
      next unless method_defined?(m) && !method_defined?(orig)
      alias_method(orig, m)
      define_method(m) do |*args, &blk|
        AnilWeb.uptime_stale!
        begin
          __send__(orig, *args, &blk)
        ensure
          AnilWeb.uptime_stale!
        end
      end
    end
  end
end

# ---------------------------------------------------------------------------------------------
# 10. Ajustes para la versión web
#    a) Cuadros por segundo como en escritorio. En escritorio, con "syncToRefreshrate": true en
#       mkxp.json (lo trae Essentials v21 y Añil), el juego corre a la frecuencia de la pantalla
#       (60) y con "fixedFramerate" a ese número. El motor web ignora esas dos opciones y usa el
#       valor de RGSS1 (40 cuadros por segundo). Acá se lee mkxp.json y se fija ese valor; si un
#       script cambia Graphics.frame_rate se ignora (en escritorio tampoco cambia la velocidad).
#    b) Graphics.scale= y Graphics.resize_window sin efecto: en la web cambian el tamaño de la imagen
#       que sale del motor y la imagen se achica o se corta. La página ya ajusta la imagen a la pantalla.
#    c) Essentials (cuando ya cargaron los scripts del juego):
#       - las opciones «Tamaño Pantalla», «VSync» y «Entrada de Texto» se quitan del menú: en la web no
#         funcionan (VSync reescribe mkxp.json y pide reiniciar el juego);
#       - escribir texto usa siempre la grilla de letras (flechas + A): el teclado del iPhone todavía no
#         llega al juego, y con «Teclado» no se podía poner nombre al personaje ni buscar en la PC.
# ---------------------------------------------------------------------------------------------
module AnilWeb
  WEB_HIDDEN_OPTIONS = %i[screen_size vsync text_input_style].freeze

  # mkxp.json del juego (JSON5, con comentarios). Si no se entiende, se buscan las dos claves a mano.
  def self.game_config
    text = (File.open("mkxp.json", "rb") { |f| f.read } rescue nil)
    return nil unless text
    text = text.force_encoding("UTF-8")
    cfg = (HTTPLite::JSON.parse(text) rescue nil)
    return cfg if cfg.is_a?(Hash)
    plain = text.gsub(%r{^\s*//[^\n]*}, "")
    cfg = {}
    cfg["syncToRefreshrate"] = ($1 == "true") if plain =~ /"syncToRefreshrate"\s*:\s*(true|false)/
    cfg["fixedFramerate"] = $1.to_i if plain =~ /"fixedFramerate"\s*:\s*(-?\d+)/
    cfg
  rescue StandardError
    nil
  end

  def self.desktop_frame_rate
    cfg = game_config
    return nil unless cfg.is_a?(Hash)
    return [60, "syncToRefreshrate"] if cfg["syncToRefreshrate"] == true
    return [cfg["fixedFramerate"].to_i, "fixedFramerate"] if cfg["fixedFramerate"].to_i > 0
    nil
  end

  FRAME_RATE, FRAME_RATE_WHY = (desktop_frame_rate rescue nil)
  ENGINE_FRAME_RATE = (Graphics.frame_rate rescue 40)

  # Ajustes propios de la web, en la carpeta de partidas (anil-web-ajustes.txt, líneas "clave=valor").
  # Multi Save y Essentials solo miran los .rxdata, así que no lo confunden con una partida.
  SETTINGS_FILE = "anil-web-ajustes.txt"

  def self.settings_path
    dir = (System.data_directory rescue nil)
    return nil unless dir.is_a?(String) && !dir.empty?
    File.join(dir, SETTINGS_FILE)
  end

  def self.read_settings
    path = settings_path
    text = path && File.file?(path) ? (File.open(path, "rb") { |f| f.read } rescue nil) : nil
    h = {}
    text.to_s.each_line { |l| h[$1] = $2.strip if l.chomp =~ /\A\s*([a-z_]+)\s*=\s*(.*)\z/ }
    h
  end

  def self.write_settings(h)
    path = settings_path or return
    File.open(path, "wb") { |f| h.each { |k, v| f.write("#{k}=#{v}\n") } }
  rescue StandardError => e
    log("no se pudo guardar #{SETTINGS_FILE}: #{e.class}: #{e.message}")
  end

  # Modo ahorro (opción del juego, sección 12): 30 cuadros por segundo
  SAVER_FPS = 30
  @saver = (read_settings["ahorro"] == "1" rescue false)

  def self.saver?
    @saver
  end

  # Cuadros por segundo que se mantienen (nil: los que ponga el juego)
  def self.target_fps
    return SAVER_FPS if @saver && (FRAME_RATE.nil? || FRAME_RATE > SAVER_FPS)
    FRAME_RATE
  end

  def self.apply_frame_rate
    fps = target_fps
    return unless fps && Graphics.respond_to?(:anil_web_set_frame_rate)
    before = (Graphics.frame_rate rescue 0)
    Graphics.anil_web_set_frame_rate(fps)
    if @saver
      log("cuadros por segundo: #{fps} (modo ahorro activado en Opciones; sin él, #{FRAME_RATE || before})")
    else
      log("cuadros por segundo: #{fps} (como en escritorio: \"#{FRAME_RATE_WHY}\" en mkxp.json; el motor web usaba #{before})")
    end
  rescue StandardError => e
    log("no se pudo fijar los cuadros por segundo: #{e.class}: #{e.message}")
  end

  def self.set_saver(on)
    on = on ? true : false
    return if on == @saver
    @saver = on
    s = read_settings
    s["ahorro"] = on ? "1" : "0"
    write_settings(s)
    fps = target_fps || ENGINE_FRAME_RATE
    Graphics.anil_web_set_frame_rate(fps) if Graphics.respond_to?(:anil_web_set_frame_rate)
    perf_reset(wall, (Graphics.frame_count rescue 0))
    log("modo ahorro #{on ? 'activado' : 'desactivado'}: #{fps} cuadros por segundo")
  rescue StandardError => e
    log("modo ahorro: #{e.class}: #{e.message}")
  end

  # --- c) Ajustes a Essentials, una vez cargados los scripts del juego ---
  ADJUST_AT = [1, 30, 120, 600].freeze # cuadros en que se revisa (algunos plugins se cargan tarde)
  @adj_n = 0
  @adj_i = 0
  @adjusted = {}

  def self.adjust_game_tick
    return if @adj_i >= ADJUST_AT.size
    @adj_n += 1
    return if @adj_n < ADJUST_AT[@adj_i]
    @adj_i += 1
    adjust_game
  end

  # (fast_tiles antes de map_profile: compara el texto de TilemapRenderer#update antes de envolverlo)
  ADJUSTMENTS = %i[hide_web_options grid_text_entry no_vsync_rewrite map_buttons saver_option fast_tiles map_profile
                   long_frames].freeze

  def self.adjust_game
    ADJUSTMENTS.each do |m|
      begin
        send(m) if respond_to?(m)
      rescue StandardError => e
        log_once("adjust:#{m}:#{e.class}", "ajustes para la web (#{m}): #{e.class}: #{e.message}")
      end
    end
  end

  def self.hide_web_options
    return unless defined?(MenuHandlers) && MenuHandlers.respond_to?(:each)
    found = []
    MenuHandlers.each(:options_menu) { |opt, _h| found << opt if WEB_HIDDEN_OPTIONS.include?(opt) }
    return if found.empty?
    found.each do |opt|
      if MenuHandlers.respond_to?(:remove)
        MenuHandlers.remove(:options_menu, opt)
      else
        MenuHandlers.each(:options_menu) { |o, h| h["condition"] = proc { false } if o == opt && h.is_a?(Hash) }
      end
    end
    log("opciones quitadas del menú (no funcionan en la web): #{found.join(', ')}")
  end

  # Texto del cuadro de mensaje (sin códigos de formato) para usarlo de título en la grilla
  def self.plain_message(msgwindow)
    t = (msgwindow.text.to_s rescue "")
    t = t.gsub(/\\[A-Za-z]+\[[^\]]*\]|\\[A-Za-z]|<[^>]*>/, "").gsub(/\s+/, " ").strip
    t.size > 60 ? t[0, 60] : t
  rescue StandardError
    ""
  end

  # Pide un texto con la grilla de letras de Essentials (en lugar del teclado)
  def self.grid_text(msgwindow, currenttext, maxlength)
    ret = pbEnterText(plain_message(msgwindow), 0, maxlength.to_i > 0 ? maxlength.to_i : 32, currenttext.to_s)
    ret.nil? ? currenttext.to_s : ret
  end

  def self.grid_text_entry
    if !@adjusted[:entry] && defined?(PokemonEntryScene) && defined?(PokemonEntryScene2) &&
       !(PokemonEntryScene2 <= PokemonEntryScene)
      @adjusted[:entry] = true
      class << PokemonEntryScene
        alias_method(:anil_web_new, :new) unless method_defined?(:anil_web_new)
        def new(*args, &blk)
          AnilWeb.log_once(:entry_grid, "escribir texto: se abrió la grilla de letras")
          PokemonEntryScene2.new(*args, &blk)
        end
      end
      log("escribir texto: siempre con la grilla de letras (el teclado del iPhone todavía no llega al juego)")
    end
    # Cuadros de texto libre dentro de un mensaje (búsquedas en la PC, la Bolsa y la Pokédex, regalo misterioso)
    if !@adjusted[:free] && Object.private_method_defined?(:pbFreeText) && Object.private_method_defined?(:pbEnterText)
      @adjusted[:free] = true
      Object.class_eval do
        alias_method(:anil_web_pbFreeText, :pbFreeText)
        def pbFreeText(msgwindow, currenttext, _passwordbox, maxlength, _width = 240)
          AnilWeb.grid_text(msgwindow, currenttext, maxlength)
        end
        private :pbFreeText
        if private_method_defined?(:pb_free_text_with_on_input)
          alias_method(:anil_web_pb_free_text_with_on_input, :pb_free_text_with_on_input)
          def pb_free_text_with_on_input(msg_window, current_text, _password_box, max_length, _width = 240, _on_input = nil)
            AnilWeb.grid_text(msg_window, current_text, max_length)
          end
          private :pb_free_text_with_on_input
        end
      end
    end
  end

  # La opción VSync reescribe mkxp.json y cierra el juego para reiniciarlo: en la web no sirve
  def self.no_vsync_rewrite
    return if @adjusted[:vsync]
    return unless defined?(PokemonSystem) && PokemonSystem.method_defined?(:update_vsync)
    @adjusted[:vsync] = true
    PokemonSystem.class_eval do
      alias_method(:anil_web_update_vsync, :update_vsync)
      def update_vsync(*_args)
        AnilWeb.log_once(:vsync, "VSync: no se cambia en la web (no reescribe mkxp.json ni reinicia el juego)")
        nil
      end
    end
  end
end

module Graphics
  class << self
    if method_defined?(:frame_rate=)
      alias_method(:anil_web_set_frame_rate, :frame_rate=) unless method_defined?(:anil_web_set_frame_rate)

      def frame_rate=(value)
        if (fps = AnilWeb.target_fps)
          if value.to_i != fps
            why = AnilWeb.saver? ? "modo ahorro" : "como en escritorio con \"#{AnilWeb::FRAME_RATE_WHY}\""
            AnilWeb.log_once("fr:#{value}", "Graphics.frame_rate = #{value}: se mantiene #{fps} (#{why})")
          end
          return value
        end
        anil_web_set_frame_rate(value)
      end
    end

    %i[scale= resize_window].each do |m|
      next unless method_defined?(m)
      alias_method(:"anil_web_#{m.to_s.delete('=')}", m) unless method_defined?(:"anil_web_#{m.to_s.delete('=')}")
      define_method(m) do |*args|
        AnilWeb.log_once("size:#{m}", "Graphics.#{m}(#{args.map(&:inspect).join(', ')}): sin efecto en la web (la página ajusta la imagen a la pantalla)")
        m == :scale= ? args[0] : nil
      end
    end
  end
end

AnilWeb.apply_frame_rate

# ---------------------------------------------------------------------------------------------
# 11. Funciones que Ruby 3.2 quitó (escritorio: Ruby 3.1; web: Ruby 3.3)
#    En Ruby 3.1 existían (con aviso de "obsoleto") y los juegos de Essentials las siguen usando:
#    p. ej. Añil, en la escena de combate (File.exists? al buscar el fondo) → el juego se cerraba en el
#    primer combate. Acá vuelven con el mismo comportamiento que en 3.1. La primera vez que se usa cada
#    una desde un lugar se anota en el log (hasta 20 avisos).
#    Ojo: el motor ya trae File.exists?, Dir.exists?, FileTest.exists? y Kernel#=~, pero ocultas salvo
#    que mkxp.json pida "syntaxTransform" (imitar un Ruby viejo, cosa que Añil no pide): method_defined?
#    dice que existen y al llamarlas da NoMethodError. Por eso se prueba llamándolas, no preguntando.
# ---------------------------------------------------------------------------------------------
module AnilWeb
  @old_ruby_notes = 0

  def self.old_ruby(what)
    return if @old_ruby_notes >= 20 || @in_hook
    @old_ruby_notes += 1
    note_call("#{what} (Ruby 3.1; en la web se imita)", 4)
  end

  # true si llamarla da NoMethodError (no existe, o el motor la tiene oculta).
  # La prueba no se anota como excepción en el log (en la v8 aparecían como "excepción #1…#10").
  def self.missing?
    prev = @in_hook
    @in_hook = true
    begin
      yield
      false
    rescue NoMethodError
      true
    rescue StandardError
      false
    ensure
      @in_hook = prev
    end
  end
end

if AnilWeb.missing? { File.exists?(".") }
  class << File
    def exists?(path)
      AnilWeb.old_ruby("File.exists?")
      exist?(path)
    end
  end
end

if AnilWeb.missing? { Dir.exists?(".") }
  class << Dir
    def exists?(path)
      AnilWeb.old_ruby("Dir.exists?")
      exist?(path)
    end
  end
end

if AnilWeb.missing? { FileTest.exists?(".") }
  module FileTest
    def self.exists?(path)
      AnilWeb.old_ruby("FileTest.exists?")
      exist?(path)
    end
  end
end

module Kernel
  # (taint/trust no hacían nada desde Ruby 2.7)
  %i[taint untaint trust untrust].each do |m|
    define_method(m) { self } if AnilWeb.missing? { Object.new.__send__(m) }
  end
  %i[tainted? untrusted?].each do |m|
    define_method(m) { false } if AnilWeb.missing? { Object.new.__send__(m) }
  end
end

# En 3.1, `objeto =~ algo` daba nil para cualquier objeto que no lo definiera (p. ej. un número)
if AnilWeb.missing? { Object.new =~ /x/ }
  class Object
    def =~(_other)
      nil
    end
  end
end

Object.const_set(:Fixnum, Integer) unless Object.const_defined?(:Fixnum)
Object.const_set(:Bignum, Integer) unless Object.const_defined?(:Bignum)
Random.const_set(:DEFAULT, Random) unless Random.const_defined?(:DEFAULT, false)

# ---------------------------------------------------------------------------------------------
# 12. Botones de la página en el mapa, modo ahorro y perfil del mapa
#    a) Como en los Pokémon de Game Boy: la página manda «Menú» como BACK + Input::SHIFT (una marca
#       que los juegos de Essentials no usan) y «B» como BACK solo. En el mapa (Scene_Map#call_menu)
#       el menú se abre solo con «Menú»; B no lo abre y, mantenido, corre (Game_Player#can_run? lo
#       toma como ACTION, igual que «Correr»). En menús y combates B y «Menú» siguen siendo BACK.
#    b) Opción «Modo ahorro (web)» en Opciones: 30 cuadros por segundo (el celular calienta menos).
#       Essentials v21 mide el tiempo con el reloj: el juego va a la misma velocidad, menos suave.
#    c) Perfil del mapa: cada 10 s, si se estuvo en el mapa, el log dice cuánto tarda cada parte del
#       cuadro (eventos, sprites, jugador…), para saber qué conviene optimizar.
# ---------------------------------------------------------------------------------------------
module AnilWeb
  MENU_MARK = (Input::SHIFT rescue nil)
  RUN_KEY = (Input::A rescue nil) # ACTION en Essentials v21 (mantener = correr)
  $anil_web_fake_run = false

  # Envuelve un método ya definido, una sola vez: alias + método nuevo que llama al original.
  # (No se usa prepend: si un script hiciera alias del método después, quedaría en un bucle infinito.)
  def self.wrap(klass, meth, tag, &body)
    priv = klass.private_method_defined?(meth)
    return false unless priv || klass.method_defined?(meth)
    orig = :"anil_web_#{tag}_#{meth.to_s.delete('?')}"
    return false if klass.method_defined?(orig) || klass.private_method_defined?(orig)
    klass.send(:alias_method, orig, meth)
    klass.send(:define_method, meth) { |*args, &blk| instance_exec(orig, args, blk, &body) }
    klass.send(:private, meth) if priv
    true
  end

  def self.menu_mark?
    Input.press?(MENU_MARK)
  end

  def self.b_alone_trigger?
    Input.trigger?(Input::B) && !menu_mark?
  end

  def self.b_alone_press?
    Input.press?(Input::B) && !menu_mark?
  end

  def self.map_buttons
    return unless MENU_MARK && RUN_KEY
    if !@adjusted[:menu_b] && defined?(Scene_Map)
      @adjusted[:menu_b] = true
      ok = wrap(Scene_Map, :call_menu, "menu") do |orig, args, blk|
        if AnilWeb.b_alone_trigger?
          $game_temp.menu_calling = false if $game_temp.respond_to?(:menu_calling=)
          $game_temp.menu_beep = false if $game_temp.respond_to?(:menu_beep=)
          AnilWeb.log_once(:b_map, "B en el mapa: no abre el menú (lo abre «Menú»)")
          next nil
        end
        __send__(orig, *args, &blk)
      end
      log("botones: en el mapa B no abre el menú (lo abre «Menú») y mantenido corre, como en Game Boy") if ok
    end
    if !@adjusted[:run_b] && defined?(Game_Player)
      @adjusted[:run_b] = true
      # Mientras can_run? pregunta con B mantenido (sin «Menú»), ACTION cuenta como apretado
      wrap(Input.singleton_class, :press?, "run") do |orig, args, blk|
        next true if $anil_web_fake_run && args[0] == AnilWeb::RUN_KEY
        __send__(orig, *args, &blk)
      end
      wrap(Game_Player, :can_run?, "run") do |orig, args, blk|
        next __send__(orig, *args, &blk) if $anil_web_fake_run || !AnilWeb.b_alone_press? || Input.press?(AnilWeb::RUN_KEY)
        $anil_web_fake_run = true
        begin
          r = __send__(orig, *args, &blk)
        ensure
          $anil_web_fake_run = false
        end
        AnilWeb.log_once(:b_run, "B mantenido en el mapa: corre") if r
        r
      end
    end
  end

  # --- b) Modo ahorro ---
  def self.saver_option
    return if @adjusted[:saver_opt]
    return unless defined?(MenuHandlers) && MenuHandlers.respond_to?(:add) && defined?(EnumOption)
    @adjusted[:saver_opt] = true
    MenuHandlers.add(:options_menu, :anil_web_saver, {
      "name"        => "Modo ahorro (web)",
      "order"       => 135,
      "type"        => EnumOption,
      "parameters"  => ["No", "Sí"],
      "description" => "Sí: 30 cuadros por segundo. El celular calienta menos y gasta menos batería.\n" \
                       "El juego va a la misma velocidad, pero se ve menos suave.",
      "get_proc"    => proc { next AnilWeb.saver? ? 1 : 0 },
      "set_proc"    => proc { |value, _scene| AnilWeb.set_saver(value == 1) }
    })
    log("opción «Modo ahorro (web)» en Opciones: #{saver? ? 'activado (30 FPS)' : 'desactivado'}")
  end

  # --- c) Perfil del mapa ---
  # Las partes (eventos, sprites, tiles…) solo se suman si pasaron dentro de un Scene_Map#update que
  # duró un solo cuadro. Mientras hay un mensaje o un menú abierto, Essentials redibuja el mapa por su
  # cuenta (miniupdate) adentro de un Scene_Map#update que dura muchos cuadros: eso no es el costo del
  # mapa (en la v8 se sumaba y las partes daban más que el total).
  @mp = Hash.new(0.0)
  @mp_tmp = nil

  def self.mp_reset
    @mp = Hash.new(0.0)
  end

  def self.mp_add(key, t0, g0)
    tmp = @mp_tmp
    return unless tmp && g0 == @gu
    tmp[key] += wall - t0
  end

  def self.mp_begin
    prev = @mp_tmp
    @mp_tmp = Hash.new(0.0)
    prev
  end

  def self.mp_end(prev, t0, g0)
    tmp = @mp_tmp
    @mp_tmp = prev
    return unless tmp && g0 == @gu
    tmp[:total] += wall - t0
    mp = @mp
    tmp.each { |k, v| mp[k] += v }
    mp[:frames] += 1
  end

  def self.map_profile_flush
    mp = @mp
    st = tiles_stats_take
    sp = respond_to?(:fast_sprites_take) ? fast_sprites_take : [0, 0]
    return unless mp[:frames] >= 30
    n = mp[:frames]
    ms = ->(k) { mp[k] * 1000 / n }
    rest = [ms.(:total) - ms.(:eventos) - ms.(:jugador) - ms.(:sprites), 0.0].max
    evs = ($game_map.events.size rescue "?")
    tiles = ""
    nt = st.values.sum
    if nt > 0
      pc = ->(k) { st[k] * 100 / nt }
      tiles = format(" · tiles rápidos: %d%% quietos, %d%% moviendo, %d%% completos", pc.(:quieto), pc.(:mover), pc.(:completo))
    end
    ns = sp[0] + sp[1]
    if ns > 0
      tiles += format(" · sprites: %d%% sin llamar al motor (%d llamadas por cuadro)", sp[0] * 100 / ns, sp[1] / n)
    end
    log(format("mapa (ms de Ruby por cuadro): total %.1f · eventos %.1f · sprites %.1f (personajes %.1f · tiles %.1f · " \
               "on_frame_update %.1f) · jugador %.1f · resto %.1f · %s eventos en el mapa · %d cuadros%s",
               ms.(:total), ms.(:eventos), ms.(:sprites), ms.(:personajes), ms.(:tiles), ms.(:frame_upd),
               ms.(:jugador), rest, evs, n, tiles))
  ensure
    mp_reset
  end

  def self.timed(klass, meth, key)
    wrap(klass, meth, "prof") do |orig, args, blk|
      g = AnilWeb.gu
      t = AnilWeb.wall
      begin
        __send__(orig, *args, &blk)
      ensure
        AnilWeb.mp_add(key, t, g)
      end
    end
  end

  def self.map_profile
    return if @adjusted[:map_prof]
    return unless defined?(Scene_Map) && Scene_Map.method_defined?(:updateSpritesets) && Scene_Map.method_defined?(:updateMaps)
    @adjusted[:map_prof] = true
    wrap(Scene_Map, :update, "prof") do |orig, args, blk|
      prev = AnilWeb.mp_begin
      g = AnilWeb.gu
      t = AnilWeb.wall
      begin
        __send__(orig, *args, &blk)
      ensure
        AnilWeb.mp_end(prev, t, g)
      end
    end
    timed(Scene_Map, :updateMaps, :eventos)
    timed(Scene_Map, :updateSpritesets, :sprites)
    timed(Spriteset_Map, :update, :personajes) if defined?(Spriteset_Map) && Spriteset_Map.method_defined?(:update)
    timed(Game_Player, :update, :jugador) if defined?(Game_Player)
    timed(TilemapRenderer, :update, :tiles) if defined?(TilemapRenderer)
    if defined?(EventHandlers) && EventHandlers.respond_to?(:trigger)
      wrap(EventHandlers.singleton_class, :trigger, "prof") do |orig, args, blk|
        next __send__(orig, *args, &blk) unless args[0] == :on_frame_update
        g = AnilWeb.gu
        t = AnilWeb.wall
        begin
          __send__(orig, *args, &blk)
        ensure
          AnilWeb.mp_add(:frame_upd, t, g)
        end
      end
    end
    mp_reset
  end
end

# ---------------------------------------------------------------------------------------------
# 13. Tiles del mapa más rápidos (TilemapRenderer#update de Essentials v21.1)
#    En el iPhone el dibujo de los tiles se lleva la mitad del tiempo de Ruby en el mapa: en cada
#    cuadro relee las ~660 casillas visibles del mapa (Table#[]), mueve cada sprite de tile en x, en y
#    (y en z) aunque no haya cambiado, y en los mapas más chicos que la pantalla vuelve a "borrar" los
#    tiles de afuera. Cada una de esas operaciones es una llamada al motor, lenta en la web.
#    Esta versión deja todo exactamente igual, pero se saltea lo que no cambia:
#    - si la pantalla no pasó a otra fila o columna de tiles, el mapa no se modificó (se cuentan las
#      escrituras de Table#[]=) y no hay que redibujar todo, no relee el mapa: solo mueve los sprites;
#    - al moverse cambia solo x o solo y (lo que se movió), y z solo si cambiaron las filas o el puente
#      (z depende de la fila de la pantalla, no de los píxeles);
#    - los tiles de afuera del mapa que ya están borrados no se vuelven a borrar.
#    Solo se activa si esos métodos son los de Essentials v21.1 (se compara su huella con la del texto
#    del juego); si algo falla, vuelve sola a la versión original.
# ---------------------------------------------------------------------------------------------
module AnilWeb
  # Huella (CRC32 del texto, sin espacios al final de cada línea) de los métodos originales.
  # Son iguales en Essentials v21.1 oficial y en Añil v4.14.
  TILEMAP_PRINTS = {
    update: 0x8c8e3f4f,
    check_if_screen_moved: 0x8f3c4378,
    refresh_tile: 0xfc5839ef,
    refresh_tile_bitmap: 0x8f2b274a,
    refresh_tile_src_rect: 0x715904fa,
    refresh_tile_coordinates: 0xedbbcd84,
    refresh_tile_z: 0xd440cd62,
    refresh_tile_frame: 0x5ea7cb46,
  }.freeze
  TILESPRITE_PRINTS = { set_bitmap: 0x4f75bb8b }.freeze

  @table_writes = 0
  @tiles_stats = Hash.new(0)

  class << self
    attr_reader :table_writes
  end

  def self.table_write!
    @table_writes += 1
  end

  def self.tiles_stat(kind)
    @tiles_stats[kind] += 1
  end

  def self.tiles_stats_take
    s = @tiles_stats
    @tiles_stats = Hash.new(0)
    s
  end

  # Huella del texto de un método, buscado en la sección del juego donde quedó definido
  def self.method_print(klass, meth)
    loc = klass.instance_method(meth).source_location
    return nil unless loc
    code = @tilemap_code[loc[0].to_s.b]
    return nil unless code
    lines = code.split("\n", -1)
    first = lines[loc[1] - 1]
    return nil unless first && first =~ /\A(\s*)def\s/
    ind = $1
    out = []
    lines[(loc[1] - 1)..-1].each do |l|
      l = l.rstrip
      out << l
      break if l == "#{ind}end"
    end
    Zlib.crc32(out.join("\n"))
  rescue StandardError
    nil
  end

  # Mismos elementos (objetos idénticos) en el mismo orden
  def self.same_list?(a, b)
    return false unless b && a.size == b.size
    i = 0
    n = a.size
    while i < n
      return false unless a[i].equal?(b[i])
      i += 1
    end
    true
  end

  def self.count_table_writes
    return if Table.method_defined?(:anil_web_tw_set)
    Table.class_eval do
      alias_method :anil_web_tw_set, :[]=
      alias_method :anil_web_tw_resize, :resize
      def []=(*args)
        AnilWeb.table_write!
        anil_web_tw_set(*args)
      end

      def resize(*args)
        AnilWeb.table_write!
        anil_web_tw_resize(*args)
      end
    end
  end

  def self.fast_tiles
    return if @adjusted[:fast_tiles]
    return unless defined?(TilemapRenderer) && defined?(TilemapRenderer::TileSprite) && defined?(Table)
    @adjusted[:fast_tiles] = true
    bad = TILEMAP_PRINTS.reject { |m, crc| TilemapRenderer.method_defined?(m) && method_print(TilemapRenderer, m) == crc }.keys
    bad += TILESPRITE_PRINTS.reject do |m, crc|
      TilemapRenderer::TileSprite.method_defined?(m) && method_print(TilemapRenderer::TileSprite, m) == crc
    end.keys
    unless bad.empty?
      log("tiles: se deja el dibujo original (no es el de Essentials v21.1: #{bad.join(', ')})")
      return
    end
    count_table_writes
    TilemapRenderer.send(:include, FastTiles)
    TilemapRenderer.class_eval do
      alias_method :anil_web_stock_update, :update
      alias_method :update, :anil_web_tiles_update
    end
    log("tiles: dibujo rápido activado (igual al de Essentials v21.1, sin las llamadas al motor que no cambian nada)")
  end

  module FastTiles
    def anil_web_tiles_update
      return anil_web_stock_update if @aw_off
      anil_web_tiles_fast
    rescue StandardError => e
      @aw_off = true
      AnilWeb.log("tiles: error en el dibujo rápido (#{e.class}: #{e.message}); se vuelve al original")
      @need_refresh = true
      anil_web_stock_update
    end

    def anil_web_tiles_fast
      tw = TilemapRenderer::DISPLAY_TILE_WIDTH
      th = TilemapRenderer::DISPLAY_TILE_HEIGHT
      # --- Tono y color: igual que el original ---
      if @old_tone != @tone
        @tiles.each { |col| col.each { |coord| coord.each { |tile| tile.tone = @tone } } }
        @old_tone = @tone.clone
      end
      if @old_color != @color
        @tiles.each { |col| col.each { |coord| coord.each { |tile| tile.color = @color } } }
        @old_color = @color.clone
      end
      @tilesets.update
      @autotiles.update
      do_full_refresh = @need_refresh
      vox = @viewport.ox
      voy = @viewport.oy
      if vox != @old_viewport_ox || voy != @old_viewport_oy
        @old_viewport_ox = vox
        @old_viewport_oy = voy
        do_full_refresh = true
      end
      @screen_moved = false
      @screen_moved_vertically = false
      bridge = $PokemonGlobal.bridge
      bridge_changed = false
      if bridge != @bridge
        @bridge = bridge
        @screen_moved_vertically = true
        bridge_changed = true
      end
      # --- ¿Qué se movió? (check_if_screen_moved rota las columnas/filas de sprites) ---
      col0 = @tiles[0]
      stack0 = col0[0]
      pox0 = @pixel_offset_x
      poy0 = @pixel_offset_y
      do_full_refresh = true if check_if_screen_moved
      col_shift = !@tiles[0].equal?(col0)
      row_shift = !col0[0].equal?(stack0)
      pox = @pixel_offset_x
      poy = @pixel_offset_y
      dx = col_shift || pox != pox0
      dy = row_shift || poy != poy0
      dx = dy = true if @screen_moved && !dx && !dy
      dz = row_shift || bridge_changed
      # --- Zona de la pantalla que cubre cada mapa (igual que el original) ---
      zx = TilemapRenderer::ZOOM_X
      zy = TilemapRenderer::ZOOM_Y
      writes = AnilWeb.table_writes
      ranges = []
      $map_factory.maps.each do |map|
        map_display_x = (map.display_x.to_f / Game_Map::X_SUBPIXELS).round
        map_display_x = ((map_display_x + (Graphics.width / 2)) * zx) - (Graphics.width / 2) if zx != 1
        map_display_y = (map.display_y.to_f / Game_Map::Y_SUBPIXELS).round
        map_display_y = ((map_display_y + (Graphics.height / 2)) * zy) - (Graphics.height / 2) if zy != 1
        map_display_x_tile = map_display_x / tw
        map_display_y_tile = map_display_y / th
        start_x = [-map_display_x_tile, 0].max
        start_y = [-map_display_y_tile, 0].max
        end_x = @tiles_horizontal_count - 1
        end_x = [end_x, map.width - map_display_x_tile - 1].min
        end_y = @tiles_vertical_count - 1
        end_y = [end_y, map.height - map_display_y_tile - 1].min
        next if start_x > end_x || start_y > end_y || end_x < 0 || end_y < 0
        ranges.push(map, map.data, map_display_x_tile, map_display_y_tile, start_x, end_x, start_y, end_y)
      end
      # --- Nada cambió en el mapa ni en qué casilla muestra cada sprite: sin releer el mapa ---
      if !do_full_refresh && !col_shift && !row_shift && !bridge_changed && @aw_ok &&
         writes == @aw_writes && AnilWeb.same_list?(ranges, @aw_ranges)
        if @autotiles.changed
          at = @aw_at
          aid = @aw_aid
          q = 0
          n = at.size
          while q < n
            @autotiles.set_src_rect(at[q], aid[q])
            q += 1
          end
        end
        if dx || dy
          vt = @aw_vt
          vi = @aw_vi
          vj = @aw_vj
          q = 0
          n = vt.size
          while q < n
            tile = vt[q]
            tile.x = (vi[q] * tw) - pox if dx
            tile.y = (vj[q] * th) - poy if dy
            q += 1
          end
        end
        @need_refresh = false
        @autotiles.changed = false
        AnilWeb.tiles_stat(dx || dy ? :mover : :quieto)
        return
      end
      # --- Pasada completa: la misma lógica del original ---
      w = @tiles_horizontal_count
      h = @tiles_vertical_count
      stamp = (@aw_stamp = (@aw_stamp || 0) + 1)
      vis = (@aw_vis ||= Array.new(w * h, 0))
      vt = []
      vi = []
      vj = []
      at = []
      aid = []
      ok = true
      ch = @autotiles.changed
      k = 0
      nr = ranges.size
      while k < nr
        map = ranges[k]
        data = ranges[k + 1]
        mxt = ranges[k + 2]
        myt = ranges[k + 3]
        i = ranges[k + 4]
        end_x = ranges[k + 5]
        start_y = ranges[k + 6]
        end_y = ranges[k + 7]
        k += 8
        while i <= end_x
          tile_x = i + mxt
          col = @tiles[i]
          x = (i * tw) - pox
          j = start_y
          while j <= end_y
            tile_y = j + myt
            coord = col[j]
            layer = 0
            nl = coord.size
            while layer < nl
              tile = coord[layer]
              tile_id = data[tile_x, tile_y, layer]
              if do_full_refresh || tile.need_refresh || tile.tile_id != tile_id
                refresh_tile(tile, i, j, map, layer, tile_id)
              else
                @autotiles.set_src_rect(tile, tile_id) if tile.animated && ch
                tile.x = x if dx
                tile.y = (j * th) - poy if dy
                refresh_tile_z(tile, map, j, layer, tile_id) if dz
              end
              vt << tile
              vi << i
              vj << j
              if tile.animated
                at << tile
                aid << tile_id
              end
              layer += 1
            end
            idx = (i * h) + j
            ok = false if vis[idx] == stamp   # dos mapas en la misma casilla: no usar el atajo
            vis[idx] = stamp
            j += 1
          end
          i += 1
        end
      end
      # --- Tiles fuera de los mapas: se borran (si ya están borrados, no hace falta) ---
      i = 0
      while i < w
        col = @tiles[i]
        base = i * h
        j = 0
        while j < h
          unless vis[base + j] == stamp
            col[j].each do |tile|
              next if tile.need_refresh == true && tile.tile_id == 0 && tile.filename == "" &&
                      tile.is_autotile == false && tile.animated == false && tile.priority == 0 &&
                      tile.shows_reflection == false && tile.bridge == false
              tile.set_bitmap("", 0, false, false, 0, nil)
              tile.shows_reflection = false
              tile.bridge           = false
            end
          end
          j += 1
        end
        i += 1
      end
      @need_refresh = false
      @autotiles.changed = false
      @aw_ok = ok
      @aw_writes = writes
      @aw_ranges = ranges
      @aw_vt = vt
      @aw_vi = vi
      @aw_vj = vj
      @aw_at = at
      @aw_aid = aid
      AnilWeb.tiles_stat(:completo)
    end
  end
end

# ---------------------------------------------------------------------------------------------
# 14. Sprites sin llamadas repetidas al motor
#     Cada llamada a un Sprite (x=, y=, visible, src_rect.set, tone.set…) cruza del Ruby del
#     sandbox al motor (corrutinas y varias llamadas de vuelta): es lo que más cuesta en el mapa.
#     Essentials asigna todo en cada cuadro aunque no cambie, y las sombras de los personajes
#     (Overworld Shadows EX) se actualizan en cada cuadro para todos los eventos del mapa, aunque
#     estén fuera de la pantalla.
#     Esta capa va directamente encima de los métodos del motor (debajo de cualquier método de los
#     scripts, que siguen corriendo igual) y recuerda los valores de cada sprite:
#     - asignar el mismo valor inmutable (número, true/false) que ya se le asignó: no llama al motor
#       (el motor convierte igual los valores iguales y quedaría igual; sus propios setters ya
#       ignoran el mismo valor);
#     - leer: devuelve lo último que leyó del motor, o lo que el motor guarda al asignar un número
#       entero/true/false (el mismo tipo y valor que daría el motor: comprobado en su código).
#     Solo el propio setter cambia esos valores en el motor. Lo que el motor cambia por su cuenta
#     borra lo recordado: src_rect al cambiar de bitmap, y las copias de src_rect=/tone=/color=.
#     Los Rect/Tone/Color de cada sprite (y los Tone/Color creados con new) recuerdan su último set;
#     los de ventanas, viewports y planos no se tocan. dispose borra todo (después, el motor da el
#     error de siempre). Bitmap#width/height: el tamaño de un bitmap no cambia nunca.
# ---------------------------------------------------------------------------------------------
module AnilWeb
  module FastSprite
    # nombre => qué devuelve el motor después de asignar v (código Ruby; nil: no se sabe)
    #   pos: entero guardado como float (exacto hasta 2^24); int: entero; norm: 0..255;
    #   blend: 1, 2 o 0; bool: true/false; flt: float de 32 bits (exacto: múltiplos de 1/1024)
    KIND = {
      x: :pos, y: :pos, z: :int, ox: :int, oy: :int, zoom_x: :flt, zoom_y: :flt, angle: :flt,
      mirror: :bool, bush_depth: :int, bush_opacity: :norm, opacity: :norm, blend_type: :blend,
      visible: :bool
    }.freeze
    DERIVE = {
      pos: "(Integer === v && v < 16777216 && v > -16777216) ? v : nil",
      int: "(Integer === v) ? v : nil",
      norm: "(Integer === v) ? (v < 0 ? 0 : (v > 255 ? 255 : v)) : nil",
      blend: "(Integer === v) ? ((v == 1 || v == 2) ? v : 0) : nil",
      bool: "v ? true : false",
      flt: "if v == 0 then nil\n" \
           "elsif Integer === v then (v < 16777216 && v > -16777216) ? v.to_f : nil\n" \
           "elsif Float === v && v < 16384.0 && v > -16384.0 && (v * 1024.0) % 1.0 == 0.0 then v\n" \
           "end"
    }.freeze
    SCALARS = KIND.keys.freeze
    I_BMK = SCALARS.size * 2 # ¿se conoce el bitmap?
    I_BMV = I_BMK + 1        # el bitmap
    I_SR = I_BMK + 2         # src_rect (el objeto)
    I_TN = I_BMK + 3         # tone
    I_CL = I_BMK + 4         # color
    N = I_BMK + 5
    # [llamadas evitadas, llamadas al motor] (para el perfil del mapa)
    STATS = [0, 0]
  end

  @fast_sprites = false
  class << self
    attr_reader :fast_sprites
  end

  # Argumentos de set/new de Tone/Color: 4 valores inmutables (con 3, el 4º que pone el motor)
  def self.fast_norm(a, d4)
    n = a.size
    return nil unless n == 3 || n == 4
    return nil unless a[0].frozen? && a[1].frozen? && a[2].frozen?
    return [a[0], a[1], a[2], d4] if n == 3
    a[3].frozen? ? a : nil
  end

  # Tone/Color guardan el número tal cual (sin comparar): 0.0 y -0.0 quedan distintos
  def self.fast_same(k, c)
    return false unless k == c
    return true unless k.include?(0)
    i = 0
    while i < 4
      a = k[i]
      if a == 0
        b = c[i]
        return false if (Float === a && 1.0 / a < 0) != (Float === b && 1.0 / b < 0)
      end
      i += 1
    end
    true
  end

  def self.fast_sprite_code
    fs = FastSprite
    src = +""
    fs::SCALARS.each_with_index do |p, i|
      s = 2 * i
      g = s + 1
      src << <<~RUBY
        alias_method :anil_web_sset_#{p}, :#{p}=
        alias_method :anil_web_sget_#{p}, :#{p}
        def #{p}=(v)
          a = @__aw || __aw_new
          return anil_web_sset_#{p}(v) unless a
          c = a[#{s}]
          if !c.nil? && c == v && v.frozen?
            AnilWeb::FastSprite::STATS[0] += 1
            return v
          end
          AnilWeb::FastSprite::STATS[1] += 1
          a[#{s}] = nil
          a[#{g}] = nil
          anil_web_sset_#{p}(v)
          a[#{s}] = v.frozen? ? v : nil
          a[#{g}] = (#{fs::DERIVE[fs::KIND[p]]})
          v
        end
        def #{p}
          a = @__aw || __aw_new
          return anil_web_sget_#{p} unless a
          g = a[#{g}]
          unless g.nil?
            AnilWeb::FastSprite::STATS[0] += 1
            return g
          end
          AnilWeb::FastSprite::STATS[1] += 1
          a[#{g}] = anil_web_sget_#{p}
        end
      RUBY
    end
    src << <<~RUBY
      alias_method :anil_web_sset_bitmap, :bitmap=
      alias_method :anil_web_sget_bitmap, :bitmap
      def bitmap=(v)
        a = @__aw || __aw_new
        return anil_web_sset_bitmap(v) unless a
        if a[#{fs::I_BMK}] && a[#{fs::I_BMV}].equal?(v)
          AnilWeb::FastSprite::STATS[0] += 1
          return v
        end
        AnilWeb::FastSprite::STATS[1] += 1
        a[#{fs::I_BMK}] = nil
        r = a[#{fs::I_SR}]
        r.__aw_assume(nil) if r # (el motor pone src_rect al tamaño del bitmap nuevo)
        anil_web_sset_bitmap(v)
        a[#{fs::I_BMV}] = v
        a[#{fs::I_BMK}] = true
        v
      end
      def bitmap
        a = @__aw || __aw_new
        return anil_web_sget_bitmap unless a
        if a[#{fs::I_BMK}]
          AnilWeb::FastSprite::STATS[0] += 1
          return a[#{fs::I_BMV}]
        end
        AnilWeb::FastSprite::STATS[1] += 1
        v = anil_web_sget_bitmap
        a[#{fs::I_BMV}] = v
        a[#{fs::I_BMK}] = true
        v
      end
      # Después de dispose no se recuerda nada: todo va al motor (que da el error de siempre)
      def __aw_new
        @__aw_d ? nil : (@__aw = Array.new(#{fs::N}))
      end
      private :__aw_new
      alias_method :anil_web_sdispose, :dispose
      def dispose
        @__aw_d = true
        a = @__aw
        if a
          @__aw = nil
          a[#{fs::I_SR}]&.__aw_forget!
          a[#{fs::I_TN}]&.__aw_forget!
          a[#{fs::I_CL}]&.__aw_forget!
        end
        anil_web_sdispose
      end
    RUBY
    [["src_rect", "Rect", fs::I_SR], ["tone", "Tone", fs::I_TN], ["color", "Color", fs::I_CL]].each do |p, k, i|
      src << <<~RUBY
        alias_method :anil_web_sset_#{p}, :#{p}=
        alias_method :anil_web_sget_#{p}, :#{p}
        def #{p}
          a = @__aw || __aw_new
          return anil_web_sget_#{p} unless a
          o = a[#{i}]
          if o
            AnilWeb::FastSprite::STATS[0] += 1
            return o
          end
          AnilWeb::FastSprite::STATS[1] += 1
          o = anil_web_sget_#{p}
          a[#{i}] = o.__aw_track! if o
          o
        end
        # Copia los valores de otro #{k}: si los dos son conocidos e iguales, el motor quedaría igual
        def #{p}=(o)
          a = @__aw || __aw_new
          return anil_web_sset_#{p}(o) unless a
          mine = a[#{i}]
          unless mine
            mine = anil_web_sget_#{p}
            a[#{i}] = mine.__aw_track! if mine
          end
          k = (#{k} === o) ? o.__aw_known : nil
          if k && mine && k == mine.__aw_known
            AnilWeb::FastSprite::STATS[0] += 1
            return o
          end
          AnilWeb::FastSprite::STATS[1] += 1
          mine&.__aw_assume(nil)
          anil_web_sset_#{p}(o)
          mine&.__aw_assume(k)
          o
        end
      RUBY
    end
    src
  end

  # Rect (solo los src_rect de sprites), Tone y Color (los de sprites y los creados con new).
  # comps: nombres de los 4 valores; d4: el 4º que pone el motor en set/new con 3 valores
  # (nil: Rect, siempre 4); derive: código que da lo que devuelve el getter para un valor
  # asignado v (nil si no se sabe).
  def self.fast_value_code(klass, comps, d4, derive, track_new, zsign)
    src = +""
    same = zsign ? "AnilWeb.fast_same(k, c)" : "k == c"
    norm = d4.nil? ? "(a.size == 4 && a[0].frozen? && a[1].frozen? && a[2].frozen? && a[3].frozen?) ? a : nil" :
                     "AnilWeb.fast_norm(a, #{d4})"
    if track_new
      src << <<~RUBY
        alias_method :anil_web_vinit, :initialize
        def initialize(*a)
          @__aw_o = nil
          r = anil_web_vinit(*a)
          @__aw_c = a.empty? ? [0, 0, 0, 0] : (#{norm})
          @__aw_g = nil
          @__aw_o = true
          r
        end
        private :initialize
      RUBY
    end
    src << <<~RUBY
      def __aw_known
        @__aw_o ? @__aw_c : nil
      end
      def __aw_track!
        unless @__aw_o
          @__aw_c = nil
          @__aw_g = nil
          @__aw_o = true
        end
        self
      end
      def __aw_assume(k)
        @__aw_c = k
        @__aw_g = nil
      end
      def __aw_forget!
        @__aw_o = nil
        @__aw_c = nil
        @__aw_g = nil
      end
      alias_method :anil_web_vset, :set
      def set(*a)
        return anil_web_vset(*a) unless @__aw_o
        k = (a.size == 1) ? ((#{klass} === a[0]) ? a[0].__aw_known : nil) : (#{norm})
        c = @__aw_c
        if k && c && #{same}
          AnilWeb::FastSprite::STATS[0] += 1
          return nil
        end
        AnilWeb::FastSprite::STATS[1] += 1
        @__aw_c = nil
        @__aw_g = nil
        r = anil_web_vset(*a)
        @__aw_c = k
        r
      end
    RUBY
    comps.each_with_index do |p, i|
      rest = (0..3).map { |j| j == i ? "v" : "c[#{j}]" }.join(", ")
      zc = zsign ? " && (v != 0 || (Float === v && 1.0 / v < 0) == (Float === (z = c[#{i}]) && 1.0 / z < 0))" : ""
      src << <<~RUBY
        alias_method :anil_web_vset_#{p}, :#{p}=
        alias_method :anil_web_vget_#{p}, :#{p}
        def #{p}=(v)
          return anil_web_vset_#{p}(v) unless @__aw_o
          c = @__aw_c
          if c && c[#{i}] == v && v.frozen?#{zc}
            AnilWeb::FastSprite::STATS[0] += 1
            return v
          end
          AnilWeb::FastSprite::STATS[1] += 1
          @__aw_c = nil
          @__aw_g = nil
          r = anil_web_vset_#{p}(v)
          @__aw_c = [#{rest}] if c && v.frozen?
          r
        end
        def #{p}
          return anil_web_vget_#{p} unless @__aw_o
          c = @__aw_c
          if c
            v = c[#{i}]
            v = (#{derive})
            unless v.nil?
              AnilWeb::FastSprite::STATS[0] += 1
              return v
            end
          end
          g = @__aw_g
          if g
            v = g[#{i}]
            unless v.nil?
              AnilWeb::FastSprite::STATS[0] += 1
              return v
            end
          else
            g = @__aw_g = Array.new(4)
          end
          AnilWeb::FastSprite::STATS[1] += 1
          g[#{i}] = anil_web_vget_#{p}
        end
      RUBY
    end
    src
  end

  def self.install_fast_sprites
    return if @fast_sprites
    return unless defined?(::Sprite) && defined?(::Rect) && defined?(::Tone) && defined?(::Color) && defined?(::Bitmap)
    need = { ::Sprite => FastSprite::SCALARS.flat_map { |p| [p, :"#{p}="] } +
                         %i[bitmap bitmap= src_rect src_rect= tone tone= color color= dispose],
             ::Rect => %i[set empty x x= y y= width width= height height=],
             ::Tone => %i[set red red= green green= blue blue= gray gray=],
             ::Color => %i[set red red= green green= blue blue= alpha alpha=],
             ::Bitmap => %i[width height dispose] }
    missing = need.flat_map { |k, ms| ms.reject { |m| k.method_defined?(m) }.map { |m| "#{k}##{m}" } }
    missing << "Tone#initialize" unless ::Tone.private_method_defined?(:initialize)
    missing << "Color#initialize" unless ::Color.private_method_defined?(:initialize)
    unless missing.empty?
      log("sprites: se dejan como están (faltan #{missing.join(', ')})")
      return
    end
    # Rect: los números quedan como enteros (de un entero, el mismo); Tone/Color: como float
    ::Rect.class_eval(fast_value_code("Rect", %w[x y width height], nil,
                                      "(Integer === v) ? v : nil", false, false), "anil-web sprites (Rect)")
    ::Rect.class_eval(<<~RUBY, "anil-web sprites (Rect)")
      alias_method :anil_web_vempty, :empty
      def empty
        return anil_web_vempty unless @__aw_o
        c = @__aw_c
        if c && c[0] == 0 && c[1] == 0 && c[2] == 0 && c[3] == 0 && Integer === c[0] &&
           Integer === c[1] && Integer === c[2] && Integer === c[3]
          AnilWeb::FastSprite::STATS[0] += 1
          return self
        end
        AnilWeb::FastSprite::STATS[1] += 1
        @__aw_c = nil
        @__aw_g = nil
        r = anil_web_vempty
        @__aw_c = [0, 0, 0, 0]
        r
      end
    RUBY
    dbl = "(Float === v || (Integer === v && v < 9007199254740992 && v > -9007199254740992)) ? v.to_f : nil"
    ::Tone.class_eval(fast_value_code("Tone", %w[red green blue gray], 0, dbl, true, true), "anil-web sprites (Tone)")
    ::Color.class_eval(fast_value_code("Color", %w[red green blue alpha], 255, dbl, true, true), "anil-web sprites (Color)")
    ::Sprite.class_eval(fast_sprite_code, "anil-web sprites (Sprite)")
    ::Bitmap.class_eval(<<~RUBY, "anil-web sprites (Bitmap)")
      alias_method :anil_web_bwidth, :width
      alias_method :anil_web_bheight, :height
      alias_method :anil_web_bdispose, :dispose
      def width
        @__aw_bw || (@__aw_bw = anil_web_bwidth)
      end
      def height
        @__aw_bh || (@__aw_bh = anil_web_bheight)
      end
      def dispose
        @__aw_bw = nil
        @__aw_bh = nil
        anil_web_bdispose
      end
    RUBY
    @fast_sprites = true
    log("sprites: activados sin llamadas repetidas al motor (si un valor no cambia, no se vuelve a mandar)")
  rescue StandardError => e
    log("sprites: no se pudo activar (#{e.class}: #{e.message})")
  end

  # Para el perfil del mapa: [evitadas, al motor] desde la última vez
  def self.fast_sprites_take
    s = FastSprite::STATS
    r = [s[0], s[1]]
    s[0] = 0
    s[1] = 0
    r
  end
end

AnilWeb.install_fast_sprites

# ---------------------------------------------------------------------------------------------
# 15. Tirones: en qué se fue el tiempo de un cuadro largo
#     Entre dos Graphics.update se cuentan y cronometran las cosas que pueden tardar (leer datos con
#     load_data, cargar imágenes de archivos, preparar un mapa, crear los sprites de un mapa, cargar
#     tilesets, empezar música, limpiar la memoria de Ruby, excepciones). Si el cuadro tardó más de
#     100 ms sin estar dibujando (no cuentan las transiciones ni Graphics.wait), lo anota en el log:
#     «tirón de 553 ms en Scene_Map: Game_Map#setup 1 (200 ms) · imágenes 25 (180 ms) · …».
#     Lo de adentro también cuenta en lo de afuera (Game_Map#setup incluye su load_data).
#     Como mucho una línea por segundo y 80 por sesión. Solo mide: no cambia nada del juego.
# ---------------------------------------------------------------------------------------------
module AnilWeb
  LF_NAMES = {
    mapas: "cambio de mapa ($map_factory)", setup: "Game_Map#setup",
    spriteset: "Spriteset_Map.new", spriteset_fuera: "Spriteset_Map#dispose", personajes: "Sprite_Character.new",
    eventos: "Game_Event.new", tiles: "tiles (cargar tileset/autotiles)", datos: "load_data", imagenes: "imágenes",
    audio: "audio (empezar música/sonido)"
  }.freeze
  LF_MAX = 80
  @lf_last = nil
  @lf_fc = nil
  @lf_gc = nil
  @lf_gct = nil
  @lf_rz = 0
  @lf_n = 0
  @lf_skip = 0
  @lf_t = 0.0

  # Cuadros por segundo del juego (los cuadros de una transición o Graphics.wait se dibujan a ese ritmo)
  def self.lf_rate
    r = (Graphics.frame_rate rescue 60).to_f
    r > 0 ? r : 60.0
  end

  def self.gc_time
    GC.stat(:time)
  rescue StandardError
    0
  end

  # Después de cada Graphics.update: si el cuadro fue largo, anota lo que pasó; empieza el próximo
  def self.lf_end(t1, t2, fc1, fc2)
    last = @lf_last
    between = @lf_fc ? fc1 - @lf_fc : 0
    gc = GC.count
    gct = gc_time
    rz = @pr ? @pr[:raises] : 0
    if last && (gap = t2 - last) > LONG_FRAME && gap - (between.clamp(0, 600) / lf_rate) > LONG_FRAME
      if @lf_n < LF_MAX && t2 - @lf_t >= 1.0
        lf_log(gap, t2 - t1, gc - (@lf_gc || gc), gct - (@lf_gct || gct), rz - @lf_rz)
        @lf_n += 1
        @lf_t = t2
      else
        @lf_skip += 1
      end
    end
    @lf.clear unless @lf.empty?
    @lf_last = t2
    @lf_fc = fc2
    @lf_gc = gc
    @lf_gct = gct
    @lf_rz = rz
  rescue StandardError
    @lf.clear
  end

  def self.lf_log(gap, engine, ngc, gc_ms, raises)
    items = @lf.map do |k, (n, secs, det)|
      d = det ? ", #{{ imagenes: 'última ', datos: 'último ', setup: 'mapa ' }[k]}#{short(det.to_s, 60)}" : ""
      [secs, format("%s %d (%.0f ms%s)", LF_NAMES[k] || k, n, secs * 1000, d)]
    end
    # En la web Ruby no puede medir cuánto tarda el GC (GC.stat(:time) queda en 0): entonces solo cuántas veces
    gct = gc_ms > 0 ? format("limpieza de memoria de Ruby (GC) %d (%d ms)", ngc, gc_ms) : "limpieza de memoria de Ruby (GC) #{ngc}"
    items << [gc_ms / 1000.0, gct] if ngc > 0
    items << [0, "excepciones #{raises}"] if raises > 0
    items = items.sort_by { |x| -x[0] }.map { |x| x[1] }
    scene = ($scene ? $scene.class.name : "sin escena") rescue "?"
    what = items.empty? ? "nada de lo que se mide (Ruby del juego)" : items.first(9).join(" · ")
    more = @lf_skip > 0 ? " · (+#{@lf_skip} tirones sin anotar)" : ""
    @lf_skip = 0
    log(format("tirón de %.0f ms en %s (motor %.0f ms): %s%s", gap * 1000, scene, engine * 1000, what, more))
  end

  def self.lf_timed(klass, meth, key, detail = nil)
    wrap(klass, meth, "lf") do |orig, args, blk|
      t = AnilWeb.wall
      begin
        __send__(orig, *args, &blk)
      ensure
        AnilWeb.lf_add(key, AnilWeb.wall - t, detail && args[0])
      end
    end
  end

  def self.long_frames
    lf_timed(Game_Map, :setup, :setup, true) if defined?(Game_Map) && Game_Map.method_defined?(:setup)
    if defined?(PokemonMapFactory)
      %i[setup setMapChanged].each { |m| lf_timed(PokemonMapFactory, m, :mapas) if PokemonMapFactory.method_defined?(m) }
    end
    if defined?(Spriteset_Map)
      lf_timed(Spriteset_Map, :initialize, :spriteset)
      lf_timed(Spriteset_Map, :dispose, :spriteset_fuera) if Spriteset_Map.method_defined?(:dispose)
    end
    lf_timed(Sprite_Character, :initialize, :personajes) if defined?(Sprite_Character)
    lf_timed(Game_Event, :initialize, :eventos) if defined?(Game_Event)
    if defined?(TilemapRenderer)
      %i[add_tileset add_autotile add_extra_autotiles].each do |m|
        lf_timed(TilemapRenderer, m, :tiles) if TilemapRenderer.method_defined?(m)
      end
    end
    if defined?(Audio)
      %i[bgm_play bgs_play me_play].each do |m|
        lf_timed(Audio.singleton_class, m, :audio, true) if Audio.respond_to?(m)
      end
    end
  end
end
