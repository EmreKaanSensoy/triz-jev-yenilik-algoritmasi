# frozen_string_literal: true

require "net/http"
require "uri"
require "json"

module Dagitim
  # System 1 (karar modeli) ile System 2 (metin üreten LLM) süre karşılaştırması.
  #
  # Aynı karar noktası iki yolla sorulur:
  #   1) Karar modeli: kapalı seçenek + olasılık, metin üretmez.
  #   2) Generative LLM: aynı soruyu serbest metinle yanıtlar (yalnızca SÜRESİ ölçülür,
  #      üretilen metin karara GİRMEZ).
  #
  # Tek koşu gürültüdür: en az 5 ölçüm alınır, ortalama ve medyan basılır.
  class LlmSuresi
    TEMEL = "https://generativelanguage.googleapis.com/v1beta"
    # "-latest" takma adı: tek tek sürümler emekliye ayrıldığında kırılmasın.
    VARSAYILAN_MODEL = "gemini-flash-lite-latest"
    ANAHTAR_ENV = "GEMINI_API_KEY"
    METIN_DISI = /tts|embedding|aqa|image|imagen|veo|audio|live|decision|vision/i
    TERCIH = [/\Agemini-flash-lite-latest\z/, /\Agemini-flash-latest\z/,
              /flash-lite/, /flash/, /pro/].freeze

    Olcumler = Data.define(:ad, :sureler_ms, :not_metni) do
      def ortalama = Olcum.ortalama(sureler_ms)
      def medyan = Olcum.medyan(sureler_ms)
      def en_yavas = sureler_ms.max || 0
      def bos? = sureler_ms.empty?
    end

    def initialize(istemci:, ayarlar:, cikti: $stdout, girdi_yardimcisi: nil, http: nil)
      @istemci = istemci
      @ayarlar = ayarlar
      @cikti = cikti
      @g = girdi_yardimcisi || Girdi.new(cikti:)
      @http = http
      @model = ENV.fetch("LLM_MODELI", VARSAYILAN_MODEL)
    end

    def tablo(olcum_sayisi = 5)
      @cikti.puts
      @cikti.puts @g.kalin("  HIZ TABLOSU — System 1 (karar) vs System 2 (metin üretme)")
      @cikti.puts @g.soluk("  Aynı karar noktası, #{olcum_sayisi} ölçüm. Tek koşu gürültüdür.")

      karar = karar_olcumu(olcum_sayisi)
      uretim = uretim_olcumu(olcum_sayisi)

      @cikti.puts "  " + ("-" * 76)
      [karar, uretim].each { satir(it) }
      @cikti.puts "  " + ("-" * 76)
      karsilastir(karar, uretim)
      [karar, uretim]
    end

    private

    def satir(olcum)
      if olcum.bos?
        @cikti.puts @g.sari(format("  %s — ölçüm alınamadı: %s", olcum.ad, olcum.not_metni))
        return
      end

      # Model adları uzun olabildiği için ad ve ölçümler ayrı satırlarda durur.
      @cikti.puts "  #{@g.kalin(olcum.ad)}"
      @cikti.puts format("      %s", olcum.sureler_ms.map { "#{it} ms" }.join(" · "))
      @cikti.puts format("      ortalama %d ms · medyan %d ms · en yavaş %d ms",
                         olcum.ortalama, olcum.medyan, olcum.en_yavas)
    end

    def karsilastir(karar, uretim)
      return if karar.bos? || uretim.bos? || karar.ortalama.zero?

      kat = (uretim.ortalama / karar.ortalama).round(1)
      @cikti.puts @g.mavi(format("  → Karar modeli, metin üretmeye göre %.1f kat hızlı " \
                                 "(%d ms vs %d ms, medyan üzerinden %.1f kat)",
                                 kat, karar.ortalama, uretim.ortalama,
                                 (uretim.medyan / karar.medyan).round(1)))
      @cikti.puts @g.soluk("  Not: karar modeli metin üretmediği için ayrıştırılacak çıktı da yoktur.")
    end

    # 1) Karar modeli: gerçek karar noktasında, kapalı seçenek kümesiyle.
    def karar_olcumu(adet)
      siparisler = SiparisUreteci.uret(sehir: @ayarlar.sehir, adet: adet, tohum: 20261214)
      simulasyon = Simulasyon.new(sehir: @ayarlar.sehir, kuryeler: @ayarlar.kuryeler)
      politika = @ayarlar.jev(istemci: @istemci)
      sureler = []

      siparisler.each do |siparis|
        tahminler = simulasyon.tahminler_icin(siparis, @ayarlar.kuryeler)
        bolge = @ayarlar.sehir.bolge(siparis.restoran)
        secim = politika.sec(siparis:, tahminler:, bolge:, gini: 0.0)
        sureler << secim.karar_ms if secim.karar_ms
      end

      Olcumler.new(ad: "System 1 — #{@istemci.ad}", sureler_ms: sureler, not_metni: nil)
    rescue KararHatasi => e
      Olcumler.new(ad: "System 1 — #{@istemci.ad}", sureler_ms: [], not_metni: e.message)
    end

    # 2) Generative LLM: aynı soru, serbest metin. Yalnızca süre ölçülür.
    def uretim_olcumu(adet)
      return Olcumler.new(ad: "System 2 — generative LLM", sureler_ms: [],
                          not_metni: "SAHTE modda ağ ölçümü yapılmaz") if @istemci.cevrimdisi?

      anahtar = ENV.fetch(ANAHTAR_ENV) do
        return Olcumler.new(ad: "System 2 — generative LLM", sureler_ms: [],
                            not_metni: "#{ANAHTAR_ENV} tanımlı değil")
      end

      sureler = []
      adet.times do |i|
        sonuc, ms = Olc.olc { uret(anahtar, istem(i)) }
        sureler << ms if sonuc
      end

      return Olcumler.new(ad: "System 2 — generative LLM", sureler_ms: [],
                          not_metni: "model yanıt vermedi") if sureler.empty?

      Olcumler.new(ad: "System 2 — #{@model}", sureler_ms: sureler, not_metni: nil)
    end

    def istem(sira)
      <<~ISTEM
        Bir yemek siparişi dağıtım sisteminde #{sira + 1} numaralı sipariş için
        5 kurye arasından birini seçmen gerekiyor. Teslimat hızı ile kuryeler
        arasındaki iş yükü adaleti çelişiyor. Hangi kuryeyi seçersin ve neden?
        Gerekçeni açıkla.
      ISTEM
    end

    def uret(anahtar, istem)
      yanit = cagir("#{TEMEL}/models/#{@model}:generateContent", anahtar,
                    JSON.generate(contents: [{ parts: [{ text: istem }] }]))
      return metin(yanit) if yanit.is_a?(Net::HTTPSuccess)

      yeni_model = model_bul(anahtar)
      return nil if yeni_model.nil?

      @model = yeni_model
      yanit = cagir("#{TEMEL}/models/#{@model}:generateContent", anahtar,
                    JSON.generate(contents: [{ parts: [{ text: istem }] }]))
      yanit.is_a?(Net::HTTPSuccess) ? metin(yanit) : nil
    rescue AgHatasi, JSON::ParserError
      nil
    end

    def metin(yanit)
      JSON.parse(yanit.body.to_s).dig("candidates", 0, "content", "parts", 0, "text").to_s
    end

    # Varsayılan model emekliye ayrılmışsa listeden metin üretebilen birini seç.
    def model_bul(anahtar)
      yanit = cagir("#{TEMEL}/models?pageSize=200", anahtar, nil)
      return nil unless yanit.is_a?(Net::HTTPSuccess)

      adlar = (JSON.parse(yanit.body.to_s)["models"] || []).filter_map do |kayit|
        next unless Array(kayit["supportedGenerationMethods"]).include?("generateContent")

        ad = kayit["name"].to_s.delete_prefix("models/")
        next if ad.empty? || ad.match?(METIN_DISI)

        ad
      end
      return nil if adlar.empty?

      TERCIH.each { |kalip| (eslesme = adlar.detect { it.match?(kalip) }) and return eslesme }
      adlar.first
    rescue JSON::ParserError
      nil
    end

    def cagir(url, anahtar, govde)
      uri = URI.parse(url)
      istek = govde ? Net::HTTP::Post.new(uri) : Net::HTTP::Get.new(uri)
      istek["x-goog-api-key"] = anahtar
      istek["Content-Type"] = "application/json" if govde
      istek.body = govde if govde
      return @http.request(istek) if @http

      Net::HTTP.start(uri.hostname, uri.port, use_ssl: true, open_timeout: 10, read_timeout: 60) do |http|
        http.request(istek)
      end
    rescue Net::OpenTimeout, Net::ReadTimeout, SocketError, Errno::ECONNREFUSED, OpenSSL::SSL::SSLError => e
      raise AgHatasi, "Kıyas modeline ulaşılamadı (#{e.class})."
    end
  end
end
