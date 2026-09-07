#!/usr/bin/env bash
# verify-quote.py 동작 검증 (이 저장소엔 테스트 프레임워크가 없다 — 실행 기반 검증)
#
# 🔴 **망을 안 탄다.** 붙박이 파일(`--file`)로만 돈다 — 시험이 남의 서버 상태에
#    달려 있으면 어떤 날은 통과하고 어떤 날은 반려된다(LESSONS K86 의 그 병).
#    「받아 오는 것」 자체는 사람이 `--ledger` 로 확인한다.
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

t() { # t <설명> <실제> <기대패턴>
  if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi
}

SRC="$TMP/원문.txt"
cat > "$SRC" <<'TXT'
Agency, willfulness, and determination will likely be extremely valuable.
Correctly deciding what to do and figuring out how to navigate an
ever-changing world will have huge value; resilience and adaptability
will be helpful skills to cultivate.

“I actually think studying the humanities is going to be more important
than ever,” she explained.
TXT

echo "── 그 글자가 있으면 통과"
out=$(python3 scripts/verify-quote.py --file "$SRC" \
      --quote "Agency, willfulness, and determination will likely be extremely valuable." 2>&1); c=$?
t "종료 코드 0" "$c" "^0$"
t "있다고 말한다" "$out" "글자가 있다"

echo "── 줄바꿈이 낀 문장도 찾는다"
# 🔴 원문은 어디서든 줄을 바꾼다(HTML·PDF). 공백 정규화가 그걸 흡수해야 한다.
out=$(python3 scripts/verify-quote.py --file "$SRC" \
      --quote "resilience and adaptability will be helpful skills to cultivate." 2>&1)
t "줄 넘어간 인용도 찾는다" "$out" "글자가 있다"

echo "── 굽은 따옴표 ↔ 곧은 따옴표는 봐준다"
out=$(python3 scripts/verify-quote.py --file "$SRC" \
      --quote '"I actually think studying the humanities is going to be more important than ever,"' 2>&1)
t "따옴표 모양은 안 따진다" "$out" "글자가 있다"

echo "── 잘라 쓴 인용의 끝 문장부호는 봐준다"
# 원문은 `…than ever,” she explained` 인데 우리가 `…than ever.` 로 끊는 건 인용 관용이다
out=$(python3 scripts/verify-quote.py --file "$SRC" \
      --quote "studying the humanities is going to be more important than ever." 2>&1)
t "끝 마침표 하나는 봐준다" "$out" "글자가 있다"

echo "── 🔴 낱말이 바뀌면 반려한다 (이 도구의 존재 이유)"
out=$(python3 scripts/verify-quote.py --file "$SRC" \
      --quote "Agency, willfulness, and determination will always be the most valuable." 2>&1); c=$?
t "종료 코드가 0이 아니다"      "$c"   "^[1-9]"
t "없다고 말한다"                "$out" "글자가 없다"
t "어디까지 맞았는지 알려준다"   "$out" "앞 [0-9]+자까지만 맞는다"
t "원문과 인용을 나란히 보여준다" "$out" "원문:.*인용:|원문:"

echo "── 한정어를 떨어뜨려도 반려한다"
# 🔴 2026-09-04 실측 왜곡 6건이 전부 이 모양이었다 — 사람이 «요약하면서» 옮긴다
out=$(python3 scripts/verify-quote.py --file "$SRC" \
      --quote "determination will be extremely valuable." 2>&1); c=$?
t "한정어 누락도 잡는다" "$c" "^[1-9]"

echo "── 없는 파일은 «통과»가 아니다"
out=$(python3 scripts/verify-quote.py --file "$TMP/없는파일.txt" --quote "아무거나" 2>&1); c=$?
t "종료 코드가 0이 아니다" "$c"   "^[1-9]"
t "못 받았다고 말한다"     "$out" "못 받았다"

echo "── 확인 기록을 남긴다"
# 🔴 기록이 없으면 「그때 정말 있었나」를 되짚을 수 없다
python3 scripts/verify-quote.py --file "$SRC" \
      --quote "resilience and adaptability will be helpful skills to cultivate." >/dev/null 2>&1
t "quote-verified.json 이 생긴다" "$([ -f data/quote-verified.json ] && echo yes)" "yes"
t "확인일이 든다" "$(cat data/quote-verified.json 2>/dev/null)" '"checked"'

[ "$FAIL" = 0 ] && echo "✅ verify-quote 시험 통과" || echo "❌ 실패 있음"
exit "$FAIL"
