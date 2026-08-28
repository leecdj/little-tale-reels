#!/usr/bin/env bash
# 검사기를 검사한다 — 「답을 아는 두 편」에 대 본다 (2026-08-27 신설).
#
# 왜 있나: 이 검사기를 만들면서 **좋은 렌더를 세 번 «실패»로 판정했다.** 원인은 매번
#   검사기 쪽이었다(상자를 잘못 계산 · 각주가 자리를 밀어 글자를 못 찾음 · 옛 손조정
#   top 값이 살아 있어 계획과 렌더가 갈림). 그 세 번 동안 산출물은 이미 멀쩡했다.
#   🔴 **답을 모르는 채로 재는 도구를 고치면, 도구가 틀렸는지 산출물이 틀렸는지 모른다.**
#   그래서 «답이 정해진» 표본을 박아 두고 검사기가 그 답을 내는지 먼저 본다.
#
# 표본 — 폴더 이름 앞의 `pass` / `fail` 이 답이다 (캡션 표본과 같은 규약).
#   `pass`        나는바보야 1장 (밤 그림 · 흰 자막)            손실측 8.27:1 · 검사기 7.63:1
#   `fail`        내사람 1장 **옛 판** (연한 하늘 · 흰 자막)     손실측 1.69:1 · 검사기 1.23:1
#   `pass-잉크자막` 위 fail 을 규격대로 그린 판 (연한 하늘 · 잉크 자막)        검사기 12.01:1
#   ⚠️ 손실측과 검사기 숫자가 조금 다른 건 재는 자리가 달라서다 — 검사기는 «테두리에
#      감싸인 채움»만 글자로 잡는다(테두리 획은 뺀다). **합격/불합격 판정은 안 흔들린다.**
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

# 🔴 표본을 손으로 나열하지 않는다 — 새 표본을 넣고 여기 안 적으면 시험이 조용히
#    그걸 안 돈다(CLAUDE.md §9 「안 터지고 조용히 틀리는 자리」). 폴더가 곧 목록이다.
found=0
for d in "$FIX"/*/; do
  [ -d "$d" ] || continue
  found=$((found+1))
  c=$(basename "$d"); want=${c%%-*}
  case "$want" in
    pass|fail) ;;
    *) ng "표본 이름이 pass/fail 로 시작하지 않습니다: $c"; continue ;;
  esac
  if python3 scripts/check-scene-subtitle.py "$d" >/dev/null 2>&1; then got=pass; else got=fail; fi
  [ "$got" = "$want" ] && ok "$c 표본을 $got 로 판정" || ng "$c 표본을 $got 로 판정 — 검사기가 틀렸습니다"
done
[ "$found" -gt 0 ] || ng "표본 폴더가 하나도 없습니다: $FIX"

echo "── $PASS 통과 · $FAIL 실패"
[ "$FAIL" -eq 0 ]
