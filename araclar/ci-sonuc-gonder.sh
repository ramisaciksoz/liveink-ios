#!/bin/bash
set -uo pipefail

KOK="$(cd "$(dirname "$0")/.." && pwd)"
SONUC="${SONUC:-$KOK/sonuc}"
DAL="ci-sonuc"
ETIKET="calisma-$(printf '%04d' "${GITHUB_RUN_NUMBER:-0}")-$(git -C "$KOK" rev-parse --short HEAD)"
UZAK="https://x-access-token:${GITHUB_TOKEN}@github.com/${GITHUB_REPOSITORY}.git"

mkdir -p "$SONUC"
GECICI="$(mktemp -d)"
cd "$GECICI" || exit 1
git init -q -b "$DAL"
git config user.name "liveink-ci"
git config user.email "liveink-ci@users.noreply.github.com"
if git fetch -q --depth 1 "$UZAK" "$DAL" 2>/dev/null; then
  git checkout -q FETCH_HEAD -- . 2>/dev/null || true
fi

mkdir -p "$ETIKET"
cp -R "$SONUC"/. "$ETIKET"/
ESKILER="$(ls -1d calisma-* 2>/dev/null | sort)"
SAYI="$(printf '%s\n' "$ESKILER" | grep -c . || true)"
SIL=$((SAYI - 3))
if [ "$SIL" -gt 0 ]; then
  printf '%s\n' "$ESKILER" | head -n "$SIL" | while read -r eski; do rm -rf "$eski"; done
fi
printf '%s\n' "$ETIKET" > SON.txt

git add -A
git commit -q -m "CI sonuçları: $ETIKET"
git push -q -f "$UZAK" "HEAD:refs/heads/$DAL"
echo "Sonuçlar $DAL dalında: $ETIKET"
