#!/usr/bin/env bash
# merge-guard.sh 회귀 시험 — 임시 레포를 스스로 만들고 치운다(네트워크 0).
#
# 🔴 왜 생겼나 (2026-08-27): §10 이 「주인 없는 병합을 인수하지 마라」를 적었는데,
#    `claim` 은 **주인 없는 병합이면 뭐든 그냥 받아 줬다.** 그래서 남이 시작한 병합을
#    「내가 아까 실패한 그 병합이겠지」로 믿고 claim 한 세션이 나왔다(실측 2026-08-27).
#    🔴 그 믿음이 처음부터 틀렸던 이유: **실패한 `git merge` 는 상태를 안 남긴다.**
#    「local changes would be overwritten」로 죽으면 `MERGE_HEAD` 가 아예 안 생긴다.
#    그러니 «내 실패한 병합의 잔해»라는 것은 존재하지 않는다 — 떠 있는 병합은 남의 것이거나
#    내가 방금 연 것 둘 중 하나다. 시간으로 가른다.
set -uo pipefail
cd "$(dirname "$0")/.."
G="$PWD/scripts/merge-guard.sh"
PASS=0; FAIL=0
ok(){ echo "  ✓ $1"; PASS=$((PASS+1)); }
ng(){ echo "  ✗ $1"; FAIL=$((FAIL+1)); printf '%s\n' "${2:-}" | sed 's/^/      /'; }

TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
R="$TMP/repo"
git init -q "$R"; git -C "$R" config user.email t@t; git -C "$R" config user.name t
printf 'base\n' > "$R/f.txt"; git -C "$R" add f.txt; git -C "$R" commit -qm base
git -C "$R" switch -qc side; printf 'side\n' > "$R/f.txt"; git -C "$R" commit -qam side
git -C "$R" switch -q -; printf 'main\n' > "$R/f.txt"; git -C "$R" commit -qam main

run(){ ( cd "$R" && "$G" "$@" 2>&1 ); }
rc(){ ( cd "$R" && "$G" "$@" >/dev/null 2>&1; echo $? ); }
MH(){ echo "$R/.git/MERGE_HEAD"; }
age(){ touch -t "$1" "$(MH)"; }   # MERGE_HEAD 를 그 시각으로 되돌린다

echo "── 병합이 없을 때"
out="$(run claim)"; case "$out" in *"진행 중인 병합이 없습니다"*) ok "claim → 적을 게 없다";; *) ng "claim(병합 없음)" "$out";; esac
[ "$(rc claim)" = 0 ] && ok "claim(병합 없음) exit 0" || ng "claim(병합 없음) exit"

echo "── 🔴 실패한 병합은 상태를 안 남긴다 (이 시험의 전제)"
printf 'uncommitted\n' > "$R/f.txt"; git -C "$R" add f.txt      # 병합이 덮을 파일을 스테이징
git -C "$R" merge side >/dev/null 2>&1; mrc=$?
[ "$mrc" -ne 0 ] && ok "merge 가 실패했다 (exit=$mrc)" || ng "표본이 틀렸다 — merge 가 성공했다"
[ -f "$(MH)" ] && ng "MERGE_HEAD 가 남았다 — 이 시험의 전제가 깨졌다" || ok "MERGE_HEAD 안 남음"
git -C "$R" reset -q --hard HEAD          # 표본 정리 — 임시 레포다

echo "── 방금 연 병합은 claim 이 받는다"
git -C "$R" merge side >/dev/null 2>&1 || true
[ -f "$(MH)" ] || { echo "  ✗ 표본이 병합 상태가 아니다"; FAIL=$((FAIL+1)); }
out="$(run claim)"; case "$out" in *"주인 등록"*) ok "갓 연 병합 → claim 성공";; *) ng "갓 연 병합 claim" "$out";; esac

echo "── 주인이 있으면 claim 이 거부한다"
[ "$(rc claim)" != 0 ] && ok "이미 주인 있음 → 거부" || ng "이미 주인 있는데 claim 이 통과했다"

echo "── status"
run release >/dev/null
[ "$(rc status)" = 2 ] && ok "주인 없는 병합 → status exit 2" || ng "status exit"

echo "── 🔴 오래 떠 있던 주인 없는 병합은 claim 이 안 받는다 (이번에 여는 자리)"
age 202001010000
out="$(run claim)"
case "$out" in *takeover*) ok "오래된 병합 claim → takeover 로 보낸다";; *) ng "오래된 병합 claim" "$out";; esac
[ "$(rc claim)" != 0 ] && ok "오래된 병합 claim → exit≠0" || ng "오래된 병합인데 claim 이 통과했다"
[ -f "$R/.git/MERGE_OWNER" ] && ng "거부했는데 주인 파일을 썼다" || ok "거부하면 주인 파일을 안 쓴다"

echo "── takeover 는 명시적이라 받는다"
out="$(run takeover)"; case "$out" in *"인수했습니다"*) ok "오래된 병합 → takeover 성공";; *) ng "takeover" "$out";; esac
grep -q '인수(이전' "$R/.git/MERGE_OWNER" && ok "이전 주인을 기록에 남긴다" || ng "인수 기록이 없다"

echo "── 창을 넓히면 다시 받는다 (문턱이 시간이라는 것을 못 박는다)"
run release >/dev/null
out="$(cd "$R" && MERGE_CLAIM_WINDOW=999999999 "$G" claim 2>&1)"
case "$out" in *"주인 등록"*) ok "MERGE_CLAIM_WINDOW 로 넓히면 claim 성공";; *) ng "창 넓히기" "$out";; esac

echo "── release"
run release >/dev/null
[ -f "$R/.git/MERGE_OWNER" ] && ng "release 가 안 지웠다" || ok "release → 주인 기록 삭제"

echo "── $PASS 통과 · $FAIL 실패"
[ "$FAIL" -eq 0 ] || exit 1
echo "✅ merge-guard.sh 통과"
