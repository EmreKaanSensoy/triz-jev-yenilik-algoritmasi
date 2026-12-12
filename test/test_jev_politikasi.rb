# frozen_string_literal: true

require "test_helper"

# Jev'in karar noktasındaki davranışı: seçenek kümesi, "Hiçbiri" ve güven eşiği.
class JevPolitikasiTesti < Minitest::Test
  include TestFabrikasi

  def setup
    @simulasyon = Dagitim::Simulasyon.new(sehir: ayarlar.sehir, kuryeler: ayarlar.kuryeler)
    @tahminler = @simulasyon.tahminler_icin(siparis(restoran: [5, 5]), ayarlar.kuryeler)
  end

  def test_secenek_kumesi_tum_kuryeler_ve_hicbiri
    casus = SecenekCasusu.new({ a: 0.9, hicbiri: 0.1 })
    ayarlar.jev(istemci: casus).sec(siparis: siparis, tahminler: @tahminler, bolge: :merkez, gini: 0.0)

    assert_equal ayarlar.kuryeler.map(&:kod) + [:hicbiri], casus.secenekler.keys
    assert_includes casus.secenekler.fetch(:hicbiri), "insan operatöre devredilir"
  end

  def test_secenek_metinleri_teslimat_ve_sapma_sayilarini_tasir
    casus = SecenekCasusu.new({ a: 1.0 })
    ayarlar.jev(istemci: casus).sec(siparis: siparis, tahminler: @tahminler, bolge: :merkez, gini: 0.0)

    metin = casus.secenekler.fetch(:a)

    assert_match(/tahmini teslimat \d+ dk/, metin)
    assert_match(/iş yükü sapması [+-]\d+ dk/, metin)
    assert_match(/konum merkez/, metin)
  end

  def test_durum_modele_bolgeyi_ve_gini_degerini_bildirir
    casus = SecenekCasusu.new({ a: 1.0 })
    ayarlar.jev(istemci: casus).sec(siparis: siparis, tahminler: @tahminler, bolge: :cevre, gini: 0.42)

    assert_match(/çeper/, casus.durum.fetch(:bolge))
    assert_in_delta 0.42, casus.durum.fetch(:mevcut_adaletsizlik_gini), 0.001
    assert_equal ayarlar.kuryeler.size, casus.durum.fetch(:adaylar).size
  end

  # Fail-closed: model "Hiçbiri" derse program cevap UYDURMAZ.
  def test_model_hicbiri_derse_siparis_devredilir
    secim = ayarlar.jev(istemci: SecenekCasusu.new({ hicbiri: 0.7, a: 0.3 }))
                   .sec(siparis: siparis, tahminler: @tahminler, bolge: :merkez, gini: 0.0)

    assert_equal :hicbiri, secim.kod
    assert_predicate secim, :devir?
  end

  # Koşulda ayırma: güven eşiğinin altı insana gider.
  def test_guven_esigi_altinda_kalan_karar_uygulanmaz
    dagilim = { a: 0.30, b: 0.26, c: 0.24, d: 0.20 }

    uygulanan = ayarlar.jev(istemci: SecenekCasusu.new(dagilim), guven_esigi: 0.0)
                       .sec(siparis: siparis, tahminler: @tahminler, bolge: :merkez, gini: 0.0)
    devredilen = ayarlar.jev(istemci: SecenekCasusu.new(dagilim), guven_esigi: 0.45)
                        .sec(siparis: siparis, tahminler: @tahminler, bolge: :merkez, gini: 0.0)

    assert_equal :a, uygulanan.kod
    assert_equal :hicbiri, devredilen.kod, "düşük güvenli karar otomatik uygulanmamalı"
  end

  def test_karar_suresi_olculur_ve_dagilim_tasinir
    secim = ayarlar.jev(istemci: SecenekCasusu.new({ b: 0.8, a: 0.2 }))
                   .sec(siparis: siparis, tahminler: @tahminler, bolge: :merkez, gini: 0.0)

    assert_equal :b, secim.kod
    refute_nil secim.karar_ms
    assert_operator secim.karar_ms, :>=, 0
    assert_in_delta 0.8, secim.dagilim.fetch(:b), 0.001
  end

  # Politika, istemcinin bildirdiği HTTP süresini kullanmalı; dış ölçüm
  # hız sınırı beklemesini de kapsar ve kararı olduğundan yavaş gösterir.
  def test_politika_istemcinin_bildirdigi_gecikmeyi_kullanir
    secim = ayarlar.jev(istemci: GecikmeBildirenCasus.new(777))
                   .sec(siparis: siparis, tahminler: @tahminler, bolge: :merkez, gini: 0.0)

    assert_equal 777, secim.karar_ms
  end

  def test_istemci_gecikme_bildirmezse_dis_olcume_dusulur
    secim = ayarlar.jev(istemci: SecenekCasusu.new({ a: 1.0 }))
                   .sec(siparis: siparis, tahminler: @tahminler, bolge: :merkez, gini: 0.0)

    refute_nil secim.karar_ms
  end

  def test_aday_listesi_triz_skoruna_gore_siralanir
    # A aşırı yüklü: TRIZ skoru kötüleşir, aday listesinde geriye düşer.
    kuryeler = ayarlar.kuryeler.map { it.kod == :a ? it.with(calisma_dakika: 900.0) : it }
    tahminler = @simulasyon.tahminler_icin(siparis(restoran: [5, 5]), kuryeler)
    casus = SecenekCasusu.new({ b: 1.0 })

    ayarlar.jev(istemci: casus).sec(siparis: siparis, tahminler:, bolge: :merkez, gini: 0.3)

    assert_equal "Kurye A", casus.durum.fetch(:adaylar).last.fetch(:kurye)
  end

  def test_simulasyon_devredilen_siparisi_atamaz
    siparisler = Dagitim::SiparisUreteci.uret(sehir: ayarlar.sehir, adet: 6, tohum: 1)
    politika = ayarlar.jev(istemci: SecenekCasusu.new({ hicbiri: 1.0 }))

    atamalar, kuryeler = @simulasyon.kos(politika:, siparisler:)

    assert_equal 6, atamalar.count(&:devredildi?)
    assert_equal [0] * kuryeler.size, kuryeler.map(&:tamamlanan)
    assert_equal [0.0] * kuryeler.size, kuryeler.map(&:calisma_dakika)
  end

  def test_politika_bilinmeyen_kurye_secerse_simulasyon_coker
    hata = assert_raises(Dagitim::VeriHatasi) do
      @simulasyon.kos(politika: BozukPolitika.new,
                      siparisler: Dagitim::SiparisUreteci.uret(sehir: ayarlar.sehir, adet: 1, tohum: 1))
    end
    assert_match(/bilinmeyen kurye/i, hata.message)
  end

  # Ağsız casus istemci: gerçek istemcilerle aynı ördek.
  class SecenekCasusu
    attr_reader :secenekler, :durum, :soru

    def initialize(dagilim)
      @dagilim = dagilim
    end

    def ad = "casus"
    def cevrimdisi? = true
    def model = "casus"

    def sec(soru:, durum:, secenekler:)
      @soru = soru
      @durum = durum
      @secenekler = secenekler
      Dagitim::KararCozumleyici.ayristir(
        { tip: :secim, kazanan: @dagilim.max_by(&:last).first,
          olasiliklar: @dagilim, guven: @dagilim.values.max }, model: model
      )
    end
  end

  class GecikmeBildirenCasus
    def initialize(ms) = @ms = ms
    def ad = "casus"
    def cevrimdisi? = true
    def model = "casus"

    def sec(soru:, durum:, secenekler:)
      Dagitim::KararCozumleyici.ayristir(
        { tip: :secim, kazanan: :a, olasiliklar: { a: 1.0 } }, model: model, gecikme_ms: @ms
      )
    end
  end

  class BozukPolitika
    def ad = "bozuk"
    def kisa_ad = "bozuk"
    def ag_kullanir? = false
    def sec(siparis:, tahminler:, bolge:, gini:) = Dagitim::Secim.new(kod: :zzz)
  end
end
