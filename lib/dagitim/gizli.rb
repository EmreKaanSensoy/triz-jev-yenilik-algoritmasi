# frozen_string_literal: true

module Dagitim
  # Proje kökündeki .env dosyasını ortama taşır.
  #
  # Neden var: anahtar koda gömülmez, ENV.fetch ile okunur. Ama Ruby .env'i
  # kendiliğinden okumaz ve bu projede gem kullanılmıyor (dotenv yok). Her
  # terminal oturumunda elle $env:... yazmak demo sırasında hataya açık.
  #
  # Kurallar:
  #   - ORTAM KAZANIR. Zaten tanımlı bir değişken dosyadan ezilmez.
  #   - Dosya yoksa sessizce geçilir; .env zorunlu değildir.
  #   - Değer hiçbir koşulda ekrana basılmaz.
  #   - .env .gitignore içindedir; depoya girmez.
  module Gizli
    VARSAYILAN_YOL = File.expand_path("../../.env", __dir__)

    module_function

    # Dosyadan ortama aktarılan değişken ADLARINI döndürür (değerleri değil).
    def yukle(yol = VARSAYILAN_YOL, ortam: ENV)
      return [] unless File.file?(yol)

      coz(File.read(yol, encoding: "BOM|UTF-8")).filter_map do |ad, deger|
        next if ortam.key?(ad) && !ortam[ad].to_s.strip.empty?

        ortam[ad] = deger
        ad
      end
    rescue SystemCallError
      # Okunamayan .env demoyu durdurmaz; anahtar yoksa istemci yol gösterir.
      []
    end

    # "KEY=value" satırlarını ayrıştırır. Yorum ve boş satır atlanır.
    def coz(icerik)
      icerik.each_line.filter_map do |satir|
        temiz = satir.sub(/\A\s*export\s+/, "").strip.delete_suffix("\r")
        next if temiz.empty? || temiz.start_with?("#")

        ad, deger = temiz.split("=", 2)
        next if deger.nil?

        ad = ad.strip
        next unless ad.match?(/\A[A-Za-z_][A-Za-z0-9_]*\z/)

        deger = tirnaksiz(deger.strip)
        next if deger.empty?

        [ad, deger]
      end
    end

    def tirnaksiz(deger)
      return deger[1..-2].to_s if deger.length >= 2 &&
                                  ((deger.start_with?('"') && deger.end_with?('"')) ||
                                   (deger.start_with?("'") && deger.end_with?("'")))

      deger
    end
  end
end
