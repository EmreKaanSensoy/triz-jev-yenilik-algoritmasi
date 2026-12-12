# frozen_string_literal: true

require "test_helper"

class KararTesti < Minitest::Test
  include TestFabrikasi

  def test_dagilim_siralamasi_ve_kacinci_tercih
    k = karar({ b: 0.5, a: 0.3, hicbiri: 0.2 })

    assert_equal :b, k.kazanan
    assert_equal({ b: 1, a: 2, hicbiri: 3 }, k.siralama)
    assert_equal 2, k.kacinci(:a)
    assert_nil k.kacinci(:yok)
  end

  def test_bilinmeyen_secenek_nil_degil_sifir_doner
    k = karar({ a: 1.0 })

    assert_in_delta 0.0, k.olasilik(:z), 0.0001
    assert_in_delta 1.0, k.olasilik("a"), 0.0001
  end

  def test_anahtarlar_her_zaman_symbol_olur
    k = Dagitim::Karar.new(kazanan: "a", dagilim: { "a" => 0.6, "b" => 0.4 })

    assert_equal :a, k.kazanan
    assert_equal %i[a b], k.dagilim.keys
  end

  def test_ozet_adlari_kullanir_ve_yuzde_basar
    ozet = karar({ a: 0.7, b: 0.3 }).ozet({ a: "Kurye A", b: "Kurye B" })

    assert_equal "%70 Kurye A | %30 Kurye B", ozet
  end

  def test_hicbiri_ve_cevapli_yuklemleri
    assert_predicate karar({ hicbiri: 0.9, a: 0.1 }), :hicbiri?
    refute_predicate karar({ a: 0.9, hicbiri: 0.1 }), :hicbiri?
    assert_predicate karar({ a: 1.0 }), :cevapli?
  end

  def test_ret_yaniti_cevapsizdir
    k = Dagitim::KararCozumleyici.ayristir({ tip: :ret })

    assert_predicate k, :reddedildi?
    refute_predicate k, :cevapli?
    assert_nil k.kazanan
    assert_in_delta 0.0, k.en_yuksek, 0.0001
  end

  def test_cozumleyici_olasiliklari_float_yapar
    k = Dagitim::KararCozumleyici.ayristir(
      { tip: :secim, kazanan: :a, olasiliklar: { a: 1, b: 0 }, guven: 1 }
    )

    assert_in_delta 1.0, k.dagilim.fetch(:a), 0.0001
    assert_in_delta 1.0, k.guven, 0.0001
  end

  def test_hata_sekli_kararhatasina_cevrilir
    hata = assert_raises(Dagitim::KararHatasi) do
      Dagitim::KararCozumleyici.ayristir({ hata: { mesaj: "güvenlik engeli" } })
    end
    assert_equal "güvenlik engeli", hata.message
  end

  # Fail-closed: tanınmayan şekil sessizce geçmez.
  def test_beklenmeyen_sekil_sessizce_gecmez
    assert_raises(NoMatchingPatternError) { Dagitim::KararCozumleyici.ayristir({ tip: :baska }) }
    assert_raises(NoMatchingPatternError) { Dagitim::KararCozumleyici.ayristir({}) }
    # Eksik 'olasiliklar' tüm kalıbı düşürür: dağılımsız karar kabul edilmez.
    assert_raises(NoMatchingPatternError) do
      Dagitim::KararCozumleyici.ayristir({ tip: :secim, kazanan: :a })
    end
    # Yanlış tipte kazanan da geçmez.
    assert_raises(NoMatchingPatternError) do
      Dagitim::KararCozumleyici.ayristir({ tip: :secim, kazanan: 7, olasiliklar: { a: 1.0 } })
    end
  end

  def test_ikinci_aday
    assert_equal [:a, 0.3], karar({ b: 0.5, a: 0.3, c: 0.2 }).ikinci_aday
  end
end
