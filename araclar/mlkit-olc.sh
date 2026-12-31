#!/bin/bash
# SORU123 (Hat U-MK): ML Kit'li CİHAZ derlemesi (Release, imzasız) — derleniyor ve bağlanıyor mu + uygulama boyu ÖNCE (origin/main) / SONRA (bu dal).
# Simülatörde ML Kit yok (Podfile), bu yüzden ML Kit kodunun derlendiğini ancak cihaz derlemesi gösterir. Sonuç: $SONUC/mlkit-*.txt, boyut.json
set -uo pipefail
KOK="$(cd "$(dirname "$0")/.." && pwd)"
SONUC="${SONUC:-$KOK/sonuc}"
GECICI="${RUNNER_TEMP:-$(mktemp -d)}"
mkdir -p "$SONUC"

derle() {  # $1 klasör  $2 etiket → $SONUC/mlkit-cihaz-<etiket>.txt
  local d="$1" e="$2" p
  (
    cd "$d" || exit 1
    xcodegen generate > /dev/null || exit 1
    if [ -f Podfile ]; then pod install > "$SONUC/mlkit-pod-$e.txt" 2>&1 || exit 1; fi
    p=(-project Liveink.xcodeproj); [ -d Liveink.xcworkspace ] && p=(-workspace Liveink.xcworkspace)
    xcodebuild build "${p[@]}" -scheme Liveink -configuration Release -destination 'generic/platform=iOS' \
      -derivedDataPath "$GECICI/dd-$e" CODE_SIGNING_ALLOWED=NO > "$SONUC/mlkit-cihaz-$e.txt" 2>&1
  )
}

olc() {  # $1 etiket → JSON parçası
  local a="$GECICI/dd-$1/Build/Products/Release-iphoneos/Liveink.app"
  [ -d "$a" ] || { echo "\"$1\": null"; return; }
  local z="$GECICI/$1.zip" k="$GECICI/kirpik-$1" kz="$GECICI/kirpik-$1.zip"
  rm -rf "$z" "$k" "$kz"; ditto -c -k --keepParent "$a" "$z"
  ditto "$a" "$k/Liveink.app" && xcrun strip -rSTx "$k/Liveink.app/Liveink" 2>/dev/null; ditto -c -k --keepParent "$k/Liveink.app" "$kz"  # arşivdeki gibi semboller atılmış
  printf '"%s": {"app_kb": %s, "ikili_bayt": %s, "zip_bayt": %s, "kirpik_ikili_bayt": %s, "kirpik_zip_bayt": %s, "xcprivacy": %s}' "$1" \
    "$(du -sk "$a" | cut -f1)" "$(stat -f %z "$a/Liveink")" "$(stat -f %z "$z")" "$(stat -f %z "$k/Liveink.app/Liveink")" "$(stat -f %z "$kz")" \
    "$(cd "$a" && find . -name '*.xcprivacy' | sed 's/^\.\///' | python3 -c 'import json,sys; print(json.dumps([l.strip() for l in sys.stdin if l.strip()]))')"
}

cd "$KOK"
derle "$KOK" sonra; DURUM_SONRA=$?
grep -E "error:|\*\* BUILD" "$SONUC/mlkit-cihaz-sonra.txt" | sort -u | tail -n 40
git fetch -q --depth 1 origin main && git worktree add -f "$GECICI/onceki" FETCH_HEAD > /dev/null 2>&1
derle "$GECICI/onceki" once; DURUM_ONCE=$?
{
  echo "{"
  echo "\"derleme\": {\"sonra\": $DURUM_SONRA, \"once\": $DURUM_ONCE},"
  olc sonra; echo ","
  olc once; echo
  echo "}"
} > "$SONUC/boyut.json"
cat "$SONUC/boyut.json"
[ -f Podfile.lock ] && cp Podfile.lock "$SONUC/Podfile.lock"
nm -U "$GECICI/dd-sonra/Build/Products/Release-iphoneos/Liveink.app/Liveink" 2>/dev/null | grep -c -i "MLKDigitalInk" > "$SONUC/mlkit-sembol-sayisi.txt" || true
echo "mlkit-cihaz sonra=$DURUM_SONRA once=$DURUM_ONCE" >> "$SONUC/OZET.txt"
[ "$DURUM_SONRA" -eq 0 ]
