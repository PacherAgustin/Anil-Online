# encoding: utf-8
# zz-anil-web.rb — script de compatibilidad de Añil Web (precarga de mkxp-z).
#
# La página lo copia a <sistema>/mkxp-z/Scripts/Preload/ y lo activa con la opción del core
# "mkxp-z_preload-…". Corre ANTES de los scripts del juego y DESPUÉS de win32_wrap.rb (que viene
# con mkxp-z y ya imita parte de Win32API): por eso el nombre empieza con "zz-".
# No modifica ningún archivo del juego.
#
# Hace tres cosas:
#   1. HTTPLite falso (en el navegador el motor no tiene red): falla como "sin conexión", y los
#      juegos (actualizador, modo online) lo atrapan con `rescue`.
#   2. Más funciones de Win32API que usan los juegos de Essentials (leer Game.ini, tamaño de
#      pantalla, cuadros de mensaje, conversión de texto, temporizadores…).
#   3. Mide los FPS reales y los escribe en el log cada 10 s ("[anil-web] FPS …").

module AnilWeb
  VERSION = "1"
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
# 1. HTTPLite falso (sin red)
# ---------------------------------------------------------------------------------------------
unless defined?(HTTPLite)
  module HTTPLite
    def self.anil_no_network(url)
      AnilWeb.log("sin red en la versión web: se ignora #{url.to_s[0, 120]}")
      raise RuntimeError, "Sin conexión (versión web)"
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
          ((AnilWeb.now - AnilWeb::START) * 1000).to_i & 0xFFFFFFFF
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
          AnilWeb.fill(args[0], [(AnilWeb.now * 1_000_000).to_i].pack("q<"))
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
# 3. FPS reales en el log (cada 10 s)
# ---------------------------------------------------------------------------------------------
module Graphics
  class << self
    alias_method(:anil_web_update, :update) unless method_defined?(:anil_web_update)

    def update(*args)
      unless @anil_first
        @anil_first = true
        AnilWeb.log(format("primer cuadro (%.1f s desde la precarga)", AnilWeb.now - AnilWeb::START))
      end
      r = anil_web_update(*args)
      @anil_frames = (@anil_frames || 0) + 1
      t = AnilWeb.now
      @anil_t0 ||= t
      if t - @anil_t0 >= 10
        AnilWeb.log(format("FPS %.1f (objetivo %d)", @anil_frames / (t - @anil_t0), (frame_rate rescue 0)))
        @anil_frames = 0
        @anil_t0 = t
      end
      r
    end
  end
end
