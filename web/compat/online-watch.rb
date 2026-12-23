# ---------------------------------------------------------------------------------------------
# AÑIL ONLINE — mirar en vivo el combate del otro (la página pega este archivo después de online-duel.rb).
#
# No se repite el combate, sino lo que muestra. En el teléfono del que pelea, cada cosa que el combate le pide a su pantalla
# (un mensaje, una animación, la barra de vida que baja…) se manda junto con lo que cambió del combate desde la anterior. En
# el del que mira hay un combate de adorno, que no decide nada: copia esos cambios y le pide lo mismo a su propia pantalla.
# El que pelea no espera nunca al que mira, y al que mira no le cambia nada en su partida.
#
# Se entra hablándole al otro mientras pelea, o con el botón 👁 de la página (se ve solo mientras hay algo para mirar).
#
# Mensajes: W <tipo> …
#   open <combate> <1 si es importante> <contra quién>     hay un combate que se puede mirar (se repite en cada encuentro)
#   shut <combate>                                          terminó
#   ask  <combate> <mirada>                                 quiero mirar (el número de la mirada lo pone el que mira)
#   x <mirada> <número> <parte> <partes> <texto>            un paso, numerado y en orden (ver Duo::Link)
#   r <mirada> <último>                                     después de un corte: seguí desde acá
#   k <mirada> <último>                                     hasta acá ya lo vi: no hace falta que lo guardes
#   bye <mirada>                                            no se sigue
# Pasos: [tipo, hora del que pelea en ms, qué cambió del combate, …]
#   :all, …, quiénes pelean                        el combate entero (el primero)
#   :do, …, método, datos                          un pedido a la pantalla (los de SHOWN)
#   :ask, …, texto                                 el juego le preguntó algo al que pelea
#   :menu, …, cuál                                 está ocupado con otra cosa (las de MENUS)
#   :hear, …, tipo, nombre, volumen, tono          un sonido
#   :end                                           se terminó
# ---------------------------------------------------------------------------------------------
module AnilOnline
  module Watch
    KEEP_CLICK = 30 # s que se recuerda el toque del 👁, hasta que el jugador quede libre en el mapa
    NEWS = 7 # s que se ve el cartel de un combate importante
    BANNER = 3.5 # s que se ve un cartel sobre el combate
    ASK_EVERY = 3 # s entre un pedido para mirar y su repetición
    ASKS = 6 # pedidos del combate entero antes de darse por vencido
    ERRORS = 5
    BEHIND = 1200 # pasos sin confirmar: el que mira ya no está
    ACK_EVERY = 40 # pasos
    JUMP = 12 # s de atraso: se saltea hasta el último turno
    ALONE_FOR = 90 # s sin conexión antes de dejar de mirar
    FASTEST = 4 # cuántas veces más rápido se muestra, como mucho, para alcanzar al que pelea
    STEP = 0.045 # s que avanza una animación en cada cuadro, como mucho: van a 20 por segundo, y el último acomoda a los Pokémon
    PAGE = 1.5 # s en cada página de un texto de más de dos renglones
    FADE = 0.4 # s
    TRAINER = :"@trainer" # [TRAINER, lado, cuál]
    BOSS = 45 # interruptor del juego: barra de vida de los jefes

    # Lo que el combate le pide a la pantalla, y que en la del que mira se hace igual
    SHOWN = %i[
      pbDisplayMessage pbDisplay pbDisplayPausedMessage pbBeginCommandPhase pbBeginAttackPhase
      pbShowPartyLineup pbShowOpponent pbSendOutBattlers pbRecall pbChangePokemon pbSwapBattlerSprites
      pbRefresh pbRefreshOne pbRefreshEverything pbRefreshStyle pbFlashRefresh pbFlashBlackRefresh pbPauseScene
      pbDamageAnimation pbHitAndHPLossAnimation pbHPChanged pbFaintBattler pbBattlerFlee pbEXPBar pbLevelUp
      pbAnimation pbCommonAnimation pbItemUseAnimation pbAnimateSubstitute pbUpdateSubstituteSprite
      pbShowMegaEvolution pbShowPrimalReversion pbArceusTransform pbRevertBattlerStart pbRevertBattlerEnd
      pbShowAbilitySplash pbHideAbilitySplash pbReplaceAbilitySplash
      pbThrow pbThrowSuccess pbThrowAndDeflect pbHideCaptureBall
      pbStartContinuousWeather pbStopContinuousWeather pbCreateBackdropSprites pbUpdateHazardSprites pbDeleteHazardSprites
      pbSetFieldBackground pbDeleteField pbSetTrickRoomBackground pbDeleteTrickRoomBackground
      pbStartSpeech pbForceEndSpeech pbShowSpeaker pbHideSpeaker pbUpdateSpeaker pbUpdateSpeakerSprite
      pbShowSpeakerWindows pbHideSpeakerWindows pbUpdateSpeakerWindows pbToggleDataboxes pbToggleBlackBars pbHideDatabox
      pbWildBattleSuccess pbTrainerBattleSuccess
    ].freeze
    SAYS = %i[pbDisplayMessage pbDisplay pbDisplayPausedMessage].freeze
    MOVES = %i[pbAnimation pbCommonAnimation].freeze
    # Lo que el que pelea contesta o elige: el que mira solo ve la pregunta, o en qué está
    QUESTIONS = %i[pbDisplayConfirmMessage pbShowCommands].freeze
    MENUS = {
      pbCommandMenu: "está pensando qué hacer", pbFightMenu: "está pensando qué hacer", pbChooseTarget: "está pensando qué hacer",
      pbItemMenu: "está mirando la mochila", pbPartyScreen: "está mirando su equipo", pbForgetMove: "está eligiendo un movimiento",
      pbNameEntry: "está escribiendo un nombre", pbShowPokedex: "está mirando la Pokédex", evolution: "ve evolucionar a su Pokémon"
    }.freeze
    PEOPLE = %w[player_1 player_2 player_3 trainer_1 trainer_2 trainer_3].freeze
    BACKS = %w[terrain_bg trick_room_bg].freeze
    # Con esto alcanza para saber si algo de un Pokémon cambió (contarlo entero lleva mucho más)
    TELLTALE = %i[
      @species @form @forced_form @name @level @exp @hp @totalhp @attack @defense @spatk @spdef @speed @status @statusCount
      @item @ability @ability_index @gender @shiny @happiness
    ].freeze

    Seen = Struct.new(:id, :big, :what, :at)

    @show = nil # el combate de este teléfono, si se puede mirar
    @seen = nil # el del otro
    @view = nil # lo que se está mirando
    @click = nil

    class Line < Duo::Link
      def tell(kind, *rest)
        Watch.tell(kind, @id, *rest)
      end

      # --- Del lado del que pelea

      # Hasta dónde lo vio el otro: lo anterior ya no hace falta
      def seen(n)
        @seen ||= 0
        n = n.clamp(@seen, @sent.size)
        (@seen...n).each { |i| @sent[i] = nil }
        @seen = n
      end

      def waiting
        @sent.size - (@seen || 0)
      end

      # ¿Se puede seguir desde ahí?
      def from?(n)
        n.between?(@seen || 0, @sent.size)
      end

      # --- Del lado del que mira

      # (de cuánto difieren los dos relojes solo se sabe el viaje más corto que hizo un mensaje)
      def receive(*)
        had = @queue.size
        super
        @queue.drop(had).each do |s|
          trip = AnilWeb.wall - s[1].to_i / 1000.0
          @trip = trip if !@trip || trip < @trip
        end
      end

      # Cuánto hace que el que pelea pasó por este paso (s)
      def since(step)
        [AnilWeb.wall - @trip - step[1].to_i / 1000.0, 0].max
      end

      # Los pasos hasta el comienzo del último turno que llegó
      def old_turns
        i = @queue.rindex { |s| s[0] == :do && s[3] == :pbBeginCommandPhase }
        i && i > 0 ? @queue.shift(i) : []
      end
    end

    class << self
      attr_reader :show, :seen, :view

      def tell(kind, *rest)
        AnilOnline.out("o", "W", kind, *rest)
      end

      def new_id
        format("%08x", rand(2**32))
      end

      # --- Mensajes (llegan en cualquier momento) ----------------------------------------------------------------

      def receive(a)
        kind, id, *rest = a
        return unless id.to_s =~ /\A\h{8}\z/
        case kind
        when "open"
          @seen = Seen.new(id, rest[0] == "1", rest[1].to_s.delete("\\\\<>")[0, 60], AnilWeb.wall) if @seen&.id != id
        when "shut"
          @seen = nil if @seen&.id == id
          @view&.shut(id)
        when "ask"
          @show&.id == id && rest[0].to_s =~ /\A\h{8}\z/ ? @show.asked(rest[0]) : tell("shut", id)
        when "k" then @show.line.seen(rest[0].to_i) if @show&.line&.id == id
        when "r" then @show ? @show.resume(id, rest[0].to_i) : tell("bye", id)
        when "x"
          l = @view&.line
          l && l.id == id && !l.over ? l.receive(*rest.first(4)) : tell("bye", id)
        when "bye"
          @show&.left(id)
          @view.line.over ||= :bye if @view&.line&.id == id
        end
      end

      # Se encontraron, o se volvieron a encontrar
      def greeted
        @show&.announce
        l = @view&.line
        tell("r", l.id, l.got) if l && !l.over
      end

      # Se cortó: si hay algo para mirar, se vuelve a anunciar cuando vuelva
      def forget
        @seen = nil
      end

      # --- El que pelea --------------------------------------------------------------------------------------------

      def stage(battle)
        @show = Show.new(battle)
        yield
      ensure
        @show&.close
        @show = nil
      end

      def song
        m = $game_system&.getPlayingBGM
        m && [m.name.to_s, m.volume.to_i, m.pitch.to_i]
      end

      # --- El que mira ---------------------------------------------------------------------------------------------

      # Hablándole al otro mientras pelea
      def offer
        name = AnilOnline.friend_name
        s = @seen or return AnilOnline.say("¡#{name} está en un combate!")
        go if pbConfirmMessage("¡#{name} está en un combate contra #{s.what}! ¿Quieres mirarlo?")
      end

      # El 👁 de la página: entra (apenas el jugador esté libre), o sale
      def clicked
        return @view.leave if @view
        return @click = nil unless @seen && !$game_temp&.in_battle
        @click = AnilWeb.wall
        banner("Apenas termines con esto vas a ver el combate de #{AnilOnline.friend_name}.") unless AnilOnline.activity == FREE
      end

      def on_map
        return unless @click
        late = AnilWeb.wall - @click > KEEP_CLICK
        @click = nil
        go unless late || !@seen
      end

      # Cartel del mapa: un combate importante que recién empieza
      def notice
        s = @seen
        return nil if !s || !s.big || @view || AnilWeb.wall - s.at > NEWS
        [s.id, "¡#{AnilOnline.friend_name} está en un combate contra #{s.what}!\nToca el ojo de arriba para mirarlo."]
      end

      # Una vez por cuadro: el botón de la página, y el cartel sobre el combate
      def tick
        now = @view ? 2 : @seen && !$game_temp&.in_battle ? 1 : 0
        AnilOnline.out("w", @button = now) if now != (@button || 0)
        banner(nil) if @banner && AnilWeb.wall > @banner_until
      end

      def banner(text)
        @banner&.dispose
        @banner = text && Notice.new(text, 100_100) # (arriba del combate)
        @banner_until = AnilWeb.wall + BANNER
      end

      def go
        s = @seen or return
        name = AnilOnline.friend_name
        return AnilOnline.say("No se puede: tienen versiones distintas de la página o del juego. Recarguen los dos la página.") unless AnilOnline.compatible?
        AnilOnline.log("mirar: pido ver el combate del otro jugador (contra #{s.what})")
        @view = View.new(s)
        r = AnilOnline.wait_for("Entrando al combate de #{name}") { @view.ready }
        AnilOnline.log("mirar: #{r}") if r != true
        return AnilOnline.say("El combate de #{name} ya terminó.") if r == :gone
        return AnilOnline.say("Se cortó la conexión con #{name}.") if r == :lost
        return if r != true
        why = @view.watch
        AnilOnline.log("mirar: terminó (#{why})")
        AnilOnline.say("Se cortó la conexión con #{name}.") if why == :lost
        AnilOnline.say("No se pudo seguir mostrando el combate de #{name}.") if why == :broken
      ensure
        @view&.close
        @view = nil
      end

      def install
        const_set(:Screen, Class.new(Battle::Scene) { include Copy })
        AnilWeb.wrap(Battle, :pbStartBattle, "mirar") do |orig, args, blk|
          alone = instance_of?(Battle) && !AnilOnline::Watch.show
          alone ? AnilOnline::Watch.stage(self) { __send__(orig, *args, &blk) } : __send__(orig, *args, &blk)
        end
        kinds = SHOWN.to_h { |m| [m, :do] }.merge(QUESTIONS.to_h { |m| [m, :ask] }, MENUS.transform_values { :menu },
                                                 pbStartBattle: :start, pbEndBattle: :finish)
        kinds.each do |m, kind|
          AnilWeb.wrap(Battle::Scene, m, "mirar") do |orig, args, blk|
            s = AnilOnline::Watch.show
            s && s.scene?(self) ? s.call(kind, m, args, blk) { |b| __send__(orig, *args, &b) } : __send__(orig, *args, &blk)
          end
        end
        # Lo que el guion de un combate hace en medio de una animación (que un jefe hable, por ejemplo)
        AnilWeb.wrap(Battle, :pbDeluxeTriggers, "mirar") do |orig, args, blk|
          s = AnilOnline::Watch.show
          s && s.battle?(self) ? s.aside { __send__(orig, *args, &blk) } : __send__(orig, *args, &blk)
        end
        # Los sonidos que hace el combate por su cuenta (los de la pantalla ya salen al repetir lo que hizo)
        { pbSEPlay: :se, pbMEPlay: :me }.each do |m, kind|
          AnilWeb.wrap(Object, m, "mirar") do |orig, args, blk|
            AnilOnline::Watch.show&.hear(kind, args)
            __send__(orig, *args, &blk)
          end
        end
        AnilWeb.wrap(PokemonEvolutionScene, :pbStartScreen, "mirar") do |orig, args, blk|
          AnilOnline::Watch.show&.busy(:evolution)
          __send__(orig, *args, &blk)
        end
      end
    end

    # --- Lo que se manda: el combate de este teléfono, para que el otro lo mire --------------------------------------
    class Show
      attr_reader :id, :line

      def initialize(battle)
        @battle = battle
        @id = Watch.new_id
        @depth = 0
        @drops = 0
        foes = battle.opponent
        wild = battle.pbParty(1).compact
        @what = foes ? foes.map(&:full_name).join(" y ") : "#{wild.map(&:speciesName).join(" y ")} salvaje#{"s" if wild.size > 1}"
        @big = foes ? foes.any? { |t| Duo::ALONE.match?(t.trainer_type.to_s) } : wild.any? { |pk| rare?(pk) }
        announce
      rescue StandardError => e
        AnilOnline.report("mirar", e)
      end

      def rare?(pk)
        pk.shiny? || pk.species_data.has_flag?("Legendary") || pk.species_data.has_flag?("Mythical")
      end

      def announce
        Watch.tell("open", @id, @big ? 1 : 0, @what) if AnilOnline.compatible?
      end

      def battle?(battle)
        @battle.equal?(battle)
      end

      def scene?(scene)
        @battle.scene.equal?(scene)
      end

      # Un pedido del combate a la pantalla. Adentro de uno puede haber otros: al otro le salen solos al repetir el de afuera.
      def call(kind, m, args, blk)
        before(kind, m, args) if @depth == 0
        @depth += 1
        begin
          yield(blk && SAYS.include?(m) ? ->(*a) { aside { blk.call(*a) } } : blk)
        ensure
          @depth -= 1
          if @depth == 0
            @look = nil
            @ready = true if kind == :start
          end
        end
      end

      # Lo que es del combate aunque pase adentro de un pedido: el sonido de un mensaje cuando se terminó de escribir, el guion
      def aside
        was = @depth
        @depth = 0
        yield
      ensure
        @depth = was
      end

      def before(kind, m, args)
        @over = true if kind == :finish # (se borra la pantalla: ya no hay nada que mirar en ella)
        return if kind == :start || kind == :finish
        choosing = kind != :do
        @look = look if choosing # (los menús esconden todo: se anota cómo estaba)
        catch_up if @asked && @ready && !speech?
        @doing = [kind, kind == :ask ? args[0].to_s : m]
        return unless @line
        return step(*@doing) if choosing
        step(:do, m, data(m, args)) unless idle?(m, args)
      rescue StandardError => e
        trouble(e)
      end

      def data(m, args)
        # (quien habla puede ser de cualquier clase: alcanza con su nombre)
        args = [args[0].name, 0] if %i[pbShowSpeakerWindows pbUpdateSpeakerWindows].include?(m) && args[0].respond_to?(:name) && !args[0].is_a?(Symbol)
        args.map { |v| plain(v) }
      end

      # El juego pide algunas cosas aunque no haya nada que mostrar
      def idle?(m, args)
        case m
        when :pbForceEndSpeech then !speech?
        when :pbHideAbilitySplash then !sprites["abilityBar_#{args[0].index % 2}"]&.visible
        when :pbAnimateSubstitute
          b = args[0].is_a?(Integer) ? @battle.battlers[args[0]] : args[0]
          !b || (b.effects[PBEffects::Substitute] == 0 && args[1] != :broken)
        else false
        end
      end

      def sprites
        @battle.scene.sprites || {}
      end

      def speech?
        @battle.scene.pbInCinematicSpeech? ? true : false
      end

      def step(kind, *data)
        return drop if @line.waiting > BEHIND
        @line.send([kind, (AnilWeb.wall * 1000).to_i, changes, *data])
      end

      def hear(kind, args)
        return unless @line && @depth == 0 && @ready
        file, volume, pitch = args
        file, volume, pitch = file.name, volume || file.volume, pitch || file.pitch if file.is_a?(RPG::AudioFile)
        step(:hear, kind, file.to_s, volume&.to_i, pitch&.to_i)
      rescue StandardError => e
        trouble(e)
      end

      def busy(what)
        step(:menu, what) if @line && @depth == 0
      rescue StandardError => e
        trouble(e)
      end

      # Un error nuestro no puede tocar el combate: se deja de mostrar (el otro vuelve a pedirlo, un par de veces)
      def trouble(e)
        AnilOnline.report("mirar", e)
        @drops += 1
        drop
      end

      # --- Quién mira ----------------------------------------------------------------------------------------------

      def asked(id)
        return if @line&.id == id || @asked == id
        return Watch.tell("shut", @id) if @drops > 2
        AnilOnline.log("mirar: el otro jugador quiere ver mi combate")
        drop
        @asked = id
        return unless @look && @ready
        catch_up # (en un menú puede tardar: se le manda ya)
        step(*@doing)
      rescue StandardError => e
        trouble(e)
      end

      # El combate entero, como está ahora
      def catch_up
        @line = Line.new(@asked, true)
        @asked = nil
        @sent = {}
        @cards = {}
        @wholes = {}
        step(:all, { me: Duo.me, mates: @battle.player.drop(1).map { |t| State.trainer(t) }.compact,
                     foes: @battle.opponent&.map { |t| State.trainer(t) } })
        Watch.banner("#{AnilOnline.friend_name} está mirando tu combate.")
      end

      def resume(id, from)
        return Watch.tell("bye", id) unless @line&.id == id && @line.from?(from)
        @line.seen(from)
        @line.resend(from)
      end

      def left(id)
        @asked = nil if @asked == id
        return unless @line&.id == id
        AnilOnline.log("mirar: el otro jugador dejó de mirar")
        @line = nil
      end

      def drop
        @line&.leave
        @line = nil
      end

      def close
        step(:end) if @line
      rescue StandardError => e
        trouble(e)
      ensure
        Watch.tell("shut", @id)
      end

      # --- Qué cambió ----------------------------------------------------------------------------------------------

      # Desde el paso anterior: { parte del combate => { variable => valor } }. Se copia solo lo que cambió: copiar todo para
      # después compararlo le costaba un cuadro entero a un teléfono.
      def changes
        b = @battle
        @news = {}
        whole("x", world)
        vary("v", b, State::BATTLE)
        vary("f", b.field)
        2.times do |side|
          vary("s#{side}", b.sides[side])
          b.pbParty(side).each_with_index { |pk, i| whole("k#{side}.#{i}", card(pk)) if pk }
        end
        b.positions.each_with_index { |x, i| vary("p#{i}", x) if x }
        b.battlers.each_with_index do |x, i|
          next unless x
          vary("b#{i}", x, x.instance_variables - State::BATTLER_NOT)
          note("b#{i}", :moves, State.moves(x))
          vary("d#{i}", x.damageState)
        end
        @news
      end

      def vary(part, obj, names = obj.instance_variables)
        names.each { |k| note(part, k, obj.instance_variable_get(k)) }
      end

      def whole(part, h)
        return if @wholes[part].equal?(h)
        @wholes[part] = h
        h.each { |k, v| note(part, k, v) }
      end

      def note(part, k, v)
        was = @sent[part] ||= {}
        old = was[k]
        return if old.nil? ? v.nil? && was.key?(k) : old == v
        v = plain(v)
        return if old == v && was.key?(k)
        was[k] = v
        (@news[part] ||= {})[k] = v
      end

      # Un Pokémon del equipo (el mismo dato de antes, si no le cambió nada)
      def card(pk)
        old = @cards[pk.object_id]
        return old[1] if old && old[0] == telltale(pk)
        h = State.pokemon(pk, old && old[1][:@species] == pk.species ? old[1][:own] : nil)
        @cards[pk.object_id] = [telltale(pk), h] # (contarlo calcula lo que faltaba: la señal se toma después)
        h
      end

      def telltale(pk)
        TELLTALE.map { |k| pk.instance_variable_get(k) }.concat(pk.moves.flat_map { |m| [m.id, m.pp, m.ppup] })
      end

      # Lo que no es del combate, pero se ve o se oye
      def world
        { song: Watch.song, speed: defined?(SPEEDUP_STAGES) ? SPEEDUP_STAGES[$GameSpeed.to_i].to_f : 1.0,
          anims: @battle.showAnims ? true : false, boss: $game_switches[BOSS] ? true : false, look: @over ? nil : @look || look }
      end

      # Qué se ve: de cada luchador [su dibujo, si está bajo tierra o en el aire, su recuadro, si va a cambiar de forma, su
      # sombra]; las personas; de qué lados están las Poké Balls de los equipos; y los fondos del terreno y del Espacio Raro
      def look
        s = sprites
        mons = @battle.battlers.each_index.map do |i|
          x = s["pokemon_#{i}"]
          x && [x.visible, s["dataBox_#{i}"]&.visible, x.prepare_mosaic, s["shadow_#{i}"]&.visible].map { |v| v ? true : false }.insert(1, x.vanishMode.to_i)
        end
        [mons, PEOPLE.select { |k| s[k]&.visible }, [0, 1].select { |side| s["partyBar_#{side}"]&.visible || lining_up?(side) },
         BACKS.select { |k| s[k]&.visible && s[k].opacity > 0 }]
      end

      # (la animación con que aparecen las Poké Balls corre mientras se muestra lo que sigue)
      def lining_up?(side)
        @battle.scene.instance_variable_get(:@animations).to_a.any? do |a|
          a.is_a?(Battle::Scene::Animation::LineupAppear) && a.instance_variable_get(:@side) == side
        end
      end

      def plain(v)
        case v
        when Trainer
          [@battle.player, @battle.opponent].each_with_index do |people, side|
            i = people&.index { |t| t.equal?(v) }
            return [TRAINER, side, i] if i
          end
          State::UNKNOWN
        when Array then v.map { |e| plain(e) }
        when String then v.dup
        when Pokemon, Battle::Battler, Hash then State.plain(v, @battle)
        else v.class.name.to_s.start_with?("GameData::") ? v.id : State.plain(v, @battle)
        end
      end
    end

    # --- La pantalla del que mira: la del juego, sin nada que decidir ------------------------------------------------
    module Copy
      attr_accessor :view

      # (la presentación ya pasó)
      def pbBattleIntroAnimation
      end

      def pbGraphicsUpdate
        view.keep_pace
        super
      end

      def pbInputUpdate
        super
        view.leave if Input.trigger?(Input::BACK)
      end

      def message
        @sprites["messageWindow"]
      end

      # Los mensajes duran lo que duraron allá: se cierran cuando llega lo que sigue
      def pbDisplayMessage(msg, brief = false)
        pbWaitMessage
        write(msg)
        brief ? @briefMessage = true : hold(Battle::Scene::MESSAGE_PAUSE_TIME)
      end

      def pbDisplay(msg, brief = false)
        pbDisplayMessage(msg, brief)
      end

      def pbDisplayPausedMessage(msg)
        pbWaitMessage
        write(msg)
        hold(@battleEnd ? nil : Battle::Scene::MESSAGE_PAUSE_TIME * 3)
      end

      def write(msg)
        pbShowWindow(Battle::Scene::MESSAGE_BOX)
        message.setText(msg.to_s)
        loop do
          talk
          break unless message.busy?
          message.skipAhead if view.hurry?
        end
      end

      # Un cuadro con un texto a medio escribir. Los de más de dos renglones esperan un toque en cada página: acá pasan solos.
      def talk
        pbUpdate(message)
        return @page = nil unless message.pausing?
        @page ||= System.uptime
        message.resume if view.next? || System.uptime - @page >= PAGE
      end

      # (sin tiempo: hasta que siga el combate)
      def hold(time)
        from = System.uptime
        pbUpdate(message) until view.next? || (time && System.uptime - from >= time)
        message.text = ""
        message.visible = false
      end

      # Las ventanas al subir de nivel
      def pbTopRightWindow(text, _scene = nil)
        w = Window_AdvancedTextPokemon.new(text)
        w.width = 198
        w.x = Graphics.width - w.width
        w.y = 0
        w.z = 99_999
        pbPlayDecisionSE
        from = System.uptime
        until System.uptime - from >= (view.next? ? 1.2 : 4)
          pbUpdate
          w.update
        end
        w.dispose
      end

      # Lo que se ve mientras no llega nada: en qué está el que pelea, o qué le preguntaron (nil: nada)
      def note(text, slow = false)
        return if text == @note
        @briefMessage = false
        pbShowWindow(Battle::Scene::MESSAGE_BOX)
        message.letterbyletter = slow
        message.setText(text.to_s)
        message.letterbyletter = true
        message.visible = false unless text
        @note = text
      end
    end

    # --- Lo que se recibe: el combate del otro teléfono, para mirarlo ------------------------------------------------
    class View
      attr_reader :line

      def initialize(seen)
        @id = seen.id
        @asks = 0
        @errors = 0
        @speed = 1.0
        @late = 0.0
        ask
      end

      # Que manden el combate entero (la primera vez, o porque allá ya no pueden seguir desde donde quedamos)
      def ask
        @line = Line.new(Watch.new_id, false)
        @now = {}
        @asked_at = 0
        @asks += 1
      end

      def request
        return if AnilWeb.wall - @asked_at < ASK_EVERY || !AnilOnline.connected? || !AnilOnline.compatible?
        @asked_at = AnilWeb.wall
        Watch.tell("ask", @id, @line.id)
      end

      def shut(id)
        @gone = true if id == @id
      end

      # Antes de entrar: ¿ya llegó? (:gone, :lost: no va a llegar)
      def ready
        return (@first = @line.shift) && true if @line.first
        return :gone if @gone || @asks > ASKS
        return :lost unless AnilOnline.connected?
        ask if @line.over
        request
        nil
      end

      def leave
        @leaving = true
      end

      # --- El combate de adorno --------------------------------------------------------------------------------------

      # Devuelve por qué terminó
      def watch
        kind, _at, news, head = @first
        raise Code::Bad, "el combate no empieza por el principio" unless kind == :all && head.is_a?(Hash)
        Duo.full_levels do
          b = build(news, head)
          guarded(news["x"]) do
            pbBattleAnimation(song(news["x"][:song]), 0, []) { pbSceneStandby { play(b) } }
          end
        end
        Input.update
        @why
      rescue StandardError => e
        AnilOnline.report("mirar", e)
        :broken
      end

      # Nada de esto queda en la partida del que mira
      def guarded(x)
        next_ones = %i[nextBattleBGM nextBattleVictoryBGM nextBattleCaptureME nextBattleBack].to_h { |m| [m, $PokemonGlobal.__send__(m)] }
        switches = $game_switches.instance_variable_get(:@data)
        boss = switches[BOSS]
        speed, toggle = $GameSpeed, $CanToggle
        Duel.untouched do
          switches[BOSS] = x[:boss] == true
          steady { $GameSpeed = 0 } # (el ritmo lo lleva keep_pace)
          $CanToggle = false
          yield
        end
      ensure
        switches[BOSS] = boss if switches
        next_ones&.each { |m, v| $PokemonGlobal.__send__(:"#{m}=", v) }
        steady { $GameSpeed = speed }
        $CanToggle = toggle
      end

      def song(m)
        m.is_a?(Array) && file?(m[0]) ? RPG::AudioFile.new(m[0], m[1].to_i, m[2].to_i) : nil
      end

      def file?(name)
        name.is_a?(String) && !name.empty? && name !~ /\.\.|[\\:\0]/
      end

      def build(news, head)
        @screen = Watch::Screen.new
        @screen.view = self
        teams = [0, 1].map { |side| team(news, side) }
        us = [Duo.named(State.new_trainer(head[:me]), head[:me][:name]), *head[:mates].map { |h| State.new_trainer(h) }]
        foes = head[:foes]&.map { |h| State.new_trainer(h) }
        b = @battle = Battle.new(@screen, *teams, us, foes)
        b.define_singleton_method(:pbDeluxeTriggers) { |*| } # (el guion lo sigue el teléfono del que pelea)
        %i[@party1starts @party2starts @sideSizes].each { |k| b.instance_variable_set(k, news["v"][k]) if news["v"][k].is_a?(Array) }
        [[us, teams[0], b.party1starts], [foes, teams[1], b.party2starts]].each do |people, all, from|
          people&.each_with_index { |t, i| t.party = all[from[i].to_i...(from[i + 1] || all.size)] || [] }
        end
        news.each_key do |k|
          (b.battlers[$1.to_i] = Battle::Battler.new(b, $1.to_i)) && b.pbClearChoice($1.to_i) if k =~ /\Ab([0-5])\z/
          b.positions[$1.to_i] = Battle::ActivePosition.new if k =~ /\Ap([0-5])\z/
        end
        learn(news)
        b
      end

      def team(news, side)
        list = []
        list << State.new_pokemon(news["k#{side}.#{list.size}"]) while news["k#{side}.#{list.size}"]
        raise Code::Bad, "equipo" if list.empty?
        list
      end

      # Lo que cambió allá, acá
      def learn(news)
        return unless news.is_a?(Hash)
        b = @battle
        news.each { |k, h| (@now[k] ||= {}).merge!(h) }
        news.each_key do |k|
          next unless k =~ /\Ak([01])\.(\d{1,2})\z/
          side, i = $1.to_i, $2.to_i
          party = b.pbParty(side)
          party[i] ? State.fill_pokemon(party[i], @now[k]) : (party << State.new_pokemon(@now[k]) if i == party.size)
        end
        State.fill_rules(b, { vars: news["v"] || {}, field: news["f"] || {}, sides: [news["s0"] || {}, news["s1"] || {}] })
        b.positions.each_index { |i| State.fill(b.positions[i], news["p#{i}"], b, []) if b.positions[i] && news["p#{i}"] }
        b.battlers.each_index do |i|
          next unless (x = b.battlers[i])
          State.fill_battler(x, @now["b#{i}"], b) if news["b#{i}"]
          State.fill(x.damageState, news["d#{i}"], b, []) if news["d#{i}"]
        end
        around(news["x"]) if news["x"]
      end

      def around(x)
        @speed = x[:speed].to_f.clamp(1, 4) if x[:speed]
        @look = x[:look] if x[:look].is_a?(Array)
        @battle.showAnims = x[:anims] == true if x.key?(:anims)
        $game_switches.instance_variable_get(:@data)[BOSS] = x[:boss] == true if x.key?(:boss)
        m = song(x[:song]) if @open && x[:song] != Watch.song
        pbBGMPlay(m) if m
      end

      # --- Mirar -----------------------------------------------------------------------------------------------------

      def play(b)
        @screen.pbStartBattle(b)
        @open = true
        enter
        Watch.banner("Estás mirando el combate de #{AnilOnline.friend_name}. (B: salir)")
        until @why
          @line.first ? go_on : idle
          @why ||= :left if @leaving && leave?
        end
        @line.leave unless @line.over
      ensure
        close
      end

      def go_on
        catch_up if late > JUMP
        s = @line.shift
        @late = @line.since(s)
        Watch.tell("k", @line.id, @line.got) if @line.got % ACK_EVERY == 0
        perform(*s)
      rescue StandardError => e
        AnilOnline.report("mirar", e)
        return @why = :broken if (@errors += 1) > ERRORS
        settle
      end

      def perform(kind, _at, news, *data)
        learn(news)
        @doing = kind == :menu ? "#{AnilOnline.friend_name} #{MENUS[data[0]] || 'está eligiendo'}..." : kind == :ask ? data[0].to_s : nil
        return if @doing # (se muestra mientras no llegue otra cosa)
        return @why = :over if kind == :end
        @screen.note(nil)
        return settle if kind == :all
        straighten
        kind == :hear ? hear(*data) : ask_screen(*data)
      end

      def hear(kind, file, volume = nil, pitch = nil)
        return unless file?(file)
        kind == :me ? pbMEPlay(file, volume, pitch) : pbSEPlay(file, volume, pitch)
      end

      def ask_screen(m, args)
        return unless SHOWN.include?(m) && args.is_a?(Array)
        return if MOVES.include?(m) && $PokemonSystem.battlescene != 0 # (acá se sacaron las animaciones)
        args = args.map { |v| real(v) }
        args[1] ||= @battle.battlers[args[0].is_a?(Integer) ? args[0] : args[0].index].visiblePokemon if m == :pbChangePokemon
        @moving = MOVES.include?(m)
        @screen.__send__(m, *args)
      ensure
        @moving = false
      end

      def real(v)
        return v == State::UNKNOWN ? nil : State.real(v, @battle) unless v.is_a?(Array)
        return (v[1] == 0 ? @battle.player : @battle.opponent)&.at(v[2].to_i) if v[0] == TRAINER
        return State.real(v, @battle) if [State::POKEMON, State::BATTLER].include?(v[0])
        v.map { |e| real(e) }
      end

      # No llegó nada nuevo: se espera. Con la conexión cortada, también (con B se sale).
      def idle
        return @why = :over if @gone
        return @why = :broken if @asks > ASKS
        ask if @line.over && AnilOnline.connected?
        request if @line.got == 0
        @cut = AnilOnline.connected? ? nil : @cut || AnilWeb.wall
        cut = @cut ? AnilWeb.wall - @cut : 0
        return @why = :lost if cut > ALONE_FOR
        cut > 1 ? @screen.note("Se cortó la conexión. Esperando a #{AnilOnline.friend_name}...") : @screen.note(@doing, true)
        @screen.talk
      end

      def leave?
        @screen.note(nil)
        r = @screen.pbShowCommands("¿Dejar de mirar?", ["Seguir mirando", "Dejar de mirar"], 0) == 1
        @leaving = false
        r
      end

      # --- La pantalla ---------------------------------------------------------------------------------------------

      def enter
        v = @screen.viewport
        v.color = Color.new(0, 0, 0, 255)
        settle
        from = System.uptime
        while (a = 255 - 255 * (System.uptime - from) / FADE) > 0
          v.color = Color.new(0, 0, 0, a)
          @screen.pbUpdate
        end
        v.color = Color.new(0, 0, 0, 0)
      end

      # Todo como está allá, de una vez (al entrar, o después de saltear una parte)
      def settle
        @screen.pbForceEndSpeech
        s = @screen.sprites
        2.times do |side|
          bars = ["abilityBar_#{side}", "partyBar_#{side}", *Battle::Scene::NUM_BALLS.times.map { |i| "partyBall_#{side}_#{i}" }]
          bars.each { |k| s[k].visible = false if s[k] }
          @screen.pbShowPartyLineup(side, true) if @look && @look[2].to_a.include?(side)
        end
        @battle.battlers.each_with_index do |x, i|
          next unless x&.pokemon && (mon = s["pokemon_#{i}"])
          mon.zoom_x = mon.zoom_y = 1
          mon.opacity = 255
          mon.color = Color.new(0, 0, 0, 0)
          mon.tone = Tone.new(0, 0, 0)
          s["shadow_#{i}"].opacity = 100
          @screen.pbUpdateSubstituteSprite(i, x.effects[PBEffects::Substitute] > 0 ? :show : :hide)
          @screen.pbChangePokemon(i, x.visiblePokemon, (@look && @look[0][i] || [])[1].to_i)
          s["dataBox_#{i}"].battler = x
          s["dataBox_#{i}"].refresh
        end
        straighten
        field
      end

      # El clima, el terreno, las trampas y el Espacio Raro
      def field
        w = @battle.field.weather
        w == :None ? @screen.pbStopContinuousWeather : @screen.pbStartContinuousWeather(w)
        @screen.pbUpdateHazardSprites
        terrain, room = BACKS.map do |k|
          x = @screen.sprites[k]
          (x && x.visible && x.opacity > 0 ? true : false) != (@look ? @look[3].to_a.include?(k) : false)
        end
        @screen.pbSetFieldBackground if terrain
        @screen.pbSetTrickRoomBackground if room
      end

      # Quiénes se ven y quiénes no. Repetir las animaciones ya lo deja igual: esto corrige lo que el juego cambia por afuera.
      def straighten
        s = @screen.sprites
        mons, people = @look
        mons.to_a.each_with_index do |(shown, _vanish, box, mosaic, shade), i|
          x = s["pokemon_#{i}"]
          next if !x || shown.nil?
          s["shadow_#{i}"].refresh(x) if shown && !x.visible
          s["shadow_#{i}"].visible = shade
          x.visible = shown
          s["dataBox_#{i}"].visible = box if s["dataBox_#{i}"] && s["dataBox_#{i}"].visible != box
          x.prepare_mosaic = true if mosaic
        end
        PEOPLE.each { |k| s[k].visible = people.include?(k) if s[k] && people && s[k].visible != people.include?(k) }
      end

      def close
        return if @closed || !@open
        @closed = true
        @screen.pbEndBattle(0)
      rescue StandardError => e
        AnilOnline.report("mirar", e)
        pbDisposeSpriteHash(@screen.sprites)
      end

      # --- Al ritmo del que pelea ------------------------------------------------------------------------------------

      # ¿Ya llegó lo que sigue (o hay que salir)?
      def next?
        @line.first || @leaving || @line.over || !AnilOnline.connected? ? true : false
      end

      # Cuánto más atrás que el que pelea va lo que se ve (s), sin contar el viaje de los mensajes
      def late
        s = @line.first
        s ? [@late, @line.since(s)].max : @late
      end

      def hurry?
        late > 3 || @leaving ? true : false
      end

      # Una vez por cuadro: el que quedó atrás va más rápido hasta alcanzarlo. Se apura el reloj del juego, que es el que
      # mueve animaciones y textos (el «turbo» de Añil hace lo mismo, a saltos).
      def keep_pace
        return unless defined?(SPEEDUP_STAGES) && $SpeedDiference
        now = System.real_uptime
        dt = (now - (@paced || now)).clamp(0, 0.25)
        @paced = now
        fastest = @moving && dt > 0 ? (STEP / (dt * @speed)).clamp(1, FASTEST) : FASTEST
        faster = (1 + late * 0.5).clamp(1, fastest)
        @late = [@late - dt * (faster - 1), 0].max
        $SpeedDiference += dt * (@speed * faster - SPEEDUP_STAGES[$GameSpeed.to_i])
      end

      # Cambiar la velocidad del juego sin que su reloj pegue un salto
      def steady
        return yield unless defined?(SPEEDUP_STAGES) && $SpeedDiference
        now = System.uptime
        yield
        $SpeedDiference += now - System.uptime
      end

      # Quedó muy atrás (la página estuvo tapada, o hubo un corte largo): se saltea hasta el comienzo del último turno
      def catch_up
        old = @line.old_turns
        return if old.empty?
        AnilOnline.log("mirar: se saltean #{old.size} pasos para alcanzar al otro jugador")
        all = {}
        old.each { |s| s[2].each { |k, h| (all[k] ||= {}).merge!(h) } if s[2].is_a?(Hash) }
        @doing = nil
        @screen.note(nil)
        learn(all)
        settle
      end
    end
  end
end
