# frozen_string_literal: true

module Yenilik
  # Komut satırı arayüzü: seçenekleri çözer, turları yürütür, karneyi bastırır.
  class CLI
    USAGE = <<~TEXT
      Kullanım: ruby yenilik.rb [seçenekler]

        --saglayici=AD   Karar modeli sağlayıcısı: gemini (ücretsiz katman) veya jev.
                         Verilmezse tanımlı olan API anahtarına göre seçilir.
        --offline        Gerçek karar modeli yerine yerel DEMO motorunu kullanır
                         (ağsız deneme ve test içindir; karnede DEMO olarak etiketlenir).
        --llm-kiyas      Aynı problemi generative bir LLM'e sorup süresini ölçer
                         ve karnede System 1 / System 2 hız kıyasını basar.
        --senaryo=ANAHTAR  Senaryoyu doğrudan seç: #{Catalog::SCENARIOS.map(&:key).join(", ")}
        --tur=N          N tur üst üste oynar (varsayılan: her turdan sonra sorar).
        --renksiz        ANSI renklerini kapatır (NO_COLOR da çalışır).
        --model=ID       Karar modeli kimliği (varsayılanlar:
                         #{GeminiDecisionClient::DEFAULT_MODEL} / #{DecisionClient::DEFAULT_MODEL}).
        -h, --help       Bu yardımı gösterir.

      Ortam değişkenleri (anahtarlar koda gömülmez, yalnızca ENV'den okunur):
        GEMINI_API_KEY         Gemini Decision 1 — ÜCRETSİZ katman.
                               Anahtar: https://aistudio.google.com/apikey
        OPENROUTER_API_KEY     TypeSafe Jev (OpenRouter Decisions API) — kredi gerekir.
        GEMINI_DECISION_MODEL  Gemini karar modeli kimliğini ezer.
        JEV_MODEL              Jev karar modeli kimliğini ezer.
        LLM_BASELINE_MODEL     Kıyas için generative model kimliği.

      En az biri (--offline hariç) tanımlı olmalıdır.
    TEXT

    Options = Data.define(:offline, :llm_baseline, :scenario_key, :rounds, :color, :model,
                          :provider, :help)

    def self.run(argv, input: $stdin, output: $stdout)
      new(argv, input: input, output: output).run
    end

    def initialize(argv, input: $stdin, output: $stdout)
      @options = parse(argv)
      @input = input
      @output = output
    end

    def run
      if @options.help
        @output.puts USAGE
        return 0
      end

      color = @options.color
      prompt = Prompt.new(input: @input, output: @output, color: color)
      report = ReportCard.new(output: @output, color: color)

      banner(prompt)
      engine = build_engine(prompt)
      return 1 if engine.nil?

      cards = play_rounds(prompt, report, engine)
      report.render_summary(cards)
      0
    rescue Abort => e
      @output.puts
      @output.puts "Çıkıldı: #{e.message}"
      130
    rescue Interrupt
      @output.puts
      @output.puts "Çıkıldı (Ctrl+C)."
      130
    rescue DecisionError => e
      @output.puts
      @output.puts "Karar modeli hatası: #{e.message}"
      1
    end

    private

    def parse(argv)
      offline = argv.include?("--offline")
      llm = argv.include?("--llm-kiyas")
      help = argv.any? { |arg| %w[-h --help].include?(arg) }
      color = argv.include?("--renksiz") ? false : nil
      scenario = value_of(argv, "--senaryo")&.to_sym
      rounds = Integer(value_of(argv, "--tur").to_s, exception: false)

      Options.new(
        offline: offline,
        llm_baseline: llm,
        scenario_key: scenario,
        rounds: rounds,
        color: color,
        model: value_of(argv, "--model"),
        provider: value_of(argv, "--saglayici")&.downcase,
        help: help
      )
    end

    def value_of(argv, flag)
      match = argv.find { |arg| arg.start_with?("#{flag}=") }
      match&.split("=", 2)&.last
    end

    def banner(prompt)
      prompt.say prompt.bold("=" * 78)
      prompt.say prompt.bold("  YAZILIM MÜHENDİSLİĞİ İÇİN YENİLİK ALGORİTMASI")
      prompt.say "  TRIZ (Altshuller) x System 1 Karar Modeli (Jev / Gemini Decision) — Ödev 9"
      prompt.say prompt.bold("=" * 78)
    end

    # Karar modeli istemcisi. Anahtar yoksa akış durur; sessizce demoya düşmez,
    # çünkü demo motoru gerçek bir karar modeli değildir.
    def build_engine(prompt)
      return OfflineEngine.new if @options.offline

      case resolve_provider
      when :gemini then GeminiDecisionClient.new(model: @options.model)
      when :jev then DecisionClient.new(model: @options.model)
      else
        report_missing_keys(prompt)
        nil
      end
    rescue MissingApiKey => e
      prompt.say
      prompt.say "HATA: #{e.message}"
      nil
    end

    # Açıkça --saglayici verildiyse o; yoksa tanımlı anahtara göre.
    # İkisi de tanımlıysa ücretsiz katman (gemini) tercih edilir.
    def resolve_provider
      case @options.provider
      when "gemini", "google" then :gemini
      when "jev", "typesafe", "openrouter" then :jev
      else
        return :gemini if GeminiDecisionClient.api_key_present?
        return :jev if DecisionClient.api_key_present?

        nil
      end
    end

    def report_missing_keys(prompt)
      prompt.say
      prompt.say "HATA: Karar modeli için API anahtarı bulunamadı."
      prompt.say
      prompt.say "  1) ÜCRETSİZ seçenek — Gemini Decision 1 (kredi kartı gerekmez):"
      prompt.say "     Anahtarı al: https://aistudio.google.com/apikey"
      prompt.say "     PowerShell : $env:GEMINI_API_KEY=\"...\""
      prompt.say "     bash/zsh   : export GEMINI_API_KEY=\"...\""
      prompt.say
      prompt.say "  2) TypeSafe Jev (OpenRouter, kredi gerekir):"
      prompt.say "     PowerShell : $env:OPENROUTER_API_KEY=\"sk-or-...\""
      prompt.say "     bash/zsh   : export OPENROUTER_API_KEY=\"sk-or-...\""
      prompt.say
      prompt.say "  Ağsız DEMO için: ruby yenilik.rb --offline"
    end

    # Kıyas ölçümü, karar modeliyle aynı sağlayıcının generative modelini kullanır:
    # böylece tek bir ücretsiz anahtarla hem System 1 hem System 2 ölçülebilir.
    def build_llm_baseline(prompt)
      return nil unless @options.llm_baseline

      if @options.offline
        prompt.say prompt.dim("  (--offline ile --llm-kiyas birlikte çalışmaz; kıyas atlandı.)")
        return nil
      end

      case resolve_provider
      when :gemini then GeminiLlmBaseline.new
      when :jev then LlmBaseline.new
      end
    rescue KeyError
      prompt.say prompt.dim("  (Kıyas için API anahtarı gerekli; kıyas atlandı.)")
      nil
    end

    def play_rounds(prompt, report, engine)
      llm_baseline = build_llm_baseline(prompt)
      cards = []
      round = 0

      loop do
        round += 1
        scenario = pick_scenario(prompt, round)
        card = Game.new(engine: engine, prompt: prompt, scenario: scenario, llm_baseline: llm_baseline).play
        cards << card
        prompt.say
        report.render(card)

        break if @options.rounds && round >= @options.rounds
        break if @options.rounds.nil? && !prompt.ask_yes_no("\nYeni bir tur oynamak ister misin?", default: false)
      end

      cards
    end

    def pick_scenario(prompt, round)
      if @options.scenario_key && round == 1
        scenario = Catalog::SCENARIOS_BY_KEY[@options.scenario_key]
        return scenario if scenario

        prompt.say prompt.dim("  Bilinmeyen senaryo: #{@options.scenario_key}")
      end

      options = Catalog::SCENARIOS.to_h { |item| [item.key, "#{item.title} — #{item.domain}"] }
      key = prompt.ask_choice("Hangi alanda oynamak istiyorsun?", options: options)
      Catalog.scenario(key)
    end
  end
end
