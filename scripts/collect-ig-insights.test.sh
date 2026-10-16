#!/usr/bin/env bash
# collect-ig-insights.py 짝 시험 — 네트워크 없이 파싱·병합·토큰 갱신 파일 쓰기·«토큰 없음» 종료만 본다.
#
# 🔴 왜 (2026-10-16): 인스타 공식 API 가 주는 값(계정 일별 순증·프로필 방문 · 릴스 평균 시청)이 원장의 빈칸
#    ②③④ 를 채운다. 그런데 API 는 없는 메트릭을 **빈 data 로** 준다 — 그걸 0 으로 적으면 절대룰 7 을 어기고,
#    손 실측(hand)을 API 값이 덮으면 분자·분모 시각이 갈린다(2026-09-19 실측 6~26배). 그 두 자리를 여기서 못 박는다.
# 🔴 파이썬은 임시 파일로 부른다(bash 3.2). 응답 JSON 은 손으로 만든다.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
TMP="$(mktemp "${TMPDIR:-/tmp}/lt-cii-test-$$-XXXXXX.py")"
ENVF="$(mktemp "${TMPDIR:-/tmp}/lt-cii-env-$$-XXXXXX")"
trap 'rm -f "$TMP" "$ENVF"' EXIT
PASS=0; FAIL=0
t() { if [ "$2" = "$3" ]; then PASS=$((PASS+1)); else FAIL=$((FAIL+1)); echo "❌ $1: 기대 [$3] 실제 [$2]"; fi; }

cat > "$TMP" <<'PYEOF'
import sys, os, importlib.util, datetime as dt, json
spec = importlib.util.spec_from_file_location("cii", os.path.join(sys.argv[1], "collect-ig-insights.py"))
cii = importlib.util.module_from_spec(spec); spec.loader.exec_module(cii)
KST = dt.timezone(dt.timedelta(hours=9))
now = dt.datetime(2026, 10, 16, 21, 0, tzinfo=KST)

# ① 편별 — 밀리초 → 초 · 없는 메트릭 None · 빈 data 전부 None
m = cii.parse_media_insights({"data": [{"name": "reach", "values": [{"value": 100}]},
                                        {"name": "ig_reels_avg_watch_time", "values": [{"value": 3640}]},
                                        {"name": "views", "total_value": {"value": 120}}]})
print("MEDIA", m["reach"], m["avg_watch_sec"], m["views"], m["saves"])
e = cii.parse_media_insights({"data": []})
print("EMPTY", all(v is None for v in e.values()), sorted(e.keys()) == sorted(cii.MEDIA_KEYS))

# ② 원장에 얹기 — 손 실측은 안 덮는다 · 빈 칸만 채운다 · 출처를 적는다
r1 = cii.apply_to_episode({"follows": 7, "follows_source": "hand", "avg_watch_sec": 5.0}, {"avg_watch_sec": 3.64}, {"follows": 12}, "2026-10-16T21:00+09:00")
print("HAND", r1["follows"], r1["follows_source"], r1["avg_watch_sec"])
r2 = cii.apply_to_episode({"follows": None, "profile_visits": None, "avg_watch_sec": None}, {"avg_watch_sec": 3.64, "reach": 100},
                          {"follows": 12, "profile_visits": 3, "skip_rate": 61.2}, "2026-10-16T21:00+09:00")
print("FILL", r2["follows"], r2["follows_source"], r2["profile_visits"], r2["profile_visits_source"], r2["avg_watch_sec"], r2["skip_rate"], r2["ig_api"]["reach"], r2["ig_api"]["measured_at"])
r3 = cii.apply_to_episode({"follows": None}, {}, {"follows": None}, "x")
print("NULLSTAYS", r3["follows"], r3.get("follows_source"))

# ③ 계정 일별 — values[] 는 end_time 의 KST 날짜 · total_value 는 부른 쪽이 준 날짜
d = cii.parse_daily({"data": [{"name": "follower_count", "values": [{"value": 3, "end_time": "2026-10-15T07:00:00+0000"},
                                                                       {"value": 5, "end_time": "2026-10-16T07:00:00+0000"}]}]})
print("DAILY", d)
d2 = cii.parse_daily({"data": [{"name": "profile_views", "total_value": {"value": 42}}]}, day="2026-10-16")
print("DAILY2", d2)
acc = {}
acc = cii.upsert_daily(acc, d); acc = cii.upsert_daily(acc, d2); acc = cii.upsert_daily(acc, d)
print("UPSERT", len(acc["ig_api_daily"]), acc["ig_api_daily"]["2026-10-16"])

# ④ 토큰 갱신 — 다른 줄은 글자 그대로 · 두 줄만 바뀐다 · 값은 안 찍는다
envf = sys.argv[2]
open(envf, "w", encoding="utf-8").write("BUFFER_API_KEY=x\nIG_ACCESS_TOKEN=old\n# 주석\n")
ok = cii.maybe_refresh_token(envf, now, fetch=lambda url: {"access_token": "NEW", "expires_in": 5184000})
lines = open(envf, encoding="utf-8").read().splitlines()
print("REFRESH", ok, lines[0], lines[1] == "IG_ACCESS_TOKEN=NEW", lines[2], [l.split("=")[0] for l in lines if l.startswith("IG_TOKEN_EXPIRES=")])
ok2 = cii.maybe_refresh_token(envf, now, fetch=lambda url: (_ for _ in ()).throw(RuntimeError("안 불러야 한다")))
print("NOREFRESH", ok2)

# ⑤ 미디어 → 슬러그: shortcode 가 원장(최상위 또는 attempts)에 있을 때만
led = {"s1": {"shortcode": "ABC"}, "s2": {"shortcode": "X", "attempts": [{"shortcode": "DEF"}]}}
print("SLUG", cii.media_slug({"permalink": "https://www.instagram.com/reel/ABC/"}, led),
      cii.media_slug({"permalink": "https://www.instagram.com/reel/DEF/"}, led),
      cii.media_slug({"permalink": "https://www.instagram.com/reel/ZZZ/"}, led))
PYEOF

OUT="$(python3 "$TMP" "$HERE" "$ENVF" 2>&1)" || { echo "❌ 실행 실패:"; echo "$OUT"; exit 1; }
g() { printf '%s\n' "$OUT" | grep "^$1 " | cut -d' ' -f2-; }
t "편별 파싱 — ms→초 · 없는 칸 None" "$(g MEDIA)" "100 3.64 120 None"
t "빈 data 는 전부 None (0 아님) · 칸은 전부 있다" "$(g EMPTY)" "True True"
t "손 실측 follows 는 API 가 안 덮는다 · avg 도 있으면 그대로" "$(g HAND)" "7 hand 5.0"
t "빈 칸만 채우고 출처를 적는다" "$(g FILL)" "12 ig-api 3 ig-api 3.64 61.2 100 2026-10-16T21:00+09:00"
t "API 도 None 이면 None 그대로 · 출처 없음" "$(g NULLSTAYS)" "None None"
t "일별 파싱 — end_time 의 KST 날짜" "$(g DAILY)" "[{'date': '2026-10-15', 'follower_count': 3}, {'date': '2026-10-16', 'follower_count': 5}]"
t "total_value 는 부른 쪽 날짜" "$(g DAILY2)" "[{'date': '2026-10-16', 'profile_views': 42}]"
t "날짜 키로 병합 · 멱등" "$(g UPSERT)" "2 {'follower_count': 5, 'profile_views': 42}"
t "토큰 갱신 — 두 줄만 바뀌고 나머지 글자 그대로" "$(g REFRESH)" "True BUFFER_API_KEY=x True # 주석 ['IG_TOKEN_EXPIRES']"
t "만료가 멀면 안 부른다" "$(g NOREFRESH)" "False"
t "shortcode → 슬러그 (최상위·attempts·모름)" "$(g SLUG)" "s1 s2 None"

# ⑥ 토큰이 없으면 조용히 종료 0 (아침 작업이 매일 부른다)
printf 'BUFFER_API_KEY=x\n' > "$ENVF"
OUT2="$(LT_ENV_FILE="$ENVF" python3 "$HERE/collect-ig-insights.py" --dry-run 2>&1)"; RC=$?
t "토큰 없음 → 종료 0" "$RC" "0"
t "토큰 없음 → 한 줄로 말한다" "$(printf '%s' "$OUT2" | grep -c '토큰 없음')" "1"
echo "PASS $PASS FAIL $FAIL"
[ "$FAIL" -eq 0 ]
