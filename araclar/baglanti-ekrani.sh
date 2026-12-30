#!/bin/bash
# Bağlantı ekranı denemesi: uygulama hiç açılamayan bir adresi açar (liveinkapp.com:80'e TLS, hemen düşer); yerel "Bağlantı bekleniyor" ekranı çıkar.
# iPhone 6.3" ve iPad 13"; açık / koyu, Türkçe / İngilizce görüntüler ve yeniden deneme olayları (1 → 3 → 7 → 15 sn) SONUC'a yazılır.
set -uo pipefail

KOK="$(cd "$(dirname "$0")/.." && pwd)"
SONUC="${SONUC:-$KOK/sonuc}"
ayar() { sed -n "s/^ *$1: *\"\{0,1\}\([^ #\"]*\).*/\1/p" "$KOK/project.yml" | head -1; }
PAKET="$(ayar LIVEINK_KIMLIK)"
ADRES="https://$(ayar LIVEINK_ALAN_ADI):80/"
mkdir -p "$SONUC"
cd "$KOK"
PROJE=(-project Liveink.xcodeproj); [ -d Liveink.xcworkspace ] && PROJE=(-workspace Liveink.xcworkspace)  # SORU123: CocoaPods (ML Kit) varsa workspace

{
  xcodebuild -version
  sw_vers
  echo "açılan adres: $ADRES"
} > "$SONUC/ortam.txt" 2>&1

xcodebuild build "${PROJE[@]}" -scheme Liveink -configuration Debug \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath build CODE_SIGNING_ALLOWED=NO \
  > "$SONUC/derleme.txt" 2>&1 || { echo "derleme olmadı" | tee "$SONUC/HATA.txt"; tail -n 40 "$SONUC/derleme.txt"; exit 1; }
UYGULAMA="build/Build/Products/Debug-iphonesimulator/Liveink.app"

CIHAZLAR="$(xcrun simctl list devices available -j)"
IPHONE="$(echo "$CIHAZLAR" | python3 araclar/cihaz-sec.py iPhone 'Pro$')"
IPAD="$(echo "$CIHAZLAR" | python3 araclar/cihaz-sec.py iPad)"
printf 'iPhone: %s\niPad: %s\n' "$IPHONE" "$IPAD" | tee -a "$SONUC/ortam.txt"

hazirla() {
  local cihaz="$1"
  xcrun simctl boot "$cihaz" >/dev/null 2>&1 || true
  xcrun simctl bootstatus "$cihaz" -b >/dev/null 2>&1 || true
  xcrun simctl status_bar "$cihaz" override --time "9:41" --dataNetwork wifi --wifiMode active --wifiBars 3 \
    --cellularMode active --cellularBars 4 --operatorName " " --batteryState charged --batteryLevel 100 >/dev/null 2>&1 || true
  xcrun simctl install "$cihaz" "$UYGULAMA"
}

cek() {  # cihaz ad tema dil bekleme
  local cihaz="$1" ad="$2" tema="$3" dil="$4" bekle="$5" yer veri
  case "$dil" in tr) yer="tr_TR" ;; *) yer="en_US" ;; esac
  xcrun simctl terminate "$cihaz" "$PAKET" >/dev/null 2>&1 || true
  xcrun simctl ui "$cihaz" appearance "$tema" >/dev/null 2>&1 || true
  veri="$(xcrun simctl get_app_container "$cihaz" "$PAKET" data 2>/dev/null)"
  [ -n "$veri" ] && rm -f "$veri/Documents/deneme-baglanti.json"
  sleep 2
  xcrun simctl launch "$cihaz" "$PAKET" -AppleLanguages "($dil)" -AppleLocale "$yer" \
    -liveinkDeneme YES -liveinkSunucu canli -liveinkTur baglanti -liveinkYol "$ADRES" >/dev/null
  sleep "$bekle"
  xcrun simctl io "$cihaz" screenshot --type=png "$SONUC/baglanti-$ad-$tema-$dil.png" >/dev/null 2>&1 || echo "baglanti-$ad-$tema-$dil çekilemedi" >> "$SONUC/HATA.txt"
  if [ -n "$veri" ] && [ -f "$veri/Documents/deneme-baglanti.json" ]; then
    cp "$veri/Documents/deneme-baglanti.json" "$SONUC/baglanti-$ad-$tema-$dil.json"
  fi
}

for satir in "iphone63|$IPHONE" "ipad13|$IPAD"; do
  ad="${satir%%|*}"
  satir="${satir#*|}"
  [ -n "$satir" ] || continue
  cihaz="${satir%%|*}"
  echo "== $ad: $satir =="
  hazirla "$cihaz"
  for tema in light dark; do
    for dil in tr en; do
      bekle=9
      if [ "$ad" = iphone63 ] && [ "$tema" = light ] && [ "$dil" = tr ]; then bekle=33; fi  # bu çekimde 4 deneme planı da görülür
      cek "$cihaz" "$ad" "$tema" "$dil" "$bekle"
    done
  done
  xcrun simctl shutdown "$cihaz" >/dev/null 2>&1 || true
done

python3 - "$SONUC" <<'PY' | tee "$SONUC/baglanti-ozet.txt"
import json, pathlib, sys
kok = pathlib.Path(sys.argv[1])
for f in sorted(kok.glob('baglanti-*.json')):
    olaylar = json.loads(f.read_text()).get('olaylar', [])
    plan = [o['deger'] for o in olaylar if o['olay'] == 'yenidenDenemePlani']
    hata = sorted({o['deger'] for o in olaylar if o['olay'] == 'yuklemeHatasi'})
    deneme = [o['deger'] + '@' + o.get('zaman', '?') for o in olaylar if o['olay'] == 'yenidenDeneme']
    print(f.name, '| plan', plan, '| hata', hata, '| denemeler', deneme)
PY

for f in "$SONUC"/*.png; do
  [ -f "$f" ] && printf '%s %s\n' "$(basename "$f")" "$(sips -g pixelWidth -g pixelHeight "$f" | awk '/pixel/ {printf "%s ", $2}')"
done | tee "$SONUC/boyutlar.txt"
