# frozen_string_literal: true

module Yenilik
  # Karar modelinin tek bir soruya verdiği tipli cevap.
  #
  # Sınır disiplini: API'den gelen JSON String anahtarlıdır. O ham hash yalnızca
  # DecisionClient içinde dolaşır; bu sınıftan itibaren her şey Symbol anahtarlı
  # ve tiplidir. Karışmasın diye ikisi bir arada hiç kullanılmaz.
  Choice = Data.define(:question, :winner, :probabilities, :confidence, :latency_ms, :model, :refused) do
    NONE_KEY = :none

    # Seçeneğin olasılığı; bilinmeyen seçenek 0.0 döner (sessiz nil yerine).
    def probability_of(option_key)
      probabilities.fetch(option_key.to_sym, 0.0)
    end

    def ranked
      probabilities.sort_by { |_key, value| -value }
    end

    def top
      ranked.first
    end

    def runner_up
      ranked[1]
    end

    def top_probability
      top&.last || 0.0
    end

    def refused?
      refused
    end

    # Fail-closed: model "bu seçeneklerin hiçbiri değil" diyor mu?
    def none_wins?
      winner == NONE_KEY
    end

    def answered?
      !refused? && !winner.nil?
    end
  end

  # Bir turda bir adımın sonucu: kullanıcı ne dedi, model ne dedi.
  Step = Data.define(:number, :label, :user_key, :choice, :options) do
    def option_label(key)
      options.fetch(key.to_sym, key.to_s)
    end

    def agreed?
      choice.answered? && user_key == choice.winner
    end
  end

  # Modelin ölçülen hızı ile generative LLM hızının karşılaştırması.
  Timing = Data.define(:decision_latencies_ms, :llm_latency_ms, :llm_model) do
    def total_ms
      decision_latencies_ms.sum
    end

    def average_ms
      return 0.0 if decision_latencies_ms.empty?

      decision_latencies_ms.sum / decision_latencies_ms.size.to_f
    end

    def fastest_ms
      decision_latencies_ms.min || 0
    end

    def slowest_ms
      decision_latencies_ms.max || 0
    end

    # Generative LLM ölçümü yapıldıysa kaç kat hızlı olduğumuz.
    def speedup
      return nil if llm_latency_ms.nil? || average_ms.zero?

      llm_latency_ms / average_ms
    end
  end
end
