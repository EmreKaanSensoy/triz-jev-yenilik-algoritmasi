# frozen_string_literal: true

module Yenilik
  class Abort < StandardError; end

  # Terminal girdisi. Boş/EOF/geçersiz girdide sessizce nil'e düşmez;
  # ya tekrar sorar ya Abort yükseltir.
  class Prompt
    QUIT_WORDS = %w[q quit cik çık exit].freeze

    def initialize(input: $stdin, output: $stdout, color: nil)
      @input = input
      @output = output
      @color = color.nil? ? (!ENV.key?("NO_COLOR") && output.respond_to?(:tty?) && output.tty?) : color
    end

    def say(text = "")
      @output.puts(text)
    end

    def heading(text)
      say
      say bold(text)
      say dim("-" * [text.length, 60].min)
    end

    # Serbest metin ister; boş bırakılırsa tekrar sorar.
    def ask_text(question, hint: nil)
      say
      say bold(question)
      say dim("  #{hint}") if hint
      loop do
        @output.print "> "
        @output.flush
        line = read_line
        text = line.strip
        return text unless text.empty?

        say dim("  Boş geçilemez. Problemi kendi cümlenle yaz.")
      end
    end

    # Numaralı seçenek listesi sunar, seçilen anahtarı (Symbol) döndürür.
    #
    #   options: { key => label }
    def ask_choice(question, options:, note: nil)
      keys = options.keys
      say
      say bold(question)
      say dim("  #{note}") if note
      keys.each_with_index do |key, index|
        label = options.fetch(key)
        marker = key.to_sym == :none ? yellow("[#{index + 1}]") : "[#{index + 1}]"
        say "  #{marker} #{label}"
      end

      loop do
        @output.print "Seçimin (1-#{keys.size}) > "
        @output.flush
        answer = read_line.strip
        index = Integer(answer, exception: false)
        return keys.fetch(index - 1).to_sym if index && index.between?(1, keys.size)

        say dim("  1 ile #{keys.size} arasında bir sayı gir.")
      end
    end

    def ask_yes_no(question, default: false)
      suffix = default ? "[E/h]" : "[e/H]"
      @output.print "#{question} #{suffix} > "
      @output.flush
      answer = read_line.strip.downcase
      return default if answer.empty?

      %w[e evet y yes].include?(answer)
    end

    def bold(text)
      @color ? "\e[1m#{text}\e[0m" : text
    end

    def dim(text)
      @color ? "\e[2m#{text}\e[0m" : text
    end

    def yellow(text)
      @color ? "\e[33m#{text}\e[0m" : text
    end

    def cyan(text)
      @color ? "\e[36m#{text}\e[0m" : text
    end

    private

    def read_line
      line = @input.gets
      raise Abort, "Girdi akışı kapandı." if line.nil?

      line
    end
  end
end
