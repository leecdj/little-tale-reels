#!/usr/bin/env bash
# reel-diagnose.py 짝 시험 — 진단 규칙의 «첫 매치»와 기준선 계산만 본다.
#
# 🔴 히어독을 명령 치환 안에 넣지 않는다 (macOS 기본 bash 3.2 · collect-ig-metrics.test.sh 머리말).
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
TMP="$(mktemp "${TMPDIR:-/tmp}/lt-diag-test-$$-XXXXXX.py")"
trap 'rm -f "$TMP"' EXIT
PASS=0; FAIL=0
t() { if [ "$2" = "$3" ]; then PASS=$((PASS+1)); else FAIL=$((FAIL+1)); echo "❌ $1: 기대 [$3] 실제 [$2]"; fi; }

cat > "$TMP" <<'PYEOF'
import sys, os, importlib.util
spec = importlib.util.spec_from_file_location("rd", os.path.join(sys.argv[1], "reel-diagnose.py"))
rd = importlib.util.module_from_spec(spec); spec.loader.exec_module(rd)

def ep(**kw):
    r = {"slug": "2026-09-01-x", "_mult": 1.0, "_watch": None, "_payoff": None,
         "_eng": 1.0, "_save": 0.3, "_share": 0.3}
    r.update(kw); return r

# 규칙은 «첫 매치» 하나다 — 위에서부터
print("D1", rd.diagnose(ep(_mult=0.3, _eng=0.1)))                  # 도달이 먼저 걸린다
print("D2", rd.diagnose(ep(_watch=0.16, _payoff=0.9, _eng=0.1)))   # 도달 정상이면 시청
print("D3", rd.diagnose(ep(_watch=0.40, _payoff=0.82, _eng=0.1)))  # 시청 정상이면 페이오프
print("D4", rd.diagnose(ep(_payoff=0.35, _eng=0.2)))               # 페이오프 정상이면 참여
print("D5", rd.diagnose(ep(_save=0.05, _share=0.45)))              # 공유만 된다
print("D6", rd.diagnose(ep(_save=0.44, _share=0.07)))              # 저장만 된다
print("OK", rd.diagnose(ep()))
# 값이 없으면 그 규칙은 건너뛴다 — None 으로 오판하지 않는다
print("NONE", rd.diagnose(ep(_mult=None, _watch=None, _payoff=None, _eng=None, _save=None, _share=None)))
# 경계: 정확히 판정선이면 안 걸린다
print("EDGE", rd.diagnose(ep(_mult=rd.T_REACH_LOW, _payoff=rd.T_PAYOFF_LATE, _eng=rd.T_ENG_LOW)))

# 기준선 — 직전 5편 중앙값. 5편이 안 되면 배수가 없다
rows = [{"slug": f"s{i}", "posted_at": f"2026-09-0{i+1}T20:00+09:00", "reach": v}
        for i, v in enumerate([100, 200, 300, 400, 500, 1000])]
rd.baselines(rows)
print("BASE", rows[4]["_base"], rows[5]["_base"], round(rows[5]["_mult"], 2))
PYEOF

OUT="$(python3 "$TMP" "$HERE")"
g() { echo "$OUT" | grep "^$1 " | cut -d' ' -f2; }

t "D1 도달이 먼저 걸린다"       "$(g D1)" "D1"
t "D2 도달 정상이면 시청"       "$(g D2)" "D2"
t "D3 시청 정상이면 페이오프"   "$(g D3)" "D3"
t "D4 페이오프 정상이면 참여"   "$(g D4)" "D4"
t "D5 공유만 되는 편"           "$(g D5)" "D5"
t "D6 저장만 되는 편"           "$(g D6)" "D6"
t "걸리는 게 없으면 OK"         "$(g OK)" "OK"
t "값이 없으면 오판하지 않는다" "$(g NONE)" "OK"
t "판정선 위는 안 걸린다"       "$(g EDGE)" "OK"
t "기준선은 직전 5편 중앙값"    "$(echo "$OUT" | grep '^BASE')" "BASE None 300 3.33"

echo "reel-diagnose.test.sh — 통과 $PASS · 실패 $FAIL"
[ "$FAIL" = 0 ]
