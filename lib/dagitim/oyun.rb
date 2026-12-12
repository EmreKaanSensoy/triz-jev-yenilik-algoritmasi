# frozen_string_literal: true

module Dagitim
  # Oyunlaştırma: SEN dispatcher'sın.
  #
  # Her siparişte kuryeyi sen seçersin; karar modeli AYNI ANDA (Tarif 8, Thread)
  # kendi seçimini yapar. Sen seçimini yaparken model zaten düşünmüştür.
  # Karne: modelin dağılımı, senin seçimin, ceza puanı ve o turun sonunda
  # senin kararlarının ölçülen hıza ve adalete etkisi.
  class Oyun
    Tur = Data.define(:siparis, :senin_kod, :model_karar, :karar_ms, :tahminler, :bolge)

    def initialize(ayarlar:, istemci:, girdi:, karne:, siparis_sayisi: 8, tohum: 20261214)
      @ayarlar = ayarlar
      @istemci = istemci
      @g = girdi
      @karne = karne
      @siparis_sayisi = siparis_sayisi
      @tohum = tohum
    end

    def oyna
      siparisler = SiparisUreteci.uret(sehir: @ayarlar.sehir, adet: @siparis_sayisi, tohum: @tohum)
      simulasyon = Simulasyon.new(sehir: @ayarlar.sehir, kuryeler: @ayarlar.kuryeler)
      triz = @ayarlar.triz_kural
      jev = @ayarlar.jev(istemci: @istemci)

      kuryeler = @ayarlar.kuryeler
      turlar = []
      atamalar = []

      siparisler.each do |siparis|
        tahminler = simulasyon.tahminler_icin(siparis, kuryeler)
        bolge = @ayarlar.sehir.bolge(siparis.restoran)
        gini = Olcum.gini(kuryeler.map(&:calisma_dakika))

        # Tarif 8: model çağrısı SEN düşünürken arka planda koşar.
        is_parcacigi = Thread.new { jev.sec(siparis:, tahminler:, bolge:, gini:) }
        is_parcacigi.report_on_exception = false

        senin_kod = sor(siparis, tahminler, bolge, gini)
        return turlar if senin_kod.nil? # EOF

        secim = bekle(is_parcacigi)
        turlar << Tur.new(siparis:, senin_kod:, model_karar: secim&.dagilim || {},
                          karar_ms: secim&.karar_ms, tahminler:, bolge:)

        tahmin = tahminler.detect { it.kurye.kod == senin_kod }
        kuryeler = uygula(kuryeler, tahmin, siparis)
        atamalar << Atama.new(siparis:, kurye_kod: senin_kod, teslimat_suresi: tahmin.teslimat_suresi,
                              mesgul_dakika: tahmin.mesgul_dakika, bolge:, karar_ms: secim&.karar_ms,
                              dagilim: secim&.dagilim || {}, devredildi: false)
        triz.geri_besle(gini)
      end

      bastir(turlar, siparisler, atamalar, kuryeler)
      turlar
    end

    private

    def sor(siparis, tahminler, bolge, gini)
      @g.baslik("Sipariş ##{siparis.no} — #{bolge == :merkez ? "merkez" : "çeper"} · dakika #{siparis.dakika.round}")
      @g.yaz "  Restoran #{siparis.restoran} → Müşteri #{siparis.musteri} · hazırlık #{siparis.hazirlik_dakika.round} dk"
      @g.yaz "  Şu anki adaletsizlik (Gini): #{format("%.3f", gini)}"

      adaylar = tahminler.sort_by(&:teslimat_suresi).map do |tahmin|
        [tahmin.kurye.kod,
         format("%-10s teslimat ~%5.1f dk · iş yükü sapması %+6.1f dk · %d sipariş",
                tahmin.kurye.ad, tahmin.teslimat_suresi, tahmin.sapma_dakika, tahmin.kurye.tamamlanan)]
      end

      @g.sec(adaylar, soru: "Bu siparişi hangi kuryeye veriyorsun?",
                      not_metni: "Karar modeli aynı anda kendi seçimini yapıyor; cevabını şimdi görmüyorsun.")
    end

    def bekle(is_parcacigi)
      is_parcacigi.value
    rescue KararHatasi => e
      @g.yaz @g.sari("  (Karar modeli yanıt veremedi: #{e.message})")
      nil
    end

    def uygula(kuryeler, tahmin, siparis)
      kuryeler.map do |kurye|
        next kurye unless kurye.kod == tahmin.kurye.kod

        kurye.teslim_etti(yeni_konum: siparis.musteri, teslim_zamani: tahmin.teslim_dakika,
                          mesgul_dakika: tahmin.mesgul_dakika)
      end
    end

    # Tarif 2 — case/when + Range: ceza kuralı tablo gibi okunur.
    def self.ceza(fark)
      case fark
      when 0          then 0
      when 0...0.10   then 1
      when 0.10...0.30 then 2
      when 0.30...0.60 then 3
      else                 5
      end
    end

    def bastir(turlar, siparisler, atamalar, kuryeler)
      adlar = @ayarlar.kurye_adlari
      @g.yaz
      @karne.cizgi
      @g.yaz @g.kalin("  DISPATCHER KARNESİ")
      @karne.cizgi

      satirlar = turlar.map { |tur| satir(tur, adlar) }
      satirlar.each { @g.yaz it }

      toplam = satirlar.size.zero? ? 0 : turlar.sum { ceza_of(it) }
      sureler = turlar.filter_map(&:karar_ms)
      sonuc = Olcum.sonuc(politika: "sen", tohum: @tohum, siparisler:, atamalar:, kuryeler:)

      @g.yaz "  " + ("-" * 76)
      @g.yaz format("  Senin dağıtımın: ortalama teslimat %.1f dk · Gini %.3f · adet farkı %d",
                    sonuc.ortalama_teslimat, sonuc.gini, sonuc.adet_farki)
      @g.yaz format("  Toplam ceza puanı: %d", toplam)
      @g.yaz format("  Modelin karar süresi: ortalama %d ms (%d karar)",
                    Olcum.ortalama(sureler), sureler.size) unless sureler.empty?
      @g.yaz "  Rozet: #{@g.mavi(rozet(toplam, sonuc))}"
      @karne.cizgi
    end

    def ceza_of(tur)
      return 0 if tur.model_karar.empty?

      en_yuksek = tur.model_karar.values.max
      self.class.ceza((en_yuksek - tur.model_karar.fetch(tur.senin_kod, 0.0)).round(2))
    end

    def satir(tur, adlar)
      return format("  Sipariş #%-2d  (model yanıt vermedi)", tur.siparis.no) if tur.model_karar.empty?

      karar = Karar.new(kazanan: tur.model_karar.max_by(&:last).first, dagilim: tur.model_karar)
      <<~SATIR.chomp
        #{format("  Sipariş #%-2d %s", tur.siparis.no, tur.karar_ms ? "(#{tur.karar_ms} ms)" : "")}
            Model : #{karar.ozet(adlar)}
            Sen   : #{format("%-10s modelin %s. tercihi → %d ceza", adlar.fetch(tur.senin_kod, tur.senin_kod), karar.kacinci(tur.senin_kod) || "-", ceza_of(tur))}
      SATIR
    end

    # Tarif 3 — rozet kuralı tek satır.
    def rozet(toplam, sonuc)
      return "Jev'in İkizi — model gibi dağıttın" if toplam.zero?
      return "Adil Dispatcher — Gini %.3f ile dengeli" % sonuc.gini if sonuc.gini < 0.10
      return "Kaşif — modelden ayrıldın ama dengeyi tutturdun" if toplam < 8

      "Asi Dispatcher — hızı seçtin, adaleti bozdun"
    end
  end
end
