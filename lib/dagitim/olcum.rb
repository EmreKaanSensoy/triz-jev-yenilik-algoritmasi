# frozen_string_literal: true

module Dagitim
  # Çelişkinin iki tarafının ÖLÇÜSÜ.
  #
  #   ↑ İyileşen : teslimat hızı      -> ortalama teslimat süresi (dk), küçük iyi
  #   ↓ Bozulan  : iş yükü adaleti    -> Gini katsayısı (0..1), küçük iyi
  #
  # Çelişki kullanıcıya sorulmaz; her koşuda bu iki sayı hesaplanır.
  Sonuc = Data.define(:politika, :tohum, :siparis_sayisi, :ortalama_teslimat,
                      :p90_teslimat, :merkez_teslimat, :cevre_teslimat,
                      :gini, :adet_farki, :dakika_farki,
                      :devredilen, :kurye_yukleri, :karar_sureleri_ms) do
    def devredilme_orani
      return 0.0 if siparis_sayisi.zero?

      (devredilen * 100.0 / siparis_sayisi).round(1)
    end

    def ortalama_karar_ms
      return nil if karar_sureleri_ms.empty?

      (karar_sureleri_ms.sum / karar_sureleri_ms.size.to_f).round
    end

    def atanan_sayisi = siparis_sayisi - devredilen
  end

  module Olcum
    module_function

    # Gini katsayısı: 0 = tam eşit dağılım, 1'e yaklaştıkça adaletsiz.
    # G = Σi Σj |xi - xj| / (2 n² μ)
    def gini(degerler)
      return 0.0 if degerler.size < 2

      ortalama = degerler.sum / degerler.size.to_f
      return 0.0 if ortalama.zero?

      toplam_fark = degerler.sum { |bir| degerler.sum { |iki| (bir - iki).abs } }
      (toplam_fark / (2.0 * degerler.size**2 * ortalama)).round(4)
    end

    def ortalama(degerler)
      return 0.0 if degerler.empty?

      (degerler.sum / degerler.size.to_f).round(2)
    end

    def yuzdelik(degerler, oran)
      return 0.0 if degerler.empty?

      sirali = degerler.sort
      indeks = ((sirali.size - 1) * oran).round
      sirali.fetch(indeks).round(2)
    end

    def medyan(degerler)
      return 0.0 if degerler.empty?

      sirali = degerler.sort
      orta = sirali.size / 2
      return sirali.fetch(orta).round(2) if sirali.size.odd?

      ((sirali.fetch(orta - 1) + sirali.fetch(orta)) / 2.0).round(2)
    end

    # Bir koşunun atamalarından ve kurye son hâllerinden Sonuc üretir.
    def sonuc(politika:, tohum:, siparisler:, atamalar:, kuryeler:)
      basarili = atamalar.reject(&:devredildi?)
      teslimatlar = basarili.map(&:teslimat_suresi)
      bolgeye_gore = basarili.group_by(&:bolge)
      yukler = kuryeler.to_h { |kurye| [kurye.kod, kurye.calisma_dakika] }
      adetler = kuryeler.map(&:tamamlanan)
      dakikalar = kuryeler.map(&:calisma_dakika)

      Sonuc.new(
        politika: politika,
        tohum: tohum,
        siparis_sayisi: siparisler.size,
        ortalama_teslimat: ortalama(teslimatlar),
        p90_teslimat: yuzdelik(teslimatlar, 0.9),
        merkez_teslimat: ortalama(bolgeye_gore.fetch(:merkez, []).map(&:teslimat_suresi)),
        cevre_teslimat: ortalama(bolgeye_gore.fetch(:cevre, []).map(&:teslimat_suresi)),
        gini: gini(dakikalar),
        adet_farki: adetler.empty? ? 0 : adetler.max - adetler.min,
        dakika_farki: dakikalar.empty? ? 0.0 : (dakikalar.max - dakikalar.min).round(2),
        devredilen: atamalar.count(&:devredildi?),
        kurye_yukleri: yukler,
        karar_sureleri_ms: atamalar.filter_map(&:karar_ms)
      )
    end

    # Birden çok koşunun ortalaması: tek koşu gürültüdür.
    def birlestir(sonuclar)
      raise ArgumentError, "En az bir koşu gerekir" if sonuclar.empty?

      Sonuc.new(
        politika: sonuclar.first.politika,
        tohum: :ortalama,
        siparis_sayisi: sonuclar.sum(&:siparis_sayisi) / sonuclar.size,
        ortalama_teslimat: ortalama(sonuclar.map(&:ortalama_teslimat)),
        p90_teslimat: ortalama(sonuclar.map(&:p90_teslimat)),
        merkez_teslimat: ortalama(sonuclar.map(&:merkez_teslimat)),
        cevre_teslimat: ortalama(sonuclar.map(&:cevre_teslimat)),
        gini: ortalama(sonuclar.map(&:gini)).round(4),
        adet_farki: ortalama(sonuclar.map(&:adet_farki)),
        dakika_farki: ortalama(sonuclar.map(&:dakika_farki)),
        devredilen: ortalama(sonuclar.map(&:devredilen)),
        kurye_yukleri: {},
        karar_sureleri_ms: sonuclar.flat_map(&:karar_sureleri_ms)
      )
    end
  end
end
