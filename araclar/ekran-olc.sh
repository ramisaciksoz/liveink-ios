#!/bin/bash
# SORU132 (Hat EP2): ScreenCaptureKit'li CİHAZ derlemesi (Release, imzasız, generic/platform=iOS) — ekran paylaşma kodu cihazda derleniyor
# ve bağlanıyor mu (simülatör SDK'sında ScreenCaptureKit YOK, o kod yalnız burada derlenir) + ScreenCaptureKit ZAYIF mı bağlı (uygulama
# iOS 16.4'ten açılır; iOS 27'den eski cihazda çerçeve yok — güçlü bağ açılışı bozar) + Info.plist (screen-capture, NSScreenCaptureUsageDescription).
# Sonuç: $SONUC/ekran-*.txt; OZET.txt'ye bir satır. TestFlight'a YÜKLEMEZ.
set -uo pipefail
KOK="$(cd "$(dirname "$0")/.." && pwd)"
SONUC="${SONUC:-$KOK/sonuc}"
GECICI="${RUNNER_TEMP:-$(mktemp -d)}"
mkdir -p "$SONUC"
cd "$KOK"
P=(-project Liveink.xcodeproj); [ -d Liveink.xcworkspace ] && P=(-workspace Liveink.xcworkspace)
xcodebuild build "${P[@]}" -scheme Liveink -configuration Release -destination 'generic/platform=iOS' \
  -derivedDataPath "$GECICI/dd-ekran" CODE_SIGNING_ALLOWED=NO > "$SONUC/ekran-cihaz-derleme.txt" 2>&1
DURUM=$?
grep -E "error:|\*\* BUILD" "$SONUC/ekran-cihaz-derleme.txt" | sort -u | tail -n 40
grep -E "warning:" "$SONUC/ekran-cihaz-derleme.txt" | grep -E "Ekran|Kopru|AnaGorunum" | sort -u > "$SONUC/ekran-uyarilar.txt" || true
A="$GECICI/dd-ekran/Build/Products/Release-iphoneos/Liveink.app"
BAG="yok"
if [ -f "$A/Liveink" ]; then
  otool -l "$A/Liveink" > "$GECICI/otool-ekran.txt" 2>&1
  BAG="$(python3 - "$GECICI/otool-ekran.txt" <<'PY'
import re, sys
parcalar = open(sys.argv[1], encoding='utf-8', errors='replace').read().split('Load command')
bul = [re.search(r'cmd (LC_\w+)', p).group(1) for p in parcalar if 'ScreenCaptureKit.framework' in p and re.search(r'cmd (LC_\w+)', p)]
print(','.join(bul) if bul else 'bagsiz')
PY
)"
  otool -L "$A/Liveink" > "$SONUC/ekran-kutuphaneler.txt" 2>&1
  plutil -p "$A/Info.plist" > "$GECICI/info-ekran.txt" 2>&1
  grep -A4 '"UIBackgroundModes"' "$GECICI/info-ekran.txt" > "$SONUC/ekran-infoplist.txt"
  grep '"NSScreenCaptureUsageDescription"' "$GECICI/info-ekran.txt" >> "$SONUC/ekran-infoplist.txt"
  { echo "EkranYakalayici sembolü: $(nm "$A/Liveink" 2>/dev/null | grep -c 'EkranYakalayici')"
    echo "ScreenCaptureKit'ten alınan semboller:"; nm -um "$A/Liveink" 2>/dev/null | grep -i 'ScreenCaptureKit' | head -40
    echo "ikili bayt: $(stat -f %z "$A/Liveink")"; } > "$SONUC/ekran-semboller.txt" 2>&1
fi
echo "$BAG" > "$SONUC/ekran-bag.txt"
SIM="build/Build/Products/Debug-iphonesimulator/Liveink.app"
[ -d "$SIM" ] && { for f in "$SIM/Liveink" "$SIM/Liveink.debug.dylib"; do [ -f "$f" ] && otool -L "$f"; done | grep -c ScreenCaptureKit > "$SONUC/ekran-simulator-bag.txt"; } || true
echo "ekran-cihaz derleme=$DURUM bag=$BAG (beklenen LC_LOAD_WEAK_DYLIB)" >> "$SONUC/OZET.txt"
cat "$SONUC/ekran-bag.txt" "$SONUC/ekran-infoplist.txt" 2>/dev/null
[ "$DURUM" -eq 0 ] && [ "$BAG" = "LC_LOAD_WEAK_DYLIB" ]
