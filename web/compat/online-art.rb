# ---------------------------------------------------------------------------------------------
# AÑIL ONLINE — dibujos hechos a mano para este proyecto (art-*.txt), en texto: cada letra es un punto de un color. La página
# los dibuja con src/art.js.
# ---------------------------------------------------------------------------------------------
module AnilOnline
  module Art
    ZOOM = 2 # cada punto, de 2 × 2 (como los gráficos del juego)

    @list = {}

    class << self
      # «=nombre letra:color …» y debajo los renglones. Con «|» al final del nombre están dibujados hasta la mitad: el resto es el reflejo.
      # Con «@otro» son los renglones de ese otro dibujo, con estos colores.
      def add(text)
        rows = half = nil
        text.each_line(chomp: true) do |l|
          next if l.empty? || l.start_with?("#")
          next rows << (half ? l + l.reverse : l) unless l.start_with?("=")
          name, *colors = l[1..].split
          half = name.end_with?("|")
          like = @list[colors.shift[1..]] if colors[0]&.start_with?("@")
          rows = like ? like[1] : []
          @list[name.chomp("|")] = [(like ? like[0] : {}).merge(colors.to_h { |c| c.split(":") }), rows]
          like = nil
        end
      end

      def [](name)
        @list[name]
      end

      # Un Bitmap nuevo con el dibujo. `edge`: con un contorno de ese color por fuera.
      def bitmap(name, edge = nil)
        colors, rows = @list[name]
        pad = edge ? 1 : 0
        b = Bitmap.new((rows[0].size + 2 * pad) * ZOOM, (rows.size + 2 * pad) * ZOOM)
        rows.each_with_index { |row, y| [[-1, 0], [1, 0], [0, -1], [0, 1]].each { |dx, dy| paint(b, row, pad + dx, y + pad + dy) { edge } } } if edge
        rows.each_with_index { |row, y| paint(b, row, pad, y + pad) { |c| Color.new(*colors[c].scan(/../).map(&:hex)) } }
        b
      end

      private

      # Un renglón, de a tramos del mismo color
      def paint(b, row, x, y)
        row.scan(/([^.])(\1*)/) do
          m = $~
          b.fill_rect((x + m.begin(0)) * ZOOM, y * ZOOM, m[0].size * ZOOM, ZOOM, yield(m[1]))
        end
      end
    end
  end
end
