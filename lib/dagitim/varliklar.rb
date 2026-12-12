# frozen_string_literal: true

module Dagitim
  # Kurye durumu. Data değiştirilemezdir; her atama YENİ bir kurye üretir
  # (#with), böylece simülasyon adımları geri izlenebilir kalır.
  Kurye = Data.define(:kod, :ad, :konum, :musait_dakika, :tamamlanan, :calisma_dakika) do
    def initialize(kod:, ad:, konum:, musait_dakika: 0.0, tamamlanan: 0, calisma_dakika: 0.0)
      super(kod: kod.to_sym, ad:, konum:, musait_dakika:, tamamlanan:, calisma_dakika:)
    end

    def to_s = ad

    # Bir teslimat tamamlandıktan sonraki hâli.
    def teslim_etti(yeni_konum:, teslim_zamani:, mesgul_dakika:)
      with(
        konum: yeni_konum,
        musait_dakika: teslim_zamani,
        tamamlanan: tamamlanan + 1,
        calisma_dakika: (calisma_dakika + mesgul_dakika).round(2)
      )
    end
  end

  Siparis = Data.define(:no, :dakika, :restoran, :musteri, :hazirlik_dakika) do
    def to_s = "##{no}"
  end

  # Bir siparişin bir kuryeye verilmesi hâlinde ortaya çıkacak sonuç.
  # Politikalar bu tahminler üzerinden seçim yapar; seçilen gerçekleşir.
  Tahmin = Data.define(:kurye, :varis_dakika, :alim_dakika, :teslim_dakika,
                       :teslimat_suresi, :mesgul_dakika, :sapma_dakika) do
    def to_s = format("%s: %.1f dk", kurye.ad, teslimat_suresi)
  end

  # Gerçekleşmiş atama (karne ve ölçüm için).
  Atama = Data.define(:siparis, :kurye_kod, :teslimat_suresi, :mesgul_dakika,
                      :bolge, :karar_ms, :dagilim, :devredildi) do
    def devredildi? = devredildi
  end
end
