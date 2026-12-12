# AGENTS.md — Vaka 28: Yemek siparişi klonu, kurye atama

Bu dosya projenin değişmez kurallarını tanımlar. `CLAUDE.md` buna symlink'tir.

## Ne yapılıyor

Tek bir vaka çalışması. **Genel TRIZ sihirbazı değildir.**

- ↑ İyileşen: teslimat hızı (dk)
- ↓ Bozulan: kuryeler arası iş yükü adaleti (Gini, adet farkı)
- TRIZ: #3 Yerel kalite, #23 Geri besleme
- Jev karar noktası: sipariş → kurye A..E + Hiçbiri

## Komutlar

```bash
ruby uygulama.rb                      # vaka kartı + menü
ruby uygulama.rb olcum [--yogun]      # ÖNCE/SONRA ölçüm, ağsız
ruby uygulama.rb jev [--guven=0.30]   # canlı karar modeli
ruby uygulama.rb oyun                 # dispatcher karnesi
ruby uygulama.rb hiz                  # System 1 / System 2 süre tablosu
ruby -Ilib -Itest test/run_all.rb     # tüm testler
```

## Değişmez davranışlar

Bunları bozan değişiklik kabul edilemez:

1. **Çelişki kodun içinde ölçülür**, kullanıcıya sorulmaz. İki parametrenin de birimi vardır (dk, Gini, adet).
2. **Jev problemin kendi karar noktasındadır**: "bu sipariş hangi kuryeye". TRIZ menüsünde seçim yaptırılmaz.
3. **Seçenek kümesi kapalıdır ve "Hiçbiri" her zaman vardır.** Model "Hiçbiri" derse ya da güven eşiğinin altında kalırsa program **cevap uydurmaz**; sipariş insan operatöre devredilir ve ayrı raporlanır.
4. **Her ölçüm en az 5 koşudur.** Tek koşu gürültüdür. Politikalar aynı tohum kümesini görür.
5. **Canlı karar süresi (ms) ekranda görünür.**
6. **Olasılıklar karar modelinden gelir.** `rand`, sabit sayı ya da sohbet modeline "yüzde ver" dedirtmek sayılmaz. Simülasyonun senaryo üreteci tohumlu `Random` kullanır; bu karar olasılığı değildir.
7. **Sahte model her zaman "gerçek karar modeli değildir" diye etiketlenir** ve ölçüm tablosunda Jev sonucu yerine geçmez.
8. **Devir oranı %10'u geçen satırın hız/Gini sütunları kıyaslanamaz** olarak işaretlenir.

## Gizli bilgi

- API anahtarı **yalnızca** `ENV.fetch` ile okunur. Koda, veriye, README'ye, teste, commit mesajına ve git geçmişine **girmez**.
- `.env` izlenmez (`.gitignore`). Anahtar değeri hiçbir yere basılmaz.
- Ders PDF'leri özel içerik barındırır: `*.pdf` izlenmez, public repoya gitmez.
- `test_kaynak_kodunda_gomulu_anahtar_yok` bu kuralı otomatik denetler; kaldırılmaz.

## Ruby disiplini

Ruby 3.4, yalnızca standart kütüphane: `net/http`, `uri`, `json`, `yaml`, `minitest`.

**Yasak:**

| Yasak | Yerine |
|---|---|
| Monkey patch, `method_missing` | Açık sınıf ve ördek tipleme |
| `OpenStruct` | `Data.define` |
| `YAML.load` | `YAML.safe_load_file(..., symbolize_names: true)` |
| Kullanıcı girdisinde `to_i` | `Integer(s, 10, exception: false)` |
| Süre için `Time.now` farkı | `Process.clock_gettime(Process::CLOCK_MONOTONIC)` |
| `ENV[...]` ile sessiz `nil` | `ENV.fetch` + yol gösteren `abort`/hata |
| `select.first` | `detect` |
| Sihirli sayı | `data/*.yml` |

**Beklenen:** `format` + `<<~`, `case/when` + Range, `sum`/`tally`/`minmax_by`, `sort_by` + `with_index(1)`, pattern matching (`case/in`) ile şema doğrulama, `filter_map`, `yield` ile ölçen blok, `Thread#value`, `rescue`/`retry`, `Data.define`, Hash `fetch { }`.

## Mimari sınırı

Sağlayıcıdan gelen JSON **String anahtarlıdır ve yalnızca istemcinin içinde dolaşır.** İstemci onu normal şemaya çevirir (`{ tip: :secim | :ret, ... }`), `KararCozumleyici.ayristir` pattern matching ile doğrular. Bu sınırdan sonra her şey `Symbol`'dür. Tanınmayan şekil sessizce geçmez, `NoMatchingPatternError` verir.

## Test kuralları

- **Hiçbir test ağa çıkmaz.** İstemcilere `http:` ile sahte taşıyıcı, politikalara ördek tiplemeli sahte model enjekte edilir.
- `sleep` çağrılmaz: hız sınırı geri çekilmesi `bekle:` ile enjekte edilir.
- Testler yalnızca kodun çalıştığını değil **vakanın iddialarını** doğrular (çelişki oluşuyor mu, naif düzeltme hıza mal oluyor mu, TRIZ hız feda etmeden düzeltiyor mu).
- Beklenti ile kod çatışırsa önce hangisinin yanlış olduğu belirlenir; test gerçeği gizlemek için gevşetilmez.

## Raporlama disiplini

- Ölçülmeyen iddia yazılmaz. README'deki her sayı `ruby uygulama.rb` ile çoğaltılabilir.
- Çıkmayan sonuç **"Yapamadıklarım"** bölümüne yazılır; parametreler sonuç çıkacak şekilde seçilmez.
- README'de adı geçen her test gerçekten vardır.

## Kaynak gösterme

Belge iddiaları birincil kaynağa dayanır (API belgeleri, TRIZ literatürü). İkinci elden ya da şirket beyanı olan veriler böyle etiketlenir. Tahmin, kaynaksız iddia ve uydurma referans yazılmaz.
