#!/bin/bash
set -uo pipefail
ADRES="${ADRES:-https://liveink.duckdns.org:4443}"

kanit_uret() {
  python3 -c "import base64,hashlib,os; v=base64.urlsafe_b64encode(os.urandom(32)).rstrip(b'=').decode(); print(base64.urlsafe_b64encode(hashlib.sha256(v.encode()).digest()).rstrip(b'=').decode())"
}

bak() {
  local ad="$1" yol="$2" beklenen="$3"
  local cikti durum yer
  cikti="$(curl -s -o /dev/null -D - --max-time 20 "$ADRES$yol" 2>&1)"
  durum="$(printf '%s\n' "$cikti" | awk 'toupper($1) ~ /^HTTP/ {k=$2} END {print k}')"
  yer="$(printf '%s\n' "$cikti" | awk 'tolower($1)=="location:" {print $2}' | tr -d '\r' | cut -c1-110)"
  printf '%-28s %s %s\n    beklenen: %s\n' "$ad" "${durum:-?}" "${yer:-}" "$beklenen"
}

echo "Sunucu: $ADRES"
echo "Zaman: $(date -u +%FT%TZ)"
echo
bak "google bozuk kanit" "/api/google?uygulama=1&kanit=bozuk" "302 liveink://giris?hata=dogrulanamadi"
bak "google gecerli kanit" "/api/google?uygulama=1&kanit=$(kanit_uret)" "302 accounts.google.com... (ya da liveink://giris?hata=kurulu-degil)"
bak "uygulama giris sahte kod" "/api/uygulama/giris?kod=$(kanit_uret)&dogrula=$(kanit_uret)" "302 /?hata=..."
bak "hesap-sil sayfasi" "/hesap-sil" "200"
bak "hesap-sil en" "/hesap-sil?dil=en" "200"
bak "gizlilik" "/gizlilik" "200"
bak "privacy" "/privacy" "200"
bak "hesap-sil api (girişsiz)" "/api/hesap-sil" "girişsiz: 401/403 ya da özet"
echo
echo "Apple ile giriş ucu (ANA CHAT'ten istekler iOS-2):"
CEVAP="$(curl -s -o /tmp/apple.txt -w '%{http_code}' --max-time 20 -X POST -H 'Content-Type: application/json' -d '{}' "$ADRES/api/uygulama/apple" 2>&1)"
printf '%-28s %s %s\n    beklenen: 4xx {"hata":...} (yoksa 404 = henüz yazılmadı)\n' "apple uç (boş istek)" "$CEVAP" "$(head -c 160 /tmp/apple.txt | tr -d '\n')"
