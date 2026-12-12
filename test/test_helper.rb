# frozen_string_literal: true

$LOAD_PATH.unshift File.expand_path("../lib", __dir__)

require "minitest/autorun"
require "stringio"
require "dagitim"

# Testlerin hiçbiri ağa çıkmaz: HTTP taşıyıcısı ya da sahte model enjekte edilir.
module TestFabrikasi
  VERI_DIZINI = File.expand_path("../data", __dir__)

  def ayarlar = @ayarlar ||= Dagitim::Ayarlar.yukle(VERI_DIZINI)

  def nokta(x, y) = Dagitim::Nokta.new(x:, y:)

  def kurye(kod: :a, ad: nil, x: 0, y: 0, musait: 0.0, tamamlanan: 0, calisma: 0.0)
    Dagitim::Kurye.new(kod:, ad: ad || "Kurye #{kod.to_s.upcase}", konum: nokta(x, y),
                       musait_dakika: musait, tamamlanan:, calisma_dakika: calisma)
  end

  def siparis(no: 1, dakika: 0.0, restoran: [5, 5], musteri: [6, 6], hazirlik: 10.0)
    Dagitim::Siparis.new(no:, dakika:, restoran: nokta(*restoran),
                         musteri: nokta(*musteri), hazirlik_dakika: hazirlik)
  end

  def karar(dagilim, kazanan: nil, guven: nil)
    Dagitim::Karar.new(kazanan: kazanan || dagilim.max_by(&:last).first,
                       dagilim:, guven:, model: "test")
  end

  # Verilen dağılımı her çağrıda döndüren, ağsız karar modeli.
  def sabit_model(dagilim, gecikme_ms: 0)
    Dagitim::SahteModel.new(
      yanitlar: Array.new(200) do
        { tip: :secim, kazanan: dagilim.max_by(&:last).first,
          olasiliklar: dagilim, guven: dagilim.values.max }
      end
    )
  end

  def gemini_govde(secim:, olasiliklar:, guven: nil)
    { "answers" => { "atama" => { "choice" => secim.to_s,
                                  "probabilities" => olasiliklar.transform_keys(&:to_s),
                                  "confidence" => guven }.compact } }
  end

  # ENV'i testte geçici olarak değiştirir ve kesin geri alır.
  def env_ile(cift)
    eski = cift.keys.to_h { [it, ENV.fetch(it, :_yok)] }
    cift.each { |k, v| v.nil? ? ENV.delete(k) : ENV[k] = v }
    yield
  ensure
    eski.each { |k, v| v == :_yok ? ENV.delete(k) : ENV[k] = v }
  end
end

# Net::HTTP yerine geçen sahte taşıyıcı: istekleri saklar, hazır yanıt döner.
class SahteHttp
  attr_reader :istekler

  def initialize(yanitlar)
    @yanitlar = Array(yanitlar)
    @istekler = []
  end

  def request(istek)
    @istekler << istek
    @yanitlar.shift || raise("SahteHttp: hazır yanıt kalmadı")
  end

  def son_govde = JSON.parse(@istekler.last.body)
end

class SahteYanit
  attr_reader :body, :code, :message

  def initialize(body:, code: "200", message: "OK", basarili: true)
    @body = body.is_a?(String) ? body : JSON.generate(body)
    @code = code
    @message = message
    @basarili = basarili
  end

  def is_a?(sinif)
    return @basarili if sinif == Net::HTTPSuccess

    super
  end
end
