#!/usr/bin/env bash
# ADR 번호 발급을 검사한다 (2026-09-02 신설).
#
# 🔴 제일 중요한 시험은 **동시 실행**이다. 순차로 돌리면 어떤 발급기든 통과한다 —
#   겹침은 «두 세션이 같은 순간에» 물을 때만 난다(CLAUDE.md §커밋 위생 4).
#   그래서 아래 ③ 은 두 개를 **동시에** 띄우고 서로 다른 번호를 받는지 본다.
set -uo pipefail
cd "$(git rev-parse --show-toplevel)" || exit 1
. ./scripts/_adr_number.sh

PASS=0; FAIL=0
t() {
  if printf '%s' "$2" | grep -qE "$3"; then echo "  ✓ $1"; PASS=$((PASS+1))
  else echo "  ✗ $1"; echo "      기대: $3"; echo "      실제: $2"; FAIL=$((FAIL+1)); fi
}
RESV="$(lt_adr_resv_dir)"
CLEAN=""
cleanup() {
  for n in $CLEAN; do
    rm -f "$RESV/$n"
    git push origin --delete "refs/adr-claims/$n" >/dev/null 2>&1 || true
  done
}
trap cleanup EXIT

echo "▶ 최댓값은 다섯 군데를 본다"
MX="$(lt_adr_known_max)"
t "최댓값이 숫자다"            "$MX" '^[0-9]+$'
t "이미 쓰인 것보다 크거나 같다" \
  "$([ "$MX" -ge "$(ls docs/decisions/ | sed -n 's#^\([0-9]\{4\}\)-.*#\1#p' | sed 's/^0*//' | sort -n | tail -1)" ] && echo yes)" '^yes$'
t "원격 예약도 센다" "$(grep -c 'refs/adr-claims' scripts/_adr_number.sh || true)" '^[1-9]'

echo "▶ 발급 — 받은 번호는 예약된다"
A="$(lt_adr_claim 'test/adr-claim-a')"
CLEAN="$CLEAN $A"
t "번호를 받았다"                    "$A" '^[0-9]{4}$'
t "로컬 장부에 적혔다"               "$([ -f "$RESV/$A" ] && echo yes)" '^yes$'
t "장부에 주인이 적혔다"             "$(cat "$RESV/$A" 2>/dev/null)" 'test/adr-claim-a'
t "원격에도 예약됐다" \
  "$(git ls-remote origin "refs/adr-claims/$A" 2>/dev/null | wc -l | tr -d ' ')" '^1$'

echo "▶ 같은 번호를 다시 잡으려 하면 거부된다"
t "이미 예약된 번호는 못 잡는다" \
  "$(lt_adr_try_claim "$A" 'test/other' 1 && echo 잡힘 || echo 거부)" '^거부$'

echo "▶ 🔴 동시 실행 — 순차로는 못 잡는 자리"
# 두 프로세스를 **동시에** 띄운다. 옛 «세는» 방식은 여기서 둘 다 같은 번호를 받았다.
P1=$(mktemp); P2=$(mktemp)
( . ./scripts/_adr_number.sh; lt_adr_claim 'test/concurrent-1' >"$P1" 2>/dev/null ) &
J1=$!
( . ./scripts/_adr_number.sh; lt_adr_claim 'test/concurrent-2' >"$P2" 2>/dev/null ) &
J2=$!
wait $J1 $J2
C1="$(cat "$P1" | tr -d ' \n')"; C2="$(cat "$P2" | tr -d ' \n')"
CLEAN="$CLEAN $C1 $C2"
rm -f "$P1" "$P2"
echo "     실측: 동시 발급 → '$C1' · '$C2'"
t "둘 다 번호를 받았다"        "$([ -n "$C1" ] && [ -n "$C2" ] && echo yes)" '^yes$'
t "🔴 **서로 다른 번호다**"    "$([ "$C1" != "$C2" ] && echo yes)" '^yes$'

echo "▶ 오프라인이어도 멈추지 않는다"
# origin 을 못 찾게 만든 하위 셸에서 — 로컬 예약만 하고 경고하되 번호는 준다.
OFF="$(cd "$(mktemp -d)" && git init -q . 2>/dev/null && mkdir -p docs/decisions scripts \
       && cp "$OLDPWD/scripts/_adr_number.sh" scripts/ \
       && bash -c '. ./scripts/_adr_number.sh; lt_adr_claim offline-test 2>/dev/null')"
t "원격이 없어도 번호를 준다" "$OFF" '^[0-9]{4}$'

echo "▶ 길을 냈다 — 손으로 세지 않도록"
t "adr-claim.sh 가 있다"            "$([ -x scripts/adr-claim.sh ] && echo yes)" '^yes$'
t "branch-start 가 같은 함수를 쓴다" "$(grep -c '_adr_number.sh' scripts/branch-start.sh || true)" '^[1-9]'
t "branch-start 에 세는 사본이 없다" "$(grep -c 'next_adr()' scripts/branch-start.sh || true)" '^0$'
t "«유일성» 안내가 있다"             "$(grep -c '유일성' scripts/branch-start.sh || true)" '^[1-9]'

echo
if [ "$FAIL" -gt 0 ]; then echo "❌ $FAIL 건 실패 · $PASS 건 통과"; exit 1; fi
echo "✅ 전부 통과 ($PASS 건)"
