#!/usr/bin/env bash
# pick-card.py 동작 검증 (이 저장소엔 테스트 프레임워크가 없다 — 실행 기반 검증)
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
t() { # t <설명> <실제> <기대패턴>
  if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi
}

echo "▶ pick-card.py"
t "호기심 → explore 카드"  "$(python3 scripts/pick-card.py 호기심)"            "\.explore\."
t "이별 → farewell/bye"    "$(python3 scripts/pick-card.py 이별)"              "(farewell|bye[01])"
t "좌절 → obstacle"        "$(python3 scripts/pick-card.py 좌절)"              "obstacle"
t "테마 지정이 먹는다"      "$(python3 scripts/pick-card.py 기쁨 --theme 가족)" "^family\."
t "제외한 카드는 안 나온다" \
  "$(EX=$(ls brand/assets/cards | grep '\.rest\.' | head -1); \
     for i in 1 2 3 4 5 6 7 8; do python3 scripts/pick-card.py 쉼 --exclude "$EX"; done | grep -c "^$EX$")" \
  "^0$"
t "없는 감정은 에러"        "$(python3 scripts/pick-card.py 없는감정 2>&1)"      "알 수 없는 감정"

[ $FAIL -eq 0 ] && echo "✅ 전부 통과" || { echo "❌ 실패 있음"; exit 1; }
