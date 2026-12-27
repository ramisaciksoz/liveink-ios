#!/bin/bash
# Yerel ses C çekirdeğinin denemesi (iOS'tan bağımsız): libopus + YerelSesC + araclar/yerelses-deneme.c → çalıştır.
# Linux / macOS: bash araclar/yerelses-deneme.sh   (CC değişkeniyle derleyici seçilebilir)
set -euo pipefail
KOK="$(cd "$(dirname "$0")/.." && pwd)"
read -r -a CC <<< "${CC:-cc}"  # CC="gcc -fsanitize=address,undefined" gibi bayraklı da olabilir
GECICI="$(mktemp -d)"
trap 'rm -rf "$GECICI"' EXIT
O="$KOK/ucuncu-taraf/opus"
BAYRAK=(-O2 -std=c11 -D_GNU_SOURCE -DOPUS_BUILD -DUSE_ALLOCA -DHAVE_LRINTF -DHAVE_LRINT -I"$O/include" -I"$O/celt" -I"$O/silk" -I"$O/silk/float" -I"$O/src")
find "$O" -name '*.c' | while read -r f; do
  "${CC[@]}" -c -w "${BAYRAK[@]}" "$f" -o "$GECICI/$(echo "${f#$O/}" | tr '/' '_').o"
done
"${CC[@]}" "${BAYRAK[@]}" -Wall -Wextra -I"$KOK/YerelSesC" "$KOK/araclar/yerelses-deneme.c" "$KOK/YerelSesC/yerelses.c" "$GECICI"/*.o -lm -lpthread -o "$GECICI/deneme"
"$GECICI/deneme"
