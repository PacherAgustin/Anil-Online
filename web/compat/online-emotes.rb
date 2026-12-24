# ---------------------------------------------------------------------------------------------
# AÑIL ONLINE — gestos: una cara de Pokémon (art-emotes.txt) arriba del personaje, unos segundos. Se elige en la página
# (src/emotes.js), que se la manda al otro. Si en este momento no se ve a ese personaje (está en un combate, en otro mapa, fuera
# de la pantalla) la muestra la página, en una esquina.
#   de la página: "L\tG\t<cara>" la mía, "R\tE\t<cara>" la del otro · a la página: "»r <1 si es la mía> <cara>"
# ---------------------------------------------------------------------------------------------
module AnilOnline
  module Emotes
    FRESH = 0.15 # s desde que se dibujó el mapa por última vez: si pasó más, hay otra cosa en la pantalla

    @shown = {} # :me o :player → Emote

    class << self
      def show(who, name)
        return unless Art[name]
        return AnilOnline.out("r", who == :me ? 1 : 0, name) unless @drawn_at && AnilWeb.wall - @drawn_at < FRESH && head(who)
        @shown.delete(who)&.dispose
        @shown[who] = Emote.new(name)
      end

      # Después de dibujar el mapa
      def draw
        @drawn_at = AnilWeb.wall
        @shown.each_key.to_a.each do |who|
          @shown.delete(who).dispose unless @shown[who].update(head(who))
        end
      end

      def dispose
        @shown.each_value(&:dispose)
        @shown.clear
        @drawn_at = nil
      end

      # Dónde está la cabeza en la pantalla (nada: no se lo ve)
      def head(who)
        x, y = who == :me ? mine : AnilOnline.figure_top
        [x, y] if x && x.between?(0, Graphics.width) && y.between?(24, Graphics.height)
      end

      def mine
        s = $scene.is_a?(Scene_Map) && $scene.spritesetGlobal&.playersprite
        [s.x, s.y - s.oy * s.zoom_y] if s && !s.disposed? && s.visible && s.bitmap
      end
    end

    class Emote
      TIME = 3.0
      POP = 0.18 # s: aparece creciendo, un poco de más, y al final se va

      def initialize(name)
        @since = AnilWeb.wall
        @sprite = Sprite.new(Spriteset_Map.viewport)
        @sprite.bitmap = Art.bitmap(name, Color.new(255, 255, 255))
        @sprite.ox = @sprite.bitmap.width / 2
        @sprite.oy = @sprite.bitmap.height
        @sprite.z = 2950 # (arriba del nombre)
      end

      # Devuelve si sigue
      def update(spot)
        t = AnilWeb.wall - @since
        return false if t > TIME || !spot || @sprite.disposed?
        zoom = t < POP ? 0.4 + 0.75 * t / POP : [1.15 - (t - POP), 1].max
        @sprite.zoom_x = @sprite.zoom_y = zoom
        @sprite.opacity = [255 * (TIME - t) / POP, 255].min
        @sprite.x = spot[0]
        @sprite.y = [spot[1] + 2 - 2 * ((t * 3).to_i % 2), @sprite.oy + 2].max
        true
      end

      def dispose
        return if @sprite.disposed?
        @sprite.bitmap.dispose
        @sprite.dispose
      end
    end
  end
end
