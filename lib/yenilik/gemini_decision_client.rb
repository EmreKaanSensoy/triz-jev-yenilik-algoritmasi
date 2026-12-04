# frozen_string_literal: true

require "net/http"
require "uri"
require "json"

module Yenilik
  # Gemini Decisions API (Gemini Decision 1) istemcisi — ÜCRETSİZ KATMAN.
  #
  #   POST https://generativelanguage.googleapis.com/v1beta/decisions
  #   x-goog-api-key: <GEMINI_API_KEY>
  #
  # TypeSafe Jev ile aynı sınıftan bir System 1 karar modelidir: metin ÜRETMEZ,
  # kapalı seçenek kümesinden seçer ve her aday için olasılık döndürür.
  # Ücretsiz katman: 200 istek/dk, 50.000 token/dk, 10.000 istek/gün, ücretsiz.
  # Dokümantasyon: https://aistudio.google.com/docs/decisions-api
  #
  # API anahtarı koda gömülmez; yalnızca ENV.fetch ile okunur.
  class GeminiDecisionClient
    ENDPOINT = "https://generativelanguage.googleapis.com/v1beta/decisions"
    DEFAULT_MODEL = "gemini-decision-1"
    API_KEY_ENV = "GEMINI_API_KEY"
    OPEN_TIMEOUT = 10
    READ_TIMEOUT = 30

    attr_reader :model

    def self.api_key_present?
      value = ENV[API_KEY_ENV]
      !value.nil? && !value.strip.empty?
    end

    def initialize(api_key: nil, model: nil, endpoint: ENDPOINT, http: nil)
      @api_key = api_key || read_api_key
      @model = model || ENV.fetch("GEMINI_DECISION_MODEL", DEFAULT_MODEL)
      @endpoint = URI.parse(endpoint)
      @http = http
    end

    def name
      "Gemini Decision (#{model})"
    end

    def offline?
      false
    end

    def choose(question:, state:, instructions:, options:)
      answers, latency_ms = post(
        build_payload(
          state: state,
          questions: { question => choice_question(instructions, options) }
        )
      )
      parse_choice(answers, question: question, latency_ms: latency_ms)
    end

    # Seçim ve aciliyet puanı TEK istekte sorulur.
    def choose_with_severity(question:, state:, instructions:, options:, severity_levels:)
      answers, latency_ms = post(
        build_payload(
          state: state,
          questions: {
            question => choice_question(instructions, options),
            "severity" => {
              type: "score",
              instructions: "Bu yazılım mühendisliği probleminin aciliyeti ne kadar?",
              criteria: severity_levels
            }
          }
        )
      )
      [parse_choice(answers, question: question, latency_ms: latency_ms), parse_score(answers)]
    end

    private

    def read_api_key
      ENV.fetch(API_KEY_ENV)
    rescue KeyError
      raise MissingApiKey,
            "#{API_KEY_ENV} tanımlı değil. Ücretsiz anahtar: https://aistudio.google.com/apikey " \
            "(ör. PowerShell: $env:#{API_KEY_ENV}=\"...\"). " \
            "Ağsız denemek için: ruby yenilik.rb --offline"
    end

    def choice_question(instructions, options)
      {
        type: "choice",
        instructions: instructions,
        criteria: options.transform_keys(&:to_s)
      }
    end

    # Yapılandırılmış durum, dokümanın önerdiği gibi JSON metni olarak gönderilir.
    def build_payload(state:, questions:)
      {
        model: model,
        input: state.is_a?(String) ? state : JSON.generate(state),
        questions: questions
      }
    end

    def post(payload)
      request = Net::HTTP::Post.new(@endpoint)
      request["x-goog-api-key"] = @api_key
      request["Content-Type"] = "application/json"
      request.body = JSON.generate(payload)

      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      response = perform(request)
      latency_ms = ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1000).round

      body = parse_body(response)
      ensure_success!(response, body)

      answers = body["answers"]
      raise DecisionError, "Yanıtta 'answers' alanı yok: #{body.inspect}" unless answers.is_a?(Hash)

      [answers, latency_ms]
    end

    def perform(request)
      return @http.request(request) if @http

      Net::HTTP.start(@endpoint.hostname, @endpoint.port,
                      use_ssl: @endpoint.scheme == "https",
                      open_timeout: OPEN_TIMEOUT,
                      read_timeout: READ_TIMEOUT) do |http|
        http.request(request)
      end
    rescue Timeout::Error, SocketError, Errno::ECONNREFUSED, OpenSSL::SSL::SSLError => e
      raise DecisionError, "Karar modeline ulaşılamadı: #{e.class}: #{e.message}"
    end

    def parse_body(response)
      JSON.parse(response.body.to_s)
    rescue JSON::ParserError => e
      raise DecisionError, "Yanıt JSON olarak çözülemedi (HTTP #{response.code}): #{e.message}"
    end

    # Güvenlik filtresi ve doğrulama hataları HTTP 400 olarak döner.
    def ensure_success!(response, body)
      return if response.is_a?(Net::HTTPSuccess)

      message = body.dig("error", "message") || response.message
      code = body.dig("error", "code") || response.code
      raise DecisionError, "Gemini Decisions API hatası (#{code}): #{message}"
    end

    def parse_choice(answers, question:, latency_ms:)
      answer = answers[question.to_s]
      raise DecisionError, "'#{question}' sorusunun cevabı yanıtta yok" if answer.nil?

      winner = answer["choice"]
      raise DecisionError, "'#{question}' için 'choice' alanı yok" if winner.nil?

      probabilities = (answer["probabilities"] || {}).to_h do |key, value|
        [key.to_sym, value.to_f]
      end

      Choice.new(
        question: question.to_sym,
        winner: winner.to_sym,
        probabilities: probabilities,
        confidence: answer["confidence"]&.to_f,
        latency_ms: latency_ms,
        model: model,
        refused: false
      )
    end

    # score: 0..N-1 arasında olasılık ağırlıklı ortalama; en yakın seviyeye yuvarlanır.
    def parse_score(answers)
      answer = answers["severity"]
      return nil unless answer.is_a?(Hash) && answer["type"] == "score"

      answer["score"]&.round
    end
  end
end
