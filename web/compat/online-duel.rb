# ---------------------------------------------------------------------------------------------
# AÑIL ONLINE — combates amistosos entre los dos jugadores (la página pega este archivo después de online-duo.rb).
#
# Se piden hablándole al otro (A). Pelean copias de los Pokémon de cada uno, curadas: los de verdad no cambian en nada (ni
# vida, ni objetos, ni experiencia) y, en un modo de muerte permanente, no muere ninguno. Sin mochila ni dinero.
# Los dos teléfonos corren el mismo combate a la vez, cada uno visto desde su lado: yo siempre soy el de abajo. Los dados y
# el turno a turno son los de online-duo.rb (Shared); acá está lo propio de pelear uno contra el otro.
#
# Mensajes (van con los de los combates, D <tipo> <id> …):
#   duel <id> <1 si es doble> <nivel, o 0: cada uno con el suyo>     ¿un amistoso?
#   yes  <id>  ·  no <id> <motivo>  ·  bye <id>                      se cancela
# Anotaciones: [:team, quién soy, mis Pokémon, el dado (si empiezo yo)] · y peleando, con turno y paso:
#   [:pick, resumen, órdenes] del invitado · [:turn, órdenes] del que invitó · [:sync …] · [:swap …] · [:revive …] · [:end …]
# ---------------------------------------------------------------------------------------------
module AnilOnline
  module Duel
    ANSWER_WITHIN = 4.0 # s para mostrar una invitación (si en ese rato el jugador no quedó libre, se contesta que no)
    LEVEL = 50
    Asked = Struct.new(:id, :double, :level, :at, :session, :over)

    @asked = nil # invitación recibida que falta mostrar (o que se está mostrando)
    @waiting = nil # la que se mandó

    class << self
      # --- Mensajes (llegan en cualquier momento: acá solo se anotan) ------------------------------------------

      def asked(id, rest)
        return if @asked && @asked.id == id
        if @waiting && !@waiting.accepted
          # Los dos invitaron a la vez: vale el id más chico
          return if @waiting.id < id
          @waiting.over = :crossed
        elsif @asked || Duo.link || AnilOnline.activity != FREE || !AnilOnline.compatible?
          return Duo.tell("no", id, "busy")
        end
        @asked = Asked.new(id, rest[0] == "1", rest[1].to_i == LEVEL ? LEVEL : 0, AnilWeb.wall, AnilOnline.session)
      end

      def called_off(id)
        @asked.over = true if @asked && @asked.id == id
      end

      # --- Invitar ---------------------------------------------------------------------------------------------

      def invite
        return AnilOnline.say("No tienes ningún Pokémon que pueda pelear.") if (size = fit.size) == 0
        double = false
        if size > 1
          r = pbMessage("¿Cómo quieres que sea el combate?", ["Individual", "Doble", "Cancelar"], 3)
          return if r == 2
          double = r == 1
        end
        r = pbMessage("¿Con qué nivel pelean?", ["Cada uno con el suyo", "Todos al nivel #{LEVEL}", "Cancelar"], 3)
        return if r == 2
        ask(double, r == 1 ? LEVEL : 0)
      end

      def ask(double, level)
        # Mientras yo elegía llegó la suya: vale esa (se muestra enseguida)
        return @asked.at = AnilWeb.wall if @asked && !@asked.over && @asked.session == AnilOnline.session
        AnilOnline.doing = BATTLE
        name = AnilOnline.friend_name
        l = @waiting = Duo.open(true)
        AnilOnline.introduce
        AnilOnline.log("amistoso: invité al otro jugador (#{describe(double, level)})")
        Duo.tell("duel", l.id, double ? 1 : 0, level)
        r = AnilOnline.wait_for("Esperando a que #{name} acepte") do
          next l.over if l.over
          next :lost unless AnilOnline.connected?
          next l.refused.to_sym if l.refused
          :yes if l.accepted
        end
        AnilOnline.log("amistoso: #{r}")
        return fight(l, double, level) if r == :yes
        l.leave unless l.over
        case r
        when :cancel, :crossed then nil # (crossed: se muestra enseguida la invitación del otro)
        when :lost then AnilOnline.say("Se cortó la conexión con #{name}.")
        when :tired then AnilOnline.say("#{name} no tiene ningún Pokémon que pueda pelear.")
        when :busy then AnilOnline.say("#{name} no puede atenderte ahora.")
        else AnilOnline.say("#{name} no quiere combatir ahora.")
        end
      ensure
        @waiting = nil
        Duo.close
        AnilOnline.doing = nil
      end

      # En el mapa, con el jugador libre
      def on_map
        return unless (a = @asked)
        return @asked = nil if a.over || a.session != AnilOnline.session
        return refuse(a, "busy") if AnilWeb.wall - a.at > ANSWER_WITHIN
        return refuse(a, "tired") if fit.empty?
        name = AnilOnline.friend_name
        AnilOnline.doing = BATTLE
        yes = pbConfirmMessage("#{name} te propone un combate amistoso. Pase lo que pase, tu equipo queda igual.\\1 " \
                               "Será #{describe(a.double, a.level)}. ¿Aceptas?")
        return AnilOnline.say("#{name} canceló el combate.") if a.over || a.session != AnilOnline.session
        return refuse(a, "no") unless yes
        AnilOnline.log("amistoso: acepté (#{describe(a.double, a.level)})")
        AnilOnline.introduce
        l = Duo.open(false, a.id)
        Duo.tell("yes", a.id)
        fight(l, a.double, a.level)
      ensure
        if a
          @asked = nil if @asked.equal?(a)
          Duo.close if l
          AnilOnline.doing = nil
        end
      end

      def refuse(a, why)
        @asked = nil
        Duo.tell("no", a.id, why)
      end

      def describe(double, level)
        "#{double ? 'doble' : 'individual'}, #{level > 0 ? "todos al nivel #{level}" : 'cada uno con su nivel'}"
      end

      # --- El combate --------------------------------------------------------------------------------------------

      # Los que pueden pelear: en un modo de muerte permanente, los que murieron no
      def fit
        $player.party.select { |pk| pk && !pk.egg? && !(pk.respond_to?(:perma_faint) && pk.perma_faint) }
      end

      # Copias, curadas y con el nivel elegido, contadas como datos: de lo mismo se arman acá y allá
      def team(level)
        Duo.full_levels do
          fit.map do |pk|
            c = pk.clone
            c.level = level if level > 0
            c.calc_stats
            c.heal
            h = State.pokemon(c)
            h[:own][:mortal] = false # (ni siquiera dentro del combate: acá nadie muere para siempre)
            h
          end
        end
      end

      def fight(l, double, level)
        name = AnilOnline.friend_name
        mine = team(level)
        seed = rand(2**62) if l.host
        l.send([:team, Duo.me, mine, seed])
        m = AnilOnline.wait_for("Preparando el combate", cancel: false) { l.first ? l.shift : (:gone if l.over || Duo.gone?) }
        return AnilOnline.say("#{name} no pudo empezar el combate.") unless m.is_a?(Array) && m[0] == :team
        b = prepare(l, mine, m, double, seed || m[3])
        return AnilOnline.say("No se pudo armar el combate con #{name}.") unless b
        finish(play(b), b)
      ensure
        l.leave unless l.over
      end

      def prepare(l, mine, theirs, double, seed)
        Duo.full_levels { build(l, mine, theirs, double, seed) }
      rescue StandardError => e
        AnilOnline.report("amistoso", e)
        nil
      end

      def build(l, mine, theirs, double, seed)
        teams = [mine, theirs[2]].map { |list| list.first(Settings::MAX_PARTY_SIZE).map { |h| State.new_pokemon(h) } }
        raise Code::Bad, "equipo" if teams.any? { |t| t.none?(&:able?) } || !seed.is_a?(Integer)
        foe = Duo.named(State.new_trainer(theirs[1]), theirs[1][:name])
        foe.party = teams[1]
        foe.lose_text = foe.win_text = "¡Buen combate!"
        b = const_get(:Fight).new(BattleCreationHelperMethods.create_battle_scene, *teams, [$player], [foe])
        b.items = [[]]
        $game_temp.clear_battle_rules
        { double ? "double" : "single" => nil, "canLose" => nil, "noExp" => nil, "noMoney" => nil, "weather" => :None, "terrain" => :None,
          "environment" => :None, "backdrop" => "Online" }.each { |rule, v| v ? setBattleRule(rule, v) : setBattleRule(rule) }
        BattleCreationHelperMethods.prepare_battle(b)
        b.internalBattle = false # (sin medallas, afecto, obediencia ni mochila: igual para los dos)
        b.time = 0
        b.duo_join(l, l.host ? 0 : 1, seed)
        b
      ensure
        $game_temp.clear_battle_rules
      end

      def play(b)
        outcome = 0
        untouched do
          EventHandlers.trigger(:on_start_battle)
          pbBattleAnimation(music(b), b.pbSideSize(0) > 1 ? 3 : 1, b.opponent) do
            pbSceneStandby { outcome = b.pbStartBattle }
          end
        end
        Input.update
        outcome
      rescue StandardError => e
        # (la pantalla de combate quedó a medias: se cierra el juego con el mensaje de siempre, sin tocar la partida guardada)
        AnilOnline.report("amistoso", e)
        raise Duo::Broken, "#{e.class}: #{e.message}", e.backtrace
      end

      def music(b)
        FileTest.audio_exist?("Audio/BGM/Online") ? pbStringToAudioFile("Online") : pbGetTrainerBattleBGM(b.opponent)
      end

      # Nada de lo que pase en un amistoso queda anotado en la partida: ni muertes, ni vidas, ni puntos, ni lo que cuenta para
      # evolucionar
      def untouched
        temp = %i[party_levels_before_battle party_critical_hits_dealt party_direct_damage_taken].select { |m| $game_temp.respond_to?(m) }
        temp = temp.to_h { |m| [m, $game_temp.__send__(m)] }
        global = %i[@partner @challenge_lives].to_h { |k| [k, $PokemonGlobal.instance_variable_get(k)] }
        points = defined?(POKEBATTLE_POINTS_VARIABLE) ? $game_variables[POKEBATTLE_POINTS_VARIABLE] : nil
        challenge = defined?(ChallengeModes) && ChallengeModes.on?
        ChallengeModes.toggle(false) if challenge
        $PokemonGlobal.partner = nil
        yield
      ensure
        ChallengeModes.toggle(true) if challenge
        global&.each { |k, v| $PokemonGlobal.instance_variable_set(k, v) }
        $game_variables[POKEBATTLE_POINTS_VARIABLE] = points if points
        temp&.each { |m, v| $game_temp.__send__(:"#{m}=", v) }
        slow_down
      end

      # Al terminar un combate el juego saca el turbo (si está puesto solo para combates) y además premia, hace evolucionar o
      # manda al Centro Pokémon: de un amistoso, solo lo primero
      def slow_down
        event = EventHandlers.class_variable_get(:@@events)[:on_end_battle]
        event.instance_variable_get(:@callbacks)[:stop_speedup]&.call
      rescue StandardError => e
        AnilOnline.report("turbo", e)
      end

      # Cómo terminó, y cuántos van
      def finish(outcome, b)
        name = AnilOnline.friend_name
        return AnilOnline.say("El combate quedó sin resultado.") if b.duo_off
        list = AnilOnline.saved["duels"]
        list = AnilOnline.saved["duels"] = {} unless list.is_a?(Hash)
        n = (list[(AnilOnline.friend || {})[:id].to_s] ||= [0, 0, 0])
        i = { 1 => 0, 5 => 2 }.fetch(outcome, 1)
        n[i] += 1
        text = ["¡Le ganaste a #{name}!", "#{name} ganó el combate.", "¡Fue un empate!"][i]
        AnilOnline.say("#{text}\nVan: tú #{n[0]}, #{name} #{n[1]}#{", empates #{n[2]}" if n[2] > 0}.")
      end

      def install
        const_set(:Fight, Class.new(Battle) { include Rules })
      end
    end

    # Los luchadores, para el que aceptó: se los nombra por su lugar de este lado (yo soy el 0) pero se recorren en el mismo
    # orden que en el otro teléfono. Así los dos hacen todo en el mismo orden y con los mismos dados.
    class Mirror < Array
      def [](i, *rest)
        i.is_a?(Integer) && i >= 0 && rest.empty? ? super(i ^ 1) : super
      end

      def []=(i, *rest)
        i.is_a?(Integer) && i >= 0 && rest.size == 1 ? super(i ^ 1, *rest) : super
      end

      def each_with_index
        return to_enum(:each_with_index) unless block_given?
        size.times { |k| yield at(k), k ^ 1 }
        self
      end
    end

    # Uno contra el otro: lo mío lo decido acá y lo suyo llega del otro teléfono
    module Rules
      include Duo::Shared
      attr_reader :duo_off # terminó sin resultado (el otro ya no está)

      def duo_join(link, me, seed)
        super
        @battlers = Mirror.new if me == 1
      end

      def duo_title
        "amistoso"
      end

      # En los mensajes, los lugares del campo son los del que invitó
      def duo_at(i)
        i < 0 ? i : i ^ @duo_me
      end

      def pbOwnedByPlayer?(i)
        @duo_any ? true : super
      end

      def duo_mine?(i)
        @duo_alone || i.even?
      end

      # (no hay experiencia ni dinero que repartir)
      def pbRecordBattlerAsParticipated(_battler)
      end

      def pbCalculatePriority(full = false, list = nil)
        return super unless full && @duo_me == 1
        mirror = @battlers
        @battlers = mirror.to_a # (acá el juego los recorre por número)
        begin
          super
        ensure
          @battlers = mirror
        end
      end

      # --- Hablar con el otro ------------------------------------------------------------------------------------

      def duo_name
        @opponent[0].name
      end

      def duo_without
        ["dejar el combate", "¿Dejar el combate? Quedará sin resultado.", ["Esperar", "Dejarlo"]]
      end

      def duo_leave(why)
        super
        pbDisplay("#{duo_name} ya no está.") if why == :gone
        @duo_off = true
        @decision = 3
        nil
      end

      # Allá ya terminó: se rindió (o, si acá venía distinto, vale lo de allá)
      def duo_ended(m)
        @duo_alone = true
        if m[3] == 3
          pbDisplayPaused("¡#{duo_name} se rindió!")
          @decision = 1
        else
          AnilOnline.log("⚠️ amistoso: allá terminó antes (#{m[3].inspect})")
          @decision = { 1 => 2, 2 => 1, 5 => 5 }.fetch(m[3], 3)
          @duo_off = @decision == 3
        end
        nil
      end

      # --- Turnos ------------------------------------------------------------------------------------------------

      def pbCommandPhaseLoop(mine)
        choose = -> { duo_guard { duo_quiet { super(true) } } }
        if mine
          # (las monedas que caen se cuentan solo para el jugador de cada teléfono, y acá no son de nadie)
          @field.effects[PBEffects::PayDay] = 0
          @field.effects[PBEffects::HappyHour] = false
          @duo_digest = State.digest(self, @duo_me == 1)
          @duo_moves = duo_moves(@party1, [0, 2])
          return choose.()
        end
        theirs = nil
        if @duo_me == 0
          sent = false
          while (m = duo_take(%i[pick]))
            if duo_differs?(m[3]) && !sent
              sent = true
              @duo_syncs = (@duo_syncs || 0) + 1
              duo_send(:sync, State.snapshot(self))
              next
            end
            duo_send(:turn, duo_orders)
            break theirs = m[4]
          end
        else
          loop do
            duo_send(:pick, @duo_digest, duo_orders)
            m = duo_take(%i[turn sync]) or break
            break theirs = m[3] if m[0] == :turn
            duo_guard { duo_correct(State.flip(m[3]), []) }
            @duo_digest = State.digest(self, true)
            [0, 2].each { |i| pbCancelChoice(i) if @battlers[i] }
            choose.()
            break if @decision != 0
          end
        end
        duo_obey(theirs)
      end

      def duo_orders
        now = duo_moves(@party1, [0, 2])
        [[0, 2].map { |i| duo_order(i) if @battlers[i] }, @megaEvolution[0][0], (now if now != @duo_moves)]
      end

      def duo_obey(theirs)
        orders, mega, moves = theirs
        return unless orders.is_a?(Array)
        duo_sort(@party2, [1, 3], moves)
        @megaEvolution[1][0] = mega ^ 1 if [0, 2].include?(mega) && @megaEvolution[1][0] == -1 && @battlers[mega ^ 1]
        [1, 3].each_with_index { |i, n| duo_put(i, orders[n]) if orders[n] }
      end

      # (no hay mochila)
      def duo_item?(*)
        false
      end
    end
  end
end
