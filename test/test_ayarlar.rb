# frozen_string_literal: true

require "test_helper"

# Seçenekler ve sabitler data/ altında durur; bu test onu zorunlu kılar.
class AyarlarTesti < Minitest::Test
  include TestFabrikasi

  def test_gercek_data_dizini_yuklenir
    assert_equal 5, ayarlar.kuryeler.size
    assert_equal %i[a b c d e], ayarlar.kuryeler.map(&:kod)
    assert ayarlar.kuryeler.all? { it.ad.start_with?("Kurye") }
  end

  def test_karar_secenekleri_koda_gomulu_degil_dosyadan_gelir
    atama = ayarlar.kararlar.fetch(:atama)

    assert_match(/hangi kuryeye verilmeli/, atama.fetch(:soru))
    assert_equal "hicbiri", atama.dig(:hicbiri, :kod)
    %w[{ad} {eta} {sapma} {bolge}].each { assert_includes atama.fetch(:secenek_kalibi), it }
  end

  def test_triz_ilkeleri_dosyadan_gelir_ve_numaralari_dogrudur
    numaralar = ayarlar.triz.fetch(:ilkeler).map { it.fetch(:numara) }

    assert_equal [3, 23], numaralar
    ayarlar.triz.fetch(:ilkeler).each do |ilke|
      refute_empty ilke.fetch(:vakada).to_s.strip, "her ilkenin vakadaki gerekçesi yazılı olmalı"
    end
  end

  def test_ayirma_ilkeleri_dosyada_tanimli
    kodlar = ayarlar.triz.fetch(:ayirmalar).map { it.fetch(:kod) }

    assert_includes kodlar, "uzayda"
    assert_includes kodlar, "kosulda"
  end

  def test_adalet_agirligi_merkezde_daha_yuksek
    assert_operator ayarlar.adalet_agirligi.fetch(:merkez), :>, ayarlar.adalet_agirligi.fetch(:cevre)
  end

  def test_olcum_varsayilani_en_az_bes_kosu
    assert_operator ayarlar.olcum.fetch(:varsayilan_kosu), :>=, 5
    assert_operator ayarlar.olcum.fetch(:jev_kosu), :>=, 5
  end

  def test_yuklenen_veri_donmustur
    assert_predicate ayarlar.kuryeler, :frozen?
    assert_predicate ayarlar.geri_besleme, :frozen?
    assert_predicate ayarlar.kararlar, :frozen?
  end

  def test_kurye_adlari_hicbiri_secenegini_de_icerir
    assert_equal "Hiçbiri", ayarlar.kurye_adlari.fetch(:hicbiri)
    assert_equal 6, ayarlar.kurye_adlari.size
  end

  def test_eksik_dizin_anlamli_hata_verir
    hata = assert_raises(Dagitim::VeriHatasi) { Dagitim::Ayarlar.yukle("yok/boyle/dizin") }

    assert_match(/Veri dosyası bulunamadı/, hata.message)
  end

  def test_bozuk_yaml_anlamli_hata_verir
    Dir.mktmpdir do |dizin|
      File.write(File.join(dizin, "sehir.yml"), "sehir: [\n  bozuk")

      hata = assert_raises(Dagitim::VeriHatasi) { Dagitim::Ayarlar.yukle(dizin) }
      assert_match(/okunamadı/, hata.message)
    end
  end

  def test_sema_disi_alan_sessizce_gecmez
    assert_raises(ArgumentError) { Dagitim::Sehir.yeni(genislik: 3) }
  end
end

require "tmpdir"
