#!/usr/bin/env bash
# ship-check.sh 짝 시험 — «아직 안 한 일»과 «결함»을 가르는가 (ADR-0586)
#
# 🔴 왜 이 파일이 생겼나 — ship-check 는 1,245줄에 판정 자리가 24개인데 **짝 시험이
#    하나도 없었다.** 2026-10-01 에 마트 편에 돌린 ❌ 9건 중 **8건이 결함이 아니라
#    «아직 안 돌렸다»**였고, 사람은 9줄을 읽고 어느 게 진짜인지 골라야 했다.
#    그걸 가르는 코드를 넣었으니 **가르는지**를 여기서 못 박는다.
set -uo pipefail
cd "$(dirname "$0")/.."
PASS=0; FAIL=0
t() { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; PASS=$((PASS+1));
      else echo "  ✗ $1 — 받음: $(echo "$2" | tr '\n' ' ' | cut -c1-120)"; FAIL=$((FAIL+1)); fi; }
tn(){ if echo "$2" | grep -qE "$3"; then echo "  ✗ $1 — 나오면 안 되는 것이 나왔다"; FAIL=$((FAIL+1));
      else echo "  ✓ $1"; PASS=$((PASS+1)); fi; }

TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
D="$TMP/2026-10-26-시험"; mkdir -p "$D"
# 🔴 재고 편 하나를 **대본만** 복사한다 — 산출물이 하나도 없으니 「아직 안 한 일」이
#    전부 서고, 「결함」은 안 선다. 둘을 가르는지 보기에 제일 깨끗한 표본이다.
cp output/drafts/2026-10-17-오분만/storyboard.json "$D/"

OUT="$(./scripts/ship-check.sh "$D" 2>&1 || true)"

echo "▶ ship-check — 할 일 / 결함 가르기"
t  "«아직 안 한 일» 덩어리를 낸다"        "$OUT" "아직 안 한 일 [0-9]+건"
t  "그 안에 번호를 매긴다"                 "$OUT" "   1\. "
t  "붙여넣을 명령 블록을 낸다"             "$OUT" "붙여넣어 한 번에 돌리세요"
t  "closing.mp3 는 «할 일»로 간다"         "$OUT" "gen-bgm.py"
t  "CTA 그림도 «할 일»로 간다"             "$OUT" "use-cta.sh"
t  "--fix 를 알려 준다"                    "$OUT" "ship-check.sh .* --fix"
t  "🔴 그래도 게이트는 막는다"             "$OUT" "게시 전 점검 실패"
t  "끝 줄이 둘을 가른다"                   "$OUT" "🔧 는 돌리면 되고, ❌ 는 고쳐야"
# 🔴 «명령이 없는 할 일»은 목록에만 있고 명령 블록에는 없어야 한다 — layer2.md 는
#    사람이 글을 써야 하는 자리라 돌릴 명령이 없다.
t  "명령 없는 할 일도 목록에는 뜬다"       "$OUT" "layer2.md 가 없다"
tn "그런데 명령 블록에 가짜 명령을 안 만든다" "$(echo "$OUT" | sed -n '/붙여넣어/,/또는:/p')" "layer2"

echo "── $PASS 통과 · $FAIL 실패"
[ "$FAIL" = 0 ]
