# frozen_string_literal: true

module Dagitim
  Secim = Data.define(:kod, :karar_ms, :dagilim) do
    def initialize(kod:, karar_ms: nil, dagilim: {}) = super
    def devir? = kod == :hicbiri
  end

  module Politika
    # ÖNCE — "en yakın kurye kazanır".
    # Yalnızca teslimat hızını iyileştirir. Çelişkinin bozulan tarafını
    # (iş yükü adaleti) hiç görmez: merkeze yakın kurye sürekli seçilir.
    class EnYakin
      def ad = "ÖNCE — En yakın kurye (yalnızca hız)"
      def kisa_ad = "en_yakin"
      def ag_kullanir? = false

      def sec(siparis:, tahminler:, bolge:, gini:)
        Secim.new(kod: tahminler.min_by(&:teslimat_suresi).kurye.kod)
      end
    end

    # ÖNCE (ters uç) — "en boş kurye kazanır".
    # Adaleti doğrudan hedefler ama mesafeyi hiç görmez. Çelişkinin öbür ucu:
    # Gini düşer, teslimat süresi uzar. Naif "düzeltme" budur.
    class EnAdil
      def ad = "ÖNCE — En boş kurye (yalnızca adalet)"
      def kisa_ad = "en_adil"
      def ag_kullanir? = false

      def sec(siparis:, tahminler:, bolge:, gini:)
        Secim.new(kod: tahminler.min_by { [it.kurye.calisma_dakika, it.teslimat_suresi] }.kurye.kod)
      end
    end

    # SONRA — TRIZ uygulanmış kural.
    #
    #   #3 Yerel kalite : adalet ağırlığı bölgeye göre DEĞİŞİR. Merkezde
    #                     alternatif kurye bol, adalet pahalı değil; çeperde
    #                     alternatif yok, mesafe baskın.
    #   #23 Geri besleme: ölçülen Gini her periyotta kazancı ayarlar. Sabit
    #                     ağırlık değil, kapalı döngü denetleyici.
    #
    # skor = tahmini teslimat süresi + bölge_agirligi * kazanc * iş_yükü_sapması
    class TrizKural
      attr_reader :kazanc, :kazanc_gecmisi

      # bolge_ayrimi: false -> #3 kapalı (tek tip ağırlık, ablasyon)
      # geri_besleme_acik: false -> #23 kapalı (sabit kazanç, ablasyon)
      def initialize(adalet_agirligi:, geri_besleme:, bolge_ayrimi: true, geri_besleme_acik: true)
        @adalet_agirligi = adalet_agirligi
        @ayar = geri_besleme
        @bolge_ayrimi = bolge_ayrimi
        @geri_besleme_acik = geri_besleme_acik
        @kazanc = geri_besleme.fetch(:baslangic_kazanci)
        @kazanc_araligi = Range.new(*geri_besleme.fetch(:kazanc_araligi))
        @sayac = 0
        @kazanc_gecmisi = [@kazanc]
      end

      def ad
        return "SONRA — TRIZ #3 Yerel kalite + #23 Geri besleme" if @bolge_ayrimi && @geri_besleme_acik
        return "ABLASYON — tek tip ağırlık, geri besleme yok" if !@bolge_ayrimi && !@geri_besleme_acik
        return "ABLASYON — yalnızca #23 Geri besleme" if @geri_besleme_acik

        "ABLASYON — yalnızca #3 Yerel kalite"
      end

      def kisa_ad
        return "triz" if @bolge_ayrimi && @geri_besleme_acik
        return "tek_tip" if !@bolge_ayrimi && !@geri_besleme_acik

        @geri_besleme_acik ? "yalniz_23" : "yalniz_3"
      end
      def ag_kullanir? = false

      def sec(siparis:, tahminler:, bolge:, gini:)
        geri_besle(gini)
        Secim.new(kod: en_iyi(tahminler, bolge).kurye.kod)
      end

      # Skorlar: Jev politikası da aynı sıralamayı aday listesi için kullanır.
      def skorlar(tahminler, bolge)
        agirlik = bolge_agirligi(bolge)
        tahminler.to_h do |tahmin|
          [tahmin.kurye.kod, (tahmin.teslimat_suresi + (agirlik * @kazanc * tahmin.sapma_dakika)).round(2)]
        end
      end

      def en_iyi(tahminler, bolge)
        puanlar = skorlar(tahminler, bolge)
        tahminler.min_by { puanlar.fetch(it.kurye.kod) }
      end

      # TRIZ #3: ağırlık bölgeye göre değişir. Ablasyonda tek tip ortalama kullanılır.
      def bolge_agirligi(bolge)
        return @adalet_agirligi.fetch(bolge) if @bolge_ayrimi

        Olcum.ortalama(@adalet_agirligi.values)
      end

      # TRIZ #23: ölçüleni girdiye geri bağla.
      def geri_besle(gini)
        return @kazanc unless @geri_besleme_acik

        @sayac += 1
        return @kazanc unless (@sayac % @ayar.fetch(:periyot_siparis)).zero?

        carpan = gini > @ayar.fetch(:hedef_gini) ? @ayar.fetch(:artis_carpani) : @ayar.fetch(:azalis_carpani)
        @kazanc = (@kazanc * carpan).clamp(@kazanc_araligi.first, @kazanc_araligi.last).round(3)
        @kazanc_gecmisi << @kazanc
        @kazanc
      end
    end

    # JEV — karar modelini problemin KENDİ karar noktasına koyar.
    #
    # Seçenek kümesi: kurye A..E + "Hiçbiri". Model "Hiçbiri" derse program
    # cevap uydurmaz; sipariş insan operatöre devredilir.
    # Aday listesi ve durum metni TRIZ kuralının skorlarından üretilir, yani
    # modele bölge ve iş yükü sapması bilgisi verilir.
    class Jev
      # Güven eşiği (koşulda ayırma): modelin en güçlü adayı bu olasılığın
      # altındaysa karar otomatik uygulanmaz, insana devredilir.
      def initialize(istemci:, kararlar:, triz:, guven_esigi: 0.0, aday_sayisi: 5)
        @istemci = istemci
        @kararlar = kararlar
        @triz = triz
        @guven_esigi = guven_esigi
        @aday_sayisi = aday_sayisi
      end

      def ad = "JEV — karar modeli kurye seçiyor (#{@istemci.ad})"
      def kisa_ad = "jev"
      def ag_kullanir? = !@istemci.cevrimdisi?

      def sec(siparis:, tahminler:, bolge:, gini:)
        @triz.geri_besle(gini)
        adaylar = aday_listesi(tahminler, bolge)
        karar, dis_ms = Olc.olc { @istemci.sec(soru: soru, durum: durum(siparis, adaylar, bolge, gini), secenekler: secenekler(adaylar, bolge)) }
        # İstemci kendi HTTP süresini bildirirse onu kullan: dış ölçüm hız sınırı
        # beklemesini de kapsar ve karar süresini olduğundan yavaş gösterir.
        ms = karar.gecikme_ms || dis_ms

        kod = karar.kazanan
        return Secim.new(kod: :hicbiri, karar_ms: ms, dagilim: karar.dagilim) if kod == :hicbiri
        return Secim.new(kod: :hicbiri, karar_ms: ms, dagilim: karar.dagilim) if karar.en_yuksek < @guven_esigi

        Secim.new(kod: kod, karar_ms: ms, dagilim: karar.dagilim)
      end

      private

      def soru = @kararlar.dig(:atama, :soru)

      def aday_listesi(tahminler, bolge)
        puanlar = @triz.skorlar(tahminler, bolge)
        tahminler.sort_by { puanlar.fetch(it.kurye.kod) }.first(@aday_sayisi)
      end

      def secenekler(adaylar, bolge)
        kalip = @kararlar.dig(:atama, :secenek_kalibi)
        hicbiri = @kararlar.dig(:atama, :hicbiri)

        secenekler = adaylar.to_h do |tahmin|
          [tahmin.kurye.kod, kalip
            .sub("{ad}", tahmin.kurye.ad)
            .sub("{eta}", format("%.0f", tahmin.teslimat_suresi))
            .sub("{sapma}", format("%+.0f", tahmin.sapma_dakika))
            .sub("{bolge}", bolge == :merkez ? "merkez" : "çeper")]
        end

        secenekler.merge(hicbiri.fetch(:kod).to_sym => hicbiri.fetch(:aciklama))
      end

      def durum(siparis, adaylar, bolge, gini)
        {
          siparis_no: siparis.no,
          bolge: bolge == :merkez ? "merkez (yoğun trafik, kurye bol)" : "çeper (trafik akıcı, kurye seyrek)",
          mevcut_adaletsizlik_gini: gini.round(3),
          adaylar: adaylar.map do |tahmin|
            {
              kurye: tahmin.kurye.ad,
              tahmini_teslimat_dk: tahmin.teslimat_suresi.round(1),
              is_yuku_sapmasi_dk: tahmin.sapma_dakika.round(1),
              tamamladigi_siparis: tahmin.kurye.tamamlanan
            }
          end
        }
      end
    end
  end
end
