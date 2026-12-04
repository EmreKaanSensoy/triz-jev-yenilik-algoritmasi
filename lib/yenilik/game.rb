# frozen_string_literal: true

module Yenilik
  # 4 adımlı akışı yürütür:
  #   1) Niyet / problem girişi
  #   2) İyileştirilecek problemi seçme   (kullanıcı vs. karar modeli)
  #   3) Bozulan problem (çelişki) + TRIZ çözüm adayı
  #   4) Karne
  #
  # Kullanıcı ve model PARALEL karar verir: model çağrısı bir Thread içinde
  # başlar, kullanıcı seçimini yaparken döner. Böylece kullanıcı modelin
  # cevabını o anda görmez ve model de kullanıcının seçiminden etkilenmez.
  class Game
    SEVERITY_LEVELS = [
      "Bekleyebilir, teknik borç olarak kaydedilir",
      "Bu sprint içinde çözülmeli",
      "Üretimi ve geliri şu an bloke ediyor"
    ].freeze

    def initialize(engine:, prompt:, scenario:, llm_baseline: nil)
      @engine = engine
      @prompt = prompt
      @scenario = scenario
      @llm_baseline = llm_baseline
    end

    def play
      intent = ask_intent
      problem_step, severity = step_problem(intent)
      degrade_step = step_contradiction(intent, problem_step)
      solution_step, matrix_note = step_solution(intent, problem_step, degrade_step)

      steps = [problem_step, degrade_step, solution_step]
      timing = build_timing(steps, intent)

      Scoring.build_card(
        scenario_title: "#{@scenario.title} — #{@scenario.domain}",
        intent: intent,
        steps: steps,
        timing: timing,
        engine_name: @engine.name,
        offline: @engine.offline?,
        severity: severity_label(severity),
        matrix_note: matrix_note
      )
    end

    private

    # --- Adım 1 --------------------------------------------------------------
    def ask_intent
      @prompt.heading("ADIM 1 — Niyet / Problem Girişi")
      @prompt.say "  Senaryo: #{@prompt.cyan(@scenario.title)} (#{@scenario.domain})"
      @prompt.ask_text(
        "Yaşadığın yazılım mühendisliği problemini kendi cümlenle yaz:",
        hint: @scenario.intent_hint
      )
    end

    # --- Adım 2 --------------------------------------------------------------
    def step_problem(intent)
      options = problem_options(@scenario.problem_keys)
      state = { niyet: intent, alan: @scenario.domain }

      decision = in_background do
        @engine.choose_with_severity(
          question: "problem",
          state: state,
          instructions: "Kullanıcının anlattığı niyete göre, iyileştirilmesi gereken " \
                        "yazılım mühendisliği problemi seçeneklerden hangisidir?",
          options: options,
          severity_levels: SEVERITY_LEVELS
        )
      end

      @prompt.heading("ADIM 2 — İyileştirilecek Problemi Seç")
      user_key = @prompt.ask_choice(
        "Bu niyette asıl iyileştirmek istediğin problem hangisi?",
        options: options,
        note: "Karar modeli aynı kümeden kendi seçimini paralelde yapıyor; cevabını şimdi görmeyeceksin."
      )

      choice, severity = decision.call
      [Step.new(number: 2, label: "Problem", user_key: user_key, choice: choice, options: options), severity]
    end

    # --- Adım 3a -------------------------------------------------------------
    def step_contradiction(intent, problem_step)
      improving = problem_step.user_key
      keys = @scenario.degrade_keys.reject { |key| key == improving }
      options = problem_options(keys)

      state = {
        niyet: intent,
        alan: @scenario.domain,
        iyilestirilen_problem: label_for(improving)
      }

      decision = in_background do
        @engine.choose(
          question: "celiski",
          state: state,
          instructions: "İyileştirilen bu problemi çözmeye çalışırken hangi başka " \
                        "mühendislik problemi bozulur / negatif etkilenir?",
          options: options
        )
      end

      @prompt.heading("ADIM 3 — Çelişki: Bu Problemi Çözerken Ne Bozulur?")
      @prompt.say "  TRIZ'in çekirdeği: bir parametreyi iyileştirirken başkasını bozarsın."
      @prompt.say "  İyileştirdiğin: #{@prompt.cyan(label_for(improving))}"
      user_key = @prompt.ask_choice(
        "Bunu çözerken ne bozulur / negatif etkilenir?",
        options: options,
        note: "Model paralelde kendi çelişkisini seçiyor."
      )

      Step.new(number: 3, label: "Çelişki", user_key: user_key, choice: decision.call, options: options)
    end

    # --- Adım 3b -------------------------------------------------------------
    def step_solution(intent, problem_step, degrade_step)
      improving, degrading, matrix_note = resolve_pair(problem_step, degrade_step)
      principles = Catalog.principles_for(improving, degrading)
      options = principle_options(principles)

      state = {
        niyet: intent,
        alan: @scenario.domain,
        iyilestirilen: label_for(improving),
        bozulan: label_for(degrading)
      }

      decision = in_background do
        @engine.choose(
          question: "cozum",
          state: state,
          instructions: "Bu çelişkiyi aşmak için TRIZ çözüm matrisinden gelen adaylardan " \
                        "hangisi bu yazılım problemine en uygun çözümdür?",
          options: options
        )
      end

      @prompt.heading("ADIM 3 (devam) — TRIZ Çözüm Adayı Seç")
      improving_parameter = Catalog.parameter_for_problem(improving)
      degrading_parameter = Catalog.parameter_for_problem(degrading)
      @prompt.say "  Çelişki hücresi: " \
                  "#{@prompt.cyan("##{improving_parameter.id} #{improving_parameter.name}")} iyileşirken " \
                  "#{@prompt.yellow("##{degrading_parameter.id} #{degrading_parameter.name}")} bozuluyor."
      @prompt.say @prompt.dim("  #{matrix_note}")

      user_key = @prompt.ask_choice(
        "Bu çelişkiyi aşmak için hangi TRIZ ilkesini uygularsın?",
        options: options,
        note: "Model paralelde kendi çözüm adayını seçiyor."
      )

      [Step.new(number: 4, label: "Çözüm", user_key: user_key, choice: decision.call, options: options), matrix_note]
    end

    # Matris satırını kimin seçimi açar? Önce kullanıcının (kararın bedelini
    # insan ödüyor); kullanıcı "hiçbiri" dediyse modelin en güçlü adayı devreye
    # girer. İkisi de "hiçbiri" ise senaryonun ilk problemine düşülür.
    def resolve_pair(problem_step, degrade_step)
      improving = effective_key(problem_step, @scenario.problem_keys.first)
      degrading = effective_key(degrade_step, @scenario.degrade_keys.reject { |key| key == improving }.first)

      source =
        if problem_step.user_key == :none || degrade_step.user_key == :none
          "Matris satırı modelin en güçlü adayıyla açıldı (sen 'hiçbiri' dedin — fail-closed)."
        else
          "Matris satırı senin seçimlerinle açıldı."
        end

      defined = Catalog.matrix_cell_defined?(improving, degrading)
      note = defined ? "#{source} Hücre matriste tanımlı." : "#{source} Hücre tanımlı değil, genel ilke seti kullanıldı."

      [improving, degrading, note]
    end

    def effective_key(step, fallback)
      return step.user_key unless step.user_key == :none

      winner = step.choice.winner
      return winner if winner && winner != :none

      fallback
    end

    # --- Ölçüm ---------------------------------------------------------------
    def build_timing(steps, intent)
      latencies = steps.map { |step| step.choice.latency_ms }
      measurement = measure_llm(intent)

      Timing.new(
        decision_latencies_ms: latencies,
        llm_latency_ms: measurement&.latency_ms,
        llm_model: measurement&.model
      )
    end

    def measure_llm(intent)
      return nil if @llm_baseline.nil?

      @prompt.say
      @prompt.say @prompt.dim("  Kıyas ölçümü: aynı problem generative bir LLM'e soruluyor (yalnızca süre ölçülür)...")
      @llm_baseline.measure(
        "Bir yazılım mühendisliği problemini çözmek için TRIZ yaklaşımını açıkla. Problem: #{intent}"
      )
    rescue DecisionError => e
      @prompt.say @prompt.dim("  Kıyas ölçümü yapılamadı: #{e.message}")
      nil
    end

    # --- Yardımcılar ---------------------------------------------------------
    # Model çağrısını arka planda başlatır; döndürülen lambda sonucu bekler.
    def in_background(&block)
      thread = Thread.new(&block)
      thread.report_on_exception = false
      lambda do
        thread.value
      rescue DecisionError, MissingApiKey => e
        raise e
      end
    end

    def problem_options(keys)
      options = keys.to_h do |key|
        problem = Catalog.problem(key)
        parameter = Catalog.parameter(problem.parameter_id)
        [key.to_sym, "#{problem.title}  (TRIZ ##{parameter.id} #{parameter.name})"]
      end
      options.merge(none: "Hiçbiri / başka bir problem (other · none) — seçenek kümesi yetersiz")
    end

    def principle_options(principles)
      options = principles.to_h do |principle|
        [:"ilke_#{principle.id}", "#{principle.software}  (TRIZ İlke ##{principle.id}: #{principle.name})"]
      end
      options.merge(none: "Hiçbiri / matris dışı çözüm (other · none) — insan incelemesi gerekir")
    end

    def label_for(key)
      return "Hiçbiri" if key == :none

      Catalog.problem(key).title
    end

    def severity_label(index)
      return nil if index.nil?

      SEVERITY_LEVELS.fetch(index.clamp(0, SEVERITY_LEVELS.size - 1))
    end
  end
end
