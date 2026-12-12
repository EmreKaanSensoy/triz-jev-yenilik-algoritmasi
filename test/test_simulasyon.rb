# frozen_string_literal: true

require "test_helper"

class SimulasyonTesti < Minitest::Test
  include TestFabrikasi

  def setup
    @simulasyon = Dagitim::Simulasyon.new(sehir: ayarlar.sehir, kuryeler: ayarlar.kuryeler)
  end

  def test_siparisler_zamana_gore_sirali_ve_numaralar_ardisik
    siparisler = Dagitim::SiparisUreteci.uret(sehir: ayarlar.sehir, adet: 25, tohum: 5)

    assert_equal siparisler.map(&:dakika).sort, siparisler.map(&:dakika)
    assert_equal (1..25).to_a, siparisler.map(&:no)
  end

  def test_ayni_tohum_ayni_siparisler
    bir = Dagitim::SiparisUreteci.uret(sehir: ayarlar.sehir, adet: 10, tohum: 99)
    iki = Dagitim::SiparisUreteci.uret(sehir: ayarlar.sehir, adet: 10, tohum: 99)
    farkli = Dagitim::SiparisUreteci.uret(sehir: ayarlar.sehir, adet: 10, tohum: 100)

    assert_equal bir, iki
    refute_equal bir, farkli
  end

  def test_siparisler_vardiya_penceresi_icinde
    siparisler = Dagitim::SiparisUreteci.uret(sehir: ayarlar.sehir, adet: 50, tohum: 3)

    assert_operator siparisler.map(&:dakika).max, :<=, ayarlar.sehir.pencere_dakika
    assert_operator siparisler.map(&:dakika).min, :>=, 0
  end

  def test_yogun_rejim_siparisleri_pencereye_toplar
    yogun = Dagitim::SiparisUreteci.uret(sehir: ayarlar.sehir, adet: 60, tohum: 3,
                                         yogun_saat: ayarlar.yogun_saat)
    baslangic = ayarlar.yogun_saat.fetch(:baslangic_dakika)
    bitis = baslangic + ayarlar.yogun_saat.fetch(:pencere_dakika)

    pencerede = yogun.count { it.dakika.between?(baslangic, bitis) }

    assert_operator pencerede, :>, 30, "siparişlerin çoğu yoğun pencerede olmalı"
  end

  def test_tahmin_hazirlik_suresinden_once_alinamaz
    kuryeler = [kurye(kod: :a, x: 5, y: 5)]
    tahmin = @simulasyon.tahminler_icin(siparis(restoran: [5, 5], hazirlik: 15.0), kuryeler).first

    assert_operator tahmin.alim_dakika, :>=, 15.0, "yemek hazır olmadan alınamaz"
  end

  def test_tahmin_mesgul_kuryeyi_bekletir
    bos = @simulasyon.tahminler_icin(siparis, [kurye(kod: :a, x: 5, y: 5, musait: 0.0)]).first
    mesgul = @simulasyon.tahminler_icin(siparis, [kurye(kod: :a, x: 5, y: 5, musait: 100.0)]).first

    assert_operator mesgul.teslimat_suresi, :>, bos.teslimat_suresi
  end

  def test_sapma_adil_paya_gore_hesaplanir
    kuryeler = [kurye(kod: :a, calisma: 90.0), kurye(kod: :b, calisma: 10.0)]
    tahminler = @simulasyon.tahminler_icin(siparis, kuryeler)

    assert_in_delta 40.0, tahminler.detect { it.kurye.kod == :a }.sapma_dakika, 0.01
    assert_in_delta(-40.0, tahminler.detect { it.kurye.kod == :b }.sapma_dakika, 0.01)
  end

  def test_atanan_kurye_musteri_konumuna_tasinir
    siparisler = Dagitim::SiparisUreteci.uret(sehir: ayarlar.sehir, adet: 1, tohum: 11)
    atamalar, kuryeler = @simulasyon.kos(politika: ayarlar.en_yakin, siparisler:)

    secilen = kuryeler.detect { it.kod == atamalar.first.kurye_kod }

    assert_equal siparisler.first.musteri, secilen.konum
    assert_equal 1, secilen.tamamlanan
    assert_operator secilen.musait_dakika, :>, siparisler.first.dakika
  end

  def test_atanmayan_kuryeler_degismez
    siparisler = Dagitim::SiparisUreteci.uret(sehir: ayarlar.sehir, adet: 1, tohum: 11)
    atamalar, kuryeler = @simulasyon.kos(politika: ayarlar.en_yakin, siparisler:)

    degismeyenler = kuryeler.reject { it.kod == atamalar.first.kurye_kod }

    assert_equal 4, degismeyenler.size
    assert(degismeyenler.all? { it.tamamlanan.zero? && it.calisma_dakika.zero? })
  end

  def test_baslangic_kuryeleri_kosudan_sonra_degismez
    oncesi = ayarlar.kuryeler.map(&:to_h)
    @simulasyon.kos(politika: ayarlar.en_yakin,
                    siparisler: Dagitim::SiparisUreteci.uret(sehir: ayarlar.sehir, adet: 20, tohum: 1))

    assert_equal oncesi, ayarlar.kuryeler.map(&:to_h), "Data değişmez: başlangıç durumu korunmalı"
  end

  def test_ayni_simulasyon_iki_kez_kosulabilir
    siparisler = Dagitim::SiparisUreteci.uret(sehir: ayarlar.sehir, adet: 20, tohum: 1)
    bir, = @simulasyon.kos(politika: ayarlar.en_yakin, siparisler:)
    iki, = @simulasyon.kos(politika: ayarlar.en_yakin, siparisler:)

    assert_equal bir.map(&:kurye_kod), iki.map(&:kurye_kod)
  end

  def test_tum_siparisler_atanir
    siparisler = Dagitim::SiparisUreteci.uret(sehir: ayarlar.sehir, adet: 30, tohum: 2)
    atamalar, kuryeler = @simulasyon.kos(politika: ayarlar.triz_kural, siparisler:)

    assert_equal 30, atamalar.size
    assert_equal 0, atamalar.count(&:devredildi?)
    assert_equal 30, kuryeler.sum(&:tamamlanan)
  end

  def test_atama_bolge_bilgisini_restorandan_alir
    siparisler = Dagitim::SiparisUreteci.uret(sehir: ayarlar.sehir, adet: 20, tohum: 4)
    atamalar, = @simulasyon.kos(politika: ayarlar.en_yakin, siparisler:)

    atamalar.zip(siparisler).each do |atama, siparis|
      assert_equal ayarlar.sehir.bolge(siparis.restoran), atama.bolge
    end
  end
end
