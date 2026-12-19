# Genera Data/Scripts.rxdata (formato RPG Maker XP) a partir de scripts/*.rb
# y empaqueta el juego como .mkxpz (zip sin compresión).
# Uso: ruby build.rb <salida.mkxpz> [salida-para-subir.zip]
#   El 2º archivo es un .zip normal (comprimido, con una carpeta adentro), como el que sube el usuario
#   desde el iPhone: la prueba automática lo usa para probar "Elegir el .zip del juego".
# Con ANIL_TILEMAP_OFICIAL=<archivo> agrega una sección "TilemapRenderer" (antes de main) con ese archivo (el
#   oficial de Essentials v21.1, que la prueba automática baja de su repositorio) para probar los tiles
#   rápidos de la precarga. Solo para los .zip privados de la prueba: nunca para el juego publicado.
require "zlib"
require "fileutils"
require "tmpdir"

dir = File.expand_path(__dir__)
out = File.expand_path(ARGV[0] || "anil-prueba.mkxpz")
stage = File.join(Dir.mktmpdir("anil-test-game"), "game")
FileUtils.rm_rf(stage)
FileUtils.mkdir_p(File.join(stage, "Data"))

scripts = Dir[File.join(dir, "scripts", "*.rb")].sort.each_with_index.map do |path, i|
  code = File.read(path, encoding: "UTF-8")
  [i + 1, File.basename(path, ".rb"), Zlib::Deflate.deflate(code)]
end
if (oficial = ENV["ANIL_TILEMAP_OFICIAL"].to_s) != ""
  abort("ANIL_TILEMAP_OFICIAL no es para el juego que se publica") if out.include?("/dist/")
  # Antes de main y después de 0_prueba_tiles (que define Game_Map::TILE_WIDTH, como Essentials antes del dibujo)
  scripts.insert(scripts.index { |e| e[1] == "main" } || scripts.size, [0, "TilemapRenderer", Zlib::Deflate.deflate(File.binread(oficial))])
  puts "Con el TilemapRenderer oficial (#{File.size(oficial)} bytes): solo para la prueba, no se publica"
end
File.binwrite(File.join(stage, "Data", "Scripts.rxdata"), Marshal.dump(scripts))
# Plugin de prueba (propio), con el formato de Data/PluginScripts.rxdata de Essentials v21:
# [[nombre, meta, [[archivo, código comprimido], …]], …]. Prueba el socket falso, la revisión de scripts,
# un hilo con sleep y caller con argumentos.
plugin_code = <<~'RUBY'
  require 'socket'
  require 'io/wait'
  module PruebaOnline
    def self.conectar
      TCPSocket.open("servidor.invalid", 9999) { |s| s.ready? }
      "conectó (no debería)"
    rescue Errno::ECONNREFUSED => e
      "sin conexión como se esperaba (#{e.class})"
    end
  end
  # Una función de Win32API que no está imitada (la revisión de scripts la tiene que anotar)
  PRUEBA_MIDI = (Win32API.new("winmm", "midiOutGetNumDevs", "", "i") rescue nil)
  # Como Box Auto-Sort: un hilo que espera y después cambia algo (corre cuando el juego dibuja cuadros)
  $prueba_hilo = nil
  Thread.new do
    sleep(0.5)
    $prueba_hilo = "terminó"
  end
  # Como el parche RNG de Cable Club: caller con argumentos (en el motor web no los aceptaba)
  def prueba_caller_interno
    caller(1, 1).first.to_s
  end
  PRUEBA_CALLER = prueba_caller_interno
  # Como la escena de combate de Añil: File.exists? (Ruby 3.1; Ruby 3.2 lo quitó)
  PRUEBA_EXISTS = File.exists?("Game.ini")
RUBY
plugins = [["Prueba Online", { name: "Prueba Online", version: "1.0", essentials: ["21.1"] },
            [["Plugins/Prueba Online/online.rb", Zlib::Deflate.deflate(plugin_code)]]]]
File.binwrite(File.join(stage, "Data", "PluginScripts.rxdata"), Marshal.dump(plugins))
# Datos grandes propios (~2 MB, como un .rxdata de animaciones) para medir load_data en el motor web
big = (1..40_000).map { |i| [i, "animación #{i}", [i % 7, i % 13, i * 0.5], { "x" => i % 255 }] }
File.binwrite(File.join(stage, "Data", "PruebaGrande.rxdata"), Marshal.dump(big))
FileUtils.cp(File.join(dir, "Game.ini"), stage)
# Como Añil/Essentials: con mkxp.json propio (sin modo de compatibilidad Ruby 1.8)
FileUtils.cp(File.join(dir, "mkxp.json"), stage)

# Sonido propio generado acá (onda senoidal, sin copyright) para probar el audio.
def write_beep(path, freq, secs, rate = 22050)
  n = (secs * rate).to_i
  samples = (0...n).map do |i|
    env = [1.0, (n - i) / (rate * 0.03)].min # fade-out corto, evita el "click"
    (Math.sin(2 * Math::PI * freq * i / rate) * 12000 * env).round
  end
  data = samples.pack("s<*")
  header = ["RIFF", 36 + data.bytesize, "WAVE", "fmt ", 16, 1, 1, rate, rate * 2, 2, 16, "data", data.bytesize]
    .pack("a4Va4a4VvvVVvva4V")
  FileUtils.mkdir_p(File.dirname(path))
  File.binwrite(path, header + data)
end
write_beep(File.join(stage, "Audio", "SE", "guardar.wav"), 880, 0.15)
write_beep(File.join(stage, "Audio", "SE", "cargar.wav"), 440, 0.15)

FileUtils.rm_f(out)
Dir.chdir(stage) { system("zip", "-0", "-r", "-X", out, ".", exception: true) }
puts "OK: #{out} (#{File.size(out)} bytes, #{scripts.size} script(s))"

if ARGV[1]
  upload = File.expand_path(ARGV[1])
  FileUtils.rm_f(upload)
  parent = File.dirname(stage)
  FileUtils.mv(stage, File.join(parent, "Anil Prueba"))
  # Un .exe falso para verificar que la página lo saltea (no hace falta en el navegador)
  File.binwrite(File.join(parent, "Anil Prueba", "Game.exe"), "MZ")
  Dir.chdir(parent) { system("zip", "-r", "-X", upload, "Anil Prueba", exception: true) }
  puts "OK: #{upload} (#{File.size(upload)} bytes)"
end
