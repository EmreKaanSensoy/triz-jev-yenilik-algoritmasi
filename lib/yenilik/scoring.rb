# frozen_string_literal: true

module Yenilik
  # Karne puanlaması: kullanıcının seçimi ile karar modelinin kalibreli
  # olasılık dağılımı karşılaştırılır.
  #
  # Ceza puanı = (modelin en güçlü adayının olasılığı - kullanıcının seçtiği
  # adayın olasılığı) x 10, yukarı yuvarlanmış ve 0..10 arasına sıkıştırılmış.
  # Yani modelle aynı şeyi seçen 0 ceza alır; modelin %5 verdiği bir adayı
  # seçen, model %80'de ısrarlıysa 8 ceza alır. Emeğe değil isabete puan verilir.
  module Scoring
    MAX_PENALTY_PER_STEP = 10
    FAIL_CLOSED_THRESHOLD = 0.50 # none bu olasılığın üstündeyse uyarı basılır

    StepScore = Data.define(
      :number, :label, :user_key, :user_label, :user_probability,
      :model_key, :model_label, :model_probability,
      :runner_up_key, :runner_up_label, :runner_up_probability,
      :penalty, :agreed, :model_says_none, :user_says_none, :refused, :latency_ms
    ) do
      def agreed?
        agreed
      end

      def refused?
        refused
      end

      # Model "hiçbiri" derken kullanıcı da "hiçbiri" dediyse: doğru refleks.
      def fail_closed_match?
        model_says_none && user_says_none
      end

      # Model "hiçbiri" diyor ama kullanıcı listeden seçti: uyarı durumu.
      def fail_closed_warning?
        model_says_none && !user_says_none
      end
    end

    Level = Data.define(:key, :title, :note, :max_penalty)

    LEVELS = [
      Level.new(key: :usta,  max_penalty: 2,
                title: "USTA — İcazet",
                note: "Refleksin modelin kalibrasyonuyla örtüştü. Kararı imzalayabilirsin."),
      Level.new(key: :kalfa, max_penalty: 8,
                title: "KALFA",
                note: "Yönü buluyorsun, hücreyi kaçırıyorsun. Çelişkiyi bir daha oku."),
      Level.new(key: :cirak, max_penalty: 18,
                title: "ÇIRAK",
                note: "Problemi iyileştirirken neyi bozduğunu henüz tartmıyorsun."),
      Level.new(key: :yamak, max_penalty: Float::INFINITY,
                title: "YAMAK",
                note: "Niyet ile problem kümesi arasındaki bağı kurmaya çalış.")
    ].freeze

    BADGES = {
      icazet: "İCAZET — üç adımda da sıfır ceza",
      refleks: "REFLEKS — her karar 500 ms altında döndü",
      fail_closed: "FAIL-CLOSED FARKINDALIĞI — model 'hiçbiri' derken sen de durdun",
      celiski_avcisi: "ÇELİŞKİ AVCISI — bozulan problemi model gibi okudun",
      matris_ustasi: "MATRİS USTASI — TRIZ çözüm adayında modelle buluştun",
      kalibre: "KALİBRE — ortalama isabet %70 ve üstü"
    }.freeze

    Card = Data.define(
      :scenario_title, :intent, :step_scores, :penalty_total, :calibration,
      :level, :badges, :timing, :engine_name, :offline, :severity, :matrix_note
    ) do
      def offline?
        offline
      end

      def badge_titles
        badges.map { |key| BADGES.fetch(key) }
      end
    end

    module_function

    # Tek adımın ceza puanı.
    def penalty_for(choice, user_key)
      return 0 unless choice.answered?

      gap = choice.top_probability - choice.probability_of(user_key)
      scaled = (gap * 10).ceil
      scaled.clamp(0, MAX_PENALTY_PER_STEP)
    end

    # Step (kullanıcı + model) -> StepScore
    def score_step(step)
      choice = step.choice
      user_key = step.user_key.to_sym
      penalty = penalty_for(choice, user_key)
      runner_up_key, runner_up_probability = choice.runner_up

      StepScore.new(
        number: step.number,
        label: step.label,
        user_key: user_key,
        user_label: step.option_label(user_key),
        user_probability: choice.probability_of(user_key),
        model_key: choice.winner,
        model_label: choice.winner.nil? ? "—" : step.option_label(choice.winner),
        model_probability: choice.top_probability,
        runner_up_key: runner_up_key,
        runner_up_label: runner_up_key.nil? ? nil : step.option_label(runner_up_key),
        runner_up_probability: runner_up_probability || 0.0,
        penalty: penalty,
        agreed: step.agreed?,
        model_says_none: choice.none_wins?,
        user_says_none: user_key == :none,
        refused: choice.refused?,
        latency_ms: choice.latency_ms
      )
    end

    def level_for(penalty_total)
      LEVELS.find { |level| penalty_total <= level.max_penalty } || LEVELS.last
    end

    # Ortalama isabet yüzdesi: kullanıcının seçtiği adaylara modelin verdiği
    # olasılıkların ortalaması.
    def calibration_for(step_scores)
      answered = step_scores.reject(&:refused?)
      return 0.0 if answered.empty?

      average = answered.sum(&:user_probability) / answered.size.to_f
      (average * 100).round(1)
    end

    # offline: DEMO motorunda süreler yerel hesap süresidir; REFLEKS rozeti
    # gerçek bir ağ ölçümünü ödüllendirdiği için demo modunda verilmez.
    def badges_for(step_scores, timing, offline: false)
      earned = []
      earned << :icazet if step_scores.any? && step_scores.all? { |score| score.penalty.zero? }
      latencies = timing.decision_latencies_ms
      earned << :refleks if !offline && latencies.any? && latencies.all? { |ms| ms < 500 }
      earned << :fail_closed if step_scores.any?(&:fail_closed_match?)
      earned << :celiski_avcisi if step_scores.any? { |score| score.number == 3 && score.agreed? }
      earned << :matris_ustasi if step_scores.any? { |score| score.number == 4 && score.agreed? }
      earned << :kalibre if calibration_for(step_scores) >= 70.0
      earned
    end

    # Bir turun tüm adımlarından karne üretir.
    def build_card(scenario_title:, intent:, steps:, timing:, engine_name:, offline:,
                   severity: nil, matrix_note: nil)
      step_scores = steps.map { |step| score_step(step) }
      penalty_total = step_scores.sum(&:penalty)

      Card.new(
        scenario_title: scenario_title,
        intent: intent,
        step_scores: step_scores,
        penalty_total: penalty_total,
        calibration: calibration_for(step_scores),
        level: level_for(penalty_total),
        badges: badges_for(step_scores, timing, offline: offline),
        timing: timing,
        engine_name: engine_name,
        offline: offline,
        severity: severity,
        matrix_note: matrix_note
      )
    end
  end
end
