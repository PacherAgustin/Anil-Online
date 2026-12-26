# ---------------------------------------------------------------------------------------------
# AÑIL ONLINE — batallas dobles juntos (la página pega este archivo después de online-state.rb).
#
# Cuando un entrenador con 2 o más Pokémon desafía a uno y el otro está al lado, pelean los dos: cada uno maneja los suyos.
# Si no está al lado pero se lo ve en la pantalla, se lo espera (con B se pelea sin él) y a él le sale un cartel.
# Los líderes de gimnasio y la Liga no: cada uno pelea solo con ellos (de a dos les ganarían demasiado fácil).
# Los dos teléfonos corren el mismo combate a la vez, con el mismo dado: por la conexión viajan solo las decisiones. El que
# fue desafiado («el que empieza») manda: arma el combate, maneja al rival (la IA corre solo ahí) y tiene la última palabra
# si algún turno no quedó igual en los dos (se compara un resumen en cada turno y, si difiere, manda el combate entero).
#
# Mensajes: D <tipo> <id> …  (el id lo pone el que empieza)
#   ask <id> <mapa> <clave del entrenador> <nombre del entrenador>             ¿venís?
#   no  <id> <motivo>                                                           no puede
#   x   <id> <número> <parte> <partes> <texto>    una anotación (datos de online-state.rb), numerada y en orden
#   r   <id> <última recibida>                    después de un corte: «seguí desde acá»
#   bye <id>                                      no sigue en este combate (el otro sigue solo: la IA maneja a los que faltan)
# Anotaciones: [:team …] el equipo del que viene · [:start …] el combate armado · y ya peleando, con turno y paso:
#   [:pick …] órdenes del invitado · [:turn …] órdenes de todos · [:sync …] el combate entero · [:swap …] a quién saca ·
#   [:revive …] · [:exp …] cómo quedaron los suyos después de ganar experiencia · [:end …] cómo terminó
# ---------------------------------------------------------------------------------------------
module AnilOnline
  module Duo
    NEAR = 3 # casillas: «al lado»
    SCREEN = [8, 6].freeze # casillas que se ven a cada lado y hacia arriba o abajo
    ALONE = /\A(LIDER|ALTOMANDO|CAMPEON)/ # tipos de entrenador que se pelean de a uno (pedido del usuario)
    FLAT = 149 # interruptor del juego: modo «sin grindeo» (los puntos de esfuerzo no cuentan)
    PART = 3000 # letras por mensaje
    PARTS = 60
    SHOW_AFTER = 0.3 # s esperando al otro antes de avisar
    ASK_EVERY = 1.5 # s entre una invitación y su repetición
    GONE_AFTER = 15 # s sin conexión antes de darlo por perdido (antes de empezar; peleando se espera lo que haga falta)
    # Lo que hace en su evento un entrenador común, además de hablar y pelear
    PLAIN = %w[pbTrainerIntro pbNoticePlayer pbNoticePlayer2 pbTrainerEnd setBattleRule get_self].freeze
    ORDERS = %i[UseMove UseItem SwitchOut Shift Call None Run].freeze

    Asked = Struct.new(:id, :at, :key, :label)

    @link = nil # el combate (o la invitación) en curso
    @old = [] # los anteriores: el otro puede pedir que se le repita el final
    @asked = nil
    @building = nil

    class Broken < Exception; end

    # Lo que se dicen los dos sobre un combate, numerado: si se corta la conexión se sigue desde donde quedó
    class Link
      attr_reader :id, :host, :got, :who
      attr_accessor :over, :refused, :accepted, :mate, :keys

      def initialize(id, host)
        @id = id
        @host = host
        @who = (AnilOnline.friend || {})[:id]
        @sent = []
        @got = 0
        @parts = {}
        @queue = []
      end

      def send(data)
        chunks = Code.pack(data).scan(/.{1,#{PART}}/m)
        n = @sent.size + 1
        @sent << chunks.each_with_index.map { |c, i| [n, i, chunks.size, c] }
        @sent.last.each { |line| tell("x", *line) }
      end

      def resend(from)
        (@sent[from..-1] || []).each { |lines| lines.each { |line| tell("x", *line) } }
      end

      def tell(kind, *rest)
        Duo.tell(kind, @id, *rest)
      end

      def receive(n, i, of, text)
        n, i, of = [n, i, of].map(&:to_i)
        return if n <= @got || n > @got + 200 || of < 1 || of > PARTS || i < 0 || i >= of || text.to_s.size > PART
        a = (@parts[n] ||= Array.new(of))
        a[i] = text
        while (a = @parts[@got + 1]) && a.all?
          @parts.delete(@got += 1)
          v = Code.unpack(a.join)
          raise Code::Bad, "anotación" unless v.is_a?(Array) && v[0].is_a?(Symbol)
          @queue << v
        end
      rescue Code::Bad => e
        AnilOnline.log("⚠️ combate: no se entiende lo que llegó (#{e.message})")
        leave
      end

      def first
        @queue.first
      end

      def shift
        @queue.shift
      end

      def leave
        return if @over
        @over = :left
        bye
      end

      # Va con cuántos mensajes le mandé: si lo último se perdió en un corte, el otro lo pide antes de darlo por terminado
      def bye
        tell("bye", @sent.size)
      end

      # El otro se fue, después de mandar esa cantidad. Si falta algo, se le pide (contesta con eso, y otra vez «bye»)
      def told_bye(size)
        if @over || size <= @got || @asks.to_i > 8
          @over ||= :bye
        elsif !@asked_at || AnilWeb.wall - @asked_at > 1
          @asks = @asks.to_i + 1
          @asked_at = AnilWeb.wall
          tell("r", @got)
        end
      end
    end

    class << self
      attr_reader :building, :link

      def tell(kind, id, *rest)
        AnilOnline.out("o", "D", kind, id, *rest)
      end

      # --- Mensajes (llegan en cualquier momento: acá solo se anotan) ------------------------------------------

      def receive(a)
        kind, id, *rest = a
        return unless id.to_s =~ /\A\h{8}\z/
        l = [@link, *@old].compact.find { |x| x.id == id }
        case kind
        when "ask"
          return asked(id, rest) unless l
          l.over ? l.bye : l.resend(0) # (ya fui, pero no le llegó mi equipo)
        when "duel" then Duel.asked(id, rest) unless l
        when "yes" then l.accepted = true if l && l.host
        when "no" then l.refused ||= rest[0].to_s if l && l.host
        when "x"
          return tell("bye", id) unless l
          l.over ? l.bye : l.receive(*rest.first(4))
        when "r"
          return tell("bye", id) unless l
          l.resend(rest[0].to_i.clamp(0, 10_000))
          l.bye if l.over
        when "bye"
          l&.told_bye(rest[0].to_i)
          @asked = nil if @asked && @asked.id == id
          Duel.called_off(id)
        end
      end

      def open(host, id = format("%08x", rand(2**32)))
        @link = Link.new(id, host)
      end

      # Se repite cada tanto mientras el otro espera. Queda anotada hasta que este jugador esté libre y a su lado.
      def asked(id, rest)
        return if !AnilOnline.compatible? || !AnilOnline.in_game? # (recién conectados: todavía no se saludaron)
        return tell("no", id, "tired") if $player.able_pokemon_count == 0
        AnilOnline.log("combate: el otro jugador me espera (#{rest[1]})") if @asked&.id != id
        @asked = Asked.new(id, AnilWeb.wall, rest[1].to_s, rest[2].to_s.delete("\\\\<>")[0, 40])
      end

      # La invitación, si sigue en pie
      def asked!
        @asked = nil if @asked && AnilWeb.wall - @asked.at > ASK_EVERY * 3
        @asked
      end

      # Se volvieron a encontrar después de un corte
      def greeted
        return if !(l = @link) || l.over
        return l.over = :bye if l.who != AnilOnline.friend[:id]
        tell("r", l.id, l.got) unless l.host && l.got == 0 && !l.accepted # (todavía no vino: la invitación se repite sola)
      end

      # --- Antes del combate -------------------------------------------------------------------------------------

      # TrainerBattle.start_core: el bloque hace el combate del juego. Devuelve cómo terminó.
      def battle(args)
        keys = keys_for(args)
        done = keys.map { |k| beaten.delete(mark(k)) ? true : false }
        return already(keys) if done.any? && done.all?
        # Desafiaron dos a la vez (el último de args es el que esperaba) y a uno ya le ganaron: se pelea con el otro
        args = done[0] ? args.last(1) : args[0..-2] if done.any?
        keys = keys.reject.with_index { |_, i| done[i] }
        loop do
          r = offer(args, keys)
          case r
          when Link then return lead(r) { yield args }
          when Integer then return r
          when :again then next
          else return yield args
          end
        end
      end

      # Con qué se reconoce a un entrenador: mapa, evento, tipo y nombre (y el segundo, si desafiaron dos a la vez)
      def keys_for(args)
        me = pbMapInterpreterRunning? ? pbMapInterpreter.get_self : nil
        list = []
        list << [$game_map.map_id, me.id, *who(args)] if me
        other = $game_temp.waiting_trainer
        list << [$game_map.map_id, other[1], *who([other[0]])] if other
        list
      end

      def who(args)
        a = args[0]
        a = [a.trainer_type, a.name] if a.is_a?(NPCTrainer)
        a = args if a.is_a?(Symbol)
        [a[0].to_s, a[1].to_s]
      end

      # Los que venció junto al otro y todavía no lo desafiaron acá
      def beaten
        h = AnilOnline.saved["beaten"]
        h = AnilOnline.saved["beaten"] = {} unless h.is_a?(Hash)
        h.transform_keys! { |k| k.sub(/\A(\d+):\d+:/, '\1:') } # (antes se anotaba también el evento)
      end

      # Cómo se anota: mapa, tipo y nombre. El evento no: algunas escenas de la historia se disparan desde varias casillas,
      # cada una con el suyo (y en ningún mapa hay dos entrenadores distintos con el mismo tipo y nombre).
      def mark(k)
        [k[0], *k[2..3]].join(":")
      end

      # Al otro lo desafió antes, y ganaron los dos
      def already(keys)
        pbSet($game_temp.battle_rules["outcomeVar"] || 1, 1)
        $game_temp.clear_battle_rules
        %i[nextBattleBGM= nextBattleVictoryBGM= nextBattleCaptureME= nextBattleBack=].each { |m| $PokemonGlobal.__send__(m, nil) }
        AnilOnline.say("¡Ya venciste a #{keys.map { |k| k[3] }.join(" y ")} junto a #{AnilOnline.friend_name}!")
        1
      end

      def flat?
        $game_switches[FLAT] ? true : false
      end

      # Dónde está el otro, contado desde acá (también en un mapa pegado a este): [a la derecha, hacia abajo], o nil
      def away
        fig = AnilOnline.figures[:player]
        return nil unless fig&.map_id
        here = $game_map.map_id
        return nil unless fig.map_id == here || $map_factory.areConnected?(here, fig.map_id)
        $map_factory.getRelativePos(here, $game_player.x, $game_player.y, fig.map_id, *fig.tile)
      end

      def near?
        x, y = away
        x ? x.abs + y.abs <= NEAR : false
      end

      def in_sight?
        x, y = away
        x ? x.abs <= SCREEN[0] && y.abs <= SCREEN[1] : false
      end

      # ¿Este combate es para los dos? nil: no, va solo · Link: sí, con el otro · número: ya se peleó en el del otro
      def offer(args, keys)
        return nil unless AnilOnline.friend # (jugando sin sala)
        why, double, names = alone(args)
        return invite(keys, names, double) unless why
        AnilOnline.log("combate: va solo (#{why})")
        nil
      end

      # Por qué va solo; si es para los dos: [nil, si es doble, contra quiénes]
      def alone(args)
        return "ya estaba en uno cooperativo" if @link
        return "sin conexión, o con otra versión" if !AnilOnline.compatible? || AnilOnline.friend[:id] == 0
        return "el otro no está en el juego" unless AnilOnline.figures[:player]
        return "con un compañero de la historia" if $PokemonGlobal.partner
        return "sin Pokémon en condiciones" if $player.able_pokemon_count == 0
        size = $game_temp.battle_rules["size"]
        return "el juego lo pide #{size}" if size && !%w[double 2v2].include?(size)
        foes, _items, party, = TrainerBattle.generate_foes(*args)
        return "son #{foes.size} rivales" if foes.size > 2
        return "tiene un solo Pokémon" if party.count { |pk| pk && pk.able? } < 2
        return "#{foes[0].trainer_type} es individual" if foes.any? { |t| ALONE.match?(t.trainer_type.to_s) }
        double = size || foes.size == 2
        return "el otro no está cerca" unless double || in_sight?
        [nil, double, foes.map(&:full_name).join(" y ")]
      end

      # (evento, tipo y nombre)
      def label(keys)
        (keys[0] || [])[1..-1].to_a.join(":")
      end

      def invite(keys, names, double)
        l = open(true)
        l.keys = keys
        AnilOnline.doing = BUSY
        AnilOnline.log("combate: espero al otro jugador (#{label(keys)})")
        name = AnilOnline.friend_name
        sent = 0
        text = lambda do
          next "Se cortó la conexión.\nEsperando a #{name}" unless AnilOnline.connected?
          next "Esperando a #{name}" if l.got > 0
          next "#{name} está en otro combate.\nEsperando" if AnilOnline.figures[:player]&.activity == BATTLE
          next "Esperando a #{name}" if near?
          "#{"¡Es un combate doble!\n" if double}#{name} tiene que venir a tu lado"
        end
        sure = ["¿Pelear sin #{name}?", "Esperar a #{name}", "Pelear sin #{name}"]
        r = AnilOnline.wait_for(text, cancel: "pelear sin #{name}", sure: sure) do
          next :gone if l.over || gone?
          # A los dos los desafiaron a la vez (ninguno puede caminar hasta el otro): empieza el del número más chico
          next :crossed if asked! && @asked.id < l.id
          next l.refused.to_sym if l.refused
          if l.got == 0 && AnilWeb.wall - sent > ASK_EVERY
            sent = AnilWeb.wall
            tell("ask", l.id, $game_map.map_id, label(keys), names)
          end
          l.first && l.shift
        end
        return take(l, r) if r.is_a?(Array) && r[0] == :team
        l.leave
        close
        AnilOnline.log("combate: ya no lo espero (#{r.is_a?(Array) ? r[0] : r})")
        return crossed(keys) if r == :crossed
        AnilOnline.say("#{name} no tiene Pokémon en condiciones de pelear.") if r == :tired
        nil
      rescue Code::Bad => e
        AnilOnline.log("⚠️ combate: el equipo de #{name} no se entiende (#{e.message})")
        l.leave
        close
        nil
      ensure
        AnilOnline.doing = nil
      end

      # Se cortó y no vuelve (o volvió con otra versión de la página)
      def gone?
        @cut = AnilOnline.connected? ? nil : @cut || AnilWeb.wall
        return AnilWeb.wall - @cut > GONE_AFTER if @cut
        AnilOnline.friend && !AnilOnline.compatible?
      end

      # Llegó el equipo del otro
      def take(l, m)
        full_levels do
          t = State.new_trainer(m[1])
          t.party = m[2].map { |h| h && State.new_pokemon(h) }
          raise Code::Bad, "equipo" if t.party.empty? || t.party.size > Settings::MAX_PARTY_SIZE || t.party.none? { |pk| pk&.able? }
          l.mate = { trainer: named(t, m[1][:name]), items: m[3].to_a.select { |i| GameData::Item.exists?(i) } }
        end
        l
      end

      # A los dos los desafiaron a la vez: primero se pelea el del otro. Si era el mismo entrenador, ya está.
      def crossed(keys)
        a = @asked
        @asked = nil
        AnilOnline.doing = nil
        r = join(a)
        return :again unless r
        return r if r != 1
        same = keys[0] && a.key.to_s.sub(/\A\d+:/, "") == keys[0][2..3].join(":") # (el evento puede ser otro: ver mark)
        beaten.delete(mark(keys[0])) if same
        same ? r : :again
      end

      # (full_name: en vez de «Entrenador Pokémon Beto», «Beto»)
      def named(t, name)
        name = name.to_s[0, 16]
        t.define_singleton_method(:full_name) { name }
        t
      end

      # Los niveles de los demás no se recortan al tope de medallas de acá (el juego lo hace con cualquier Pokémon)
      def full_levels(on = true)
        was = $player.connecting_online
        $player.connecting_online = on
        yield
      ensure
        $player.connecting_online = was
      end

      def ring
        %i[MEGARING MEGABRACELET MEGACUFF MEGACHARM].select { |i| GameData::Item.exists?(i) && $bag.has?(i) }
      end

      def close
        @old = [@link, *@old].compact.first(4)
        @link = @building = nil
      end

      # --- El que empieza ----------------------------------------------------------------------------------------

      # El combate lo arma el juego (start_core); acá se le cambia el equipo, la clase del combate y se le cuenta al otro
      def lead(l)
        @building = l
        r = yield
        after(r)
        r
      ensure
        l.leave unless l.over || r
        close
      end

      # BattleCreationHelperMethods.set_up_player_trainers
      def line_up
        setBattleRule("double") if $game_temp.battle_rules["size"].nil?
        mate = @building.mate[:trainer]
        [[$player, mate], [[], @building.mate[:items]], $player.party + mate.party, [0, $player.party.size]]
      end

      # Battle.new
      def build(args)
        b = const_get(:Fight).new(*args)
        b.duo_join(@building, 0, rand(2**62))
        b
      end

      # BattleCreationHelperMethods.prepare_battle: con todo listo, se le manda al otro
      def announce(b)
        l = @building
        @building = nil
        script = $game_temp.battle_rules["midbattleScript"]
        script = State.simple?(State.plain(script, b)) ? State.plain(script, b) : nil
        l.send([:start, {
          seed: b.duo_seed, rules: State.rules(b), lose: b.canLose, script: script, keys: l.keys,
          foes: b.opponent.map { |t| State.trainer(t) }, items: State.plain(b.items, b),
          party: b.pbParty(1).map { |pk| pk && State.pokemon(pk) },
          mate: me, team: $player.party.map { |pk| pk && State.pokemon(pk) }, ring: ring,
          music: [$PokemonGlobal.nextBattleBGM, $PokemonGlobal.nextBattleVictoryBGM].map { |m| song(m) }
        }])
      end

      def me
        { type: $player.trainer_type, name: $player.name.to_s, :@id => $player.id, :@language => $player.language }
      end

      def song(m)
        m.is_a?(String) ? [m, 100, 100] : m && [m.name.to_s, m.volume.to_i, m.pitch.to_i]
      end

      # --- El que se suma ----------------------------------------------------------------------------------------

      # Cartel para el que esperan y todavía no está al lado: [invitación, texto], o nil
      def notice
        return nil if @link || !(a = asked!) || near?
        map = AnilOnline.figures[:player]&.map_id
        where = away ? "Ponte a su lado." : map ? "Está en #{pbGetMapNameFromId(map)}." : ""
        [a.id, "¡#{AnilOnline.friend_name} te espera para pelear!\n#{where}"]
      end

      # En el mapa, con el jugador libre
      def on_map
        return unless (a = asked!) && near?
        @asked = nil
        $player.able_pokemon_count == 0 ? tell("no", a.id, "tired") : join(a)
      end

      def join(a)
        l = open(false, a.id)
        AnilOnline.doing = BATTLE
        l.send([:team, me, $player.party.map { |pk| pk && State.pokemon(pk) }, ring])
        m = AnilOnline.wait_for("¡Combate contra #{a.label}!\nPeleas junto a #{AnilOnline.friend_name}", cancel: false) do
          next l.shift if l.first
          :gone if l.over || gone?
        end
        return nil unless m.is_a?(Array) && m[0] == :start
        b = prepare(l, m[1])
        b && follow(l, m[1], b)
      ensure
        l&.leave unless r_ok?(l)
        close
        AnilOnline.doing = nil
      end

      def r_ok?(l)
        l.nil? || l.over || l.mate
      end

      # Todavía no se ve nada: si algo no se puede armar, no se entra (allá la IA maneja a los míos)
      def prepare(l, s)
        full_levels { rebuild(l, s) }
      rescue StandardError => e
        AnilOnline.report("combate", e)
        AnilOnline.say("No se pudo entrar al combate de #{AnilOnline.friend_name}.")
        nil
      end

      def follow(l, s, b)
        partner = $PokemonGlobal.partner
        $PokemonGlobal.partner = nil # (con un compañero del juego, al terminar se curaría el equipo)
        EventHandlers.trigger(:on_start_battle)
        $PokemonGlobal.nextBattleBGM, $PokemonGlobal.nextBattleVictoryBGM = s[:music].map { |n, v, p| n && RPG::AudioFile.new(n.to_s, v.to_i, p.to_i) }
        foes = b.opponent
        l.mate = {} # (desde acá el combate avisa solo cuando se va)
        outcome = 0
        pbBattleAnimation(pbGetTrainerBattleBGM(foes), 3, foes) do
          pbSceneStandby { outcome = b.pbStartBattle }
          BattleCreationHelperMethods.after_battle(outcome, s[:lose] ? true : false)
        end
        Input.update
        outcome == 1 ? $stats.trainer_battles_won += 1 : $stats.trainer_battles_lost += 1
        after(outcome)
        won(s[:keys]) if outcome == 1
        outcome
      rescue StandardError => e
        # (la pantalla de combate quedó a medias: se cierra el juego con el mensaje de siempre, sin tocar la partida guardada)
        AnilOnline.report("combate", e)
        raise Broken, "#{e.class}: #{e.message}", e.backtrace
      ensure
        $PokemonGlobal.partner = partner
        $game_temp.clear_battle_rules
      end

      # El mismo combate que armó el otro, con mis Pokémon en su lugar
      def rebuild(l, s)
        mate = named(State.new_trainer(s[:mate]), s[:mate][:name])
        mate.party = s[:team].map { |h| h && State.new_pokemon(h) }
        party = s[:party].map { |h| h && State.new_pokemon(h) }
        foes = s[:foes].map { |h| State.new_trainer(h) }
        starts = s[:rules][:vars][:@party2starts]
        foes.each_with_index { |t, i| t.party = party[starts[i]...(starts[i + 1] || party.size)] }
        b = const_get(:Fight).new(BattleCreationHelperMethods.create_battle_scene, mate.party + $player.party, party, [mate, $player], foes)
        b.party1starts = [0, mate.party.size]
        b.party2starts = starts
        b.items = s[:items]
        b.ally_items = [s[:ring].to_a.select { |i| GameData::Item.exists?(i) }, []]
        $game_temp.clear_battle_rules
        setBattleRule("midbattleScript", s[:script]) if s[:script]
        BattleCreationHelperMethods.prepare_battle(b)
        State.fill_rules(b, s[:rules])
        b.duo_join(l, 1, s[:seed].to_i)
        b
      ensure
        $game_temp.clear_battle_rules
      end

      # --- Después del combate -----------------------------------------------------------------------------------

      # Ganaron, pero a este jugador no le quedó ninguno en pie: el primero se recupera un poco
      def after(outcome)
        return if outcome != 1 || $player.able_pokemon_count > 0
        start_again if $player.party.none? { |pk| alive?(pk) }
        pk = $player.party.find { |x| alive?(x) }
        return if pk.nil? || pk.able?
        pk.hp = 1
        AnilOnline.say("Gracias a #{AnilOnline.friend_name}, #{pk.name} vuelve a estar en pie.") if pk.able?
      end

      def alive?(pk)
        pk && !pk.egg? && !(pk.respond_to?(:perma_faint) && pk.perma_faint) ? true : false
      end

      # En un modo de muerte permanente se le murió el equipo entero, aunque el otro ganó. Se hace lo que hace el juego al
      # perder (pbStartOver), menos ir al Centro Pokémon, porque acá la escena sigue: continuar con los de la PC o, si no le
      # quedan o sus reglas no lo dejan, perder el desafío (y los Pokémon vuelven).
      def start_again
        more = false
        pbEachPokemon { |pk, _box| more ||= alive?(pk) && !pk.fainted? }
        if more && !ChallengeModes.on?(:GAME_OVER_WHITEOUT) && !ChallengeModes.on?(:PERMALOCKE)
          AnilOnline.log("combate: perdió el equipo entero; sigue con los de la PC")
          while $player.able_pokemon_count == 0
            AnilOnline.say("Murió todo tu equipo, pero en tu PC te quedan Pokémon vivos. Saca al menos uno para seguir con el desafío.")
            pbFadeOutIn { PokemonStorageScreen.new(PokemonStorageScene.new, $PokemonStorage).pbStartScreen(0) }
          end
        else
          AnilOnline.log("combate: perdió el equipo entero, y con eso el desafío")
          AnilOnline.say("Murió todo tu equipo, y con él terminó tu desafío. Desde ahora sus reglas quedan desactivadas.")
          ChallengeModes.set_loss
        end
      end

      # Ganaron los dos el combate del otro: a este jugador, ese entrenador ya no tiene que pelearle
      def won(keys)
        keys.to_a.first(2).each do |k|
          next unless k.is_a?(Array) && k.size == 4
          own = [k[0], k[1], "A"]
          next if $game_self_switches[own] # (ya le había ganado antes)
          if common?(k)
            $game_self_switches[own] = true
            $game_map.need_refresh = true
          else
            beaten[mark(k)] = true
          end
        end
      end

      # Entrenador común: su evento solo habla, pelea y queda vencido, así que acá queda vencido y listo. Si hace algo más
      # (una escena, un premio), que lo haga cuando lo desafíe a este jugador: ahí no hay pelea (ver already).
      def common?(k)
        list = k[0] == $game_map.map_id ? $game_map.events[k[1]]&.list : nil
        return false unless list
        script = +""
        fight = done = false
        list.each do |c|
          text = c.parameters[c.code == 111 ? 1 : 0].to_s.dup.force_encoding("UTF-8").scrub
          case c.code
          when 0, 101, 401, 106, 108, 408, 411, 412 then next # (mensajes, esperas y comentarios)
          when 111 then fight ||= [k[2], k[3]].all? { |s| text.include?(s.to_s) } && text.include?("TrainerBattle.start")
          when 123 then c.parameters == ["A", 0] ? done = true : (return false)
          when 355, 655 then script << text << "\n"
          else return false
          end
        end
        fight && done && (script.gsub(/"[^"]*"|:\w+/, "").scan(/[$@a-zA-Z_][\w.]*/) - PLAIN).empty?
      end

      # --- Enganches ---------------------------------------------------------------------------------------------

      def install
        const_set(:Fight, Class.new(Battle) { include Rules })
        AnilWeb.wrap(TrainerBattle.singleton_class, :start_core, "duo") do |orig, args, blk|
          AnilOnline::Duo.battle(args) { |list| __send__(orig, *list, &blk) }
        end
        helpers = BattleCreationHelperMethods.singleton_class
        AnilWeb.wrap(helpers, :set_up_player_trainers, "duo") do |orig, args, blk|
          AnilOnline::Duo.building ? AnilOnline::Duo.line_up : __send__(orig, *args, &blk)
        end
        AnilWeb.wrap(helpers, :prepare_battle, "duo") do |orig, args, blk|
          r = __send__(orig, *args, &blk)
          AnilOnline::Duo.announce(args[0]) if AnilOnline::Duo.building && args[0].is_a?(AnilOnline::Duo::Fight)
          r
        end
        AnilWeb.wrap(Battle.singleton_class, :new, "duo") do |orig, args, blk|
          equal?(Battle) && AnilOnline::Duo.building ? AnilOnline::Duo.build(args) : __send__(orig, *args, &blk)
        end
        # Con un modo desafío de muerte permanente, los Pokémon de los demás no mueren para siempre
        AnilWeb.wrap(Pokemon, :perma_faint, "duo") { |orig, args, blk| @anil_friend ? false : __send__(orig, *args, &blk) }
        # Cosas que el juego hace solo para «el jugador»: valen para los dos, y en los dos teléfonos (Sentencia, monedas)
        moves = { AddMoneyGainedFromBattle: :pbEffectGeneral, AddMoneyGainedFromBattleLowerUserSpAtk1: :pbEndOfMoveUsageEffect }
        moves = moves.filter_map { |c, m| [Battle::Move.const_get(c), m] if Battle::Move.const_defined?(c, false) }
        [[Battle::Battler, :pbGetJudgmentType], *moves].each do |c, m|
          AnilWeb.wrap(c, m, "duo") do |orig, args, blk|
            @battle.is_a?(AnilOnline::Duo::Shared) ? @battle.duo_any { __send__(orig, *args, &blk) } : __send__(orig, *args, &blk)
          end
        end
        AnilWeb.wrap(Battle::AbilityEffects.singleton_class, :triggerOnSwitchIn, "duo") do |orig, args, blk|
          b = args[2]
          one = b.is_a?(AnilOnline::Duo::Shared) && %i[ANTICIPATION FOREWARN FRISK].include?(args[0].respond_to?(:id) ? args[0].id : args[0])
          one ? b.duo_any { __send__(orig, *args, &blk) } : __send__(orig, *args, &blk)
        end
        # Dados del juego que no pasan por el combate (cantidad de golpes con Dado Trucado)
        ObjectSpace.each_object(Class).select { |c| c < Battle::Move && c.instance_methods(false).include?(:pbNumHits) }.each do |c|
          AnilWeb.wrap(c, :pbNumHits, "duo_#{c.name.to_s.split('::').last}") do |orig, args, blk|
            @battle.is_a?(AnilOnline::Duo::Shared) ? @battle.duo_seeded { __send__(orig, *args, &blk) } : __send__(orig, *args, &blk)
          end
        end
      end
    end

    # Lo común a los combates que corren a la vez en los dos teléfonos (este y los amistosos de online-duel.rb): las reglas
    # son las del juego; acá solo cambia con qué dado se juega y de dónde sale cada decisión.
    module Shared
      attr_reader :duo_seed

      # me: 0 el que empieza, 1 el que se suma
      def duo_join(link, me, seed)
        @duo_link = link
        @duo_me = me
        @duo_seed = seed
        @duo_step = 0
        @duo_alone = false
        duo_roll(:start)
      end

      # Cómo se llama en los mensajes al luchador que acá está en el lugar i (y al revés)
      def duo_at(i)
        i
      end

      # --- Dados -------------------------------------------------------------------------------------------------

      # Mismo dado en los dos teléfonos. Se renueva en cada turno, así un turno distinto no arruina los que siguen.
      def duo_roll(tag)
        @duo_dice = Random.new(duo_number(tag))
      end

      def duo_number(tag)
        a = "#{@duo_seed}|#{@turnCount}|#{tag}"
        (Zlib.crc32(a) << 32) | Zlib.crc32("#{a}|#{@duo_seed}")
      end

      def pbRandom(x)
        return super if @duo_quiet || !@duo_dice
        x = x.to_i.abs if x.is_a?(Numeric)
        x == 0 || x.nil? ? @duo_dice.rand : @duo_dice.rand(x)
      end

      # Menús, IA y experiencia: solo pasan en un teléfono, no gastan el dado de los dos
      def duo_quiet
        was = @duo_quiet
        @duo_quiet = true
        yield
      ensure
        @duo_quiet = was
      end

      # Partes del juego que usan el dado global (rand, sample…): con la misma semilla en los dos
      def duo_seeded(tag = nil)
        return yield if @duo_quiet && !tag
        srand(tag ? duo_number(tag) : @duo_dice.rand(2**62))
        begin
          yield
        ensure
          srand
        end
      end

      def pbSetUpSides
        duo_seeded(:sides) { super }
      end

      def pbDeluxeTriggers(*args)
        duo_seeded("t#{args[0]}#{args[2..-1].inspect}") { super }
      end

      def pbGetBestTypeJudgment(*args)
        duo_seeded(:judgment) { super }
      end

      # Cosas que el juego hace solo para «el jugador», y que acá valen para los dos
      def duo_any
        was = @duo_any
        @duo_any = true
        yield
      ensure
        @duo_any = was
      end

      def pbPlayer
        $player
      end

      # --- Hablar con el otro ------------------------------------------------------------------------------------

      def duo_send(kind, *data)
        @duo_link.send([kind, @turnCount, @duo_step, *data]) unless @duo_alone
      end

      # Espera la decisión del otro para este momento del combate. nil: no va a llegar.
      def duo_take(kinds, who = nil)
        here = [@turnCount, @duo_step]
        duo_send(:wait) # (si el otro también está esperando algo mío, los dos se dan cuenta y siguen)
        from = AnilWeb.wall
        shown = nil
        hint, question, options = duo_without
        loop do
          while (m = @duo_link.first)
            return duo_ended(m) if m[0] == :end # (es lo último que manda, aunque allá haya sido un turno antes)
            order = m[1, 2] <=> here
            next @duo_link.shift if order.nil? || order < 0 || (m[0] == :wait && here == m[1, 2] && @duo_step == 0)
            return @duo_link.shift if order == 0 && kinds.include?(m[0]) && (who.nil? || m[3] == duo_at(who))
            AnilOnline.log("⚠️ combate: acá #{kinds.inspect} #{here.inspect} y allá #{m[0, 4].inspect}")
            return nil
          end
          return duo_leave(:gone) if @duo_link.over
          text = "Esperando a #{duo_name}..."
          if !AnilOnline.connected?
            text = "Se cortó la conexión. #{text}\n(B: #{hint})"
          elsif AnilWeb.wall - from > 20
            text += "\n(B: #{hint})"
          end
          duo_banner(shown = text) if shown != text && AnilWeb.wall - from > SHOW_AFTER
          @scene.pbUpdate
          if shown && Input.trigger?(Input::BACK)
            return duo_leave(:left) if @scene.pbShowCommands(question, options, 0) == 1
            shown = nil
          end
        end
      ensure
        duo_banner(nil) if shown
      end

      def duo_banner(text)
        w = @scene.sprites["messageWindow"]
        @scene.pbShowWindow(Battle::Scene::MESSAGE_BOX) if text
        w.letterbyletter = false
        w.text = text || ""
        w.letterbyletter = true
      end

      def duo_leave(why)
        @duo_alone = true
        @duo_link.leave
        AnilOnline.log("combate: sigo sin el otro jugador (#{why})")
        nil
      end

      # --- Turnos ------------------------------------------------------------------------------------------------

      def pbStartBattle
        AnilOnline.log("#{duo_title}: empiezo #{@duo_me == 0 ? 'yo' : 'con el del otro jugador'} (#{pbParty(0).size} contra #{pbParty(1).size})")
        r = Duo.full_levels { super }
        AnilOnline.log("#{duo_title}: terminó (#{r}) en el turno #{@turnCount + 1}#{@duo_syncs ? ", #{@duo_syncs} correcciones" : ''}")
        r
      ensure
        @duo_link.leave unless r
      end

      def pbCommandPhase
        @duo_step = 0
        duo_roll(:orders)
        super
        duo_roll(:attack)
      end

      def pbEndOfBattle
        duo_send(:end, @decision)
        super
      end

      # Un error en un menú o en la IA no puede dejar al otro esperando para siempre: se anota (como hace el juego) y se
      # sigue. El que no llegó a elegir no hace nada en este turno.
      def duo_guard
        yield
      rescue StandardError => e
        AnilOnline.report("combate", e)
        nil
      end

      # En el menú de Pokémon se puede cambiar el orden de los movimientos: vale también en el otro teléfono
      def duo_moves(party, fighters)
        [party.map { |pk| pk&.moves&.map(&:id) }, fighters.map { |i| @battlers[i]&.moves&.map(&:id) }]
      end

      def duo_sort(party, fighters, list)
        return unless list.is_a?(Array) && list.size == 2 && list.all?(Array)
        party.each_with_index do |pk, n|
          ids = list[0][n]
          moves = pk&.moves
          next unless moves && ids.is_a?(Array) && ids.size == moves.size && (ids - moves.map(&:id)).empty?
          moves.sort_by! { |m| ids.index(m.id) || 9 }
        end
        fighters.each_with_index do |i, n|
          b = @battlers[i]
          b.refresh_moves if b && !b.effects[PBEffects::Transform] && b.moves.map(&:id) != list[1][n]
        end
      end

      # Los dos comparan un resumen del combate en cada turno. ¿El que llegó es distinto del de acá?
      def duo_differs?(digest)
        return false if digest == @duo_digest
        AnilOnline.log("⚠️ combate: el turno #{@turnCount + 1} no quedó igual en los dos")
        true
      end

      def duo_correct(h, mine)
        @duo_syncs = (@duo_syncs || 0) + 1
        AnilOnline.log("⚠️ combate: corrijo el turno #{@turnCount + 1} con el del otro")
        State.load_snapshot(self, h, mine)
        duo_redraw
      rescue Code::Bad => e
        AnilOnline.log("⚠️ combate: la corrección no se entiende (#{e.message})")
      end

      def duo_redraw
        @scene.pbRefreshEverything
        @battlers.each do |b|
          next unless b
          %w[pokemon_ shadow_ dataBox_].each { |s| @scene.sprites["#{s}#{b.index}"]&.visible = !b.fainted? }
        end
      rescue StandardError => e
        AnilOnline.report("combate", e)
      end

      # Orden de un luchador ↔ datos simples
      def duo_order(i)
        kind, a, b, target = @choices[i]
        target = duo_at(target) if kind == :UseMove && target.is_a?(Integer)
        [kind, a, b.is_a?(Battle::Move) ? :move : b, target]
      end

      def duo_put(i, order)
        kind, a, b, target = order
        return false unless @battlers[i] && ORDERS.include?(kind)
        case kind
        when :UseMove
          b = a.is_a?(Integer) && a >= 0 ? @battlers[i].moves[a] : @struggle
          return false unless b && target.is_a?(Integer)
          target = duo_at(target)
        when :SwitchOut then return false unless a.is_a?(Integer) && a >= 0 && pbCanSwitchIn?(i, a)
        when :UseItem then return false unless duo_item?(i, a, b, target)
        end
        @choices[i][0, 4] = [kind, a, b, target]
        pbConsumeItemInBag(a, i) if kind == :UseItem && opposes?(i)
        true
      end

      # --- Quién entra, a quién se revive ------------------------------------------------------------------------

      def pbSwitchInBetween(i, lax = false, cancel = false)
        @duo_step += 1
        choose = -> { duo_able(i, duo_quiet { super(i, lax, cancel) }) }
        unless duo_mine?(i)
          r = (duo_take(%i[swap], i) || [])[4]
          return r if r.is_a?(Integer) && (r < 0 ? cancel : pbCanSwitchIn?(i, r))
          return choose.()
        end
        r = choose.()
        duo_send(:swap, duo_at(i), r)
        r
      end

      # La IA a veces contesta uno que no puede salir (de otro entrenador, o debilitado): entonces sale el primero que pueda
      def duo_able(i, r)
        return r if pbOwnedByPlayer?(i) || (r && r >= 0 && pbCanSwitchIn?(i, r))
        eachInTeamFromBattlerIndex(i) { |_, j| return j if pbCanSwitchIn?(i, j) }
        r || -1
      end

      def pbReviveInParty(i, cancel = false)
        @duo_step += 1
        party = pbParty(i)
        unless duo_mine?(i)
          r = (duo_take(%i[revive], i) || [])[4]
          return duo_choosing(r) { super } if r.is_a?(Integer) && r < party.size
          return super
        end
        before = party.map { |pk| pk&.hp.to_i }
        super
        duo_send(:revive, duo_at(i), party.each_index.find { |j| before[j] <= 0 && party[j]&.hp.to_i > 0 } || -1)
      end

      # Con la IA contestando siempre lo mismo
      def duo_choosing(r)
        ai = @battleAI
        @battleAI = Object.new
        @battleAI.define_singleton_method(:choose_best_revive_pokemon) { |*| r }
        yield
      ensure
        @battleAI = ai
      end
    end

    # El combate cooperativo contra un entrenador: cada uno decide lo suyo, y el que empieza además maneja al rival
    module Rules
      include Shared

      # (me es también su lugar en el campo)
      def duo_join(link, me, seed)
        super
        pbParty(1).each { |pk| pk&.instance_variable_set(:@anil_friend, true) }
      end

      def duo_title
        "combate cooperativo"
      end

      def pbSetUpSides
        out = super
        # (el juego cuenta mal los lugares del segundo entrenador de cada lado, que acá puede ser un jugador: se rehacen)
        2.times do |side|
          from = pbPartyStarts(side)[1] or next
          order = pbPartyOrder(side)
          order[from..-1] = (from...pbParty(side).size).to_a
          out[side][1].each_with_index do |b, k|
            i = @battlers[b].pokemonIndex
            order[i], order[from + k] = order[from + k], order[i]
          end
        end
        out
      end

      # --- De quién es cada uno ----------------------------------------------------------------------------------

      def pbOwnedByPlayer?(i)
        i == @duo_me * 2 || (@duo_any && i.even?) ? true : false
      end

      def pbGetOwnerName(i)
        return super if opposes?(i)
        @player[pbGetOwnerIndexFromBattlerIndex(i)].name
      end

      # (para la plata que se pierde: el más fuerte de los míos)
      def pbMaxLevelInTeam(side, who)
        side == 0 && @player.size > 1 ? super(0, @duo_me) : super
      end

      # Al empezar, el juego saluda primero a los demás y después al jugador
      def pbStartBattleSendOut(*)
        @duo_sent_out = 0
        super
      ensure
        @duo_sent_out = nil
      end

      def pbDisplayBrief(msg)
        if @duo_sent_out && (@duo_sent_out += 1) == 2 && @duo_me == 1
          msg = "¡#{@player[0].name} saca a #{@battlers[0].name}!\n¡Adelante, #{@battlers[2].name}!"
        end
        super
      end

      # --- Hablar con el otro ------------------------------------------------------------------------------------

      def duo_name
        @player[1 - @duo_me].name
      end

      def duo_without
        ["seguir sin #{duo_name}", "¿Seguir sin #{duo_name}? Sus Pokémon pelearán solos.", ["Esperar", "Seguir"]]
      end

      def duo_leave(why)
        super
        pbDisplay("#{duo_name} ya no está. ¡Sus Pokémon siguen peleando solos!") if why == :gone
        nil
      end

      # Allá ya terminó: si manda él, terminó también acá
      def duo_ended(m)
        @duo_alone = true
        AnilOnline.log("⚠️ combate: allá terminó antes (#{m[3].inspect})")
        @decision = m[3].to_i.clamp(1, 5) if @duo_me == 1
        nil
      end

      # --- Turnos ------------------------------------------------------------------------------------------------

      def pbCommandPhaseLoop(mine)
        choose = ->(who) { duo_guard { duo_quiet { super(who) } } } # true: los menús del juego · false: la IA
        if mine
          @duo_digest = State.digest(self) unless @duo_alone
          @duo_moves = duo_moves(*duo_side(@duo_me))
          return choose.(true)
        end
        if @duo_alone
          choose.(false)
        elsif @duo_me == 0
          duo_hear_pick
          return if @decision != 0
          choose.(false) # los rivales (y quien se haya quedado sin orden)
          duo_send(:turn, (0..3).map { |i| duo_order(i) }, @megaEvolution, duo_sorted)
        else
          loop do
            duo_send(:pick, @duo_digest, duo_order(2), @megaEvolution[0][1], duo_sorted)
            m = duo_take(%i[turn sync])
            break if m.nil?
            if m[0] == :turn
              duo_sort(*duo_side(0), m[5])
              return duo_obey(m[3], m[4])
            end
            duo_correct(m[3], $player.party)
            @duo_digest = State.digest(self)
            pbCancelChoice(2)
            choose.(true)
          end
          choose.(false) if @decision == 0
        end
      end

      # Mis Pokémon y mi lugar en el campo (o los del otro)
      def duo_side(who)
        [duo_team(who).map { |i| @party1[i] }, [who * 2]]
      end

      def duo_sorted
        now = duo_moves(*duo_side(@duo_me))
        now if now != @duo_moves
      end

      # El que empieza recibe la orden del otro; si el combate no venía igual, le manda el suyo y el otro elige de nuevo
      def duo_hear_pick
        sent = false
        while (m = duo_take(%i[pick]))
          if duo_differs?(m[3]) && !sent
            sent = true
            @duo_syncs = (@duo_syncs || 0) + 1
            duo_send(:sync, State.snapshot(self))
            next
          end
          duo_sort(*duo_side(1), m[6])
          @megaEvolution[0][1] = 2 if m[5] == 2 && @megaEvolution[0][1] == -1
          duo_put(2, m[4])
          break
        end
      end

      # ¿El objeto existe, lo tiene (si es un rival) y apunta a un Pokémon suyo, a un movimiento que está o a un luchador?
      def duo_item?(i, id, who, move)
        item = id.is_a?(Symbol) && GameData::Item.try_get(id)
        return false unless item && who.is_a?(Integer)
        return false if opposes?(i) && item.consumed_after_use? && !pbGetOwnerItems(i)&.include?(id)
        return who < 0 || !@battlers[who].nil? if item.battle_use > 3
        return false unless who >= 0 && pbIsOwner?(i, who) && (pkmn = pbParty(i)[who])
        item.battle_use != 2 || (move.is_a?(Integer) && (move < 0 || !pkmn.moves[move].nil?))
      end

      def duo_obey(orders, mega)
        orders.each_with_index { |o, i| duo_put(i, o) if i != 2 || @choices[2][0] == :None }
        @megaEvolution = mega if mega.is_a?(Array) && mega.flatten.all?(Integer) && mega.map(&:size) == @megaEvolution.map(&:size)
      end

      # ¿La decisión sobre este luchador se toma en este teléfono?
      def duo_mine?(i)
        @duo_alone || i == @duo_me * 2 || (@duo_me == 0 && opposes?(i))
      end

      # --- Experiencia: cada uno reparte la suya (con sus topes, sus movimientos y sus evoluciones) y le cuenta al otro ----

      def pbGainExp
        foes = @battlers.select { |b| b && b.opposes? && b.participants.length > 0 && (b.fainted? || b.captured) }
        return if foes.empty?
        @duo_step += 1
        mine = duo_team(@duo_me)
        before = mine.map { |i| duo_print(i) }
        Duo.full_levels(false) { duo_quiet { @duo_me == 1 ? duo_as_first { super() } : super() } }
        foes.each { |b| b.participants = [] }
        return if @duo_alone
        # Si evolucionó en pleno combate, el juego le armó movimientos nuevos y la orden de este turno quedó con el viejo:
        # los PP se descontarían de uno que ya no usa, y acá solamente
        kind, at, move, = @choices[@duo_me * 2]
        now = @battlers[@duo_me * 2].moves[at] if kind == :UseMove && at >= 0
        @choices[@duo_me * 2][2] = now if now && now.id == move.id
        news = mine.each_with_index.filter_map { |i, n| [i, State.pokemon(@party1[i])] if duo_print(i) != before[n] }
        me = @battlers[@duo_me * 2]
        duo_send(:exp, news, news.empty? || me.fainted? ? nil : State.battler(me, self), [@initialItems, @recycleItems].map { |a| mine.map { |i| a[0][i] } })
        m = duo_take(%i[exp])
        duo_learn(*m[3, 3]) if m && @duo_link
      end

      # Lugares del equipo de cada uno en @party1
      def duo_team(who)
        from = @party1starts[who]
        (from...(@party1starts[who + 1] || @party1.size)).to_a
      end

      def duo_print(i)
        @party1[i] && Zlib.crc32(Code.dump(State.pokemon(@party1[i])))
      end

      # El que se suma es el segundo del equipo, y el juego reparte la experiencia al primero: por un momento lo es
      def duo_as_first
        from = @party1starts[1]
        n = @party1.size - from
        keep = %i[@party1 @party1starts @party1order @player].to_h { |k| [k, instance_variable_get(k)] }
        lists = [@initialItems, @recycleItems].map { |a| [a, a[0]] }
        index = [0, 2].to_h { |i| [i, @battlers[i]&.pokemonIndex] }
        fought = [1, 3].filter_map { |i| @battlers[i] && [@battlers[i], @battlers[i].participants] }
        counts = %i[party_critical_hits_dealt party_direct_damage_taken].select { |k| $game_temp.respond_to?(k) }.to_h { |k| [k, $game_temp.__send__(k)] }
        @party1 = $player.party
        @party1starts = [0]
        @party1order = keep[:@party1order][from, n].map { |i| i - from }
        @player = [$player]
        lists.each { |a, all| a[0] = all[from, n] }
        @battlers[0]&.instance_variable_set(:@pokemonIndex, -1)
        @battlers[2]&.instance_variable_set(:@pokemonIndex, index[2] - from)
        fought.each { |b, list| b.participants = list.select { |i| i >= from }.map { |i| i - from } }
        counts.each { |k, a| $game_temp.__send__(:"#{k}=", a[from, n] || []) if a.is_a?(Array) }
        yield
      ensure
        if keep
          keep.each { |k, v| instance_variable_set(k, v) }
          lists.each do |a, all|
            all[from, n] = a[0]
            a[0] = all
          end
          index.each { |i, v| @battlers[i]&.instance_variable_set(:@pokemonIndex, v) }
          fought.each { |b, list| b.participants = list }
          counts.each { |k, a| $game_temp.__send__(:"#{k}=", a) }
        end
      end

      # Los Pokémon del otro, como quedaron allá
      def duo_learn(news, fighter, items)
        who = 1 - @duo_me
        team = duo_team(who)
        said = []
        news.to_a.each do |i, h|
          next unless team.include?(i) && (pk = @party1[i])
          name = pk.name
          old = [pk.species, pk.level]
          State.fill_pokemon(pk, h)
          now = [pk.species, pk.level]
          said << "¡#{name} de #{duo_name} subió al nivel #{now[1]}!" if now[1] > old[1]
          said << "¡#{name} de #{duo_name} evolucionó a #{pk.speciesName}!" if now[0] != old[0]
        end
        [@initialItems, @recycleItems].each_with_index { |a, n| team.each_with_index { |i, j| a[0][i] = items[n][j] } }
        b = @battlers[who * 2]
        if fighter && b && fighter[:@pokemonIndex] == b.pokemonIndex
          State.fill_battler(b, fighter, self)
          @scene.pbChangePokemon(b.index, b.pokemon) if said.any? && !b.effects[PBEffects::Transform]
          @scene.pbRefreshOne(b.index)
        end
        said.each { |t| pbDisplay(t) }
      rescue Code::Bad => e
        AnilOnline.log("⚠️ combate: no se entiende la experiencia del otro (#{e.message})")
      end
    end
  end
end
