# Oscuridad de prueba (propia; no es el plugin de Añil): como la oscuridad de los mapas oscuros, un sprite con
# una máscara que se redibuja entera cuando cambia la luz: un fill_rect de toda la pantalla y, para cada luz,
# columnas de 2 píxeles con 3 tonos (cada una con su raíz cuadrada y su Color.new), con el mismo tipo de
# DarknessSprite#drawCircle(cx, cy, numfades, i, cradius, dir = 0). La precarga (laboratorio oscuro, sección 16 e)
# lo hace más rápido sin cambiar las llamadas: esta prueba compara, píxel por píxel, la máscara con el laboratorio
# y la del drawCircle original (anil_web_lab_drawCircle), y mide cuánto tarda cada una.
unless defined?(pbGetDarknessOpacity)
  def pbGetDarknessOpacity
    245
  end
end

class DarknessSprite < Sprite
  attr_accessor :luz, :antorchas, :linterna

  def initialize(viewport = nil)
    super(viewport)
    @darkness = Bitmap.new(Graphics.width, Graphics.height)
    @luz = 64
    @antorchas = []
    @linterna = nil
    @dibujada = nil
    self.bitmap = @darkness
    self.z = 99_998
  end

  def refresh
    return if @dibujada == [@luz, @antorchas, @linterna]
    @dibujada = [@luz, @antorchas.map(&:dup), @linterna]
    @darkness.clear
    return if @luz >= 320
    @darkness.fill_rect(0, 0, @darkness.width, @darkness.height, Color.new(0, 0, 0, pbGetDarknessOpacity))
    r = @luz
    luces = @antorchas.map(&:dup)
    cx = Graphics.width / 2
    cy = Graphics.height / 2
    (1..3).each do |i|
      drawCircle(cx, cy, 3, i, r)
      r = (r * 0.9).floor
      luces.each do |l|
        drawCircle(l[0], l[1], 3, i, l[2])
        l[2] = (l[2] * 0.9).floor
      end
      # linterna: medio círculo hacia donde mira (dir 2, 4, 6 u 8) y uno chico alrededor
      next if !@linterna || i > 2
      drawCircle(cx, cy + 12, 2, i, 16)
      drawCircle(cx + 40, cy + 12, 2, i, 32, @linterna)
    end
  end

  def drawCircle(cx, cy, numfades, i, cradius, dir = 0)
    return if cradius <= 0
    alfa = pbGetDarknessOpacity.to_f * (numfades - i) / numfades
    r2 = cradius * cradius
    desde = [0, cx - cradius].max
    hasta = [Graphics.width, cx + cradius].min
    (desde..hasta).step(2) do |x|
      next if dir == 4 && x > cx
      next if dir == 6 && x < cx
      resto = r2 - (x - cx) * (x - cx)
      next if resto < 0
      alto = Math.sqrt(resto).to_i
      alto += 1 if alto.odd?
      arriba = [0, cy - alto].max
      abajo = [Graphics.height, cy + alto].min
      y0 = dir == 2 ? [cy, arriba].max : arriba
      y1 = dir == 8 ? [cy, abajo].min : abajo
      @darkness.fill_rect(x, y0, 2, y1 - y0, Color.new(0, 0, 0, alfa)) if y1 > y0
    end
  end

  # Otra forma de redondear (para probar que la comparación de la precarga la detecta)
  def circulo_raro(cx, cy, numfades, i, cradius, dir = 0)
    return if cradius <= 0
    alfa = pbGetDarknessOpacity.to_f * (numfades - i) / numfades
    x = [0, cx - cradius].max
    while x <= [Graphics.width, cx + cradius].min
      alto = Math.sqrt(cradius * cradius - (x - cx) * (x - cx)).round
      arriba = [0, cy - alto].max
      abajo = [Graphics.height, cy + alto].min
      @darkness.fill_rect(x, arriba, 2, abajo - arriba, Color.new(0, 0, 0, alfa)) if abajo > arriba
      x += 2
    end
  end

  def dispose
    @darkness.dispose
    super
  end
end

module PruebaOscuro
  def self.run
    return "sin probar (oscuro=0)" unless defined?(::AnilWeb::DARK_ON) && ::AnilWeb::DARK_ON
    return "FALLA: la precarga no envolvió DarknessSprite#drawCircle" unless DarknessSprite.method_defined?(:anil_web_lab_drawCircle)
    a = DarknessSprite.new # con el laboratorio
    b = DarknessSprite.new # el drawCircle de siempre
    def b.drawCircle(*x)
      anil_web_lab_drawCircle(*x)
    end
    a.visible = b.visible = false
    estados = []
    # quieto: la respiración (7 tamaños) con 2 antorchas
    (0..6).each { |m| estados << [64 - m, [[100, 120, 80 - m], [400, 300, 80 - m]], nil] }
    # caminando: las antorchas se mueven y salen de la pantalla
    6.times { |p| estados << [61, [[100 - 40 * p, 120, 77], [400 + 50 * p, 300 + 30 * p, 77]], nil] }
    estados << [200, [[100, 120, 80]], nil] # Destello
    [2, 4, 6, 8].each { |d| estados << [64, [[30, 30, 50]], d] } # linterna, hacia los 4 lados
    estados << [320, [], nil] # sin oscuridad
    t_lab = t_orig = 0.0
    st0 = ::AnilWeb.instance_variable_get(:@dark_st).dup
    estados.each_with_index do |(luz, ant, lin), i|
      a.luz = b.luz = luz
      a.linterna = b.linterna = lin
      a.antorchas = ant.map(&:dup)
      b.antorchas = ant.map(&:dup)
      w = ::AnilWeb.wall
      a.refresh
      t_lab += ::AnilWeb.wall - w
      w = ::AnilWeb.wall
      b.refresh
      t_orig += ::AnilWeb.wall - w
      return "FALLA: la máscara #{i + 1} no es igual a la del drawCircle de siempre" unless a.bitmap.raw_data == b.bitmap.raw_data
    end
    return "FALLA: la precarga no activó la versión rápida" unless ::AnilWeb.instance_variable_get(:@dark_ok) == true
    st = ::AnilWeb.instance_variable_get(:@dark_st)
    rapidos = st[:n] - st0[:n]
    return "FALLA: no usó los círculos rápidos" unless rapidos > 50
    otro = ::AnilWeb.dark_same?(a, :circulo_raro, [256, 192, 3, 1, 64])
    return "FALLA: no notó un drawCircle distinto" if otro[0]
    # tiempo, quieto: la respiración 3 vueltas, siempre redibujando
    t_o = t_l = 0.0
    n = 0
    3.times do
      (0..6).each do |m|
        [[b, :o], [a, :l]].each do |s, k|
          s.luz = 64 - m
          s.antorchas = [[100, 120, 80 - m], [400, 300, 80 - m]]
          s.linterna = nil
          w = ::AnilWeb.wall
          s.refresh
          k == :o ? t_o += ::AnilWeb.wall - w : t_l += ::AnilWeb.wall - w
        end
        n += 1
      end
    end
    format("(%d máscaras iguales píxel por píxel, %d círculos rápidos; quieto: de siempre %.2f ms, rápido %.2f ms c/u; " \
           "en total %.0f ms → %.0f ms)", estados.size, rapidos, t_o * 1000 / n, t_l * 1000 / n, t_orig * 1000, t_lab * 1000)
  ensure
    a&.dispose
    b&.dispose
  end
end
