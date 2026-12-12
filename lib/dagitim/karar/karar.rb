# frozen_string_literal: true

module Dagitim
  class KararHatasi < StandardError; end
  class AgHatasi < KararHatasi; end
  class AnahtarYok < KararHatasi; end

  # Ücretsiz katmanın dakika başına sınırı. Sunucu "kaç saniye sonra" bilgisini
  # verir; istemci bekleyip yeniden dener.
  class HizSiniri < KararHatasi
    attr_reader :saniye

    def initialize(mesaj, saniye: nil)
      super(mesaj)
      @saniye = saniye
    end
  end

  # Karar modelinin tek bir soruya verdiği tipli yanıt.
  #
  # Sınır disiplini: sağlayıcıdan gelen JSON String anahtarlıdır ve yalnızca
  # istemcinin içinde dolaşır. İstemci onu NORMAL ŞEMAYA çevirir, Karar.ayristir
  # o şemayı pattern matching ile doğrular. Bu noktadan sonra her şey Symbol.
  Karar = Data.define(:kazanan, :dagilim, :guven, :model, :reddedildi) do
    def initialize(kazanan:, dagilim:, guven: nil, model: nil, reddedildi: false)
      super(kazanan: kazanan&.to_sym, dagilim: dagilim.transform_keys(&:to_sym),
            guven:, model:, reddedildi:)
    end

    def reddedildi? = reddedildi
    def hicbiri? = kazanan == :hicbiri
    def cevapli? = !reddedildi && !kazanan.nil?

    # Bilinmeyen seçenek sessizce nil değil, 0.0 döner.
    def olasilik(kod) = dagilim.fetch(kod.to_sym, 0.0)

    def en_yuksek = dagilim.values.max || 0.0

    # Tarif 4 — sort_by + with_index(1): "kaçıncı tercihti?"
    def siralama
      dagilim.sort_by { -it.last }.map(&:first).each.with_index(1).to_h
    end

    def kacinci(kod) = siralama.fetch(kod.to_sym, nil)

    def ikinci_aday = dagilim.sort_by { -it.last }[1]

    # Tarif 1 — format: "%70 Kurye A | %20 Kurye B"
    def ozet(adlar = {})
      dagilim.sort_by { -it.last }
             .map { |kod, olasilik| format("%%%d %s", (olasilik * 100).round, adlar.fetch(kod, kod)) }
             .join(" | ")
    end
  end

  module KararCozumleyici
    module_function

    # Tarif 5 — Pattern matching: yanıtın ŞEKLİNE göre karar.
    # Beklenmeyen şekil sessizce geçmez, NoMatchingPatternError verir (fail-closed).
    def ayristir(normal, model: nil)
      case normal
      in { tip: :ret }
        Karar.new(kazanan: nil, dagilim: {}, model:, reddedildi: true)
      in { tip: :secim, kazanan: String | Symbol => kazanan,
           olasiliklar: Hash => olasiliklar, **rest }
        Karar.new(kazanan:, dagilim: olasiliklar.transform_values(&:to_f),
                  guven: rest[:guven]&.to_f, model:)
      in { hata: { mesaj: String => mesaj } }
        raise KararHatasi, mesaj
      end
    end
  end
end
