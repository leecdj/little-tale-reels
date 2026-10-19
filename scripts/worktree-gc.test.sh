#!/usr/bin/env bash
# worktree-gc.sh 시험 — **2026-09-02 에 실제로 난 사고를 잡는가.**
#
# 🔴 이 시험이 증명해야 하는 것은 하나다: 「살아 있는 세션의 워크트리를 «지워도 된다»고
#    찍지 않는가」. 그게 통과하면 이 스크립트는 있으나 마나다 — 그날 세 세션이 그렇게 죽었다.
set -uo pipefail
cd "$(dirname "$0")/.."
ROOT="$PWD"
PASS=0; FAIL=0
t() { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; PASS=$((PASS+1));
      else echo "  ✗ $1 — 받음: $(echo "$2" | tr '\n' ' ' | cut -c1-160)"; FAIL=$((FAIL+1)); fi; }

echo "▶ ① 파이프페일 함정 — «grep -q» 로 짜면 조용히 거짓이 된다 (이 검사가 헛돌던 원인)"
# 🔴 실측: `set -o pipefail` 아래서 `printf … | grep -q` 는 grep 이 조기 종료하며
#    printf 를 SIGPIPE(141)로 죽여 **파이프라인이 «거짓»**이 된다. 그래서 살아 있는
#    워크트리가 「지워도 된다」로 찍혔다. 세는 방식(-c)이어야 한다.
# 🔴 **입력이 커야 재현된다** — 세 줄이면 printf 가 grep 보다 먼저 끝나 SIGPIPE 가 안 난다.
#    실물(lsof 출력)은 수천 줄이라 매번 난다. 재현도 그만큼 크게 준다.
BAD="$(set -o pipefail; seq 200000 | grep -q '^1$'; echo $?)"
GOOD="$(set -o pipefail; seq 200000 | grep -c '^1$' >/dev/null; echo $?)"
t "함정이 이 셸에 실재한다 (grep -q 가 0 이 아니다)" "$BAD" "^[1-9]"
t "세는 방식은 0 이다"                                "$GOOD" "^0$"
# 주석에는 «쓰지 않는다»고 적혀 있으므로 **코드 줄만** 센다
t "스크립트 코드에 grep -q 가 없다"  \
  "$(grep -v '^[[:space:]]*#' "$ROOT/scripts/worktree-gc.sh" | grep -c 'grep -q')" "^0$"
t "스크립트가 세는 방식을 쓴다"    \
  "$(grep -c 'grep -cE' "$ROOT/scripts/worktree-gc.sh")" "^[1-9]"

echo "▶ ② 실제 판정 — 지금 이 레포에서 돈다"
OUT="$(bash "$ROOT/scripts/worktree-gc.sh" 2>&1)"; RC=$?
t "판정이 끝까지 돈다"          "$RC" "^0$"
t "아무것도 안 지운다 (기본)"    "$OUT" "판정만 했습니다"
t "워크트리를 한 줄이라도 잰다"  "$OUT" "지워도 된다|🔴"

echo "▶ ③ 본 체크아웃은 목록에 안 든다 (워크트리 안에서 돌려도)"
# 🔴 처음 판은 `$PWD` 를 본 체크아웃으로 봐서, 워크트리 안에서 돌리면 본 체크아웃이
#    «지울 후보»로 목록에 올라왔다. `git worktree list` 의 첫 줄이 본 체크아웃이다.
MAIN_WT="$(git worktree list --porcelain | sed -n '1s/^worktree //p')"
t "본 체크아웃 이름이 판정표에 없다" \
  "$(echo "$OUT" | grep -c "^$(basename "$MAIN_WT") ")" "^0$"

echo "▶ ④ 살아 있는 세션이 잡은 워크트리는 «지워도 된다»가 아니다 (사고 회귀)"
# 지금 이 시험도 세션 안에서 돈다 — 그러니 **최소 하나**는 cwd 로 잡혀 있어야 한다.
LIVE="$(lsof -d cwd -F n 2>/dev/null | sed -n 's/^n//p' | grep -c '/worktrees/' || true)"
if [ "${LIVE:-0}" -gt 0 ]; then
  t "살아 있는 워크트리를 «쓰는 중»으로 찍는다" "$OUT" "살아 있는 세션이 쓰는 중"
  # 🔴 양방향 — «쓰는 중»으로 찍힌 줄이 «지워도 된다»와 같이 나오면 안 된다
  t "그 줄은 «지워도 된다»가 아니다" \
    "$(echo "$OUT" | grep '살아 있는 세션이 쓰는 중' | grep -c '지워도 된다')" "^0$"
else
  echo "  ⏭ 이 기계에서 cwd 로 잡힌 워크트리가 없다 — 회귀를 못 봤다 («통과»가 아니다)"
fi

echo "▶ ⑤ 남길 이유 넷이 다 배선돼 있는가"
for w in "살아 있는 세션" "미커밋" "main 에 없는 커밋" "유일본 산출물"; do
  t "판정 사유: $w" "$(grep -c "$w" "$ROOT/scripts/worktree-gc.sh")" "^[1-9]"
done
t "지우기 직전에 한 번 더 본다 (판정↔삭제 사이의 창)" \
  "$(grep -c '방금 세션이 붙었습니다' "$ROOT/scripts/worktree-gc.sh")" "^1$"

t "cockpit-main 은 러너의 집이라 이름으로 남긴다 (ADR-0718 · P3)" "$(grep -v '^[[:space:]]*#' "$ROOT/scripts/worktree-gc.sh" | grep -c 'cockpit-main')" "^[1-9]"
echo
echo "통과 $PASS · 실패 $FAIL"
[ "$FAIL" = "0" ] || { echo "❌ 실패 있음"; exit 1; }
echo "✅ 전부 통과"
