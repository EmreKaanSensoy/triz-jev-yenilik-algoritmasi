# frozen_string_literal: true

require "test_helper"

class GirdiTesti < Minitest::Test
  include TestFabrikasi

  ADAYLAR = [[:a, "Kurye A"], [:b, "Kurye B"], [:hicbiri, "Hiçbiri"]].freeze

  def girdi_ile(metin)
    cikti = StringIO.new
    [Dagitim::Girdi.new(girdi: StringIO.new(metin), cikti: cikti, renk: false), cikti]
  end

  def test_gecerli_sayi_kodu_dondurur
    g, = girdi_ile("2\n")

    assert_equal :b, g.sec(ADAYLAR, soru: "Kim?")
  end

  # to_i YASAK: "abc".to_i = 0 olup 1. seçenek sanılmamalı.
  def test_sayi_olmayan_girdi_birinci_secenege_dusmez
    g, cikti = girdi_ile("abc\n3\n")

    assert_equal :hicbiri, g.sec(ADAYLAR)
    assert_match(/1-3 arası bir sayı girin/, cikti.string)
  end

  def test_aralik_disi_sayilar_reddedilir
    g, cikti = girdi_ile("0\n9\n-1\n1\n")

    assert_equal :a, g.sec(ADAYLAR)
    assert_equal 3, cikti.string.scan(/arası bir sayı girin/).size
  end

  def test_bosluklu_girdi_kabul_edilir
    g, = girdi_ile("  2  \n")

    assert_equal :b, g.sec(ADAYLAR)
  end

  def test_ondalik_girdi_reddedilir
    g, = girdi_ile("1.5\n2\n")

    assert_equal :b, g.sec(ADAYLAR)
  end

  def test_sekizli_gorunumlu_girdi_on_tabanda_okunur
    g, = girdi_ile("03\n")

    assert_equal :hicbiri, g.sec(ADAYLAR), "Integer(s, 10) ile 03 = 3 olmalı"
  end

  def test_eof_nil_dondurur_sonsuz_donguye_girmez
    g, = girdi_ile("")

    assert_nil g.sec(ADAYLAR)
  end

  def test_secenekler_numarali_basilir
    g, cikti = girdi_ile("1\n")
    g.sec(ADAYLAR, soru: "Kim?", not_metni: "ipucu")

    assert_match(/Kim\?/, cikti.string)
    assert_match(/ipucu/, cikti.string)
    assert_match(/1\) Kurye A/, cikti.string)
    assert_match(/3\) Hiçbiri/, cikti.string)
  end

  def test_evet_mi_varsayilani_bos_girdide_kullanir
    g, = girdi_ile("\n")
    assert_equal true, g.evet_mi?("Devam?", varsayilan: true)

    g2, = girdi_ile("\n")
    assert_equal false, g2.evet_mi?("Devam?", varsayilan: false)
  end

  def test_evet_mi_cevaplari
    assert_equal true, girdi_ile("e\n").first.evet_mi?("?")
    assert_equal true, girdi_ile("EVET\n").first.evet_mi?("?")
    assert_equal false, girdi_ile("h\n").first.evet_mi?("?")
    assert_equal false, girdi_ile("").first.evet_mi?("?")
  end

  def test_renksiz_modda_ansi_kacis_dizisi_yok
    g, = girdi_ile("")

    assert_equal "x", g.kalin("x")
    assert_equal "x", g.yesil("x")
    refute_match(/\e\[/, g.kirmizi("x"))
  end

  def test_renkli_modda_ansi_eklenir
    g = Dagitim::Girdi.new(girdi: StringIO.new, cikti: StringIO.new, renk: true)

    assert_match(/\e\[1m/, g.kalin("x"))
    assert_match(/\e\[32m/, g.yesil("x"))
  end

  def test_tty_olmayan_ciktida_renk_kapali
    g = Dagitim::Girdi.new(girdi: StringIO.new, cikti: StringIO.new)

    assert_equal "x", g.kalin("x")
  end
end
