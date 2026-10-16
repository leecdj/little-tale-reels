#!/usr/bin/env bash
# approve-script.sh 짝 시험 — 게이트 ① 승인 기록(해시)·--check (approve-scenes.sh 와 같은 꼴).
#
# 🔴 왜 (2026-10-16 · P2 Task 2): 지금은 대본 승인의 흔적이 커밋 메시지·채팅에만 있다. 조종간이 「대본 승인」을
#    누르면 러너가 이 기록을 남기고 gen-scenes 가 돈다 — 승인 뒤 대본이 바뀌면 해시가 깨져 다시 묻는다
#    (approve-scenes 의 「한 장만 바꿨으니 괜찮겠지」 교훈과 같은 자리).
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
T="$(mktemp -d "${TMPDIR:-/tmp}/lt-as-test-$$-XXXXXX")"; trap 'rm -rf "$T"' EXIT
t()  { if echo "$2" | grep -qF "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 없음: '$3' (받음: $(echo "$2" | head -2))"; FAIL=1; fi; }
te() { if [ "$2" = "$3" ]; then echo "  ✓ $1"; else echo "  ✗ $1 — 종료코드 기대 $3 실제 $2"; FAIL=1; fi; }

D="$T/2026-11-10-시험편"; mkdir -p "$D"; printf '{"meta":{"ep":"EP.40"},"cuts":[{"vo":["a"]}]}' > "$D/storyboard.json"

./scripts/approve-script.sh "$D" --check >/dev/null 2>&1; RC=$?
te "기록 없이 --check 는 1" "$RC" "1"
OUT="$(./scripts/approve-script.sh "$D" 2>&1)"; RC=$?
te "기록 — 종료 0" "$RC" "0"
t  "기록 파일이 생긴다" "$(ls -a "$D")" ".approved-script"
t  "첫 줄은 64자 해시" "$(head -1 "$D/.approved-script" | awk '{print length($0)}')" "64"
./scripts/approve-script.sh "$D" --check >/dev/null 2>&1; RC=$?
te "기록 뒤 --check 는 0" "$RC" "0"
printf '{"meta":{"ep":"EP.40"},"cuts":[{"vo":["b"]}]}' > "$D/storyboard.json"
OUT="$(./scripts/approve-script.sh "$D" --check 2>&1)"; RC=$?
te "대본이 바뀌면 --check 는 1" "$RC" "1"
t  "이유 — 승인 뒤에 바뀌었다" "$OUT" "바뀌었다"
E="$T/빈편"; mkdir -p "$E"
./scripts/approve-script.sh "$E" >/dev/null 2>&1; RC=$?
te "storyboard.json 없으면 2" "$RC" "2"

[ "$FAIL" -eq 0 ] && echo "PASS" || { echo "FAIL"; exit 1; }
