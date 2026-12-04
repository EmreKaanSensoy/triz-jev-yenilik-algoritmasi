# frozen_string_literal: true

module Yenilik
  # Karneyi terminale basar. Renkler NO_COLOR veya --renksiz ile kapanır.
  class ReportCard
    WIDTH = 78
    CODES = {
      reset: "\e[0m", bold: "\e[1m", dim: "\e[2m",
      red: "\e[31m", green: "\e[32m", yellow: "\e[33m",
      blue: "\e[34m", magenta: "\e[35m", cyan: "\e[36m"
    }.freeze

    def initialize(output: $stdout, color: nil)
      @output = output
      @color = color.nil? ? color_supported? : color
    end

    def render(card)
      line
      heading("KARNE — Yazılım Mühendisliği için Yenilik Algoritması")
      line
      meta(card)
      @output.puts
      steps_table(card)
      @output.puts
      timing(card.timing, demo: card.offline?)
      @output.puts
      verdict(card)
      line
    end

    # Birden fazla turun sonunda basılan özet.
    def render_summary(cards)
      return if cards.size < 2

      line
      heading("TUR ÖZETİ (#{cards.size} tur)")
      line
      cards.each_with_index do |card, index|
        @output.puts format(
          "  Tur %d  %-34s ceza: %-3d isabet: %5.1f%%  %s",
          index + 1, truncate(card.scenario_title, 34), card.penalty_total,
          card.calibration, card.level.title
        )
      end
      total = cards.sum(&:penalty_total)
      average = (cards.sum(&:calibration) / cards.size).round(1)
      @output.puts
      @output.puts colorize("  Toplam ceza: #{total}   Ortalama isabet: #{average}%", :bold)
      average_penalty = total / cards.size
      @output.puts colorize(
        "  Genel seviye: #{Scoring.level_for(average_penalty).title}  "         "(tur başına ortalama #{average_penalty} ceza)", :cyan
      )
      line
    end

    private

    def meta(card)
      @output.puts "  Senaryo   : #{colorize(card.scenario_title, :bold)}"
      @output.puts "  Niyet     : #{truncate(card.intent, 60)}"
      @output.puts "  Karar modeli: #{card.engine_name}"
      if card.offline?
        @output.puts colorize("  ! DEMO MODU: bu satırlar gerçek Jev çıktısı değildir.", :yellow)
      end
      @output.puts "  Aciliyet  : #{card.severity}" if card.severity
      @output.puts colorize("  Matris    : #{card.matrix_note}", :dim) if card.matrix_note
    end

    def steps_table(card)
      @output.puts colorize("  ADIM BAZLI KARŞILAŞTIRMA", :bold)
      @output.puts "  " + ("-" * (WIDTH - 2))
      card.step_scores.each { |score| step_row(score) }
      @output.puts "  " + ("-" * (WIDTH - 2))
      @output.puts format("  %-56s CEZA: %s", "TOPLAM", colorize(card.penalty_total.to_s, penalty_color(card.penalty_total)))
    end

    def step_row(score)
      if score.refused?
        @output.puts colorize(
          "  Adım #{score.number} (#{score.label}): model cevap vermedi (refusal) → insana devredildi. Ceza yok.",
          :yellow
        )
        return
      end

      model_part = format("Model %%%d %s", (score.model_probability * 100).round, short_label(score.model_label))
      runner_part =
        if score.runner_up_key
          format(" (2. güçlü: %%%d %s)", (score.runner_up_probability * 100).round, short_label(score.runner_up_label))
        else
          ""
        end

      @output.puts "  #{colorize("Adım #{score.number} (#{score.label}):", :bold)} #{model_part}#{colorize(runner_part, :dim)} dedi."

      user_part = format("Sen %%%d olasılıklı %s dedin", (score.user_probability * 100).round, short_label(score.user_label))
      arrow = score.penalty.zero? ? colorize("0 ceza puanı — isabet", :green)
                                  : colorize("#{score.penalty} ceza puanı", penalty_color(score.penalty))
      @output.puts "        #{user_part} → #{arrow}  #{colorize("[#{score.latency_ms} ms]", :dim)}"

      if score.fail_closed_warning?
        @output.puts colorize(
          "        ! FAIL-CLOSED: model 'hiçbiri' diyor. Seçenek kümesi bu problemi kapsamıyor olabilir; insan olarak genişlet.",
          :red
        )
      elsif score.fail_closed_match?
        @output.puts colorize("        ✓ Sen de durdun: seçenek kümesi yetersiz. Doğru refleks.", :green)
      end
    end

    def timing(timing, demo: false)
      @output.puts colonized("ÖLÇÜM — Refleks Hızı (System 1)")
      @output.puts format("  Karar süreleri : %s ms", timing.decision_latencies_ms.join(" / "))
      @output.puts format("  Ortalama       : %.0f ms  (en hızlı %d ms, en yavaş %d ms)",
                          timing.average_ms, timing.fastest_ms, timing.slowest_ms)
      @output.puts format("  Toplam         : %d ms (%.2f sn) — %d karar için",
                          timing.total_ms, timing.total_ms / 1000.0, timing.decision_latencies_ms.size)
      if demo
        @output.puts colorize("  (DEMO modu: bu süreler yerel hesap süresidir, ağ gecikmesi içermez.)", :yellow)
      end

      if timing.llm_latency_ms
        @output.puts format("  Generative LLM : %d ms (%s) — tek yanıt, metin üretti",
                            timing.llm_latency_ms, timing.llm_model)
        @output.puts colorize(
          format("  → System 1 karar modeli, System 2 metin üretimine göre yaklaşık %.1f kat hızlı.",
                 timing.speedup),
          :cyan
        )
      else
        @output.puts colorize(
          "  Kıyas notu     : derste ölçülen generative yanıt ~10 sn; Jev için yayınlanan aralık 70–500 ms.",
          :dim
        )
        @output.puts colorize("  (Canlı kıyas için: ruby yenilik.rb --llm-kiyas)", :dim)
      end
    end

    def verdict(card)
      @output.puts colonized("SONUÇ")
      @output.puts format("  Ortalama isabet : %.1f%%", card.calibration)
      @output.puts format("  Ceza puanı      : %d", card.penalty_total)
      @output.puts "  Seviye          : #{colorize(card.level.title, level_color(card.level.key))}"
      @output.puts colorize("  #{card.level.note}", :dim)

      return if card.badges.empty?

      @output.puts
      @output.puts colorize("  ROZETLER", :bold)
      card.badge_titles.each { |title| @output.puts colorize("   * #{title}", :magenta) }
    end

    def colonized(text)
      colorize("  #{text}", :bold)
    end

    def heading(text)
      padding = [(WIDTH - text.length - 2) / 2, 0].max
      @output.puts colorize("#{" " * padding}#{text}", :bold)
    end

    def line
      @output.puts colorize("=" * WIDTH, :blue)
    end

    def penalty_color(penalty)
      case penalty
      when 0..2 then :green
      when 3..6 then :yellow
      else :red
      end
    end

    def level_color(key)
      case key
      when :usta then :green
      when :kalfa then :cyan
      when :cirak then :yellow
      else :red
      end
    end

    # Karne satırı okunur kalsın: "  (TRIZ #9 Hız)" gibi ekleri düşürür, kısaltır.
    def short_label(label)
      core = label.to_s.split(/\s{2,}\(TRIZ/).first.to_s.strip
      core = label.to_s.strip if core.empty?
      truncate(core, 46)
    end

    def truncate(text, limit)
      string = text.to_s
      return string if string.length <= limit

      "#{string[0, limit - 1]}…"
    end

    def colorize(text, name)
      return text unless @color

      "#{CODES.fetch(name)}#{text}#{CODES.fetch(:reset)}"
    end

    def color_supported?
      return false if ENV.key?("NO_COLOR")

      @output.respond_to?(:tty?) && @output.tty?
    end
  end
end
