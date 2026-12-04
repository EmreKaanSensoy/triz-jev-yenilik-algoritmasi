# frozen_string_literal: true

require "stringio"
require_relative "test_helper"

# Karne çıktısı: ödevde istenen satır biçimi ve ölçüm notu basılıyor mu?
class TestReportCard < Minitest::Test
  include TestFactories

  def render(card)
    output = StringIO.new
    Yenilik::ReportCard.new(output: output, color: false).render(card)
    output.string
  end

  def sample_card(steps: nil, timing: nil, offline: false)
    steps ||= [
      build_step(number: 4, label: "Çözüm", user_key: :memory,
                 choice: build_choice(probabilities: { latency: 0.8, memory: 0.15, none: 0.05 }, latency_ms: 240),
                 options: { latency: "Önbellekleme", memory: "Paralelleştirme", none: "Hiçbiri" })
    ]
    Yenilik::Scoring.build_card(
      scenario_title: "Backend — API", intent: "Uygulamam çok yavaş",
      steps: steps, timing: timing || build_timing(latencies: [240]),
      engine_name: "TypeSafe Jev (typesafe/jev-1.13)", offline: offline,
      severity: "Bu sprint içinde çözülmeli", matrix_note: "Hücre matriste tanımlı."
    )
  end

  def test_karne_satiri_model_yuzdesi_ve_cezayi_basar
    text = render(sample_card)

    assert_match(/Adım 4 \(Çözüm\): Model %80 Önbellekleme/, text)
    assert_match(/2\. güçlü: %15 Paralelleştirme/, text)
    assert_match(/Sen %15 olasılıklı Paralelleştirme dedin/, text)
    assert_match(/7 ceza puanı/, text)
  end

  def test_karne_olcum_bolumunu_ve_ms_degerini_basar
    text = render(sample_card)

    assert_match(/ÖLÇÜM — Refleks Hızı \(System 1\)/, text)
    assert_match(/240 ms/, text)
    assert_match(/Ortalama/, text)
  end

  def test_canli_llm_kiyasi_kat_farkini_basar
    timing = build_timing(latencies: [200], llm_latency_ms: 8400, llm_model: "anthropic/claude-haiku-5.5")
    text = render(sample_card(timing: timing))

    assert_match(/Generative LLM : 8400 ms/, text)
    assert_match(/42\.0 kat hızlı/, text)
  end

  def test_kiyas_yokken_ders_olcumu_notu_basilir
    text = render(sample_card)

    assert_match(/70–500 ms/, text)
    assert_match(/--llm-kiyas/, text)
  end

  def test_seviye_ve_rozetler_basilir
    steps = [build_step(number: 2, user_key: :latency,
                        choice: build_choice(probabilities: { latency: 0.9, memory: 0.1 }, latency_ms: 120))]
    text = render(sample_card(steps: steps))

    assert_match(/USTA — İcazet/, text)
    assert_match(/ROZETLER/, text)
    assert_match(/İCAZET/, text)
    assert_match(/REFLEKS/, text)
  end

  def test_fail_closed_uyarisi_basilir
    steps = [build_step(number: 2, user_key: :latency,
                        choice: build_choice(probabilities: { latency: 0.15, memory: 0.1, none: 0.75 }))]
    text = render(sample_card(steps: steps))

    assert_match(/FAIL-CLOSED/, text)
    assert_match(/Seçenek kümesi bu problemi kapsamıyor/, text)
  end

  def test_demo_modu_karnede_acikca_etiketlenir
    text = render(sample_card(offline: true))

    assert_match(/DEMO MODU/, text)
    assert_match(/gerçek Jev çıktısı değildir/, text)
  end

  def test_refusal_adimi_insana_devredildi_yazar
    steps = [build_step(number: 2, user_key: :latency, choice: build_choice(refused: true, probabilities: {}))]
    text = render(sample_card(steps: steps))

    assert_match(/model cevap vermedi \(refusal\) → insana devredildi/, text)
  end

  def test_renkler_kapatildiginda_ansi_kacis_kodu_yoktur
    refute_includes render(sample_card), "\e["
  end

  def test_coklu_tur_ozeti_basilir
    output = StringIO.new
    card = sample_card
    Yenilik::ReportCard.new(output: output, color: false).render_summary([card, card])
    text = output.string

    assert_match(/TUR ÖZETİ \(2 tur\)/, text)
    assert_match(/Toplam ceza: 14/, text)
  end

  def test_tek_turda_ozet_basilmaz
    output = StringIO.new
    Yenilik::ReportCard.new(output: output, color: false).render_summary([sample_card])

    assert_empty output.string
  end
end
