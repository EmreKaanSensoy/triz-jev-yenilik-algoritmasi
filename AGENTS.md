# AGENTS.md — Proje Kuralları

Bu dosya, bu repoda çalışan insan ve yapay zekâ ajanları için bağlayıcı kurallardır.
`CLAUDE.md` bu dosyaya sembolik bağdır; ikisi aynı içeriktir.

Proje: **Yazılım Mühendisliği için Yenilik Algoritması**
Ders: YZM-A615 Yapay Zekâ Ajanları ve Çok Modlu Sistemler — Ödev 9
Eksen: TRIZ (Altshuller) x System 1 Karar Modeli (TypeSafe Jev)

## Çalıştırma ve test komutları

```bash
ruby yenilik.rb                  # gerçek karar modeliyle (GEMINI_API_KEY veya OPENROUTER_API_KEY)
ruby yenilik.rb --saglayici=jev  # sağlayıcıyı zorla (gemini | jev)
ruby yenilik.rb --offline        # ağsız DEMO motoruyla (gerçek karar modeli DEĞİL)
ruby yenilik.rb --llm-kiyas      # karnede canlı System 1 / System 2 hız kıyası
ruby yenilik.rb --help           # tüm seçenekler

ruby test/run_all.rb             # tüm birim testleri (ağa çıkmaz)
rake test                        # aynısı rake ile
ruby -Ilib -Itest test/test_scoring.rb   # tek dosya
```

Ruby sürümü `.ruby-version` ile sabitlenmiştir: **3.4**. Yalnızca standart kütüphane
kullanılır (`net/http`, `uri`, `json`, `minitest`). Gem bağımlılığı eklenmez;
TRIZ'in kendi diliyle: kod tekrarını azaltmak için kütüphane eklemek **dışa
bağımlılık** (TRIZ #30) üretir, bu ödevde o bedel ödenmez.

## Sır yönetimi — ihlali tek başına projeyi sıfırlar

* API anahtarı **asla** koda, teste, sabit bir dosyaya veya git geçmişine yazılmaz.
* Her sağlayıcının anahtarı tek yerden okunur:
  `ENV.fetch("GEMINI_API_KEY")` (`lib/yenilik/gemini_decision_client.rb`),
  `ENV.fetch("OPENROUTER_API_KEY")` (`lib/yenilik/decision_client.rb`).
* Ücretsiz katman (Gemini) varsayılan tercihtir; ödev için kimseden para harcaması istenmez.
* Anahtar yokken program **sessizce demoya düşmez**; durur ve nasıl tanımlanacağını söyler.
* `.env` ve `*.key` `.gitignore` içindedir. Commit öncesi `git diff` ile `sk-or-` araması yapılır.

```powershell
$env:GEMINI_API_KEY="..."             # ücretsiz: https://aistudio.google.com/apikey
$env:OPENROUTER_API_KEY="sk-or-..."   # TypeSafe Jev (kredi gerekir)
```
```bash
export GEMINI_API_KEY="..."
export OPENROUTER_API_KEY="sk-or-..."
```

## Ruby disiplini (16 Kasım'dan beri işlenen alışkanlıklar)

* **Sessiz nil tuzağı yok.** Hash erişimi `fetch` (varsayılanlı ya da `KeyError`),
  iç içe erişim `dig`, opsiyonel zincir `&.` ile yapılır. `Catalog.problem(:yok)`
  `nil` dönmez, `KeyError` yükseltir.
* **Symbol vs. String ayrımı sınırda yapılır.** API'den gelen JSON String
  anahtarlıdır ve o hâliyle yalnızca `DecisionClient` içinde dolaşır. Sınırı
  geçerken `to_sym` ile tiplenir; `Choice`'tan itibaren her şey Symbol anahtarlıdır.
  İki stil aynı hash'te asla karıştırılmaz.
* **Enumerable ve bloklar.** `sort_by`, `max_by`, `select`, `sum`, `to_h`,
  `each_with_index`, `transform_values` kullanılır; elle indeks döngüsü yazılmaz.
* **Monkey patch YASAK.** Çekirdek sınıflar (`String`, `Hash`, `Integer`…) açılmaz.
* **`method_missing` YASAK.** Dinamik çağrı yakalama yoktur; arayüzler açıkça yazılır.
* Değer nesneleri `Data.define` ile kurulur ve dondurulmuş sayılır (mutasyon yok).
* Her dosyada `# frozen_string_literal: true`.
* İsimlendirme ve yorumlar Türkçedir; TRIZ/alan terimleri parantezle İngilizce verilir.

## Mimari sözleşmeler

| Dosya | Sorumluluk |
|---|---|
| `yenilik.rb` | Yalnızca giriş noktası; iş mantığı barındırmaz. |
| `lib/yenilik/catalog.rb` | TRIZ 39 parametre, 40 ilke, problem havuzu, çelişki matrisi, senaryolar. Saf veri + saf fonksiyon. |
| `lib/yenilik/decision_client.rb` | TypeSafe Jev — OpenRouter Decisions API (System 1). |
| `lib/yenilik/gemini_decision_client.rb` | Gemini Decision 1 — Gemini Decisions API (System 1, ücretsiz katman). |
| `lib/yenilik/offline_engine.rb` | Ağsız DEMO motoru. **Gerçek karar modeli değildir.** |
| `lib/yenilik/llm_baseline.rb` | Opsiyonel System 2 (generative) **süre** ölçümü. Kararı etkilemez. |
| `lib/yenilik/scoring.rb` | Ceza puanı, kalibrasyon, seviye, rozet. Saf fonksiyonlar — testin kalbi. |
| `lib/yenilik/report_card.rb` | Karne basımı. Sunum mantığı burada kalır. |
| `lib/yenilik/game.rb` | 4 adımlı akış; kullanıcı ve model paralel karar verir. |
| `lib/yenilik/cli.rb` | Argüman çözümü, tur döngüsü, hata mesajları. |

### Değiştirilemez davranışlar

0. **Sağlayıcılar aynı arayüzü sunar:** `name`, `model`, `offline?`, `choose`,
   `choose_with_severity`. Yeni bir sağlayıcı eklenirse bu beşini uygular ve
   `Choice` döndürür; `Game` ve `Scoring` sağlayıcıyı bilmez.
1. **Karar modeli metin üretmez.** Yalnızca kapalı seçenek kümesinden seçer ve her
   aday için olasılık döndürür. Serbest metin üreten bir çağrı karar yolunda kullanılmaz.
   (`LlmBaseline` istisnadır ve yalnızca süre ölçer; çıktısı okunmaz, karara girmez.)
2. **Her seçenek kümesinde `none` bulunur.** Fail-closed: doğru cevap kümede yoksa
   model "hiçbiri" diyebilir, kullanıcı da diyebilir. Karne bunu uyarı olarak basar.
3. **`refusal` cevabı cevapsızdır.** Ceza yazılmaz, adım insana devredilir.
4. **Kullanıcı ile model birbirini görmez.** Model çağrısı `Thread` içinde, kullanıcı
   seçimi yapılmadan ÖNCE başlar; modelin `state`'ine kullanıcının seçimi konmaz.
5. **`rand` kullanılmaz.** Ne karar üretiminde ne demo motorunda. Demo motoru
   determinist (anahtar kelime + sıra önceliği + softmax); aynı girdi aynı dağılım.
6. **Matris satırını kullanıcının seçimi açar.** Kararın bedelini insan öder.
   Kullanıcı "hiçbiri" derse modelin en güçlü adayı devreye girer ve karne bunu yazar.

## Test kuralları

* Minitest, `test/test_*.rb`. Testler **ağa çıkmaz**: `FakeHttp`/`FakeResponse`
  (bkz. `test/test_helper.rb`) ile `Net::HTTP` yerine sahte taşıyıcı verilir.
* Yeni bir puanlama kuralı veya matris hücresi eklenirse testi aynı commit'te gelir.
* Testler yeşil olmadan commit atılmaz. Kırmızı test = 0 puan.
* Test adları Türkçe ve davranış anlatır (`test_modelle_ayni_secim_sifir_ceza_alir`).

## Kaynakça disiplini

README'deki her iddia doğrulanabilir bir URL taşır. Kaynağı olmayan cümle yazılmaz;
bir iddia yalnızca şirketin kendi beyanıysa README'de **"şirket beyanı"** olarak
etiketlenir. Tahmin, README'de olgu gibi sunulmaz.

## Atıf

TRIZ + Jev birleşimi fikri YZM-A615 dersinde Dr. Nurettin Şenyer tarafından
ortaya konmuştur; bu depo dışında kullanıldığında atıf yapılır.
