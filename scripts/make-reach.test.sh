#!/usr/bin/env bash
# make-reach.py 동작 검증
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
t() { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi }

d="$TMP/2026-08-07-반복읽기"; mkdir -p "$d"
# 🔴 브리프 원문 캡션("다섯 살 아이가 또 같은 그림책만 가져오면...")은 아래 --keywords
# ("다섯 살 그림책"·"반복 읽기")를 부분 문자열로 포함하지 않는다 — 규칙 18(키워드 검증)이
# 올바르게 동작하면 이 픽스처는 항상 실패한다. 키워드가 실제로 들어가도록 캡션을 고쳤다.
cat > "$d/caption.txt" <<'CAP'
다섯 살 그림책을 반복 읽기로만 가져오는 아이, 뭐라고 하세요?

—
매일 밤 한 장, 리틀테일.
CAP
echo '{"pillar":"P3","subtopic":"반복 읽기","type":"cardnews"}' > "$d/meta.json"

echo "── make-reach.py"
python3 scripts/make-reach.py "$d" \
  --keywords "다섯 살 그림책" "반복 읽기" \
  --alt "아이가 같은 그림책을 다시 가리키는 장면이에요." \
  --hashtags "#다섯살육아" "#그림책추천" "#반복읽기" "#육아팁" "#리틀테일" >/dev/null 2>&1

t "reach.json 이 생긴다" "$([ -f "$d/reach.json" ] && echo yes)" "yes"
t "해시태그 5개" "$(jq '.hashtags|length' "$d/reach.json")" "^5$"
t "첫 댓글이 조립된다" "$(jq -r '.first_comment' "$d/reach.json")" "#리틀테일"
t "alt 가 담긴다" "$(jq -r '.alt' "$d/reach.json")" "그림책"

out=$(python3 scripts/make-reach.py "$d" --keywords "다섯 살 그림책" --alt "설명" \
  --hashtags "#하나" "#둘" 2>&1); rc=$?
t "해시태그 2개는 거부" "$rc" "^[1-9]"

out=$(python3 scripts/make-reach.py "$d" --keywords "없는키워드" --alt "설명" \
  --hashtags "#하나" "#둘" "#셋" 2>&1); rc=$?
t "캡션에 없는 키워드는 거부" "$rc" "^[1-9]"

[ $FAIL -eq 0 ] && echo "전부 통과" || echo "실패 있음"
exit $FAIL
