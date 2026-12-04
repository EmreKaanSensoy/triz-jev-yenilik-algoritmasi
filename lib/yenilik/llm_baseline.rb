# frozen_string_literal: true

require "net/http"
require "uri"
require "json"

module Yenilik
  # System 2 kıyas ölçümü (opsiyonel, --llm-kiyas ile açılır).
  #
  # Aynı problemi generative bir LLM'e sorar ve YALNIZCA süresini ölçer.
  # Amaç karar vermek değil; karnede "refleks hızı vs. metin üretme hızı"
  # kıyasını canlı sayılarla göstermektir. Üretilen metin kullanılmaz.
  class LlmBaseline
    ENDPOINT = "https://openrouter.ai/api/v1/chat/completions"
    DEFAULT_MODEL = "anthropic/claude-haiku-5.5"
    API_KEY_ENV = "OPENROUTER_API_KEY"
    OPEN_TIMEOUT = 10
    READ_TIMEOUT = 60

    Measurement = Data.define(:model, :latency_ms, :characters)

    attr_reader :model

    def initialize(api_key: nil, model: nil, endpoint: ENDPOINT, http: nil)
      @api_key = api_key || ENV.fetch(API_KEY_ENV)
      @model = model || ENV.fetch("LLM_BASELINE_MODEL", DEFAULT_MODEL)
      @endpoint = URI.parse(endpoint)
      @http = http
    end

    # Ölçüm başarısız olursa akışı kesmez, nil döner.
    def measure(prompt)
      request = Net::HTTP::Post.new(@endpoint)
      request["Authorization"] = "Bearer #{@api_key}"
      request["Content-Type"] = "application/json"
      request.body = JSON.generate(
        model: @model,
        messages: [{ role: "user", content: prompt }]
      )

      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      response = perform(request)
      latency_ms = ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1000).round
      return nil unless response.is_a?(Net::HTTPSuccess)

      body = JSON.parse(response.body.to_s)
      text = body.dig("choices", 0, "message", "content").to_s

      Measurement.new(model: body["model"] || @model, latency_ms: latency_ms, characters: text.length)
    rescue JSON::ParserError, DecisionError
      nil
    end

    private

    def perform(request)
      return @http.request(request) if @http

      Net::HTTP.start(@endpoint.hostname, @endpoint.port,
                      use_ssl: @endpoint.scheme == "https",
                      open_timeout: OPEN_TIMEOUT,
                      read_timeout: READ_TIMEOUT) do |http|
        http.request(request)
      end
    rescue Timeout::Error, SocketError, Errno::ECONNREFUSED, OpenSSL::SSL::SSLError => e
      raise DecisionError, "Kıyas LLM'ine ulaşılamadı: #{e.class}: #{e.message}"
    end
  end
end
