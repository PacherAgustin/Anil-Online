# Genera Data/Scripts.rxdata (formato RPG Maker XP) a partir de scripts/*.rb
# y empaqueta el juego como .mkxpz (zip sin compresión).
# Uso: ruby build.rb <salida.mkxpz> [salida-para-subir.zip]
#   El 2º archivo es un .zip normal (comprimido, con una carpeta adentro), como el que sube el usuario
#   desde el iPhone: la prueba automática lo usa para probar "Elegir el .zip del juego".
# Con ANIL_TILEMAP_OFICIAL=<archivo> agrega una sección "TilemapRenderer" (antes de main) con ese archivo (el
#   oficial de Essentials v21.1, que la prueba automática baja de su repositorio) para probar los tiles
#   rápidos de la precarga. Solo para los .zip privados de la prueba: nunca para el juego publicado.
# Con ANIL_RPGCACHE_OFICIAL=<archivo>, lo mismo con el RPG_Cache oficial (tiles de eventos del laboratorio).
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
if (oficial = ENV["ANIL_RPGCACHE_OFICIAL"].to_s) != ""
  abort("ANIL_RPGCACHE_OFICIAL no es para el juego que se publica") if out.include?("/dist/")
  # RPG::Cache de Essentials v21.1 (tileEx, fromCache, setKey y BitmapWrapper): para probar los tiles de eventos
  scripts.insert(scripts.index { |e| e[1] == "main" } || scripts.size, [0, "RPG_Cache", Zlib::Deflate.deflate(File.binread(oficial))])
  puts "Con el RPG_Cache oficial (#{File.size(oficial)} bytes): solo para la prueba, no se publica"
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

# LABORATORIO: imágenes propias generadas acá (ruido de colores con transparencias) para el banco de medición
# (0_lab_banco.rb): leer de archivo contra el caché de imágenes, y que la copia del caché sea idéntica.
def write_png(path, w, h, seed)
  x = seed
  rows = (0...h).map do |j|
    line = +"\0".b
    (0...w).each do |i|
      x = (x * 1_103_515_245 + 12_345) & 0x7fffffff
      if (i / 16 + j / 16).even? # mitad ruido (comprime mal, como una foto) y mitad liso (como un dibujo)
        a = [0, 255, 128, 255, 64, 255, 200, 255][(x >> 8) & 7]
        line << [(x >> 3) & 255, (x >> 11) & 255, (x >> 19) & 255, a].pack("C4")
      else
        line << [i * 255 / w, j * 255 / h, (i + j) & 255, (i + seed) % 3 == 0 ? 160 : 255].pack("C4")
      end
    end
    line
  end
  save_png(path, w, h, rows)
end

def save_png(path, w, h, rows)
  chunk = ->(type, data) { [data.bytesize].pack("N") + type + data + [Zlib.crc32(type + data)].pack("N") }
  png = "\x89PNG\r\n\x1a\n".b + chunk.("IHDR", [w, h, 8, 6, 0, 0, 0].pack("NNCCCCC")) +
        chunk.("IDAT", Zlib::Deflate.deflate(rows.join, 6)) + chunk.("IEND", "")
  FileUtils.mkdir_p(File.dirname(path))
  File.binwrite(path, png)
end
LAB_PNGS = { "lab_chico" => [64, 64], "lab_mochila" => [512, 384], "lab_alto" => [256, 1024],
             "lab_turbo1" => [96, 32], "lab_turbo2" => [96, 32], "lab_turbo3" => [96, 32] }.freeze
LAB_PNGS.each_with_index do |(name, (w, h)), i|
  write_png(File.join(stage, "Graphics", "Pictures", "#{name}.png"), w, h, 7 + i * 31)
end

# Íconos de Pokémon como los de Essentials (dos cuadros de 64×64, uno al lado del otro), para el huevo de la pantalla de carga: una
# gota con ojos, que en el segundo cuadro se aplasta
{ "PRUEBAUNO" => [80, 160, 240], "PRUEBADOS" => [240, 120, 160] }.each do |name, color|
  rows = (0...64).map do |y|
    (0...128).inject(+"\0".b) do |line, x|
      flat = x / 64 * 6
      dx, dy = (x % 64 / 2 * 2 - 31).abs, y / 2 * 2 - 40 - flat / 2
      body = (dx / (20.0 + flat))**2 + (dy / (18.0 - flat))**2 < 1
      eye = dx.between?(7, 10) && dy.between?(-8, -3)
      line << (body ? (eye ? [20, 20, 30, 255] : color + [255]) : [0, 0, 0, 0]).pack("C4")
    end
  end
  save_png(File.join(stage, "Graphics", "Pokemon", "Icons", "#{name}.png"), 128, 64, rows)
end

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
