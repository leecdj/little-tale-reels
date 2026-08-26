#!/usr/bin/env bash
# gen-scenes.sh 검증 — **실패 이유가 화면에 남는가.**
#
# 🔴 왜 생겼나 (2026-08-26 실측 · `.claude/worktrees/hangul-reel`):
#   워크트리엔 `.env` 가 없었고(gitignore 라 안 따라온다), `gen-scene.sh` 는
#   `❌ 마케팅 GEMINI_API_KEY 없음` 이라고 **정확히 말하고** 멈췄다. 그런데 부르는 쪽이
#   `>/dev/null 2>&1` 로 삼켜서 화면엔 `컷3 ← 엄마·밀리 ❌` 와 `✅ 0 장` 만 남았다.
#   «키가 없다»와 «모델이 거부했다»가 **글자 하나 안 다르게** 보여서 추적으로 찾아야 했다.
#   → 이유는 stderr 로 나오고 · stdout(컷 표)은 조용하고 · 실패는 exit 0 이 아니다.
#
# 망도 크레딧도 안 쓴다 — 키가 없는 상태를 그대로 재현하면 `gen-scene.sh` 가 27줄에서 멈춘다.
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
t() { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi; }

D="$TMP/draft"; mkdir -p "$D/scenes"
cat > "$D/storyboard.json" <<'JSON'
{"meta": {"cast": "2d"},
 "cuts": [{"n": 1, "kind": "scene", "scene": "아이 방, 밀리가 앉아 있다", "motion": ""}]}
JSON
echo "a child sitting in her room" > "$D/scenes/cut1.prompt.txt"

echo "▶ 키가 없을 때 (워크트리에 .env 가 안 따라온 상태)"
OUT="$TMP/out.txt"; ERR="$TMP/err.txt"
GEMINI_API_KEY="" GEMINI_ENV_FILE="$TMP/없는.env" \
  ./scripts/gen-scenes.sh "$D" --end-only >"$OUT" 2>"$ERR"; RC=$?

t "실패하면 exit 0 이 아니다"          "$RC"                                "^[1-9]"
t "이유가 stderr 로 나온다"            "$(grep -c 'GEMINI_API_KEY' "$ERR")" "^[1-9]"
t "stdout 은 컷 표 그대로다"           "$(grep -c '컷1' "$OUT")"            "^[1-9]"
t "이유가 컷 표에 안 섞인다"           "$(grep -c 'GEMINI_API_KEY' "$OUT")" "^0$"
t "실패했는데 ✅ 라고 말하지 않는다"    "$(grep -c '^✅' "$OUT")"            "^0$"
t "그림도 안 생긴다"                   "$([ -f "$D/scenes/cut1.png" ] && echo 있음 || echo 없음)" "^없음$"

[ $FAIL -eq 0 ] && echo "✅ 전부 통과" || { echo "❌ 실패 있음"; exit 1; }
