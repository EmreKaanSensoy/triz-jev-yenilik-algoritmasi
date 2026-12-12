# frozen_string_literal: true

require "test_helper"
require "tmpdir"

class GizliTesti < Minitest::Test
  include TestFabrikasi

  def with_env_file(icerik)
    Dir.mktmpdir do |dizin|
      yol = File.join(dizin, ".env")
      File.binwrite(yol, icerik)
      yield yol
    end
  end

  # Sahte ortam: gerçek ENV kirletilmez.
  def ortam(baslangic = {}) = baslangic.dup

  def test_basit_satir_ortama_tasinir
    with_env_file("GEMINI_API_KEY=abc123\n") do |yol|
      o = ortam
      adlar = Dagitim::Gizli.yukle(yol, ortam: o)

      assert_equal ["GEMINI_API_KEY"], adlar
      assert_equal "abc123", o.fetch("GEMINI_API_KEY")
    end
  end

  # En önemli kural: ortamda tanımlı değişken dosyadan EZİLMEZ.
  def test_ortamda_tanimli_degisken_ezilmez
    with_env_file("GEMINI_API_KEY=dosyadan\n") do |yol|
      o = ortam("GEMINI_API_KEY" => "ortamdan")
      adlar = Dagitim::Gizli.yukle(yol, ortam: o)

      assert_empty adlar
      assert_equal "ortamdan", o.fetch("GEMINI_API_KEY")
    end
  end

  def test_ortamdaki_bos_deger_dosyadan_doldurulur
    with_env_file("GEMINI_API_KEY=dosyadan\n") do |yol|
      o = ortam("GEMINI_API_KEY" => "   ")
      Dagitim::Gizli.yukle(yol, ortam: o)

      assert_equal "dosyadan", o.fetch("GEMINI_API_KEY")
    end
  end

  def test_dosya_yoksa_sessizce_gecilir
    assert_empty Dagitim::Gizli.yukle("yok/boyle/.env", ortam: ortam)
  end

  def test_dizin_verilirse_cokmez
    Dir.mktmpdir { |dizin| assert_empty Dagitim::Gizli.yukle(dizin, ortam: ortam) }
  end

  def test_yorum_ve_bos_satirlar_atlanir
    icerik = <<~ENV
      # yorum satiri
      \s
      GEMINI_API_KEY=abc

      # OPENROUTER_API_KEY=devre-disi
    ENV
    with_env_file(icerik) do |yol|
      o = ortam
      Dagitim::Gizli.yukle(yol, ortam: o)

      assert_equal %w[GEMINI_API_KEY], o.keys
    end
  end

  def test_export_oneki_ve_tirnaklar_temizlenir
    with_env_file(%(export GEMINI_API_KEY="abc 123"\nOPENROUTER_API_KEY='sk-x'\n)) do |yol|
      o = ortam
      Dagitim::Gizli.yukle(yol, ortam: o)

      assert_equal "abc 123", o.fetch("GEMINI_API_KEY")
      assert_equal "sk-x", o.fetch("OPENROUTER_API_KEY")
    end
  end

  # Windows'ta Not Defteri CRLF yazar; satir sonu degere karismamali.
  def test_crlf_satir_sonu_degere_karismaz
    with_env_file("GEMINI_API_KEY=abc123\r\nOPENROUTER_API_KEY=def\r\n") do |yol|
      o = ortam
      Dagitim::Gizli.yukle(yol, ortam: o)

      assert_equal "abc123", o.fetch("GEMINI_API_KEY")
      assert_equal "def", o.fetch("OPENROUTER_API_KEY")
    end
  end

  def test_bom_ilk_degisken_adini_bozmaz
    with_env_file("\xEF\xBB\xBFGEMINI_API_KEY=abc\n") do |yol|
      o = ortam
      Dagitim::Gizli.yukle(yol, ortam: o)

      assert_equal "abc", o.fetch("GEMINI_API_KEY")
    end
  end

  def test_bos_deger_tanimlanmaz
    with_env_file("GEMINI_API_KEY=\nBOSLUK=   \n") do |yol|
      o = ortam
      assert_empty Dagitim::Gizli.yukle(yol, ortam: o)
      assert_empty o
    end
  end

  def test_esittir_icermeyen_ve_bozuk_satirlar_atlanir
    with_env_file("bu bir satir degil\n123GECERSIZ=x\nBIR-TIRE=y\nGECERLI=z\n") do |yol|
      o = ortam
      Dagitim::Gizli.yukle(yol, ortam: o)

      assert_equal %w[GECERLI], o.keys
    end
  end

  def test_degerin_icindeki_esittir_korunur
    with_env_file("TOKEN=abc=def==\n") do |yol|
      o = ortam
      Dagitim::Gizli.yukle(yol, ortam: o)

      assert_equal "abc=def==", o.fetch("TOKEN")
    end
  end

  # Donus degeri yalnizca ADLARI tasir: deger hicbir yere sizmaz.
  def test_donus_degeri_deger_icermez
    with_env_file("GEMINI_API_KEY=cok-gizli-deger\n") do |yol|
      adlar = Dagitim::Gizli.yukle(yol, ortam: ortam)

      refute_includes adlar.join(" "), "cok-gizli-deger"
    end
  end

  def test_env_gitignore_icinde
    kurallar = File.read(File.expand_path("../.gitignore", __dir__))

    assert_match(/^\.env$/, kurallar)
  end

  def test_env_depoda_izlenmiyor
    izlenen = `git ls-files .env`.strip

    assert_empty izlenen, ".env asla izlenmemeli"
  end
end
