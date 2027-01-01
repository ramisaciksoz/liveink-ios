#!/bin/bash
# SORU132 (Hat EP2): iOS 27 SDK'sındaki ScreenCaptureKit'in GERÇEK yüzeyi (başlıklar, Swift arayüzü, .tbd) + WebKit'te getDisplayMedia izi
# + EkranYakalayici.swift'in tek başına tür denetimi (cihaz ve simülatör için — tüm uygulamayı derlemeden, hızlı). Yalnız bilgi; derlemeyi durdurmaz.
set -uo pipefail
KOK="$(cd "$(dirname "$0")/.." && pwd)"
SONUC="${SONUC:-$KOK/sonuc}"
mkdir -p "$SONUC/sdk"
cd "$KOK"
{
  xcodebuild -version
  echo "iphoneos SDK: $(xcrun --sdk iphoneos --show-sdk-version)"
  echo "iphonesimulator SDK: $(xcrun --sdk iphonesimulator --show-sdk-version)"
  sw_vers
  xcrun swiftc --version
} > "$SONUC/sdk/surumler.txt" 2>&1
IOS_SDK="$(xcrun --sdk iphoneos --show-sdk-path)"
SIM_SDK="$(xcrun --sdk iphonesimulator --show-sdk-path)"
F="$IOS_SDK/System/Library/Frameworks/ScreenCaptureKit.framework"
ls -laR "$F" > "$SONUC/sdk/sck-liste.txt" 2>&1
ls -la "$SIM_SDK/System/Library/Frameworks/ScreenCaptureKit.framework" > "$SONUC/sdk/sck-sim-liste.txt" 2>&1
cat "$F"/Headers/*.h > "$SONUC/sdk/sck-basliklar.h" 2>&1
find "$F" "$IOS_SDK/usr/lib/swift" -path "*ScreenCaptureKit*" -name "*.swiftinterface" 2>/dev/null | head -4 | while read -r x; do echo "=== $x"; cat "$x"; done > "$SONUC/sdk/sck-swiftinterface.txt" 2>&1
head -c 20000 "$F"/ScreenCaptureKit.tbd > "$SONUC/sdk/sck-tbd.txt" 2>&1
xcrun swift-synthesize-interface -sdk "$IOS_SDK" -target arm64-apple-ios27.0 -module-name ScreenCaptureKit > "$SONUC/sdk/sck-swift-arayuz.txt" 2>&1 || true
W="$IOS_SDK/System/Library/Frameworks/WebKit.framework"
grep -rn -i "displaycapture\|getDisplayMedia\|screencapture\|screenCapture" "$W/Headers" > "$SONUC/sdk/webkit-ekran.txt" 2>&1 || true
grep -rn -i "JSHandle\|callAsyncJavaScript" "$W/Headers" | head -40 > "$SONUC/sdk/webkit-js.txt" 2>&1 || true
xcrun simctl list runtimes > "$SONUC/sdk/simulatorler.txt" 2>&1
D="Liveink/Kaynak/EkranYakalayici.swift"
if [ -f "$D" ]; then
  for hedef in "arm64-apple-ios27.0:$IOS_SDK" "arm64-apple-ios16.4:$IOS_SDK" "arm64-apple-ios27.0-simulator:$SIM_SDK"; do
    t="${hedef%%:*}"; s="${hedef#*:}"
    echo "== $t" >> "$SONUC/sdk/tur-denetimi.txt"
    xcrun swiftc -typecheck -sdk "$s" -target "$t" -swift-version 5 "$D" >> "$SONUC/sdk/tur-denetimi.txt" 2>&1
    echo "çıkış=$?" >> "$SONUC/sdk/tur-denetimi.txt"
  done
fi
grep -c . "$SONUC/sdk/sck-basliklar.h" > /dev/null 2>&1 && echo "başlık satırı: $(wc -l < "$SONUC/sdk/sck-basliklar.h")" > "$SONUC/sdk/OZET.txt"
grep "çıkış=" "$SONUC/sdk/tur-denetimi.txt" >> "$SONUC/sdk/OZET.txt" 2>/dev/null || true
ls -la "$SONUC/sdk"
exit 0
