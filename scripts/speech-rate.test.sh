#!/usr/bin/env bash
# speech-rate.py 검증 (이 저장소엔 테스트 프레임워크가 없다 — 실행 기반 검증)
#
# 여기서 못 박는 것 여섯:
#   ① 폭 계산이 `==강조==` 표시를 뺀다 (안 빼면 상한이 조용히 깎인다)
#   ② 지금 쓰는 속도(1.25)에 **실측이 있다** — 경고 없이 답한다
#   ③ 안 잰 속도는 **경고를 찍고** 어림한다 (조용히 어림하지 않는다)
#   ④ 보이스별 조회가 같은 보이스 안에서 먼저 떨어진다
#   ⑤ `--measure` 가 «0건 통과» 를 못 한다
#   ⑥ 깨진 원장 하나가 **조용히** `continue` 로 사라지지 않는다 (CLAUDE.md §9)
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0

# ⑥ 을 위한 임시 루트 — $$ 로 가르고 trap 으로 치운다 (CLAUDE.md §「세션이 여럿이다」 4)
TMP="$(mktemp -d "${TMPDIR:-/tmp}/speech-rate-test.$$.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT
t() { if printf '%s' "$2" | grep -qE "$3"; then echo "  ✓ $1"
      else echo "  ✗ $1 — 기대 '/$3/' · 받음:"; printf '%s\n' "$2" | sed 's/^/      /'; FAIL=1; fi; }

P="python3 scripts/speech-rate.py"

# ① 폭 — «==엄마==» 는 2.0 이지 6.0 이 아니다
O=$(python3 -c "
import importlib.util
s=importlib.util.spec_from_file_location('sr','scripts/speech-rate.py')
m=importlib.util.module_from_spec(s); s.loader.exec_module(m)
print(round(m.cap_width('==엄마=='),2), round(m.cap_width('가 A'),2))")
t "폭: 강조 표시를 뺀다" "$O" '^2\.0 '
t "폭: 한글1 공백0.35 라틴0.55" "$O" ' 1\.9$'

# ② 1.25 는 실측이 있다 — stderr 가 비어야 한다
E=$(python3 -c "
import importlib.util
s=importlib.util.spec_from_file_location('sr','scripts/speech-rate.py')
m=importlib.util.module_from_spec(s); s.loader.exec_module(m)
print(m.base(1.25))" 2>&1 >/dev/null)
t "1.25 는 경고 없이 답한다" "${E:-EMPTY}" '^EMPTY$'

# ③ 안 잰 속도는 경고를 찍는다
E=$(python3 -c "
import importlib.util
s=importlib.util.spec_from_file_location('sr','scripts/speech-rate.py')
m=importlib.util.module_from_spec(s); s.loader.exec_module(m)
m.base(1.77)" 2>&1 >/dev/null)
t "안 잰 속도는 경고를 찍는다" "$E" '실측이 없다'

# ④ 보이스별 — Zephyr 1.40 은 이제 실측이 있어 exact 다(2026-08-29 추가).
#    1.50 은 여전히 안 잰 속도라 Zephyr 안에서 어림한다(다른 보이스로 안 샌다).
O=$(python3 -c "
import importlib.util
s=importlib.util.spec_from_file_location('sr','scripts/speech-rate.py')
m=importlib.util.module_from_spec(s); s.loader.exec_module(m)
print(m.rate('Zephyr', 1.40)[2], m.rate('Zephyr', 1.50)[2], m.rate('Kore', 1.25)[2])" 2>/dev/null)
t "Zephyr 1.40 은 exact, 1.50 은 보이스 안에서 어림한다" "$O" '^exact voice-approx exact$'

# ⑤ --measure 가 0건을 통과시키지 않는다
O=$($P --measure 2>&1 || true)
t "--measure 가 표를 낸다" "$O" 'BY_SPEED'
N=$(printf '%s\n' "$O" | grep -cE '^\s+[0-9.]+: \(')
t "--measure 가 5행 이상" "$N" '^([5-9]|[0-9]{2,})$'

# ⑥ 원장 하나가 깨져도 조용히 안 사라진다 — measure() 를 커스텀 root 로 직접 불러 stderr 를 본다.
#    CLI 는 root 를 못 바꾸니(플래그를 새로 안 만든다) importlib 로 함수를 직접 부른다.
mkdir -p "$TMP/output/x/y/voice"
printf '{ 이건 JSON 이 아니다' > "$TMP/output/x/y/voice/.lines.json"
mkdir -p "$TMP/output/a/b/voice"
printf '{"0-0": "ONETAKE|Kore|1.25|0|deadbeef00|안녕하세요 테스트입니다"}' \
  > "$TMP/output/a/b/voice/.lines.json"
ffmpeg -y -loglevel error -f lavfi -i anullsrc=r=24000:cl=mono -t 1 \
  "$TMP/output/a/b/voice/v-0-0.mp3" 2>/dev/null
E=$(python3 -c "
import importlib.util
s=importlib.util.spec_from_file_location('sr','scripts/speech-rate.py')
m=importlib.util.module_from_spec(s); s.loader.exec_module(m)
m.measure('$TMP')" 2>&1 >/dev/null)
t "깨진 원장은 stderr 에 경로가 남는다" "$E" 'x/y/voice/\.lines\.json'

# ⑦ pace 경로(ADR-0376) — 0.85~1.15 는 한 키(1.0)로 모이고, 옛 속도는 그대로다
O=$(python3 -c "
import importlib.util
s=importlib.util.spec_from_file_location('sr','scripts/speech-rate.py')
m=importlib.util.module_from_spec(s); s.loader.exec_module(m)
print(m.key_speed(0.93), m.key_speed(1.07), m.key_speed(1.0), m.key_speed(1.25), m.key_speed(1.4))")
t "pace 띠(0.85~1.15)는 키 1.0 으로 모인다" "$O" '^1\.0 1\.0 1\.0 '
t "옛 속도 키는 그대로다" "$O" ' 1\.25 1\.4$'
# ⑧ pace 경로의 행이 실측으로 있다 — 없으면 예측이 «어림»으로 떨어져 게이트 ①에서 길이를 틀린다
O=$(python3 -c "
import importlib.util
s=importlib.util.spec_from_file_location('sr','scripts/speech-rate.py')
m=importlib.util.module_from_spec(s); s.loader.exec_module(m)
print(m.rate('Zephyr',1.0)[2], m.rate('Kore',1.05)[2], m.rate('Vindemiatrix',0.95)[2], 1.0 in m.BY_SPEED)")
t "pace 화자 셋의 1.0 행이 exact 다 (띠 안의 값도 같은 행으로)" "$O" '^exact exact exact True$'

[ "$FAIL" = 0 ] && echo "✅ speech-rate 통과" || { echo "❌ 실패"; exit 1; }
