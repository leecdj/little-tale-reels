#!/usr/bin/env bash
# 검사기를 검사한다 — 「답을 아는 두 편」에 대 본다 (2026-08-27 신설).
#
# 왜 있나: 이 검사기를 만들면서 **좋은 렌더를 세 번 «실패»로 판정했다.** 원인은 매번
#   검사기 쪽이었다(상자를 잘못 계산 · 각주가 자리를 밀어 글자를 못 찾음 · 옛 손조정
#   top 값이 살아 있어 계획과 렌더가 갈림). 그 세 번 동안 산출물은 이미 멀쩡했다.
#   🔴 **답을 모르는 채로 재는 도구를 고치면, 도구가 틀렸는지 산출물이 틀렸는지 모른다.**
#   그래서 «답이 정해진» 표본을 박아 두고 검사기가 그 답을 내는지 먼저 본다.
#
# 표본 (2026-08-27 실측):
#   합격이어야 하는 것 — 나는바보야 1장(밤 그림 · 흰 자막) : 8.27:1
#   불합격이어야 하는 것 — 내사람 1장 옛 판(연한 하늘 · 흰 자막) : 1.69:1
set -uo pipefail
cd "$(dirname "$0")/.."
FIX="tests/fixtures/scene-subtitle"
PASS=0; FAIL=0
ok(){ echo "  ✓ $1"; PASS=$((PASS+1)); }
ng(){ echo "  ✗ $1"; FAIL=$((FAIL+1)); }

if [ ! -d "$FIX" ]; then
  echo "⚠️  표본이 없습니다: $FIX"
  echo "   만드는 법: 합격/불합격 각 1장씩 slide-0.png + .subtitle-plan.json 을 둡니다."
  echo "   (렌더는 커밋하지 않으므로 표본은 별도로 만들어 둡니다 — 없으면 이 시험은 건너뜁니다)"
  exit 0
fi

for c in pass fail; do
  d="$FIX/$c"
  [ -d "$d" ] || { ng "$c 표본 폴더 없음"; continue; }
  if python3 scripts/check-scene-subtitle.py "$d" >/dev/null 2>&1; then got=pass; else got=fail; fi
  [ "$got" = "$c" ] && ok "$c 표본을 $got 로 판정" || ng "$c 표본을 $got 로 판정 — 검사기가 틀렸습니다"
done

echo "── $PASS 통과 · $FAIL 실패"
[ "$FAIL" -eq 0 ]
