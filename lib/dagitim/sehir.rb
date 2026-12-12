# frozen_string_literal: true

require "yaml"

module Dagitim
  class VeriHatasi < StandardError; end

  Nokta = Data.define(:x, :y) do
    def to_s = "(#{x},#{y})"
  end

  # Şehir ızgarası: mesafe, bölge ve süre hesabı.
  #
  # TRIZ #3'ün fiziksel dayanağı burada: merkezde trafik yavaştır, bu yüzden
  # "her yerde aynı kural" zaten gerçeğe uymaz.
  class Sehir
    attr_reader :genislik, :yukseklik, :merkez_siparis_orani, :hazirlik_dakika, :pencere_dakika

    def self.yukle(yol)
      veri = YAML.safe_load_file(yol, symbolize_names: true)
      yeni(veri.fetch(:sehir))
    rescue Errno::ENOENT => e
      raise VeriHatasi, "Şehir verisi okunamadı: #{e.message}"
    rescue KeyError => e
      raise VeriHatasi, "Şehir verisinde eksik alan: #{e.message}"
    end

    def self.yeni(hash) = new(**hash)

    def initialize(genislik:, yukseklik:, merkez:, birim_dakika:,
                   merkez_siparis_orani:, hazirlik_dakika:, pencere_dakika:)
      @genislik = genislik
      @yukseklik = yukseklik
      @merkez_x = Range.new(*merkez.fetch(:x_araligi))
      @merkez_y = Range.new(*merkez.fetch(:y_araligi))
      @birim_dakika = birim_dakika
      @merkez_siparis_orani = merkez_siparis_orani
      @hazirlik_dakika = Range.new(*hazirlik_dakika)
      @pencere_dakika = pencere_dakika
    end

    # Manhattan uzaklığı: ızgara sokaklarında çapraz gidilmez.
    def uzaklik(bir, iki)
      (bir.x - iki.x).abs + (bir.y - iki.y).abs
    end

    def bolge(nokta)
      @merkez_x.cover?(nokta.x) && @merkez_y.cover?(nokta.y) ? :merkez : :cevre
    end

    def merkez?(nokta) = bolge(nokta) == :merkez

    # İki nokta arası süre (dk). Uçların bölge katsayıları ortalanır:
    # merkezden çeepere giden yol ikisinin arasında bir hızda akar.
    def sure(bir, iki)
      katsayi = (birim_dakika(bolge(bir)) + birim_dakika(bolge(iki))) / 2.0
      (uzaklik(bir, iki) * katsayi).round(2)
    end

    def birim_dakika(bolge_kodu)
      @birim_dakika.fetch(bolge_kodu) do
        raise VeriHatasi, "Bilinmeyen bölge: #{bolge_kodu.inspect}"
      end
    end

    def rastgele_nokta(rastgele, merkez: nil)
      return Nokta.new(x: rastgele.rand(@merkez_x), y: rastgele.rand(@merkez_y)) if merkez

      loop do
        nokta = Nokta.new(x: rastgele.rand(0...genislik), y: rastgele.rand(0...yukseklik))
        return nokta unless merkez == false && merkez?(nokta)
      end
    end
  end
end
