# ---------------------------------------------------------------------------------------------
# AÑIL ONLINE — los mismos Pokémon salvajes en el mapa de los dos (la página pega este archivo después de online-state.rb).
#
# Con «Ver salvajes» prendido en los dos y en el mismo mapa: cada juego hace aparecer los suyos, como siempre, y cerca del
# otro jugador aparecen también allá, el mismo Pokémon en la misma casilla. De cada uno es dueño un solo juego, el que lo
# mueve; el otro tiene su reflejo, quieto, que repite lo que le cuentan. Pelea el dueño: para darle batalla a un reflejo se
# lo pide (de los dos lo consigue uno solo) y al otro jugador ese Pokémon se le va del mapa.
# Si el dueño no puede moverlo (está en un combate, en el menú, o le quedó fuera de la pantalla) se lo pasa al otro.
# Y con los dos en el mismo mapa, los shiny salen un poquito más seguido (también sin «Ver salvajes»): `luck`.
# Mensajes: V <tipo> …
#   here <mapa> <marca> <1: tengo «Ver salvajes» en Sí>
#                            estoy en ese mapa viendo salvajes (0: no). Vale también para empezar de nuevo: contame los tuyos
#   new  <id> <recién aparecido> <x> <y> <dirección> <pasos que le quedan> <tipo de encuentro> <gráfico> <tono> <al azar> <pokémon>
#   at   <id>,<x>,<y>,<dirección>,<cómo>;…     se movieron
#   far  <id>                quedó lejos del otro jugador: su reflejo se borra
#   out  <id> <1: lo peleo yo>                 ya no está
#   take <id>                ¿me lo das? (para pelear)
#   mine <id>                ahora es tuyo
#   no   <id> <1: lo peleo yo>                 no: ya no está
#   bump <id> <dirección>    se chocó con el otro jugador (en el juego, eso también empieza el combate)
# ---------------------------------------------------------------------------------------------
module AnilOnline
  module Wild
    EVERY = 6 # cada cuántos cuadros se miran los cambios
    NEAR = [12, 10].freeze # casillas alrededor del otro jugador (ve 8 y 6): hasta acá se le cuenta
    FAR = [16, 14].freeze # y desde acá se le borra
    ON_SCREEN = [9, 7].freeze
    ASLEEP = 1.0 # s sin que avance mi mapa: no puedo mover a los míos
    ANSWER_WITHIN = 2.5 # s
    MOST = 40 # reflejos a la vez
    KEEP = 100 # los últimos que ya no están
    LOOKS = ["", "Teleport", "Teleport2"].freeze # los dibujos de los que se teletransportan (Abra…); 0: el suyo
    JUMP = 4
    LUCK = 1.5 # juntos, los shiny salen tantas veces más seguido

    # ev: su evento en mi mapa (nada: falta crearlo) · mine: lo muevo yo · told: el otro lo tiene · seen: lo último que se le
    # contó · steps: lo que falta copiar · since: cuándo apareció · data: para crearlo
    One = Struct.new(:id, :ev, :mine, :told, :seen, :steps, :since, :data)

    @list = {}
    @gone = []
    @count = 0

    class << self
      attr_reader :list # (para las pruebas)

      def install
        return unless defined?(Game_PokeEvent) && Game_Map.method_defined?(:spawnPokeEvent) && defined?(OW_ENCOUNTER_SWITCH)
        @ready = true
        # Chocarse con el otro jugador
        AnilWeb.wrap(Game_PokeEvent, :move_generic, "online") do |orig, args, blk|
          AnilOnline::Wild.bump?(self, args[0]) ? nil : __send__(orig, *args, &blk)
        end
        AnilWeb.wrap(Object, :pbTileIsPossible, "online") do |orig, args, blk|
          __send__(orig, *args, &blk) && !AnilOnline.friend_at?($game_map.map_id, *args)
        end
        AnilWeb.wrap(Object, :pbSingleOrDoubleWildBattle, "online") do |orig, args, blk|
          AnilOnline::Wild.claim(args[3]) ? __send__(orig, *args, &blk) : nil
        end
      end

      def tell(kind, *rest)
        AnilOnline.out("o", "V", kind, *rest) if AnilOnline.connected?
      end

      # Cada tantos cuadros, en cualquier pantalla del juego
      def tick
        return unless AnilOnline.friend && AnilOnline.in_game?
        fig = AnilOnline.figures[:player]
        luck(fig && fig.map_id == $game_map.map_id)
        return unless @ready && AnilOnline.compatible?
        map = seeing? ? $game_map : nil
        start_over(map) unless @said == AnilOnline.session && @map.equal?(map)
        look if @map
      end

      def seeing?
        option == 1 && started? && !$game_switches[OW_ENCOUNTER_SWITCH] && $PokemonGlobal.repel.to_i <= 0 && !$PokemonGlobal.infRepel
      end

      # Se conectaron, cambié de mapa o de partida, o empecé o dejé de verlos
      def start_over(map)
        adopt if @map.equal?($game_map)
        @list.clear
        @map = map
        @said = AnilOnline.session
        @first = true
        @tag ||= Random.rand(36**7)
        tell("here", map ? map.map_id : 0, @tag, started? ? option : "")
      end

      def option
        $PokemonSystem.salvajes_visibles_en_ow == 0 ? 1 : 0
      end

      # (antes de recibir el inicial no hay salvajes en el mapa)
      def started?
        $game_variables[55] >= 5
      end

      # El juego sortea cada shiny con 1 entre SHINYPROBABILITY (1000; menos con la cadena de capturas o el amuleto iris): juntos,
      # ese número es más chico. La página lo muestra con un ✨ al lado de los ms.
      def luck(on)
        on = on ? true : false
        return if on == (@lucky || false) || !defined?(SHINYPROBABILITY)
        @lucky = on
        @odds ||= SHINYPROBABILITY
        Object.send(:remove_const, :SHINYPROBABILITY)
        Object.const_set(:SHINYPROBABILITY, on ? (@odds / LUCK).round : @odds)
        AnilOnline.out("j", on ? 1 : 0)
      end

      # Se cortó la conexión: los reflejos quedan como cualquier otro
      def forget
        luck(false)
        adopt
        @list.clear
        @map = @said = @there = nil
      end

      # Los que movía el otro ahora los muevo yo
      def adopt
        @list.each_value { |w| own(w) unless w.mine }
      end

      def own(w)
        w.mine = true
        w.seen = nil
        return unless w.ev
        jump_to(w.ev, *w.steps.last) if w.steps.any?
        w.steps.clear
        free(w.ev)
      end

      def hand_over(w)
        w.mine = false
        w.told = false
        freeze(w.ev) if w.ev
        tell("mine", w.id)
      end

      # Un reflejo no camina solo: queda con el movimiento apagado (si se guarda la partida, también ahí)
      def freeze(ev)
        ev.instance_variable_set(:@move_type, 0)
      end

      def free(ev)
        page = ev.instance_variable_get(:@page)
        ev.instance_variable_set(:@move_type, page.move_type) if page
      end

      # --- Los míos: qué hay de nuevo ------------------------------------------------------------------------

      def look
        now = AnilWeb.wall
        @map.events.each_value { |ev| meet(ev, now) if ev.is_a?(Game_PokeEvent) }
        @first = false
        @list.delete_if do |id, w|
          next false if w.ev.nil? || @map.events[w.ev.id].equal?(w.ev)
          vanished(id) if w.mine
          true
        end
        return unless @there == @map.map_id && (fig = AnilOnline.figures[:player]) && fig.map_id == @there
        fx, fy = fig.tile
        awake = now - (@awake_at || 0) < ASLEEP
        moved = []
        @list.each_value do |w|
          next unless w.mine && (ev = w.ev)
          dx = (ev.x - fx).abs
          dy = (ev.y - fy).abs
          reach = w.told ? FAR : NEAR
          if dx > reach[0] || dy > reach[1]
            tell("far", w.id) if w.told
            w.told = false
            next
          end
          w.told ? change(w, moved) : show(w, now)
          if fig.activity == FREE && dx <= ON_SCREEN[0] && dy <= ON_SCREEN[1] && !(awake && ev.should_update?)
            tell("at", moved.join(";")) if moved.any?
            moved.clear
            hand_over(w)
          end
        end
        tell("at", moved.join(";")) if moved.any?
      end

      # ¿Apareció un salvaje, o venía con el mapa? (false: el que estoy peleando; :fight o :gone: se lo llevó el otro)
      def meet(ev, now)
        id = ev.instance_variable_get(:@anil_wild)
        return if id == false || id.is_a?(Symbol) || !ev.pokemon || (id && (w = @list[id]) && w.ev.equal?(ev))
        if !id || w || @gone.include?(id)
          id = "#{@tag.to_s(36)}#{(@count += 1).to_s(36)}"
          ev.instance_variable_set(:@anil_wild, id)
        end
        free(ev)
        @list[id] = One.new(id, ev, true, false, nil, [], @first ? nil : now)
      end

      def vanished(id, fight = false)
        bury(id)
        @fight = id if fight
        tell("out", id, fight ? 1 : 0)
      end

      # (para no volver a mostrarlo ni pelearlo, si después de un corte el otro todavía lo tiene)
      def bury(id)
        @gone << id unless @gone.include?(id)
        @gone.shift if @gone.size > KEEP
      end

      def state(ev)
        look = ev.instance_variable_get(:@character_name).to_s
        [ev.x, ev.y, ev.direction, look.empty? ? 3 : LOOKS.index(look) || 0]
      end

      def show(w, now)
        ev = w.ev
        g = ev.instance_variable_get(:@page).graphic
        pk = ev.pokemon
        w.data ||= [encounter(ev), g.character_name, g.character_hue.to_i, pk.respond_to?(:randomized?) && pk.randomized? ? 1 : 0, Trade.pack(pk)]
        w.seen = state(ev)
        w.told = true
        tell("new", w.id, w.since && now - w.since < 1 ? 1 : 0, *w.seen[0, 3], ev.remaining_steps, *w.data)
      end

      # Con qué tipo de encuentro apareció (hierba, cueva, agua…): lo dicen los comandos de su evento
      def encounter(ev)
        ev.list.each { |c| return $1 if c.parameters[0].to_s =~ /encounter_type = :(\w+)/ }
        ""
      end

      def change(w, moved)
        now = state(w.ev)
        return if now == w.seen
        jumps = w.ev.jumping? && (!w.seen || now[0, 2] != w.seen[0, 2])
        w.seen = now
        moved << [w.id, *now[0, 3], now[3] + (jumps ? JUMP : 0)].join(",")
      end

      # Los combates: solo pelea el dueño. Devuelve si se puede.
      def claim(pk)
        ev = $game_map.events.each_value.find { |e| e.is_a?(Game_PokeEvent) && e.pokemon.equal?(pk) }
        return true unless ev
        id = ev.instance_variable_get(:@anil_wild) # (sin id: recién apareció, el otro no lo conoce)
        lost = id if id.is_a?(Symbol) # (se lo llevó justo cuando yo lo tocaba)
        if id.is_a?(String)
          w = @list[id]
          lost = ask(w) if w && !w.mine
          @list.delete(id)
          vanished(id, true) unless lost
        end
        ev.instance_variable_set(:@anil_wild, false)
        return true unless lost
        AnilOnline.say(lost == :fight ? "¡#{AnilOnline.friend_name} se te adelantó! Ya está luchando contra ese Pokémon." : "¡El Pokémon salvaje se fue!")
        false
      rescue StandardError => e
        AnilOnline.report("salvaje", e)
        true
      end

      # Se lo pido al dueño. Devuelve por qué no se puede, o nada.
      def ask(w)
        @ask = [w.id, nil]
        tell("take", w.id)
        t = AnilWeb.wall
        until @ask[1] || !AnilOnline.connected? || AnilWeb.wall - t > ANSWER_WITHIN
          Graphics.update
          Input.update
          pbUpdateSceneMap
        end
        AnilOnline.log("salvaje: lo pedí (#{@ask[1] || "sin respuesta"}, #{((AnilWeb.wall - t) * 1000).round} ms)")
        @ask[1] == :yes ? nil : @ask[1]
      ensure
        @ask = nil
      end

      # El mío quiere caminar a la casilla del otro jugador
      def bump?(ev, dir)
        return false if !AnilOnline.connected? || !(w = @list[ev.instance_variable_get(:@anil_wild)]) || !w.mine
        x = ev.x + (dir == 6 ? 1 : dir == 4 ? -1 : 0)
        y = ev.y + (dir == 2 ? 1 : dir == 8 ? -1 : 0)
        return false unless AnilOnline.friend_at?($game_map.map_id, x, y)
        ev.turn_generic(dir)
        ev.instance_variable_set(:@stop_count, 0)
        tell("bump", w.id, dir) if w.told
        true
      end

      # --- Los del otro --------------------------------------------------------------------------------------

      def receive(a)
        return unless @ready && AnilOnline.in_game?
        kind, id, *rest = a
        return here(id, *rest[0, 2]) if kind == "here"
        return moves(id.to_s) if kind == "at"
        return unless id.to_s =~ /\A[0-9a-z]{2,16}\z/
        w = @list[id]
        case kind
        when "new" then known(id, w, rest)
        when "far" then remove(w) if w && !w.mine
        when "out" then gone(id, w, rest[0] == "1")
        when "take" # (si ya no era mío, es que le está llegando mi «mine»)
          got = @ask == [id, :yes] # (me lo acaba de dar, y ya empiezo a pelearlo)
          w && !got ? w.mine && hand_over(w) : tell("no", id, got || @fight == id ? 1 : 0)
        when "mine"
          return (tell("out", id, 0) if @map && @there == @map.map_id) unless w
          return if w.mine
          own(w)
          w.told = true
          @ask[1] ||= :yes if @ask && @ask[0] == id
        when "no" then @ask[1] ||= rest[0] == "1" ? :fight : :gone if @ask && @ask[0] == id
        when "bump"
          dir = AnilOnline.int(rest[0], 2..8)
          w.ev.check_event_trigger_touch(dir) if w && !w.mine && w.ev && dir && AnilOnline.activity == FREE
        end
      end

      # Cada vez que uno dice dónde está, empieza de cero: lo que movía él lo muevo yo, y le cuento los míos
      def here(map, tag, his = "")
        @there = AnilOnline.int(map, 1..999)
        @his_tag = tag.to_s[/\A\d{1,12}\z/].to_i
        adopt
        @list.each_value { |w| w.told = false }
        hint(his) if started? && %w[0 1].include?(his) && his != option.to_s
      end

      # Uno los ve y el otro no: se les cuenta, una sola vez
      def hint(his)
        return if @hinted
        @hinted = true
        AnilOnline.news(his == "1" ? "ve a los Pokémon salvajes en el mapa. Con «Ver salvajes» en Sí (Opciones), los dos ven los mismos." : "tiene «Ver salvajes» en No (Opciones). Con Sí en los dos, ven los mismos Pokémon en el mapa.")
      end

      def known(id, w, f)
        return tell("out", id, 0) if @gone.include?(id)
        return unless @map && @there == @map.map_id
        x = AnilOnline.int(f[1], 0..999)
        y = AnilOnline.int(f[2], 0..999)
        dir = AnilOnline.int(f[3], 2..8)
        return unless x && y && dir && dir.even? && @map.valid?(x, y)
        if w && w.mine
          # Los dos lo tenemos como propio (después de un corte): queda para el de la marca más chica
          return w.told = false if @tag < @his_tag
          w.mine = w.told = false
          freeze(w.ev) if w.ev
        end
        return w.steps.replace([[x, y, dir, 0]]) if w
        return if @list.size >= MOST
        @list[id] = One.new(id, nil, false, false, nil, [], nil, [f[0] == "1", x, y, dir, *f[4..9]])
      end

      def moves(text)
        text.split(";").each do |t|
          id, *n = t.split(",")
          next unless (w = @list[id]) && !w.mine
          x, y, dir, how = n.map { |v| AnilOnline.int(v, 0..999) }
          next unless x && y && dir && how && dir.between?(2, 8) && dir.even? && how < 8 && @map.valid?(x, y)
          w.steps << [x, y, dir, how]
          w.steps.shift if w.steps.size > 8 # (mientras estoy en un combate)
        end
      end

      def gone(id, w, fight)
        bury(id)
        why = fight ? :fight : :gone
        @ask[1] ||= why if @ask && @ask[0] == id
        remove(w, why) if w
      end

      # (si ya empezó su evento, queda anotado: `claim` no lo deja pelear, y al terminar se borra solo)
      def remove(w, why = nil)
        @list.delete(w.id)
        ev = w.ev
        return if !ev || !@map.events[ev.id].equal?(ev)
        if ev.starting || (@ask && @ask[0] == w.id) || (pbMapInterpreterRunning? && ev.lock?)
          return ev.instance_variable_set(:@anil_wild, why || :gone)
        end
        return @map.events.delete(ev.id) unless drawn?
        why ? ev.removeThisEventfromMap : @map.removeThisEventfromMap(ev.id)
      end

      # ¿El mapa está dibujado? (en un combate, el juego borra sus dibujos)
      def drawn?
        $scene.is_a?(Scene_Map) && $scene.spritesets && $scene.spritesets[@map.map_id] ? true : false
      end

      # --- En el mapa, cada cuadro (también con un mensaje en pantalla) --------------------------------------

      def frame
        return unless @ready && $game_map
        @awake_at = AnilWeb.wall unless $game_temp.in_menu || $game_temp.in_battle
        thaw unless @thawed.equal?($game_map)
        return if @list.empty? || !@map.equal?($game_map) || !drawn?
        # (de a uno por cuadro: crearlo tarda unos milisegundos)
        w = @list.each_value.find { |o| o.ev.nil? }
        create(w) if w
        @list.each_value { |o| follow(o) if o.steps.any? && o.ev }
      end

      # Una partida guardada con reflejos en el mapa: que caminen
      def thaw
        @thawed = $game_map
        $game_map.events.each_value { |ev| free(ev) if ev.is_a?(Game_PokeEvent) && ev.instance_variable_get(:@anil_wild) }
      end

      def create(w)
        fresh, x, y, dir, left, type, name, hue, random, text = w.data
        x, y, dir = w.steps.last if w.steps.any?
        pk = State.as_told { Trade.unpack(text.to_s) }
        pk.owner = Pokemon::Owner.new_from_trainer($player)
        pk.randomized = true if random == "1" && pk.respond_to?(:randomized=)
        ev = w.ev = spawn(x, y, pk, type)
        ev.instance_variable_set(:@anil_wild, w.id)
        ev.direction = dir
        ev.remaining_steps = AnilOnline.int(left, 0..9999) || 10
        wear(ev, name.to_s, AnilOnline.int(hue, 0..360) || 0)
        w.steps.clear
        w.data = nil
        freeze(ev) unless w.mine
        return unless fresh
        animacion_al_desaparecer_poke(x, y) # (es la misma con la que aparecen)
        pbPlayCryOnOverworld(pk.species, pk.form)
      rescue StandardError => e
        @list.delete(w.id)
        AnilOnline.log("⚠️ salvaje del otro: #{e.class}: #{e.message} (#{(e.backtrace || [])[0]})")
      end

      # Lo crea el juego. Ahí vuelve a sortear si es shiny: se le da un doble al que no se le puede cambiar.
      def spawn(x, y, pk, type)
        twin = pk.clone
        %i[shiny= super_shiny=].each { |m| twin.define_singleton_method(m) { |v| v } }
        was = [$game_temp.encounter_type, $game_switches[SHINYZADOR_SWTICH]]
        $game_temp.encounter_type = GameData::EncounterType.exists?(type.to_s.to_sym) ? type.to_sym : $PokemonEncounters.encounter_type_on_tile(x, y)
        @map.spawnPokeEvent(x, y, twin)
        ev = @map.events[@map.events.keys.max]
        raise "sin evento" unless ev.is_a?(Game_PokeEvent) && ev.pokemon.equal?(twin)
        ev.pokemon = pk
        ev
      ensure
        $game_temp.encounter_type, $game_switches[SHINYZADOR_SWTICH] = was if was
      end

      # (Ditto toma el dibujo de otro, al azar)
      def wear(ev, name, hue)
        return if name.empty? || name.size > 80 || name =~ /\.\.|[\\:\0]|\A\// || !pbResolveBitmap("Graphics/Characters/" + name)
        g = ev.instance_variable_get(:@page).graphic
        g.character_name = ev.character_name = name
        g.character_hue = ev.character_hue = hue
      end

      # Un reflejo repite el paso que dio el otro
      def follow(w)
        ev = w.ev
        return if ev.starting
        while (step = w.steps[0])
          busy = ev.moving? || ev.jumping?
          return if busy && ev.should_update? && w.steps.size < 4
          x, y, dir, how = w.steps.shift
          look = how % JUMP == 0 ? ev.instance_variable_get(:@page).graphic.character_name : LOOKS[how % JUMP] || ""
          ev.character_name = look unless ev.character_name == look
          dx = x - ev.x
          dy = y - ev.y
          if dx == 0 && dy == 0
            ev.direction = dir
          elsif !busy && ev.should_update? && $game_player.x == x && $game_player.y == y
            ev.check_event_trigger_touch(dir)
          elsif busy || !ev.should_update? || dx.abs + dy.abs > (how >= JUMP ? 2 : 1)
            jump_to(ev, *step)
          else
            go(ev, x, y, dir, how >= JUMP)
          end
        end
      end

      def go(ev, x, y, dir, jump)
        ev.remaining_steps -= 1
        if jump
          ev.through = true
          ev.jump(x - ev.x, y - ev.y)
          ev.through = false
        else
          ev.instance_exec do
            @direction = dir
            @move_initial_x = @x
            @move_initial_y = @y
            @x = x
            @y = y
            @move_timer = 0.0
            voe_increase_steps
          end
        end
      end

      def jump_to(ev, x, y, dir, _how = 0)
        %i[@move_timer @jump_timer].each { |v| ev.instance_variable_set(v, nil) }
        ev.moveto(x, y)
        ev.direction = dir
      end
    end
  end
end
