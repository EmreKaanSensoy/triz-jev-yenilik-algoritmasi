# Canlı demo rehberi — Vaka 28, kurye atama

Sunum sırasında bu dosyayı açık tut. Toplam süre ~6 dakika.

## 0. Sunumdan önce (2 dakika, tek sefer)

PowerShell aç, proje klasörüne gir:

```powershell
cd C:\Users\User\Desktop\Ruby
chcp 65001                      # ok ve blok karakterleri doğru görünsün
ruby -v                         # 3.4.12 olmalı
ruby -Ilib -Itest test\run_all.rb
```

Son komut `190 runs, 857 assertions, 0 failures` vermeli.

**Anahtar:** proje kökündeki `.env` dosyası varsa program onu kendisi okur, elle
bir şey yazmana gerek yok. Dosyanın içeriği şu satırdan oluşur:

```
GEMINI_API_KEY=buraya-anahtar
```

`.env` `.gitignore` içindedir, depoya girmez. İstersen ortam değişkeniyle de
verebilirsin; **ortam dosyayı ezer**:

```powershell
$env:GEMINI_API_KEY="..."       # EKRANA YANSITMADAN
```

> **Anahtar ekranda görünmesin.** `.env` dosyasını ekranda açma, `cat`/`type` ile
> yazdırma. Projeksiyon açıkken `$env:...` yazma.

Hazır olduğunu şununla doğrula (ağ var mı, anahtar çalışıyor mu):

```powershell
ruby uygulama.rb jev --kosu=5 --siparis=2
```

Ekranda `canlı karar süresi ... ms` görürsen her şey tamam.

---

## 1. Vaka kartı (20 sn)

```powershell
ruby uygulama.rb
```

Menü açılır, üstünde vaka kartı durur. Söylenecek:

> Vaka 28: yemek siparişi klonunda kurye atama. İyileştirmek istediğim parametre
> teslimat hızı, dakika cinsinden. Bunu iyileştirdikçe bozulan parametre kuryeler
> arası iş yükü adaleti — Gini katsayısıyla ölçüyorum. Çelişkiyi kullanıcıya
> sormuyorum, kodun içinde ölçüyorum.

Menüden **6) Çıkış**.

> Menüden çalıştırılan canlı komutlar demo boyundadır (Jev 5×6 = 30 karar,
> oyun 4 tur). Komut satırında bayrakla daha büyük koşabilirsin.

## 2. Çelişkiyi göster (40 sn)

```powershell
ruby uygulama.rb yuk
```

> En yakın kuryeyi seçen kural teslimatı hızlandırıyor ama Kurye A 389 dakika
> çalışırken Kurye E 77 dakika çalışıyor. Beş kat fark. Gini 0.265.
> Alt tabloda TRIZ çözümünden sonra hepsi 250 dakika civarı, Gini 0.014.

## 3. Ölçüm: önce / sonra (70 sn)

```powershell
ruby uygulama.rb olcum
```

Üç şeyi sırayla göster:

1. **İkinci satır — en boş kurye (naif düzeltme):** `22.22 dk +2.6%`, Gini 0.020.
   > Adaleti en kolay yoldan düzeltirsem teslimat hızına %2.6 mal oluyor.
   > Çelişki gerçek, ölçtüm.
2. **Son satır — TRIZ:** `21.67 dk +0.0%`, Gini `0.010 −96.2%`.
   > TRIZ çözümü aynı adaleti hız feda etmeden sağlıyor.
3. **Başlık:** `5 koşu x 60 sipariş`.
   > Tek koşu gürültüdür. Her politika aynı 5 tohumla, yani aynı şehir günleriyle
   > koşuluyor; fark politikadan geliyor.

```powershell
ruby uygulama.rb olcum --yogun
```

> Yoğun saatte kapasite daralıyor ve çelişki büyüyor: naif düzeltmenin bedeli
> %9.6'ya çıkıyor, TRIZ %−0.1 ile aynı adaleti sağlıyor. Asıl kazanç burada.

## 4. TRIZ kodun neresinde (40 sn)

`data/sehir.yml` dosyasını aç, şu bloğu göster:

```yaml
adalet_agirligi:
  merkez: 1.0
  cevre: 0.25
```

> **#3 Yerel kalite:** kural şehrin her yerinde aynı değil. Merkezde alternatif
> kurye bol, adalet neredeyse bedava. Çeperde alternatif yok; orada "adil ol"
> demek siparişi şehrin öbür ucuna vermek olur.

`lib/dagitim/politikalar.rb` içinde `geri_besle` metodunu göster:

> **#23 Geri besleme:** her 5 siparişte bir ölçülen Gini, adalet kazancını
> ayarlıyor. Hedefin üstündeyse sertleşiyor, altındaysa gevşeyip hızı geri alıyor.
> Sabit ağırlık değil, kapalı döngü.

## 5. Jev, karar noktasında — canlı ms (60 sn)

```powershell
ruby uygulama.rb jev --kosu=5 --siparis=6
```

~17 saniye sürer, 30 gerçek karar yapar. Bitince:

> `jev: canlı karar süresi ortalama 5xx ms` — bu gerçek bir karar modeli çağrısı.
> Kapalı seçenek kümesi: Kurye A'dan E'ye artı Hiçbiri. Metin üretmiyor,
> her seçeneğe kalibreli olasılık veriyor.

Fail-closed'ı anlat:

> Model "Hiçbiri" derse program cevap uydurmuyor, sipariş insan operatöre
> devrediliyor ve ayrı satırda raporlanıyor.

## 6. System 1 / System 2 (40 sn)

```powershell
ruby uygulama.rb hiz
```

> Aynı karar noktasını iki yolla sordum, beşer ölçüm aldım. Karar modeli ~510 ms,
> metin üreten model ~3570 ms. Yedi kat fark. Üstelik metni ayrıca ayrıştırmak
> gerekiyor; karar modelinde ayrıştırılacak metin yok.

## 7. Oyunlaştırma (60 sn)

```powershell
ruby uygulama.rb oyun --siparis=3
```

`--sahte` KULLANMA; gerçek ms görünsün. Her siparişte bir numara seç.

> Dispatcher benim. Ben seçerken model aynı anda, ayrı bir Thread'de kendi
> seçimini yapıyor. Karne modelin dağılımını, benim seçimimin kaçıncı tercih
> olduğunu, ceza puanını ve benim dağıtımımın ölçülen Gini'sini gösteriyor.

## 8. Testler ve dürüst bulgular (40 sn)

```powershell
ruby -Ilib -Itest test\run_all.rb
```

> 170 test, 822 doğrulama, hiçbiri ağa çıkmıyor. Testler sadece kodun
> çalıştığını değil vakanın iddialarını da doğruluyor: çelişki gerçekten
> oluşuyor mu, naif düzeltme hıza mal oluyor mu, TRIZ hız feda etmeden
> düzeltiyor mu.

Sonra README'nin **Yapamadıklarım** bölümünü aç:

> Üç şeyi dürüstçe yazdım. Birincisi ablasyon: kazancın büyük kısmı yük cezası
> terimini eklemekten geliyor, #3 ve #23'ün ek katkısı küçük ve rejime göre
> değişiyor. İkincisi model 100 kararda kuralla %99 örtüştü — daha iyi kurye
> seçmiyor, kattığı şey kalibreli belirsizlik. Üçüncüsü güven eşiğinde bir
> geri besleme tuzağı buldum ama çözmedim.

---

## Bir şeyler ters giderse

| Sorun | Çözüm |
|---|---|
| **Ağ yok / wifi çalışmıyor** | Her model komutuna `--sahte` ekle. Ekranda "SAHTE model: gerçek karar modeli değildir" yazar; bunu söyle, gerçek sayıları README'den göster. `olcum` ve `yuk` ağsız zaten çalışır. |
| **Hız sınırı (429)** | Program sunucunun söylediği kadar bekleyip kendi yeniden dener. Beklemek istemezsen `--siparis=3` ile küçült. |
| **`jev` çok uzun sürüyor** | `--kosu=5 --siparis=4` kullan (20 karar, ~11 sn). |
| **Anahtar hatası** | `ruby uygulama.rb jev` komutu ne yapılacağını ekrana yazar. `$env:GEMINI_API_KEY` tanımlı mı diye `ruby -e "p ENV.key?('GEMINI_API_KEY')"` ile bak — değeri basmaz. |
| **Karakterler bozuk (`Hi?biri`)** | `chcp 65001` çalıştır. |
| **Renkler karışıyor** | Her komuta `--renksiz` ekle. |
| **Soru: "nerede rastgelelik var?"** | Sipariş üretecinde tohumlu `Random` var, senaryo üretimi için. Karar olasılıkları modelden geliyor; `rand` ile olasılık üretilmiyor. |

## Komut özeti

```powershell
ruby uygulama.rb                       # vaka kartı + menü
ruby uygulama.rb yuk                   # kurye yükü dökümü
ruby uygulama.rb olcum                 # önce/sonra, 5 koşu, ağsız
ruby uygulama.rb olcum --yogun          # yoğun saat rejimi
ruby uygulama.rb jev --kosu=5 --siparis=6   # canlı karar, ms ekranda
ruby uygulama.rb hiz                   # System 1 / System 2 süre tablosu
ruby uygulama.rb oyun --siparis=3      # dispatcher karnesi
ruby -Ilib -Itest test\run_all.rb      # testler
ruby uygulama.rb --help
```
