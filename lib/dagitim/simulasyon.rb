# frozen_string_literal: true

module Dagitim
  # Sipariş üreteci. Tohumla çalışır: aynı tohum aynı sipariş akışını verir,
  # böylece "önce" ve "sonra" politikaları AYNI şehir gününde karşılaştırılır.
  #
  # Buradaki rastgelelik senaryo üretimi içindir; KARAR olasılıkları için
  # rastgelelik kullanılmaz, onlar karar modelinden gelir.
  module SiparisUreteci
    module_function

    # yogun_saat verilirse siparişlerin bir kısmı kısa bir pencerede ve
    # merkezden toplanır (öğle/akşam patlaması).
    def uret(sehir:, adet:, tohum:, pencere_dakika: nil, yogun_saat: nil)
      rastgele = Random.new(tohum)
      pencere = pencere_dakika || sehir.pencere_dakika

      (1..adet).map do |no|
        yogunlukta = yogun_saat && rastgele.rand < yogun_saat.fetch(:pay)
        merkezden = if yogunlukta
                      true
                    elsif yogun_saat
                      rastgele.rand < yogun_saat.fetch(:yogunluk_disi_merkez_orani)
                    else
                      rastgele.rand < sehir.merkez_siparis_orani
                    end
        Siparis.new(
          no: no,
          dakika: (yogunlukta ? yogun_saat.fetch(:baslangic_dakika) + rastgele.rand * yogun_saat.fetch(:pencere_dakika) : rastgele.rand * pencere).round(2),
          restoran: sehir.rastgele_nokta(rastgele, merkez: merkezden),
          musteri: sehir.rastgele_nokta(rastgele),
          hazirlik_dakika: rastgele.rand(sehir.hazirlik_dakika).to_f
        )
      end.sort_by(&:dakika).each_with_index.map { |siparis, i| siparis.with(no: i + 1) }
    end
  end

  # Şehir günü simülasyonu. Politika ördek tiplemesiyle verilir: #ad ve
  # #sec(siparis:, tahminler:, bolge:, gini:) yanıtlayan her nesne çalışır.
  class Simulasyon
    def initialize(sehir:, kuryeler:)
      @sehir = sehir
      @baslangic_kuryeler = kuryeler
    end

    def kos(politika:, siparisler:)
      kuryeler = @baslangic_kuryeler
      atamalar = []

      siparisler.each do |siparis|
        tahminler = tahminler_icin(siparis, kuryeler)
        bolge = @sehir.bolge(siparis.restoran)
        gini = Olcum.gini(kuryeler.map(&:calisma_dakika))

        secim = politika.sec(siparis: siparis, tahminler: tahminler, bolge: bolge, gini: gini)

        if secim.kod == :hicbiri
          atamalar << devredilen_atama(siparis, bolge, secim)
          next
        end

        tahmin = tahminler.detect { it.kurye.kod == secim.kod }
        raise VeriHatasi, "Politika bilinmeyen kurye seçti: #{secim.kod.inspect}" if tahmin.nil?

        kuryeler = kuryeler.map do |kurye|
          next kurye unless kurye.kod == secim.kod

          kurye.teslim_etti(
            yeni_konum: siparis.musteri,
            teslim_zamani: tahmin.teslim_dakika,
            mesgul_dakika: tahmin.mesgul_dakika
          )
        end

        atamalar << Atama.new(
          siparis: siparis, kurye_kod: secim.kod,
          teslimat_suresi: tahmin.teslimat_suresi, mesgul_dakika: tahmin.mesgul_dakika,
          bolge: bolge, karar_ms: secim.karar_ms, dagilim: secim.dagilim, devredildi: false
        )
      end

      [atamalar, kuryeler]
    end

    # Her kurye için "bu siparişi alsaydı ne olurdu" tahmini.
    def tahminler_icin(siparis, kuryeler)
      ortalama_yuk = Olcum.ortalama(kuryeler.map(&:calisma_dakika))

      kuryeler.map do |kurye|
        basla = [kurye.musait_dakika, siparis.dakika].max
        varis = basla + @sehir.sure(kurye.konum, siparis.restoran)
        alim = [varis, siparis.dakika + siparis.hazirlik_dakika].max
        teslim = alim + @sehir.sure(siparis.restoran, siparis.musteri)

        Tahmin.new(
          kurye: kurye,
          varis_dakika: varis.round(2),
          alim_dakika: alim.round(2),
          teslim_dakika: teslim.round(2),
          teslimat_suresi: (teslim - siparis.dakika).round(2),
          mesgul_dakika: (teslim - basla).round(2),
          sapma_dakika: (kurye.calisma_dakika - ortalama_yuk).round(2)
        )
      end
    end

    private

    def devredilen_atama(siparis, bolge, secim)
      Atama.new(
        siparis: siparis, kurye_kod: :hicbiri, teslimat_suresi: 0.0,
        mesgul_dakika: 0.0, bolge: bolge, karar_ms: secim.karar_ms,
        dagilim: secim.dagilim, devredildi: true
      )
    end
  end
end
