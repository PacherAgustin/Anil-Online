# ---------------------------------------------------------------------------------------------
# AÑIL ONLINE — intercambio de Pokémon con el otro jugador (la página pega este archivo después de online.rb).
#
# Las piezas son las del propio juego (plugin «Cable Club»: cómo se escribe un Pokémon, la elección y la animación); acá
# está solo el acuerdo entre los dos teléfonos. Mensajes: T <tipo> <id> …  (el id lo pone el que invita)
#   ask  <id>                   ¿intercambiamos?
#   yes  <id>  ·  no <id>       (no = ahora no puede o no quiere)
#   mon  <id> <pokémon>         lo que ofrece cada uno
#   ok   <id>                   acepto exactamente esos dos
#   stop <id>                   se cancela
#   undo <id>                   el invitado pide cancelar después de su «ok»; el otro contesta «stop» si todavía no lo cerró
#   done <id> <para quién> <personalID del que entrega> <pokémon que recibe>    cerrado
#   ack  <id>                   recibido y guardado
#
# Para que un corte no pierda ni duplique un Pokémon, uno solo decide: el que invitó. Cuando tiene los dos «ok» hace su
# parte, guarda la partida con el aviso «done» pendiente adentro y recién ahí avisa (si no puede guardar, se deshace). Si
# el aviso no llega, lo repite cada vez que se vuelven a encontrar hasta recibir «ack»; el otro lo aplica una sola vez
# (guarda los ids ya hechos) y contesta «ack» recién cuando pudo guardar.
# Un intercambio nuevo nunca se cierra con uno viejo a medias: los «done» repetidos salen con cada saludo, antes que
# cualquier otro mensaje, así que al recibir el «mon» del otro ya se sabe si faltaba completar algo.
# ---------------------------------------------------------------------------------------------
module AnilOnline
  module Trade
    ANSWER_WITHIN = 4.0 # s para mostrar una invitación (si en ese rato el jugador no quedó libre, se contesta que no)
    KEEP_DONE = 300 # ids de intercambios hechos que se recuerdan
    # Lo que un Pokémon lleva hecho para evolucionar (pasos, daño de retroceso, usos de un movimiento…)
    PROGRESS = %i[@evo_recoil_count @evo_step_count].freeze
    PROGRESS_BY_KEY = %i[@evo_move_count @evo_crest_count].freeze

    Deal = Struct.new(:id, :asker, :session, :answer, :theirs, :their_ok, :done, :over, :closed, :at, :to)

    @deal = nil # el intercambio en curso
    @asked = nil # invitación recibida que falta mostrar
    @late = [] # «done» que llegaron tarde (después de un corte)
    @unsaved = [] # intercambios completos acá que todavía no se pudieron guardar (sin «ack»)
    @retry_at = 0.0

    class << self
      def tell(kind, id, *rest)
        AnilOnline.out("o", "T", kind, id, *rest)
      end

      # --- Mensajes (llegan en cualquier momento: acá solo se anotan) ------------------------------------------

      def receive(a)
        kind, id, *rest = a
        return unless id.to_s =~ /\A\h{8}\z/
        d = @deal if @deal && @deal.id == id && @deal.session == AnilOnline.session
        case kind
        when "ask" then asked(id)
        when "yes" then d.answer = :yes if d
        when "no" then d.answer = :no if d
        when "mon" then d.theirs ||= rest[0].to_s if d
        when "ok" then d.their_ok = true if d && d.asker
        when "stop"
          d.over ||= :stop if d && !d.closed
          @asked = nil if @asked && @asked.id == id
        when "undo"
          if !d || !d.closed
            d.over ||= :stop if d
            tell("stop", id)
          end
        when "done" then finished(d, id, rest)
        when "ack" then AnilOnline.saved["trades"]&.reject! { |t| t[0] == id } if AnilOnline.in_game?
        end
      end

      def asked(id)
        if @deal && !@deal.answer && @deal.asker
          # Los dos invitaron a la vez: vale el id más chico
          return if @deal.id < id
          @deal.over = :crossed
        elsif @deal || AnilOnline.activity != FREE || !AnilOnline.compatible?
          return tell("no", id)
        end
        @asked = Deal.new(id, false, AnilOnline.session)
        @asked.at = AnilWeb.wall
      end

      def finished(deal, id, rest)
        return unless AnilOnline.in_game? && rest[0].to_i == $player.id
        # (hecho pero sin poder guardar: el «ack» sale cuando se guarde)
        return @unsaved.include?(id) ? nil : tell("ack", id) if done_ids.include?(id)
        data = [id, rest[1].to_i, rest[2].to_s, rest[0].to_i]
        deal && !deal.asker ? deal.done = data : (@late << data unless @late.any? { |l| l[0] == id })
      end

      # Se encontraron (o se volvieron a encontrar): se repiten los avisos que no se confirmaron
      def greeted
        return unless AnilOnline.in_game?
        (AnilOnline.saved["trades"] || []).each { |id, to, pid, text| tell("done", id, to, pid, text) if to == AnilOnline.friend[:id] }
      end

      def done_ids
        AnilOnline.saved["traded"] ||= []
      end

      # --- En el mapa, con el jugador libre --------------------------------------------------------------------

      def on_map
        retry_save if @unsaved.any?
        return settle_late if @late.any?
        return unless (d = @asked)
        @asked = nil
        return if d.session != AnilOnline.session
        return tell("no", d.id) if AnilWeb.wall - d.at > ANSWER_WITHIN
        AnilOnline.doing = TRADING
        @deal = d
        if pbConfirmMessage("#{AnilOnline.friend_name} quiere intercambiar un Pokémon contigo. ¿Aceptas?") && !over?(d)
          AnilOnline.introduce
          tell("yes", d.id)
          run(d)
        elsif over?(d)
          tell_over(d)
        else
          tell("no", d.id)
        end
      rescue StandardError
        tell("stop", d.id) if d # (que el otro no se quede esperando)
        raise
      ensure
        if d
          @deal = nil
          AnilOnline.doing = nil
        end
      end

      def invite
        AnilOnline.doing = TRADING
        d = @deal = Deal.new(format("%08x", rand(2**32)), true, AnilOnline.session)
        d.to = AnilOnline.friend[:id]
        AnilOnline.introduce
        tell("ask", d.id)
        r = AnilOnline.wait_for("Esperando a que #{AnilOnline.friend_name} acepte") { d.answer || over?(d) }
        case r
        when :yes then run(d)
        when :no then AnilOnline.say("#{AnilOnline.friend_name} no puede intercambiar ahora.")
        when :cancel then tell("stop", d.id)
        when :crossed # (sigue con la invitación del otro, que se muestra enseguida)
        else tell_over(d)
        end
      rescue StandardError
        tell("stop", d.id) if d
        raise
      ensure
        @deal = nil
      end

      # --- El intercambio --------------------------------------------------------------------------------------

      def over?(d)
        d.over ||= :lost if !AnilOnline.connected? || d.session != AnilOnline.session
        d.over
      end

      def tell_over(d)
        name = AnilOnline.friend_name
        AnilOnline.say(d.over == :lost ? "Se cortó la conexión con #{name}. No se intercambió nada." : "#{name} canceló el intercambio.")
      end

      def cancel(d, text = nil)
        return tell_over(d) if over?(d)
        tell("stop", d.id)
        AnilOnline.say(text || "Cancelaste el intercambio.")
      end

      def run(d)
        settle_late
        name = AnilOnline.friend_name
        mine = choose
        return cancel(d) unless mine
        return tell_over(d) if over?(d)
        text = pack(mine)
        tell("mon", d.id, text)
        r = AnilOnline.wait_for("Esperando a que #{name} elija un Pokémon") { (:mon if d.theirs) || over?(d) }
        return cancel(d) if r == :cancel
        return tell_over(d) unless r == :mon
        return cancel(d, "Primero hay que completar un intercambio que quedó a medias.") if @late.any?
        begin
          theirs = unpack(d.theirs)
        rescue StandardError => e
          AnilOnline.log("⚠️ intercambio: no se entendió el Pokémon del otro: #{e.class}: #{e.message}")
          return cancel(d, "No se pudo leer el Pokémon de #{name}. No se intercambió nada.")
        end
        rest = $player.party.reject { |p| p.equal?(mine) }
        return cancel(d, "No puedes quedarte sin ningún Pokémon que pueda luchar.") if (rest + [theirs]).none? { |p| p && !p.egg? && p.hp > 0 }
        return unless agree(d, mine, theirs)
        d.asker ? close(d, mine, theirs, text) : wait_close(d, mine, theirs)
      end

      def choose
        loop do
          i = CableClub.choose_pokemon
          return nil if !i || i < 0
          pk = $player.party[i]
          # (muerte permanente: al otro no le serviría de nada, o volvería a la vida si no juega con esa regla)
          next AnilOnline.say("#{clean(pk.name)} murió en tu desafío. No se puede intercambiar.") if pk.respond_to?(:perma_faint) && pk.perma_faint
          return pk unless pk.cannot_trade || pk.shadowPokemon?
          AnilOnline.say("Ese Pokémon no se puede intercambiar.")
        end
      end

      def describe(pk)
        return "un Huevo" if pk.egg?
        n = clean(pk.name)
        n == pk.speciesName ? "#{n} (Nv. #{pk.level})" : "#{n} (#{pk.speciesName}, Nv. #{pk.level})"
      end

      def clean(text)
        text.to_s.delete("\\\\<>")
      end

      def agree(d, mine, theirs)
        name = AnilOnline.friend_name
        text = "#{name} ofrece #{describe(theirs)} por #{describe(mine)}."
        loop do
          return tell_over(d) && false if over?(d)
          case pbMessage(text, ["Ver el de #{name}", "Ver el mío", "Aceptar", "Rechazar"], 4)
          # (una copia: en esa pantalla se puede cambiar el orden de los movimientos, y lo que llega tiene que ser lo que salió)
          when 0 then CableClub.check_pokemon(theirs.clone)
          when 1 then CableClub.check_pokemon(mine.clone)
          when 2 then return over?(d) ? (tell_over(d) && false) : true
          else return cancel(d) && false
          end
        end
      end

      # El que invitó: espera el «ok» del otro y lo cierra
      def close(d, mine, theirs, text)
        name = AnilOnline.friend_name
        r = AnilOnline.wait_for("Esperando a que #{name} acepte") { (:ok if d.their_ok) || over?(d) }
        return cancel(d) if r == :cancel
        return tell_over(d) unless r == :ok
        d.closed = true
        swap(mine, theirs)
        list = (AnilOnline.saved["trades"] ||= [])
        list << [d.id, d.to, theirs.personalID, text]
        unless AnilOnline.save_game
          # Sin poder guardar, un cierre del juego dejaría el mismo Pokémon en los dos lados: se deshace
          list.pop
          swap(theirs, mine)
          tell("stop", d.id)
          return AnilOnline.say("No se pudo guardar la partida, así que no se intercambió nada.")
        end
        tell("done", d.id, d.to, theirs.personalID, text)
        AnilOnline.log("intercambio #{d.id}: #{mine.species} por #{theirs.species}, cerrado")
        show(mine, theirs)
      end

      # El invitado: avisa que acepta y espera a que el otro lo cierre
      def wait_close(d, mine, theirs)
        name = AnilOnline.friend_name
        tell("ok", d.id)
        r = AnilOnline.wait_for("Esperando a que #{name} acepte") { (:done if d.done) || over?(d) }
        if r == :cancel
          tell("undo", d.id)
          r = AnilOnline.wait_for("Cancelando", cancel: false) { (:done if d.done) || over?(d) }
        end
        if r == :done
          swap(mine, theirs)
          settled(d.id)
          AnilOnline.log("intercambio #{d.id}: #{mine.species} por #{theirs.species}, hecho")
          show(mine, theirs)
        elsif d.over == :lost
          AnilOnline.say("Se cortó la conexión con #{name}. Si alcanzó a cerrarse, se completa solo cuando se vuelvan a conectar.")
        else
          tell_over(d)
        end
      end

      def settle_late
        settle(*@late.shift) while @late.any?
      end

      # Un «done» que llegó después de un corte: se completa ahora
      def settle(id, pid, text, to)
        return if done_ids.include?(id) || to != $player.id # (¿se abrió otra partida mientras tanto?)
        before = AnilOnline.doing
        AnilOnline.doing = TRADING
        theirs = unpack(text)
        mine = swap(pid, theirs)
        settled(id)
        AnilOnline.log("intercambio #{id}: completado después de un corte (#{mine ? mine.species : "el entregado ya no estaba"} por #{theirs.species})")
        AnilOnline.say("Se completó el intercambio con #{AnilOnline.friend_name} que había quedado a medias.")
        mine ? show(mine, theirs) : AnilOnline.say("¡Recibiste #{describe(theirs)}!")
      ensure
        AnilOnline.doing = before
      end

      def settled(id)
        done_ids << id
        done_ids.shift while done_ids.size > KEEP_DONE
        @unsaved << id
        confirm_saved if AnilOnline.save_game
      end

      # La partida se guardó con esos intercambios adentro: recién ahora el otro puede dejar de repetirlos
      def confirm_saved
        @unsaved.each { |id| tell("ack", id) if done_ids.include?(id) }
        @unsaved.clear
      end

      def retry_save
        now = AnilWeb.wall
        return if now < @retry_at
        @retry_at = now + 30
        confirm_saved if AnilOnline.save_game
      end

      # Pone el Pokémon recibido en el lugar del entregado (equipo o PC). `mine`: el Pokémon o su personalID.
      def swap(mine, theirs)
        same = mine.is_a?(Integer) ? ->(p) { p && p.personalID == mine } : ->(p) { p.equal?(mine) }
        if (i = $player.party.index(&same))
          old = $player.party[i]
          $player.party[i] = theirs
          return old
        end
        (0...$PokemonStorage.maxBoxes).each do |b|
          (0...$PokemonStorage.maxPokemon(b)).each do |j|
            next unless same.call(old = $PokemonStorage[b, j])
            $PokemonStorage[b, j] = theirs
            return old
          end
        end
        $player.party.size < Settings::MAX_PARTY_SIZE ? $player.party << theirs : $PokemonStorage.pbStoreCaught(theirs)
        nil
      end

      # La animación del juego (ahí evolucionan los que evolucionan por intercambio)
      def show(mine, theirs)
        $stats.trade_count += 1
        $player.register_online_trade if $player.respond_to?(:register_online_trade)
        $player.pokedex.register(theirs)
        $player.pokedex.set_owned(theirs.species)
        begin
          pbFadeOutInWithMusic do
            scene = PokemonTrade_Scene.new
            scene.pbStartScreen(mine, theirs, $player.name, AnilOnline.friend_name)
            scene.pbTrade
            scene.pbEndScreen
          end
        rescue StandardError => e
          AnilOnline.report("animación del intercambio", e) # (el intercambio ya está hecho y guardado)
        end
        FollowingPkmn.refresh(false) if defined?(FollowingPkmn) && FollowingPkmn.respond_to?(:refresh)
        saved = AnilOnline.save_game
        confirm_saved if saved
        AnilOnline.say(saved ? "La partida se guardó." : "No se pudo guardar la partida. Guárdala tú desde el menú.")
      end

      # --- Un Pokémon como texto -------------------------------------------------------------------------------

      # El escritor del plugin no protege las comas de los nombres (el lector sí las entiende): se corrige acá
      def writer
        w = RecordWriter.new
        w.define_singleton_method(:escape!) { |s| s.to_s.gsub(/[\\,]/) { |c| "\\" + c } }
        w
      end

      def pack(pk)
        w = writer
        CableClub.write_pkmn(w, pk)
        # Lo que el plugin no manda (él cura al equipo antes): vida, estado, PP y marcas
        w.int(pk.hp)
        w.sym(pk.status)
        w.int(pk.statusCount)
        w.bool(pk.respond_to?(:perma_faint) && pk.perma_faint ? true : false)
        pk.moves.each { |m| w.int(m.pp) }
        marks = Array(pk.markings)
        w.int(marks.size)
        marks.each { |m| w.int(m.to_i) }
        # Sin esto, al evolucionar allá se quedaría con la habilidad de antes o empezaría de cero lo que lleva hecho
        w.int(pk.ability_index)
        PROGRESS.each { |v| w.int(pk.instance_variable_get(v).to_i) }
        PROGRESS_BY_KEY.each do |v|
          h = pk.instance_variable_get(v)
          h = {} unless h.is_a?(Hash)
          w.int(h.size)
          h.each { |k, n| w.sym(k) && w.int(n.to_i) }
        end
        w.line!.chomp.gsub(/[%\t\r\n]/) { |c| format("%%%02X", c.ord) }
      end

      def unpack(text)
        r = RecordParser.new(text.gsub(/%(\h\h)/) { $1.hex.chr })
        pk = CableClub.parse_pkmn(r)
        hp = r.int
        status = r.sym
        count = r.int
        dead = r.bool
        pk.moves.each { |m| m.pp = r.int.clamp(0, m.total_pp) }
        pk.markings = Array.new(r.int.clamp(0, 12)) { r.int }
        ability = pk.ability_id
        pk.ability_index = r.int.clamp(0, 9)
        pk.ability = ability
        PROGRESS.each { |v| pk.instance_variable_set(v, r.int) }
        PROGRESS_BY_KEY.each { |v| pk.instance_variable_set(v, Array.new(r.int.clamp(0, 99)) { [r.sym, r.int] }.to_h) }
        pk.name = pk.name.to_s[0, 16]
        raise "nivel #{pk.level}" unless pk.level.between?(1, 100)
        raise "sin movimientos" if pk.moves.empty? && !pk.egg?
        pk.calc_stats
        pk.status = status if GameData::Status.exists?(status)
        pk.statusCount = count
        # (debilitado en una partida sin muerte permanente: en una con esa regla llegaría muerto)
        hp = 1 if hp <= 0 && !dead && defined?(ChallengeModes) && ChallengeModes.on?(:PERMAFAINT)
        pk.hp = hp.clamp(0, pk.totalhp)
        pk.perma_faint = true if dead && pk.respond_to?(:perma_faint=)
        pk
      ensure
        RandomizedChallenge.resume_random_species if defined?(RandomizedChallenge) && RandomizedChallenge.enabled?
      end
    end
  end
end
