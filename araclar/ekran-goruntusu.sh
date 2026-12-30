#!/bin/bash
# Mağaza ekran görüntüleri: iPhone 6.9" ve iPad 13" simülatöründe uygulama, örnek defteri (DEFTER) misafir olarak açar.
# Her çekimde sayfa betiği (-liveinkJS) istenen sayfaya gider; görüntüler tam çözünürlüklü PNG olarak SONUC'a yazılır.
set -uo pipefail

KOK="$(cd "$(dirname "$0")/.." && pwd)"
SONUC="${SONUC:-$KOK/sonuc}"
ayar() { sed -n "s/^ *$1: *\"\{0,1\}\([^ #\"]*\).*/\1/p" "$KOK/project.yml" | head -1; }
PAKET="$(ayar LIVEINK_KIMLIK)"
DEFTER="${DEFTER:-3ZYAMQ}"
BEKLE="${BEKLE:-24}"
mkdir -p "$SONUC"
cd "$KOK"
PROJE=(-project Liveink.xcodeproj); [ -d Liveink.xcworkspace ] && PROJE=(-workspace Liveink.xcworkspace)  # SORU123: CocoaPods (ML Kit) varsa workspace

{
  xcodebuild -version
  sw_vers
} > "$SONUC/ortam.txt" 2>&1

xcodebuild build "${PROJE[@]}" -scheme Liveink -configuration Debug \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath build CODE_SIGNING_ALLOWED=NO \
  > "$SONUC/derleme.txt" 2>&1 || { echo "derleme olmadı" | tee "$SONUC/HATA.txt"; tail -n 40 "$SONUC/derleme.txt"; exit 1; }
UYGULAMA="build/Build/Products/Debug-iphonesimulator/Liveink.app"

CIHAZLAR="$(xcrun simctl list devices available -j)"
IPHONE_BUYUK="$(echo "$CIHAZLAR" | python3 araclar/cihaz-sec.py iPhone 'Pro Max')"   # 6.9"
IPHONE_ORTA="$(echo "$CIHAZLAR" | python3 araclar/cihaz-sec.py iPhone 'Pro$')"       # 6.3" (Apple'ın zorunlu iPhone boyu)
IPAD_SATIR="$(echo "$CIHAZLAR" | python3 araclar/cihaz-sec.py iPad)"                  # 13"
printf 'iPhone büyük: %s\niPhone orta: %s\niPad: %s\n' "$IPHONE_BUYUK" "$IPHONE_ORTA" "$IPAD_SATIR" | tee -a "$SONUC/ortam.txt"

SAYFA='const b = ms => new Promise(r => setTimeout(r, ms)); const i = document.getElementById("pageInput"); if (!i) return "sayfa kutusu yok"; i.value = "%s"; i.dispatchEvent(new Event("change", {bubbles: true})); await b(3000);'
BETIK_TAHTA="$(printf "$SAYFA" 2) return 'sayfa ' + i.value + '/' + i.max;"
BETIK_PDF="$(printf "$SAYFA" 1) return 'sayfa ' + i.value + '/' + i.max;"
BETIK_KALEM="$(printf "$SAYFA" 2) const k = document.getElementById('pen'); if (k) k.click(); await b(1500); const m = document.querySelector('.km2Kart'); return 'sayfa ' + i.value + ' menü ' + (m ? (m.offsetParent !== null) : 'yok');"

cek() {
  local cihaz="$1" ad="$2" dil="$3" sira="$4" betik="$5" yer
  case "$dil" in tr) yer="tr_TR" ;; *) yer="en_US" ;; esac
  xcrun simctl terminate "$cihaz" "$PAKET" >/dev/null 2>&1 || true
  sleep 2
  xcrun simctl launch "$cihaz" "$PAKET" -AppleLanguages "($dil)" -AppleLocale "$yer" \
    -liveinkDeneme YES -liveinkSunucu canli -liveinkTur ekran \
    -liveinkYol "/tahta?oda=$DEFTER&ad=Elif" -liveinkJS "$betik" >/dev/null
  sleep "$BEKLE"
  xcrun simctl io "$cihaz" screenshot --type=png "$SONUC/$ad-$dil-$sira.png" >/dev/null 2>&1 || echo "$ad-$dil-$sira çekilemedi" >> "$SONUC/HATA.txt"
  local veri
  veri="$(xcrun simctl get_app_container "$cihaz" "$PAKET" data 2>/dev/null)"
  [ -f "$veri/Documents/deneme-ekran.json" ] && cp "$veri/Documents/deneme-ekran.json" "$SONUC/$ad-$dil-$sira.json"
}

hazirla() {
  local cihaz="$1"
  xcrun simctl boot "$cihaz" >/dev/null 2>&1 || true
  xcrun simctl bootstatus "$cihaz" -b >/dev/null 2>&1 || true
  xcrun simctl ui "$cihaz" appearance light >/dev/null 2>&1 || true
  xcrun simctl status_bar "$cihaz" override --time "9:41" --dataNetwork wifi --wifiMode active --wifiBars 3 \
    --cellularMode active --cellularBars 4 --operatorName " " --batteryState charged --batteryLevel 100 >/dev/null 2>&1 || true
  xcrun simctl install "$cihaz" "$UYGULAMA"
  xcrun simctl privacy "$cihaz" grant microphone "$PAKET" >/dev/null 2>&1 || true
  xcrun simctl privacy "$cihaz" grant camera "$PAKET" >/dev/null 2>&1 || true
}

for satir in "iphone69|$IPHONE_BUYUK" "iphone63|$IPHONE_ORTA" "ipad13|$IPAD_SATIR"; do
  ad="${satir%%|*}"
  satir="${satir#*|}"
  [ -n "$satir" ] || continue
  cihaz="${satir%%|*}"
  echo "== $ad: $satir =="
  hazirla "$cihaz"
  for dil in tr en; do
    cek "$cihaz" "$ad" "$dil" 1 "$BETIK_TAHTA"
    cek "$cihaz" "$ad" "$dil" 2 "$BETIK_PDF"
    cek "$cihaz" "$ad" "$dil" 3 "$BETIK_KALEM"
  done
  xcrun simctl shutdown "$cihaz" >/dev/null 2>&1 || true
done

for f in "$SONUC"/*.png; do
  [ -f "$f" ] && printf '%s %s\n' "$(basename "$f")" "$(sips -g pixelWidth -g pixelHeight "$f" | awk '/pixel/ {printf "%s ", $2}')"
done | tee "$SONUC/boyutlar.txt"
ls -la "$SONUC"
