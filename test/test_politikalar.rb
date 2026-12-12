# frozen_string_literal: true

require "test_helper"

class PolitikalarTesti < Minitest::Test
  include TestFabrikasi

  def setup
    @simulasyon = Dagitim::Simulasyon.new(sehir: ayarlar.sehir, kuryeler: ayarlar.kuryeler)
  end

  # --- ÖNCE: en yakın ---

  def test_en_yakin_her_zaman_en_kisa_teslimati_secer
    kuryeler = [kurye(kod: :a, x: 5, y: 5), kurye(kod: :b, x: 11, y: 11)]
    tahminler = @simulasyon.tahminler_icin(siparis(restoran: [5, 5]), kuryeler)

    secim = Dagitim::Politika::EnYakin.new.sec(siparis: siparis, tahminler:, bolge: :merkez, gini: 0.0)

    assert_equal :a, secim.kod
    assert_nil secim.karar_ms, "kural tabanlı politika ağ çağrısı yapmaz"
  end

  def test_en_yakin_is_yukunu_hic_gormez
    # A çok yüklü ama yakın; en_yakin yine A'yı seçer. Bozulan parametre budur.
    kuryeler = [kurye(kod: :a, x: 5, y: 5, calisma: 500.0), kurye(kod: :b, x: 8, y: 8, calisma: 0.0)]
    tahminler = @simulasyon.tahminler_icin(siparis(restoran: [5, 5]), kuryeler)

    assert_equal :a, Dagitim::Politika::EnYakin.new.sec(siparis: siparis, tahminler:, bolge: :merkez, gini: 0.9).kod
  end

  # --- ÖNCE (ters uç): en adil ---

  def test_en_adil_mesafeyi_gormez_en_bos_kuryeyi_secer
    kuryeler = [kurye(kod: :a, x: 5, y: 5, calisma: 500.0), kurye(kod: :b, x: 11, y: 11, calisma: 0.0)]
    tahminler = @simulasyon.tahminler_icin(siparis(restoran: [5, 5]), kuryeler)

    assert_equal :b, Dagitim::Politika::EnAdil.new.sec(siparis: siparis, tahminler:, bolge: :merkez, gini: 0.5).kod
  end

  def test_en_adil_esit_yukte_mesafeye_bakar
    kuryeler = [kurye(kod: :a, x: 11, y: 11, calisma: 10.0), kurye(kod: :b, x: 5, y: 5, calisma: 10.0)]
    tahminler = @simulasyon.tahminler_icin(siparis(restoran: [5, 5]), kuryeler)

    assert_equal :b, Dagitim::Politika::EnAdil.new.sec(siparis: siparis, tahminler:, bolge: :merkez, gini: 0.0).kod
  end

  # --- SONRA: TRIZ ---

  def test_triz_yuk_cezasi_yuklu_kuryeyi_geri_plana_atar
    kuryeler = [kurye(kod: :a, x: 5, y: 5, calisma: 400.0), kurye(kod: :b, x: 6, y: 6, calisma: 0.0)]
    tahminler = @simulasyon.tahminler_icin(siparis(restoran: [5, 5]), kuryeler)

    assert_equal :a, Dagitim::Politika::EnYakin.new.sec(siparis: siparis, tahminler:, bolge: :merkez, gini: 0.0).kod
    assert_equal :b, ayarlar.triz_kural.sec(siparis: siparis, tahminler:, bolge: :merkez, gini: 0.0).kod,
                 "TRIZ kuralı yük cezasıyla kararı çevirmeli"
  end

  # TRIZ #3 — kural her yerde aynı değil.
  def test_yerel_kalite_merkezde_adaleti_ceperde_mesafeyi_onceler
    kuryeler = [kurye(kod: :a, x: 5, y: 5, calisma: 60.0), kurye(kod: :b, x: 6, y: 6, calisma: 0.0)]
    tahminler = @simulasyon.tahminler_icin(siparis(restoran: [5, 5]), kuryeler)
    kural = ayarlar.triz_kural

    merkez = kural.skorlar(tahminler, :merkez)
    cevre = kural.skorlar(tahminler, :cevre)

    # Yüklü kuryenin cezası merkezde daha ağırdır.
    assert_operator merkez.fetch(:a) - cevre.fetch(:a), :>, 0.0
    assert_operator ayarlar.adalet_agirligi.fetch(:merkez), :>, ayarlar.adalet_agirligi.fetch(:cevre)
  end

  def test_bolge_ayrimi_kapaliyken_agirlik_tek_tiptir
    kuryeler = [kurye(kod: :a, x: 5, y: 5, calisma: 60.0), kurye(kod: :b, x: 6, y: 6)]
    tahminler = @simulasyon.tahminler_icin(siparis(restoran: [5, 5]), kuryeler)
    tek_tip = ayarlar.triz_kural(bolge_ayrimi: false, geri_besleme_acik: false)

    assert_equal tek_tip.skorlar(tahminler, :merkez), tek_tip.skorlar(tahminler, :cevre)
    refute_equal ayarlar.triz_kural.skorlar(tahminler, :merkez),
                 ayarlar.triz_kural.skorlar(tahminler, :cevre)
  end

  # TRIZ #23 — kapalı döngü.
  def test_geri_besleme_adaletsizlik_yuksekken_kazanci_artirir
    kural = ayarlar.triz_kural
    baslangic = kural.kazanc
    periyot = ayarlar.geri_besleme.fetch(:periyot_siparis)

    periyot.times { kural.geri_besle(0.9) }

    assert_operator kural.kazanc, :>, baslangic
  end

  def test_geri_besleme_adaletsizlik_dusukken_kazanci_azaltir
    kural = ayarlar.triz_kural
    baslangic = kural.kazanc

    ayarlar.geri_besleme.fetch(:periyot_siparis).times { kural.geri_besle(0.0) }

    assert_operator kural.kazanc, :<, baslangic
  end

  def test_geri_besleme_yalnizca_periyotta_calisir
    kural = ayarlar.triz_kural
    baslangic = kural.kazanc

    (ayarlar.geri_besleme.fetch(:periyot_siparis) - 1).times { kural.geri_besle(0.9) }

    assert_in_delta baslangic, kural.kazanc, 0.0001
  end

  def test_geri_besleme_kazanci_veri_araliginda_tutar
    kural = ayarlar.triz_kural
    en_buyuk = ayarlar.geri_besleme.fetch(:kazanc_araligi).last
    en_kucuk = ayarlar.geri_besleme.fetch(:kazanc_araligi).first

    200.times { kural.geri_besle(0.99) }
    assert_operator kural.kazanc, :<=, en_buyuk

    200.times { kural.geri_besle(0.0) }
    assert_operator kural.kazanc, :>=, en_kucuk
  end

  def test_geri_besleme_kapaliyken_kazanc_sabit_kalir
    kural = ayarlar.triz_kural(bolge_ayrimi: true, geri_besleme_acik: false)
    baslangic = kural.kazanc

    50.times { kural.geri_besle(0.99) }

    assert_in_delta baslangic, kural.kazanc, 0.0001
    assert_equal [baslangic], kural.kazanc_gecmisi
  end

  def test_ablasyon_kisa_adlari_ayrisir
    assert_equal "triz", ayarlar.triz_kural.kisa_ad
    assert_equal "tek_tip", ayarlar.triz_kural(bolge_ayrimi: false, geri_besleme_acik: false).kisa_ad
    assert_equal "yalniz_3", ayarlar.triz_kural(bolge_ayrimi: true, geri_besleme_acik: false).kisa_ad
    assert_equal "yalniz_23", ayarlar.triz_kural(bolge_ayrimi: false, geri_besleme_acik: true).kisa_ad
  end

  def test_kural_politikalari_ag_kullanmaz
    refute_predicate ayarlar.en_yakin, :ag_kullanir?
    refute_predicate ayarlar.en_adil, :ag_kullanir?
    refute_predicate ayarlar.triz_kural, :ag_kullanir?
  end
end
