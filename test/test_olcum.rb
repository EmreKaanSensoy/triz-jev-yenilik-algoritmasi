# frozen_string_literal: true

require "test_helper"

class OlcumTesti < Minitest::Test
  include TestFabrikasi

  Olcum = Dagitim::Olcum

  def test_gini_tam_esitlikte_sifir
    assert_in_delta 0.0, Olcum.gini([12.0, 12.0, 12.0, 12.0]), 0.0001
  end

  def test_gini_tek_kisi_her_isi_yapinca_n_1_bolu_n
    # Bilinen kapalı form: tek kişide toplanan yük için G = (n-1)/n
    assert_in_delta 0.75, Olcum.gini([40.0, 0.0, 0.0, 0.0]), 0.0001
    assert_in_delta 0.8, Olcum.gini([5.0, 0.0, 0.0, 0.0, 0.0]), 0.0001
  end

  def test_gini_tek_elemanda_ve_sifir_toplamda_cokmez
    assert_in_delta 0.0, Olcum.gini([9.0]), 0.0001
    assert_in_delta 0.0, Olcum.gini([]), 0.0001
    assert_in_delta 0.0, Olcum.gini([0.0, 0.0, 0.0]), 0.0001
  end

  def test_gini_adaletsizlik_arttikca_buyur
    dengeli = Olcum.gini([20.0, 21.0, 19.0, 20.0])
    bozuk = Olcum.gini([50.0, 10.0, 15.0, 5.0])

    assert_operator bozuk, :>, dengeli
  end

  def test_yuzdelik_ve_medyan
    degerler = [10.0, 20.0, 30.0, 40.0, 100.0]

    assert_in_delta 30.0, Olcum.medyan(degerler), 0.001
    assert_in_delta 100.0, Olcum.yuzdelik(degerler, 0.9), 0.001
    assert_in_delta 10.0, Olcum.yuzdelik(degerler, 0.0), 0.001
  end

  def test_bos_dizide_olculer_cokmez
    assert_in_delta 0.0, Olcum.ortalama([]), 0.001
    assert_in_delta 0.0, Olcum.medyan([]), 0.001
    assert_in_delta 0.0, Olcum.yuzdelik([], 0.9), 0.001
  end

  def test_sonuc_devredilen_siparisi_hiz_ortalamasina_katmaz
    atamalar = [
      atama(kod: :a, sure: 20.0, bolge: :merkez),
      atama(kod: :hicbiri, sure: 0.0, bolge: :cevre, devir: true),
      atama(kod: :b, sure: 30.0, bolge: :cevre)
    ]
    sonuc = Olcum.sonuc(politika: "t", tohum: 1, siparisler: [1, 2, 3],
                        atamalar: atamalar,
                        kuryeler: [kurye(kod: :a, calisma: 20.0, tamamlanan: 1),
                                   kurye(kod: :b, calisma: 30.0, tamamlanan: 1)])

    assert_in_delta 25.0, sonuc.ortalama_teslimat, 0.001
    assert_equal 1, sonuc.devredilen
    assert_equal 2, sonuc.atanan_sayisi
    assert_in_delta 33.3, sonuc.devredilme_orani, 0.1
  end

  def test_sonuc_bolge_bazinda_teslimat_ayirir
    atamalar = [atama(kod: :a, sure: 10.0, bolge: :merkez),
                atama(kod: :a, sure: 20.0, bolge: :merkez),
                atama(kod: :b, sure: 40.0, bolge: :cevre)]
    sonuc = Olcum.sonuc(politika: "t", tohum: 1, siparisler: [1, 2, 3], atamalar: atamalar,
                        kuryeler: [kurye(kod: :a), kurye(kod: :b)])

    assert_in_delta 15.0, sonuc.merkez_teslimat, 0.001
    assert_in_delta 40.0, sonuc.cevre_teslimat, 0.001
  end

  def test_sonuc_adet_ve_dakika_farkini_hesaplar
    sonuc = Olcum.sonuc(politika: "t", tohum: 1, siparisler: [1], atamalar: [],
                        kuryeler: [kurye(kod: :a, tamamlanan: 9, calisma: 90.0),
                                   kurye(kod: :b, tamamlanan: 2, calisma: 20.0)])

    assert_equal 7, sonuc.adet_farki
    assert_in_delta 70.0, sonuc.dakika_farki, 0.001
  end

  def test_birlestir_bos_listeyi_reddeder
    assert_raises(ArgumentError) { Olcum.birlestir([]) }
  end

  def test_birlestir_kosularin_ortalamasini_alir
    kosular = [1, 2, 3].map do |i|
      Olcum.sonuc(politika: "t", tohum: i, siparisler: [1],
                  atamalar: [atama(kod: :a, sure: i * 10.0, bolge: :merkez)],
                  kuryeler: [kurye(kod: :a, calisma: i * 10.0)])
    end
    ortalama = Olcum.birlestir(kosular)

    assert_in_delta 20.0, ortalama.ortalama_teslimat, 0.001
    assert_equal :ortalama, ortalama.tohum
  end

  def test_sonuc_karar_surelerini_toplar
    atamalar = [atama(kod: :a, sure: 10.0, bolge: :merkez, ms: 400),
                atama(kod: :b, sure: 10.0, bolge: :merkez, ms: 600),
                atama(kod: :b, sure: 10.0, bolge: :merkez, ms: nil)]
    sonuc = Olcum.sonuc(politika: "t", tohum: 1, siparisler: [1, 2, 3], atamalar: atamalar,
                        kuryeler: [kurye(kod: :a), kurye(kod: :b)])

    assert_equal [400, 600], sonuc.karar_sureleri_ms
    assert_equal 500, sonuc.ortalama_karar_ms
  end

  private

  def atama(kod:, sure:, bolge:, devir: false, ms: nil)
    Dagitim::Atama.new(siparis: siparis, kurye_kod: kod, teslimat_suresi: sure,
                       mesgul_dakika: sure, bolge: bolge, karar_ms: ms,
                       dagilim: {}, devredildi: devir)
  end
end
