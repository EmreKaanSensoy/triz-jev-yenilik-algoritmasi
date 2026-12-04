# frozen_string_literal: true

module Yenilik
  # YEREL DEMO MOTORU — GERÇEK KARAR MODELİ DEĞİLDİR.
  #
  # Ağ erişimi olmadan akışı görmek ve birim testleri ağsız koşmak için var.
  # Determinist bir anahtar kelime örtüşmesi + softmax hesabıdır; rand KULLANMAZ,
  # aynı girdiye her zaman aynı dağılımı verir. Karnede ve ekranda açıkça
  # "DEMO" olarak etiketlenir ki gerçek Jev çıktısıyla karıştırılmasın.
  #
  # SINIRI: Bu motor Jev'in kalibrasyonunu ve "hiçbiri" (fail-closed) yargısını
  # TAKLİT ETMEZ. none yalnızca taban ağırlığını taşır; gerçek fail-closed
  # kararı yalnızca gerçek karar modelinden gelir.
  class OfflineEngine
    NONE_FLOOR = 0.04      # none için taban ağırlık
    MATCH_WEIGHT = 0.85    # eşleşen kelime ağırlığı (kök ile sönümlenir)
    # Sıra önceliği: bu programda seçenek SIRASI anlamlıdır (senaryo problemleri
    # olabilirlik sırasına göre, matris hücreleri TRIZ uygunluk sırasına göre
    # dizilidir). Anahtar kelime sinyali yokken bu zayıf öncelik kullanılır.
    POSITION_BONUS = [0.90, 0.55, 0.30, 0.15].freeze
    TAIL_BONUS = 0.05
    TEMPERATURE = 1.6      # dağılımı keskinleştirir
    STOP_WORDS = %w[
      ve veya ile için bir bu şu çok daha ama gibi olan olarak
      the and for with that this
    ].freeze

    def name
      "Yerel DEMO motoru (gerçek karar modeli değil)"
    end

    def model
      "offline-demo"
    end

    def offline?
      true
    end

    def choose(question:, state:, instructions:, options:)
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      probabilities = distribution(state: state, instructions: instructions, options: options)
      latency_ms = ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1000).round

      winner = probabilities.max_by { |_key, value| value }&.first

      Choice.new(
        question: question.to_sym,
        winner: winner,
        probabilities: probabilities,
        confidence: probabilities.values.max,
        latency_ms: latency_ms,
        model: model,
        refused: false
      )
    end

    def choose_with_severity(question:, state:, instructions:, options:, severity_levels:)
      choice = choose(question: question, state: state, instructions: instructions, options: options)
      severity = ((choice.top_probability * (severity_levels.size - 1))).round
      [choice, severity]
    end

    private

    # Niyet metnindeki kelimelerle seçenek açıklamalarını örtüştürür.
    def distribution(state:, instructions:, options:)
      haystack = tokenize([state_text(state), instructions].join(" "))

      raw = options.each_with_index.to_h do |(key, description), index|
        [key.to_sym, score_for(key: key, description: description, haystack: haystack, index: index)]
      end

      softmax(raw)
    end

    def score_for(key:, description:, haystack:, index:)
      return NONE_FLOOR if key.to_sym == :none

      words = tokenize("#{key} #{description}")
      hits = words.count { |word| haystack.include?(word) }
      # Kök sönümlemesi: tek bir uzun açıklama dağılımı %100'e doyurmasın.
      (Math.sqrt(hits) * MATCH_WEIGHT) + position_bonus(index)
    end

    def position_bonus(index)
      POSITION_BONUS.fetch(index, TAIL_BONUS)
    end

    def state_text(state)
      case state
      when Hash then state.values.map(&:to_s).join(" ")
      else state.to_s
      end
    end

    def tokenize(text)
      text.to_s.downcase.scan(/[\p{L}\p{N}]{3,}/).reject { |word| STOP_WORDS.include?(word) }.uniq
    end

    # Olasılığa çevirir; toplam her zaman 1.0'a yakındır.
    def softmax(raw)
      exponentials = raw.transform_values { |value| Math.exp(value * TEMPERATURE) }
      total = exponentials.values.sum
      exponentials.transform_values { |value| (value / total).round(4) }
    end
  end
end
