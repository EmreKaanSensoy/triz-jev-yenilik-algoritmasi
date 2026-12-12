# frozen_string_literal: true

require "test_helper"

class LlmSuresiTesti < Minitest::Test
  include TestFabrikasi

  def setup
    @cikti = StringIO.new
    @g = Dagitim::Girdi.new(girdi: StringIO.new, cikti: @cikti, renk: false)
  end

  def test_karar_modeli_icin_en_az_bes_olcum_alinir
    olcumler = kur(Dagitim::SahteModel.new).tablo(5)
    karar = olcumler.first

    assert_equal 5, karar.sureler_ms.size
    assert_match(/System 1/, karar.ad)
    assert_match(/5 ölçüm/, @cikti.string)
    assert_match(/Tek koşu gürültüdür/, @cikti.string)
  end

  def test_ms_degerleri_ve_ortalama_medyan_basilir
    kur(Dagitim::SahteModel.new).tablo(5)

    assert_match(/\d+ ms · \d+ ms · \d+ ms · \d+ ms · \d+ ms/, @cikti.string)
    assert_match(/ortalama \d+ ms · medyan \d+ ms · en yavaş \d+ ms/, @cikti.string)
  end

  def test_sahte_modda_ag_olcumu_yapilmaz
    _, uretim = kur(Dagitim::SahteModel.new).tablo(5)

    assert_predicate uretim, :bos?
    assert_match(/SAHTE modda ağ ölçümü yapılmaz/, @cikti.string)
  end

  def test_karar_modeli_cokerse_tablo_cokmez
    _, = kur(CokenModel.new).tablo(5)

    assert_match(/ölçüm alınamadı/, @cikti.string)
    assert_match(/bağlantı yok/, @cikti.string)
  end

  def test_olcumler_ortalama_ve_medyan_hesaplar
    o = Dagitim::LlmSuresi::Olcumler.new(ad: "t", sureler_ms: [100, 200, 900], not_metni: nil)

    assert_in_delta 400.0, o.ortalama, 0.01
    assert_in_delta 200.0, o.medyan, 0.01
    assert_equal 900, o.en_yavas
    refute_predicate o, :bos?
  end

  # ListModels yedeği metin üretmeyen modelleri seçmemeli.
  def test_model_secimi_tts_ve_embedding_modellerini_atlar
    liste = {
      "models" => [
        { "name" => "models/gemini-2.5-flash-preview-tts", "supportedGenerationMethods" => ["generateContent"] },
        { "name" => "models/text-embedding-004", "supportedGenerationMethods" => ["embedContent"] },
        { "name" => "models/imagen-4.0-generate", "supportedGenerationMethods" => ["generateContent"] },
        { "name" => "models/gemini-flash-lite-latest", "supportedGenerationMethods" => ["generateContent"] }
      ]
    }
    secilen = kur(Dagitim::SahteModel.new, http: SahteHttp.new([SahteYanit.new(body: liste)]))
              .send(:model_bul, "k")

    assert_equal "gemini-flash-lite-latest", secilen
  end

  def test_model_secimi_kararli_takma_adi_tercih_eder
    liste = { "models" => [
      { "name" => "models/gemini-3.9-pro-exp", "supportedGenerationMethods" => ["generateContent"] },
      { "name" => "models/gemini-flash-latest", "supportedGenerationMethods" => ["generateContent"] }
    ] }
    secilen = kur(Dagitim::SahteModel.new, http: SahteHttp.new([SahteYanit.new(body: liste)]))
              .send(:model_bul, "k")

    assert_equal "gemini-flash-latest", secilen
  end

  def test_model_secimi_metin_modeli_yoksa_nil_doner
    liste = { "models" => [{ "name" => "models/veo-3", "supportedGenerationMethods" => ["generateContent"] }] }
    secilen = kur(Dagitim::SahteModel.new, http: SahteHttp.new([SahteYanit.new(body: liste)]))
              .send(:model_bul, "k")

    assert_nil secilen
  end

  def test_varsayilan_model_kararli_takma_addir
    assert_match(/-latest\z/, Dagitim::LlmSuresi::VARSAYILAN_MODEL)
  end

  private

  def kur(istemci, http: nil)
    Dagitim::LlmSuresi.new(istemci:, ayarlar: ayarlar, cikti: @cikti, girdi_yardimcisi: @g, http:)
  end

  class CokenModel
    def ad = "çöken model"
    def cevrimdisi? = true
    def model = "test"
    def sec(soru:, durum:, secenekler:) = raise(Dagitim::AgHatasi, "bağlantı yok")
  end
end
