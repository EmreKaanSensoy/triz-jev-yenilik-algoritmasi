# frozen_string_literal: true

require_relative "test_helper"

# Çelişki matrisi ve TRIZ kataloğu — determinist, ağsız.
class TestCatalog < Minitest::Test
  def test_altshuller_39_parametre_ve_40_ilke_tanimli
    assert_equal 39, Yenilik::Catalog::TRIZ_PARAMETERS.size
    assert_equal 40, Yenilik::Catalog::TRIZ_PRINCIPLES.size
    assert_equal (1..39).to_a, Yenilik::Catalog::TRIZ_PARAMETERS.map(&:id)
    assert_equal (1..40).to_a, Yenilik::Catalog::TRIZ_PRINCIPLES.map(&:id)
  end

  def test_her_parametre_ve_ilke_yazilim_yorumu_tasir
    Yenilik::Catalog::TRIZ_PARAMETERS.each do |parameter|
      refute_empty parameter.software, "##{parameter.id} parametresinin yazılım yorumu boş"
    end
    Yenilik::Catalog::TRIZ_PRINCIPLES.each do |principle|
      refute_empty principle.software, "##{principle.id} ilkesinin yazılım yorumu boş"
    end
  end

  def test_her_problem_gecerli_bir_triz_parametresine_baglidir
    Yenilik::Catalog::PROBLEMS.each do |problem|
      parameter = Yenilik::Catalog.parameter(problem.parameter_id)

      assert_includes 1..39, parameter.id
      refute_nil parameter.name
    end
  end

  def test_problem_anahtarlari_tekildir
    keys = Yenilik::Catalog::PROBLEMS.map(&:key)

    assert_equal keys.uniq, keys
  end

  def test_matris_hucresi_ilke_nesneleri_dondurur
    principles = Yenilik::Catalog.principles_for(:latency, :memory)

    refute_empty principles
    assert principles.all? { |principle| principle.is_a?(Yenilik::Catalog::Principle) }
    # Hız (9) x Bellek (26) hücresi: önbelleği önden ısıtma (İlke 10) başta.
    assert_equal 10, principles.first.id
  end

  def test_matris_simetrik_hucreyi_de_bulur
    forward = Yenilik::Catalog.principles_for(:latency, :cost)
    backward = Yenilik::Catalog.principles_for(:cost, :latency)

    refute_empty forward
    refute_empty backward
    assert Yenilik::Catalog.matrix_cell_defined?(:latency, :cost)
  end

  def test_tanimsiz_hucrede_genel_ilke_setine_dusulur
    # security (31) x onboarding (33) tersi tanımlı; tanımsız bir çift arayalım.
    undefined_pair = nil
    Yenilik::Catalog::PROBLEMS.each do |first|
      Yenilik::Catalog::PROBLEMS.each do |second|
        next if first.key == second.key
        next if Yenilik::Catalog.matrix_cell_defined?(first.key, second.key)

        undefined_pair = [first.key, second.key]
        break
      end
      break if undefined_pair
    end

    refute_nil undefined_pair, "tanımsız hücre bulunamadı"
    principles = Yenilik::Catalog.principles_for(*undefined_pair)

    assert_equal Yenilik::Catalog::FALLBACK_PRINCIPLE_IDS, principles.map(&:id)
  end

  def test_matristeki_tum_ilke_numaralari_1_40_araligindadir
    Yenilik::Catalog::MATRIX.each do |(improving, degrading), ids|
      assert_includes 1..39, improving
      assert_includes 1..39, degrading
      refute_empty ids, "[#{improving}, #{degrading}] hücresi boş"
      ids.each do |id|
        assert_includes 1..40, id, "[#{improving}, #{degrading}] hücresinde geçersiz ilke: #{id}"
      end
      assert_equal ids.uniq, ids, "[#{improving}, #{degrading}] hücresinde tekrar var"
    end
  end

  def test_matris_kendisiyle_celisen_hucre_icermez
    self_cells = Yenilik::Catalog::MATRIX.keys.select { |improving, degrading| improving == degrading }

    assert_empty self_cells, "bir parametre kendisiyle çelişemez"
  end

  def test_senaryolarin_tum_problem_anahtarlari_havuzda_var
    Yenilik::Catalog::SCENARIOS.each do |scenario|
      (scenario.problem_keys + scenario.degrade_keys).each do |key|
        assert Yenilik::Catalog::PROBLEMS_BY_KEY.key?(key),
               "#{scenario.key} senaryosunda bilinmeyen problem: #{key}"
      end
      assert_equal 5, scenario.problem_keys.size, "#{scenario.key}: 5 güçlü aday beklenir"
    end
  end

  def test_her_senaryo_kombinasyonu_cozum_adayi_uretebilir
    Yenilik::Catalog::SCENARIOS.each do |scenario|
      scenario.problem_keys.each do |improving|
        scenario.degrade_keys.reject { |key| key == improving }.each do |degrading|
          principles = Yenilik::Catalog.principles_for(improving, degrading)

          assert_operator principles.size, :>=, 3,
                          "#{improving} x #{degrading} için yeterli çözüm adayı yok"
        end
      end
    end
  end

  def test_bilinmeyen_anahtar_sessizce_nil_donmez
    assert_raises(KeyError) { Yenilik::Catalog.problem(:boyle_bir_problem_yok) }
    assert_raises(KeyError) { Yenilik::Catalog.parameter(99) }
    assert_raises(KeyError) { Yenilik::Catalog.principle(99) }
  end
end
