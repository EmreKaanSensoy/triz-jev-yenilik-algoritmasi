# frozen_string_literal: true

require_relative "test_helper"

# Karne puanlama mantığı — tamamı ağsız, sahte karar modeli cevaplarıyla.
class TestScoring < Minitest::Test
  include TestFactories

  def test_modelle_ayni_secim_sifir_ceza_alir
    choice = build_choice(probabilities: { latency: 0.8, memory: 0.15, none: 0.05 })

    assert_equal 0, Yenilik::Scoring.penalty_for(choice, :latency)
  end

  def test_ceza_olasilik_farkiyla_hesaplanir
    choice = build_choice(probabilities: { latency: 0.8, memory: 0.15, none: 0.05 })

    # 0.80 - 0.15 = 0.65 -> x10 = 6.5 -> yukarı yuvarla = 7
    assert_equal 7, Yenilik::Scoring.penalty_for(choice, :memory)
    # 0.80 - 0.05 = 0.75 -> 7.5 -> 8
    assert_equal 8, Yenilik::Scoring.penalty_for(choice, :none)
  end

  def test_bilinmeyen_secenek_sifir_olasilik_sayilir
    choice = build_choice(probabilities: { latency: 0.9, memory: 0.1 })

    assert_in_delta 0.0, choice.probability_of(:boyle_bir_sey_yok)
    assert_equal 9, Yenilik::Scoring.penalty_for(choice, :boyle_bir_sey_yok)
  end

  def test_ceza_on_puanda_tavan_yapar
    choice = build_choice(probabilities: { latency: 1.0, memory: 0.0 })

    assert_equal Yenilik::Scoring::MAX_PENALTY_PER_STEP,
                 Yenilik::Scoring.penalty_for(choice, :memory)
  end

  def test_model_cevap_vermediginde_ceza_yoktur
    choice = build_choice(refused: true, probabilities: {})
    step = build_step(choice: choice)
    score = Yenilik::Scoring.score_step(step)

    assert_predicate score, :refused?
    assert_equal 0, score.penalty
    refute_predicate score, :agreed?
  end

  def test_step_score_modelin_ikinci_guclu_adayini_tasir
    choice = build_choice(probabilities: { latency: 0.7, memory: 0.2, none: 0.1 })
    step = build_step(user_key: :memory, choice: choice)
    score = Yenilik::Scoring.score_step(step)

    assert_equal :latency, score.model_key
    assert_in_delta 0.7, score.model_probability
    assert_equal :memory, score.runner_up_key
    assert_in_delta 0.2, score.runner_up_probability
    assert_equal "Bellek", score.user_label
  end

  def test_kalibrasyon_kullanicinin_isabet_ortalamasidir
    scores = [
      Yenilik::Scoring.score_step(build_step(number: 2, user_key: :latency)),
      Yenilik::Scoring.score_step(build_step(number: 3, user_key: :memory))
    ]

    # (0.80 + 0.15) / 2 = 0.475 -> %47.5
    assert_in_delta 47.5, Yenilik::Scoring.calibration_for(scores)
  end

  def test_kalibrasyon_bos_listede_sifirdir
    assert_in_delta 0.0, Yenilik::Scoring.calibration_for([])
  end

  def test_seviye_ceza_puanina_gore_belirlenir
    assert_equal :usta,  Yenilik::Scoring.level_for(0).key
    assert_equal :usta,  Yenilik::Scoring.level_for(2).key
    assert_equal :kalfa, Yenilik::Scoring.level_for(3).key
    assert_equal :kalfa, Yenilik::Scoring.level_for(8).key
    assert_equal :cirak, Yenilik::Scoring.level_for(9).key
    assert_equal :yamak, Yenilik::Scoring.level_for(40).key
  end

  def test_tam_isabette_icazet_ve_refleks_rozetleri_verilir
    steps = [
      build_step(number: 2, user_key: :latency,
                 choice: build_choice(probabilities: { latency: 0.9, memory: 0.1 }, latency_ms: 150)),
      build_step(number: 3, user_key: :latency, label: "Çelişki",
                 choice: build_choice(probabilities: { latency: 0.85, memory: 0.15 }, latency_ms: 200)),
      build_step(number: 4, user_key: :latency, label: "Çözüm",
                 choice: build_choice(probabilities: { latency: 0.95, memory: 0.05 }, latency_ms: 190))
    ]
    card = Yenilik::Scoring.build_card(
      scenario_title: "Test", intent: "yavaş", steps: steps,
      timing: build_timing(latencies: [150, 200, 190]),
      engine_name: "fake", offline: false
    )

    assert_equal 0, card.penalty_total
    assert_equal :usta, card.level.key
    assert_includes card.badges, :icazet
    assert_includes card.badges, :refleks
    assert_includes card.badges, :celiski_avcisi
    assert_includes card.badges, :matris_ustasi
    assert_includes card.badges, :kalibre
  end

  def test_yavas_yanitta_refleks_rozeti_verilmez
    steps = [build_step(user_key: :latency, choice: build_choice(probabilities: { latency: 1.0 }, latency_ms: 900))]
    card = Yenilik::Scoring.build_card(
      scenario_title: "Test", intent: "yavaş", steps: steps,
      timing: build_timing(latencies: [900]), engine_name: "fake", offline: false
    )

    refute_includes card.badges, :refleks
    assert_includes card.badges, :icazet
  end

  def test_fail_closed_kullanici_da_hicbiri_derse_rozet_kazandirir
    choice = build_choice(probabilities: { latency: 0.2, memory: 0.1, none: 0.7 })
    step = build_step(user_key: :none, choice: choice,
                      options: { latency: "Gecikme", memory: "Bellek", none: "Hiçbiri" })
    score = Yenilik::Scoring.score_step(step)

    assert_predicate score, :fail_closed_match?
    refute_predicate score, :fail_closed_warning?
    assert_equal 0, score.penalty

    card = Yenilik::Scoring.build_card(
      scenario_title: "Test", intent: "belirsiz", steps: [step],
      timing: build_timing(latencies: [120]), engine_name: "fake", offline: false
    )
    assert_includes card.badges, :fail_closed
  end

  def test_model_hicbiri_derken_kullanici_secerse_uyari_isaretlenir
    choice = build_choice(probabilities: { latency: 0.15, memory: 0.1, none: 0.75 })
    step = build_step(user_key: :latency, choice: choice)
    score = Yenilik::Scoring.score_step(step)

    assert_predicate score, :fail_closed_warning?
    refute_predicate score, :fail_closed_match?
    assert_equal 6, score.penalty
  end

  def test_demo_modunda_refleks_rozeti_verilmez
    steps = [build_step(user_key: :latency,
                        choice: build_choice(probabilities: { latency: 1.0 }, latency_ms: 2))]
    card = Yenilik::Scoring.build_card(
      scenario_title: "Test", intent: "yavaş", steps: steps,
      timing: build_timing(latencies: [2]), engine_name: "DEMO", offline: true
    )

    refute_includes card.badges, :refleks
    assert_includes card.badges, :icazet
  end

  def test_karne_demo_motorunu_isaretler
    card = Yenilik::Scoring.build_card(
      scenario_title: "Test", intent: "yavaş", steps: [build_step],
      timing: build_timing, engine_name: "DEMO", offline: true
    )

    assert_predicate card, :offline?
  end

  def test_timing_hiz_kiyasini_hesaplar
    timing = build_timing(latencies: [100, 200, 300], llm_latency_ms: 9000, llm_model: "x")

    assert_in_delta 200.0, timing.average_ms
    assert_equal 600, timing.total_ms
    assert_equal 100, timing.fastest_ms
    assert_equal 300, timing.slowest_ms
    assert_in_delta 45.0, timing.speedup
  end

  def test_timing_kiyas_yokken_speedup_nil_dondurur
    assert_nil build_timing.speedup
  end
end
