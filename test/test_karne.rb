# frozen_string_literal: true

require "test_helper"

class KarneTesti < Minitest::Test
  include TestFabrikasi

  def setup
    @cikti = StringIO.new
    @g = Dagitim::Girdi.new(girdi: StringIO.new, cikti: @cikti, renk: false)
    @karne = Dagitim::Karne.new(cikti: @cikti, girdi_yardimcisi: @g)
  end

  def test_vaka_karti_celiskinin_iki_tarafini_ve_karar_noktasini_yazar
    @karne.vaka_karti(ayarlar)
    metin = @cikti.string

    assert_match(/VAKA 28 — Yemek siparişi klonu: kurye atama/, metin)
    assert_match(/↑ İyileşen.*Teslimat hızı/, metin)
    assert_match(/↓ Bozulan.*iş yükü adaleti/, metin)
    assert_match(/Gini/, metin)
    assert_match(/#3 Yerel kalite \+ #23 Geri besleme/, metin)
    assert_match(/hangi kuryeye verilmeli/, metin)
    assert_match(/Hiçbiri/, metin)
  end

  def test_olcum_tablosu_kosu_sayisini_ve_rejimi_yazar
    deney = Dagitim::Deney.new(ayarlar: ayarlar, kosu: 5, siparis_sayisi: 15)
    @karne.olcum_tablosu(karsilastirma(deney), deney)
    metin = @cikti.string

    assert_match(/ÖLÇÜM — düz gün · 5 koşu x 15 sipariş/, metin)
    assert_match(/tohum 20261214\.\.20261218/, metin)
    assert_match(/Teslimat/, metin)
    assert_match(/Gini/, metin)
  end

  def test_olcum_tablosu_degisim_satirini_basar
    deney = Dagitim::Deney.new(ayarlar: ayarlar, kosu: 5, siparis_sayisi: 20)
    @karne.olcum_tablosu(karsilastirma(deney), deney)

    assert_match(/triz \/ en_yakin/, @cikti.string)
    assert_match(/teslimat [+-]\d+\.\d%/, @cikti.string)
    assert_match(/Gini -\d+\.\d%/, @cikti.string)
  end

  def test_devredilen_siparis_ekranda_aciklanir
    deney = Dagitim::Deney.new(ayarlar: ayarlar, kosu: 5, siparis_sayisi: 6)
    sonuclar = deney.kos(-> { ayarlar.jev(istemci: hicbiri_modeli) })
    tablo = { jev: { ad: "JEV", kosular: sonuclar, ortalama: Dagitim::Olcum.birlestir(sonuclar) } }

    @karne.olcum_tablosu(tablo, deney)

    assert_match(/insana devredilen/, @cikti.string)
    assert_match(/model 'Hiçbiri' dedi, cevap uydurulmadı/, @cikti.string)
  end

  # Yüksek devirde hız/Gini sütunları iyileşme sanılmamalı.
  def test_yuksek_devirde_olcum_sutunlari_icin_uyari_basilir
    deney = Dagitim::Deney.new(ayarlar: ayarlar, kosu: 5, siparis_sayisi: 6)
    sonuclar = deney.kos(-> { ayarlar.jev(istemci: hicbiri_modeli) })
    tablo = { jev: { ad: "JEV", kosular: sonuclar, ortalama: Dagitim::Olcum.birlestir(sonuclar) } }

    @karne.olcum_tablosu(tablo, deney)

    assert_match(/diğer satırlarla kıyaslanamaz/, @cikti.string)
  end

  def test_devir_esigi_altinda_uyari_basilmaz
    deney = Dagitim::Deney.new(ayarlar: ayarlar, kosu: 5, siparis_sayisi: 6)
    sonuclar = deney.kos(-> { ayarlar.triz_kural })
    tablo = { triz: { ad: "TRIZ", kosular: sonuclar, ortalama: Dagitim::Olcum.birlestir(sonuclar) } }

    @karne.olcum_tablosu(tablo, deney)

    refute_match(/kıyaslanamaz/, @cikti.string)
    refute_match(/insana devredilen/, @cikti.string)
  end

  def test_canli_karar_suresi_ekranda_ms_olarak_gorunur
    deney = Dagitim::Deney.new(ayarlar: ayarlar, kosu: 5, siparis_sayisi: 4)
    sonuclar = deney.kos(-> { ayarlar.jev(istemci: Dagitim::SahteModel.new) })
    tablo = { jev: { ad: "JEV", kosular: sonuclar, ortalama: Dagitim::Olcum.birlestir(sonuclar) } }

    @karne.olcum_tablosu(tablo, deney)

    assert_match(/canlı karar süresi.*ortalama \d+ ms, medyan \d+ ms/, @cikti.string)
  end

  def test_yuk_dokumu_en_yuklu_ve_en_bos_kuryeyi_isaretler
    siparisler = Dagitim::SiparisUreteci.uret(sehir: ayarlar.sehir, adet: 30, tohum: 1)
    atamalar, kuryeler = Dagitim::Simulasyon.new(sehir: ayarlar.sehir, kuryeler: ayarlar.kuryeler)
                                            .kos(politika: ayarlar.en_yakin, siparisler:)
    sonuc = Dagitim::Olcum.sonuc(politika: "en_yakin", tohum: 1, siparisler:, atamalar:, kuryeler:)

    @karne.yuk_dokumu(sonuc, ayarlar.kurye_adlari)
    metin = @cikti.string

    assert_match(/← en yüklü/, metin)
    assert_match(/← en boş/, metin)
    assert_match(/Gini\s+0\.\d+/, metin)
    ayarlar.kuryeler.each { assert_match(/#{it.ad}/, metin) }
  end

  def test_uzun_politika_adi_tabloyu_bozmaz
    assert_equal 30, @karne.kisalt("x" * 60, 30).length
    assert_equal "kısa", @karne.kisalt("kısa", 30)
  end

  def test_imzali_azalmayi_iyi_sayar
    assert_match(/-5\.0%/, @karne.imzali("Gini", -5.0))
    assert_match(/\+5\.0%/, @karne.imzali("Gini", 5.0))
  end

  private

  def karsilastirma(deney)
    { en_yakin: -> { ayarlar.en_yakin }, triz: -> { ayarlar.triz_kural } }.to_h do |ad, ureteci|
      kosular = deney.kos(ureteci)
      [ad, { ad: ureteci.call.ad, kosular: kosular, ortalama: Dagitim::Olcum.birlestir(kosular) }]
    end
  end

  def hicbiri_modeli
    Dagitim::SahteModel.new(yanitlar: Array.new(100) do
      { tip: :secim, kazanan: :hicbiri, olasiliklar: { hicbiri: 0.9, a: 0.1 } }
    end)
  end
end
