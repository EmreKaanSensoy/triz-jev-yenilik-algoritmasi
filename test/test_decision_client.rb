# frozen_string_literal: true

require_relative "test_helper"

# Decisions API istemcisi — sahte HTTP taşıyıcısıyla, ağa HİÇ çıkmadan.
class TestDecisionClient < Minitest::Test
  OPTIONS = {
    latency: "Gecikme yüksek",
    memory: "Bellek yetersiz",
    none: "Hiçbiri"
  }.freeze

  def choice_response(body)
    FakeResponse.new(body: JSON.generate(body))
  end

  def client(responses)
    Yenilik::DecisionClient.new(api_key: "test-anahtari", http: FakeHttp.new(responses))
  end

  def test_choice_yanitini_tipli_nesneye_cevirir
    response = choice_response(
      id: "gen-dec-123",
      model: "typesafe/jev-1.13-20260917",
      provider: "TypeSafe",
      answers: {
        problem: {
          type: "choice",
          choice: "latency",
          probabilities: { latency: 0.82, memory: 0.13, none: 0.05 },
          confidence: 0.91
        }
      },
      usage: { input_tokens: 476, output_tokens: 70 }
    )

    choice = client(response).choose(
      question: "problem", state: { niyet: "çok yavaş" },
      instructions: "hangi problem?", options: OPTIONS
    )

    assert_equal :latency, choice.winner
    assert_in_delta 0.82, choice.top_probability
    assert_in_delta 0.13, choice.probability_of(:memory)
    assert_in_delta 0.91, choice.confidence
    assert_equal "typesafe/jev-1.13-20260917", choice.model
    assert_predicate choice, :answered?
    refute_predicate choice, :refused?
    refute_predicate choice, :none_wins?
    assert_operator choice.latency_ms, :>=, 0
  end

  def test_istek_govdesi_decisions_api_semasina_uyar
    http = FakeHttp.new(
      choice_response(answers: { problem: { type: "choice", choice: "latency", probabilities: { latency: 1.0 } } })
    )
    Yenilik::DecisionClient.new(api_key: "gizli", model: "typesafe/jev-1.13", http: http).choose(
      question: "problem", state: { niyet: "yavaş" },
      instructions: "hangisi?", options: OPTIONS
    )

    request = http.requests.fetch(0)
    payload = JSON.parse(request.body)

    assert_equal "Bearer gizli", request["Authorization"]
    assert_equal "application/json", request["Content-Type"]
    assert_equal "typesafe/jev-1.13", payload.fetch("model")
    assert_equal "yavaş", payload.dig("state", "niyet")
    assert_equal "choice", payload.dig("questions", "problem", "type")
    assert_equal "hangisi?", payload.dig("questions", "problem", "instructions")
    # Seçenek kümesi criteria içinde String anahtarlarla gider.
    assert_equal OPTIONS.keys.map(&:to_s).sort,
                 payload.dig("questions", "problem", "criteria").keys.sort
  end

  def test_none_kazandiginda_fail_closed_isaretlenir
    response = choice_response(
      answers: {
        problem: {
          type: "choice", choice: "none",
          probabilities: { latency: 0.18, memory: 0.1, none: 0.72 }
        }
      }
    )

    choice = client(response).choose(
      question: "problem", state: "anlaşılmaz bir istek",
      instructions: "hangisi?", options: OPTIONS
    )

    assert_predicate choice, :none_wins?
    assert_equal :none, choice.winner
  end

  def test_refusal_cevabi_cevapsiz_sayilir
    response = choice_response(answers: { problem: { type: "refusal" } })

    choice = client(response).choose(
      question: "problem", state: "x", instructions: "y", options: OPTIONS
    )

    assert_predicate choice, :refused?
    refute_predicate choice, :answered?
    assert_nil choice.winner
    assert_empty choice.probabilities
    assert_equal 0, Yenilik::Scoring.penalty_for(choice, :latency)
  end

  def test_choice_ve_score_tek_istekte_sorulur
    response = choice_response(
      answers: {
        problem: { type: "choice", choice: "memory", probabilities: { memory: 0.6, latency: 0.4 } },
        severity: { type: "score", score: 1.99, probabilities: { "0" => 0.1, "1" => 0.3, "2" => 0.6 } }
      }
    )
    http = FakeHttp.new(response)
    choice, severity = Yenilik::DecisionClient.new(api_key: "k", http: http).choose_with_severity(
      question: "problem", state: { niyet: "bellek" }, instructions: "?",
      options: OPTIONS, severity_levels: ["düşük", "orta", "yüksek"]
    )

    payload = JSON.parse(http.requests.fetch(0).body)

    assert_equal %w[problem severity], payload.fetch("questions").keys.sort
    assert_equal "score", payload.dig("questions", "severity", "type")
    assert_equal ["düşük", "orta", "yüksek"], payload.dig("questions", "severity", "criteria")
    assert_equal :memory, choice.winner
    assert_equal 2, severity
    # Tek HTTP isteği: iki soru bir turda sorulur.
    assert_equal 1, http.requests.size
  end

  def test_api_hatasi_anlasilir_sekilde_yukselir
    response = FakeResponse.new(
      body: JSON.generate(error: { code: 402, message: "Insufficient credits" }),
      code: "402", success: false
    )

    error = assert_raises(Yenilik::DecisionError) do
      client(response).choose(question: "problem", state: "x", instructions: "y", options: OPTIONS)
    end

    assert_match(/402/, error.message)
    assert_match(/Insufficient credits/, error.message)
  end

  def test_bozuk_json_yakalanir
    response = FakeResponse.new(body: "<html>gateway error</html>", code: "502", success: false)

    assert_raises(Yenilik::DecisionError) do
      client(response).choose(question: "problem", state: "x", instructions: "y", options: OPTIONS)
    end
  end

  def test_answers_alani_yoksa_hata_verir
    response = choice_response(id: "gen-dec-1", usage: { input_tokens: 1, output_tokens: 0 })

    assert_raises(Yenilik::DecisionError) do
      client(response).choose(question: "problem", state: "x", instructions: "y", options: OPTIONS)
    end
  end

  def test_sorunun_cevabi_eksikse_sessizce_gecilmez
    response = choice_response(answers: { baska_soru: { type: "choice", choice: "latency" } })

    error = assert_raises(Yenilik::DecisionError) do
      client(response).choose(question: "problem", state: "x", instructions: "y", options: OPTIONS)
    end

    assert_match(/problem/, error.message)
  end

  def test_api_anahtari_yoksa_MissingApiKey_yukselir
    original = ENV.delete("OPENROUTER_API_KEY")

    error = assert_raises(Yenilik::MissingApiKey) { Yenilik::DecisionClient.new }
    assert_match(/OPENROUTER_API_KEY/, error.message)
  ensure
    ENV["OPENROUTER_API_KEY"] = original if original
  end

  def test_api_anahtari_varligi_bos_degeri_saymaz
    original = ENV["OPENROUTER_API_KEY"]
    ENV["OPENROUTER_API_KEY"] = "   "

    refute Yenilik::DecisionClient.api_key_present?

    ENV["OPENROUTER_API_KEY"] = "sk-or-test"
    assert Yenilik::DecisionClient.api_key_present?
  ensure
    if original.nil?
      ENV.delete("OPENROUTER_API_KEY")
    else
      ENV["OPENROUTER_API_KEY"] = original
    end
  end

  def test_istemci_varsayilan_olarak_cevrimici_moddadir
    refute_predicate client(choice_response(answers: {})), :offline?
  end
end
