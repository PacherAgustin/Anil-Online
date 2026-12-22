# ---------------------------------------------------------------------------------------------
# AÑIL ONLINE — traba de gimnasios: nadie deja atrás al otro (la página pega este archivo después de online-trade.rb).
#
# Regla de los jugadores: para desafiar un gimnasio, el otro tiene que haber ganado todos los anteriores, y hay que estar
# conectados los dos. Jugando solo se puede ganar únicamente un gimnasio que el otro ya ganó (el que quedó atrás lo
# alcanza cuando quiera). La Liga cuenta como un gimnasio más: hacen falta las 8 medallas del otro.
#
# Las medallas del otro llegan en su saludo (H) y quedan guardadas en la partida, para saberlas también sin conexión. Una
# partida que nunca se conectó con nadie no tiene traba.
#
# El líder se reconoce por el evento del juego: es el que entrega la medalla («$player.badges[n]=true»). Mientras no se
# puede, el evento no arranca y sale un mensaje.
# ---------------------------------------------------------------------------------------------
module AnilOnline
  module Gyms
    BADGES = 8
    LEAGUE = BADGES # «gimnasio» número 9
    GIVES_BADGE = /\$player\.badges\[(\d)\]\s*=\s*true/
    FIRST_OF_LEAGUE = /TrainerBattle\.start\(:ALTOMANDO1\b/
    FORGET_AFTER = 7 * 24 * 3600 # s sin jugar juntos para poder sacar la traba (si el otro dejó de jugar)

    @lists = {} # evento (lista de comandos) → número de gimnasio
    @notice = nil

    class << self
      def mask
        ($player.badges || []).first(BADGES).each_with_index.sum { |b, i| b ? 1 << i : 0 }
      end

      # Lo último que se supo del otro jugador (guardado en la partida), o nil si esta partida es de uno solo
      def friend
        f = AnilOnline.saved["friend"]
        f.is_a?(Hash) ? f : nil
      end

      # Con el otro en el juego: se anotan sus medallas en la partida de acá
      def remember
        f = AnilOnline.friend
        return if !f || f[:id].to_i == 0 || !f[:badges]
        now = Time.now.to_i
        old = friend
        return if old && old["id"] == f[:id] && old["name"] == f[:name] && old["badges"] == f[:badges] && now - old["seen"].to_i < 60
        AnilOnline.saved["friend"] = { "id" => f[:id], "name" => f[:name], "badges" => f[:badges], "seen" => now }
      end

      # ¿El otro está jugando ahora, conectado?
      def together?
        f = AnilOnline.friend
        AnilOnline.connected? && f && f[:id].to_i != 0 ? true : false
      end

      # Por qué no se puede desafiar el gimnasio `n` (0 a 7, o LEAGUE): :behind, :alone o nil si se puede
      def reason(n)
        f = friend
        return nil unless f
        has = f["badges"].to_i
        need = (1 << n) - 1
        return :behind if has & need != need
        return nil if n == LEAGUE || together? || has[n] == 1
        :alone
      end

      # Número de gimnasio del evento (de la página que está activa), o nil
      def number(event)
        list = event.list
        return nil unless list
        @lists.clear if @lists.size > 500
        @lists.fetch(list.object_id) do |id|
          n = nil
          list.each do |c|
            next unless c.code == 355 || c.code == 655 || c.code == 111
            text = c.parameters.join(" ")
            if (m = GIVES_BADGE.match(text)) then break n = m[1].to_i
            elsif FIRST_OF_LEAGUE.match?(text) then n = LEAGUE
            end
          end
          @lists[id] = n
        end
      end

      # Lo pregunta Game_Event#start
      def blocked?(event)
        return false if !AnilOnline.in_game? || !friend
        n = number(event)
        why = n && reason(n)
        return false unless why
        @notice ||= [n, why, event.over_trigger?]
        true
      rescue StandardError => e
        AnilOnline.trouble("gimnasios", e)
        false
      end

      def on_map
        remember
        return unless @notice
        n, why, step_back = @notice
        @notice = nil
        explain(n, why)
        # (Koga: el evento está en el piso) un paso atrás, para que no quede parado encima
        pbMoveRoute($game_player, [PBMoveRoute::BACKWARD]) if step_back
      end

      def explain(n, why)
        f = friend
        name = f["name"].to_s.empty? ? "tu amigo" : f["name"]
        AnilOnline.doing = BUSY
        AnilOnline.say(
          if why == :alone then "Este Gimnasio se desafía con #{name} conectado, para que nadie quede atrás."
          elsif n == LEAGUE then "Todavía no puedes desafiar a la Liga: #{name} tiene que conseguir las #{BADGES} medallas."
          else "Todavía no puedes desafiar este Gimnasio: #{name} tiene que vencer antes al líder anterior."
          end
        )
        return if together? || Time.now.to_i - f["seen"].to_i < FORGET_AFTER
        return unless pbConfirmMessage("Hace más de una semana que no juegas con #{name}. ¿Quieres seguir sin esperar?")
        AnilOnline.saved.delete("friend")
        AnilOnline.say("Listo. Si vuelven a jugar juntos, se esperarán otra vez.")
      ensure
        AnilOnline.doing = nil
      end
    end
  end
end
