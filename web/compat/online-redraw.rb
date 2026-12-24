# ---------------------------------------------------------------------------------------------
# AÑIL ONLINE — dibujar todo otra vez. El navegador le puede cortar los gráficos al juego (sobre todo en el celular, al volver de
# otra app) y devolvérselos vacíos. El motor vuelve a cargar solo las imágenes que salen de un archivo; lo que el juego armó
# mientras se jugaba (el mapa, los recuadros, los textos, los disfraces…) queda en blanco. La página avisa cuando volvieron
# ("L\tB") y acá el mapa se arma de nuevo entero, como después de un combate, y se repasa lo que está en la pantalla. En un menú
# puede faltar algo hasta que se lo cierra: la página lo explica ("»b").
# ---------------------------------------------------------------------------------------------
module AnilOnline
  module Redraw
    # Lo que se vuelve a escribir con «refresh»: los datos y los menús de un combate, el equipo, las cajas, las partidas
    PARTS = %w[Battle::Scene::PokemonDataBox Battle::Scene::SafariDataBox Battle::Scene::AbilitySplashBar Battle::Scene::MenuBase
               PokemonPartyPanel PokemonBagPartyPanel PokemonBoxSprite PokemonBoxPartySprite PokemonLoadPanel].freeze
    # Las pantallas que saben escribir otra vez lo suyo
    PAGE = ->(s) { s.drawPage(s.instance_variable_get(:@page)) }
    SCREENS = {
      "PokemonBag_Scene" => :pbRefresh.to_proc, "PokemonMart_Scene" => :pbRefresh.to_proc, "PokemonPokedex_Scene" => :pbRefresh.to_proc,
      "PokemonPokedexInfo_Scene" => PAGE, "PokemonSummary_Scene" => PAGE,
      "PokemonTrainerCard_Scene" => ->(s) { s.instance_variable_get(:@front) ? s.pbDrawTrainerCardFront : s.pbDrawTrainerCardBack },
      "PokemonStorageScene" => ->(_s) {} # (al mover el cursor)
    }.freeze

    class << self
      def asked
        AnilOnline.log("los gráficos volvieron: se dibuja todo otra vez")
        AnilWeb.forget_pictures
        @map = true
        each("DeluxeBitmapWrapper") { |b| pokemon(b) }
        each("SpriteWindow") { |w| window(w) }
        PARTS.each { |name| each(name) { |s| part(s) } }
        each("AnilOnline::Notice", &:draw)
        # El menú de pausa se cierra y se vuelve a abrir en la misma opción
        each("DP_PauseMenu") do |m|
          m.instance_variable_set(:@done, true)
          $game_temp.menu_calling = true
        end
        open = SCREENS.map { |name, write| each(name, &write) }.flatten
        AnilOnline.out("b") if open.any? || AnilOnline.activity == MENU
      end

      # Antes de dibujar el mapa (Scene_Map#updateSpritesets)
      def frame(scene)
        return unless @map
        @map = false
        return unless scene.map_renderer && scene.spritesetGlobal
        scene.dispose
        AnilWeb.forget_pictures # (al soltarlo se guardaron los suyos)
        Outfit.forget_pictures
        Steps.forget_pictures
        RPG::Cache.clear
        scene.createSpritesets
      end

      private

      # Los que hay de esa clase y siguen en uso
      def each(name)
        return [] unless Object.const_defined?(name)
        list = ObjectSpace.each_object(Object.const_get(name)).select { |o| used?(o) }
        list.each do |o|
          yield o
        rescue StandardError => e
          AnilWeb.log_once("redraw:#{o.class}:#{e.class}", "online (dibujar otra vez, #{o.class}): #{e.class}: #{e.message}")
        end
      end

      def used?(o)
        return !o.disposed? if o.respond_to?(:disposed?)
        view = o.instance_variable_get(:@viewport)
        view && !view.disposed?
      end

      # Un Pokémon animado: el juego lo guarda ya cortado en cuadros
      def pokemon(b)
        file = b.instance_variable_get(:@bmp_file)
        return unless file.is_a?(String)
        frame = b.frame_idx
        b.refresh
        who = b.pokemon
        who = who.visiblePokemon if who.respond_to?(:visiblePokemon)
        if who
          b.compile_strip(who, file.include?("Back"))
          b.hue_change(who.super_shiny_hue) if who.super_shiny?
        end
        b.to_frame(frame)
      end

      # Un recuadro con texto. El de los mensajes escribe de a una letra: van todas las que ya había puesto.
      def window(w)
        dirty(w)
        w.__send__(:privRefresh, true)
        if w.is_a?(Window_AdvancedTextPokemon)
          w.instance_variable_set(:@drawncurchar, -1)
          w.instance_variable_set(:@needclear, true)
        end
        w.refresh if w.respond_to?(:refresh)
      end

      def part(s)
        dirty(s)
        s.refresh
      end

      # Que no se saltee el dibujo por creer que ya está hecho (el juego, y la mochila rápida de zz-anil-web.rb)
      def dirty(o)
        %i[@refreshBitmap @refreshBox].each { |v| o.instance_variable_set(v, true) if o.instance_variable_defined?(v) }
        %i[@anil_web_list_sig @anil_web_overlay_sig].each { |v| o.instance_variable_set(v, nil) if o.instance_variable_defined?(v) }
      end
    end
  end
end
