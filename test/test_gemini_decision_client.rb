# frozen_string_literal: true

require_relative "test_helper"

# Gemini Decisions API istemcisi — sahte HTTP taşıyıcısıyla, ağa HİÇ çıkmadan.
class TestGeminiDecisionClient < Minitest::Test
  OPTIONS = {
    latency: "Gecikme yüksek",
    memory: "Bellek yetersiz",
    none: "Hiçbiri"
  }.freeze

  def response_for(body)
    FakeResponse.new(body: JSON.generate(body))
  end

  def client(responses, api_key: "test-anahtari")
    Yenilik::GeminiDecisionClient.new(api_key: api_key, http: FakeHttp.new(responses))
  end

  def test_choice_yanitini_tipli_nesneye_cevirir
    response = response_for(
      answers: {
        problem: {
          type: "choice",
          choice: "latency",
          probabilities: { latency: 0.74, memory: 0.21, none: 0.05 },
          confidence: 0.74
        }
      },
      usage: { total_input_tokens: 120, total_output_tokens: 0, total_tokens: 120 }
    )

    choice = client(response).choose(
      question: "problem", state: { niyet: "çok yavaş" },
      instructions: "hangi problem?", options: OPTIONS
    )

    assert_equal :latency, choice.winner
    assert_in_delta 0.74, choice.top_probability
    assert_in_delta 0.21, choice.probability_of(:memory)
    assert_in_delta 0.74, choice.confidence
    assert_equal "gemini-decision-1", choice.model
    assert_predicate choice, :answered?
    refute_predicate choice, :refused?
    assert_operator choice.latency_ms, :>=, 0
  end

  def test_istek_gemini_semasina_uyar
    http = FakeHttp.new(
      response_for(answers: { problem: { type: "choice", choice: "latency", probabilities: { latency: 1.0 } } })
    )
    Yenilik::GeminiDecisionClient.new(api_key: "gizli-anahtar", http: http).choose(
      question: "problem", state: { niyet: "yavaş", alan: "API" },
      instructions: "hangisi?", options: OPTIONS
    )

    request = http.requests.fetch(0)
    payload = JSON.parse(request.body)

    # Anahtar x-goog-api-key başlığıyla gider, Bearer DEĞİL.
    assert_equal "gizli-anahtar", request["x-goog-api-key"]
    assert_nil request["Authorization"]
    assert_equal "application/json", request["Content-Type"]
    assert_equal "gemini-decision-1", payload.fetch("model")
    assert_equal "choice", payload.dig("questions", "problem", "type")
    assert_equal OPTIONS.keys.map(&:to_s).sort,
                 payload.dig("questions", "problem", "criteria").keys.sort
  end

  def test_yapilandirilmis_durum_json_metni_olarak_gonderilir
    http = FakeHttp.new(
      response_for(answers: { problem: { type: "choice", choice: "latency", probabilities: { latency: 1.0 } } })
    )
    Yenilik::GeminiDecisionClient.new(api_key: "k", http: http).choose(
      question: "problem", state: { niyet: "yavaş", alan: "API" },
      instructions: "hangisi?", options: OPTIONS
    )

    payload = JSON.parse(http.requests.fetch(0).body)
    # input tek bir metin alanıdır; durum JSON dizesi olarak serileştirilir.
    assert_kind_of String, payload.fetch("input")
    assert_equal({ "niyet" => "yavaş", "alan" => "API" }, JSON.parse(payload.fetch("input")))
  end

  def test_metin_durum_oldugu_gibi_gonderilir
    http = FakeHttp.new(
      response_for(answers: { problem: { type: "choice", choice: "latency", probabilities: { latency: 1.0 } } })
    )
    Yenilik::GeminiDecisionClient.new(api_key: "k", http: http).choose(
      question: "problem", state: "düz metin durum", instructions: "?", options: OPTIONS
    )

    assert_equal "düz metin durum", JSON.parse(http.requests.fetch(0).body).fetch("input")
  end

  def test_none_kazandiginda_fail_closed_isaretlenir
    response = response_for(
      answers: {
        problem: { type: "choice", choice: "none",
                   probabilities: { latency: 0.2, memory: 0.1, none: 0.7 } }
      }
    )

    choice = client(response).choose(
      question: "problem", state: "anlaşılmaz", instructions: "?", options: OPTIONS
    )

    assert_predicate choice, :none_wins?
    assert_equal 0, Yenilik::Scoring.penalty_for(choice, :none)
  end

  def test_choice_ve_score_tek_istekte_sorulur
    response = response_for(
      answers: {
        problem: { type: "choice", choice: "memory", probabilities: { memory: 0.65, latency: 0.35 } },
        severity: {
          type: "score", score: 1.8,
          legend: { "0" => "düşük", "1" => "orta", "2" => "yüksek" },
          probabilities: { "0" => 0.05, "1" => 0.1, "2" => 0.85 }
        }
      }
    )
    http = FakeHttp.new(response)
    choice, severity = Yenilik::GeminiDecisionClient.new(api_key: "k", http: http).choose_with_severity(
      question: "problem", state: { niyet: "bellek" }, instructions: "?",
      options: OPTIONS, severity_levels: ["düşük", "orta", "yüksek"]
    )

    payload = JSON.parse(http.requests.fetch(0).body)

    assert_equal %w[problem severity], payload.fetch("questions").keys.sort
    assert_equal "score", payload.dig("questions", "severity", "type")
    assert_equal ["düşük", "orta", "yüksek"], payload.dig("questions", "severity", "criteria")
    assert_equal :memory, choice.winner
    assert_equal 2, severity
    assert_equal 1, http.requests.size
  end

  def test_guvenlik_filtresi_400_hatasi_anlasilir_sekilde_yukselir
    response = FakeResponse.new(
      body: JSON.generate(error: { code: "safety", message: "Blocked by safety filters" }),
      code: "400", success: false
    )

    error = assert_raises(Yenilik::DecisionError) do
      client(response).choose(question: "problem", state: "x", instructions: "y", options: OPTIONS)
    end

    assert_match(/safety/, error.message)
    assert_match(/Blocked by safety filters/, error.message)
  end

  def test_answers_alani_yoksa_hata_verir
    assert_raises(Yenilik::DecisionError) do
      client(response_for(usage: { total_tokens: 1 })).choose(
        question: "problem", state: "x", instructions: "y", options: OPTIONS
      )
    end
  end

  def test_sorunun_cevabi_eksikse_sessizce_gecilmez
    response = response_for(answers: { baska: { type: "choice", choice: "latency" } })

    error = assert_raises(Yenilik::DecisionError) do
      client(response).choose(question: "problem", state: "x", instructions: "y", options: OPTIONS)
    end

    assert_match(/problem/, error.message)
  end

  def test_api_anahtari_yoksa_MissingApiKey_ucretsiz_adresi_soyler
    original = ENV.delete("GEMINI_API_KEY")

    error = assert_raises(Yenilik::MissingApiKey) { Yenilik::GeminiDecisionClient.new }
    assert_match(/GEMINI_API_KEY/, error.message)
    assert_match(%r{aistudio\.google\.com/apikey}, error.message)
  ensure
    ENV["GEMINI_API_KEY"] = original if original
  end

  def test_api_anahtari_varligi_bos_degeri_saymaz
    original = ENV["GEMINI_API_KEY"]
    ENV["GEMINI_API_KEY"] = "  "

    refute Yenilik::GeminiDecisionClient.api_key_present?

    ENV["GEMINI_API_KEY"] = "AIza-test"
    assert Yenilik::GeminiDecisionClient.api_key_present?
  ensure
    if original.nil?
      ENV.delete("GEMINI_API_KEY")
    else
      ENV["GEMINI_API_KEY"] = original
    end
  end

  def test_iki_saglayici_ayni_arayuzu_sunar
    %i[name model offline? choose choose_with_severity].each do |method|
      assert Yenilik::GeminiDecisionClient.instance_methods.include?(method),
             "GeminiDecisionClient ##{method} eksik"
      assert Yenilik::DecisionClient.instance_methods.include?(method),
             "DecisionClient ##{method} eksik"
    end
  end
end
