# frozen_string_literal: true

require "yaml"

module Dagitim
  # data/ altındaki tüm yapılandırma tek kapıdan yüklenir.
  # Tarif 11: safe_load_file + symbolize_names — String/Symbol karmaşası kapıda biter.
  # Tarif 10: **it ile Data'ya açılır — şemaya uymayan alan ArgumentError verir.
  class Ayarlar
    attr_reader :sehir, :kuryeler, :adalet_agirligi, :geri_besleme, :olcum, :kararlar, :triz, :yogun_saat

    VARSAYILAN_DIZIN = File.expand_path("../../data", __dir__)

    def self.yukle(dizin = VARSAYILAN_DIZIN)
      sehir_veri = oku(File.join(dizin, "sehir.yml"))
      new(
        sehir: Sehir.yeni(sehir_veri.fetch(:sehir)),
        kuryeler: sehir_veri.fetch(:kuryeler).map { kurye_kur(it) }.freeze,
        adalet_agirligi: sehir_veri.fetch(:adalet_agirligi).freeze,
        geri_besleme: sehir_veri.fetch(:geri_besleme).freeze,
        yogun_saat: sehir_veri.fetch(:yogun_saat).freeze,
        olcum: sehir_veri.fetch(:olcum).freeze,
        kararlar: oku(File.join(dizin, "kararlar.yml")).freeze,
        triz: oku(File.join(dizin, "triz.yml")).freeze
      )
    end

    def self.oku(yol)
      YAML.safe_load_file(yol, symbolize_names: true)
    rescue Errno::ENOENT
      raise VeriHatasi, "Veri dosyası bulunamadı: #{yol}"
    rescue Psych::SyntaxError => e
      raise VeriHatasi, "Veri dosyası okunamadı (#{File.basename(yol)}): #{e.message}"
    end

    def self.kurye_kur(hash)
      Kurye.new(kod: hash.fetch(:kod), ad: hash.fetch(:ad),
                konum: Nokta.new(x: hash.fetch(:x), y: hash.fetch(:y)))
    end

    def initialize(sehir:, kuryeler:, adalet_agirligi:, geri_besleme:, olcum:, kararlar:, triz:, yogun_saat:)
      @sehir = sehir
      @kuryeler = kuryeler
      @adalet_agirligi = adalet_agirligi
      @geri_besleme = geri_besleme
      @yogun_saat = yogun_saat
      @olcum = olcum
      @kararlar = kararlar
      @triz = triz
    end

    def kurye_adlari = kuryeler.to_h { [it.kod, it.ad] }.merge(hicbiri: "Hiçbiri")

    def en_yakin = Politika::EnYakin.new
    def en_adil = Politika::EnAdil.new

    def triz_kural(bolge_ayrimi: true, geri_besleme_acik: true)
      Politika::TrizKural.new(adalet_agirligi:, geri_besleme:, bolge_ayrimi:, geri_besleme_acik:)
    end

    def jev(istemci:, guven_esigi: 0.0)
      Politika::Jev.new(istemci:, kararlar:, triz: triz_kural, guven_esigi:)
    end
  end
end
