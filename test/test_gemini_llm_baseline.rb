# frozen_string_literal: true

require_relative "test_helper"

# System 2 kıyas ölçümü — ağsız, sahte HTTP ile.
class TestGeminiLlmBaseline < Minitest::Test
  def generate_response(text: "TRIZ yaklaşımı şöyledir...")
    FakeResponse.new(
      body: JSON.generate(candidates: [{ content: { parts: [{ text: text }] } }])
    )
  end

  def test_sureyi_ve_karakter_sayisini_olcer
    http = FakeHttp.new(generate_response(text: "a" * 1200))
    measurement = Yenilik::GeminiLlmBaseline.new(api_key: "k", http: http).measure("problem?")

    assert_equal 1200, measurement.characters
    assert_operator measurement.latency_ms, :>=, 0
    assert_equal "gemini-flash-lite-latest", measurement.model
  end

  def test_istek_generatecontent_semasina_uyar
    http = FakeHttp.new(generate_response)
    Yenilik::GeminiLlmBaseline.new(api_key: "gizli", http: http).measure("problem?")

    request = http.requests.fetch(0)
    payload = JSON.parse(request.body)

    assert_equal "gizli", request["x-goog-api-key"]
    assert_equal "problem?", payload.dig("contents", 0, "parts", 0, "text")
  end

  def test_model_bulunamazsa_listeden_uretim_yapabilen_modele_duser
    not_found = FakeResponse.new(body: JSON.generate(error: { code: 404 }), code: "404", success: false)
    models = FakeResponse.new(
      body: JSON.generate(models: [
        { name: "models/gemini-decision-1", supportedGenerationMethods: ["decide"] },
        { name: "models/gemini-3-flash", supportedGenerationMethods: %w[generateContent] }
      ])
    )
    http = FakeHttp.new([not_found, models, generate_response])

    measurement = Yenilik::GeminiLlmBaseline.new(api_key: "k", http: http).measure("problem?")

    assert_equal "gemini-3-flash", measurement.model
    assert_equal 3, http.requests.size
  end

  # Gerçek ListModels çıktısında ilk generateContent modeli bir TTS modeli
  # çıkabiliyor; kıyas için metin üretmeyen modeller atlanmalı.
  def test_metin_uretmeyen_modeller_atlanir
    not_found = FakeResponse.new(body: "{}", code: "404", success: false)
    models = FakeResponse.new(
      body: JSON.generate(models: [
        { name: "models/gemini-2.5-flash-preview-tts", supportedGenerationMethods: %w[generateContent] },
        { name: "models/text-embedding-004", supportedGenerationMethods: %w[generateContent] },
        { name: "models/gemini-flash-lite-latest", supportedGenerationMethods: %w[generateContent] }
      ])
    )
    http = FakeHttp.new([not_found, models, generate_response])

    measurement = Yenilik::GeminiLlmBaseline.new(api_key: "k", http: http).measure("problem?")

    assert_equal "gemini-flash-lite-latest", measurement.model
  end

  def test_kararli_takma_ad_tek_surumlu_modele_tercih_edilir
    not_found = FakeResponse.new(body: "{}", code: "404", success: false)
    models = FakeResponse.new(
      body: JSON.generate(models: [
        { name: "models/gemini-3.5-pro-exp-0921", supportedGenerationMethods: %w[generateContent] },
        { name: "models/gemini-flash-latest", supportedGenerationMethods: %w[generateContent] },
        { name: "models/gemini-flash-lite-latest", supportedGenerationMethods: %w[generateContent] }
      ])
    )
    http = FakeHttp.new([not_found, models, generate_response])

    measurement = Yenilik::GeminiLlmBaseline.new(api_key: "k", http: http).measure("problem?")

    assert_equal "gemini-flash-lite-latest", measurement.model
  end

  def test_karar_modeli_kiyas_icin_secilmez
    not_found = FakeResponse.new(body: "{}", code: "404", success: false)
    only_decision = FakeResponse.new(
      body: JSON.generate(models: [
        { name: "models/gemini-decision-1", supportedGenerationMethods: %w[generateContent] }
      ])
    )
    http = FakeHttp.new([not_found, only_decision])

    assert_nil Yenilik::GeminiLlmBaseline.new(api_key: "k", http: http).measure("problem?")
  end

  def test_olcum_basarisiz_olursa_akis_kesilmez
    failing = FakeResponse.new(body: "{}", code: "500", success: false)
    empty_list = FakeResponse.new(body: JSON.generate(models: []))
    http = FakeHttp.new([failing, empty_list])

    assert_nil Yenilik::GeminiLlmBaseline.new(api_key: "k", http: http).measure("problem?")
  end

  def test_olcum_karne_timing_nesnesine_girer
    http = FakeHttp.new(generate_response)
    measurement = Yenilik::GeminiLlmBaseline.new(api_key: "k", http: http).measure("x")
    timing = Yenilik::Timing.new(
      decision_latencies_ms: [200, 200, 200],
      llm_latency_ms: 8000,
      llm_model: measurement.model
    )

    assert_in_delta 40.0, timing.speedup
  end
end
