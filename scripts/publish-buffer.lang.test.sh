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

# 🔴 F1 (심판 재현, 2026-08-29): `BUFFER_CHANNEL_ID` 는 docs/AUTOMATION.md 가 «한국
#    채널 고정용»으로 안내한다 — 즉 실 .env 에 이미 들어있을 값이다. 그게 en 경로로
#    새면 이 태스크가 막으려던 사고가 가드를 넣은 뒤에도 그대로 난다. 위 6개 단언은
#    전부 `BUFFER_CHANNEL_ID_EN` 을 명시해서 «BUFFER_CHANNEL_ID 만 있을 때»를
#    한 번도 안 봤다 — 그래서 F1 을 못 잡았다. 아래는 그 결함이 사는 조건을 만든다.
echo "▶ 채널 출처 구분 (F1 재발 방지)"
mkc "$TMP/output/en/편" en   # 위 mismatch 테스트가 남긴 ko 를 되돌린다

t "BUFFER_CHANNEL_ID 만 있어도(EN 아님) en 폴더면 거절" \
  "$(BUFFER_CHANNEL_ID=ch_ko_env run ./scripts/publish-buffer.sh "$TMP/output/en/편" --dry-run)" "BUFFER_CHANNEL_ID_EN"
t "그 거절 메시지가 BUFFER_CHANNEL_ID 를 이름으로 짚는다" \
  "$(BUFFER_CHANNEL_ID=ch_ko_env run ./scripts/publish-buffer.sh "$TMP/output/en/편" --dry-run)" "BUFFER_CHANNEL_ID 는 한국"
t "채널이 아예 없어도 en 폴더면 거절" \
  "$(run ./scripts/publish-buffer.sh "$TMP/output/en/편" --dry-run)" "BUFFER_CHANNEL_ID_EN"
t "--channel 명시는 en 에서도 통한다(환경변수 없이)" \
  "$(run ./scripts/publish-buffer.sh "$TMP/output/en/편" --channel ch_explicit --dry-run)" "ch_explicit"
t "BUFFER_CHANNEL_ID_EN 만 있어도 ko 폴더는 그걸 안 집는다" \
  "$(BUFFER_CHANNEL_ID_EN=ch_en_only run ./scripts/publish-buffer.sh "$TMP/output/drafts/편" --dry-run)" "DRY_RUN_CHANNEL"

echo "▶ meta.lang 오타 (F3)"
python3 - "$TMP/output/en/편" <<'PY'
import json, sys
json.dump({"meta": {"lang": "kr"}, "cuts": [], "cta": {}},
          open(sys.argv[1] + "/storyboard.json", "w", encoding="utf-8"), ensure_ascii=False)
PY
OUT="$(BUFFER_CHANNEL_ID_EN=ch_en run ./scripts/publish-buffer.sh "$TMP/output/en/편" --dry-run)"
t "meta.lang 오타는 트레이스백이 아니라 스크립트 에러로 잡는다" "$OUT" "meta\.lang"
t "파이썬 트레이스백이 안 새어 나간다" \
  "$(echo "$OUT" | grep -c 'Traceback (most recent call last)')" "^0$"
mkc "$TMP/output/en/편" en   # 다음 실행을 위해 되돌린다

[ "$FAIL" -eq 0 ] && echo "✅ buffer 언어 가드" || echo "❌ buffer 언어 가드"
exit "$FAIL"
