# frozen_string_literal: true

module Dagitim
  # Tarif 15 — Ördek tipleme: gerçek istemcilerle AYNI mesajlara cevap verir.
  # Testlerde ve --sahte modunda kullanılır; ağa çıkmaz.
  #
  # GERÇEK KARAR MODELİ DEĞİLDİR ve öyle etiketlenir. Kalibreli olasılık
  # üretmez; TRIZ kuralının skorlarını yumuşak bir dağılıma çevirir. Bu yüzden
  # ölçüm tablosunda ayrı satırda gösterilir, Jev sonucu yerine geçmez.
  class SahteModel
    # Hazır yanıt listesi verilirse sırayla onları döndürür (test için).
    def initialize(yanitlar: nil, sicaklik: 0.25)
      @yanitlar = yanitlar && Array(yanitlar)
      @sicaklik = sicaklik
    end

    def ad = "SAHTE model (gerçek karar modeli değil)"
    def cevrimdisi? = true
    def model = "sahte"

    def sec(soru:, durum:, secenekler:)
      return KararCozumleyici.ayristir(@yanitlar.shift, model: model) if @yanitlar&.any?

      dagilim = dagilim_uret(durum, secenekler)
      KararCozumleyici.ayristir(
        { tip: :secim, kazanan: dagilim.max_by(&:last).first,
          olasiliklar: dagilim, guven: dagilim.values.max },
        model: model
      )
    end

    def sec_ve_aciliyet(soru:, durum:, secenekler:, aciliyet_sorusu:, seviyeler:)
      karar = sec(soru:, durum:, secenekler:)
      [karar, ((karar.en_yuksek * (seviyeler.size - 1)).round)]
    end

    private

    # Determinist: aynı durum aynı dağılımı verir. rand KULLANMAZ.
    def dagilim_uret(durum, secenekler)
      adaylar = durum.is_a?(Hash) ? Array(durum[:adaylar]) : []
      return esit_dagilim(secenekler) if adaylar.empty?

      # Aday sırası TRIZ skoruna göre gelir: ilk sıra en iyi adaydır.
      puanlar = adaylar.each_with_index.to_h do |aday, sira|
        [kod_bul(aday, secenekler), Math.exp(-sira * @sicaklik)]
      end
      puanlar[:hicbiri] = Math.exp(-adaylar.size * @sicaklik) * 0.5
      toplam = puanlar.values.sum
      puanlar.transform_values { ((it / toplam)).round(4) }
    end

    def kod_bul(aday, secenekler)
      ad = aday[:kurye].to_s
      secenekler.keys.detect { |kod| ad.downcase.end_with?(kod.to_s.downcase) } ||
        secenekler.keys.first
    end

    def esit_dagilim(secenekler)
      pay = (1.0 / secenekler.size).round(4)
      secenekler.keys.to_h { [it, pay] }
    end
  end
end
