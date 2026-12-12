# frozen_string_literal: true

module Dagitim
  # Tarif 7 — yield ile ölçen blok.
  # Çağrının kodunu değiştirmeden süresini ölçer.
  # Time.now farkı değil CLOCK_MONOTONIC: duvar saati NTP ile geri atlayabilir.
  module Olc
    module_function

    # [sonuc, gecen_ms] döndürür.
    def olc
      basla = Process.clock_gettime(Process::CLOCK_MONOTONIC, :millisecond)
      sonuc = yield
      [sonuc, Process.clock_gettime(Process::CLOCK_MONOTONIC, :millisecond) - basla]
    end

    # Yalnızca süreyi ölçer, sonucu atar.
    def sure_ms
      _, ms = olc { yield }
      ms
    end
  end
end
