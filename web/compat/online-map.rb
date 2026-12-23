# ---------------------------------------------------------------------------------------------
# AÑIL ONLINE — el otro jugador en el mapa de la región (la página pega este archivo después de online-gift.rb).
#
# Vale para todas las formas de abrirlo: la de «Volar» del menú (elegir a mano a qué Centro Pokémon viajar, por ejemplo al
# más cerca del amigo), la mochila, los de las paredes… Al otro se lo ve en violeta y con su nombre, y se mueve mientras se mira.
# ---------------------------------------------------------------------------------------------
module AnilOnline
  class MapPin
    COLOR = [124, 58, 237]
    ASIDE = 12 # px: si los dos están en el mismo lugar, el otro se dibuja corrido
    TAG_H = 18

    # (refresh_fly_screen es lo último que hace el juego antes de mostrar el mapa; pbUpdate, en cada cuadro)
    def self.install
      return unless defined?(PokemonRegionMap_Scene)
      AnilWeb.wrap(PokemonRegionMap_Scene, :refresh_fly_screen, "online") do |orig, args, blk|
        r = __send__(orig, *args, &blk)
        @online_pin ||= MapPin.new(self, @viewport, @sprites, @map)
        r
      end
      AnilWeb.wrap(PokemonRegionMap_Scene, :pbUpdate, "online") do |orig, args, blk|
        @online_pin&.update
        __send__(orig, *args, &blk)
      end
    end

    # Casilla del mapa de la región donde se dibuja a alguien: [región, x, y], o nil si ese lugar no figura (la misma cuenta
    # que hace el juego con el jugador: PokemonRegionMap_Scene#pbStartScene)
    def self.square(map_id, x, y)
      place = GameData::MapMetadata.try_get(map_id)
      region, sx, sy = place&.town_map_position
      return nil unless sy
      wide, shape = place.town_map_size
      if wide.to_i > 0
        w, h = MapFactoryHelper.getMapDims(map_id)
        high = (shape.length.to_f / wide).ceil
        sx += (x * wide / w).clamp(0, wide - 1) if wide > 1 && w > 0
        sy += (y * high / h).clamp(0, high - 1) if high > 1 && h > 0
      end
      [region, sx, sy]
    end

    def initialize(scene, viewport, sprites, map)
      @scene = scene
      @map = map
      @sprites = sprites
      # (arriba del mapa y de todos los que se dibujan ahí, el jugador, los Centros Pokémon y el cursor)
      sprites.each { |key, s| s.z = key == "player" ? 3 : key =~ /point/ ? 4 : 5 if key =~ /\A(player|point\d+|cursor|mapbottom|help)\z/ }
      @icon = sprites["online_icon"] = IconSprite.new(0, 0, viewport)
      @icon.z = 1
      @tag = sprites["online_tag"] = Sprite.new(viewport)
      @tag.z = 2
      update
    end

    # En cada cuadro (si algo falla, el mapa sigue sin él)
    def update
      place unless @broken
    rescue StandardError => e
      @broken = true
      @icon.visible = @tag.visible = false
      AnilOnline.report("mapa", e)
    end

    private

    def place
      f = AnilOnline.figures[:player]
      now = f && f.map_id && [AnilOnline.friend_name, AnilOnline.friend && AnilOnline.friend[:type], f.map_id, *f.tile]
      return if now == @shown
      dress(now) if now && now[0, 2] != (@shown || [])[0, 2]
      @shown = now
      @icon.visible = @tag.visible = false
      return unless now
      spot = MapPin.square(*now[2, 3])
      spot && spot[0] == @map.id ? pin(spot[1], spot[2]) : corner(now)
    end

    # En su lugar del mapa
    def pin(sx, sy)
      write(@shown[0])
      x = @scene.point_x_to_screen_x(sx) + 16
      y = @scene.point_y_to_screen_y(sy) + 16
      me = @sprites["player"]
      x += x < Graphics.width - 60 ? ASIDE : -ASIDE if me && me.x + 16 == x && me.y + 16 == y
      @icon.ox = @icon.bitmap.width / 2
      @icon.oy = @icon.bitmap.height / 2
      @icon.x = x
      @icon.y = y
      @tag.x = (x - @tag.bitmap.width / 2).clamp(2, Graphics.width - @tag.bitmap.width - 2)
      @tag.y = y - 10 - TAG_H
      @icon.visible = @tag.visible = true
    end

    # Está en un lugar que no figura en el mapa: se dice cuál
    def corner(now)
      write("#{now[0]}: #{pbGetMapNameFromId(now[2])}")
      @tag.x = 18
      @tag.y = 36
      @tag.visible = true
    end

    # Su personaje como lo dibuja el juego en el mapa, teñido; o un círculo, si no hay dibujo
    def dress(now)
      file = now[1] && GameData::TrainerType.player_map_icon_filename(now[1])
      if file
        @icon.setBitmap(file)
        @icon.color = Color.new(*COLOR, 120)
      else
        @icon.bitmap = Bitmap.new(16, 16)
        [[Color.new(255, 255, 255), 8], [Color.new(*COLOR), 6]].each do |color, r|
          (-r...r).each { |dy| (w = Math.sqrt(r * r - (dy + 0.5)**2).round) && @icon.bitmap.fill_rect(8 - w, 8 + dy, 2 * w, 1, color) }
        end
      end
    end

    # El cartelito con el nombre
    def write(text)
      return if text == @text
      @text = text
      @tag.bitmap&.dispose
      probe = Bitmap.new(8, 8)
      AnilOnline.small_font(probe, 20)
      w = [probe.text_size(text).width + 12, Graphics.width - 40].min
      probe.dispose
      b = @tag.bitmap = Bitmap.new(w, TAG_H)
      AnilOnline.small_font(b, 20)
      b.fill_rect(1, 0, w - 2, TAG_H, Color.new(255, 255, 255))
      b.fill_rect(0, 1, w, TAG_H - 2, Color.new(255, 255, 255))
      b.fill_rect(1, 1, w - 2, TAG_H - 2, Color.new(*COLOR))
      b.draw_text(6, 0, w - 10, TAG_H, text)
    end
  end

end
