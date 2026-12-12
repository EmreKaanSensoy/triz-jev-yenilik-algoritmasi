# frozen_string_literal: true

module Dagitim
  # Komut satırı. Çıplak `ruby uygulama.rb` canlı demo menüsünü açar.
  class CLI
    KULLANIM = <<~METIN
      Vaka 28 — Yemek siparişi klonu: kurye atama

      Kullanım: ruby uygulama.rb [komut] [seçenekler]

      Komutlar:
        (boş)     Vaka kartı + menü (canlı demo)
        olcum     ÖNCE/SONRA ölçüm tablosu (ağsız, varsayılan 5 koşu)
        jev       Karar modeliyle canlı atama + ölçüm (ağ gerekir)
        oyun      Dispatcher karnesi: sen vs karar modeli (oyunlaştırma)
        hiz       Karar modeli ile generative LLM süre tablosu (en az 5 ölçüm)
        yuk       Tek koşunun kurye yükü dökümü

      Seçenekler:
        --kosu=N        Koşu sayısı (varsayılan: data/sehir.yml)
        --siparis=N     Koşu başına sipariş sayısı
        --yogun         Yoğun saat rejimi: siparişler kısa pencerede ve merkezde
        --sahte         Ağa çıkmadan SAHTE model (gerçek karar modeli DEĞİL)
        --saglayici=AD  gemini (ücretsiz) | jev (OpenRouter, kredi gerekir)
        --guven=0.45    Koşulda ayırma: bu güvenin altını insana devret
        --renksiz       ANSI renklerini kapat (NO_COLOR da çalışır)
        -h, --help      Bu yardım

      Ortam değişkenleri (anahtar koda ve git geçmişine GİRMEZ):
        GEMINI_API_KEY      ücretsiz — https://aistudio.google.com/apikey
        OPENROUTER_API_KEY  TypeSafe Jev (kredi gerekir)
    METIN

    def self.kos(argv, girdi: $stdin, cikti: $stdout) = new(argv, girdi:, cikti:).kos

    def initialize(argv, girdi: $stdin, cikti: $stdout)
      @argv = argv
      @komut = argv.find { !it.start_with?("-") } || "menu"
      @renk = argv.include?("--renksiz") ? false : nil
      @g = Girdi.new(girdi:, cikti:, renk: @renk)
      @karne = Karne.new(cikti:, girdi_yardimcisi: @g)
      @cikti = cikti
    end

    def kos
      return @cikti.puts(KULLANIM).then { 0 } if @argv.any? { %w[-h --help].include?(it) }

      @ayarlar = Ayarlar.yukle

      case @komut
      when "menu"  then menu
      when "olcum" then olcum
      when "jev"   then jev
      when "oyun"  then oyun
      when "hiz"   then hiz
      when "yuk"   then yuk
      else
        @cikti.puts "Bilinmeyen komut: #{@komut}"
        @cikti.puts KULLANIM
        1
      end
    rescue VeriHatasi, KararHatasi => e
      @cikti.puts
      @cikti.puts @g.kirmizi("HATA: #{e.message}")
      1
    rescue AnahtarYok => e
      @cikti.puts
      @cikti.puts e.message
      1
    rescue Interrupt
      @cikti.puts
      @cikti.puts "Çıkıldı (Ctrl+C)."
      130
    end

    private

    def sayi(bayrak)
      eslesme = @argv.detect { it.start_with?("#{bayrak}=") }
      eslesme && Integer(eslesme.split("=", 2).last, 10, exception: false)
    end

    def ondalik(bayrak, varsayilan)
      eslesme = @argv.detect { it.start_with?("#{bayrak}=") }
      return varsayilan if eslesme.nil?

      Float(eslesme.split("=", 2).last, exception: false) || varsayilan
    end

    def sahte? = @argv.include?("--sahte")

    def istemci
      return SahteModel.new if sahte?

      saglayici = @argv.detect { it.start_with?("--saglayici=") }&.split("=", 2)&.last
      case saglayici
      when "jev", "openrouter" then JevIstemcisi.new
      when "gemini", "google"  then GeminiIstemcisi.new
      else
        return GeminiIstemcisi.new if GeminiIstemcisi.anahtar_var?
        return JevIstemcisi.new if JevIstemcisi.anahtar_var?

        GeminiIstemcisi.new # anahtar yoksa AnahtarYok mesajını o üretir
      end
    end

    def deney_kur(varsayilan_siparis: nil, varsayilan_kosu: nil)
      Deney.new(ayarlar: @ayarlar,
                siparis_sayisi: sayi("--siparis") || varsayilan_siparis,
                kosu: sayi("--kosu") || varsayilan_kosu,
                yogun: @argv.include?("--yogun"))
    end

    def menu
      @karne.vaka_karti(@ayarlar)
      secenekler = [
        [:olcum, "ÖNCE/SONRA ölçüm tablosu (ağsız, hızlı)"],
        [:jev,   "Karar modeliyle canlı atama (ağ gerekir, ms görünür)"],
        [:oyun,  "Dispatcher karnesi: sen vs karar modeli"],
        [:hiz,   "Karar modeli / generative LLM süre tablosu"],
        [:yuk,   "Kurye yükü dökümü (adaletsizliği gör)"],
        [:cikis, "Çıkış"]
      ]

      loop do
        secim = @g.sec(secenekler, soru: "Ne görmek istersin?")
        return 0 if secim.nil? || secim == :cikis

        # Açık dağıtım: menüden gelen seçim doğrudan metot adına çevrilmez.
        # Jev menüden küçük boyla koşar; canlı demoda 100 çağrı beklemeye sokar.
        case secim
        when :olcum then olcum
        when :jev   then jev(varsayilan_siparis: @ayarlar.olcum.fetch(:menu_jev_siparis))
        when :oyun  then oyun(varsayilan_siparis: @ayarlar.olcum.fetch(:menu_oyun_siparis))
        when :hiz   then hiz
        when :yuk   then yuk
        end
        @g.yaz
      end
    end

    def olcum
      deney = deney_kur
      @cikti.puts
      @cikti.puts "  #{deney.kosu_sayisi} koşu x #{deney.siparis_sayisi} sipariş koşuluyor (ağsız)..."
      karsilastirma = deney.karsilastir(
        { en_yakin: -> { @ayarlar.en_yakin },
          en_adil: -> { @ayarlar.en_adil },
          tek_tip: -> { @ayarlar.triz_kural(bolge_ayrimi: false, geri_besleme_acik: false) },
          triz: -> { @ayarlar.triz_kural } }
      )
      @karne.olcum_tablosu(karsilastirma, deney)
      aciklama
      0
    end

    def jev(varsayilan_siparis: nil)
      deney = deney_kur(varsayilan_siparis: varsayilan_siparis || @ayarlar.olcum.fetch(:jev_siparis),
                        varsayilan_kosu: @ayarlar.olcum.fetch(:jev_kosu))
      model = istemci
      guven = ondalik("--guven", 0.0)

      @cikti.puts
      @cikti.puts "  Karar modeli: #{model.ad}"
      @cikti.puts @g.sari("  ! SAHTE model: gerçek karar modeli değildir.") if model.cevrimdisi?
      cagri = deney.kosu_sayisi * deney.siparis_sayisi
      @cikti.puts format("  %d koşu x %d sipariş = %d canlı karar (~%d sn)...",
                         deney.kosu_sayisi, deney.siparis_sayisi, cagri, (cagri * 0.55).ceil)

      ilerleme = ->(sira, toplam, _) { @cikti.print "\r  koşu #{sira}/#{toplam}..."; @cikti.flush }
      karsilastirma = deney.karsilastir(
        { en_yakin: -> { @ayarlar.en_yakin },
          triz: -> { @ayarlar.triz_kural },
          jev: -> { @ayarlar.jev(istemci: model, guven_esigi: guven) } },
        ilerleme: ilerleme
      )
      @cikti.print "\r" + (" " * 40) + "\r"
      @karne.olcum_tablosu(karsilastirma, deney)
      aciklama
      0
    end

    def oyun(varsayilan_siparis: nil)
      model = istemci
      @cikti.puts
      @cikti.puts "  Karar modeli: #{model.ad}"
      @cikti.puts @g.sari("  ! SAHTE model: gerçek karar modeli değildir.") if model.cevrimdisi?
      Oyun.new(ayarlar: @ayarlar, istemci: model, girdi: @g, karne: @karne,
               siparis_sayisi: sayi("--siparis") || varsayilan_siparis || 8).oyna
      0
    end

    def hiz
      model = istemci
      olcum_sayisi = sayi("--kosu") || 5
      LlmSuresi.new(istemci: model, ayarlar: @ayarlar, cikti: @cikti, girdi_yardimcisi: @g)
               .tablo(olcum_sayisi)
      0
    end

    def yuk
      tohum = sayi("--tohum") || 20261214
      adet = sayi("--siparis") || @ayarlar.olcum.fetch(:varsayilan_siparis)
      siparisler = SiparisUreteci.uret(sehir: @ayarlar.sehir, adet:, tohum:)

      { "ÖNCE (en yakın)" => @ayarlar.en_yakin, "SONRA (TRIZ)" => @ayarlar.triz_kural }.each do |ad, politika|
        atamalar, kuryeler = Simulasyon.new(sehir: @ayarlar.sehir, kuryeler: @ayarlar.kuryeler)
                                       .kos(politika:, siparisler:)
        sonuc = Olcum.sonuc(politika: ad, tohum:, siparisler:, atamalar:, kuryeler:)
        @karne.yuk_dokumu(sonuc, @ayarlar.kurye_adlari)
      end
      0
    end

    def aciklama
      @cikti.puts
      @ayarlar.triz.fetch(:ilkeler).each do |ilke|
        @cikti.puts @g.soluk("  TRIZ ##{ilke[:numara]} #{ilke[:ad]}: #{ilke[:vakada].strip.gsub(/\s+/, " ")}")
      end
    end
  end
end
