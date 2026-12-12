# frozen_string_literal: true

require "test_helper"

# Her iki istemci de ağa çıkmadan, enjekte edilmiş taşıyıcıyla sınanır.
class IstemcilerTesti < Minitest::Test
  include TestFabrikasi

  SECENEKLER = { a: "Kurye A", b: "Kurye B", hicbiri: "Hiçbiri" }.freeze

  # --- Gemini ---

  def test_gemini_istegi_dogru_baslik_ve_govdeyi_gonderir
    http = SahteHttp.new([SahteYanit.new(body: gemini_govde(secim: :a, olasiliklar: { a: 0.8, b: 0.15, hicbiri: 0.05 }))])
    istemci = Dagitim::GeminiIstemcisi.new(anahtar: "test-anahtar", http: http)

    karar = istemci.sec(soru: "Hangi kurye?", durum: { siparis_no: 3 }, secenekler: SECENEKLER)

    istek = http.istekler.last
    assert_equal "test-anahtar", istek["x-goog-api-key"]
    assert_equal "application/json", istek["Content-Type"]

    govde = http.son_govde
    assert_equal "gemini-decision-1", govde.fetch("model")
    assert_equal "choice", govde.dig("questions", "atama", "type")
    assert_equal %w[a b hicbiri], govde.dig("questions", "atama", "criteria").keys
    assert_equal({ "siparis_no" => 3 }, JSON.parse(govde.fetch("input")))

    assert_equal :a, karar.kazanan
    assert_in_delta 0.8, karar.olasilik(:a), 0.001
  end

  def test_gemini_ret_yanitini_tasir
    http = SahteHttp.new([SahteYanit.new(body: { "answers" => { "atama" => { "type" => "refusal" } } })])
    karar = Dagitim::GeminiIstemcisi.new(anahtar: "k", http: http)
                                    .sec(soru: "s", durum: {}, secenekler: SECENEKLER)

    assert_predicate karar, :reddedildi?
  end

  def test_gemini_guvenlik_engelini_anlamli_hataya_cevirir
    http = SahteHttp.new([SahteYanit.new(
      body: { "error" => { "code" => "safety", "message" => "blocked" } },
      code: "400", basarili: false
    )])

    hata = assert_raises(Dagitim::KararHatasi) do
      Dagitim::GeminiIstemcisi.new(anahtar: "k", http: http).sec(soru: "s", durum: {}, secenekler: SECENEKLER)
    end
    assert_match(/safety/, hata.message)
    assert_match(/blocked/, hata.message)
  end

  def test_gemini_bozuk_json_sessizce_gecmez
    http = SahteHttp.new([SahteYanit.new(body: "<html>502</html>", code: "502", basarili: false)])

    hata = assert_raises(Dagitim::KararHatasi) do
      Dagitim::GeminiIstemcisi.new(anahtar: "k", http: http).sec(soru: "s", durum: {}, secenekler: SECENEKLER)
    end
    assert_match(/JSON olarak çözülemedi/, hata.message)
  end

  def test_gemini_cevap_eksikse_hata_verir
    http = SahteHttp.new([SahteYanit.new(body: { "answers" => {} })])

    hata = assert_raises(Dagitim::KararHatasi) do
      Dagitim::GeminiIstemcisi.new(anahtar: "k", http: http).sec(soru: "s", durum: {}, secenekler: SECENEKLER)
    end
    assert_match(/cevabı yanıtta yok/, hata.message)
  end

  def test_gemini_aciliyeti_tek_istekte_sorar
    http = SahteHttp.new([SahteYanit.new(
      body: { "answers" => { "atama" => { "choice" => "b", "probabilities" => { "b" => 1.0 } },
                             "aciliyet" => { "score" => 1.7 } } }
    )])

    karar, puan = Dagitim::GeminiIstemcisi.new(anahtar: "k", http: http)
                                          .sec_ve_aciliyet(soru: "s", durum: {}, secenekler: SECENEKLER,
                                                           aciliyet_sorusu: "risk?", seviyeler: %w[d o y])

    assert_equal 1, http.istekler.size, "iki soru TEK istekte gitmeli"
    assert_equal :b, karar.kazanan
    assert_equal 2, puan
  end

  def test_gemini_ag_hatasinda_yeniden_dener_sonra_anlamli_hata
    http = HataliHttp.new(SocketError.new("dns"))

    hata = assert_raises(Dagitim::AgHatasi) do
      Dagitim::GeminiIstemcisi.new(anahtar: "k", http: http).sec(soru: "s", durum: {}, secenekler: SECENEKLER)
    end
    assert_equal Dagitim::GeminiIstemcisi::DENEME_HAKKI, http.deneme
    assert_match(/ulaşılamadı/, hata.message)
  end

  # --- Anahtar disiplini (Tarif 13) ---

  def test_anahtar_yoksa_yol_gosteren_hata_verir
    env_ile("GEMINI_API_KEY" => nil) do
      hata = assert_raises(Dagitim::AnahtarYok) { Dagitim::GeminiIstemcisi.new }

      assert_match(/GEMINI_API_KEY tanımlı değil/, hata.message)
      assert_match(/aistudio\.google\.com\/apikey/, hata.message)
      assert_match(/--sahte/, hata.message)
    end
  end

  def test_anahtar_var_mi_bos_dizeyi_saymaz
    env_ile("GEMINI_API_KEY" => "   ") { refute_predicate Dagitim::GeminiIstemcisi, :anahtar_var? }
    env_ile("GEMINI_API_KEY" => "x") { assert_predicate Dagitim::GeminiIstemcisi, :anahtar_var? }
    env_ile("OPENROUTER_API_KEY" => nil) { refute_predicate Dagitim::JevIstemcisi, :anahtar_var? }
  end

  def test_kaynak_kodunda_gomulu_anahtar_yok
    kalip = /\b(?:sk-or-v1-[A-Za-z0-9]|AIza[0-9A-Za-z_-]{10}|AQ\.[A-Za-z0-9]{10})/
    dosyalar = Dir[File.expand_path("../{lib,test,data}/**/*.{rb,yml}", __dir__)] +
               Dir[File.expand_path("../*.{rb,md}", __dir__)]

    kirli = dosyalar.select { File.read(it).match?(kalip) }

    assert_empty kirli, "Anahtar benzeri dize bulundu: #{kirli.inspect}"
  end

  # --- Jev (OpenRouter) ---

  def test_jev_bearer_basligi_ve_state_alanini_kullanir
    http = SahteHttp.new([SahteYanit.new(
      body: { "model" => "typesafe/jev-1.13", "answers" => {
        "atama" => { "choice" => "hicbiri", "probabilities" => { "hicbiri" => 0.6, "a" => 0.4 } }
      } }
    )])

    karar = Dagitim::JevIstemcisi.new(anahtar: "sk-test", http: http)
                                 .sec(soru: "s", durum: { x: 1 }, secenekler: SECENEKLER)

    assert_equal "Bearer sk-test", http.istekler.last["Authorization"]
    assert_equal({ "x" => 1 }, http.son_govde.fetch("state"))
    assert_predicate karar, :hicbiri?
    assert_equal "typesafe/jev-1.13", karar.model
  end

  def test_jev_anahtar_yoksa_ucretsiz_yolu_onerir
    env_ile("OPENROUTER_API_KEY" => nil) do
      hata = assert_raises(Dagitim::AnahtarYok) { Dagitim::JevIstemcisi.new }
      assert_match(/GEMINI_API_KEY/, hata.message)
    end
  end

  def test_iki_istemci_ayni_ordek
    %i[ad cevrimdisi? model sec sec_ve_aciliyet].each do |mesaj|
      assert_includes Dagitim::GeminiIstemcisi.instance_methods, mesaj
      assert_includes Dagitim::JevIstemcisi.instance_methods, mesaj
      assert_includes Dagitim::SahteModel.instance_methods, mesaj
    end
  end

  # --- Ücretsiz katman hız sınırı (Tarif 9) ---

  def test_hiz_siniri_sunucunun_soyledigi_kadar_bekleyip_yeniden_dener
    sinir = SahteYanit.new(
      body: { "error" => { "code" => "too_many_requests",
                           "message" => "Rate limit exceeded... Please retry in 18s or upgrade" } },
      code: "429", basarili: false
    )
    basarili = SahteYanit.new(body: gemini_govde(secim: :a, olasiliklar: { a: 1.0 }))
    beklemeler = []
    http = SahteHttp.new([sinir, basarili])

    karar = Dagitim::GeminiIstemcisi.new(anahtar: "k", http: http, bekle: ->(s) { beklemeler << s })
                                    .sec(soru: "s", durum: {}, secenekler: SECENEKLER)

    assert_equal :a, karar.kazanan
    assert_equal [19], beklemeler, "sunucu 18s dedi: bir saniye payla beklenmeli"
    assert_equal 2, http.istekler.size
  end

  def test_hiz_siniri_suresi_okunamazsa_varsayilan_bekler
    sinir = SahteYanit.new(body: { "error" => { "code" => "too_many_requests", "message" => "slow down" } },
                           code: "429", basarili: false)
    beklemeler = []
    http = SahteHttp.new([sinir, SahteYanit.new(body: gemini_govde(secim: :b, olasiliklar: { b: 1.0 }))])

    Dagitim::GeminiIstemcisi.new(anahtar: "k", http: http, bekle: ->(s) { beklemeler << s })
                            .sec(soru: "s", durum: {}, secenekler: SECENEKLER)

    assert_equal [Dagitim::GeminiIstemcisi::BEKLEME_SANIYE], beklemeler
  end

  def test_hiz_siniri_surekliyse_anlamli_hata_verir
    sinir = lambda do
      SahteYanit.new(body: { "error" => { "code" => "too_many_requests", "message" => "retry in 1s" } },
                     code: "429", basarili: false)
    end
    http = SahteHttp.new(Array.new(10) { sinir.call })

    hata = assert_raises(Dagitim::HizSiniri) do
      Dagitim::GeminiIstemcisi.new(anahtar: "k", http: http, bekle: ->(_s) {})
                              .sec(soru: "s", durum: {}, secenekler: SECENEKLER)
    end

    assert_match(/Ücretsiz katman sınırı/, hata.message)
    assert_equal Dagitim::GeminiIstemcisi::HIZ_SINIRI_DENEMESI, http.istekler.size
  end

  def test_hiz_siniri_jev_istemcisinde_de_ele_alinir
    http = SahteHttp.new([
                           SahteYanit.new(body: { "error" => { "code" => "too_many_requests", "message" => "retry in 2s" } },
                                          code: "429", basarili: false),
                           SahteYanit.new(body: { "answers" => { "atama" => { "choice" => "a", "probabilities" => { "a" => 1.0 } } } })
                         ])
    beklemeler = []

    karar = Dagitim::JevIstemcisi.new(anahtar: "k", http: http, bekle: ->(s) { beklemeler << s })
                                 .sec(soru: "s", durum: {}, secenekler: SECENEKLER)

    assert_equal :a, karar.kazanan
    assert_equal [3], beklemeler
  end

  def test_hiz_siniri_kararhatasinin_alt_turudur
    assert_operator Dagitim::HizSiniri, :<, Dagitim::KararHatasi
  end

  # Hız sınırı beklemesi karar süresine SAYILMAZ. Aksi hâlde ölçüm tablosu
  # "karar modeli metin üretmekten yavaş" gibi yanlış bir sonuç verir.
  def test_hiz_siniri_beklemesi_karar_suresine_eklenmez
    sinir = SahteYanit.new(body: { "error" => { "code" => "too_many_requests", "message" => "retry in 1s" } },
                           code: "429", basarili: false)
    basarili = SahteYanit.new(body: gemini_govde(secim: :a, olasiliklar: { a: 1.0 }))
    # Gerçek sleep yerine 5 saniyelik bir bekleme taklit edilir.
    bekleyen = ->(_s) { sleep(0.25) }
    http = SahteHttp.new([sinir, basarili])

    karar = Dagitim::GeminiIstemcisi.new(anahtar: "k", http: http, bekle: bekleyen)
                                    .sec(soru: "s", durum: {}, secenekler: SECENEKLER)

    refute_nil karar.gecikme_ms
    assert_operator karar.gecikme_ms, :<, 250,
                    "250 ms beklendi; gecikme yalnızca HTTP çağrısını kapsamalı"
  end

  def test_gecikme_basarili_cagrida_raporlanir
    http = SahteHttp.new([SahteYanit.new(body: gemini_govde(secim: :a, olasiliklar: { a: 1.0 }))])
    istemci = Dagitim::GeminiIstemcisi.new(anahtar: "k", http: http)

    karar = istemci.sec(soru: "s", durum: {}, secenekler: SECENEKLER)

    assert_equal karar.gecikme_ms, istemci.son_gecikme_ms
    assert_operator karar.gecikme_ms, :>=, 0
  end

  def test_jev_istemcisi_de_gecikme_raporlar
    http = SahteHttp.new([SahteYanit.new(
      body: { "answers" => { "atama" => { "choice" => "a", "probabilities" => { "a" => 1.0 } } } }
    )])

    karar = Dagitim::JevIstemcisi.new(anahtar: "k", http: http)
                                 .sec(soru: "s", durum: {}, secenekler: SECENEKLER)

    refute_nil karar.gecikme_ms
  end

  class HataliHttp
    attr_reader :deneme

    def initialize(hata)
      @hata = hata
      @deneme = 0
    end

    def request(_istek)
      @deneme += 1
      raise @hata
    end
  end
end
