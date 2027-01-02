#!/bin/bash
# SORU133 (Hat HMI): birim testlerinden hızlı mürekkebin satırları (HM… sınıfları) + koordinat ölçümü + derleme uyarıları (yeni dosyalar) →
# $SONUC/hm-ozet.txt (günlüklere erişmeden ci-sonuc dalından okunur).
set -uo pipefail
KOK="$(cd "$(dirname "$0")/.." && pwd)"
SONUC="${SONUC:-$KOK/sonuc}"
mkdir -p "$SONUC"
T="$SONUC/birim-testleri.txt"
{
  echo "== HM testleri =="
  [ -f "$T" ] && grep -E "Test Case '-\[LiveinkTestleri\.HM|Test Case .*HM[A-Za-z]*Testleri" "$T" | sed -E 's/^.*Test Case //' | sort -u
  echo
  echo "== Hatalar (HM) =="
  [ -f "$T" ] && grep -E "error: .*(HizliMurekkep|HM[A-Z])" "$T" | sort -u | head -n 60
  echo
  echo "== Koordinat ölçümü =="
  [ -f "$T" ] && grep -E "HMKoordinat" "$T" | grep -v "Test Case" | sort -u | head -n 20
  echo
  echo "== Derleme uyarıları (hızlı mürekkep dosyaları) =="
  for f in "$SONUC/derleme.txt" "$T"; do [ -f "$f" ] && grep -E "(HizliMurekkep|Kopru|AnaGorunumDenetleyici|Uygulama)\.swift:[0-9]+:[0-9]+: (warning|error)" "$f"; done | sort -u | head -n 60
  echo
  echo "== Özet =="
  [ -f "$T" ] && grep -E "Executed [0-9]+ tests|\*\* TEST" "$T" | tail -n 4
  cat "$SONUC/OZET.txt" 2>/dev/null
} > "$SONUC/hm-ozet.txt" 2>&1
cat "$SONUC/hm-ozet.txt"
exit 0
