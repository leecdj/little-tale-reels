#!/usr/bin/env bash
# log-insight.py 짝 시험 — 캡처 한 벌이 `hand` 에 통째로 들어가는지, 시각이 섞인 비율을
# 안 내는지만 본다 (ADR-0439 기계 2).
#
# 🔴 파이썬을 `$(python3 - <<EOF ...)` 로 부르지 않는다 — bash 3.2 가 죽는다
#    (collect-ig-metrics.test.sh 머리말 참조).
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/lt-li-test-$$-XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
PASS=0; FAIL=0
t() { if [ "$2" = "$3" ]; then PASS=$((PASS+1)); else FAIL=$((FAIL+1)); echo "❌ $1: 기대 [$3] 실제 [$2]"; fi; }

mkdir -p "$WORK/scripts" "$WORK/data/insights"
cp "$HERE/log-insight.py" "$WORK/scripts/"
LI="$WORK/scripts/log-insight.py"
EP="$WORK/data/insights/ep.json"
fresh() { printf '%s' '{"slug":"ep","status":"live","views":100,"reach":90,"duration_sec":20,"avg_watch_sec":5,"measured_at":"2026-09-19T20:56+09:00","measure_source":"buffer-api","attempts":[{"metrics_at":"2026-09-19T06:30+09:00"}]}' > "$EP"; }
get() { python3 -c "import json,sys;d=json.load(open('$EP'));print(eval(sys.argv[1],{'d':d}))" "$1"; }

echo "▶ 캡처 한 벌은 hand 에 통째로 들어간다"
fresh
OUT="$(python3 "$LI" ep --views 1200 --reach 1000 --avg-watch 10 --follows 5 \
        --likes 4 --comments 0 --sends 9 --saves 7 --at "2026-09-19T20:50+09:00" 2>&1)"
t "hand.reach"        "$(get "d['hand']['reach']")"        "1000"
t "hand.follows"      "$(get "d['hand']['follows']")"      "5"
t "hand.sends"        "$(get "d['hand']['sends']")"        "9"
t "hand.avg_watch"    "$(get "d['hand']['avg_watch_sec']")" "10.0"
t "캡처 시각을 적는다"  "$(get "d['hand']['measured_at']")"  "2026-09-19T20:50+09:00"
# 🔴 최상위(기계 칸)는 그대로 둔다 — 수집기가 스스로 갱신하는 자리다
t "최상위 도달은 안 덮는다" "$(get "d['reach']")"            "90"
t "팔/도달을 같은 시각으로 센다" "$(printf '%s' "$OUT" | grep -c '0.50%')" "1"

echo "▶ 🔴 도달 없이 팔로우만 주면 비율을 «안 센다»"
# 옛 판은 캡처 팔로우 ÷ Buffer 도달을 내서 실측에서 6~26배 부풀었다.
fresh
OUT2="$(python3 "$LI" ep --follows 5 2>&1 || true)"
t "부풀린 비율을 안 찍는다"   "$(printf '%s' "$OUT2" | grep -c '5.56%')" "0"
t "왜 안 세는지 말한다"       "$(printf '%s' "$OUT2" | grep -c '시각이 섞인')" "1"

echo "▶ 🔴 이미 나간 편의 라벨은 원장에 적는다 (대본을 만지면 굽기 게이트가 돈다)"
fresh
python3 "$LI" ep --stance defend-child >/dev/null 2>&1
t "stance 가 원장에 적힌다"   "$(get "d['stance']")" "defend-child"
t "다른 칸은 안 건드린다"     "$(get "d['reach']")"  "90"
t "모르는 값은 거부한다"      "$(python3 "$LI" ep --stance nonsense >/dev/null 2>&1 && echo 받음 || echo 거부)" "거부"

echo "▶ skip 없이 불러도 안 터진다"
fresh
python3 "$LI" ep --follows 1 --reach 10 >/dev/null 2>"$WORK/err" || true
t "traceback 이 없다"        "$(grep -c Traceback "$WORK/err" || true)" "0"

echo "▶ P3 (2026-10-19 · 설계서 §3-9) — 유지 곡선 3값(2s·5s·15s)은 retention 과 hand.retention 에 · 부분 갱신은 병합"
fresh
python3 "$LI" ep --ret2 80 --ret5 55 --ret15 30 --at "2026-10-19T15:00+09:00" >/dev/null 2>&1
t "retention.5s"          "$(get "d['retention']['5s']")"         "55.0"
t "hand.retention.2s"     "$(get "d['hand']['retention']['2s']")" "80.0"
python3 "$LI" ep --ret15 25 >/dev/null 2>&1
t "부분 갱신 — 2s 는 그대로" "$(get "d['retention']['2s']")"        "80.0"
t "부분 갱신 — 15s 는 새 값" "$(get "d['retention']['15s']")"       "25.0"

echo "log-insight.test.sh — 통과 $PASS · 실패 $FAIL"
[ "$FAIL" = 0 ]
