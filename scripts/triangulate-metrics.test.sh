#!/usr/bin/env bash
# triangulate-metrics.py 짝 시험 — 세 출처 삼각 대조(설계서 §3-9 D4 · P3 Task 5). 네트워크 0 · 임시 루트.
#
# 🔴 왜: 같은 릴스의 같은 지표를 Buffer(최상위) · 앱 캡처(hand) · API(ig_api) 가 다르게 말하면 보드의 숫자는 «누구 말»인지 몰라 믿을 수 없다.
#    ① 있는 짝만 비교하고 하나뿐이면 ok 는 null(test_two_sources_only) ② ±2% 안이면 True ③ 밖이면 False 와 빨간 목록 — 셋을 못 박는다.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
TMP="$(mktemp "${TMPDIR:-/tmp}/lt-tri-test-$$-XXXXXX.py")"
R="$(mktemp -d "${TMPDIR:-/tmp}/lt-tri-root-$$-XXXXXX")"
trap 'rm -rf "$TMP" "$R"' EXIT
PASS=0; FAIL=0
t() { if [ "$2" = "$3" ]; then PASS=$((PASS+1)); else FAIL=$((FAIL+1)); echo "❌ $1: 기대 [$3] 실제 [$2]"; fi; }

cat > "$TMP" <<'PYEOF'
import sys, os, json, importlib.util, datetime as dt, subprocess
spec = importlib.util.spec_from_file_location("tr", os.path.join(sys.argv[1], "triangulate-metrics.py")); tr = importlib.util.module_from_spec(spec); spec.loader.exec_module(tr)
spec2 = importlib.util.spec_from_file_location("exp", os.path.join(sys.argv[1], "export-episodes.py")); exp = importlib.util.module_from_spec(spec2); spec2.loader.exec_module(exp)
R = sys.argv[2]; KST = dt.timezone(dt.timedelta(hours=9)); now = dt.datetime(2026, 10, 19, 15, 0, tzinfo=KST)
print("CMP", tr.compare({"buffer": 1000, "hand": 1015})["ok"], tr.compare({"buffer": 1000, "hand": 1100})["ok"], tr.compare({"buffer": 1000})["ok"],
      tr.compare({"buffer": 1000, "hand": None, "ig_api": 1010})["ok"], tr.compare({"buffer": None, "hand": None})["ok"])   # test_two_sources_only
c = tr.compare({"buffer": 1000, "hand": 1100, "ig_api": 1010}); print("SPREAD", round(c["spread"], 3), len(c["pairs"]), c["pairs"][0]["a"] if c["pairs"] else None)
# 측정 시각이 24h 넘게 다르면 그 짝은 안 견준다 — 캡처는 09-20 · Buffer 는 10-16 이면 수가 다른 게 당연하다(거짓 빨강 8/18 실측)
sk = tr.compare({"buffer": 1000, "hand": 1500}, ats={"buffer": "2026-10-16T21:20+09:00", "hand": "2026-09-20T20:50+09:00"})
ok = tr.compare({"buffer": 1000, "hand": 1015}, ats={"buffer": "2026-10-16T21:20+09:00", "hand": "2026-10-16T09:00+09:00"})
print("SKEW", sk["ok"], len(sk["skipped"]), sk["why"] is not None, ok["ok"], ok["pairs"][0]["gap_h"])
rec = {"views": 1000, "reach": 900, "saves": 10, "sends": 4, "hand": {"views": 1010, "reach": 950, "saves": 10}, "ig_api": {"reach": 905, "shares": 4}}
tg = tr.triangulate(rec); print("TRI", tg["views"]["ok"], tg["reach"]["ok"], tg["saves"]["ok"], tg["shares"]["ok"], sorted(tg.keys()))
# CLI — 원장 triangulation 블록 · 불일치 편은 stdout 과 exit 1
os.makedirs(os.path.join(R, "data", "insights"), exist_ok=True)
json.dump(dict(rec, slug="2026-10-01-a", status="live", posted_at="2026-10-01T19:00+09:00"), open(os.path.join(R, "data", "insights", "2026-10-01-a.json"), "w"))
json.dump({"slug": "2026-10-02-b", "status": "live", "posted_at": "2026-10-02T19:00+09:00", "views": 500, "reach": 400}, open(os.path.join(R, "data", "insights", "2026-10-02-b.json"), "w"))
out = subprocess.run([sys.executable, os.path.join(sys.argv[1], "triangulate-metrics.py"), "--root", R, "--json", "--now", "2026-10-19T15:00+09:00"], capture_output=True, text=True)
ra = json.load(open(os.path.join(R, "data", "insights", "2026-10-01-a.json"))); rb = json.load(open(os.path.join(R, "data", "insights", "2026-10-02-b.json")))
print("CLI", out.returncode, ra["triangulation"]["reach"]["ok"], ra["triangulation"]["views"]["ok"], rb["triangulation"]["views"]["ok"], "2026-10-01-a" in out.stdout, "reach" in out.stdout)
b1 = open(os.path.join(R, "data", "insights", "2026-10-01-a.json"), "rb").read()
subprocess.run([sys.executable, os.path.join(sys.argv[1], "triangulate-metrics.py"), "--root", R, "--now", "2026-10-19T16:30+09:00"], capture_output=True, text=True)
b2 = open(os.path.join(R, "data", "insights", "2026-10-01-a.json"), "rb").read()
print("IDEMPOTENT", b1 == b2)
o = {e["slug"]: e for e in exp.build(R, [], now)["episodes"]}
print("EXPORT", o["2026-10-01-a"]["metrics"]["triangulation"]["reach"]["ok"], o["2026-10-02-b"]["metrics"]["triangulation"]["views"]["ok"])
PYEOF

OUT="$(python3 "$TMP" "$HERE" "$R" 2>&1)" || { echo "❌ 실행 실패:"; echo "$OUT" | tail -5; exit 1; }
g() { printf '%s\n' "$OUT" | grep "^$1 " | cut -d' ' -f2-; }
t "compare — ±2% True · 10% False · 하나뿐 None · None 출처는 빼고 둘이면 비교 · 전부 None 이면 None (test_two_sources_only)" "$(g CMP)" "True False None True None"
t "spread 는 최대 상대차(큰 값 분모 · 100/1100) · 짝은 셋" "$(g SPREAD)" "0.091 3 buffer"
t "시각 차 24h 초과 짝은 안 견준다(ok None · skipped 1 · why) · 같은 날은 견준다(gap 12.3h)" "$(g SKEW)" "None 1 True True 12.3"
t "triangulate — views ±1% ok · reach 5.6% 불일치 · saves 같음 · shares(sends↔ig_api.shares) 같음 · 네 지표" "$(g TRI)" "True False True True ['reach', 'saves', 'shares', 'views']"
t "CLI — 불일치가 있으면 exit 1 · 원장 블록 · 출처 하나뿐인 편은 None · 불일치 편·지표를 말한다" "$(g CLI)" "1 False True None True True"
t "export — metrics.triangulation 통과" "$(g EXPORT)" "False None"
t "리뷰 C1 — 같은 입력이면 원장을 다시 안 쓴다" "$(g IDEMPOTENT)" "True"
echo "PASS $PASS FAIL $FAIL"
[ "$FAIL" -eq 0 ]
