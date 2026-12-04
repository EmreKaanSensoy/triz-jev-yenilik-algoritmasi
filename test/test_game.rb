# frozen_string_literal: true

require "stringio"
require_relative "test_helper"

# Sahte karar modeli: gerçek istemcinin arayüzünü taklit eder, ağa çıkmaz.
# Her soruya sırayla verilmiş dağılımı döndürür ve sorulan state'i kaydeder.
class FakeEngine
  attr_reader :calls

  def initialize(answers)
    @answers = answers
    @calls = []
  end

  def name
    "Sahte karar modeli"
  end

  def offline?
    false
  end

  def choose(question:, state:, instructions:, options:)
    @calls << { question: question.to_sym, state: state, options: options.keys }
    probabilities = @answers.fetch(question.to_sym)

    Yenilik::Choice.new(
      question: question.to_sym,
      winner: probabilities.max_by { |_key, value| value }.first,
      probabilities: probabilities,
      confidence: probabilities.values.max,
      latency_ms: 210,
      model: "fake-jev",
      refused: false
    )
  end

  def choose_with_severity(question:, state:, instructions:, options:, severity_levels:)
    [choose(question: question, state: state, instructions: instructions, options: options),
     severity_levels.size - 1]
  end
end

class TestGame < Minitest::Test
  SCENARIO = Yenilik::Catalog.scenario(:backend)

  # backend senaryosu: problem_keys = latency throughput memory cost reliability (+none)
  # degrade_keys (latency hariç) = memory cost tech_debt stale_state observability (+none)
  def answers(problem: { latency: 0.78, throughput: 0.1, memory: 0.07, cost: 0.03, reliability: 0.01, none: 0.01 },
              celiski: { memory: 0.62, cost: 0.2, tech_debt: 0.1, stale_state: 0.05, observability: 0.02, none: 0.01 },
              cozum: nil)
    { problem: problem, celiski: celiski, cozum: cozum || solution_distribution }
  end

  # Hız (9) x Bellek (26) hücresi: ilke 10, 7, 3, 16
  def solution_distribution
    { ilke_10: 0.71, ilke_7: 0.18, ilke_3: 0.07, ilke_16: 0.03, none: 0.01 }
  end

  def play(script, engine_answers = answers)
    input = StringIO.new(script.join("\n") + "\n")
    output = StringIO.new
    prompt = Yenilik::Prompt.new(input: input, output: output, color: false)
    engine = FakeEngine.new(engine_answers)
    card = Yenilik::Game.new(engine: engine, prompt: prompt, scenario: SCENARIO).play
    [card, output.string, engine]
  end

  def test_dort_adimli_akis_bastan_sona_calisir
    # niyet, problem=1 (latency), çelişki=1 (memory), çözüm=1 (ilke 10)
    card, text, engine = play(["Sepet servisi 4 saniyede yanıt veriyor", "1", "1", "1"])

    assert_match(/ADIM 1 — Niyet \/ Problem Girişi/, text)
    assert_match(/ADIM 2 — İyileştirilecek Problemi Seç/, text)
    assert_match(/ADIM 3 — Çelişki/, text)
    assert_match(/ADIM 3 \(devam\) — TRIZ Çözüm Adayı Seç/, text)

    assert_equal 3, card.step_scores.size
    assert_equal [2, 3, 4], card.step_scores.map(&:number)
    assert_equal %i[problem celiski cozum], engine.calls.map { |call| call[:question] }
    assert_equal "Sepet servisi 4 saniyede yanıt veriyor", card.intent
  end

  def test_kullanici_modelle_ortusurse_sifir_ceza_ve_icazet
    card, = play(["çok yavaş", "1", "1", "1"])

    assert_equal 0, card.penalty_total
    assert_equal :usta, card.level.key
    assert_includes card.badges, :icazet
    assert card.step_scores.all?(&:agreed?)
  end

  def test_kullanici_sapinca_ceza_puani_birikir
    # Kullanıcı her adımda 2. seçeneği seçiyor:
    #   Adım 2: throughput (model %78 latency dedi)      -> 0.78-0.10 = 0.68 -> 7
    #   Adım 3: cost       (model %62 memory dedi)       -> 0.62-0.20 = 0.42 -> 5
    #   Adım 4: Verim(39) x Maliyet(22) hücresi açılır: ilke 5, 27, 15, 19
    #           kullanıcı ilke_27 (model %60 ilke_5 dedi) -> 0.60-0.25 = 0.35 -> 4
    cell = { ilke_5: 0.6, ilke_27: 0.25, ilke_15: 0.1, ilke_19: 0.04, none: 0.01 }
    card, _text, engine = play(["çok yavaş", "2", "2", "2"], answers(cozum: cell))

    cozum_call = engine.calls.find { |call| call[:question] == :cozum }
    assert_equal %i[ilke_5 ilke_27 ilke_15 ilke_19 none], cozum_call[:options]

    assert_equal [7, 5, 4], card.step_scores.map(&:penalty)
    assert_equal 16, card.penalty_total
    assert_equal :cirak, card.level.key
    refute_includes card.badges, :icazet
  end

  def test_model_kullanicinin_seciminden_once_karar_verir
    # Model state'inde kullanıcının seçimi YOKTUR (sızma olmamalı).
    _card, _text, engine = play(["gecikme sorunu", "1", "1", "1"])
    problem_call = engine.calls.find { |call| call[:question] == :problem }

    assert_equal %i[niyet alan], problem_call[:state].keys
    refute_includes problem_call[:state].values.map(&:to_s), "latency"
  end

  def test_secenek_kumesinde_her_adimda_none_bulunur
    _card, _text, engine = play(["gecikme", "1", "1", "1"])

    engine.calls.each do |call|
      assert_includes call[:options], :none, "#{call[:question]} adımında none yok"
    end
  end

  def test_celiski_adiminda_iyilestirilen_problem_tekrar_sunulmaz
    _card, _text, engine = play(["gecikme", "1", "1", "1"])
    celiski_call = engine.calls.find { |call| call[:question] == :celiski }

    refute_includes celiski_call[:options], :latency
  end

  def test_cozum_adaylari_matris_hucresinden_gelir
    _card, text, engine = play(["gecikme", "1", "1", "1"])
    cozum_call = engine.calls.find { |call| call[:question] == :cozum }

    assert_equal %i[ilke_10 ilke_7 ilke_3 ilke_16 none], cozum_call[:options]
    assert_match(/#9 Hız iyileşirken #26 Madde miktarı bozuluyor/, text)
    assert_match(/Hücre matriste tanımlı/, text)
  end

  def test_kullanici_hicbiri_derse_matris_modelin_secimiyle_acilir
    # problem=6 -> none (6 seçenek: 5 problem + none)
    card, text, = play(["tuhaf bir problem", "6", "1", "1"])

    assert_match(/fail-closed/, text)
    assert_match(/Matris satırı modelin en güçlü adayıyla açıldı/, text)
    assert_equal :none, card.step_scores.first.user_key
    # Model latency dedi (%78); none %1 -> ceza tavanı
    assert_equal 8, card.step_scores.first.penalty
  end

  def test_model_hicbiri_derken_kullanici_da_durursa_rozet_alir
    none_heavy = { latency: 0.12, throughput: 0.05, memory: 0.04, cost: 0.02,
                   reliability: 0.02, none: 0.75 }
    card, = play(["klavyem ses çıkarıyor", "6", "1", "1"], answers(problem: none_heavy))

    assert_includes card.badges, :fail_closed
    assert_equal 0, card.step_scores.first.penalty
    assert_predicate card.step_scores.first, :fail_closed_match?
  end

  def test_gecersiz_girdi_tekrar_sorulur_ve_cokmez
    card, text, = play(["gecikme", "99", "abc", "1", "1", "1"])

    assert_match(/1 ile 6 arasında bir sayı gir/, text)
    assert_equal 3, card.step_scores.size
  end

  def test_bos_niyet_tekrar_sorulur
    card, text, = play(["", "   ", "gerçek problem", "1", "1", "1"])

    assert_match(/Boş geçilemez/, text)
    assert_equal "gerçek problem", card.intent
  end

  def test_aciliyet_puani_karneye_islenir
    card, = play(["gecikme", "1", "1", "1"])

    assert_equal Yenilik::Game::SEVERITY_LEVELS.last, card.severity
  end

  def test_gecikmeler_karne_olcumune_tasinir
    card, = play(["gecikme", "1", "1", "1"])

    assert_equal [210, 210, 210], card.timing.decision_latencies_ms
    assert_in_delta 210.0, card.timing.average_ms
  end

  def test_girdi_akisi_biterse_abort_yukselir
    input = StringIO.new("sadece niyet var\n")
    prompt = Yenilik::Prompt.new(input: input, output: StringIO.new, color: false)
    game = Yenilik::Game.new(engine: FakeEngine.new(answers), prompt: prompt, scenario: SCENARIO)

    assert_raises(Yenilik::Abort) { game.play }
  end
end
