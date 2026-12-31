#!/bin/bash
# SORU125 (Hat MG): `magaza` dalını derler ve birim testlerini (StoreKitTest ile satın alma / yenileme / iade / yükseltme / Ask to Buy dahil)
# iPhone simülatöründe koşar. Ekran turu YOK (macOS dakikası para tutar — yalnız gereken). Sonuç: sonuc/ (ci-sonuc dalına yazılır).
set -uo pipefail
KOK="$(cd "$(dirname "$0")/.." && pwd)"
SONUC="${SONUC:-$KOK/sonuc}"
mkdir -p "$SONUC"
cd "$KOK"
{ xcodebuild -version; sw_vers; } > "$SONUC/ortam.txt" 2>&1
IPHONE_SATIR="$(xcrun simctl list devices available -j | python3 araclar/cihaz-sec.py iPhone)"
IPHONE="${IPHONE_SATIR%%|*}"
echo "iPhone: $IPHONE_SATIR" >> "$SONUC/ortam.txt"
cat "$SONUC/ortam.txt"
if [ -z "$IPHONE" ]; then
  echo "iPhone simülatörü bulunamadı" | tee "$SONUC/HATA.txt"
  exit 1
fi
xcodebuild test -project Liveink.xcodeproj -scheme Liveink -destination "platform=iOS Simulator,id=$IPHONE" \
  -derivedDataPath build CODE_SIGNING_ALLOWED=NO > "$SONUC/birim-testleri.txt" 2>&1
DURUM=$?
grep -E "error:|warning: .*(Magaza|Kopru)|Test Case .*(passed|failed)|Executed|\*\* TEST" "$SONUC/birim-testleri.txt" | tail -n 150 | tee "$SONUC/testler-ozet.txt"
echo "test=$DURUM" > "$SONUC/OZET.txt"
exit "$DURUM"
