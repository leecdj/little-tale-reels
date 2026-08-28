#!/usr/bin/env bash
# speech-rate.py 검증 (이 저장소엔 테스트 프레임워크가 없다 — 실행 기반 검증)
#
# 여기서 못 박는 것 다섯:
#   ① 폭 계산이 `==강조==` 표시를 뺀다 (안 빼면 상한이 조용히 깎인다)
#   ② 지금 쓰는 속도(1.25)에 **실측이 있다** — 경고 없이 답한다
#   ③ 안 잰 속도는 **경고를 찍고** 어림한다 (조용히 어림하지 않는다)
#   ④ 보이스별 조회가 같은 보이스 안에서 먼저 떨어진다
#   ⑤ `--measure` 가 «0건 통과» 를 못 한다
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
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

# ④ 보이스별 — Zephyr 1.40 은 Zephyr 안에서 어림한다 (다른 보이스로 안 샌다)
O=$(python3 -c "
import importlib.util
s=importlib.util.spec_from_file_location('sr','scripts/speech-rate.py')
m=importlib.util.module_from_spec(s); s.loader.exec_module(m)
print(m.rate('Zephyr', 1.40)[2], m.rate('Kore', 1.25)[2])" 2>/dev/null)
t "보이스 안에서 어림한다" "$O" '^voice-approx exact$'

# ⑤ --measure 가 0건을 통과시키지 않는다
O=$($P --measure 2>&1 || true)
t "--measure 가 표를 낸다" "$O" 'BY_SPEED'
N=$(printf '%s\n' "$O" | grep -cE '^\s+[0-9.]+: \(')
t "--measure 가 5행 이상" "$N" '^([5-9]|[0-9]{2,})$'

[ "$FAIL" = 0 ] && echo "✅ speech-rate 통과" || { echo "❌ 실패"; exit 1; }
