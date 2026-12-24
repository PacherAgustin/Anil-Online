# ---------------------------------------------------------------------------------------------
# AÑIL ONLINE — avisos del otro (pedido de los jugadores): «ganó una medalla», «atrapó un shiny», «se le murió Pikachu». Lo que me
# pasa se lo cuento al otro, y la página se lo muestra un rato arriba, en letra chica, sin cortarle el juego.
#   N <qué> [<especie> <shiny: 0, 1 o 2 (súper)> <nivel> <apodo> <de qué especie evolucionó>]
# Las medallas no hacen falta: vienen en su saludo (H).
# ---------------------------------------------------------------------------------------------
module AnilOnline
  module News
    EVERY = 30 # cuadros
    SHINY = ["", " shiny", " súper shiny"].freeze
    RARE = ["Legendary", "Mythical", "UltraBeast", "Paradox"].freeze
    STRONG = 600 # suma de sus características: los pseudolegendarios

    class << self
      def install
        AnilWeb.wrap(Battle, :pbStartBattle, "news") do |orig, args, blk|
          AnilOnline::News.met(self)
          r = __send__(orig, *args, &blk)
          AnilOnline::Steps.beat(self) if r == 1 && @internalBattle && trainerBattle? # (los amistosos y los de instalaciones no cuentan)
          r
        end
        [Battle, SafariBattle].each do |klass|
          AnilWeb.wrap(klass, :pbRecordAndStoreCaughtPokemon, "news") do |orig, args, blk|
            @caughtPokemon.each { |pk| AnilOnline::News.caught(pk) }
            __send__(orig, *args, &blk)
          end
        end
        { pbStartOver: "lost", pbHallOfFameEntry: "champion" }.each do |meth, what|
          AnilWeb.wrap(Object, meth, "news") do |orig, args, blk|
            AnilOnline::News.tell(what)
            __send__(orig, *args, &blk)
          end
        end
      end

      def tell(what, pk = nil, was = "")
        return unless AnilOnline.friend
        AnilOnline.out("o", "N", what, *(pk ? [pk.species, shiny(pk), pk.level, pk.nicknamed? ? pk.name : "", was] : []))
      rescue StandardError => e
        AnilOnline.report("avisos", e)
      end

      def shiny(pk)
        pk.super_shiny? ? 2 : pk.shiny? ? 1 : 0
      end

      # Empieza un combate: ¿hay un salvaje shiny?
      def met(battle)
        return unless battle.wildBattle?
        pk = battle.pbParty(1).compact.find(&:shiny?)
        tell("met", pk) if pk
      end

      def caught(pk)
        sp = pk.species_data
        tell("caught", pk) if pk.shiny? || RARE.any? { |f| sp.has_flag?(f) } || sp.base_stats.values.sum >= STRONG
      end

      # Con el jugador libre en el mapa: ¿qué cambió en el equipo?
      def on_map
        return if (@n = (@n || 0) + 1) % EVERY != 0
        old = @team if @player.equal?($player)
        @player = $player
        @team = $player.party.reject(&:egg?).to_h { |pk| [pk.personalID, [pk.species, dead?(pk)]] }
        return if !old || old == @team
        $player.party.each do |pk|
          species, dead = old[pk.personalID]
          if species.nil? then tell("first", pk) if old.empty? && @team.size == 1
          elsif !dead && dead?(pk) then tell("dead", pk)
          elsif species != pk.species then tell("evolved", pk, species)
          end
        end
      end

      def dead?(pk)
        pk.respond_to?(:perma_faint) && pk.perma_faint ? true : false
      end

      # --- Lo que cuenta el otro ---

      def receive(a)
        text = say(*a)
        AnilOnline.news(text) if text
      end

      def say(what = "", species = "", shiny = "", level = "", nick = "", was = "", *)
        return "se quedó sin Pokémon y volvió al último Centro Pokémon" if what == "lost"
        return "ganó la Liga Pokémon 🏆" if what == "champion"
        return ("ganó un efecto para caminar: #{Steps::LIST[what[5..]][0]} ✨" if Steps::LIST[what[5..]]) if what.start_with?("step ")
        name = name_of(species) or return
        name += SHINY[AnilOnline.int(shiny, 0..2) || 0]
        nick = nick.delete("\\\\<>")[0, 16]
        case what
        when "first" then "eligió su primer Pokémon: #{name}"
        when "met" then "encontró un #{name} ✨"
        when "caught" then "atrapó un #{name} #{shiny == "0" ? "🌟" : "✨"}"
        when "evolved" then "hizo evolucionar a #{nick.empty? ? "su #{name_of(was)}" : nick}: ahora es #{name}"
        when "dead" then "perdió para siempre a #{nick.empty? ? name : "#{nick}, su #{name}"} (nivel #{AnilOnline.int(level, 1..999)}) 💔"
        end
      end

      def name_of(species)
        GameData::Species.try_get(species.to_sym)&.name if species =~ /\A\w{1,40}\z/
      end

      # Volvió a saludar (`was`: lo que se sabía de él): ¿tiene una medalla nueva?
      def badges(was)
        f = AnilOnline.friend
        return if !was || was[:id] != f[:id] || f[:id] == 0 || !was[:badges] || !f[:badges]
        names = defined?(FancyBadges::NAMES) ? FancyBadges::NAMES : []
        Gyms::BADGES.times { |i| AnilOnline.news("ganó la #{names[i] || "medalla #{i + 1}"} 🏅") if f[:badges][i] == 1 && was[:badges][i] == 0 }
      end
    end
  end
end
