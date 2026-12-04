# frozen_string_literal: true

require_relative "test_helper"

# Yerel DEMO motoru: determinist olmak ZORUNDA (rand yok).
class TestOfflineEngine < Minitest::Test
  OPTIONS = {
    latency: "Yanıt süresi gecikme yavaş",
    memory: "Bellek tüketimi kaynak",
    none: "Hiçbiri"
  }.freeze

  def setup
    @engine = Yenilik::OfflineEngine.new
  end

  def choose(state)
    @engine.choose(question: "problem", state: state, instructions: "hangisi?", options: OPTIONS)
  end

  def test_demo_motoru_kendini_demo_olarak_etiketler
    assert_predicate @engine, :offline?
    assert_match(/DEMO/, @engine.name)
  end

  def test_ayni_girdi_ayni_dagilimi_verir
    first = choose({ niyet: "yanıt süresi çok yavaş" })
    second = choose({ niyet: "yanıt süresi çok yavaş" })

    assert_equal first.probabilities, second.probabilities
    assert_equal first.winner, second.winner
  end

  def test_olasiliklar_toplami_bire_yakindir
    choice = choose({ niyet: "bellek tüketimi kaynak sınırı" })

    assert_in_delta 1.0, choice.probabilities.values.sum, 0.01
  end

  def test_anahtar_kelime_ortusen_secenek_kazanir
    assert_equal :latency, choose({ niyet: "gecikme ve yanıt süresi sorunumuz var" }).winner
    assert_equal :memory, choose({ niyet: "bellek tüketimi kaynak sınırını aşıyor" }).winner
  end

  def test_anahtar_kelime_sinyali_yokken_sira_onceligi_kullanilir
    # DEMO motoru fail-closed yargısı üretmez (bkz. sınıf dokümantasyonu):
    # sinyal yoksa seçenek sırası (senaryo/matris sırası) zayıf öncelik olur.
    choice = choose({ niyet: "klavyemin tuşları ses çıkarıyor" })

    assert_equal :latency, choice.winner
    refute_predicate choice, :none_wins?
    # none yine de taban ağırlığını taşır, sıfırlanmaz.
    assert_operator choice.probability_of(:none), :>, 0.0
  end

  def test_dagilim_sira_onceligine_gore_azalir
    choice = choose({ niyet: "klavyemin tuşları ses çıkarıyor" })
    values = choice.ranked.map(&:last)

    assert_equal values.sort.reverse, values
    assert_operator choice.probability_of(:latency), :>, choice.probability_of(:memory)
  end

  def test_anahtar_kelime_sinyali_sira_onceligini_ezer
    # memory 2. sırada; buna rağmen kelime örtüşmesi onu öne çıkarır.
    choice = choose({ niyet: "bellek tüketimi kaynak sınırı aşıldı" })

    assert_equal :memory, choice.winner
  end

  def test_gecikme_olculur_ve_negatif_olmaz
    assert_operator choose({ niyet: "gecikme" }).latency_ms, :>=, 0
  end

  def test_siddet_puani_seviye_araliginda_kalir
    levels = ["düşük", "orta", "yüksek"]
    _choice, severity = @engine.choose_with_severity(
      question: "problem", state: { niyet: "gecikme yavaş" },
      instructions: "?", options: OPTIONS, severity_levels: levels
    )

    assert_includes 0...levels.size, severity
  end
end
