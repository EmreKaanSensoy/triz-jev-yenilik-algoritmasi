# frozen_string_literal: true

$LOAD_PATH.unshift File.expand_path("../lib", __dir__)

require "minitest/autorun"
require "yenilik"

module TestFactories
  # Ağa çıkmadan Choice üretir.
  def build_choice(question: :problem, probabilities: {}, winner: nil, latency_ms: 180,
                   confidence: nil, refused: false, model: "typesafe/jev-1.13-test")
    symbolized = probabilities.transform_keys(&:to_sym)
    top = symbolized.max_by { |_key, value| value }&.first

    Yenilik::Choice.new(
      question: question,
      winner: refused ? nil : (winner || top),
      probabilities: symbolized,
      confidence: confidence,
      latency_ms: latency_ms,
      model: model,
      refused: refused
    )
  end

  def build_step(number: 2, label: "Problem", user_key: :latency, choice: nil, options: nil)
    choice ||= build_choice(probabilities: { latency: 0.8, memory: 0.15, none: 0.05 })
    options ||= { latency: "Gecikme", memory: "Bellek", none: "Hiçbiri" }

    Yenilik::Step.new(number: number, label: label, user_key: user_key, choice: choice, options: options)
  end

  def build_timing(latencies: [120, 180, 210], llm_latency_ms: nil, llm_model: nil)
    Yenilik::Timing.new(
      decision_latencies_ms: latencies,
      llm_latency_ms: llm_latency_ms,
      llm_model: llm_model
    )
  end
end

# Net::HTTP yerine geçen sahte taşıyıcı: istek gövdesini saklar, hazır yanıt döner.
class FakeHttp
  attr_reader :requests

  def initialize(responses)
    @responses = Array(responses)
    @requests = []
  end

  def request(request)
    @requests << request
    @responses.shift || raise("FakeHttp: hazır yanıt kalmadı")
  end
end

class FakeResponse
  attr_reader :body, :code, :message

  def initialize(body:, code: "200", message: "OK", success: true)
    @body = body
    @code = code
    @message = message
    @success = success
  end

  def is_a?(klass)
    return @success if klass == Net::HTTPSuccess

    super
  end
end
