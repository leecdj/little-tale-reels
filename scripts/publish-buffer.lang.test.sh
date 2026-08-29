#!/usr/bin/env bash
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
t() { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi; }

mkdir -p "$TMP/output/en/편" "$TMP/output/drafts/편"
mkc() { python3 - "$1" "$2" <<'PY'
import json, sys
json.dump({"meta": {"lang": sys.argv[2]}, "cuts": [], "cta": {}},
          open(sys.argv[1] + "/storyboard.json", "w", encoding="utf-8"), ensure_ascii=False)
PY
  printf 'caption' > "$1/caption.txt"; : > "$1/reel.mp4"; }
mkc "$TMP/output/en/편" en
mkc "$TMP/output/drafts/편" ko

run() { LT_IGNORE_ENV_FILE=1 "$@" 2>&1; }
echo "▶ publish-buffer 언어 가드"

t "영문 폴더인데 EN 채널이 없으면 거절" \
  "$(run ./scripts/publish-buffer.sh "$TMP/output/en/편" --dry-run)" "BUFFER_CHANNEL_ID_EN"
t "영문 폴더 + EN 채널이면 그 채널을 쓴다" \
  "$(BUFFER_CHANNEL_ID_EN=ch_en run ./scripts/publish-buffer.sh "$TMP/output/en/편" --dry-run)" "ch_en"
# 🔴 폴더와 meta.lang 이 어긋나면 «영문 폴더에 든 한국어 대본»이다 — 둘 중 하나만 보면 못 잡는다
mkc "$TMP/output/en/편" ko
t "폴더는 en 인데 대본이 ko 면 거절" \
  "$(BUFFER_CHANNEL_ID_EN=ch_en run ./scripts/publish-buffer.sh "$TMP/output/en/편" --dry-run)" "언어가 어긋"
mkc "$TMP/output/drafts/편" en
t "폴더는 ko 인데 대본이 en 이면 거절" \
  "$(BUFFER_CHANNEL_ID=ch_ko run ./scripts/publish-buffer.sh "$TMP/output/drafts/편" --dry-run)" "언어가 어긋"
# 🔴 한국어 경로는 회귀 0 — 지금 동작 그대로다
mkc "$TMP/output/drafts/편" ko
t "한국어 폴더는 지금 그대로 돈다" \
  "$(BUFFER_CHANNEL_ID=ch_ko run ./scripts/publish-buffer.sh "$TMP/output/drafts/편" --dry-run)" "ch_ko"
t "dry-run 이 언어를 찍는다" \
  "$(BUFFER_CHANNEL_ID=ch_ko run ./scripts/publish-buffer.sh "$TMP/output/drafts/편" --dry-run)" "언어 ko"

[ "$FAIL" -eq 0 ] && echo "✅ buffer 언어 가드" || echo "❌ buffer 언어 가드"
exit "$FAIL"
