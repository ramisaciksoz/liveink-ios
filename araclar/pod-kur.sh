#!/bin/bash
# SORU123 (Hat U-MK): Google ML Kit (cihazda el yazısı okuma) iPhone'a yalnız CocoaPods ile gelir.
# `xcodegen generate`'ten SONRA çalışır → Liveink.xcworkspace (betikler varsa onu kullanır). Podfile yoksa bir şey yapmaz.
set -euo pipefail
KOK="$(cd "$(dirname "$0")/.." && pwd)"
cd "$KOK"
[ -f Podfile ] || { echo "Podfile yok — CocoaPods atlandı"; exit 0; }
command -v pod >/dev/null 2>&1 || brew install cocoapods
echo "CocoaPods $(pod --version)"
pod install
[ -d Liveink.xcworkspace ] || { echo "Liveink.xcworkspace oluşmadı" >&2; exit 1; }
