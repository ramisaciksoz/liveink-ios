#!/bin/bash
set -uo pipefail

KOK="$(cd "$(dirname "$0")/.." && pwd)"
SONUC="${SONUC:-$KOK/sonuc}"
ayar() { sed -n "s/^ *$1: *\"\{0,1\}\([^ #\"]*\).*/\1/p" "$KOK/project.yml" | head -1; }
PAKET="$(ayar LIVEINK_KIMLIK)"
ALAN="$(ayar LIVEINK_ALAN_ADI)"
ESKI="$(ayar LIVEINK_ESKI_ALAN_ADI)"
PORTU="$(ayar LIVEINK_DENEME_PORTU)"
BEKLE="${BEKLE:-20}"
mkdir -p "$SONUC"
cd "$KOK"
PROJE=(-project Liveink.xcodeproj); [ -d Liveink.xcworkspace ] && PROJE=(-workspace Liveink.xcworkspace)  # SORU123: CocoaPods (ML Kit) varsa workspace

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
  "${PROJE[@]}" -scheme Liveink \
  -destination "platform=iOS Simulator,id=$IPHONE" \
  -skip-testing:LiveinkTestleri/MagazaTestleri \
  -derivedDataPath build CODE_SIGNING_ALLOWED=NO > "$SONUC/birim-testleri.txt" 2>&1
DURUM_TEST=$?
grep -E "error:|Test Case .*(passed|failed)|Executed|\*\* TEST" "$SONUC/birim-testleri.txt" | tail -n 80
# g643 (ana chat): MagazaTestleri (StoreKitTest) bu bulut Mac'inin iOS 27.0 / 27.1 / 27.2 simülatörlerinde ürün YÜKLEMİYOR (0 ürün — Liveink.storekit'in 4.0
# ve 6.3 biçiminde de); derlemeyi durdurmasın diye AYRI ve "bilgi" olarak koşar (OZET'te magaza=…). Gerçek satın alma denemesi TestFlight sandbox'ta.
echo "== Mağaza testleri (bilgi — derlemeyi durdurmaz) =="
xcodebuild test-without-building \
  "${PROJE[@]}" -scheme Liveink \
  -destination "platform=iOS Simulator,id=$IPHONE" \
  -only-testing:LiveinkTestleri/MagazaTestleri \
  -derivedDataPath build CODE_SIGNING_ALLOWED=NO > "$SONUC/magaza-testleri.txt" 2>&1
DURUM_MAGAZA=$?
grep -E "Test Case .*(passed|failed)|Executed" "$SONUC/magaza-testleri.txt" | tail -n 20

echo "== Derleme =="
xcodebuild build \
  "${PROJE[@]}" -scheme Liveink -configuration Debug \
  -destination "platform=iOS Simulator,id=$IPHONE" \
  -derivedDataPath build CODE_SIGNING_ALLOWED=NO > "$SONUC/derleme.txt" 2>&1
DURUM_DERLEME=$?
grep -E "error:|warning:|\*\* BUILD" "$SONUC/derleme.txt" | sort -u | tail -n 80

UYGULAMA="build/Build/Products/Debug-iphonesimulator/Liveink.app"
if [ "$DURUM_DERLEME" -ne 0 ] || [ ! -d "$UYGULAMA" ]; then
  echo "derleme=$DURUM_DERLEME test=$DURUM_TEST magaza=${DURUM_MAGAZA:-?} (bilgi)" > "$SONUC/OZET.txt"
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
  local oge tur yol sunucu
  for oge in "$@"; do
    tur="${oge%%:*}"
    yol=""
    case "$oge" in *:*) yol="${oge#*:}" ;; esac
    sunucu="deneme"
    case "$tur" in canli*|iframe) sunucu="canli" ;; esac
    local ek=()
    [ -n "$yol" ] && ek+=(-liveinkYol "$yol")
    [ "$tur" = "giris" ] && ek+=(-liveinkTikla "Giriş yap|Sign in")
    xcrun simctl terminate "$cihaz" "$PAKET" >/dev/null 2>&1 || true
    sleep 2
    xcrun simctl launch "$cihaz" "$PAKET" -AppleLanguages "(tr)" -AppleLocale tr_TR \
      -liveinkDeneme YES -liveinkSunucu "$sunucu" -liveinkTur "$tur" ${ek[@]+"${ek[@]}"} >/dev/null
    sleep "$BEKLE"
    if [ "$tur" = "iframe" ]; then
      sleep 12
    fi
    resim "$cihaz" "$etiket-$tur"
  done
  sleep 3
  local veri
  veri="$(xcrun simctl get_app_container "$cihaz" "$PAKET" data 2>/dev/null)"
  for dosya in "$veri"/Documents/deneme-*.json; do
    [ -f "$dosya" ] && cp "$dosya" "$SONUC/$etiket-$(basename "$dosya")"
  done
  xcrun simctl spawn "$cihaz" log show --last 20m --style compact --predicate "subsystem == \"$PAKET\"" > "$SONUC/$etiket-gunluk.txt" 2>&1 || true
  xcrun simctl shutdown "$cihaz" >/dev/null 2>&1 || true
}

ADRES="https://$ALAN:$PORTU" bash araclar/sunucu-sozlesme.sh > "$SONUC/sunucu-sozlesme.txt" 2>&1 || true

IPHONE_DENEMELER="${IPHONE_DENEMELER:-canli giris hesapsil:/hesap-sil gizlilik:/gizlilik${ESKI:+ canli-eskiad:https://$ESKI/gizlilik}}"
IPAD_DENEMELER="${IPAD_DENEMELER:-giris}"
# shellcheck disable=SC2086
dene "$IPHONE" iphone $IPHONE_DENEMELER
if [ -n "$IPAD" ] && [ "${IPAD_ATLA:-0}" != 1 ]; then  # IPAD_ATLA=1: yalnız iPhone (SORU123 mlkit iş akışı, kısa)
  # shellcheck disable=SC2086
  dene "$IPAD" ipad $IPAD_DENEMELER
fi

echo "derleme=$DURUM_DERLEME test=$DURUM_TEST magaza=${DURUM_MAGAZA:-?} (bilgi)" > "$SONUC/OZET.txt"
ls -la "$SONUC"
[ "$DURUM_TEST" -eq 0 ] || exit 1
exit 0
