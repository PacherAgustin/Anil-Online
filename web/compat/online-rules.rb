# ---------------------------------------------------------------------------------------------
# AÑIL ONLINE — las mismas reglas para los dos (la página pega este archivo después de online-gyms.rb).
#
# Las reglas se eligen en la PC del cuarto (modos nuzlocke, random, monotype, dobles, inverso y sin grindeo). Cuando uno las
# elige, al otro le quedan iguales y recibe también el libro de reglas. Vale la última elección: va con su fecha y queda en la
# partida, así que si el otro no estaba conectado le llega cuando se encuentren. Al que todavía no tiene ningún Pokémon no se
# le pregunta nada; con la partida ya empezada, elige con cuáles siguen.
#
# Mensajes: B set <fecha> <reglas>   las de mi partida: con cada saludo, y al elegirlas (fecha 0: las que ya tenía)
#           B own <fecha>            sigo con las mías
# ---------------------------------------------------------------------------------------------
module AnilOnline
  module Rules
    # Opciones del modo random (de $PokemonGlobal)
    RANDOM = %w[progressive_random randomize_pokemon consistent_wild_encounters enable_random_moves prioritize_stab_in_learnset
                different_movesets_per_form banohko enable_random_tm_compat enable_random_types enable_random_evolutions
                enable_random_evolutions_similar_bst enable_random_evolutions_respect_restrictions randomize_trainers
                remember_trainer_teams randomize_trainers_items randomize_items randomize_held_items randomize_starters
                semi_random_mode ultra_random].freeze
    ABILITIES = %w[NO FULLRANDOM MAPABILITIES SAMEINEVOLUTION].freeze
    # Los que son un interruptor del juego
    SWITCHES = { "MODO_VGC" => "Modo VGC (dobles)", "MODO_INVERSO" => "Modo Inverso", "MODO_SIN_GRINDEO" => "Modo Sin Grindeo" }.freeze

    @theirs = nil # [fecha, reglas] del otro
    @news = false # hay que compararlas con las mías
    @sent = nil # fecha de las que elegí, hasta que el otro contesta

    class << self
      def install
        return unless defined?(CustomizationMenu) && defined?(ChallengeModes) && defined?(RandomizedChallenge) && defined?(MonotypeChallenge)
        Ultra.install
        @ready = AnilWeb.wrap(CustomizationMenu.singleton_class, :start, "online") do |orig, args, blk|
          was = AnilOnline::Rules.now
          r = __send__(orig, *args, &blk)
          AnilOnline::Rules.picked(was)
          r
        end
      end

      # Las reglas con las que se está jugando acá (solo datos simples: se guardan y se mandan así)
      def now
        g = $PokemonGlobal
        random = RandomizedChallenge.enabled?
        check({
          "nuzlocke" => ChallengeModes.running? || ChallengeModes.queued? ? ChallengeModes.rules.map(&:to_s) : [],
          "vidas" => g.challenge_lives, "revivir" => g.sacred_ash_count,
          "random" => random ? ["si"] + RANDOM.select { |o| g.__send__(o) } : [],
          "habilidades" => RandomizedChallenge.ability_mode.to_s, "generaciones" => RandomizedChallenge.gens,
          "monotype" => MonotypeChallenge.type.to_s,
          "modos" => SWITCHES.keys.select { |s| $game_switches[Object.const_get(s)] }
        })
      end

      # Deja solo lo que existe en el juego, siempre en el mismo orden
      def check(r)
        raise Code::Bad, "reglas" unless r.is_a?(Hash)
        some = ->(k, all) { r[k].is_a?(Array) ? all & r[k] : [] }
        int = ->(k, max) { r[k].is_a?(Integer) ? r[k].clamp(0, max) : 0 }
        nuzlocke = some.("nuzlocke", ChallengeModes::RULES.keys.map(&:to_s))
        random = some.("random", ["si"] + RANDOM)
        random = [] unless random.include?("si")
        type = r["monotype"].to_s
        {
          "nuzlocke" => nuzlocke,
          "vidas" => nuzlocke.include?("MODOVIDAS") ? int.("vidas", 100) : 0,
          "revivir" => nuzlocke.include?("MODOASISTIDO") ? int.("revivir", 3) : 0,
          "random" => random,
          "habilidades" => random.any? && ABILITIES.include?(r["habilidades"]) ? r["habilidades"] : "NO",
          "generaciones" => random.any? ? some.("generaciones", (1..9).to_a) : [],
          "monotype" => type.size.between?(1, 20) && GameData::Type.exists?(type.to_sym) ? type : "",
          "modos" => some.("modos", SWITCHES.keys)
        }
      end

      def names(r)
        l = []
        l << "Modo Nuzlocke" if r["nuzlocke"].any?
        l << "Modo Random" if r["random"].any?
        l << "UltraRandom" if r["random"].include?("ultra_random")
        l << "Modo Monotype (#{GameData::Type.get(r["monotype"].to_sym).name})" unless r["monotype"].empty?
        l + SWITCHES.values_at(*r["modos"])
      end

      # [fecha, reglas]: la última elección (acá o del otro). Si todavía no hubo ninguna, las que tiene la partida, con fecha 0
      def mine
        c = AnilOnline.saved["rules"]
        c.is_a?(Hash) ? [c["at"].to_i, check(c["set"])] : [0, now]
      end

      def keep(at, set)
        AnilOnline.saved["rules"] = { "at" => at, "set" => set }
      end

      # --- Elegir ------------------------------------------------------------------------------------------------

      # Cerró el menú de la PC: si algo cambió, es la nueva elección
      def picked(was)
        set = now
        return if set == was
        # (en `now` las vidas son las que quedan: si no las cambió, la elección sigue siendo con las del principio)
        old = mine[1]
        set["vidas"] = old["vidas"] if set["vidas"] == was["vidas"] && old["vidas"] > 0
        choose(set)
        AnilOnline.log("reglas: elegí #{names(set).join(", ")}")
        friend = Gyms.friend
        return unless AnilOnline.connected? || friend
        name = AnilOnline.connected? ? AnilOnline.friend_name : friend["name"]
        AnilOnline.say(AnilOnline.connected? ? "A #{name} le quedan las mismas reglas." : "Cuando se conecten, a #{name} le quedarán las mismas reglas.")
      rescue StandardError => e
        AnilOnline.report("reglas", e)
      end

      def choose(set)
        @sent = [Time.now.to_i, mine[0] + 1, (@theirs || [0])[0] + 1].max
        keep(@sent, set)
        tell
      end

      # --- Con el otro -------------------------------------------------------------------------------------------

      # Va detrás de cada saludo
      def tell
        return unless @ready && AnilOnline.in_game?
        @news = true
        at, set = mine
        AnilOnline.out("o", "B", "set", at, Code.pack(set))
      end

      def receive(a)
        return unless @ready
        at = a[1].to_s[/\A\d{1,12}\z/].to_i
        if a[0] == "own"
          return if @sent != at
          @sent = nil
          return AnilOnline.news("sigue con sus propias reglas")
        end
        return unless a[0] == "set"
        @theirs = [at, check(Code.unpack(a[2]))]
        @news = true
        return if @sent != at
        @sent = nil
        AnilOnline.news("ya juega con las mismas reglas")
      rescue Code::Bad => e
        AnilOnline.log("reglas: no se entendieron (#{e.message})")
      end

      def forget
        @theirs = nil
      end

      def on_map
        return unless @news && @theirs
        @news = false
        at, set = mine
        their_at, theirs = @theirs
        return if their_at < at || same?(set, theirs, at == 0 && their_at == 0)
        return if at == their_at && !mine_to_ask?(set, theirs)
        return adopt if $player.party.empty? && their_at > 0
        ask(at, set) unless AnilOnline.saved["rules_no"] == no(theirs, their_at)
      end

      # (sin elección nueva, `vidas` son las que le quedan a cada uno)
      def same?(a, b, old)
        old ? a.merge("vidas" => 0) == b.merge("vidas" => 0) : a == b
      end

      # Las dos partidas ya venían con reglas distintas, y nadie eligió después: se le pregunta a uno solo
      def mine_to_ask?(set, theirs)
        return names(set).empty? if names(set).empty? || names(theirs).empty?
        $player.id < AnilOnline.friend[:id].to_i
      end

      def ask(at, set)
        name = AnilOnline.friend_name
        AnilOnline.doing = BUSY
        their_at, theirs = @theirs
        list = names(theirs)
        about = list.empty? ? "juega sin reglas especiales" : "juega con estas reglas: #{list.join(", ")}"
        case pbMessage("#{name} #{about}. ¿Con cuáles quieren jugar los dos?", ["Con las de #{name}", "Con las mías", "Cada uno con las suyas"], 3)
        when 0 then adopt
        when 1 then choose(set)
        else
          AnilOnline.saved["rules_no"] = no(theirs, their_at)
          AnilOnline.out("o", "B", "own", their_at)
        end
      ensure
        AnilOnline.doing = nil
      end

      # Para no volver a preguntar por las mismas
      def no(theirs, their_at)
        "#{their_at} #{Zlib.crc32(Code.dump(theirs.merge("vidas" => 0)))}"
      end

      # Las del otro pasan a ser también las mías
      def adopt
        AnilOnline.doing = BUSY
        their_at, theirs = @theirs
        apply(theirs, their_at)
        keep(their_at, theirs)
        list = names(theirs)
        AnilOnline.log("reglas: las de #{AnilOnline.friend_name} (#{list.join(", ")})")
        if list.empty?
          AnilOnline.say("#{AnilOnline.friend_name} juega sin reglas especiales. Ahora tú también.")
        else
          AnilOnline.say("¡#{AnilOnline.friend_name} eligió las reglas de la partida, y valen para los dos: #{list.join(", ")}!")
          book
        end
        tell
      ensure
        AnilOnline.doing = nil
      end

      # El libro de reglas, como lo da la PC (el modo monotype no lo lleva)
      def book
        return unless has_any_custom_modes?
        unless $bag.has?(:RULEBOOK)
          pbGetKeyItem("RULEBOOK_key") if defined?(GetKeyItemScene)
          pbReceiveItem(:RULEBOOK)
        end
        pbRuleBook if pbConfirmMessage("¿Quieres leer las reglas ahora?")
      end

      # --- Ponerlas (lo mismo que hace el juego al elegirlas en la PC) ----------------------------------------------

      def apply(r, at)
        was = now
        nuzlocke(r, was, at) unless %w[nuzlocke vidas revivir].all? { |k| r[k] == was[k] }
        random(r, was) unless %w[random habilidades generaciones].all? { |k| r[k] == was[k] }
        monotype(r["monotype"]) unless r["monotype"] == was["monotype"]
        SWITCHES.each_key { |s| $game_switches[Object.const_get(s)] = r["modos"].include?(s) }
        $game_map.need_refresh = true
      end

      def nuzlocke(r, was, at)
        g = $PokemonGlobal
        return ChallengeModes.reset if r["nuzlocke"].empty?
        lives = ->(x) { x["nuzlocke"].include?("MODOVIDAS") }
        # Las vidas que ya perdí con esta misma regla, perdidas están
        kept = lives.(was) && (at == 0 || mine[1]["vidas"] == r["vidas"])
        permalocke_set_shields(lives.(r) ? r["vidas"] : -1) if lives.(r) ? !kept : lives.(was)
        g.sacred_ash_count = r["revivir"]
        g.challenge_rules = r["nuzlocke"].map(&:to_sym)
        return ChallengeModes.begin_challenge if ChallengeModes.running?
        g.challenge_encs = {} unless ChallengeModes.queued?
        g.challenge_qued = true
        # (empieza con la primera Poké Ball)
        return unless GameData::Item.keys.any? { |i| GameData::Item.get(i).is_poke_ball? && $bag.has?(i) }
        ChallengeModes.begin_challenge
      end

      def random(r, was)
        return RandomizedChallenge.disable if r["random"].empty?
        g = $PokemonGlobal
        RandomizedChallenge.enable if was["random"].empty?
        RANDOM.each { |o| g.__send__("#{o}=", r["random"].include?(o)) }
        g.random_trainer_teams = {} unless g.remember_trainer_teams
        RandomizerConfigurator.gens = r["generaciones"]
        mode = r["habilidades"].to_sym
        if RandomizedChallenge.ability_mode != mode
          RandomizerConfigurator.ability_mode = :NO
          RandomizerConfigurator.ability_mode = mode
        end
        g.randomizer_rules = RandomizerConfigurator.get_current_rules
        generate_random_starters if $player.party.empty?
      end

      # (con los tres iniciales de ese tipo, si todavía no eligió el suyo)
      def monotype(type)
        return MonotypeChallenge.disable if type.empty?
        entry = (MonotypeMenu::LISTA_RECOMENDADOS + MonotypeMenu::LISTA_NO_RECOMENDADOS).find { |e| e[1].to_s == type }
        return MonotypeMenu::MonotypeMenu_Scene.new([entry], true).__send__(:apply_selection, entry[1], entry[2]) if entry && $player.party.empty?
        $game_variables[MonotypeMenu::Config::CHOSEN_MONOTYPE] = type.to_sym
        MonotypeChallenge.type = type.to_sym
      end
    end
  end
end
