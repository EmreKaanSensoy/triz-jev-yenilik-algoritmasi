# frozen_string_literal: true

require "net/http"
require "uri"
require "json"

module Yenilik
  class DecisionError < StandardError; end
  class MissingApiKey < DecisionError; end

  # OpenRouter Decisions API (TypeSafe Jev) istemcisi.
  #
  #   POST https://openrouter.ai/api/alpha/decisions
  #   Authorization: Bearer <OPENROUTER_API_KEY>
  #
  # Model metin ÜRETMEZ; kapalı seçenek kümesinden birini seçer ve her aday için
  # kalibreli olasılık döndürür. Dokümantasyon:
  #   https://openrouter.ai/docs/guides/features/decisions
  #
  # API anahtarı koda gömülmez; yalnızca ENV.fetch ile okunur.
  class DecisionClient
    ENDPOINT = "https://openrouter.ai/api/alpha/decisions"
    DEFAULT_MODEL = "typesafe/jev-1.13"
    API_KEY_ENV = "OPENROUTER_API_KEY"
    OPEN_TIMEOUT = 10
    READ_TIMEOUT = 30

    attr_reader :model

    def self.api_key_present?
      value = ENV[API_KEY_ENV]
      !value.nil? && !value.strip.empty?
    end

    # api_key verilmezse ENV'den okunur. ENV yoksa MissingApiKey yükselir.
    def initialize(api_key: nil, model: nil, endpoint: ENDPOINT, http: nil)
      @api_key = api_key || read_api_key
      @model = model || ENV.fetch("JEV_MODEL", DEFAULT_MODEL)
      @endpoint = URI.parse(endpoint)
      @http = http
    end

    def name
      "TypeSafe Jev (#{model})"
    end

    def offline?
      false
    end

    # Tek bir "choice" sorusu sorar ve Choice döndürür.
    #
    #   state   : modele verilen bağlam (Hash, Symbol anahtarlı)
    #   options : { anahtar => açıklama } seçenek kümesi
    def choose(question:, state:, instructions:, options:)
      payload = build_payload(
        state: state,
        questions: {
          question => {
            type: "choice",
            instructions: instructions,
            criteria: options.transform_keys(&:to_s)
          }
        }
      )
      answers, latency_ms, served_model = post(payload)
      parse_choice(answers, question: question, latency_ms: latency_ms, served_model: served_model)
    end

    # Bir "choice" ve bir "score" sorusunu TEK istekte sorar.
    # Dönüş: [Choice, Integer|nil] -> seçim ve 0..(levels-1) aralığında şiddet.
    def choose_with_severity(question:, state:, instructions:, options:, severity_levels:)
      payload = build_payload(
        state: state,
        questions: {
          question => {
            type: "choice",
            instructions: instructions,
            criteria: options.transform_keys(&:to_s)
          },
          "severity" => {
            type: "score",
            instructions: "Bu yazılım mühendisliği probleminin aciliyeti ne kadar?",
            criteria: severity_levels
          }
        }
      )
      answers, latency_ms, served_model = post(payload)
      choice = parse_choice(answers, question: question, latency_ms: latency_ms, served_model: served_model)
      [choice, parse_score(answers)]
    end

    private

    def read_api_key
      ENV.fetch(API_KEY_ENV)
    rescue KeyError
      raise MissingApiKey,
            "#{API_KEY_ENV} tanımlı değil. Anahtarı ortam değişkeni olarak verin " \
            "(ör. PowerShell: $env:#{API_KEY_ENV}=\"sk-or-...\"). " \
            "Ağsız denemek için: ruby yenilik.rb --offline"
    end

    def build_payload(state:, questions:)
      {
        model: model,
        state: state,
        questions: questions
      }
    end

    # Dönüş: [answers(String anahtarlı Hash), latency_ms(Integer), served_model(String|nil)]
    def post(payload)
      request = Net::HTTP::Post.new(@endpoint)
      request["Authorization"] = "Bearer #{@api_key}"
      request["Content-Type"] = "application/json"
      request.body = JSON.generate(payload)

      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      response = perform(request)
      latency_ms = ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1000).round

      body = parse_body(response)
      ensure_success!(response, body)

      answers = body["answers"]
      raise DecisionError, "Yanıtta 'answers' alanı yok: #{body.inspect}" unless answers.is_a?(Hash)

      [answers, latency_ms, body["model"]]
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

    def ensure_success!(response, body)
      return if response.is_a?(Net::HTTPSuccess)

      message = body.dig("error", "message") || response.message
      code = body.dig("error", "code") || response.code
      raise DecisionError, "Decisions API hatası (#{code}): #{message}"
    end

    # answers -> Choice. Model soruyu reddettiyse refusal olarak işaretlenir.
    def parse_choice(answers, question:, latency_ms:, served_model:)
      answer = answers[question.to_s]
      raise DecisionError, "'#{question}' sorusunun cevabı yanıtta yok" if answer.nil?

      if answer["type"] == "refusal"
        return Choice.new(question: question.to_sym, winner: nil, probabilities: {},
                          confidence: nil, latency_ms: latency_ms,
                          model: served_model || model, refused: true)
      end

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
        model: served_model || model,
        refused: false
      )
    end

    # score cevabı 0..N-1 arasında ondalıklı gelir; en yakın seviyeye yuvarlanır.
    def parse_score(answers)
      answer = answers["severity"]
      return nil unless answer.is_a?(Hash) && answer["type"] == "score"

      answer["score"]&.round
    end
  end
end
