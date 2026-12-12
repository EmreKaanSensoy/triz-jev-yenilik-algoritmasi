# frozen_string_literal: true

require "test_helper"

class CliTesti < Minitest::Test
  include TestFabrikasi

  def kos(argv, girdi: "")
    cikti = StringIO.new
    kod = Dagitim::CLI.kos(argv, girdi: StringIO.new(girdi), cikti: cikti)
    [kod, cikti.string]
  end

  def test_yardim_komutlari_ve_bayraklari_listeler
    kod, metin = kos(["--help"])

    assert_equal 0, kod
    %w[olcum jev oyun hiz yuk --kosu --siparis --yogun --sahte --renksiz].each do |parca|
      assert_includes metin, parca
    end
    assert_match(/ruby uygulama\.rb/, metin)
  end

  def test_yardim_anahtari_koda_gommemeyi_yazar
    _, metin = kos(["-h"])

    assert_match(/GEMINI_API_KEY/, metin)
    assert_match(/git geçmişine GİRMEZ/, metin)
    refute_match(/AIza|sk-or-v1-/, metin)
  end

  def test_bilinmeyen_komut_hata_kodu_dondurur
    kod, metin = kos(["zipzip"])

    assert_equal 1, kod
    assert_match(/Bilinmeyen komut: zipzip/, metin)
  end

  def test_olcum_komutu_once_sonra_tablosunu_basar
    kod, metin = kos(%w[olcum --kosu=5 --siparis=12 --renksiz])

    assert_equal 0, kod
    assert_match(/ÖLÇÜM — düz gün · 5 koşu x 12 sipariş/, metin)
    assert_match(/ÖNCE — En yakın kurye/, metin)
    assert_match(/ÖNCE — En boş kurye/, metin)
    assert_match(/ABLASYON — tek tip ağırlık/, metin)
    assert_match(/SONRA — TRIZ #3 Yerel kalite/, metin)
    assert_match(/TRIZ #3 Yerel kalite:/, metin)
    assert_match(/TRIZ #23 Geri besleme:/, metin)
  end

  def test_yogun_bayragi_rejimi_degistirir
    _, metin = kos(%w[olcum --kosu=5 --siparis=12 --yogun --renksiz])

    assert_match(/ÖLÇÜM — yoğun saat/, metin)
  end

  def test_sahte_mod_aga_cikmaz_ve_uyari_basar
    kod, metin = kos(%w[jev --sahte --kosu=5 --siparis=3 --renksiz])

    assert_equal 0, kod
    assert_match(/SAHTE model: gerçek karar modeli değildir/, metin)
    assert_match(/canlı karar süresi/, metin)
  end

  def test_sahte_oyun_karne_basar
    kod, metin = kos(%w[oyun --sahte --siparis=2 --renksiz], girdi: "1\n1\n")

    assert_equal 0, kod
    assert_match(/DISPATCHER KARNESİ/, metin)
    assert_match(/Rozet:/, metin)
  end

  def test_yuk_komutu_iki_politikanin_dokumunu_basar
    kod, metin = kos(%w[yuk --siparis=20 --renksiz])

    assert_equal 0, kod
    assert_match(/ÖNCE \(en yakın\)/, metin)
    assert_match(/SONRA \(TRIZ\)/, metin)
    assert_match(/← en yüklü/, metin)
  end

  def test_menu_vaka_kartini_basar_ve_cikista_sifir_doner
    kod, metin = kos(["--renksiz"], girdi: "6\n")

    assert_equal 0, kod
    assert_match(/VAKA 28/, metin)
    assert_match(/Ne görmek istersin\?/, metin)
  end

  def test_menu_eof_ile_temiz_kapanir
    kod, = kos(["--renksiz"], girdi: "")

    assert_equal 0, kod
  end

  def test_gecersiz_menu_girdisi_tekrar_sorar
    _, metin = kos(["--renksiz"], girdi: "abc\n6\n")

    assert_match(/arası bir sayı girin/, metin)
  end

  def test_anahtar_yoksa_jev_komutu_yol_gosterir
    env_ile("GEMINI_API_KEY" => nil, "OPENROUTER_API_KEY" => nil) do
      kod, metin = kos(%w[jev --kosu=5 --siparis=1 --renksiz])

      assert_equal 1, kod
      assert_match(/GEMINI_API_KEY tanımlı değil/, metin)
      assert_match(/--sahte/, metin)
    end
  end

  def test_gecersiz_sayi_bayragi_varsayilana_duser
    kod, metin = kos(%w[olcum --kosu=abc --siparis=10 --renksiz])

    assert_equal 0, kod
    assert_match(/#{ayarlar.olcum.fetch(:varsayilan_kosu)} koşu/, metin)
  end

  def test_sahte_hiz_tablosu_basilir
    kod, metin = kos(%w[hiz --sahte --kosu=5 --renksiz])

    assert_equal 0, kod
    assert_match(/HIZ TABLOSU/, metin)
    assert_match(/System 1/, metin)
  end
end
