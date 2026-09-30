#!/usr/bin/env bash
# rule-claim.sh CLI 검증 — **크레딧도 원격 쓰기도 안 쓰는 표면만** 본다.
# 발급·훑기의 알맹이는 `scripts/_rule_number.test.sh` 가 잰다.
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
t() { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi; }

echo "▶ 인자 표면"
t "모르는 접두어는 거부한다"        "$(./scripts/rule-claim.sh ZZ 2>&1)"        "모르는 접두어"
t "접두어가 없으면 거부한다"        "$(./scripts/rule-claim.sh 2>&1)"           "접두어를 주세요"
t "모르는 인자는 거부한다"          "$(./scripts/rule-claim.sh --없는것 2>&1)"  "모르는 인자"
t "-n 은 숫자여야 한다"             "$(./scripts/rule-claim.sh S -n 둘 2>&1)"   "숫자여야"
t "--list 가 원격 예약을 보여준다"  "$(./scripts/rule-claim.sh --list 2>&1)"    "refs/rule-claims"
t "--help 가 메우기를 안내한다"     "$(./scripts/rule-claim.sh --help 2>&1)"    "backfill"

echo "▶ 메우기 — --dry-run 은 원격에 아무것도 안 민다 (ADR-0562)"
BEFORE="$(git ls-remote origin 'refs/rule-claims/*' 2>/dev/null | wc -l | tr -d ' ')"
OUT="$(./scripts/rule-claim.sh --backfill --dry-run 2>&1)"
AFTER="$(git ls-remote origin 'refs/rule-claims/*' 2>/dev/null | wc -l | tr -d ' ')"
t "--dry-run 이 무언가를 말한다"    "$OUT"     "(메울 것 없음|밀지 않았습니다)"
t "--dry-run 이 ref 수를 안 바꾼다" "$AFTER"   "^${BEFORE}$"
# 🔴 원장이 실물을 다 알아야 한다 — 뒤처지면 다음 발급이 남의 번호다.
#    (같은 판정을 `check-harness` C19 가 게이트에서 다시 한다.)
t "지금 원장은 실물을 다 안다"      "$OUT"     "메울 것 없음"

[ "$FAIL" = "0" ] && echo "✅ rule-claim CLI 통과" || echo "❌ 실패"
exit "$FAIL"
