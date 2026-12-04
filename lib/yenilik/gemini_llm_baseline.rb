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
    # "-latest" takma adı kullanılır: tek tek sürümler emekliye ayrıldığında
    # (ör. gemini-2.5-flash "no longer available to new users" döndü) kırılmasın.
    DEFAULT_MODEL = "gemini-flash-lite-latest"
    # Metin üretmeyen modeller kıyas için uygun değildir (ses, görsel, gömme...).
    NON_TEXT = /tts|embedding|aqa|image|imagen|veo|audio|live|decision|vision/i
    # Tercih sırası: kararlı takma adlar, sonra hafif modeller.
    PREFERENCES = [
      /\Agemini-flash-lite-latest\z/,
      /\Agemini-flash-latest\z/,
      /flash-lite/,
      /flash/,
      /\Agemini-pro-latest\z/,
      /pro/
    ].freeze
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

    # ListModels: metin üretebilen modeller arasından tercih sırasına göre seçer.
    def discover_model
      names = text_model_names
      return nil if names.empty?

      PREFERENCES.each do |pattern|
        match = names.find { |name| name.match?(pattern) }
        return match if match
      end

      names.first
    end

    def text_model_names
      uri = URI.parse("#{@base}/models?pageSize=200")
      request = Net::HTTP::Get.new(uri)
      request["x-goog-api-key"] = @api_key

      response = perform(uri, request)
      return [] unless response.is_a?(Net::HTTPSuccess)

      models = JSON.parse(response.body.to_s)["models"]
      return [] unless models.is_a?(Array)

      models.filter_map do |entry|
        next unless Array(entry["supportedGenerationMethods"]).include?("generateContent")

        name = entry["name"].to_s.delete_prefix("models/")
        next if name.empty? || name.match?(NON_TEXT)

        name
      end
    rescue JSON::ParserError, DecisionError
      []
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
