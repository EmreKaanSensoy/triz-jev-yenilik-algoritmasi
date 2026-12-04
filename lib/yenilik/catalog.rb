# frozen_string_literal: true

module Yenilik
  # Altshuller TRIZ verisi + yazılım mühendisliği uyarlaması.
  #
  # Katman ayrımı (önemli):
  #   * TRIZ_PARAMETERS ve TRIZ_PRINCIPLES  -> Altshuller'in klasik 39 mühendislik
  #     parametresi ve 40 yenilik ilkesi. İsimler literatürden, parantez içindeki
  #     :software yorumu bizim yazılım mühendisliği okumamızdır.
  #   * MATRIX -> Altshuller'in 39x39 çelişki matrisinin BİREBİR kopyası DEĞİLDİR.
  #     Bu derste ele aldığımız yazılım çelişkileri için kürasyonu yapılmış,
  #     determinist bir alt kümedir. Hücreler ilke numaralarını taşır.
  module Catalog
    Parameter = Data.define(:id, :name, :software)
    Principle = Data.define(:id, :name, :software)
    Problem   = Data.define(:key, :title, :detail, :parameter_id)
    Scenario  = Data.define(:key, :title, :domain, :intent_hint, :problem_keys, :degrade_keys)

    # --- Altshuller'in 39 mühendislik parametresi -----------------------------
    TRIZ_PARAMETERS = [
      Parameter.new(id: 1,  name: "Hareketli nesnenin ağırlığı",        software: "Dağıtılan artefaktın boyutu (bundle, imaj)"),
      Parameter.new(id: 2,  name: "Sabit nesnenin ağırlığı",            software: "Sunucu tarafı kurulum ağırlığı"),
      Parameter.new(id: 3,  name: "Hareketli nesnenin uzunluğu",        software: "Çağrı zincirinin uzunluğu (hop sayısı)"),
      Parameter.new(id: 4,  name: "Sabit nesnenin uzunluğu",            software: "Şema/sözleşme uzunluğu"),
      Parameter.new(id: 5,  name: "Hareketli nesnenin alanı",           software: "Saldırı yüzeyi / API yüzeyi"),
      Parameter.new(id: 6,  name: "Sabit nesnenin alanı",               software: "Altyapı ayak izi"),
      Parameter.new(id: 7,  name: "Hareketli nesnenin hacmi",           software: "Taşınan veri hacmi (payload)"),
      Parameter.new(id: 8,  name: "Sabit nesnenin hacmi",               software: "Depolanan veri hacmi"),
      Parameter.new(id: 9,  name: "Hız",                                software: "Gecikme (latency), yanıt süresi"),
      Parameter.new(id: 10, name: "Kuvvet",                             software: "Uygulanan iş yükü / istek basıncı"),
      Parameter.new(id: 11, name: "Gerilim, basınç",                    software: "Sırt sırta yük, backpressure"),
      Parameter.new(id: 12, name: "Şekil",                              software: "Mimari topoloji"),
      Parameter.new(id: 13, name: "Nesnenin kararlılığı",               software: "Durum tutarlılığı, idempotentlik"),
      Parameter.new(id: 14, name: "Dayanıklılık (mukavemet)",           software: "Hata toleransı"),
      Parameter.new(id: 15, name: "Hareketli nesnenin dayanma süresi",  software: "Sürüm/oturum ömrü"),
      Parameter.new(id: 16, name: "Sabit nesnenin dayanma süresi",      software: "Veri saklama ömrü"),
      Parameter.new(id: 17, name: "Sıcaklık",                           software: "Sıcak yol / sistem yük sıcaklığı"),
      Parameter.new(id: 18, name: "Aydınlatma şiddeti",                 software: "Görünürlük, izlenebilirlik parlaklığı"),
      Parameter.new(id: 19, name: "Hareketli nesnenin enerjisi",        software: "İstek başına işlem gücü"),
      Parameter.new(id: 20, name: "Sabit nesnenin enerjisi",            software: "Boşta duran kaynak tüketimi"),
      Parameter.new(id: 21, name: "Güç",                                software: "Birim zamanda yapılan iş (işlem gücü)"),
      Parameter.new(id: 22, name: "Enerji kaybı",                       software: "Boşa giden hesap/token, bulut maliyeti"),
      Parameter.new(id: 23, name: "Madde kaybı",                        software: "Veri kaybı, düşen istek"),
      Parameter.new(id: 24, name: "Bilgi kaybı",                        software: "Bayat durum (stale state), kayıp bağlam"),
      Parameter.new(id: 25, name: "Zaman kaybı",                        software: "Bekleme, darboğaz, kuyrukta geçen süre"),
      Parameter.new(id: 26, name: "Madde miktarı",                      software: "Bellek, disk, kaynak miktarı"),
      Parameter.new(id: 27, name: "Güvenilirlik",                       software: "Güvenilirlik, kısmi arızaya dayanma"),
      Parameter.new(id: 28, name: "Ölçüm doğruluğu",                    software: "Karar/sınıflandırma doğruluğu, kalibrasyon"),
      Parameter.new(id: 29, name: "Üretim hassasiyeti",                 software: "Dağıtım tekrarlanabilirliği"),
      Parameter.new(id: 30, name: "Nesneye etki eden zararlı faktörler", software: "Dış bağımlılık, tedarik zinciri riski"),
      Parameter.new(id: 31, name: "Nesnenin ürettiği zararlı etkiler",  software: "Güvenlik açığı, veri sızması"),
      Parameter.new(id: 32, name: "Üretilebilirlik",                    software: "Geliştirme/derleme kolaylığı"),
      Parameter.new(id: 33, name: "Kullanım kolaylığı",                 software: "Geliştirici deneyimi, sisteme hakimiyet"),
      Parameter.new(id: 34, name: "Onarılabilirlik",                    software: "Geri alınabilirlik, kurtarma (rollback)"),
      Parameter.new(id: 35, name: "Uyarlanabilirlik",                   software: "Esneklik, yeni gereksinime uyum"),
      Parameter.new(id: 36, name: "Cihazın karmaşıklığı",               software: "Mimari karmaşıklık, teknik borç"),
      Parameter.new(id: 37, name: "Kontrol ve ölçmenin karmaşıklığı",   software: "Kök neden analizi, kod inceleme zorluğu"),
      Parameter.new(id: 38, name: "Otomasyon seviyesi",                 software: "Otomasyon, insan müdahalesi ihtiyacı"),
      Parameter.new(id: 39, name: "Verimlilik (üretkenlik)",            software: "Verim (throughput), ekip üretkenliği")
    ].freeze

    PARAMETERS_BY_ID = TRIZ_PARAMETERS.to_h { |param| [param.id, param] }.freeze

    # --- Altshuller'in 40 yenilik ilkesi --------------------------------------
    TRIZ_PRINCIPLES = [
      Principle.new(id: 1,  name: "Bölümleme",                      software: "Modülerleştirme, sharding, mikroservis"),
      Principle.new(id: 2,  name: "Ayırma / Çıkarma",               software: "Kritik olmayan işi sıcak yoldan çıkarma"),
      Principle.new(id: 3,  name: "Yerel kalite",                   software: "Sıcak yola özel optimizasyon, katmanlı depolama"),
      Principle.new(id: 4,  name: "Asimetri",                       software: "Okuma/yazma yollarını asimetrik kurma (CQRS)"),
      Principle.new(id: 5,  name: "Birleştirme",                    software: "Toplu işlem (batching), istek birleştirme"),
      Principle.new(id: 6,  name: "Çok işlevlilik",                 software: "Tek bileşenin çok görevi üstlenmesi"),
      Principle.new(id: 7,  name: "İç içe yerleştirme",             software: "Katmanlı önbellek (L1/L2), hiyerarşik yapı"),
      Principle.new(id: 8,  name: "Karşı ağırlık",                  software: "Dengeleyici kuvvet, yük dengeleme"),
      Principle.new(id: 9,  name: "Önceden karşı etki",             software: "Riski peşin dengeleme, kanarya dağıtım"),
      Principle.new(id: 10, name: "Önceden etki",                   software: "Önden hesaplama, önbelleği ısıtma, materialized view"),
      Principle.new(id: 11, name: "Önceden yastıklama",             software: "Devre kesici, yedek plan (fallback), feature flag"),
      Principle.new(id: 12, name: "Eş potansiyel",                  software: "Veriyi taşımadan hesabı veriye götürme"),
      Principle.new(id: 13, name: "Tersine çevirme",                software: "Push yerine pull, kontrolü tersine çevirme"),
      Principle.new(id: 14, name: "Küreselleştirme / eğrilik",      software: "Doğrusal akış yerine döngüsel/halka topoloji"),
      Principle.new(id: 15, name: "Dinamiklik",                     software: "Otomatik ölçekleme, adaptif limit"),
      Principle.new(id: 16, name: "Kısmi veya aşırı eylem",         software: "Kademeli doğrulama, örnekleme, yaklaşık cevap"),
      Principle.new(id: 17, name: "Başka boyuta geçiş",             software: "Paralelleştirme, eşzamanlılık ekseni"),
      Principle.new(id: 18, name: "Mekanik titreşim",               software: "Yoklama (polling) ritmi, nabız (heartbeat)"),
      Principle.new(id: 19, name: "Periyodik eylem",                software: "Zamanlanmış toplu iş, periyodik senkronizasyon"),
      Principle.new(id: 20, name: "Yararlı eylemin sürekliliği",    software: "Akış işleme (streaming), sürekli entegrasyon"),
      Principle.new(id: 21, name: "Aceleyle geçme",                 software: "Hızlı yol (fast path), zaman aşımıyla kısa kesme"),
      Principle.new(id: 22, name: "Zararlıyı yararlıya çevirme",    software: "Kaos mühendisliği, hatayı sinyale çevirme"),
      Principle.new(id: 23, name: "Geri besleme",                   software: "Telemetri ile kapalı döngü, kalibrasyon"),
      Principle.new(id: 24, name: "Aracı",                          software: "Kuyruk, broker, ağ geçidi (gateway), proxy"),
      Principle.new(id: 25, name: "Kendi kendine servis",           software: "Kendini onaran sistem, otomatik kurtarma"),
      Principle.new(id: 26, name: "Kopyalama",                      software: "Replika, okuma kopyası, gölge trafik"),
      Principle.new(id: 27, name: "Ucuz kısa ömürlü nesne",         software: "Spot makine, geçici (ephemeral) ortam"),
      Principle.new(id: 28, name: "Mekanik sistemin yerine geçme",  software: "Kural tabanlı mantık yerine System 1 karar modeli"),
      Principle.new(id: 29, name: "Pnömatik ve hidrolik",           software: "Esnek tampon, akış kontrolü (backpressure)"),
      Principle.new(id: 30, name: "Esnek kabuk ve ince zarlar",     software: "İnce arayüz katmanı, sidecar, adaptör"),
      Principle.new(id: 31, name: "Gözenekli malzeme",              software: "Seyrek veri yapıları, delikli önbellek"),
      Principle.new(id: 32, name: "Renk değişimi",                  software: "Görünürlük artırma, izleme etiketleri, iz (trace)"),
      Principle.new(id: 33, name: "Homojenlik",                     software: "Tek tipleştirme, standart şema ve araç zinciri"),
      Principle.new(id: 34, name: "Parçayı atma ve yenileme",       software: "Çöp toplama, kaynakları geri kazanma"),
      Principle.new(id: 35, name: "Parametre değişimi",             software: "Yapılandırma/veri yapısı değişimi, ayar"),
      Principle.new(id: 36, name: "Faz geçişleri",                  software: "Senkron işten asenkron işe geçiş"),
      Principle.new(id: 37, name: "Isıl genleşme",                  software: "Yüke göre genleşen kaynak havuzu"),
      Principle.new(id: 38, name: "Güçlü oksitleyiciler",           software: "Yük testi, saldırı simülasyonu ile hızlandırma"),
      Principle.new(id: 39, name: "Durgun ortam",                   software: "İzole sanal alan (sandbox), karantina"),
      Principle.new(id: 40, name: "Kompozit malzemeler",            software: "Hibrit mimari (System 1 + System 2 birlikte)")
    ].freeze

    PRINCIPLES_BY_ID = TRIZ_PRINCIPLES.to_h { |principle| [principle.id, principle] }.freeze

    # --- Yazılım mühendisliği problem havuzu ---------------------------------
    PROBLEMS = [
      Problem.new(key: :latency,           parameter_id: 9,
                  title: "Yanıt süresi (p95 gecikme) çok yüksek",
                  detail: "Kullanıcı isteği uçtan uca saniyeler sürüyor; sıcak yol yavaş."),
      Problem.new(key: :throughput,        parameter_id: 39,
                  title: "Verim düşük: eşzamanlı yük altında sistem yetişemiyor",
                  detail: "Saniyedeki istek sayısı arttığında kuyruk büyüyor, iş birikiyor."),
      Problem.new(key: :memory,            parameter_id: 26,
                  title: "Bellek ve kaynak tüketimi sınırları zorluyor",
                  detail: "Süreçler bellek limitine dayanıyor, kaynak miktarı yetersiz."),
      Problem.new(key: :cost,              parameter_id: 22,
                  title: "Bulut ve token maliyeti sürdürülemez",
                  detail: "Her istek için harcanan hesap gücü ve token bütçeyi aşıyor."),
      Problem.new(key: :reliability,       parameter_id: 27,
                  title: "Kısmi arızalarda güvenilirlik düşük",
                  detail: "Tek bir alt servis düştüğünde tüm akış çöküyor."),
      Problem.new(key: :stale_state,       parameter_id: 24,
                  title: "Bayat durum (stale state) sessiz hatalara yol açıyor",
                  detail: "Sistem eski bilgiyle karar veriyor; hata gürültüsüz, bu yüzden tehlikeli."),
      Problem.new(key: :review_bottleneck, parameter_id: 25,
                  title: "Kod inceleme (code review) darboğazı",
                  detail: "AI ile günde binlerce satır üretiliyor; inceleme kapasitesi yetişemiyor."),
      Problem.new(key: :tech_debt,         parameter_id: 36,
                  title: "Teknik borç ve mimari karmaşıklık",
                  detail: "Kod tekrarı ve birikmiş borç her değişikliği pahalılaştırıyor."),
      Problem.new(key: :observability,     parameter_id: 37,
                  title: "Ölçme ve kök neden analizi çok zor",
                  detail: "Hata olduğunda nerede olduğunu ölçemiyoruz; kontrol karmaşık."),
      Problem.new(key: :dependency_risk,   parameter_id: 30,
                  title: "Dış bağımlılık ve tedarik zinciri riski",
                  detail: "Kütüphane/sağlayıcı değişince sistem dışarıdan kırılıyor."),
      Problem.new(key: :security,          parameter_id: 31,
                  title: "Güvenlik açığı ve veri sızma riski",
                  detail: "Sistem çevresine zarar verebilecek açıklar taşıyor."),
      Problem.new(key: :deploy_risk,       parameter_id: 34,
                  title: "Dağıtım riski: değişiklik geri alınamıyor",
                  detail: "Hatalı sürümden dönmek saatler alıyor, kurtarma yolu zayıf."),
      Problem.new(key: :onboarding,        parameter_id: 33,
                  title: "Sisteme hakimiyet kaybı (geliştirici deneyimi)",
                  detail: "Ekip ve ajanlar kodun ne yaptığını anlamadan değiştiriyor."),
      Problem.new(key: :accuracy,          parameter_id: 28,
                  title: "Karar/sınıflandırma doğruluğu yetersiz",
                  detail: "Model ya da kural kümesi yanlış etiketliyor, kalibrasyon bozuk."),
      Problem.new(key: :automation,        parameter_id: 38,
                  title: "Otomasyon seviyesi düşük, manuel adımlar var",
                  detail: "Akışın ortasında insan beklenmesi her şeyi yavaşlatıyor.")
    ].freeze

    PROBLEMS_BY_KEY = PROBLEMS.to_h { |problem| [problem.key, problem] }.freeze

    # --- Senaryolar (oyunlaştırma turları) -----------------------------------
    SCENARIOS = [
      Scenario.new(
        key: :backend,
        title: "Backend / Platform Mühendisliği",
        domain: "Yüksek trafikli e-ticaret API'si",
        intent_hint: "Örnek: \"Sepet servisimiz kampanya saatinde 4 saniyede yanıt veriyor.\"",
        problem_keys: %i[latency throughput memory cost reliability],
        degrade_keys: %i[memory cost tech_debt stale_state observability]
      ),
      Scenario.new(
        key: :ai_team,
        title: "AI Destekli Yazılım Ekibi",
        domain: "Günde 10.000 satır kod üreten ajan destekli ekip",
        intent_hint: "Örnek: \"AI ile günde 10.000 satır kod üretiyoruz, code review darboğaz oldu.\"",
        problem_keys: %i[review_bottleneck tech_debt onboarding accuracy automation],
        degrade_keys: %i[accuracy security onboarding cost observability]
      ),
      Scenario.new(
        key: :realtime,
        title: "Gerçek Zamanlı Oyun / Simülasyon Sunucusu",
        domain: "Çok oyunculu gerçek zamanlı oyun sunucusu",
        intent_hint: "Örnek: \"Oyuncular ışınlanıyor (rubber-banding), tick süresi kaçıyor.\"",
        problem_keys: %i[latency stale_state reliability memory deploy_risk],
        degrade_keys: %i[cost memory accuracy tech_debt deploy_risk]
      )
    ].freeze

    SCENARIOS_BY_KEY = SCENARIOS.to_h { |scenario| [scenario.key, scenario] }.freeze

    # --- Çelişki matrisi (determinist, yazılım uyarlaması) -------------------
    # Anahtar: [iyileştirilen parametre id, bozulan parametre id]
    # Değer:   TRIZ ilke id'leri (öneri sırası anlamlıdır)
    MATRIX = {
      # Hız (9) iyileştirilirken...
      [9,  26] => [10, 7, 3, 16],      # ...bellek bozulur
      [9,  22] => [21, 10, 16, 5],     # ...maliyet bozulur
      [9,  36] => [1, 3, 10, 24],      # ...karmaşıklık artar
      [9,  24] => [23, 10, 13, 32],    # ...bayat durum riski doğar
      [9,  37] => [32, 23, 16, 10],    # ...ölçme zorlaşır
      [9,  28] => [16, 23, 40, 21],    # ...doğruluk bozulur
      # Verim (39) iyileştirilirken...
      [39, 26] => [5, 17, 29, 34],
      [39, 22] => [5, 27, 15, 19],
      [39, 36] => [1, 24, 36, 33],
      [39, 24] => [23, 19, 13, 26],
      [39, 37] => [32, 23, 33, 20],
      # Bellek (26) iyileştirilirken...
      [26, 22] => [34, 27, 31, 3],
      [26,  9] => [3, 7, 31, 16],
      [26, 36] => [1, 33, 34, 30],
      [26, 28] => [16, 31, 23, 40],
      [26, 25] => [10, 34, 19, 5],
      # Maliyet / enerji kaybı (22) iyileştirilirken...
      [22, 26] => [27, 34, 5, 31],
      [22,  9] => [21, 16, 10, 5],
      [22, 28] => [40, 16, 23, 28],
      [22, 36] => [33, 1, 28, 6],
      [22, 37] => [23, 32, 33, 16],
      # Güvenilirlik (27) iyileştirilirken...
      [27, 22] => [11, 26, 16, 27],
      [27, 26] => [11, 2, 30, 25],
      [27, 36] => [11, 1, 25, 33],
      [27, 24] => [23, 13, 19, 26],
      [27, 34] => [11, 25, 9, 26],
      [27, 28] => [23, 11, 40, 16],
      # Bayat durum / bilgi kaybı (24) iyileştirilirken...
      [24, 22] => [19, 23, 26, 16],
      [24,  9] => [13, 10, 20, 23],
      [24, 26] => [19, 13, 31, 34],
      [24, 36] => [13, 33, 23, 1],
      [24, 28] => [23, 19, 13, 40],
      [24, 34] => [9, 11, 23, 26],
      # Zaman kaybı / darboğaz (25) iyileştirilirken...
      [25, 28] => [16, 28, 23, 40],    # kademeli doğrulama vs. doğruluk
      [25, 31] => [16, 39, 11, 28],    # hız vs. güvenlik
      [25, 33] => [1, 33, 23, 6],
      [25, 22] => [28, 16, 5, 27],
      [25, 37] => [32, 23, 28, 16],
      [25, 36] => [1, 28, 24, 33],
      # Teknik borç / karmaşıklık (36) iyileştirilirken...
      [36, 28] => [33, 23, 1, 40],
      [36, 30] => [30, 24, 39, 2],     # kütüphane ekleyince dışa bağımlılık
      [36, 33] => [33, 1, 6, 30],
      [36, 22] => [1, 33, 2, 27],
      [36, 25] => [1, 10, 24, 33],
      [36, 26] => [1, 2, 34, 30],
      # Hakimiyet / geliştirici deneyimi (33) iyileştirilirken...
      [33, 36] => [33, 1, 30, 6],
      [33, 28] => [33, 23, 16, 32],
      [33, 25] => [10, 33, 1, 20],
      [33, 22] => [33, 27, 2, 6],
      [33, 30] => [30, 33, 39, 24],
      # Doğruluk / kalibrasyon (28) iyileştirilirken...
      [28, 22] => [40, 16, 23, 28],
      [28,  9] => [40, 21, 16, 10],
      [28, 36] => [23, 33, 40, 1],
      [28, 25] => [16, 28, 5, 19],
      [28, 30] => [23, 11, 39, 24],
      [28, 24] => [23, 19, 13, 32],
      # Otomasyon (38) iyileştirilirken...
      [38, 28] => [28, 23, 16, 11],
      [38, 27] => [11, 23, 25, 9],
      [38, 36] => [28, 1, 33, 6],
      [38, 22] => [28, 27, 16, 5],
      [38, 37] => [32, 23, 28, 33],
      [38, 33] => [33, 28, 23, 6],
      # Güvenlik (31) iyileştirilirken...
      [31, 25] => [39, 11, 16, 28],
      [31,  9] => [39, 21, 11, 16],
      [31, 33] => [39, 30, 33, 11],
      [31, 36] => [39, 1, 30, 11],
      [31, 22] => [39, 16, 11, 27],
      # Dağıtım riski / onarılabilirlik (34) iyileştirilirken...
      [34, 22] => [9, 27, 11, 26],
      [34, 25] => [9, 10, 19, 1],
      [34, 36] => [1, 9, 33, 11],
      [34, 28] => [9, 23, 26, 11],
      [34, 26] => [27, 34, 9, 1],
      # Dış bağımlılık riski (30) iyileştirilirken...
      [30, 36] => [30, 24, 2, 39],
      [30, 22] => [2, 30, 27, 11],
      [30, 25] => [24, 30, 11, 10],
      # Ölçme / izlenebilirlik (37) iyileştirilirken...
      [37, 22] => [32, 23, 16, 27],
      [37,  9] => [32, 21, 16, 23],
      [37, 36] => [32, 33, 1, 23],
      [37, 26] => [32, 31, 16, 34]
    }.freeze

    # Matriste hücre yoksa kullanılan genel yazılım mühendisliği önerisi.
    FALLBACK_PRINCIPLE_IDS = [1, 23, 24, 11].freeze

    module_function

    def parameter(id)
      PARAMETERS_BY_ID.fetch(id)
    end

    def principle(id)
      PRINCIPLES_BY_ID.fetch(id)
    end

    def problem(key)
      PROBLEMS_BY_KEY.fetch(key)
    end

    def scenario(key)
      SCENARIOS_BY_KEY.fetch(key)
    end

    # Bir problem anahtarının TRIZ parametresini döndürür.
    def parameter_for_problem(key)
      parameter(problem(key).parameter_id)
    end

    # Çelişki hücresi: iyileştirilen x bozulan -> ilke listesi.
    # Hücre tanımlı değilse simetriği, o da yoksa FALLBACK denenir.
    def principles_for(improving_key, degrading_key)
      improving = problem(improving_key).parameter_id
      degrading = problem(degrading_key).parameter_id
      ids = MATRIX[[improving, degrading]] ||
            MATRIX[[degrading, improving]] ||
            FALLBACK_PRINCIPLE_IDS
      ids.map { |id| principle(id) }
    end

    # Hücrenin matriste gerçekten tanımlı olup olmadığını söyler (karne notu için).
    def matrix_cell_defined?(improving_key, degrading_key)
      improving = problem(improving_key).parameter_id
      degrading = problem(degrading_key).parameter_id
      MATRIX.key?([improving, degrading]) || MATRIX.key?([degrading, improving])
    end
  end
end
