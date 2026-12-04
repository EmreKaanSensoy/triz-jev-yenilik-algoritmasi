# Yazılım Mühendisliği için Yenilik Algoritması

**TRIZ (Altshuller) x System 1 Karar Modeli — terminalde oynanan bir yenilik algoritması**

İki karar modeli sağlayıcısı desteklenir: **Gemini Decision 1** (ücretsiz katman, kredi
kartı gerekmez) ve **TypeSafe Jev** (OpenRouter Decisions API, kredi gerekir).

> **Doğrulama durumu:** Gemini Decision 1 yolu canlı olarak koşulmuş ve doğrulanmıştır
> (bkz. [§4 örnek terminal çıktısı](#4-örnek-terminal-çıktısı) — gerçek bir koşudur).
> TypeSafe Jev yolu, OpenRouter'ın yayınlanmış Decisions API şemasına göre yazılmış ve
> şema uyumu birim testlerle doğrulanmıştır; kredi gerektirdiği için canlı koşulmamıştır.

Ders: YZM-A615 Yapay Zekâ Ajanları ve Çok Modlu Sistemler · Ödev 9
Ruby 3.4 · yalnızca standart kütüphane (`net/http`, `uri`, `json`, `minitest`)

Program bir yazılım mühendisliği problemini alır, onu Altshuller'in 39 mühendislik
parametresinden birine oturtur, **bu problemi çözerken hangi başka problemin
bozulduğunu** (çelişkiyi) sorar, çelişki matrisinden TRIZ çözüm adaylarını çıkarır
ve her adımda **senin kararını System 1 karar modelinin kalibreli olasılıklarıyla**
karşılaştırıp bir karne basar.

---

## 1. Kurulum ve çalıştırma

```bash
ruby -v                      # 3.4 beklenir (.ruby-version)
git clone <repo-url> && cd <repo>
```

API anahtarı **koda gömülmez**, ortam değişkeninden okunur. İki seçenekten biri yeterli:

**Seçenek 1 — Gemini Decision 1 (ÜCRETSİZ, önerilen):** anahtarı
[aistudio.google.com/apikey](https://aistudio.google.com/apikey) adresinden alırsın;
faturalandırma hesabı gerekmez.

```powershell
$env:GEMINI_API_KEY="..."               # PowerShell
```
```bash
export GEMINI_API_KEY="..."             # bash/zsh
```

**Seçenek 2 — TypeSafe Jev (OpenRouter, kredi gerekir):**

```powershell
$env:OPENROUTER_API_KEY="sk-or-..."     # PowerShell
```
```bash
export OPENROUTER_API_KEY="sk-or-..."   # bash/zsh
```

İkisi de tanımlıysa ücretsiz katman (Gemini) seçilir; `--saglayici=jev` ile zorlayabilirsin.

```bash
ruby yenilik.rb                 # gerçek karar modeliyle (TypeSafe Jev)
ruby yenilik.rb --llm-kiyas     # karnede canlı System 1 / System 2 hız kıyası
ruby yenilik.rb --offline       # ağsız DEMO motoru (gerçek karar modeli DEĞİL)
ruby yenilik.rb --senaryo=ai_team --tur=2 --renksiz
ruby yenilik.rb --help

ruby test/run_all.rb            # tüm birim testleri (ağa çıkmaz)
```

Anahtar tanımlı değilken program **sessizce demoya düşmez**; durur ve her iki anahtarı
nasıl tanımlayacağını söyler. Çünkü DEMO motoru bir karar modeli değildir.

### Hangi sağlayıcı?

| | Gemini Decision 1 | TypeSafe Jev |
|---|---|---|
| Model kimliği | `gemini-decision-1` | `typesafe/jev-1.13` |
| Uç nokta | `POST generativelanguage.googleapis.com/v1beta/decisions` | `POST openrouter.ai/api/alpha/decisions` |
| Kimlik başlığı | `x-goog-api-key` | `Authorization: Bearer` |
| Ücretsiz katman | **Var** — 200 istek/dk, 50.000 token/dk, 10.000 istek/gün, ücretsiz | Yok, kredi gerekir ($0.042/M girdi) |
| Seçenek sınırı | 2–255 seçenek, istek başına 1–1.000 soru | Dokümante edilmemiş |
| "Hiçbiri" | Yerleşik yok; biz `none` adlı yakalayıcı seçenek ekliyoruz | Yerleşik yok; `none` seçeneği + `refusal` cevap tipi |
| Gecikme (yayınlanan) | 150–250 ms | 70–500 ms |

Her ikisi de **System 1 karar modelidir**: metin üretmez, kapalı seçenek kümesinden
seçer, her aday için kalibreli olasılık döndürür. Program ikisini aynı arayüzle
(`choose`, `choose_with_severity`) kullanır; karne hangisinin konuştuğunu yazar.

| Seçenek | Ne yapar |
|---|---|
| `--saglayici=gemini\|jev` | Karar modeli sağlayıcısı. Verilmezse tanımlı anahtara göre seçilir. |
| `--offline` | Yerel determinist DEMO motoru. Karnede "DEMO" etiketlenir. |
| `--llm-kiyas` | Aynı problemi generative bir LLM'e sorar, **yalnızca süresini** ölçer. |
| `--senaryo=backend\|ai_team\|realtime` | Senaryoyu doğrudan seçer. |
| `--tur=N` | N tur üst üste oynar, sonunda tur özeti basar. |
| `--renksiz` | ANSI renklerini kapatır (`NO_COLOR` da çalışır). |
| `--model=ID` | Karar modeli kimliği (varsayılan `typesafe/jev-1.13`). |

---

## 2. Araştırma: TypeSafe Jev + Fortune 500 (kaynakçalı)

> **Araştırmanın baş bulgusu — ve bu ödevin kendi kuralı gereği önce bu yazılmalı:**
> 4 Aralık 2026 itibarıyla **adı açıkça yayınlanmış, Jev kullandığı doğrulanabilir
> tek bir Fortune 500 şirketi yok.** Fortune 500 iddiası var, ama şirketin ve
> yatırımcısının *kendi beyanı* olarak var; üçüncü taraf doğrulaması yok, isim yok.
> Aşağıda hem bu beyanlar hem de **adı açıkça yayınlanmış gerçek üretim vakaları**
> kaynaklarıyla ayrı ayrı verilmiştir. "Tahmin etme, kaynağı olmayanı yazma" kuralı
> gereği boşluk doldurulmamış, boşluğun kendisi raporlanmıştır.

### 2.1 Jev nedir, neden "System 1"?

TypeSafe AI'ın Jev modeli metin üretmez: **kapalı bir seçenek kümesinden** seçim yapar
ve her aday için olasılık döndürür. OpenRouter bunu sohbet uçlarından ayrı bir
**Decisions API** olarak sunar (`POST https://openrouter.ai/api/alpha/decisions`,
model `typesafe/jev-1.13` / `typesafe/jev-1.14`).

* Uçtan uca yanıt süresi şirketin kendi ölçümüyle **70–500 ms**; aynı testlerde
  karşılaştırılan LLM'ler "birkaç saniye" ([InfoWorld, 17 Eylül 2026](https://www.infoworld.com/article/4223468/typesafe-ais-new-models-work-with-machines-not-humans.html);
  [TypeSafe lansman yazısı, 15 Eylül 2026](https://typesafe.ai/blog/introducing-system-one-models-and-jev)).
  Lansman yazısı kendi ölçüm koşulunu da yazıyor: "our published evals are generally
  run from our laptops on the West Coast" — yani bu sayılar bağımsız bir laboratuvar
  ölçümü değildir.
* Fiyat: girdi tokenı başına **$0.042/M**, çıktı tokenı ücretsiz
  ([OpenRouter model sayfası](https://openrouter.ai/typesafe/jev-1.14)).
* Cevap kümede yoksa model **"hiçbiri"** diyebilir ve soruyu reddedebilir
  (`{"type": "refusal"}`) — yani yanlış cevap üretmek yerine susar
  ([OpenRouter Decisions API dokümanı](https://openrouter.ai/docs/guides/features/decisions)).

Bu üçü birlikte, LLM yerine karar modeli seçmenin mühendislik gerekçesidir: sabit
seçenek kümesi, kalibreli olasılık, refleks hızı ve metin ayrıştırma (parsing)
yükünün tamamen ortadan kalkması.

### 2.2 Fortune 500 iddiası: kim söylüyor, ne kadar doğrulanabilir?

| İddia | Kaynak | Niteliği |
|---|---|---|
| "A third of the Fortune 500 are getting their Jev on" | [TypeSafe, Series A duyurusu, 9 Ekim 2026](https://typesafe.ai/blog/series-ai) | **Şirket beyanı.** İsim yok, "kullanım" tanımı yok. |
| "25% of the fortune 500 enterprises have integrated Jev" | [a16z, Investing in TypeSafe AI, 9 Ekim 2026](https://a16z.com/announcement/investing-in-typesafe-ai/) | **Yatırımcı beyanı.** Yazarlardan Martin Casado aynı turda TypeSafe yönetim kuruluna katılıyor — bağımsız taraf değil. |
| "We've saved customers millions of dollars in production already" | [TypeSafe, Series A duyurusu](https://typesafe.ai/blog/series-ai) | **Şirket beyanı.** Müşteri listesi ve hesap yöntemi yok. |
| Fortune 500 iddiası "remains company-reported" | [QUASA, 13 Ekim 2026](https://quasa.io/stories/typesafe-raises-870m-its-fortune-500-claim-needs-verification) | **Gazeteci notu**: iddianın doğrulanmadığını söylüyor. |

İki beyan birbiriyle de tutmuyor: şirket "üçte bir" (≈%33), lider yatırımcı "%25"
diyor ve aradaki farkı iki kaynak da açıklamıyor. Dolayısıyla bu ödevde **Fortune 500
rakamı bir olgu olarak kullanılamaz**; ancak "şirket/yatırımcı beyanı" olarak
kullanılabilir.

### 2.3 Adı yayınlanmış gerçek kullanım senaryosu: Jack & Jill (işe alım eşleştirme)

Fortune 500 isimleri yayınlanmadığı için, **doğrulanabilir en güçlü kullanım senaryosu**
budur. Kaynak birinci elden bir vaka çalışmasıdır
([TypeSafe, Jack & Jill vaka çalışması, 7 Ekim 2026](https://typesafe.ai/blog/jack-jill-jev-case-study),
[kurumsal sayfadan erişiliyor](https://typesafe.ai/enterprise)):

* **Çözülen problem:** Aday eşleştirme hattının ilk basamağı ("initial scoring").
  Her pozisyon için **6.000 aday** puanlanıyor, en iyi **2.000** aday kısa listeye
  giriyor. Yani sorun yazı yazmak değil, *çok sayıda adayı aynı ölçütle sıralamak*.
* **Neden LLM yerine Jev:** Bu basamak tipli ve tekrarlı bir karardır; serbest metne
  ihtiyaç yoktur. Jev, **Gemini 3.1 Flash Lite**'ın yerini bu basamaktaki
  **çağrıların %100'ünde** almış.
* **Şirketin bildirdiği ölçümler** (150 gerçek pozisyon üzerinde çevrimdışı test):

  | Ölçüt | Gemini 3.1 Flash Lite | TypeSafe Jev |
  |---|---|---|
  | 1.000 aday başına maliyet | $0.755 | **$0.092** |
  | Aday başına medyan süre | 20,3 sn | **10,3 sn** |
  | Korunan "kazanan" aday oranı | %93,9 | **%94,6** |
  | AUC | 0,924 | **0,933** |

  Mevcut hacimde **yıllık ~$265K** tasarruf, projeksiyon **$500K/yıl**.
* **Dikkat — tutarsızlık:** Aynı vakada CEO'nun LinkedIn alıntısı "geçen hafta yarım
  milyon dolar tasarruf ettik" derken, vaka çalışmasının kendisi $500K'yı *projeksiyon*
  olarak veriyor ve mevcut hacim için $265K/yıl yazıyor. İkisi aynı şey değil.
* **Fortune 500 mü?** **Hayır** — ve kaynak da öyle demiyor. Jack & Jill bir işe alım
  platformu; TypeSafe aynı sayfada "5.000'den fazla şirketle çalıştığını" söylüyor.
  Bunu Fortune 500 vakası gibi sunmak uydurma olurdu.

Kurumsal sayfada adı yayınlanmış diğer iki vaka: **MotherDuck** (SQL içinde metin
sınıflandırma, "%98,7 daha düşük maliyet") ve **Sardine** (dolandırıcılık analizi,
"%90 daha ucuz ve %50 daha doğru") — [typesafe.ai/enterprise](https://typesafe.ai/enterprise).
Bunlar da şirketin kendi yayınladığı rakamlardır.

### 2.4 Bu araştırmanın bu ödeve etkisi

Jack & Jill vakasının çözdüğü problem ile bu programın çözdüğü problem **aynı sınıftan**:
*çok sayıda adayı sabit bir ölçütle sıralayıp en olasını seçmek.* Bizim seçenek kümemiz
adaylar değil, Altshuller'in 39 parametresi ve 40 ilkesidir. Jev'in kalibreli olasılığı
olmadan "bu problem TRIZ #9 Hız mı, #25 Zaman kaybı mı?" sorusu ya bir kural tablosuna
ya da serbest metin üreten bir LLM'e kalırdı; ilki kırılgan, ikincisi hem yavaş hem
ayrıştırması zordur.

Kurumsal yapay zekâ pilotlarının büyük bölümünün ölçülebilir bir P&L etkisi
üretmemesi ([MIT NANDA, "The GenAI Divide: State of AI in Business 2025"; Fortune
özeti, 18 Ağustos 2025](https://fortune.com/2025/08/18/mit-report-95-percent-generative-ai-pilots-at-companies-failing-cfo/))
tam da bu ayrımla ilgilidir: tipli, ölçülebilir, dar kararlar üretime giriyor;
serbest metin üreten geniş vaatler pilotta kalıyor.

---

## 3. Nasıl oynanır: 4 adımlı akış

```
Adım 1  Niyet / problem girişi              (serbest metin, sen yazarsın)
Adım 2  İyileştirilecek problem             SEN seçersin  ||  MODEL paralelde seçer
Adım 3  Bozulan problem = çelişki            SEN seçersin  ||  MODEL paralelde seçer
        + TRIZ çözüm adayı (matristen)       SEN seçersin  ||  MODEL paralelde seçer
Adım 4  Karne: olasılık, ceza, seviye, rozet, ms ölçümü
```

**Paralellik gerçektir:** model çağrısı bir `Thread` içinde, sen seçimini yapmadan
**önce** başlar. Modelin `state`'ine senin seçimin konmaz; sen de o anda modelin
cevabını görmezsin. İki taraf da birbirini etkilemez.

### Puanlama

```
ceza = ceil( (modelin en güçlü adayının olasılığı - senin seçtiğin adayın olasılığı) x 10 )
       0..10 arasına sıkıştırılır
```

Modelle aynı şeyi seçersen 0 ceza. Model %80 derken %15'lik adayı seçersen 7 ceza.
Model soruyu reddederse (`refusal`) ceza yazılmaz, adım insana devredilir.

| Toplam ceza | Seviye |
|---|---|
| 0–2 | **USTA — İcazet** |
| 3–8 | **KALFA** |
| 9–18 | **ÇIRAK** |
| 19+ | **YAMAK** |

Rozetler: `İCAZET` (üç adımda sıfır ceza), `REFLEKS` (her karar < 500 ms),
`FAIL-CLOSED FARKINDALIĞI` (model "hiçbiri" derken sen de durdun),
`ÇELİŞKİ AVCISI`, `MATRİS USTASI`, `KALİBRE` (ortalama isabet ≥ %70).

### Fail-closed davranışı

Her seçenek kümesinde **`none` (other/hiçbiri)** vardır.

* Model "hiçbiri" derse karne **kırmızı uyarı** basar: seçenek kümesi bu problemi
  kapsamıyor olabilir, insan olarak kümeyi genişlet.
* Sen "hiçbiri" dersen matris satırı modelin en güçlü adayıyla açılır ve karne bunu
  açıkça yazar.
* İkiniz de "hiçbiri" derseniz ceza yoktur ve rozet kazanırsın — doğru refleks budur.

---

## 4. Örnek terminal çıktısı

Aşağıdaki çıktı **gerçek bir koşudur**: `gemini-decision-1` ile canlı alınmıştır,
olasılıklar ve `ms` değerleri ölçülen gerçek değerlerdir (`--renksiz` ile renkler
kapatılmıştır).

```text
==============================================================================
  YAZILIM MÜHENDİSLİĞİ İÇİN YENİLİK ALGORİTMASI
  TRIZ (Altshuller) x System 1 Karar Modeli (Jev / Gemini Decision) — Ödev 9
==============================================================================

ADIM 1 — Niyet / Problem Girişi
-------------------------------
  Senaryo: AI Destekli Yazılım Ekibi (Günde 10.000 satır kod üreten ajan destekli ekip)

Yaşadığın yazılım mühendisliği problemini kendi cümlenle yaz:
  Örnek: "AI ile günde 10.000 satır kod üretiyoruz, code review darboğaz oldu."
> AI ile gunde 10.000 satir kod uretiyoruz, code review darbogaz oldu
ADIM 2 — İyileştirilecek Problemi Seç
-------------------------------------

Bu niyette asıl iyileştirmek istediğin problem hangisi?
  Karar modeli aynı kümeden kendi seçimini paralelde yapıyor; cevabını şimdi görmeyeceksin.
  [1] Kod inceleme (code review) darboğazı  (TRIZ #25 Zaman kaybı)
  [2] Teknik borç ve mimari karmaşıklık  (TRIZ #36 Cihazın karmaşıklığı)
  [3] Sisteme hakimiyet kaybı (geliştirici deneyimi)  (TRIZ #33 Kullanım kolaylığı)
  [4] Karar/sınıflandırma doğruluğu yetersiz  (TRIZ #28 Ölçüm doğruluğu)
  [5] Otomasyon seviyesi düşük, manuel adımlar var  (TRIZ #38 Otomasyon seviyesi)
  [6] Hiçbiri / başka bir problem (other · none) — seçenek kümesi yetersiz
Seçimin (1-6) > 1
ADIM 3 — Çelişki: Bu Problemi Çözerken Ne Bozulur?
--------------------------------------------------
  TRIZ'in çekirdeği: bir parametreyi iyileştirirken başkasını bozarsın.
  İyileştirdiğin: Kod inceleme (code review) darboğazı

Bunu çözerken ne bozulur / negatif etkilenir?
  Model paralelde kendi çelişkisini seçiyor.
  [1] Karar/sınıflandırma doğruluğu yetersiz  (TRIZ #28 Ölçüm doğruluğu)
  [2] Güvenlik açığı ve veri sızma riski  (TRIZ #31 Nesnenin ürettiği zararlı etkiler)
  [3] Sisteme hakimiyet kaybı (geliştirici deneyimi)  (TRIZ #33 Kullanım kolaylığı)
  [4] Bulut ve token maliyeti sürdürülemez  (TRIZ #22 Enerji kaybı)
  [5] Ölçme ve kök neden analizi çok zor  (TRIZ #37 Kontrol ve ölçmenin karmaşıklığı)
  [6] Hiçbiri / başka bir problem (other · none) — seçenek kümesi yetersiz
Seçimin (1-6) > 1
ADIM 3 (devam) — TRIZ Çözüm Adayı Seç
-------------------------------------
  Çelişki hücresi: #25 Zaman kaybı iyileşirken #28 Ölçüm doğruluğu bozuluyor.
  Matris satırı senin seçimlerinle açıldı. Hücre matriste tanımlı.

Bu çelişkiyi aşmak için hangi TRIZ ilkesini uygularsın?
  Model paralelde kendi çözüm adayını seçiyor.
  [1] Kademeli doğrulama, örnekleme, yaklaşık cevap  (TRIZ İlke #16: Kısmi veya aşırı eylem)
  [2] Kural tabanlı mantık yerine System 1 karar modeli  (TRIZ İlke #28: Mekanik sistemin yerine geçme)
  [3] Telemetri ile kapalı döngü, kalibrasyon  (TRIZ İlke #23: Geri besleme)
  [4] Hibrit mimari (System 1 + System 2 birlikte)  (TRIZ İlke #40: Kompozit malzemeler)
  [5] Hiçbiri / matris dışı çözüm (other · none) — insan incelemesi gerekir
Seçimin (1-5) > 2
  Kıyas ölçümü: aynı problem generative bir LLM'e soruluyor (yalnızca süre ölçülür)...

==============================================================================
           KARNE — Yazılım Mühendisliği için Yenilik Algoritması
==============================================================================
  Senaryo   : AI Destekli Yazılım Ekibi — Günde 10.000 satır kod üreten ajan destekli ekip
  Niyet     : AI ile gunde 10.000 satir kod uretiyoruz, code review darbo…
  Karar modeli: Gemini Decision (gemini-decision-1)
  Aciliyet  : Üretimi ve geliri şu an bloke ediyor
  Matris    : Matris satırı senin seçimlerinle açıldı. Hücre matriste tanımlı.

  ADIM BAZLI KARŞILAŞTIRMA
  ----------------------------------------------------------------------------
  Adım 2 (Problem): Model %98 Kod inceleme (code review) darboğazı (2. güçlü: %1 Hiçbiri / başka bir problem (other · none) — …) dedi.
        Sen %98 olasılıklı Kod inceleme (code review) darboğazı dedin → 0 ceza puanı — isabet  [460 ms]
  Adım 3 (Çelişki): Model %29 Güvenlik açığı ve veri sızma riski (2. güçlü: %27 Karar/sınıflandırma doğruluğu yetersiz) dedi.
        Sen %27 olasılıklı Karar/sınıflandırma doğruluğu yetersiz dedin → 1 ceza puanı  [446 ms]
  Adım 4 (Çözüm): Model %28 Hibrit mimari (System 1 + System 2 birlikte) (2. güçlü: %27 Kademeli doğrulama, örnekleme, yaklaşık cevap) dedi.
        Sen %19 olasılıklı Kural tabanlı mantık yerine System 1 karar mo… dedin → 1 ceza puanı  [569 ms]
  ----------------------------------------------------------------------------
  TOPLAM                                                   CEZA: 2

  ÖLÇÜM — Refleks Hızı (System 1)
  Karar süreleri : 460 / 446 / 569 ms
  Ortalama       : 492 ms  (en hızlı 446 ms, en yavaş 569 ms)
  Toplam         : 1475 ms (1.48 sn) — 3 karar için
  Generative LLM : 9520 ms (gemini-flash-lite-latest) — tek yanıt, metin üretti
  → System 1 karar modeli, System 2 metin üretimine göre yaklaşık 19.4 kat hızlı.

  SONUÇ
  Ortalama isabet : 47.8%
  Ceza puanı      : 2
  Seviye          : USTA — İcazet
  Refleksin modelin kalibrasyonuyla örtüştü. Kararı imzalayabilirsin.
==============================================================================
```

### Bu koşudan okunacaklar

**Kıyas:** 3 tipli karar toplam **1.475 ms** (ortalama 492 ms); aynı problem için
**tek bir generative yanıt 9.520 ms**. Karar modeli bu koşuda **19,4 kat** hızlı — ve
hiç metin üretmediği için ayrıştırılacak (parse edilecek) bir çıktı da yoktur.
`--llm-kiyas`, karar modeliyle **aynı ücretsiz anahtarın** generative modelini çağırır
(`gemini-flash-lite-latest`; o model erişilemezse ListModels'tan metin üretebilen bir
modele kendi düşer).

**Ölçüm hakkında dürüst not:** 446–569 ms değerleri Türkiye'den yapılan çağrıların
**ağ gidiş-dönüş süresini de içerir**; Google'ın yayınladığı 150–250 ms uçtan uca
rakamı daha yakın bir konumdan alınmıştır. Bu koşuda en yavaş karar 569 ms olduğu için
`REFLEKS` rozeti (her karar < 500 ms) kazanılmamıştır. Eşiği esnetip rozeti
kolaylaştırmak yerine ölçülen değeri olduğu gibi bıraktık — ölçü, ölçüdür.

**Kalibrasyon okuması:** Adım 2'de model **%98** ile çok keskin; problem tanımı niyet
metninden net okunuyor. Adım 3 ve 4'te ise dağılım yayvan (%29 / %27 / %28 / %27) —
model "bu çelişkide birden fazla aday neredeyse eşit güçte" diyor. Karne bunu
cezalandırmıyor: yayvan dağılımda ikinci adayı seçmenin cezası 1 puan, keskin
dağılımda ise 8–10 puana çıkar. Ceza, modelin ne kadar emin olduğuna göre ölçeklenir.

---

## 5. Mimari

```
yenilik.rb                    giriş noktası (iş mantığı yok)
lib/yenilik.rb                modül kökü
lib/yenilik/
  catalog.rb                  TRIZ 39 parametre + 40 ilke + problem havuzu + çelişki matrisi + senaryolar
  decision.rb                 Choice / Step / Timing değer nesneleri (Data.define)
  decision_client.rb          TypeSafe Jev — OpenRouter Decisions API istemcisi (Net::HTTP + JSON)
  gemini_decision_client.rb   Gemini Decision 1 — Gemini Decisions API istemcisi (ücretsiz katman)
  offline_engine.rb           ağsız DEMO motoru (gerçek karar modeli DEĞİL)
  llm_baseline.rb             opsiyonel System 2 süre ölçümü (OpenRouter)
  gemini_llm_baseline.rb      opsiyonel System 2 süre ölçümü (Gemini, ücretsiz katman)
  scoring.rb                  ceza / kalibrasyon / seviye / rozet — saf fonksiyonlar
  report_card.rb              karne basımı (renk, tablo, ölçüm)
  prompt.rb                   terminal girdisi (geçersiz girdi döngüsü, EOF güvenliği)
  game.rb                     4 adımlı akış, paralel karar
  cli.rb                      argümanlar, tur döngüsü, hata mesajları
test/                         Minitest birim testleri (ağa çıkmaz)
AGENTS.md                     proje kuralları  (CLAUDE.md → AGENTS.md sembolik bağ)
```

### Decisions API çağrısı

İstek (gövde `lib/yenilik/decision_client.rb` tarafından üretilir):

```json
{
  "model": "typesafe/jev-1.13",
  "state": { "niyet": "code review darboğaz oldu", "alan": "ajan destekli ekip" },
  "questions": {
    "problem": {
      "type": "choice",
      "instructions": "Kullanıcının anlattığı niyete göre ... hangisidir?",
      "criteria": {
        "review_bottleneck": "Kod inceleme (code review) darboğazı ...",
        "tech_debt": "Teknik borç ve mimari karmaşıklık ...",
        "none": "Hiçbiri / başka bir problem ..."
      }
    },
    "severity": { "type": "score", "instructions": "...", "criteria": ["...", "...", "..."] }
  }
}
```

Yanıt (`answers.problem.choice` + `probabilities`) tipli `Choice` nesnesine çevrilir.
Bir soruya `{"type": "refusal"}` gelirse o adım cevapsız sayılır. İki soru (seçim +
aciliyet) **tek HTTP isteğinde** sorulur.

### Çelişki matrisi hakkında dürüst not

`Catalog::MATRIX`, Altshuller'in 39x39 çelişki matrisinin **birebir kopyası değildir.**
Bu derste ele alınan yazılım çelişkileri için kürasyonu yapılmış, determinist bir alt
kümedir; hücreler gerçek TRIZ ilke numaralarını (1–40) taşır ve ilke adları
literatürdendir. Her ilkenin yanındaki yazılım yorumu bize aittir. Matriste tanımlı
olmayan bir hücreye düşülürse karne bunu açıkça yazar.

---

## 6. Testler

```bash
ruby test/run_all.rb
```

```text
95 runs, 1801 assertions, 0 failures, 0 errors, 0 skips
```

Testlerin tamamı **ağsızdır**: `Net::HTTP` yerine `FakeHttp`/`FakeResponse` verilir,
karar modeli cevapları sabitlenir.

| Dosya | Kapsam |
|---|---|
| `test/test_scoring.rb` | Ceza formülü, tavan, kalibrasyon, seviye eşikleri, rozetler, `refusal`, fail-closed. |
| `test/test_catalog.rb` | 39 parametre / 40 ilke bütünlüğü, matris hücrelerinin geçerliliği, simetri, fallback, her senaryo kombinasyonunun çözüm üretebilmesi. |
| `test/test_decision_client.rb` | Jev Decisions API istek gövdesi, yanıt ayrıştırma, `none`, `refusal`, HTTP/JSON hataları, eksik anahtar (`MissingApiKey`). |
| `test/test_gemini_decision_client.rb` | Gemini Decisions API şeması (`x-goog-api-key`, `input` JSON serileştirmesi), choice+score tek istekte, güvenlik 400 hatası, iki sağlayıcının aynı arayüzü sunması. |
| `test/test_game.rb` | 4 adımlı akışın baştan sona koşması, modelin kullanıcıdan etkilenmemesi, matris satırının açılması, geçersiz girdi. |
| `test/test_report_card.rb` | Karne satır biçimi, ölçüm bölümü, hız kıyası, rozetler, DEMO etiketi, renksiz mod. |
| `test/test_gemini_llm_baseline.rb` | System 2 süre ölçümü, model bulunamazsa ListModels ile düşme, karar modelinin kıyas için seçilmemesi. |
| `test/test_offline_engine.rb` | DEMO motorunun determinist olması (rand yok). |

---

## 7. Güvenlik ve disiplin

* API anahtarı yalnızca `ENV.fetch("OPENROUTER_API_KEY")` ile okunur; kodda, testte
  ve git geçmişinde anahtar yoktur. `.env` ve `*.key` `.gitignore` içindedir.
* `rand` hiçbir karar yolunda kullanılmaz.
* Monkey patch ve `method_missing` yoktur.
* `fetch` / `dig` / `&.` ile sessiz `nil` tuzakları kapatılmıştır.
* Symbol ve String anahtarlar tek sınırda ayrılır (bkz. `AGENTS.md`).

Ayrıntılı kurallar: [AGENTS.md](AGENTS.md)

---

## 8. Kaynakça

1. OpenRouter — [Decisions API dokümanı](https://openrouter.ai/docs/guides/features/decisions)
2. OpenRouter — [Jev tutorial](https://openrouter.ai/docs/guides/community/jev-tutorial)
3. OpenRouter — [typesafe/jev-1.14 model ve fiyat sayfası](https://openrouter.ai/typesafe/jev-1.14)
4. OpenRouterTeam — [decisions-api.md referansı (GitHub)](https://github.com/OpenRouterTeam/skills/blob/main/skills/openrouter-decisions/references/decisions-api.md)
5. TypeSafe AI — [Introducing System One Models & Jev, 15 Eylül 2026](https://typesafe.ai/blog/introducing-system-one-models-and-jev)
6. TypeSafe AI — [Series A duyurusu ("a third of the Fortune 500"), 9 Ekim 2026](https://typesafe.ai/blog/series-ai)
7. TypeSafe AI — [Jack & Jill vaka çalışması, 7 Ekim 2026](https://typesafe.ai/blog/jack-jill-jev-case-study)
8. TypeSafe AI — [Enterprise sayfası (MotherDuck, Sardine vakaları)](https://typesafe.ai/enterprise)
9. a16z — [Investing in TypeSafe AI ("25% of the fortune 500"), 9 Ekim 2026](https://a16z.com/announcement/investing-in-typesafe-ai/)
10. InfoWorld — [TypeSafe AI's new models work with machines, not humans, 17 Eylül 2026](https://www.infoworld.com/article/4223468/typesafe-ais-new-models-work-with-machines-not-humans.html)
11. QUASA — [TypeSafe's Fortune 500 claim needs verification, 13 Ekim 2026](https://quasa.io/stories/typesafe-raises-870m-its-fortune-500-claim-needs-verification)
12. Google — [Gemini Decisions API duyurusu, 11 Kasım 2026](https://blog.google/innovation-and-ai/technology/developers-tools/gemini-decisions-api/)
13. Google AI Studio — [Decisions API referansı (şema, sınırlar)](https://aistudio.google.com/docs/decisions-api)
14. Google AI Studio — [Gemini Decision 1 hız sınırları (ücretsiz katman: 200 RPM / 50.000 TPM / 10.000 RPD)](https://aistudio.google.com/docs/rate-limits)
15. Fortune — [MIT NANDA raporu özeti: kurumsal GenAI pilotlarının %95'i, 18 Ağustos 2025](https://fortune.com/2025/08/18/mit-report-95-percent-generative-ai-pilots-at-companies-failing-cfo/)

> Kaynak 6, 7, 8 ve 9 ilgili şirketin ya da yatırımcısının **kendi beyanlarıdır**;
> bu README'de olgu olarak değil, beyan olarak kullanılmıştır. Bağımsız doğrulama
> bulunamamıştır.

---

## Atıf

TRIZ + Jev (System 1) birleşimi fikri YZM-A615 dersinde **Dr. Nurettin Şenyer**
tarafından ortaya konmuştur. Bu depo ders kapsamında hazırlanmıştır; fikir başka bir
yerde kullanılırsa atıf yapılmalıdır.
