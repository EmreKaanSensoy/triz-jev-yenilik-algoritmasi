# frozen_string_literal: true

require "net/http"
require "uri"
require "json"

module Yenilik
  # System 2 kıyas ölçümü — Gemini generative API (ücretsiz katman).
  #
  # Aynı problemi metin üreten bir modele sorar ve YALNIZCA süresini ölçer.
  # Üretilen metin okunmaz, karara girmez; amaç karnede "refleks hızı vs.
  # metin üretme hızı" kıyasını canlı sayılarla göstermektir.
  class GeminiLlmBaseline
    BASE = "https://generativelanguage.googleapis.com/v1beta"
    DEFAULT_MODEL = "gemini-2.5-flash"
    API_KEY_ENV = "GEMINI_API_KEY"
    OPEN_TIMEOUT = 10
    READ_TIMEOUT = 60

    attr_reader :model

    def initialize(api_key: nil, model: nil, base: BASE, http: nil)
      @api_key = api_key || ENV.fetch(API_KEY_ENV)
      @model = model || ENV.fetch("LLM_BASELINE_MODEL", DEFAULT_MODEL)
      @base = base
      @http = http
    end

    # Ölçüm başarısız olursa akışı kesmez, nil döner.
    def measure(prompt)
      result = generate(@model, prompt)

      # Varsayılan model bu anahtarda yoksa, listeden üretim yapabilen ilkini dene.
      if result.nil? && (fallback = discover_model)
        @model = fallback
        result = generate(fallback, prompt)
      end

      result
    end

    private

    def generate(model_id, prompt)
      uri = URI.parse("#{@base}/models/#{model_id}:generateContent")
      request = Net::HTTP::Post.new(uri)
      request["x-goog-api-key"] = @api_key
      request["Content-Type"] = "application/json"
      request.body = JSON.generate(contents: [{ parts: [{ text: prompt }] }])

      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      response = perform(uri, request)
      latency_ms = ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1000).round
      return nil unless response.is_a?(Net::HTTPSuccess)

      body = JSON.parse(response.body.to_s)
      text = body.dig("candidates", 0, "content", "parts", 0, "text").to_s

      LlmBaseline::Measurement.new(model: model_id, latency_ms: latency_ms, characters: text.length)
    rescue JSON::ParserError, DecisionError
      nil
    end

    # ListModels: generateContent destekleyen ilk modeli bulur.
    def discover_model
      uri = URI.parse("#{@base}/models")
      request = Net::HTTP::Get.new(uri)
      request["x-goog-api-key"] = @api_key

      response = perform(uri, request)
      return nil unless response.is_a?(Net::HTTPSuccess)

      models = JSON.parse(response.body.to_s)["models"]
      return nil unless models.is_a?(Array)

      found = models.find do |entry|
        Array(entry["supportedGenerationMethods"]).include?("generateContent") &&
          !entry["name"].to_s.include?("decision")
      end
      found&.fetch("name", nil)&.delete_prefix("models/")
    rescue JSON::ParserError, DecisionError
      nil
    end

    def perform(uri, request)
      return @http.request(request) if @http

      Net::HTTP.start(uri.hostname, uri.port,
                      use_ssl: uri.scheme == "https",
                      open_timeout: OPEN_TIMEOUT,
                      read_timeout: READ_TIMEOUT) do |http|
        http.request(request)
      end
    rescue Timeout::Error, SocketError, Errno::ECONNREFUSED, OpenSSL::SSL::SSLError => e
      raise DecisionError, "Kıyas modeline ulaşılamadı: #{e.class}: #{e.message}"
    end
  end
end
