# frozen_string_literal: true

# Vaka 28 — Yemek siparişi klonu: kurye atama
# ↑ Teslimat hızı (dk)  ↓ Kuryeler arası iş yükü adaleti (Gini)
# TRIZ #3 Yerel kalite + #23 Geri besleme · Jev karar noktası: sipariş → kurye A..E

require_relative "dagitim/gizli"
require_relative "dagitim/sehir"
require_relative "dagitim/varliklar"
require_relative "dagitim/olc"
require_relative "dagitim/olcum"
require_relative "dagitim/karar/karar"
require_relative "dagitim/karar/gemini_istemcisi"
require_relative "dagitim/karar/jev_istemcisi"
require_relative "dagitim/karar/sahte_model"
require_relative "dagitim/karar/llm_suresi"
require_relative "dagitim/politikalar"
require_relative "dagitim/simulasyon"
require_relative "dagitim/deney"
require_relative "dagitim/ayarlar"
require_relative "dagitim/girdi"
require_relative "dagitim/karne"
require_relative "dagitim/oyun"
require_relative "dagitim/cli"

module Dagitim
  SURUM = "2.0.0"
end
