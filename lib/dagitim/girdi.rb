# frozen_string_literal: true

module Dagitim
  # Tarif 14 — loop + Integer(..., 10, exception: false).
  # to_i YASAK: "abc".to_i sessizce 0 döner ve 1. seçenek sanılır.
  # girdi:/cikti: parametreleri sayesinde StringIO ile test edilebilir.
  class Girdi
    def initialize(girdi: $stdin, cikti: $stdout, renk: nil)
      @girdi = girdi
      @cikti = cikti
      @renk = renk.nil? ? (!ENV.key?("NO_COLOR") && cikti.respond_to?(:tty?) && cikti.tty?) : renk
    end

    def yaz(metin = "") = @cikti.puts(metin)

    def baslik(metin)
      yaz
      yaz "  #{kalin(metin)}"
      yaz soluk("  #{"-" * [metin.length, 64].min}")
    end

    # adaylar: [[kod, etiket], ...] -> seçilen kod (Symbol) ya da nil (EOF)
    def sec(adaylar, soru: nil, not_metni: nil)
      yaz
      yaz "  #{kalin(soru)}" if soru
      yaz soluk("  #{not_metni}") if not_metni
      adaylar.each.with_index(1) { |(_, etiket), i| yaz "  #{i}) #{etiket}" }

      loop do
        @cikti.print "> "
        @cikti.flush
        satir = @girdi.gets or return nil
        no = Integer(satir.strip, 10, exception: false)
        return adaylar.fetch(no - 1).first if no&.between?(1, adaylar.size)

        yaz soluk("  1-#{adaylar.size} arası bir sayı girin.")
      end
    end

    def evet_mi?(soru, varsayilan: false)
      @cikti.print "#{soru} #{varsayilan ? "[E/h]" : "[e/H]"} > "
      @cikti.flush
      satir = @girdi.gets or return varsayilan
      cevap = satir.strip.downcase
      return varsayilan if cevap.empty?

      %w[e evet y yes].include?(cevap)
    end

    def kalin(m) = @renk ? "\e[1m#{m}\e[0m" : m
    def soluk(m) = @renk ? "\e[2m#{m}\e[0m" : m
    def yesil(m) = @renk ? "\e[32m#{m}\e[0m" : m
    def kirmizi(m) = @renk ? "\e[31m#{m}\e[0m" : m
    def sari(m) = @renk ? "\e[33m#{m}\e[0m" : m
    def mavi(m) = @renk ? "\e[36m#{m}\e[0m" : m
  end
end
