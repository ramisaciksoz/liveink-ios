#!/bin/bash
set -uo pipefail

KOK="$(cd "$(dirname "$0")/.." && pwd)"
SONUC="${SONUC:-$KOK/sonuc}"
PAKET="com.liveink.app"
BEKLE="${BEKLE:-20}"
mkdir -p "$SONUC"
cd "$KOK"

DURUM_DERLEME=0
DURUM_TEST=0

{
  echo "== Xcode =="
  xcodebuild -version
  echo
  echo "== Runner =="
  sw_vers
} > "$SONUC/ortam.txt" 2>&1

CIHAZLAR="$(xcrun simctl list devices available -j)"
IPHONE_SATIR="$(echo "$CIHAZLAR" | python3 araclar/cihaz-sec.py iPhone)"
IPAD_SATIR="$(echo "$CIHAZLAR" | python3 araclar/cihaz-sec.py iPad)"
IPHONE="${IPHONE_SATIR%%|*}"
IPAD="${IPAD_SATIR%%|*}"
{
  echo
  echo "== Simülatörler =="
  echo "iPhone: $IPHONE_SATIR"
  echo "iPad:   $IPAD_SATIR"
} >> "$SONUC/ortam.txt"
cat "$SONUC/ortam.txt"

if [ -z "$IPHONE" ]; then
  echo "iPhone simülatörü bulunamadı" | tee "$SONUC/HATA.txt"
  exit 1
fi

echo "== Birim testleri =="
xcodebuild test \
  -project Liveink.xcodeproj -scheme Liveink \
  -destination "platform=iOS Simulator,id=$IPHONE" \
  -derivedDataPath build CODE_SIGNING_ALLOWED=NO > "$SONUC/birim-testleri.txt" 2>&1
DURUM_TEST=$?
grep -E "error:|Test Case .*(passed|failed)|Executed|\*\* TEST" "$SONUC/birim-testleri.txt" | tail -n 80

echo "== Derleme =="
xcodebuild build \
  -project Liveink.xcodeproj -scheme Liveink -configuration Debug \
  -destination "platform=iOS Simulator,id=$IPHONE" \
  -derivedDataPath build CODE_SIGNING_ALLOWED=NO > "$SONUC/derleme.txt" 2>&1
DURUM_DERLEME=$?
grep -E "error:|warning:|\*\* BUILD" "$SONUC/derleme.txt" | sort -u | tail -n 80

UYGULAMA="build/Build/Products/Debug-iphonesimulator/Liveink.app"
if [ "$DURUM_DERLEME" -ne 0 ] || [ ! -d "$UYGULAMA" ]; then
  echo "derleme=$DURUM_DERLEME test=$DURUM_TEST" > "$SONUC/OZET.txt"
  exit 1
fi

resim() {
  local cihaz="$1" ad="$2"
  xcrun simctl io "$cihaz" screenshot "$SONUC/$ad.png" >/dev/null 2>&1 || return 0
  sips -s format jpeg -s formatOptions 72 -Z 1500 "$SONUC/$ad.png" --out "$SONUC/$ad.jpg" >/dev/null 2>&1 && rm -f "$SONUC/$ad.png"
}

dene() {
  local cihaz="$1" etiket="$2"
  shift 2
  echo "== $etiket simülatörü =="
  xcrun simctl boot "$cihaz" >/dev/null 2>&1 || true
  xcrun simctl bootstatus "$cihaz" -b >/dev/null 2>&1 || true
  xcrun simctl install "$cihaz" "$UYGULAMA"
  xcrun simctl privacy "$cihaz" grant microphone "$PAKET" >/dev/null 2>&1 || true
  xcrun simctl privacy "$cihaz" grant camera "$PAKET" >/dev/null 2>&1 || true
  for tur in "$@"; do
    local sunucu="canli"
    [ "$tur" = "deneme" ] && sunucu="deneme"
    xcrun simctl terminate "$cihaz" "$PAKET" >/dev/null 2>&1 || true
    sleep 2
    xcrun simctl launch "$cihaz" "$PAKET" -liveinkDeneme YES -liveinkSunucu "$sunucu" -liveinkTur "$tur" >/dev/null
    sleep "$BEKLE"
    resim "$cihaz" "$etiket-$tur"
    if [ "$tur" = "iframe" ]; then
      sleep 6
      resim "$cihaz" "$etiket-$tur-sonra"
    fi
  done
  sleep 3
  local veri
  veri="$(xcrun simctl get_app_container "$cihaz" "$PAKET" data 2>/dev/null)"
  for dosya in "$veri"/Documents/deneme-*.json; do
    [ -f "$dosya" ] && cp "$dosya" "$SONUC/$etiket-$(basename "$dosya")"
  done
  xcrun simctl spawn "$cihaz" log show --last 20m --style compact --predicate 'subsystem == "com.liveink.app"' > "$SONUC/$etiket-gunluk.txt" 2>&1 || true
  xcrun simctl shutdown "$cihaz" >/dev/null 2>&1 || true
}

dene "$IPHONE" iphone canli deneme iframe canli2
if [ -n "$IPAD" ]; then
  dene "$IPAD" ipad canli deneme
fi

echo "derleme=$DURUM_DERLEME test=$DURUM_TEST" > "$SONUC/OZET.txt"
ls -la "$SONUC"
[ "$DURUM_TEST" -eq 0 ] || exit 1
exit 0
