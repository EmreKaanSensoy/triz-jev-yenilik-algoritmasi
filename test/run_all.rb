# frozen_string_literal: true

# Tüm birim testleri tek komutta: ruby test/run_all.rb
Dir[File.expand_path("test_*.rb", __dir__)].sort.each { |file| require file }
