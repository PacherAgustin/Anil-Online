# ---------------------------------------------------------------------------------------------
# AÑIL ONLINE — regalarle objetos y dinero al otro jugador (la página pega este archivo después de online-trade.rb).
#
# Se elige hablándole (A). No hay tope: todo lo que uno tenga, menos los objetos clave y las MO, que cada uno consigue los
# suyos. El otro no tiene que aceptar nada: lo recibe en cuanto queda libre en el mapa.
# Mensajes: G <tipo> <id> …
#   done <id> <para quién> <i: objeto, m: dinero> <objeto> <cuánto>     ·     ack <id>      (ver AnilOnline::Delivery)
# ---------------------------------------------------------------------------------------------
module AnilOnline
  module Gift
    OUTBOX = "gifts"
    INBOX = "gifted"
    extend Delivery

    MOST = 999 # de un mismo objeto, por vez (es lo que entra en un lugar de la mochila: con más, el juego suma una parte)

    @late = [] # regalos que llegaron y falta entregar

    class << self
      def tell(kind, id, *rest)
        AnilOnline.out("o", "G", kind, id, *rest)
      end

      def receive(a)
        kind, id, *rest = a
        return unless id.to_s =~ /\A\h{8}\z/
        case kind
        when "done"
          return if !AnilOnline.in_game? || rest[0].to_i != $player.id || already?(id)
          @late << [id, *rest] unless @late.any? { |g| g[0] == id }
        when "ack" then acked(id)
        end
      end

      # --- Regalar -----------------------------------------------------------------------------------------------

      def offer
        case pbMessage("¿Qué le regalas a #{AnilOnline.friend_name}?", ["Un objeto", "Dinero", "Nada"], 3)
        when 0 then offer_items
        when 1 then offer_money
        end
      end

      # Al terminar se vuelve a la mochila, por si hay algo más para dar
      def offer_items
        name = AnilOnline.friend_name
        loop do
          return AnilOnline.say("No tienes ningún objeto para regalar.") unless anything?
          item = choose_item&.to_s
          return unless item
          has = [$bag.quantity(item.to_sym), MOST].min
          n = has > 1 ? amount("¿Cuántos le regalas a #{name}?", has) { |v| "x#{v}" } : 1
          without = " Te quedas sin ella." if GameData::Item.get(item.to_sym).is_machine? && n == has
          next if n == 0 || !pbConfirmMessage("¿Le regalas #{describe("i", item, n)} a #{name}?#{without}")
          return unless give("i", item, n)
        end
      end

      def offer_money
        name = AnilOnline.friend_name
        return AnilOnline.say("No tienes dinero.") if $player.money <= 0
        n = amount("¿Cuánto dinero le regalas a #{name}?", $player.money, true) { |v| money(v) }
        give("m", "", n) if n > 0 && pbConfirmMessage("¿Le regalas #{money(n)} a #{name}?")
      end

      def anything?
        $bag.pockets.any? { |p| p&.any? { |slot| slot && giveable?(slot[0]) } }
      end

      def giveable?(item)
        data = GameData::Item.get(item.to_sym)
        !data.is_key_item? && !data.is_HM?
      end

      def choose_item
        r = nil
        pbFadeOutIn do
          r = PokemonBagScreen.new(PokemonBag_Scene.new, $bag).pbChooseItemScreen(proc { |i| giveable?(i) })
        end
        r
      end

      # Elegir cuánto: arriba y abajo, un escalón; a los costados, diez. Con B, nada (0). El bloque dice cómo se escribe.
      def amount(question, max, cash = false)
        win = pbCreateMessageWindow
        win.letterbyletter = false
        win.text = question
        gold = pbDisplayGoldWindow(win) if cash
        box = Window_AdvancedTextPokemon.new("")
        box.z = 99_999
        n = [cash ? 100 : 1, max].min
        shown = nil
        loop do
          if n != shown
            pbPlayCursorSE if shown
            box.text = yield(shown = n)
            box.resizeToFit(box.text, Graphics.width)
            pbPositionNearMsgWindow(box, win, :right)
          end
          Graphics.update
          Input.update
          win.update
          box.update
          pbUpdateSceneMap
          if Input.trigger?(Input::USE)
            pbPlayDecisionSE
            return n
          elsif Input.trigger?(Input::BACK)
            pbPlayCancelSE
            return 0
          elsif Input.repeat?(Input::UP) then n = n == max ? 1 : step(n, 1, max, cash)
          elsif Input.repeat?(Input::DOWN) then n = n == first(max, cash) ? max : step(n, -1, max, cash)
          elsif Input.repeat?(Input::RIGHT) then 10.times { n = step(n, 1, max, cash) }
          elsif Input.repeat?(Input::LEFT) then 10.times { n = step(n, -1, max, cash) }
          end
          n = first(max, cash) if n < first(max, cash)
        end
      ensure
        box&.dispose
        gold&.dispose
        pbDisposeMessageWindow(win) if win
        Input.update
      end

      def first(max, cash)
        [cash ? 100 : 1, max].min
      end

      # El valor de al lado. El dinero va de a 100 hasta 5.000, de a 1.000 hasta 10.000, de a 10.000 hasta 100.000, y así
      # (como lo pidieron los jugadores); el último escalón es todo lo que se tiene.
      def step(n, way, max, cash)
        at = way > 0 ? n : n - 1
        s = !cash ? 1 : at < 5_000 ? 100 : at < 10_000 ? 1_000 : 10**(at.to_s.size - 1)
        ((way > 0 ? at / s + 1 : at / s) * s).clamp(first(max, cash), max)
      end

      # Sale de acá, se guarda y se avisa. Devuelve si se pudo.
      def give(kind, what, n)
        name = AnilOnline.friend_name
        to = AnilOnline.connected? ? (AnilOnline.friend || {})[:id].to_i : 0
        if to == 0
          AnilOnline.say("Se cortó la conexión con #{name}. No se regaló nada.")
          return false
        end
        id = format("%08x", rand(2**32))
        change(kind, what, -n)
        unless deliver(id, to, kind, what, n)
          change(kind, what, n)
          AnilOnline.say("No se pudo guardar la partida, así que no se regaló nada.")
          return false
        end
        AnilOnline.log("regalo #{id}: di #{note(kind, what, n)}")
        pbSEPlay("Mart buy item")
        AnilOnline.say("¡Le diste #{describe(kind, what, n)} a #{name}!")
        true
      end

      # --- Recibir -----------------------------------------------------------------------------------------------

      def on_map
        retry_save
        return if @late.empty?
        AnilOnline.doing = BUSY
        got = @late.shift(@late.size).select { |g| take(*g) }
        return if got.empty?
        confirm_saved if AnilOnline.save_game
        got.group_by { |g| g[2, 2] }.each { |(kind, what), same| show(kind, what, same.sum { |g| g[4].to_i }) }
      ensure
        AnilOnline.doing = nil
      end

      # Lo suma a lo de uno. Lo que no se entiende (o es para otra partida) queda sin confirmar.
      def take(id, to, kind, what, n)
        return false if to.to_i != $player.id || done_ids.include?(id)
        n = n.to_i
        good = kind == "m" ? n.between?(1, Settings::MAX_MONEY) : n.between?(1, MOST) && GameData::Item.exists?(what.to_sym) && giveable?(what)
        good &&= change(kind, what, n)
        applied(id) if good
        AnilOnline.log("#{good ? "regalo #{id}: recibí" : "⚠️ regalo #{id}: no se pudo recibir"} #{note(kind, what, n)}")
        good
      end

      def show(kind, what, n)
        pbMessage("\\me[Item get]¡#{AnilOnline.friend_name} te regaló \\c[1]#{describe(kind, what, n)}\\c[0]!\\wtnp[40]")
        $item_log.register(what.to_sym) if kind == "i" && $item_log
      end

      # --- Los dos -----------------------------------------------------------------------------------------------

      def change(kind, what, n)
        if kind == "m"
          $player.money += n
          true
        else
          n > 0 ? $bag.add(what.to_sym, n) : $bag.remove(what.to_sym, -n)
        end
      end

      def describe(kind, what, n)
        return money(n) if kind == "m"
        item = GameData::Item.get(what.to_sym)
        name = if item.is_machine? then "#{item.name} #{GameData::Move.get(item.move).name}"
               else n > 1 ? item.portion_name_plural : item.portion_name
               end
        n > 1 ? "#{n} #{name}" : name
      end

      # (como lo escribe el juego: pbGetGoldString)
      def money(n)
        "#{n.to_s_formatted}$"
      end

      # Para el log
      def note(kind, what, n)
        "#{n} #{kind == "m" ? "de dinero" : what}"
      end
    end
  end
end
