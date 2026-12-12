# frozen_string_literal: true

require "test_helper"

class SehirTesti < Minitest::Test
  include TestFabrikasi

  def setup
    @sehir = ayarlar.sehir
  end

  def test_manhattan_uzakligi_capraz_gitmez
    assert_equal 7, @sehir.uzaklik(nokta(1, 1), nokta(4, 5))
    assert_equal 0, @sehir.uzaklik(nokta(3, 3), nokta(3, 3))
  end

  def test_merkez_sinirlari_veriden_gelir
    assert_equal :merkez, @sehir.bolge(nokta(4, 4))
    assert_equal :merkez, @sehir.bolge(nokta(7, 7))
    assert_equal :cevre, @sehir.bolge(nokta(3, 5))
    assert_equal :cevre, @sehir.bolge(nokta(8, 7))
  end

  def test_merkezde_trafik_daha_yavas
    # Aynı uzaklık, farklı bölge: merkez içi yol daha uzun sürer.
    merkez_ici = @sehir.sure(nokta(5, 5), nokta(5, 7))
    cevre_ici = @sehir.sure(nokta(0, 0), nokta(0, 2))

    assert_operator merkez_ici, :>, cevre_ici
    assert_in_delta 3.2, merkez_ici, 0.001
    assert_in_delta 2.0, cevre_ici, 0.001
  end

  def test_bolgeler_arasi_yol_iki_katsayinin_ortasinda
    # (5,5) merkez, (0,0) çeper: katsayı (1.6+1.0)/2 = 1.3, uzaklık 10
    assert_in_delta 13.0, @sehir.sure(nokta(5, 5), nokta(0, 0)), 0.001
  end

  def test_bilinmeyen_bolge_sessizce_gecmez
    hata = assert_raises(Dagitim::VeriHatasi) { @sehir.birim_dakika(:deniz) }
    assert_match(/Bilinmeyen bölge/, hata.message)
  end

  def test_eksik_dosya_anlamli_hata_verir
    hata = assert_raises(Dagitim::VeriHatasi) { Dagitim::Sehir.yukle("yok/boyle/sehir.yml") }
    assert_match(/okunamadı/, hata.message)
  end

  def test_rastgele_nokta_merkez_kisitina_uyar
    rastgele = Random.new(42)
    20.times do
      assert_equal :merkez, @sehir.bolge(@sehir.rastgele_nokta(rastgele, merkez: true))
      assert_equal :cevre, @sehir.bolge(@sehir.rastgele_nokta(rastgele, merkez: false))
    end
  end

  def test_rastgele_nokta_izgara_icinde_kalir
    rastgele = Random.new(7)
    50.times do
      n = @sehir.rastgele_nokta(rastgele)
      assert_includes 0...@sehir.genislik, n.x
      assert_includes 0...@sehir.yukseklik, n.y
    end
  end
end
