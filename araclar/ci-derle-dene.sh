#!/bin/bash
# g643 (ana chat) GEÇİCİ TANI — yalnız g643-storekit dalında, main'e GİRMEZ: StoreKitTest (MagazaTestleri) hangi iOS simülatöründe çalışıyor?
# Bir kez derler (build-for-testing), sonra her iOS çalışma zamanından bir iPhone'da yalnız MagazaTestleri'ni koşar (yeniden eskiye, en çok 4).
set -uo pipefail
KOK="$(cd "$(dirname "$0")/.." && pwd)"
SONUC="${SONUC:-$KOK/sonuc}"
mkdir -p "$SONUC"
cd "$KOK"
PROJE=(-project Liveink.xcodeproj); [ -d Liveink.xcworkspace ] && PROJE=(-workspace Liveink.xcworkspace)
{ xcodebuild -version; sw_vers; echo; xcrun simctl list runtimes; } > "$SONUC/ortam.txt" 2>&1
cat "$SONUC/ortam.txt"
xcrun simctl list devices available -j | python3 -c '
import json, re, sys
v = json.load(sys.stdin); en = {}
for rt, cs in v.get("devices", {}).items():
    m = re.search(r"iOS-(\d+)-(\d+)(?:-(\d+))?", rt)
    if not m or int(m.group(1)) < 17: continue
    k = tuple(int(x or 0) for x in m.groups())
    ip = [c for c in cs if c.get("isAvailable") and c.get("name", "").startswith("iPhone")]
    if ip: en[k] = (rt, ip[0])
for k in sorted(en, reverse=True)[:1]:
    rt, c = en[k]; print(c["udid"] + "|" + c["name"] + "|" + rt)
' > "$SONUC/cihazlar.txt"
cat "$SONUC/cihazlar.txt"
xcodebuild build-for-testing "${PROJE[@]}" -scheme Liveink -destination "generic/platform=iOS Simulator" \
  -derivedDataPath build CODE_SIGNING_ALLOWED=NO > "$SONUC/derleme.txt" 2>&1
D=$?
echo "derleme=$D" > "$SONUC/OZET.txt"
if [ "$D" -ne 0 ]; then grep -E "error:" "$SONUC/derleme.txt" | head -40; exit 0; fi
while IFS='|' read -r U AD RT; do
  [ -n "$U" ] || continue
  K="$(echo "$RT" | sed 's/.*SimRuntime\.//')"
  xcodebuild test-without-building "${PROJE[@]}" -scheme Liveink -destination "platform=iOS Simulator,id=$U" \
    -only-testing:LiveinkTestleri/KontrolTestleri -only-testing:LiveinkTestleri/MagazaTestleri -derivedDataPath build CODE_SIGNING_ALLOWED=NO > "$SONUC/magaza-$K.txt" 2>&1
  S=$?
  Y="$(grep -E "Executed [0-9]+ tests" "$SONUC/magaza-$K.txt" | tail -1 | sed 's/^[[:space:]]*//')"
  echo "$K ($AD): çıkış=$S · $Y" | tee -a "$SONUC/OZET.txt"
  grep -E "Test Case .*(failed|passed)|SKTestSession\]|KONTROL:" "$SONUC/magaza-$K.txt" | sort | uniq -c | head -30 >> "$SONUC/OZET.txt"
done < "$SONUC/cihazlar.txt"
cat "$SONUC/OZET.txt"
exit 0
