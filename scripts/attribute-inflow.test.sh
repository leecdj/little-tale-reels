#!/usr/bin/env bash
# attribute-inflow.py 짝 시험 — 48시간 귀속(설계서 §3-9 D3 · P3 Task 4). 네트워크 0 · 임시 루트.
#
# 🔴 왜: ① 창이 날짜 경계를 반올림하면 19:00 게시 편이 하루치를 통째로 먹는다 — 비례로 자른다(test_window_prorates_days)
#    ② 일별 원본이 하루라도 비면 그 창은 **null** 이지 0 이 아니다(절대룰 7) ③ 기준선은 직전 7일 일평균 × 2 다.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
TMP="$(mktemp "${TMPDIR:-/tmp}/lt-inflow-test-$$-XXXXXX.py")"
R="$(mktemp -d "${TMPDIR:-/tmp}/lt-inflow-root-$$-XXXXXX")"
trap 'rm -rf "$TMP" "$R"' EXIT
PASS=0; FAIL=0
t() { if [ "$2" = "$3" ]; then PASS=$((PASS+1)); else FAIL=$((FAIL+1)); echo "❌ $1: 기대 [$3] 실제 [$2]"; fi; }

cat > "$TMP" <<'PYEOF'
import sys, os, json, importlib.util, datetime as dt, subprocess
spec = importlib.util.spec_from_file_location("ai", os.path.join(sys.argv[1], "attribute-inflow.py")); ai = importlib.util.module_from_spec(spec); spec.loader.exec_module(ai)
spec2 = importlib.util.spec_from_file_location("exp", os.path.join(sys.argv[1], "export-episodes.py")); exp = importlib.util.module_from_spec(spec2); spec2.loader.exec_module(exp)
R = sys.argv[2]; KST = dt.timezone(dt.timedelta(hours=9)); now = dt.datetime(2026, 10, 19, 15, 0, tzinfo=KST)
def days(a, b, v):   # a..b 포함 · 일별 v
    d0 = dt.date.fromisoformat(a); d1 = dt.date.fromisoformat(b); out = {}
    while d0 <= d1: out[d0.isoformat()] = v; d0 += dt.timedelta(days=1)
    return out
series = {**days("2026-09-24", "2026-09-30", 10), **days("2026-10-01", "2026-10-03", 24)}
print("WINDOW", ai.window_sum(series, "2026-10-01T19:00+09:00", 48), ai.window_sum(series, "2026-10-02T19:00+09:00", 48))   # 5+24+19=48 · 10-04 없음 → None
print("BASE", ai.baseline_daily(series, "2026-10-01T19:00+09:00", 7), ai.baseline_daily(series, "2026-09-30T19:00+09:00", 7))   # 09-24..30 → 10 · 09-23 없음 → None
a = ai.attribute("2026-10-01T19:00+09:00", series); print("ATTR", a["window"], a["baseline2d"], a["lift"], ai.attribute("2026-10-01T19:00+09:00", None))
# CLI — _account.json(ig_api_daily.profile_views) · _product_daily.json(visits·payments) → 원장 inflow 블록
os.makedirs(os.path.join(R, "data", "insights"), exist_ok=True)
json.dump({"ig_api_daily": {d: {"profile_views": v, "follower_count": 1} for d, v in series.items()}}, open(os.path.join(R, "data", "insights", "_account.json"), "w"))
json.dump({d: {"visits": v * 2, "payments": 0} for d, v in series.items()}, open(os.path.join(R, "data", "insights", "_product_daily.json"), "w"))
json.dump({"slug": "2026-10-01-a", "status": "live", "posted_at": "2026-10-01T19:00+09:00", "reach": 1000}, open(os.path.join(R, "data", "insights", "2026-10-01-a.json"), "w"))
json.dump({"slug": "2026-10-10-b", "status": "live", "posted_at": "2026-10-10T19:00+09:00", "reach": 900}, open(os.path.join(R, "data", "insights", "2026-10-10-b.json"), "w"))
out = subprocess.run([sys.executable, os.path.join(sys.argv[1], "attribute-inflow.py"), "--root", R, "--json", "--now", "2026-10-19T15:00+09:00"], capture_output=True, text=True)
ra = json.load(open(os.path.join(R, "data", "insights", "2026-10-01-a.json"))); rb = json.load(open(os.path.join(R, "data", "insights", "2026-10-10-b.json")))
print("CLI", out.returncode, ra["inflow"]["visits"]["window"], ra["inflow"]["product_visits"]["window"], ra["inflow"]["payments"]["lift"], rb["inflow"]["visits"], "computed_at" in rb["inflow"])
rows = [{"day": "2026-10-01", "visitors": 30, "orders": 2, "books": 1}, {"date": "2026-10-02T00:00:00", "visits": 31, "payments": 0}, {"x": 1}]
ing = ai.ingest_trend(rows); ing2 = ai.ingest_trend({"rows": rows}); ing3 = ai.ingest_trend({"2026-10-03": {"visits": 5}})
print("INGEST", ing["2026-10-01"]["visits"], ing["2026-10-01"]["payments"], ing["2026-10-02"]["visits"], ing["2026-10-02"]["books"], len(ing), len(ing2), ing3["2026-10-03"]["visits"], ai.ingest_trend("junk"))
# 리뷰 C1 — 같은 입력이면 원장을 다시 쓰지 않는다(computed_at 그대로 · 파일 바이트 동일)
b1 = open(os.path.join(R, "data", "insights", "2026-10-01-a.json"), "rb").read()
subprocess.run([sys.executable, os.path.join(sys.argv[1], "attribute-inflow.py"), "--root", R, "--now", "2026-10-19T16:30+09:00"], capture_output=True, text=True)
b2 = open(os.path.join(R, "data", "insights", "2026-10-01-a.json"), "rb").read()
print("IDEMPOTENT", b1 == b2)
o = {e["slug"]: e for e in exp.build(R, [], now)["episodes"]}
print("EXPORT", o["2026-10-01-a"]["metrics"]["inflow"]["visits"]["window"], o["2026-10-10-b"]["metrics"]["inflow"]["visits"])
PYEOF

OUT="$(python3 "$TMP" "$HERE" "$R" 2>&1)" || { echo "❌ 실행 실패:"; echo "$OUT" | tail -5; exit 1; }
g() { printf '%s\n' "$OUT" | grep "^$1 " | cut -d' ' -f2-; }
t "창 48시간 — 날짜 경계 비례(5+24+19) · 하루라도 없으면 None (test_window_prorates_days)" "$(g WINDOW)" "48.0 None"
t "기준선 — 직전 7일 일평균 · 하루라도 없으면 None" "$(g BASE)" "10.0 None"
t "귀속 — 창 48 · 기준선×2 20 · lift 28 · 시계열 없으면 None" "$(g ATTR)" "48.0 20.0 28.0 None"
t "CLI — 원장 inflow 블록(방문·제품 방문·결제) · 일별이 없는 편은 None · computed_at" "$(g CLI)" "0 48.0 96.0 0.0 None True"
t "export — metrics.inflow 통과" "$(g EXPORT)" "48.0 None"
t "리뷰 C1 — 같은 입력이면 원장을 다시 안 쓴다(computed_at 재도장 없음)" "$(g IDEMPOTENT)" "True"
t "admin_daily_trend 관대한 읽기 — 칸 이름 셋 · 날짜 자르기 · 모르는 행 버림 · {rows} · 날짜 키 dict · 쓰레기는 빈 dict" "$(g INGEST)" "30 2 31 None 2 2 5 {}"
echo "PASS $PASS FAIL $FAIL"
[ "$FAIL" -eq 0 ]
