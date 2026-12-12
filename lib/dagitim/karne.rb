# frozen_string_literal: true

module Dagitim
  # Ekrana basılan her şey. Tarif 1 (format + <<~), Tarif 3 (sum, tally, minmax_by).
  class Karne
    GENISLIK = 78
    # Bu oranın üstünde devir varsa ölçüm sütunları kıyaslanabilir değildir.
    DEVIR_UYARI_ESIGI = 10.0

    def initialize(cikti: $stdout, girdi_yardimcisi: nil)
      @cikti = cikti
      @g = girdi_yardimcisi || Girdi.new(cikti: cikti)
    end

    def cizgi = @cikti.puts(@g.mavi("=" * GENISLIK))

    # README'nin ilk ekranıyla aynı vaka kartı.
    def vaka_karti(ayarlar)
      cizgi
      @cikti.puts @g.kalin("  VAKA 28 — Yemek siparişi klonu: kurye atama")
      cizgi
      # <<~ ortak girintinin tamamını siler; kutuyla hizalamak için 2 boşluk eklenir.
      @cikti.puts(<<~KART.gsub(/^/, "  "))
        Kim acı çekiyor?  Müşteri (geç gelen yemek) ve kurye (adaletsiz iş yükü)
        #{@g.yesil("↑ İyileşen")}        Teslimat hızı — ortalama teslimat süresi (dk)
        #{@g.kirmizi("↓ Bozulan")}         Kuryeler arası iş yükü adaleti — Gini katsayısı (0..1)
        TRIZ              ##{ayarlar.triz.fetch(:ilkeler).map { "#{it[:numara]} #{it[:ad]}" }.join(" + #")}
        Jev karar noktası "Bu sipariş hangi kuryeye verilmeli?"
                          → [#{ayarlar.kuryeler.map(&:ad).join(", ")}, Hiçbiri]
        Şehir             #{ayarlar.sehir.genislik}x#{ayarlar.sehir.yukseklik} ızgara, merkezde trafik #{ayarlar.sehir.birim_dakika(:merkez)} dk/birim, çeperde #{ayarlar.sehir.birim_dakika(:cevre)} dk/birim
      KART
      cizgi
    end

    # Önce/sonra ölçüm tablosu.
    def olcum_tablosu(karsilastirma, deney)
      @cikti.puts
      @cikti.puts @g.kalin("  ÖLÇÜM — #{deney.rejim} · #{deney.kosu_sayisi} koşu x #{deney.siparis_sayisi} sipariş (tohum #{deney.tohumlar.first}..#{deney.tohumlar.last})")
      @cikti.puts "  " + ("-" * (GENISLIK - 2))
      @cikti.puts format("  %-30s %9s %8s %8s %8s %7s", "Politika", "Teslimat", "merkez", "çeper", "Gini", "Adet")
      @cikti.puts format("  %-30s %9s %8s %8s %8s %7s", "", "(dk) ↓", "(dk) ↓", "(dk) ↓", "↓", "farkı ↓")
      @cikti.puts "  " + ("-" * (GENISLIK - 2))

      karsilastirma.each_value do |kayit|
        o = kayit.fetch(:ortalama)
        @cikti.puts format("  %-30s %9.2f %8.2f %8.2f %8.3f %7.1f",
                           kisalt(kayit.fetch(:ad), 30), o.ortalama_teslimat,
                           o.merkez_teslimat, o.cevre_teslimat, o.gini, o.adet_farki)
      end
      @cikti.puts "  " + ("-" * (GENISLIK - 2))
      degisim_satirlari(karsilastirma)
      devir_satiri(karsilastirma)
      karar_suresi_satiri(karsilastirma)
    end

    def degisim_satirlari(karsilastirma)
      once = karsilastirma[:en_yakin]&.fetch(:ortalama)
      return if once.nil?

      karsilastirma.except(:en_yakin).each do |ad, kayit|
        sonra = kayit.fetch(:ortalama)
        hiz = Deney.degisim(once.ortalama_teslimat, sonra.ortalama_teslimat)
        adalet = Deney.degisim(once.gini, sonra.gini)
        @cikti.puts format("  %-30s %s  %s  %s", "#{ad} / en_yakin",
                           imzali("teslimat", hiz), imzali("çeper", Deney.degisim(once.cevre_teslimat, sonra.cevre_teslimat)),
                           imzali("Gini", adalet))
      end
    end

    # Her iki ölçüde de AZALMA iyidir: işaret ona göre renklenir.
    def imzali(etiket, yuzde)
      metin = format("%s %+.1f%%", etiket, yuzde)
      yuzde <= 0 ? @g.yesil(metin) : @g.kirmizi(metin)
    end

    def devir_satiri(karsilastirma)
      devirli = karsilastirma.select { |_, k| k.fetch(:ortalama).devredilen.positive? }
      return if devirli.empty?

      devirli.each do |ad, kayit|
        o = kayit.fetch(:ortalama)
        @cikti.puts @g.sari(format("  %-30s %s", "#{ad}: insana devredilen",
                                   "#{o.devredilen} sipariş (%#{o.devredilme_orani}) — model 'Hiçbiri' dedi, cevap uydurulmadı"))
        next unless o.devredilme_orani > DEVIR_UYARI_ESIGI

        # Devredilen sipariş teslim edilmediği için hız/adalet sütunları yalnızca
        # ATANAN siparişleri ölçer. Yüksek devirde bu sayılar iyileşme sanılmamalı.
        @cikti.puts @g.kirmizi(format("  %-30s %s", "",
                                      "! Bu satırın hız ve Gini sütunları yalnızca atanan %" \
                                      "#{(100 - o.devredilme_orani).round(1)} sipariş üzerinden; " \
                                      "diğer satırlarla kıyaslanamaz."))
      end
    end

    def karar_suresi_satiri(karsilastirma)
      karsilastirma.each do |ad, kayit|
        sureler = kayit.fetch(:ortalama).karar_sureleri_ms
        next if sureler.empty?

        @cikti.puts format("  %-30s ortalama %d ms, medyan %d ms, en yavaş %d ms (%d karar)",
                           "#{ad}: canlı karar süresi", Olcum.ortalama(sureler), Olcum.medyan(sureler),
                           sureler.max, sureler.size)
      end
    end

    # Kurye bazlı yük dökümü: adaletsizliği gözle görmek için.
    def yuk_dokumu(sonuc, adlar)
      @cikti.puts
      @cikti.puts @g.kalin("  KURYE YÜKÜ — #{sonuc.politika} (tohum #{sonuc.tohum})")
      en_cok, en_az = sonuc.kurye_yukleri.minmax_by(&:last).reverse
      sonuc.kurye_yukleri.sort_by { -it.last }.each do |kod, dakika|
        cubuk = "█" * [(dakika / 8).round, 1].max
        isaret = case kod
                 when en_cok.first then @g.kirmizi(" ← en yüklü")
                 when en_az.first then @g.yesil(" ← en boş")
                 else ""
                 end
        @cikti.puts format("    %-10s %6.1f dk  %s%s", adlar.fetch(kod, kod), dakika, cubuk, isaret)
      end
      @cikti.puts format("    %-10s %6.3f", "Gini", sonuc.gini)
    end

    def kisalt(metin, sinir)
      metin.length <= sinir ? metin : "#{metin[0, sinir - 1]}…"
    end
  end
end
