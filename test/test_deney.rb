# frozen_string_literal: true

require "test_helper"

class DeneyTesti < Minitest::Test
  include TestFabrikasi

  def test_varsayilan_en_az_bes_kosu
    deney = Dagitim::Deney.new(ayarlar: ayarlar)

    assert_operator deney.kosu_sayisi, :>=, 5, "tek koşu gürültüdür: en az 5 koşu"
    assert_equal ayarlar.olcum.fetch(:varsayilan_kosu), deney.kosu_sayisi
  end

  def test_tohumlar_ardisik_ve_tekrarlanabilir
    bir = Dagitim::Deney.new(ayarlar: ayarlar, kosu: 5).tohumlar
    iki = Dagitim::Deney.new(ayarlar: ayarlar, kosu: 5).tohumlar

    assert_equal bir, iki
    assert_equal bir.size, bir.uniq.size
  end

  def test_politikalar_ayni_siparis_akisini_gorur
    deney = Dagitim::Deney.new(ayarlar: ayarlar, kosu: 3, siparis_sayisi: 10)
    yakin = deney.kos(-> { ayarlar.en_yakin })
    triz = deney.kos(-> { ayarlar.triz_kural })

    assert_equal yakin.map(&:tohum), triz.map(&:tohum)
    assert_equal yakin.map(&:siparis_sayisi), triz.map(&:siparis_sayisi)
  end

  def test_ayni_tohum_ayni_sonucu_verir
    deney = Dagitim::Deney.new(ayarlar: ayarlar, kosu: 2, siparis_sayisi: 12)

    assert_equal deney.kos(-> { ayarlar.triz_kural }).map(&:gini),
                 deney.kos(-> { ayarlar.triz_kural }).map(&:gini)
  end

  def test_her_kosu_yeni_politika_nesnesi_alir
    deney = Dagitim::Deney.new(ayarlar: ayarlar, kosu: 3, siparis_sayisi: 20)
    uretilen = []
    deney.kos(-> { ayarlar.triz_kural.tap { uretilen << it } })

    assert_equal 3, uretilen.size
    assert_equal 3, uretilen.map(&:object_id).uniq.size, "geri besleme durumu koşular arası sızmamalı"
  end

  # Çelişkinin kendisi: hız odaklı kural adaleti bozar.
  def test_en_yakin_politikasi_adaletsizlik_uretir
    deney = Dagitim::Deney.new(ayarlar: ayarlar, kosu: 5)
    ortalama = Dagitim::Olcum.birlestir(deney.kos(-> { ayarlar.en_yakin }))

    assert_operator ortalama.gini, :>, 0.1, "en yakın kurye kuralı ölçülebilir adaletsizlik üretmeli"
    assert_operator ortalama.adet_farki, :>, 5
  end

  # TRIZ çözümünün ölçülmüş etkisi.
  def test_triz_adaleti_hizi_feda_etmeden_duzeltir
    deney = Dagitim::Deney.new(ayarlar: ayarlar, kosu: 5)
    once = Dagitim::Olcum.birlestir(deney.kos(-> { ayarlar.en_yakin }))
    sonra = Dagitim::Olcum.birlestir(deney.kos(-> { ayarlar.triz_kural }))

    assert_operator sonra.gini, :<, once.gini * 0.5, "Gini en az yarıya inmeli"
    hiz_kaybi = Dagitim::Deney.degisim(once.ortalama_teslimat, sonra.ortalama_teslimat)
    assert_operator hiz_kaybi, :<, 1.0, "hız kaybı %1'in altında kalmalı"
  end

  # Naif düzeltmenin bedeli: çelişki gerçek.
  def test_yalnizca_adalet_politikasi_hizi_bozar
    deney = Dagitim::Deney.new(ayarlar: ayarlar, kosu: 5)
    once = Dagitim::Olcum.birlestir(deney.kos(-> { ayarlar.en_yakin }))
    adil = Dagitim::Olcum.birlestir(deney.kos(-> { ayarlar.en_adil }))

    assert_operator adil.gini, :<, once.gini
    assert_operator adil.ortalama_teslimat, :>, once.ortalama_teslimat,
                    "adalet-odaklı kural hıza mal olmalı: çelişkinin kanıtı"
  end

  def test_yogun_rejim_celiskiyi_buyutur
    duz = Dagitim::Deney.new(ayarlar: ayarlar, kosu: 5)
    yogun = Dagitim::Deney.new(ayarlar: ayarlar, kosu: 5, yogun: true)

    duz_bedel = bedel(duz)
    yogun_bedel = bedel(yogun)

    assert_equal "yoğun saat", yogun.rejim
    assert_operator yogun_bedel, :>, duz_bedel,
                    "yoğun saatte adalet-odaklı kuralın hız bedeli artmalı"
  end

  def test_degisim_yuzdesi
    assert_in_delta 10.0, Dagitim::Deney.degisim(20.0, 22.0), 0.01
    assert_in_delta(-50.0, Dagitim::Deney.degisim(0.2, 0.1), 0.01)
    assert_in_delta 0.0, Dagitim::Deney.degisim(0.0, 5.0), 0.01
    assert_in_delta 0.0, Dagitim::Deney.degisim(nil, 5.0), 0.01
  end

  def test_karsilastir_her_politika_icin_kosu_ve_ortalama_dondurur
    deney = Dagitim::Deney.new(ayarlar: ayarlar, kosu: 5, siparis_sayisi: 15)
    sonuc = deney.karsilastir({ en_yakin: -> { ayarlar.en_yakin }, triz: -> { ayarlar.triz_kural } })

    assert_equal %i[en_yakin triz], sonuc.keys
    sonuc.each_value do |kayit|
      assert_equal 5, kayit.fetch(:kosular).size
      assert_kind_of Dagitim::Sonuc, kayit.fetch(:ortalama)
    end
  end

  def test_ilerleme_geri_cagrisi_her_kosuda_tetiklenir
    cagri = []
    Dagitim::Deney.new(ayarlar: ayarlar, kosu: 5, siparis_sayisi: 5)
                  .kos(-> { ayarlar.en_yakin }, ilerleme: ->(s, t, _ad) { cagri << [s, t] })

    assert_equal [[1, 5], [2, 5], [3, 5], [4, 5], [5, 5]], cagri
  end

  private

  def bedel(deney)
    once = Dagitim::Olcum.birlestir(deney.kos(-> { ayarlar.en_yakin }))
    adil = Dagitim::Olcum.birlestir(deney.kos(-> { ayarlar.en_adil }))
    Dagitim::Deney.degisim(once.ortalama_teslimat, adil.ortalama_teslimat)
  end
end
