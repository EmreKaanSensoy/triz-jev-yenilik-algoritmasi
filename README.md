# Vaka 28 — Yemek siparişi klonu: kurye atama

> YZM379 Programlama Dilleri · Emre Kaan Şensoy · Aralık 2026
> Ders yürütücüsü: Dr. Nurettin Şenyer

## Vaka: Yemek siparişi klonu — kurye atama

| | |
|---|---|
| **Kim acı çekiyor?** | **Müşteri** — yemeği geç geliyor. **Kurye** — merkeze yakın olduğu için siparişlerin çoğu ona düşüyor; vardiya sonunda arkadaşının beş katı çalışmış oluyor. |
| **↑ İyileşen** | Teslimat hızı (**dakika** — sipariş anından müşteriye teslime kadar ortalama) |
| **↓ Bozulan** | Kuryeler arası iş yükü adaleti (**Gini katsayısı**, 0–1; ek olarak kurye başına **sipariş adedi** farkı) |
| **TRIZ** | **#3 Yerel kalite** + **uzayda ayırma** — çünkü tek tip atama kuralı iki bölgede de yanlış: merkezde alternatif kurye bol, adaleti gözetmek bedava; çeperde alternatif yok, orada "adil ol" demek siparişi şehrin öbür ucuna vermek. **#23 Geri besleme** — çünkü sabit bir adalet ağırlığı açık döngüdür, yoğunluk değişince ya az ya çok düzeltir. |
| **Jev karar noktası** | *"Bu sipariş hangi kuryeye verilmeli?"* → `[Kurye A, Kurye B, Kurye C, Kurye D, Kurye E, Hiçbiri]` — model "Hiçbiri" derse program cevap uydurmaz, sipariş insan operatöre devredilir. |

| Ölçüm (5 koşu ort.) | Önce | Sonra |
|---|---|---|
| ↑ Teslimat hızı (dk) | 21.66 | 21.67 |
| ↓ İş yükü adaleti (Gini) | 0.260 | **0.010** |
| ↓ Sipariş adedi farkı | 14.8 | **1.8** |
| Karar süresi (ms) | — | **502** |

*Önce = "en yakın kurye" kuralı, Sonra = TRIZ #3 + #23 uygulanmış kural; ikisi de 5 koşu × 60 sipariş, aynı tohumlar (20261214..20261218), `ruby uygulama.rb olcum`. Karar süresi satırı Jev'in canlı ölçümüdür (100 gerçek karar, Gemini Decision 1): ortalama 502 ms, medyan 499 ms, aralık 310–743 ms. Kural tabanlı politikalar model çağırmadığı için "Önce" sütununda karar süresi yoktur.*

**Çelişki gerçek.** Adaleti naif yolla düzeltmek (her zaman en boş kuryeyi seç) teslimat hızına **%2.6** mal oluyor; yoğun saat rejiminde **%9.6**. TRIZ çözümü aynı adaleti **%0.0** hız bedeliyle sağlıyor.

```
  KURYE YÜKÜ — ÖNCE (en yakın)            KURYE YÜKÜ — SONRA (TRIZ)
    Kurye A     389.8 dk  ← en yüklü        Kurye E     257.6 dk
    Kurye B     331.3 dk                    Kurye B     255.9 dk
    Kurye C     237.7 dk                    Kurye A     248.3 dk
    Kurye D     162.1 dk                    Kurye D     247.6 dk
    Kurye E      77.2 dk  ← en boş          Kurye C     239.8 dk
    Gini        0.265                       Gini        0.014
```

---

## Kurulum ve koşturma

Ruby 3.4 ve yalnızca standart kütüphane (`net/http`, `uri`, `json`, `yaml`, `minitest`). Gem kurulumu, `Gemfile`, dış bağımlılık yok.

```bash
ruby uygulama.rb              # Vaka kartı + menü (canlı demo)
ruby uygulama.rb olcum        # ÖNCE/SONRA ölçüm tablosu — ağ gerekmez
ruby uygulama.rb olcum --yogun  # yoğun saat rejimi
ruby uygulama.rb yuk          # kurye yükü dökümü (adaletsizliği gör)
ruby uygulama.rb jev          # karar modeliyle canlı atama, ms ekranda
ruby uygulama.rb oyun         # dispatcher karnesi: sen vs karar modeli
ruby uygulama.rb hiz          # System 1 / System 2 süre tablosu
ruby uygulama.rb --help
```

`olcum`, `yuk` ve `--sahte` ile çalışan her komut **ağsızdır**; API anahtarı gerektirmez.

Canlı sunum için adım adım rehber: [DEMO.md](DEMO.md)

### API anahtarı

Anahtar **koda, README'ye ve git geçmişine yazılmaz**; yalnızca ortam değişkeninden okunur (`ENV.fetch`).

```powershell
$env:GEMINI_API_KEY="..."     # ücretsiz — https://aistudio.google.com/apikey
```
```bash
export GEMINI_API_KEY="..."
```

Alternatif olarak proje kökünde `.env` dosyası bırakılabilir; `uygulama.rb` onu
başlangıçta ortama taşır. **Ortamda tanımlı değişken dosyadan ezilmez.** `.env`
`.gitignore` içindedir ve bir test depoda izlenmediğini doğrular.

```
GEMINI_API_KEY=buraya-anahtar
```

| Sağlayıcı | Uç nokta | Ücret |
|---|---|---|
| **Gemini Decision 1** (varsayılan) | `generativelanguage.googleapis.com/v1beta/decisions` | Ücretsiz katman: 200 istek/dk, 10.000 istek/gün, 50.000 jeton/dk |
| TypeSafe Jev (`--saglayici=jev`) | `openrouter.ai/api/alpha/decisions` | Kredi gerekir |

Anahtar yoksa program çökmez: ne yapılacağını yazar ve `--sahte` modunu önerir.

---

## Çelişki kodun içinde nasıl ölçülüyor

Çelişki kullanıcıya sorulmaz. `lib/dagitim/simulasyon.rb` bir vardiyayı tohumlu olarak simüle eder; `lib/dagitim/olcum.rb` iki parametreyi de sayıyla hesaplar:

- **Hız:** her siparişin `teslim_zamani − siparis_zamani` değeri; ortalaması ve p90'ı. Bölge bazında da ayrı ayrı (`merkez` / `çeper`).
- **Adalet:** kuryelerin `calisma_dakika` değerleri üzerinde Gini katsayısı
  `G = ΣᵢΣⱼ |xᵢ−xⱼ| / (2n²μ)` — ve en yüklü/en boş kurye arasındaki sipariş adedi farkı.

Şehir 12×12 ızgara, Manhattan uzaklığı. Merkezde trafik **1.6 dk/birim**, çeperde **1.0 dk/birim** — yani "her yere aynı kural" fiziksel olarak da yanlış. Tüm sabitler `data/sehir.yml` içinde.

**Neden 5 koşu?** Tek koşu gürültüdür. Her politika aynı 5 tohumla, yani **aynı şehir günleriyle** koşulur; aradaki fark politikadan gelir, şanstan değil.

---

## TRIZ ile çözüm

### #3 Yerel kalite — uzayda ayırma

Tek tip atama kuralı iki bölgede de yanlış davranır. Merkezde alternatif kurye boldur, adaleti gözetmek neredeyse bedavadır. Çeperde alternatif yoktur; orada "adil ol" demek, siparişi şehrin öbür ucundaki boş kuryeye vermek, yani müşteriyi cezalandırmaktır.

Çözüm: adalet ağırlığı bölgeye göre değişir (`data/sehir.yml`):

```yaml
adalet_agirligi:
  merkez: 1.0
  cevre: 0.25
```

### #23 Geri besleme — kapalı döngü

Sabit bir adalet ağırlığı açık döngüdür: yoğunluk değişince ya az ya çok düzeltir. Bunun yerine ölçülen Gini, kazancı her 5 siparişte bir ayarlar:

```
gini > hedef_gini  →  kazanc *= 1.4   (daha sert düzelt)
gini ≤ hedef_gini  →  kazanc *= 0.8   (gevşet, hızı geri al)
```

Karar kuralı (`lib/dagitim/politikalar.rb`):

```ruby
skor(kurye) = tahmini_teslimat_dk + bolge_agirligi(bolge) * kazanc * is_yuku_sapmasi_dk
```

`is_yuku_sapmasi_dk`, kuryenin o ana kadarki çalışma süresinin adil paydan sapmasıdır. Pozitifse kurye fazla çalışmıştır ve skoru cezalanır.

### Ablasyon: hangi bileşen ne kadar işe yarıyor?

Bileşenleri tek tek kapatıp ölçtüm. **Dürüst sonuç: kazancın büyük kısmı "yük cezası terimini eklemek"ten geliyor.** #3 ve #23'ün ek katkısı küçüktür ve rejime göre değişir.

| | düz gün | | yoğun saat | |
|---|---|---|---|---|
| **Politika** | Teslimat (dk) | Gini | Teslimat (dk) | Gini |
| ÖNCE — en yakın | 21.66 | 0.260 | 39.34 | 0.150 |
| ÖNCE — en boş (naif düzeltme) | 22.22 `+2.6%` | 0.020 | 43.12 `+9.6%` | 0.010 |
| ABLASYON — tek tip ağırlık, geri besleme yok | 21.69 `+0.1%` | 0.010 | 39.92 `+1.5%` | 0.020 |
| SONRA — TRIZ #3 + #23 | 21.67 `+0.0%` | 0.010 | **39.32 `−0.1%`** | 0.020 |

Asıl kazanç **yoğun saatte** görünür: kapasite daraldığında tek tip ağırlık hıza **%1.5** mal olurken, bölgeye duyarlı ve geri beslemeli kural **%−0.1** ile aynı adaleti sağlıyor. Düz günde ise iki yaklaşım arasındaki fark yalnızca sipariş adedi dengesinde (1.8'e karşı 2.6).

Çoğaltmak için:

```bash
ruby uygulama.rb olcum
ruby uygulama.rb olcum --yogun
```

---

## Jev, problemin karar noktasında

Karar modeli TRIZ menüsünde değil, **siparişin kendi atama anında** çalışır. Her sipariş için kapalı seçenek kümesi kurulur:

```
Kurye A: tahmini teslimat 18 dk, iş yükü sapması +42 dk, konum merkez.
Kurye B: tahmini teslimat 21 dk, iş yükü sapması -12 dk, konum merkez.
...
Hiçbiri: Hiçbir kurye uygun değil — sipariş insan operatöre devredilir.
```

Model her seçeneğe kalibreli bir olasılık verir; metin üretmez. Aday listesi ve durum metni TRIZ kuralının skorlarından üretilir, yani modele bölge ve iş yükü sapması bilgisi verilir.

### Fail-closed: cevap uydurulmaz

İki yol da siparişi otomatik atamaz:

1. Model **"Hiçbiri"** derse → insan operatöre devredilir.
2. Modelin en güçlü adayı **güven eşiğinin** altındaysa (`--guven=0.30`) → insan operatöre devredilir. Bu, TRIZ'in **koşulda ayırma** ilkesidir: kararın otomatik mi insana mı gideceği, kararın kendi belirsizliğine göre ayrılır.

Devredilen sipariş teslim edilmiş saymaz; ölçüm tablosunda ayrı satırda raporlanır ve devir oranı %10'u geçerse program o satırın hız/Gini sütunlarının diğerleriyle **kıyaslanamaz** olduğunu ekranda yazar.

### Karar modeli ne katıyor? (ölçülmüş)

100 canlı karar üzerinden:

| Ölçü | Değer |
|---|---|
| Karar süresi | ortalama 502 ms, medyan 499 ms, 310–743 ms |
| TRIZ kuralıyla aynı kuryeyi seçme | **%99** (99/100) |
| "Hiçbiri" (eşik kapalıyken) | 0 |
| En yüksek olasılık | ortalama 0.63, aralık 0.257–0.929 |

**Dürüst yorum:** model kuralın seçimini neredeyse her zaman onaylıyor; daha iyi kurye seçmiyor. Kattığı şey **kalibreli belirsizlik**: kuralın "ne kadar emin olduğum" diye bir çıktısı yok, modelin var (0.257 ile 0.929 arası). Fail-closed devir yolu bu sayı sayesinde kurulabiliyor. Bedeli sipariş başına ~500 ms'dir.

---

## System 1 / System 2 süre karşılaştırması

`ruby uygulama.rb hiz` aynı karar noktasını iki yolla sorar ve en az 5 ölçüm alır:

- **System 1** — karar modeli: kapalı seçenek + olasılık, metin üretmez.
- **System 2** — generative LLM (`gemini-flash-lite-latest`): aynı soruyu serbest metinle yanıtlar. Yalnızca **süresi** ölçülür; ürettiği metin karara girmez.

Üretilen metnin ayrıca ayrıştırılması gerekir; karar modelinde ayrıştırılacak metin yoktur.

---

## Oyunlaştırma — dispatcher karnesi

```bash
ruby uygulama.rb oyun
```

Dispatcher sensin. Her siparişte kuryeyi sen seçersin; karar modeli **aynı anda** (`Thread`) kendi seçimini yapar — sen düşünürken o çoktan düşünmüştür. Tur sonunda karne:

- modelin dağılımı (`%70 Kurye A | %20 Kurye B | ...`),
- senin seçimin modelin kaçıncı tercihiydi,
- **ceza puanı** — modelin en güçlü adayıyla senin seçiminin olasılık farkına göre (0 / 1 / 2 / 3 / 5),
- senin dağıtımının **ölçülen** sonucu: ortalama teslimat, Gini, adet farkı,
- **rozet**: Jev'in İkizi · Adil Dispatcher · Kaşif · Asi Dispatcher,
- modelin canlı karar süresi (ms).

---

## Mimari

| Dosya | Sorumluluk |
|---|---|
| `uygulama.rb` | Giriş noktası |
| `lib/dagitim/sehir.rb` | Izgara, Manhattan uzaklığı, bölge, bölgeye duyarlı süre |
| `lib/dagitim/varliklar.rb` | `Kurye`, `Siparis`, `Tahmin`, `Atama` — hepsi `Data.define` |
| `lib/dagitim/simulasyon.rb` | Tohumlu sipariş üreteci ve vardiya simülasyonu |
| `lib/dagitim/politikalar.rb` | `EnYakin`, `EnAdil`, `TrizKural` (#3 + #23, ablasyon anahtarlı), `Jev` |
| `lib/dagitim/olcum.rb` | Gini, ortalama, p90, medyan, `Sonuc`, koşu birleştirme |
| `lib/dagitim/deney.rb` | ≥5 koşu, aynı tohumlar, politika karşılaştırma |
| `lib/dagitim/olc.rb` | `yield` ile süre ölçen blok (`CLOCK_MONOTONIC`) |
| `lib/dagitim/karar/karar.rb` | `Karar` değer nesnesi + pattern matching ile şema doğrulama |
| `lib/dagitim/karar/gemini_istemcisi.rb` | Gemini Decisions API |
| `lib/dagitim/karar/jev_istemcisi.rb` | OpenRouter / TypeSafe Jev |
| `lib/dagitim/karar/sahte_model.rb` | Ağsız sahte model (gerçek karar modeli **değil**) |
| `lib/dagitim/karar/llm_suresi.rb` | System 1 / System 2 süre tablosu |
| `lib/dagitim/karne.rb` | Vaka kartı, ölçüm tablosu, yük dökümü |
| `lib/dagitim/oyun.rb` | Dispatcher oyunu ve karne |
| `lib/dagitim/girdi.rb` | Güvenli sayı okuma, renkler |
| `lib/dagitim/ayarlar.rb` | `data/` altındaki her şeyin tek yükleme kapısı |
| `lib/dagitim/gizli.rb` | `.env` okuyucu; ortam dosyayı ezer, değer hiç basılmaz |
| `data/sehir.yml` | Izgara, kuryeler, ağırlıklar, geri besleme ayarları, rejimler |
| `data/kararlar.yml` | Jev soru metni, seçenek kalıbı, "Hiçbiri" tanımı |
| `data/triz.yml` | Uygulanan TRIZ ilkeleri ve ayırma ilkeleri |

Seçenekler ve sabitler kodda değil `data/` altındadır. Veri `YAML.safe_load_file(..., symbolize_names: true)` ile okunur; `YAML.load` kullanılmaz.

---

## Testler

```bash
ruby -Ilib -Itest test/run_all.rb
```

```
190 runs, 857 assertions, 0 failures, 0 errors, 0 skips
```

**Hiçbir test ağa çıkmaz.** İki yol kullanılır:

1. **Sahte HTTP taşıyıcı** — istemcilere `http:` ile enjekte edilir; istek gövdesi ve başlıkları doğrulanır, hazır yanıt döner. Ret yanıtı, güvenlik engeli, bozuk JSON, eksik alan, hız sınırı ve geri çekilme bu yolla sınanır.
2. **Ördek tiplemeli sahte model** — gerçek istemcilerle aynı mesajlara cevap verir (`sec`, `sec_ve_aciliyet`, `ad`, `cevrimdisi?`, `model`).

Testler yalnızca "çalışıyor mu"yu değil, vakanın **iddialarını** da doğrular:

- `test_en_yakin_politikasi_adaletsizlik_uretir` — çelişki gerçekten oluşuyor mu (Gini > 0.1),
- `test_yalnizca_adalet_politikasi_hizi_bozar` — naif düzeltme hıza mal oluyor mu,
- `test_triz_adaleti_hizi_feda_etmeden_duzeltir` — Gini yarıya iniyor ve hız kaybı %1'in altında kalıyor mu,
- `test_yogun_rejim_celiskiyi_buyutur` — yoğun saatte çelişkinin bedeli artıyor mu,
- `test_yerel_kalite_merkezde_adaleti_ceperde_mesafeyi_onceler` — #3 gerçekten bölgeye göre davranıyor mu,
- `test_geri_besleme_adaletsizlik_yuksekken_kazanci_artirir` — #23 kapalı döngü çalışıyor mu,
- `test_model_hicbiri_derse_siparis_devredilir` — fail-closed,
- `test_guven_esigi_altinda_kalan_karar_uygulanmaz` — koşulda ayırma,
- `test_kaynak_kodunda_gomulu_anahtar_yok` — sızdırılmış anahtar taraması,
- `test_hiz_siniri_beklemesi_karar_suresine_eklenmez` — bekleme süresi karar süresine karışmıyor mu,
- `test_env_depoda_izlenmiyor` — `.env` izlenmiyor mu,
- `test_sayi_olmayan_girdi_birinci_secenege_dusmez` — `to_i` tuzağı.

---

## Güvenlik

- API anahtarı yalnızca `ENV.fetch` ile okunur. Kodda, veride, README'de ve git geçmişinde yoktur.
- `.env` dosyası `.gitignore` içindedir ve izlenmez.
- Bir test, kaynak ağacını anahtar benzeri dizeler için tarar.
- Ders PDF'leri özel içerik barındırdığı için `*.pdf` de `.gitignore` içindedir.

---

## Öz değerlendirme (Cookbook slayt 33 kontrol listesi)

Cookbook "teslim ettiğiniz repoyu bu tabloyla kendiniz değerlendirin, hangi satır kırmızı?" diyor. Satır satır:

| Puan | Ödev ölçütü | Durum | Nerede |
|---|---|---|---|
| 0 | API anahtarı koda / git'e girmiş | **Yok** — geçmişin tamamında 0 eşleşme | `ENV.fetch` + `test_kaynak_kodunda_gomulu_anahtar_yok` |
| 0 | Testler yok veya kırmızı | **Yok** — 190 test, 822+ doğrulama, 0 hata | `test/run_all.rb` |
| 0 | Monkey patch / `method_missing` | **Yok** — çekirdek sınıf açılmıyor | ördek tipleme ile çözüldü |
| 85 | Niyet → Problem → Çelişki → Çözüm → Karne akışı | **Bilerek kaldırıldı** — uzatma bu genel akışı "bu değil" dediği için yerine vaka akışı var | `lib/dagitim/cli.rb` |
| 85 | Üç adımda kullanıcı ile model karşılaştırması | **Var** — her siparişte karşılaştırma, 4–8 tur | `lib/dagitim/oyun.rb` |
| 85 | Matris ayrı dosyada, boş hücre çökmez | **Devrik** — 39×39 matris vakaya gerek değil; seçenekler ve sabitler `data/` altında, eksik alan anlamlı `VeriHatasi` veriyor | `data/*.yml`, `lib/dagitim/ayarlar.rb` |
| 85 | Karne olasılık ve ceza gösteriyor | **Var** — `%52 Kurye A \| %45 Kurye B …` + ceza puanı | `lib/dagitim/oyun.rb` |
| 85 | Ağ hatasında anlaşılır mesaj | **Var** — `retry`, 429 geri çekilmesi, yol gösteren anahtar hatası | `lib/dagitim/karar/*_istemcisi.rb` |
| 100 | Her kararın süresi (ms) karnede | **Var** — sipariş başına ms + ortalama/medyan | `Sipariş #1 (560 ms)` |
| 100 | Model çağrısı arka planda (`Thread`) | **Var** — sen seçerken model paralelde karar veriyor | `lib/dagitim/oyun.rb` |
| 100 | "Hiçbiri" seçilirse cevap uydurulmaz | **Var** — insana devredilir, ayrı raporlanır | `test_model_hicbiri_derse_siparis_devredilir` |
| 100 | LLM ile en az 5 ölçümlük süre tablosu | **Var** — System 1 484 ms / System 2 3526 ms | `ruby uygulama.rb hiz` |

İki satır bilinçli olarak devriktir ve sebebi uzatma şartnamesidir: genel TRIZ akışı ve 39×39 matris, "vaka çalışması" hedefinin dışında bırakıldı.

### Uzatma şartnamesi karşılığı

| İstenen | Durum |
|---|---|
| Vakayı olduğu gibi al, tarama yok | ✓ Vaka 28, verilen çelişki ve TRIZ ipucu |
| Çelişki kodun içinde ölçülüyor (ms, ₺, %, adet) | ✓ dk ve Gini, `lib/dagitim/olcum.rb` |
| Jev problemin karar noktasında | ✓ sipariş → kurye A..E, `lib/dagitim/politikalar.rb` |
| Seçeneklerde "Hiçbiri", cevap uydurulmaz | ✓ `data/kararlar.yml` + fail-closed |
| Önce ve sonra ölçüm, her biri en az 5 koşu | ✓ 5 koşu × 60 sipariş, aynı tohumlar |
| En az bir TRIZ ilkesi/ayırması kodda, gerekçeli | ✓ #3 + uzayda ayırma, #23 + koşulda ayırma |
| Oyunlaştırma (mümkünse) | ✓ karne, ceza puanı, rozet, tur |
| README ilk ekranı vaka kartı | ✓ yukarıda |
| "Yapamadıklarım" bölümü | ✓ aşağıda |
| `ruby uygulama.rb` ile canlı demo | ✓ + [DEMO.md](DEMO.md) |
| Ruby 3.4, Net::HTTP + JSON, stdlib | ✓ gem yok |
| `AGENTS.md` | ✓ `CLAUDE.md` ona symlink |
| Ağa çıkmayan Minitest, sahte model | ✓ 190 test |

---

## Yapamadıklarım

Dürüst liste. Ölçtüm, çıkmadı ya da yetiştirmedim.

1. **#3 ve #23'ün ek katkısını güçlü biçimde gösteremedim.** Ablasyon tablosu, kazancın büyük kısmının "yük cezası terimini eklemek"ten geldiğini söylüyor. Bölgeye duyarlılık ve geri besleme yalnızca yoğun saatte (%1.5 → %−0.1) ve sipariş adedi dengesinde (2.6 → 1.8) fark yaratıyor. Daha büyük bir şehir, daha keskin trafik farkı ya da daha kısa hazırlık süresiyle farkın büyümesini beklerim ama bunu ölçmedim — parametreleri sonuç çıkacak şekilde seçmek istemedim.

2. **Karar modeli daha iyi kurye seçmiyor.** 100 canlı kararda kuralla %99 örtüştü. Modelin gerçek katkısı kalibreli belirsizlik; "daha isabetli atama" iddiasında bulunamam.

3. **Güven eşiğinde geri besleme tuzağı buldum, çözmedim.** `--guven=0.45` ile koştuğumda siparişlerin %85'i insana devredildi. Nedeni şu: ilk birkaç devirden sonra kuryeler boş kalıyor, iş yükü sapmaları sıfırlanıyor, bütün adaylar birbirinin aynı görünüyor, model haklı olarak kararsız kalıyor ve devir kendini besliyor. 6 seçenekli bir kümede eşiğin 0.30 civarında olması gerekir; varsayılanı kapalı (0.0) bıraktım ve tabloya kıyaslanamazlık uyarısı ekledim. Döngüyü kıran bir mekanizma (ör. devredilen siparişin de operatör tarafından atandığını varsayıp durumu ilerletmek) yazmadım.

4. **Simülasyon gerçek şehir değil.** Manhattan uzaklığı, bölge başına sabit hız, kuryenin müşteri konumunda beklemesi. Trafik ışığı, sipariş iptali, çok siparişli toplama (batching), vardiya başlangıç/bitişi ve kurye molası yok.

5. **Gerçek veriyle doğrulama yok.** Hiçbir gerçek dağıtım verisine erişimim olmadı; bütün sayılar tohumlu simülasyondan geliyor.

6. **Ücretsiz katman sınırı ölçümün boyunu belirledi.** 50.000 jeton/dakika sınırı yüzünden Jev'li koşular 5×20 siparişte kalıyor; kural tabanlı koşular 5×60. Hız sınırında bekleyip yeniden deneme ekledim ama Jev'li ölçümü kural tabanlı ölçümle aynı boyda koşturamadım.

7. **TypeSafe Jev'i canlı deneyemedim.** İstemci yazılı ve sahte HTTP ile test edilmiş durumda, ancak OpenRouter kredi istediği için gerçek çağrı yapılmadı. Canlı bütün sayılar Gemini Decision 1'den.

---

## Kaynaklar

1. Gemini Decisions API belgeleri — <https://aistudio.google.com/docs/decisions-api>
2. OpenRouter, Decisions API — <https://openrouter.ai/docs/guides/features/decisions>
3. G. Altshuller, *Yaratıcılık Kesin Bir Bilimdir* — çelişki matrisi ve ayırma ilkeleri.
4. K. Rea, "TRIZ and Software — 40 Principle Analogies", *The TRIZ Journal*, 2001.
5. C. Gini, "Variabilità e Mutabilità" (1912) — Gini katsayısı.
6. D. Kahneman, *Thinking, Fast and Slow* — System 1 / System 2 ayrımı.
7. Ruby 3.4 belgeleri — `Data.define`, pattern matching, `Process::CLOCK_MONOTONIC`.
8. YZM379 Ruby Cookbook: Karneden Niyete (2026-12-07) ve ödev uzatma notları — Dr. Nurettin Şenyer.
