# frozen_string_literal: true

require "test_helper"

class SahteModelTesti < Minitest::Test
  include TestFabrikasi

  def test_gercek_karar_modeli_olmadigini_soyler
    model = Dagitim::SahteModel.new

    assert_predicate model, :cevrimdisi?
    assert_match(/gerçek karar modeli değil/i, model.ad)
  end

  def test_gercek_istemcilerle_ayni_ordek
    mesajlar = %i[ad cevrimdisi? model sec sec_ve_aciliyet]
    mesajlar.each { assert_respond_to Dagitim::SahteModel.new, it }
  end

  def test_determinist_ayni_durum_ayni_dagilim
    model = Dagitim::SahteModel.new
    durum = { adaylar: [{ kurye: "Kurye B" }, { kurye: "Kurye A" }] }
    secenekler = { a: "A", b: "B", hicbiri: "H" }

    bir = model.sec(soru: "s", durum:, secenekler:)
    iki = model.sec(soru: "s", durum:, secenekler:)

    assert_equal bir.dagilim, iki.dagilim
  end

  def test_aday_sirasina_saygi_duyar
    model = Dagitim::SahteModel.new
    durum = { adaylar: [{ kurye: "Kurye C" }, { kurye: "Kurye A" }] }

    karar = model.sec(soru: "s", durum:, secenekler: { a: "A", c: "C", hicbiri: "H" })

    assert_equal :c, karar.kazanan
    assert_operator karar.olasilik(:c), :>, karar.olasilik(:a)
  end

  def test_dagilim_toplami_bire_yakin
    model = Dagitim::SahteModel.new
    durum = { adaylar: %w[A B C].map { { kurye: "Kurye #{it}" } } }

    toplam = model.sec(soru: "s", durum:, secenekler: { a: "", b: "", c: "", hicbiri: "" })
                  .dagilim.values.sum

    assert_in_delta 1.0, toplam, 0.01
  end

  def test_hazir_yanit_listesi_sirayla_doner
    model = Dagitim::SahteModel.new(yanitlar: [
                                      { tip: :secim, kazanan: :a, olasiliklar: { a: 1.0 } },
                                      { tip: :ret }
                                    ])

    assert_equal :a, model.sec(soru: "s", durum: {}, secenekler: { a: "" }).kazanan
    assert_predicate model.sec(soru: "s", durum: {}, secenekler: { a: "" }), :reddedildi?
  end

  def test_aday_yoksa_esit_dagilim_verir
    karar = Dagitim::SahteModel.new.sec(soru: "s", durum: {}, secenekler: { a: "", b: "" })

    assert_in_delta 0.5, karar.olasilik(:a), 0.01
    assert_in_delta 0.5, karar.olasilik(:b), 0.01
  end
end
