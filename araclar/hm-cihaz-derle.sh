#!/bin/bash
# SORU133 (Hat HMI): CİHAZ derlemesi (Release, imzasız, generic/platform=iOS) — Metal katmanı / UIWindow kancası cihaz SDK'sında da derleniyor
# mu + Info.plist'te CADisableMinimumFrameDurationOnPhone (120 Hz). Sonuç: $SONUC/hm-cihaz-*.txt; OZET.txt'ye bir satır. TestFlight'a YÜKLEMEZ.
set -uo pipefail
KOK="$(cd "$(dirname "$0")/.." && pwd)"
SONUC="${SONUC:-$KOK/sonuc}"
GECICI="${RUNNER_TEMP:-$(mktemp -d)}"
mkdir -p "$SONUC"
cd "$KOK"
P=(-project Liveink.xcodeproj); [ -d Liveink.xcworkspace ] && P=(-workspace Liveink.xcworkspace)
xcodebuild build "${P[@]}" -scheme Liveink -configuration Release -destination 'generic/platform=iOS' \
  -derivedDataPath "$GECICI/dd-hm" CODE_SIGNING_ALLOWED=NO > "$SONUC/hm-cihaz-derleme.txt" 2>&1
DURUM=$?
grep -E "error:|\*\* BUILD" "$SONUC/hm-cihaz-derleme.txt" | sort -u | tail -n 40
A="$GECICI/dd-hm/Build/Products/Release-iphoneos/Liveink.app"
HZ="?"
if [ -f "$A/Info.plist" ]; then
  plutil -p "$A/Info.plist" > "$GECICI/info-hm.txt" 2>&1
  HZ="$(grep -E '"CADisableMinimumFrameDurationOnPhone"' "$GECICI/info-hm.txt" | sed -E 's/.*=> //')"
  { echo "HizliMurekkep sembolleri: $(nm "$A/Liveink" 2>/dev/null | grep -c 'HizliMurekkep')"
    echo "Metal bağı: $(otool -L "$A/Liveink" 2>/dev/null | grep -c 'Metal.framework')"
    echo "ikili bayt: $(stat -f %z "$A/Liveink")"; } > "$SONUC/hm-cihaz-semboller.txt" 2>&1
fi
echo "hm-cihaz derleme=$DURUM 120Hz-anahtari=$HZ (beklenen 1)" >> "$SONUC/OZET.txt"
cat "$SONUC/hm-cihaz-semboller.txt" 2>/dev/null
[ "$DURUM" -eq 0 ]
