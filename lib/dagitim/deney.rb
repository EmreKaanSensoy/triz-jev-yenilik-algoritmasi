# frozen_string_literal: true

module Dagitim
  # Önce/sonra ölçümü. Tek koşu gürültüdür: her politika en az 5 kez,
  # AYNI tohum kümesiyle koşulur. Böylece fark politikadandır, şanstan değil.
  class Deney
    attr_reader :tohumlar

    def initialize(ayarlar:, siparis_sayisi: nil, kosu: nil, yogun: false, baslangic_tohum: 20261214)
      @ayarlar = ayarlar
      @yogun = yogun
      @siparis_sayisi = siparis_sayisi || ayarlar.olcum.fetch(:varsayilan_siparis)
      kosu_sayisi = kosu || ayarlar.olcum.fetch(:varsayilan_kosu)
      @tohumlar = (0...kosu_sayisi).map { baslangic_tohum + it }
    end

    def kosu_sayisi = @tohumlar.size
    def siparis_sayisi = @siparis_sayisi
    def yogun? = @yogun
    def rejim = @yogun ? "yoğun saat" : "düz gün"

    # Bir politika üretecini tüm tohumlarda koşar, Sonuc listesi döndürür.
    # Üreteç her koşuda YENİ politika nesnesi verir (geri besleme durumu sıfırlanır).
    def kos(politika_ureteci, ilerleme: nil)
      @tohumlar.map.with_index(1) do |tohum, sira|
        politika = politika_ureteci.call
        siparisler = SiparisUreteci.uret(sehir: @ayarlar.sehir, adet: @siparis_sayisi, tohum: tohum,
                                         yogun_saat: @yogun ? @ayarlar.yogun_saat : nil)
        ilerleme&.call(sira, kosu_sayisi, politika.ad)

        atamalar, kuryeler = Simulasyon.new(sehir: @ayarlar.sehir, kuryeler: @ayarlar.kuryeler)
                                       .kos(politika: politika, siparisler: siparisler)

        Olcum.sonuc(politika: politika.kisa_ad, tohum: tohum,
                    siparisler: siparisler, atamalar: atamalar, kuryeler: kuryeler)
      end
    end

    # Birden çok politikayı koşup ortalamalarını döndürür.
    # { kisa_ad => { ad:, kosular: [...], ortalama: Sonuc } }
    def karsilastir(politikalar, ilerleme: nil)
      politikalar.to_h do |ad, ureteci|
        kosular = kos(ureteci, ilerleme: ilerleme)
        [ad, { ad: ureteci.call.ad, kosular: kosular, ortalama: Olcum.birlestir(kosular) }]
      end
    end

    # Yüzdelik değişim: pozitif = artış. Her iki ölçüde de AZALMA iyidir.
    def self.degisim(onceki, sonraki)
      return 0.0 if onceki.nil? || onceki.zero?

      (((sonraki - onceki) / onceki.to_f) * 100).round(1)
    end
  end
end
