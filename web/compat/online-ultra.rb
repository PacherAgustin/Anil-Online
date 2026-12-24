# ---------------------------------------------------------------------------------------------
# AÑIL ONLINE — «UltraRandom» (pedido de los jugadores; la página pega este archivo antes de online-rules.rb).
#
# Una opción más del modo random, en el mismo menú de la PC: los salvajes pueden ser legendarios en cualquier ruta y desde el
# principio (el random progresivo no los deja salir hasta tener varias medallas). Solo los de las generaciones permitidas, y
# solo los que aparecen al andar, surfear, pescar…: los combates de la historia y los entrenadores quedan como estaban.
# Con la opción apagada no cambia nada.
# ---------------------------------------------------------------------------------------------
module AnilOnline
  module Ultra
    KINDS = %w[Legendary Mythical UltraBeast].freeze
    MOST = 1 / 15.0 # de cada salvaje. Con pocas generaciones es menos: la parte que son del total (5 de 151 en la primera)
    FRESH = 2.0 # s entre que el juego elige la especie y crea el Pokémon

    class << self
      def install
        PokemonGlobalMetadata.class_eval { attr_accessor :ultra_random }
        return unless defined?(RandomizerConfigurator) && RandomizerConfigurator.const_defined?(:RULES) && defined?(PokemonEncounters)
        RandomizerConfigurator::RULES[:ULTRA_RANDOM] ||= {
          name: "UltraRandom", order: 14.5, # (debajo de «Generaciones permitidas»)
          desc: "Pueden salir legendarios en cualquier ruta desde el principio, de las generaciones permitidas.",
          check: -> { AnilOnline::Ultra.on? },
          toggle: -> { $PokemonGlobal.ultra_random = !$PokemonGlobal.ultra_random }
        }
        # (al activar o desactivar el modo random, el juego vuelve a poner todas sus opciones)
        %i[initialize_random_params disable_random_params].each do |m|
          AnilWeb.wrap(PokemonGlobalMetadata, m, "online") do |orig, args, blk|
            @ultra_random = false
            __send__(orig, *args, &blk)
          end
        end
        AnilWeb.wrap(PokemonEncounters, :choose_wild_pokemon, "online") { |orig, args, blk| AnilOnline::Ultra.swap(__send__(orig, *args, &blk)) }
        AnilWeb.wrap(Object, :pbGenerateWildPokemon, "online") do |orig, args, blk|
          AnilOnline::Ultra.as_chosen(args[0]) { __send__(orig, *args, &blk) }
        end
      end

      def on?
        RandomizedChallenge.enabled? && $PokemonGlobal.ultra_random ? true : false
      end

      # [especie, nivel] que eligió el juego, o uno de los legendarios con el mismo nivel
      def swap(wild)
        return wild unless wild && on?
        list, odds = pool
        return wild if list.empty? || Random.rand >= odds # (en Añil, `rand` sin nada da 0 o 1)
        species = list.sample
        @fresh = [species, AnilWeb.wall]
        # (con «salvajes random fijos», el juego anota así a los que no tiene que volver a sortear)
        if RandomizedChallenge.consistent_wild_encounters?
          keep = $PokemonGlobal.dont_randomize
          i = keep.rindex(wild[0])
          keep.delete_at(i) if i
          keep << species
        end
        [species, wild[1]]
      end

      # Al crearlo, el juego volvería a sortear la especie
      def as_chosen(species)
        fresh = @fresh
        @fresh = nil
        return yield unless fresh && fresh[0] == species && AnilWeb.wall - fresh[1] < FRESH && on?
        paused = RandomizedChallenge.wild_paused?
        RandomizedChallenge.pause_random_species
        begin
          pk = yield
          pk.randomized = true if RandomizedChallenge.randomize_pokemon? # (con «randomizar tipos», también los suyos)
          pk
        ensure
          RandomizedChallenge.resume_random_species unless paused
        end
      end

      # [los que pueden salir, con qué probabilidad]
      def pool
        gens = RandomizedChallenge.gens
        return @pool[1, 2] if @pool && @pool[0] == gens
        all = 0
        list = []
        GameData::Species.each do |s|
          next unless RandomizedChallenge.gen_included?(s.generation) && !RandomizedChallenge::BLACKLISTED_POKEMON.include?(s.id)
          # (las otras formas no, salvo las regionales: las aves de Galar)
          next unless s.form == 0 || s.form_name.to_s =~ /galar/i
          all += 1 if s.form == 0
          list << s.id if KINDS.any? { |k| s.has_flag?(k) }
        end
        AnilOnline.log("UltraRandom: #{list.size} legendarios de #{all} especies (generaciones: #{gens.empty? ? "todas" : gens.join(", ")})")
        @pool = [gens.dup, list, [list.size / [all, 1].max.to_f, MOST].min]
        @pool[1, 2]
      end
    end
  end
end
