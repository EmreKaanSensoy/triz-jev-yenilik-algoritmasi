# frozen_string_literal: true

# Yazılım Mühendisliği için Yenilik Algoritması
# TRIZ (Altshuller) x System 1 Karar Modeli (TypeSafe Jev / OpenRouter Decisions API)

require_relative "yenilik/catalog"
require_relative "yenilik/decision"
require_relative "yenilik/decision_client"
require_relative "yenilik/offline_engine"
require_relative "yenilik/llm_baseline"
require_relative "yenilik/scoring"
require_relative "yenilik/report_card"
require_relative "yenilik/prompt"
require_relative "yenilik/game"
require_relative "yenilik/cli"

module Yenilik
  VERSION = "1.0.0"
end
