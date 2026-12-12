# frozen_string_literal: true

require "net/http"
require "uri"
require "json"

module Dagitim
  # Gemini Decisions API (Gemini Decision 1) — System 1 karar modeli.
  #
  #   POST https://generativelanguage.googleapis.com/v1beta/decisions
  #   x-goog-api-key: <GEMINI_API_KEY>
  #
  # Metin ÜRETMEZ: kapalı seçenek kümesinden seçer ve her aday için kalibreli
  # olasılık döndürür. Ücretsiz katman: 200 istek/dk, 10.000 istek/gün.
  # Belge: https://aistudio.google.com/docs/decisions-api
  #
  # Tarif 13: anahtar ENV.fetch ile okunur, koda ve git geçmişine girmez.
  # Tarif 9 : ağ hatasında retry, sonra anlamlı AgHatasi (cause korunur).
  class GeminiIstemcisi
    UC_NOKTA = "https://generativelanguage.googleapis.com/v1beta/decisions"
    VARSAYILAN_MODEL = "gemini-decision-1"
    ANAHTAR_ENV = "GEMINI_API_KEY"
    DENEME_HAKKI = 3
    HIZ_SINIRI_DENEMESI = 4
    BEKLEME_SANIYE = 20
    AG_HATALARI = [Net::OpenTimeout, Net::ReadTimeout, Timeout::Error,
                   SocketError, Errno::ECONNREFUSED, Errno::ECONNRESET,
                   OpenSSL::SSL::SSLError].freeze

    attr_reader :model

    def self.anahtar_var? = !ENV.fetch(ANAHTAR_ENV, nil).to_s.strip.empty?

    def initialize(anahtar: nil, model: nil, uc_nokta: UC_NOKTA, http: nil, bekle: nil)
      @anahtar = anahtar || anahtari_oku
      @model = model || ENV.fetch("GEMINI_KARAR_MODELI", VARSAYILAN_MODEL)
      @uri = URI.parse(uc_nokta)
      @http = http
      # Testte enjekte edilir: gerçek bekleme yapılmaz.
      @bekle = bekle || ->(saniye) { sleep(saniye) }
      @son_gecikme_ms = nil
    end

    # Son başarılı çağrının süresi (ms). Bekleme süreleri dahil DEĞİL.
    attr_reader :son_gecikme_ms

    def ad = "Gemini Decision (#{model})"
    def cevrimdisi? = false

    # Tek kapalı seçenekli karar. secenekler: { kod => açıklama }
    def sec(soru:, durum:, secenekler:)
      yanit = gonder(govde(durum:, sorular: { "atama" => secim_sorusu(soru, secenekler) }))
      KararCozumleyici.ayristir(normalle(yanit, "atama"), model: model, gecikme_ms: @son_gecikme_ms)
    end

    # Seçim ve aciliyet TEK istekte sorulur (Decisions API 1..1000 soru alır).
    def sec_ve_aciliyet(soru:, durum:, secenekler:, aciliyet_sorusu:, seviyeler:)
      yanit = gonder(
        govde(durum:, sorular: {
                "atama" => secim_sorusu(soru, secenekler),
                "aciliyet" => { type: "score", instructions: aciliyet_sorusu, criteria: seviyeler }
              })
      )
      [KararCozumleyici.ayristir(normalle(yanit, "atama"), model: model, gecikme_ms: @son_gecikme_ms), puan(yanit)]
    end

    private

    def anahtari_oku
      ENV.fetch(ANAHTAR_ENV) do
        raise AnahtarYok, <<~MESAJ
          #{ANAHTAR_ENV} tanımlı değil.
            Ücretsiz anahtar: https://aistudio.google.com/apikey
            PowerShell : $env:#{ANAHTAR_ENV}="..."
            bash/zsh   : export #{ANAHTAR_ENV}="..."
          Anahtarı koda, README'ye veya git geçmişine yazmayın.
          Ağsız denemek için: ruby uygulama.rb --sahte
        MESAJ
      end
    end

    def secim_sorusu(soru, secenekler)
      { type: "choice", instructions: soru, criteria: secenekler.transform_keys(&:to_s) }
    end

    # Yapılandırılmış durum, belgenin önerdiği gibi JSON metni olarak gider.
    def govde(durum:, sorular:)
      { model: model, input: durum.is_a?(String) ? durum : JSON.generate(durum), questions: sorular }
    end

    def gonder(govde)
      deneme = 0
      begin
        deneme += 1
        istek = Net::HTTP::Post.new(@uri)
        istek["x-goog-api-key"] = @anahtar
        istek["Content-Type"] = "application/json"
        istek.body = JSON.generate(govde)
        # Tarif 7: ölçüm SADECE başarılı HTTP çağrısını kapsar.
        sonuc, @son_gecikme_ms = Olc.olc { yanitla(calistir(istek)) }
        sonuc
      rescue *AG_HATALARI => e
        retry if deneme < DENEME_HAKKI
        raise AgHatasi, "Karar modeline ulaşılamadı (#{e.class}). Bağlantınızı kontrol edin."
      rescue HizSiniri => e
        # Ücretsiz katman sınırı: sunucunun söylediği kadar bekle, sonra dene.
        raise if deneme >= HIZ_SINIRI_DENEMESI

        @bekle.call(e.saniye || BEKLEME_SANIYE)
        retry
      end
    end

    def calistir(istek)
      return @http.request(istek) if @http

      Net::HTTP.start(@uri.hostname, @uri.port, use_ssl: @uri.scheme == "https",
                                                open_timeout: 10, read_timeout: 30) do |http|
        http.request(istek)
      end
    end

    def yanitla(yanit)
      govde = JSON.parse(yanit.body.to_s)
      return govde if yanit.is_a?(Net::HTTPSuccess)

      kod = govde.dig("error", "code") || yanit.code
      mesaj = govde.dig("error", "message") || yanit.message
      if yanit.code.to_s == "429" || kod.to_s == "too_many_requests"
        raise HizSiniri.new("Ücretsiz katman sınırı: #{mesaj}", saniye: bekleme_saniyesi(mesaj))
      end

      raise KararHatasi, "Gemini Decisions API hatası (#{kod}): #{mesaj}"
    rescue JSON::ParserError => e
      raise KararHatasi, "Yanıt JSON olarak çözülemedi (HTTP #{yanit.code}): #{e.message}"
    end

    # Sağlayıcı JSON'unu kendi normal şemamıza çevirir (Tarif 5'in girdisi).
    # "Please retry in 18s" -> 19 (bir saniye pay).
    def bekleme_saniyesi(mesaj)
      eslesme = mesaj.to_s.match(/retry in (\d+(?:\.\d+)?)\s*s/i)
      eslesme ? eslesme[1].to_f.ceil + 1 : nil
    end

    def normalle(govde, anahtar)
      cevap = govde.dig("answers", anahtar)
      raise KararHatasi, "'#{anahtar}' sorusunun cevabı yanıtta yok" if cevap.nil?
      return { tip: :ret } if cevap["type"] == "refusal"

      secim = cevap["choice"]
      raise KararHatasi, "'#{anahtar}' için 'choice' alanı yok" if secim.nil?

      { tip: :secim, kazanan: secim,
        olasiliklar: (cevap["probabilities"] || {}).transform_keys(&:to_sym),
        guven: cevap["confidence"] }
    end

    def puan(govde)
      cevap = govde.dig("answers", "aciliyet")
      cevap&.fetch("score", nil)&.round
    end
  end
end
