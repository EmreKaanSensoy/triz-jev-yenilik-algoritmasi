#!/usr/bin/env ruby
# frozen_string_literal: true

# Vaka 28 — Yemek siparişi klonu: kurye atama
# YZM379 · Emre Kaan Şensoy · Teslim: 14 Aralık 2026

require_relative "lib/dagitim"

# Proje kokundeki .env varsa ortama tasinir. Ortamda tanimli degiskenler ezilmez.
# Testler CLI'yi dogrudan cagirir, bu satir onlari etkilemez.
Dagitim::Gizli.yukle

exit Dagitim::CLI.kos(ARGV)
