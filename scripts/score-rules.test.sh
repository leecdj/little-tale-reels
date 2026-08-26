#!/usr/bin/env bash
# score-rules.py 회귀 테스트
#
# 실제 docs/SCORECARD.md 로 한 번 돌리고(정합성), 나머지는 임시 원장을 만들어
# 각 실패 유형을 하나씩 재현한다. 실패 유형이 재현 안 되면 채점기가 조용히 통과시킨다는 뜻이다.
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SCRIPT="$ROOT/scripts/score-rules.py"
PASS=0
FAIL=0

ok()   { PASS=$((PASS+1)); echo "  ✅ $1"; }
bad()  { FAIL=$((FAIL+1)); echo "  ❌ $1"; }

# 임시 레포를 만들어 SCORECARD/SWIPE-FILE 만 갈아끼운다.
# score-rules.py 는 자기 위치 기준으로 ROOT 를 잡으므로 스크립트도 같이 복사한다.
make_fixture() {  # $1=ledger rows (표 본문), $2=swipe ids (공백 구분)
  local dir; dir="$(mktemp -d)"
  mkdir -p "$dir/scripts" "$dir/docs"
  cp "$SCRIPT" "$dir/scripts/score-rules.py"
  {
    echo "## 규칙 원장"
    echo
    echo "| ID | 가설 | 층 1 배선 | 층 2 지표 | 합격선 | 표본 | 등재 | 만료 | 상태 |"
    echo "|---|---|---|---|---|---|---|---|---|"
    printf '%s\n' "$1"
  } > "$dir/docs/SCORECARD.md"
  {
    echo "| ID | x | y | z | w |"
    for id in $2; do echo "| **$id** | a | b | c | d |"; done
  } > "$dir/docs/SWIPE-FILE.md"
  echo "$dir"
}

run_fixture() { python3 "$1/scripts/score-rules.py" "${@:2}" 2>&1; }

echo "▶ score-rules.py 테스트"

# 1) 실제 원장이 정합인가 (만료·모순·유령 배선 0)
out="$(python3 "$SCRIPT" 2>&1)"; rc=$?
if [ $rc -eq 0 ]; then ok "실제 SCORECARD.md 정합"; else bad "실제 SCORECARD.md 실패: $out"; fi

# 2) 만료 — 기준일을 미래로 밀면 미판정 규칙이 걸려야 한다
out="$(python3 "$SCRIPT" --today 2030-01-01 2>&1)"; rc=$?
if [ $rc -ne 0 ] && echo "$out" | grep -q "만료"; then ok "만료 검출"; else bad "만료를 못 잡았다"; fi

# 3) 고아 ID — SWIPE-FILE 에 없는 규칙
d="$(make_fixture '| **T99** | h | `scripts/score-rules.py` R1 | m | b | 3편 | 2026-08-16 | 2027-02-16 | `✅배선됨` |' 'T1')"
out="$(run_fixture "$d")"
if echo "$out" | grep -q "고아 ID"; then ok "고아 ID 검출"; else bad "고아 ID를 못 잡았다: $out"; fi
rm -rf "$d"

# 4) 모순 — 배선됐다면서 배선란이 비었다
d="$(make_fixture '| **T1** | h | — | m | b | 3편 | 2026-08-16 | 2027-02-16 | `✅배선됨` |' 'T1')"
out="$(run_fixture "$d")"
if echo "$out" | grep -q "모순"; then ok "빈 배선란 모순 검출"; else bad "빈 배선란을 못 잡았다: $out"; fi
rm -rf "$d"

# 5) 모순 — 판정불가인데 사유가 없다
d="$(make_fixture '| **T1** | h | — | m | b | — | 2026-08-16 | 2027-02-16 | `🚫판정불가` |' 'T1')"
out="$(run_fixture "$d")"
if echo "$out" | grep -q "사유가 없다"; then ok "판정불가 무사유 검출"; else bad "무사유를 못 잡았다: $out"; fi
rm -rf "$d"

# 6) 유령 배선 — 없는 파일을 가리킨다
d="$(make_fixture '| **T1** | h | `scripts/nope.py` R1 | m | b | 3편 | 2026-08-16 | 2027-02-16 | `✅배선됨` |' 'T1')"
out="$(run_fixture "$d")"
if echo "$out" | grep -q "유령 배선"; then ok "유령 배선 검출"; else bad "유령 배선을 못 잡았다: $out"; fi
rm -rf "$d"

# 6-2) 유령 규칙 — 파일은 있는데 그 안에 규칙 번호 구현이 없다
#      파일 존재만 보면 "check-slides.py R99" 같은 거짓 주장을 통과시킨다.
d="$(make_fixture '| **T1** | h | `scripts/score-rules.py` **R99** | m | b | 3편 | 2026-08-16 | 2027-02-16 | `✅배선됨` |' 'T1')"
out="$(run_fixture "$d")"
if echo "$out" | grep -q "규칙 99 구현이 없다"; then ok "유령 규칙번호 검출"; else bad "유령 규칙번호를 못 잡았다: $out"; fi
rm -rf "$d"

# 6-3) 배선대기 줄은 규칙번호 검사를 안 한다 (아직 안 만든 게 정상이므로 소음이면 안 된다)
d="$(make_fixture '| **T1** | h | `scripts/score-rules.py` **R99** | m | b | 3편 | 2026-08-16 | 2027-02-16 | `🔧배선대기` |' 'T1')"
out="$(run_fixture "$d")"
if echo "$out" | grep -q "규칙 99 구현이 없다"; then bad "배선대기 줄에 규칙번호 검사가 돌았다"; else ok "배선대기 줄은 규칙번호 검사 안 함"; fi
rm -rf "$d"

# 7) 상한 초과 — 🔴 **상한을 상수에서 읽어** 그보다 하나 많게 만든다 (2026-08-25).
#    옛 판은 «13줄»을 박아 뒀는데, 상한이 12→15 로 열리자 13줄이 **합법**이 되어
#    「상한 초과를 못 잡았다」로 뒤집혔다 — 규칙은 멀쩡한데 테스트가 옛 값을 시험한 것이다.
#    오늘만 같은 병을 네 스위트에서 봤다(제목 두께·자막 좌표·픽스처 날짜·여기).
CAP_N="$(sed -n 's/^MAX_TIER1_RULES = \([0-9]*\).*/\1/p' scripts/score-rules.py)"
[ -n "$CAP_N" ] || { echo "❌ score-rules.py 에서 MAX_TIER1_RULES 를 못 읽었다"; exit 1; }
rows=""; ids=""
for i in $(seq 1 $((CAP_N + 1))); do
  rows+="| **T$i** | h | \`scripts/score-rules.py\` R1 | m | b | 3편 | 2026-08-16 | 2027-02-16 | \`✅배선됨\` |"$'\n'
  ids+="T$i "
done
d="$(make_fixture "${rows%$'\n'}" "$ids")"
out="$(run_fixture "$d")"
if echo "$out" | grep -q "상한 초과"; then ok "상한 초과 검출"; else bad "상한 초과를 못 잡았다: $out"; fi
rm -rf "$d"

# 8) --gates 는 미배선이 있으면 1을 낸다
d="$(make_fixture '| **T1** | h | — | m | b | — | 2026-08-16 | 2027-02-16 | `🔧배선대기` |' 'T1')"
out="$(run_fixture "$d" --gates)"; rc=$?
if [ $rc -ne 0 ] && echo "$out" | grep -q "G1 미달"; then ok "--gates 미배선 시 실패"; else bad "--gates 가 미배선을 통과시켰다: $out"; fi
rm -rf "$d"

# 9) --gates 는 전부 배선되면 0을 낸다
d="$(make_fixture '| **T1** | h | `scripts/score-rules.py` R1 | m | b | 3편 | 2026-08-16 | 2027-02-16 | `✅배선됨` |' 'T1')"
out="$(run_fixture "$d" --gates)"; rc=$?
if [ $rc -eq 0 ] && echo "$out" | grep -q "G1 달성"; then ok "--gates 전부 배선 시 통과"; else bad "--gates 가 배선 완료를 통과 안 시켰다: $out"; fi
rm -rf "$d"

echo
echo "통과 $PASS · 실패 $FAIL"
[ "$FAIL" -eq 0 ]
