# ---------------------------------------------------------------------------------------------
# AÑIL ONLINE — cómo se cuenta un combate de un teléfono al otro (lo usa online-duo.rb).
#
# Code:  datos simples (números, textos, símbolos, listas y tablas) ↔ texto de una línea. Lo que llega del otro jugador no es
#        de confianza: acá no hay Marshal ni nada que cree objetos; si algo no se entiende, da error y listo.
# State: un combate del juego ↔ datos simples. Los objetos se nombran por su lugar («el Pokémon 3 del equipo 0») y al leer
#        solo se rellenan los que ya existen o se crean Pokémon, movimientos y entrenadores de los datos del juego.
# ---------------------------------------------------------------------------------------------
module AnilOnline
  module Code
    class Bad < StandardError; end

    DEEP = 14
    VALUES = 400_000
    BYTES = 4_000_000

    class << self
      # Valor → texto que entra en un mensaje (y al revés)
      def pack(v)
        [Zlib::Deflate.deflate(dump(v))].pack("m0")
      end

      # (de a pedazos, para cortar a tiempo si no termina nunca de crecer; inflate con un bloque hace caer al motor)
      def unpack(text)
        z = Zlib::Inflate.new
        text.to_s.unpack1("m0").scan(/.{1,512}/mn) do |part|
          z << part
          raise Bad, "demasiado largo" if z.total_out > BYTES
        end
        load(z.finish)
      rescue Zlib::Error, ArgumentError => e
        raise Bad, e.message
      ensure
        z&.close
      end

      def dump(v)
        write(v, String.new(capacity: 8192))
      end

      def load(s)
        r = Reader.new(s)
        v = r.value(0)
        raise Bad, "sobran datos" unless r.done?
        v
      end

      def write(v, o)
        case v
        when nil then o << "n"
        when true then o << "t"
        when false then o << "f"
        when Integer then o << "i" << v.to_s << ";"
        when Float then o << "d" << v.to_s << ";"
        when Symbol then text("y", v.to_s, o)
        when String then text("s", v, o)
        when Array
          o << "a" << v.size.to_s << ";"
          v.each { |e| write(e, o) }
        when Hash
          o << "h" << v.size.to_s << ";"
          v.each do |k, e|
            write(k, o)
            write(e, o)
          end
        else raise Bad, "no se puede mandar #{v.class}"
        end
        o
      end

      def text(kind, s, o)
        o << kind << s.bytesize.to_s << ";" << s.b
      end
    end

    class Reader
      def initialize(s)
        @s = s.b
        @i = 0
        @left = VALUES
      end

      def done?
        @i == @s.bytesize
      end

      def value(deep)
        raise Bad, "demasiado grande" if deep > DEEP || (@left -= 1) < 0
        kind = @s[@i]
        @i += 1
        case kind
        when "n" then nil
        when "t" then true
        when "f" then false
        when "i" then number
        when "d" then float
        when "y" then text.to_sym
        when "s" then text
        when "a" then Array.new(count) { value(deep + 1) }
        when "h"
          h = {}
          count.times do
            k = value(deep + 1)
            h[k] = value(deep + 1)
          end
          h
        else raise Bad, "no se entiende"
        end
      end

      def field
        j = @s.index(";", @i)
        raise Bad, "cortado" if !j || j - @i > 40
        r = @s[@i...j]
        @i = j + 1
        r
      end

      def number
        f = field
        raise Bad, "número" unless f =~ /\A-?\d+\z/
        f.to_i
      end

      def float
        f = field
        return { "NaN" => Float::NAN, "Infinity" => Float::INFINITY, "-Infinity" => -Float::INFINITY }[f] if f =~ /[NI]/
        Float(f)
      end

      def count
        n = number
        raise Bad, "cantidad" if n < 0 || n > @left
        n
      end

      def text
        n = number
        raise Bad, "texto" if n < 0 || @i + n > @s.bytesize
        r = @s[@i, n].force_encoding("UTF-8")
        @i += n
        r.valid_encoding? ? r : r.scrub("?")
      end
    end
  end

  module State
    NAME = /\A@[A-Za-z_]\w{0,40}\z/.freeze
    POKEMON = :"@pokemon" # [POKEMON, lado, lugar en el equipo]
    BATTLER = :"@battler" # [BATTLER, lugar en el campo]
    UNKNOWN = :"@?" # algo que no se manda: el otro se queda con lo que tenía

    # Del combate: todo lo que cambia el resultado. Fuera quedan la escena, la IA, la música, las opciones de cada uno
    # (animaciones, mochila), las órdenes (viajan aparte en cada turno) y lo que se calcula de nuevo en cada turno.
    BATTLE = %i[
      @sideSizes @backdrop @backdropBase @time @environment @turnCount @decision @party1order @party2order @party1starts
      @party2starts @internalBattle @canRun @canLose @canSwitch @switchStyle @expGain @moneyGain @disablePokeBalls
      @sendToBoxes @rules @initialItems @recycleItems @belch @battleBond @corrosiveGas @usedInBattle @lastMoveUsed
      @lastMoveUser @switching @futureSight @endOfRound @moldBreaker @nextPickupUse @abils_triggered @rage_hit_count
      @fainted_count @sideStatUps @adjust_levels @adjust_levels_reset_moves @captureSuccess @tutorialCapture
      @raidStyleCapture @raidCaptureMode @wildBattleMode @noBag @introText @slideSpriteStyle @databoxStyle @midbattleVariable
    ].freeze
    # De un luchador no se manda: lo que apunta a otros objetos (se rearma), y lo que solo sirve dentro de un golpe
    BATTLER_NOT = %i[@battle @pokemon @moves @baseMoves @damageState].freeze
    # De un Pokémon: lo que es de la historia de cada uno
    POKEMON_NOT = %i[
      @mail @fused @owner @moves @first_moves @legacy_data @last_update_time @obtain_text @ribbons @markings @perma_faint
      @anil_friend @anil_own
    ].freeze
    # De un Pokémon se compara lo que pesa en el combate (el resto puede tener diferencias sin importancia)
    POKEMON_SAME = %i[@species @form @level @hp @totalhp @attack @defense @spatk @spdef @speed @status @statusCount @item].freeze
    # De los míos, si el otro tiene razón en algo, se corrige solo lo que cambia un combate
    POKEMON_MINE = %i[@hp @status @statusCount @item @form @forced_form].freeze
    # Para mirar un combate desde el otro lado (ver flip): lo que se anota por lado, y dónde se guarda el lugar de un luchador
    BY_SIDE = %i[
      @sideSizes @initialItems @recycleItems @belch @battleBond @corrosiveGas @usedInBattle @abils_triggered
      @rage_hit_count @fainted_count @sideStatUps
    ].freeze
    PLACES = %i[@index @lastRegularMoveTarget @lastAttacker @lastFoeAttacker @lastMoveUser].freeze
    PLACE_EFFECTS = %i[
      Attract BideTarget CounterTarget DestinyBondTarget JawLock LeechSeed LockOnPos MeanLook MirrorCoatTarget Octolock
      PerishSongUser SkyDrop SyrupyUser TrappingUser
    ].freeze
    KINDS = { :@species => :Species, :@item => :Item, :@ability => :Ability, :@nature => :Nature, :@nature_for_stats => :Nature,
              :@status => :Status, :@poke_ball => :Item }.freeze

    # Un Pokémon que llegó de la partida del otro. En el modo aleatorio cada partida sortea sus habilidades y sus tipos, en
    # el modo «sin grindeo» no cuentan los puntos de esfuerzo, y con muerte permanente al que se debilita ya nada le devuelve
    # puntos de vida (ni recalcularlos, al volver de una megaevolución): en eso vale lo que diga la partida de su dueño
    # (@anil_own).
    module Guest
      def types
        @anil_own[:types]&.clone || species_data.types.clone
      end

      def ability_id
        return @anil_own[:fixed] if @anil_own[:fixed]
        return @forced_ability if @forced_ability
        @ability ||= @anil_own[:forms][form_simple] || @anil_own[:ability]
      end

      def calc_stats
        State.with_mode(@anil_own[:flat]) { super }
      end

      def perma_faint
        @anil_own[:mortal] && @perma_faint ? true : false
      end

      def hp=(val)
        @perma_faint = true if @anil_own[:mortal] && val <= 0
        super(perma_faint ? 0 : val)
      end
    end

    class << self
      # --- Valores sueltos ---------------------------------------------------------------------------------------

      def plain(v, b)
        case v
        when nil, true, false, Integer, Float, Symbol, String then v
        when Array then v.map { |e| plain(e, b) }
        when Hash then v.to_h { |k, e| [plain(k, b), plain(e, b)] }
        when Pokemon
          2.times do |side|
            i = b && b.pbParty(side).index { |pk| pk.equal?(v) }
            return [POKEMON, side, i] if i
          end
          UNKNOWN
        when Battle::Battler then [BATTLER, v.index]
        else UNKNOWN
        end
      end

      # (old: lo que había en ese lugar, para lo que no se manda)
      def real(v, b, old = nil)
        case v
        when Array
          return b.pbParty(v[1].to_i & 1)[v[2].to_i] if v[0] == POKEMON && b
          return b.battlers[v[1].to_i] if v[0] == BATTLER && b
          v.each_with_index.map { |e, i| real(e, b, old.is_a?(Array) ? old[i] : nil) }
        when Hash then v.to_h { |k, e| [real(k, b), real(e, b, old.is_a?(Hash) ? old[k] : nil)] }
        when UNKNOWN then old
        else v
        end
      end

      def vars(obj, b, except)
        (obj.instance_variables - except).sort.to_h { |k| [k, plain(obj.instance_variable_get(k), b)] }
      end

      def fill(obj, h, b, except)
        h.each do |k, v|
          next unless k.is_a?(Symbol) && k =~ NAME && !except.include?(k)
          obj.instance_variable_set(k, real(v, b, obj.instance_variable_get(k)))
        end
        obj
      end

      # --- Pokémon y entrenadores --------------------------------------------------------------------------------

      # Esto el juego lo calcula la primera vez que lo necesita: se deja calculado para que los dos tengan lo mismo
      def settle(pk)
        %i[level gender shiny? super_shiny? ability_id nature_id nature_for_stats_id].each { |m| pk.__send__(m) if pk.respond_to?(m) }
        pk
      end

      # Lo que en este Pokémon depende de la partida de su dueño (ver Guest)
      def own(pk)
        return pk.instance_variable_get(:@anil_own) if pk.is_a?(Guest)
        o = { flat: Duo.flat?, mortal: mortal?(pk) }
        o[:fixed] = pk.ability_id if pk.respond_to?(:has_been_randomized_by_capsule?) && pk.has_been_randomized_by_capsule?
        o[:types] = pk.types if defined?(RandomizedChallenge) && RandomizedChallenge.types_on? && pk.randomized?
        # (con otra forma —al megaevolucionar, por ejemplo— el juego le vuelve a buscar la habilidad)
        x = pk.clone
        ability = lambda do |form|
          { :@forced_form => nil, :@form => form, :@ability => nil, :@forced_ability => nil }.each { |k, v| x.instance_variable_set(k, v) }
          x.ability_id
        end
        o[:ability] = ability.(0)
        o[:forms] = forms(pk.species).to_h { |f| [f, ability.(f)] }.reject { |_, a| a == o[:ability] }
        o
      end

      def forms(species)
        (@forms ||= {})[species] ||= [].tap { |a| GameData::Species.each { |s| a << s.form if s.species == species && s.form > 0 } }
      end

      def check_own(o)
        real = ->(data, v) { v.is_a?(Symbol) && GameData.const_get(data).exists?(v) ? v : nil }
        raise Code::Bad, "partida" unless o.is_a?(Hash) && o[:forms].is_a?(Hash) && real.(:Ability, o[:ability])
        types = o[:types].is_a?(Array) ? o[:types].filter_map { |t| real.(:Type, t) }.first(3) : []
        { flat: o[:flat] == true, mortal: o[:mortal] == true, fixed: real.(:Ability, o[:fixed]), types: types.empty? ? nil : types, ability: o[:ability],
          forms: o[:forms].select { |f, a| f.is_a?(Integer) && real.(:Ability, a) } }
      end

      # ¿Su dueño juega con muerte permanente? (los de un entrenador del juego, no)
      def mortal?(pk)
        return pk.instance_variable_get(:@anil_own)[:mortal] if pk.is_a?(Guest)
        defined?(ChallengeModes) && !pk.instance_variable_get(:@anil_friend) && ChallengeModes.on?(:PERMAFAINT) ? true : false
      end

      # Al copiar, los puntos de vida se anotan directo, sin pasar por el juego: con muerte permanente, sin puntos es muerto
      def bury(pk)
        pk.instance_variable_set(:@perma_faint, pk.instance_variable_get(:@hp).to_i <= 0) if mortal?(pk) && !pk.egg?
      end

      # Con el «sin grindeo» del dueño del Pokémon
      def with_mode(flat)
        data = $game_switches.instance_variable_get(:@data)
        was = data[Duo::FLAT]
        return yield if (was ? true : false) == flat
        data[Duo::FLAT] = flat
        begin
          yield
        ensure
          data[Duo::FLAT] = was
        end
      end

      # El modo aleatorio cambia a cualquier Pokémon que se crea: acá se quiere justo el que se pide
      # (y sin anotarlo en la Pokédex, que el juego lo hace con algunos al crearlos)
      def as_told
        random = defined?(RandomizedChallenge) && RandomizedChallenge.enabled?
        RandomizedChallenge.pause if random
        dex = $player.pokedex
        $player.instance_variable_set(:@pokedex, @no_dex ||= Player::Pokedex.new)
        yield
      ensure
        $player.instance_variable_set(:@pokedex, dex) if dex
        RandomizedChallenge.resume if random
      end

      # (theirs: lo de `own`, si ya se sabe)
      def pokemon(pk, theirs = nil)
        settle(pk)
        h = vars(pk, nil, POKEMON_NOT)
        h[:own] = theirs || own(pk)
        o = pk.owner
        h[:owner] = [o.id, o.name, o.gender, o.language]
        h[:moves] = pk.moves.map { |m| [m.id, m.pp, m.ppup] }
        h[:first] = pk.first_moves.map(&:to_sym) if pk.first_moves.is_a?(Array)
        h
      end

      def check(h)
        KINDS.each do |k, data|
          v = h[k]
          raise Code::Bad, "#{k}: #{v.inspect[0, 30]}" unless v.nil? || (v.is_a?(Symbol) && GameData.const_get(data).exists?(v))
        end
        raise Code::Bad, "Pokémon" unless h[:@species] && h[:moves].is_a?(Array) && h[:owner].is_a?(Array)
        h
      end

      def new_pokemon(h)
        check(h)
        o = h[:owner]
        o = Pokemon::Owner.new(o[0].to_i, o[1].to_s[0, 16], o[2].to_i, o[3].to_i)
        pk = as_told { Pokemon.new(h[:@species], h[:@level].to_i.clamp(1, 100), o, false, false) }
        pk.instance_variable_set(:@anil_friend, true)
        pk.instance_variable_set(:@anil_own, check_own(h[:own]))
        fill_pokemon(pk.extend(Guest), h)
      end

      def fill_pokemon(pk, h, only: nil)
        check(h)
        h = h.select { |k, _| only.include?(k) || k == :moves } if only
        fill(pk, h, nil, POKEMON_NOT)
        pk.instance_variable_set(:@anil_own, check_own(h[:own])) if h[:own] && pk.is_a?(Guest)
        fill_moves(pk, h[:moves], only)
        pk.instance_variable_set(:@first_moves, h[:first].grep(Symbol)) if h[:first].is_a?(Array)
        bury(pk)
        pk
      end

      # (los movimientos que ya tenía se quedan siendo los mismos objetos: el luchador apunta a ellos)
      def fill_moves(pk, list, only)
        list = list.first(Pokemon::MAX_MOVES)
        list.each_with_index do |(id, pp, ppup), i|
          m = pk.moves[i]
          if !m || m.id != id
            next if only
            m = pk.moves[i] = new_move(id)
          end
          m.instance_variable_set(:@ppup, ppup.to_i.clamp(0, 3))
          m.instance_variable_set(:@pp, pp.to_i.clamp(0, 99))
        end
        pk.moves.pop while !only && pk.moves.size > list.size
      end

      def new_move(id)
        raise Code::Bad, "movimiento #{id.inspect[0, 30]}" unless id.is_a?(Symbol) && GameData::Move.exists?(id)
        Pokemon::Move.new(id)
      end

      def trainer(t)
        vars(t, nil, %i[@party @anil_name]).select { |_, v| simple?(v) }.merge(type: t.trainer_type, name: t.name.to_s) if t.is_a?(NPCTrainer)
      end

      def new_trainer(h)
        raise Code::Bad, "entrenador" unless h.is_a?(Hash) && h[:type].is_a?(Symbol) && GameData::TrainerType.exists?(h[:type])
        fill(NPCTrainer.new(h[:name].to_s[0, 40], h[:type]), h, nil, %i[@party @trainer_type @name])
      end

      def simple?(v)
        case v
        when Array then v.all? { |e| simple?(e) }
        when Hash then v.all? { |k, e| simple?(k) && simple?(e) }
        else v != UNKNOWN
        end
      end

      # --- El combate --------------------------------------------------------------------------------------------

      # Las reglas del combate antes de que empiece
      def rules(b)
        { vars: BATTLE.to_h { |k| [k, plain(b.instance_variable_get(k), b)] },
          field: vars(b.field, b, []), sides: b.sides.map { |s| vars(s, b, []) } }
      end

      def fill_rules(b, h)
        fill(b, h[:vars].select { |k, _| BATTLE.include?(k) }, b, [])
        fill(b.field, h[:field], b, [])
        b.sides.each_with_index { |s, i| fill(s, h[:sides][i], b, []) }
      end

      # Todo el combate, al empezar un turno
      def snapshot(b)
        rules(b).merge(
          positions: b.positions.map { |x| x && vars(x, b, []) },
          success: b.successStates.map { |x| x && vars(x, b, []) },
          battlers: b.battlers.each_index.map { |i| (x = b.battlers[i]) && battler(x, b) },
          parties: [0, 1].map { |side| b.pbParty(side).map { |pk| pk && pokemon(pk) } }
        )
      end

      # mine: los Pokémon que son de verdad de este jugador
      def load_snapshot(b, h, mine)
        dead = mine.count { |pk| pk.instance_variable_get(:@perma_faint) }
        fill_rules(b, h)
        [0, 1].each do |side|
          b.pbParty(side).each_with_index do |pk, i|
            d = h[:parties][side][i]
            fill_pokemon(pk, d, only: mine.any? { |x| x.equal?(pk) } ? POKEMON_MINE : nil) if pk && d
          end
        end
        b.positions.each_with_index { |x, i| fill(x, h[:positions][i], b, []) if x && h[:positions][i] }
        b.successStates.each_with_index { |x, i| fill(x, h[:success][i], b, []) if x && h[:success][i] }
        b.battlers.each_index { |i| fill_battler(b.battlers[i], h[:battlers][i], b) if b.battlers[i] && h[:battlers][i] }
        # (con las vidas contadas, cada uno de los míos que murió ya gastó la suya)
        lives = $PokemonGlobal.challenge_lives if mine.any? && mortal?(mine[0])
        permalocke_set_shields(lives + dead - mine.count { |pk| pk.instance_variable_get(:@perma_faint) }) if lives && lives >= 0
      end

      def battler(x, b)
        vars(x, b, BATTLER_NOT).merge(moves: moves(x))
      end

      def moves(x)
        x.moves.map { |m| m && [m.id, m.pp, m.instance_variable_get(:@total_pp), x.pokemon&.moves&.index { |r| r.equal?(m.realMove) }] }
      end

      def fill_battler(x, h, b)
        i = h[:@pokemonIndex]
        pk = b.pbParty(x.index)[i] if i.is_a?(Integer) && i >= 0
        raise Code::Bad, "luchador" unless pk && h[:moves].is_a?(Array)
        x.instance_variable_set(:@pokemon, pk)
        fill(x, h, b, BATTLER_NOT)
        # (los que ya tenía se quedan siendo los mismos objetos: puede estar por usarlos en este turno)
        list = h[:moves].each_with_index.map do |(id, pp, total, at), n|
          real = at.is_a?(Integer) ? pk.moves[at] : nil
          real = new_move(id) unless real && real.id == id
          m = x.moves[n]
          m&.id == id ? m.instance_variable_set(:@realMove, real) : m = Battle::Move.from_pokemon_move(b, real)
          m.pp = pp.to_i
          m.total_pp = total if total.is_a?(Integer)
          m
        end
        x.moves.replace(list)
      end

      # El mismo combate visto desde el otro lado (en los amistosos cada uno se ve a sí mismo abajo): los lados se dan vuelta
      # y los lugares del campo van cambiados de a pares (0↔1, 2↔3).
      def flip(h)
        h = turned(h)
        v = h[:vars]
        BY_SIDE.each { |k| v[k] = v[k].reverse if v[k].is_a?(Array) }
        [%i[@party1order @party2order], %i[@party1starts @party2starts]].each { |a, b| v[a], v[b] = v[b], v[a] }
        %i[sides parties].each { |k| h[k] = h[k].reverse if h[k] }
        %i[positions success battlers].each { |k| h[k] = Array.new(h[k].size) { |i| h[k][i ^ 1] } if h[k] }
        places(v)
        h[:battlers].each { |b| places(b, PLACE_EFFECTS) if b }
        h[:positions].each { |p| places(p, %i[FutureSightUserIndex]) if p }
        h
      end

      # (una copia, con los Pokémon y los luchadores que se nombran adentro ya cambiados de lado)
      def turned(v)
        case v
        when Array
          return [POKEMON, v[1] ^ 1, v[2]] if v[0] == POKEMON
          return [BATTLER, v[1] ^ 1] if v[0] == BATTLER
          v.map { |e| turned(e) }
        when Hash then v.to_h { |k, e| [turned(k), turned(e)] }
        else v
        end
      end

      def places(h, effects = [])
        other = ->(i) { i.is_a?(Integer) && i >= 0 ? i ^ 1 : i }
        PLACES.each { |k| h[k] = h[k].is_a?(Array) ? h[k].map(&other) : other.(h[k]) if h.key?(k) }
        list = h[:@effects] or return
        effects.each do |e|
          next unless PBEffects.const_defined?(e)
          k = PBEffects.const_get(e)
          list[k] = other.(list[k]) if list[k]
        end
      end

      # Número que resume el combate: si a los dos les da lo mismo, van iguales (mirror: contado desde el otro lado)
      def digest(b, mirror = false)
        Zlib.crc32(Code.dump(essence(b, mirror)))
      end

      def essence(b, mirror = false)
        h = rules(b).merge(positions: b.positions.map { |x| x && vars(x, b, []) }, battlers: b.battlers.each_index.map { |i| (x = b.battlers[i]) && battler(x, b) })
        h[:parties] = [0, 1].map { |side| b.pbParty(side).map { |pk| pk && [POKEMON_SAME.map { |k| settle(pk).instance_variable_get(k) }, pk.moves.map { |m| [m.id, m.pp] }] } }
        h = flip(h) if mirror
        same = ->(x) { x&.reject { |_, v| v.nil? } }
        [same.(h[:vars]), same.(h[:field]), h[:sides].map(&same), h[:positions].map(&same), h[:battlers].map(&same), h[:parties]]
      end
    end
  end
end
