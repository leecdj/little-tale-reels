#!/usr/bin/env bash
# fetch-ref.sh 동작 검증
#
# 🔴 네트워크가 필요한 부분은 기본으로 안 돈다. LT_NET=1 을 줘야 실제 취득을 시도한다 —
#    CI 도 없고 인스타가 언제 바뀔지 모르는데 매번 네트워크를 때리면 «테스트가 빨간 게
#    정상»이 되어 아무도 안 본다. 계약 검증(인자·경로·금지 플래그)은 항상 돈다.
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

t()  { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi; }
tn() { if echo "$2" | grep -qE "$3"; then echo "  ✗ $1 — 있으면 안 되는 게 있다"; FAIL=1; else echo "  ✓ $1"; fi; }

SRC="$(cat scripts/fetch-ref.sh)"

echo "── 인자 계약"
OUT="$(./scripts/fetch-ref.sh 2>&1 || true)"
t "인자 없으면 사용법"        "$OUT" '사용법'

OUT="$(./scripts/fetch-ref.sh "https://example.com/nope" 2>&1 || true)"
t "인스타 URL 이 아니면 거절"  "$OUT" '인스타'

echo "── 🔴 상대 출력 경로가 «부른 사람 자리»를 벗어나면 안 된다"
# 2026-08-23 실측: `cd "$(dirname "$0")/.."` 가 있으면 상대 출력이 **레포 루트**에 떨어지고,
# 성공 줄은 상대 경로를 그대로 찍어 어디 갔는지도 알 수 없었다. 구조로 막는다.
t "소스가 cd 로 자리를 옮기지 않는다"  "$(grep -cE '^[[:space:]]*cd ' scripts/fetch-ref.sh)" '^0$'
t "옆 스크립트를 절대경로로 부른다"    "$SRC" 'HERE.*/ref-meta\.py|\$HERE/ref-meta\.py'

echo "── 🔴 로그인 취득 금지 (ADR-0045 §2) — 소스에 흔적조차 없어야 한다"
tn "쿠키 플래그 없음"          "$SRC" '\-\-cookies'
tn "브라우저 쿠키 플래그 없음"  "$SRC" '\-\-cookies-from-browser'
tn "계정 로그인 플래그 없음"    "$SRC" '\-\-username|\-\-password|\-\-netrc'

echo "── 🔴 고정 이름 금지 (CLAUDE.md §5) — 임시 경로가 세션마다 갈려야 한다"
t "임시 경로에 \$\$ 를 쓴다"    "$SRC" '\$\$'
t "trap 으로 치운다"           "$SRC" 'trap'

echo "── 셸 문법"
OUT="$(bash -n scripts/fetch-ref.sh 2>&1 && echo OK)"
t "bash -n 통과"              "$OUT" 'OK'

if [ "${LT_NET:-0}" = "1" ]; then
  echo "── 실제 취득 (LT_NET=1)"
  D="$TMP/ref"
  OUT="$(./scripts/fetch-ref.sh "https://www.instagram.com/p/RefPost0006/" "$D" 2>&1 || true)"
  t "meta.json 생성"          "$(ls "$D" 2>/dev/null)"        'meta.json'
  t "캐러셀 이미지 생성"       "$(ls "$D" 2>/dev/null)"        '01\.jpg'
  t "kind=carousel"           "$(cat "$D/meta.json" 2>/dev/null)" '"kind": "carousel"'
  tn "댓글 본문 없음"          "$(cat "$D/meta.json" 2>/dev/null)" '(comment_text|top_comments)'

  echo "── 🔴 상대 경로로 불러도 부른 자리에 떨어지나 (실제 취득)"
  SCRIPT="$PWD/scripts/fetch-ref.sh"
  ( cd "$TMP" && "$SCRIPT" "https://www.instagram.com/p/RefPost0006/" "여기로" >/dev/null 2>&1 || true )
  t "부른 자리에 생겼다"       "$(ls "$TMP/여기로/meta.json" 2>/dev/null || echo NONE)" 'meta\.json'
  t "레포 루트엔 안 생겼다"    "$(ls -d "여기로" 2>/dev/null || echo NONE)" '^NONE$'
else
  echo "── 실제 취득: 건너뜀 (LT_NET=1 로 켜라)"
fi

echo
[ $FAIL -eq 0 ] && echo "✅ fetch-ref.sh 전부 통과" || echo "❌ 실패 있음"
exit $FAIL
