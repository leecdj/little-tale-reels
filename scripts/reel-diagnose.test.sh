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
    r = {"slug": "2026-09-01-x", "_mult": 1.0, "_eng": 1.0, "_skip": None, "_surv": None}
    r.update(kw); return r

# 🔴 건너뛰기가 없으면 A·B·C 를 고르지 않는다 — 이게 이 판의 핵심 교정이다
print("D",     rd.diagnose(ep()))
print("DLOW",  rd.diagnose(ep(_mult=0.3)))
print("DENG",  rd.diagnose(ep(_eng=0.2)))
# 평균 시청이 아무리 길어도 건너뛰기 없이는 판정 불가
print("DWATCH", rd.diagnose(ep(_eng=1.0, _mult=1.0)))

print("A",  rd.diagnose(ep(_skip=75.0, _surv=0.88)))   # 훅만
print("B",  rd.diagnose(ep(_skip=60.0, _surv=0.40)))   # 본문만
print("C",  rd.diagnose(ep(_skip=75.0, _surv=0.37)))   # 둘 다
print("OK", rd.diagnose(ep(_skip=60.0, _surv=0.88)))   # 둘 다 기준선 안
# 경계: 판정선 위는 안 걸린다
print("EDGE", rd.diagnose(ep(_skip=rd.T_SKIP_BAD, _surv=rd.T_SURV_LOW)))
# 건너뛰기는 있고 시청 데이터가 없으면 본문은 못 본다 → 훅만 판정
print("SKIPONLY", rd.diagnose(ep(_skip=75.0)))

# 통과자 시청 역산 — 미워 15.8초 · 평균 6초
print("SURV64", round(rd.survivor_ratio(6, 15.8, 64.1), 3))
print("SURV55", round(rd.survivor_ratio(6, 15.8, 55.0), 3))
# 긴 편은 통과자도 절반을 못 본다 — 거짓말 38.6초 · 평균 7초
print("SURVLONG", round(rd.survivor_ratio(7, 38.6, 64.1), 3))
# 값이 없으면 None
print("SURVNONE", rd.survivor_ratio(None, 15.8, 64.1), rd.survivor_ratio(6, 15.8, None))

# 기준선 — 직전 5편 중앙값. 5편이 안 되면 배수가 없다
rows = [{"slug": f"s{i}", "posted_at": f"2026-09-0{i+1}T20:00+09:00", "reach": v}
        for i, v in enumerate([100, 200, 300, 400, 500, 1000])]
rd.baselines(rows)
print("BASE", rows[4]["_base"], rows[5]["_base"], round(rows[5]["_mult"], 2))
PYEOF

OUT="$(python3 "$TMP" "$HERE")"
g() { echo "$OUT" | grep "^$1 " | cut -d' ' -f2; }

t "건너뛰기 없으면 판정 불가"        "$(g D)" "D"
t "판정 불가 + 도달 눌림"            "$(g DLOW)" "D-low"
t "판정 불가 + 반응 없음"            "$(g DENG)" "D-eng"
t "평균 시청만으로 A/B 를 고르지 않는다" "$(g DWATCH)" "D"
t "A — 훅 병목"                      "$(g A)" "A"
t "B — 본문 병목"                    "$(g B)" "B"
t "C — 둘 다"                        "$(g C)" "C"
t "OK — 둘 다 기준선 안"             "$(g OK)" "OK"
t "판정선 위는 안 걸린다"            "$(g EDGE)" "OK"
t "시청 데이터 없으면 훅만 판정"     "$(g SKIPONLY)" "A"
t "통과자 시청 역산 (스킵 64%)"      "$(g SURV64)" "0.888"
t "스킵이 낮으면 통과자 시청도 낮다" "$(g SURV55)" "0.728"
t "긴 편은 통과자도 절반 미만"       "$(g SURVLONG)" "0.436"
t "값이 없으면 None"                 "$(echo "$OUT" | grep '^SURVNONE')" "SURVNONE None None"
t "기준선은 직전 5편 중앙값"         "$(echo "$OUT" | grep '^BASE')" "BASE None 300 3.33"

echo "reel-diagnose.test.sh — 통과 $PASS · 실패 $FAIL"
[ "$FAIL" = 0 ]
