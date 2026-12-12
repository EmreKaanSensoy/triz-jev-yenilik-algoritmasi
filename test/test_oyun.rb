# frozen_string_literal: true

require "test_helper"

class OyunTesti < Minitest::Test
  include TestFabrikasi

  # Tarif 2 — ceza kuralı Range tablosu.
  def test_ceza_puani_fark_araliklarina_gore
    assert_equal 0, Dagitim::Oyun.ceza(0)
    assert_equal 1, Dagitim::Oyun.ceza(0.05)
    assert_equal 2, Dagitim::Oyun.ceza(0.10)
    assert_equal 2, Dagitim::Oyun.ceza(0.29)
    assert_equal 3, Dagitim::Oyun.ceza(0.30)
    assert_equal 3, Dagitim::Oyun.ceza(0.59)
    assert_equal 5, Dagitim::Oyun.ceza(0.60)
    assert_equal 5, Dagitim::Oyun.ceza(1.0)
  end

  def test_ceza_araliklari_monoton_artar
    cezalar = [0, 0.05, 0.2, 0.4, 0.9].map { Dagitim::Oyun.ceza(it) }

    assert_equal cezalar.sort, cezalar
  end

  def test_oyun_tur_sayisi_kadar_soru_sorar_ve_karne_basar
    turlar, cikti = oyna("1\n" * 3, siparis_sayisi: 3, dagilim: { a: 0.9, b: 0.1 })

    assert_equal 3, turlar.size
    assert_match(/DISPATCHER KARNESİ/, cikti)
    assert_match(/Toplam ceza puanı/, cikti)
    assert_match(/Rozet:/, cikti)
  end

  def test_karne_modelin_dagilimini_ve_sirayi_gosterir
    _, cikti = oyna("1\n", siparis_sayisi: 1, dagilim: { a: 0.7, b: 0.3 })

    assert_match(/Model : %\d+/, cikti)
    assert_match(/tercihi → \d+ ceza/, cikti)
  end

  def test_modelle_ayni_secimde_ceza_sifir_ve_ikiz_rozeti
    # Sipariş ekranı kuryeleri teslimat süresine göre sıralar; 1. sıra en hızlıdır.
    _, cikti = oyna("1\n", siparis_sayisi: 1, dagilim: :en_hizli)

    assert_match(/Toplam ceza puanı: 0/, cikti)
    assert_match(/Jev'in İkizi/, cikti)
  end

  def test_kullanici_modelden_ayrilinca_ceza_birikir
    _, cikti = oyna("1\n" * 4, siparis_sayisi: 4, dagilim: :en_yavas)

    toplam = cikti[/Toplam ceza puanı: (\d+)/, 1].to_i
    assert_operator toplam, :>, 0
  end

  def test_karar_suresi_ekranda_gorunur
    _, cikti = oyna("1\n", siparis_sayisi: 1, dagilim: { a: 1.0 })

    assert_match(/Modelin karar süresi: ortalama \d+ ms/, cikti)
    assert_match(/Sipariş #1\s+\(\d+ ms\)/, cikti)
  end

  def test_eof_oyunu_temiz_bitirir
    turlar, cikti = oyna("", siparis_sayisi: 3, dagilim: { a: 1.0 })

    assert_empty turlar
    refute_match(/DISPATCHER KARNESİ/, cikti)
  end

  def test_model_coktugunde_oyun_devam_eder
    turlar, cikti = oyna("1\n", siparis_sayisi: 1, dagilim: :coken)

    assert_equal 1, turlar.size
    assert_match(/Karar modeli yanıt veremedi/, cikti)
    assert_match(/model yanıt vermedi/, cikti)
  end

  def test_siparis_ekrani_sapma_ve_teslimat_sayilarini_gosterir
    _, cikti = oyna("1\n", siparis_sayisi: 1, dagilim: { a: 1.0 })

    assert_match(/teslimat ~\s*\d+\.\d dk/, cikti)
    assert_match(/iş yükü sapması/, cikti)
    assert_match(/adaletsizlik \(Gini\)/, cikti)
  end

  private

  def oyna(girdi_metni, siparis_sayisi:, dagilim:)
    cikti = StringIO.new
    g = Dagitim::Girdi.new(girdi: StringIO.new(girdi_metni), cikti: cikti, renk: false)
    turlar = Dagitim::Oyun.new(ayarlar: ayarlar, istemci: model_for(dagilim), girdi: g,
                               karne: Dagitim::Karne.new(cikti: cikti, girdi_yardimcisi: g),
                               siparis_sayisi: siparis_sayisi).oyna
    [turlar, cikti.string]
  end

  def model_for(dagilim)
    case dagilim
    when :en_hizli then SiraModeli.new(0)
    when :en_yavas then SiraModeli.new(-1)
    when :coken then CokenModel.new
    else SiraModeli.new(nil, sabit: dagilim)
    end
  end

  # Aday listesindeki belirli sıraya tüm olasılığı veren ağsız model.
  class SiraModeli
    def initialize(sira, sabit: nil)
      @sira = sira
      @sabit = sabit
    end

    def ad = "sıra modeli"
    def cevrimdisi? = true
    def model = "test"

    def sec(soru:, durum:, secenekler:)
      dagilim = @sabit || hesapla(durum, secenekler)
      Dagitim::KararCozumleyici.ayristir(
        { tip: :secim, kazanan: dagilim.max_by(&:last).first, olasiliklar: dagilim }, model: model
      )
    end

    def sec_ve_aciliyet(**) = [sec(**), 0]

    private

    # Oyun ekranı adayları teslimat süresine göre sıralar; model de öyle yapar.
    def hesapla(durum, secenekler)
      sirali = durum.fetch(:adaylar).sort_by { it.fetch(:tahmini_teslimat_dk) }
      hedef = sirali.fetch(@sira)
      kod = secenekler.keys.detect { hedef.fetch(:kurye).downcase.end_with?(it.to_s) }
      secenekler.keys.to_h { [it, it == kod ? 1.0 : 0.0] }
    end
  end

  class CokenModel
    def ad = "çöken"
    def cevrimdisi? = true
    def model = "test"
    def sec(soru:, durum:, secenekler:) = raise(Dagitim::AgHatasi, "bağlantı yok")
    def sec_ve_aciliyet(**) = raise(Dagitim::AgHatasi, "bağlantı yok")
  end
end
