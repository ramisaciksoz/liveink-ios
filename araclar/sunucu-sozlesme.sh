#!/bin/bash
set -uo pipefail
KOK="$(cd "$(dirname "$0")/.." && pwd)"
ayar() { sed -n "s/^ *$1: *\"\{0,1\}\([^ #\"]*\).*/\1/p" "$KOK/project.yml" | head -1; }
ADRES="${ADRES:-https://$(ayar LIVEINK_ALAN_ADI):$(ayar LIVEINK_DENEME_PORTU)}"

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
google_cevabi() {
  local konum durum sonuc donus
  konum="$(curl -s -o /dev/null -w '%{redirect_url}' --max-time 20 "$ADRES/api/google?uygulama=1&kanit=$(kanit_uret)")"
  case "$konum" in
    https://accounts.google.com/*)
      durum="$(curl -s -o /tmp/google.html -w '%{http_code}' --max-time 20 -A 'Mozilla/5.0 (iPhone; CPU iPhone OS 18_7 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.7 Mobile/15E148 Safari/604.1' "$konum")"
      if grep -q -i "redirect_uri_mismatch" /tmp/google.html || [ "$durum" = "400" ]; then sonuc="HATA (redirect_uri_mismatch: Google Cloud'da bu adın dönüş adresi yok)"; else sonuc="tamam"; fi
      ;;
    *) durum="-"; sonuc="Google'a gitmedi: $(printf '%s' "$konum" | cut -c1-80)" ;;
  esac
  donus="$(python3 -c "import sys, urllib.parse as u; q = u.parse_qs(u.urlparse(sys.argv[1]).query); print(q.get('redirect_uri', ['?'])[0])" "$konum" 2>/dev/null)"
  printf '%-28s %s %s\n    dönüş adresi: %s\n    beklenen: tamam\n' "google (Google'ın cevabı)" "$durum" "$sonuc" "$donus"
}
google_cevabi
bak "uygulama giris sahte kod" "/api/uygulama/giris?kod=$(kanit_uret)&dogrula=$(kanit_uret)" "302 /?hata=..."
bak "hesap-sil sayfasi" "/hesap-sil" "200"
bak "hesap-sil en" "/hesap-sil?dil=en" "200"
bak "gizlilik" "/gizlilik" "200"
bak "privacy" "/privacy" "200"
bak "hesap-sil api (girişsiz)" "/api/hesap-sil" "girişsiz: 401/403 ya da özet"
echo
echo "Apple ile giriş (ANA CHAT cevabı 22 Ara):"
apple_post() {
  local ad="$1" govde="$2" beklenen="$3" durum
  durum="$(curl -s -o /tmp/apple.txt -w '%{http_code}' --max-time 20 -X POST -H 'Content-Type: application/json' -d "$govde" "$ADRES/api/uygulama/apple" 2>&1)"
  printf '%-28s %s %s\n    beklenen: %s\n' "$ad" "$durum" "$(head -c 120 /tmp/apple.txt | tr -d '\n')" "$beklenen"
}
apple_post "apple uç (boş istek)" '{}' '400 dogrulanamadi ya da 409 kurulu-degil (404 = yeni kod çalışmıyor)'
apple_post "apple uç (sahte kimlik)" "{\"kimlik\":\"a.b.c\",\"yetki\":\"x\",\"nonce\":\"$(kanit_uret)\",\"kanit\":\"$(kanit_uret)\",\"ad\":\"\"}" '400 dogrulanamadi ya da 409 kurulu-degil'
DURUM="$(curl -s -o /dev/null -w '%{http_code}' --max-time 20 "$ADRES/api/uygulama/apple")"
printf '%-28s %s\n    beklenen: 405\n' "apple uç (GET)" "$DURUM"
bak "apple dugme adresi (disarida)" "/api/apple" "302 /"
ME="$(curl -s --max-time 20 "$ADRES/api/me" | python3 -c 'import json,sys
try:
    d = json.load(sys.stdin)
    print({k: d.get(k) for k in ("google", "apple") if isinstance(d, dict)})
    print("    tüm alanlar:", {k: (v if isinstance(v, (bool, int)) or v is None else type(v).__name__) for k, v in d.items()} if isinstance(d, dict) else type(d).__name__)
except Exception as e:
    print("okunamadı", e)')"
printf '%-28s %s\n    beklenen: apple True (ayar girilince)\n' "/api/me (girişsiz)" "$ME"
