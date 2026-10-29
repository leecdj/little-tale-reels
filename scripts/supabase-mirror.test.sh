#!/usr/bin/env bash
# supabase-mirror.py 짝 시험 — 가짜 전송으로 네트워크 0 (ADR-0746 D2 · P4 Task 2). 키는 절대 안 읽는다(LT_ENV_FILE=/nonexistent).
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
TMP="$(mktemp "${TMPDIR:-/tmp}/lt-sm-test-$$-XXXXXX.py")"
R="$(mktemp -d "${TMPDIR:-/tmp}/lt-sm-root-$$-XXXXXX")"
trap 'rm -rf "$TMP" "$R"' EXIT
PASS=0; FAIL=0
t() { if [ "$2" = "$3" ]; then PASS=$((PASS+1)); else FAIL=$((FAIL+1)); echo "❌ $1: 기대 [$3] 실제 [$2]"; fi; }

cat > "$TMP" <<'PYEOF'
import sys, os, json, importlib.util, subprocess
spec = importlib.util.spec_from_file_location("sm", os.path.join(sys.argv[1], "supabase-mirror.py")); sm = importlib.util.module_from_spec(spec); spec.loader.exec_module(sm)
R = sys.argv[2]
calls = []
def fake(method, path, body, headers): calls.append((method, path, body, headers)); return (201, "")
c = sm.Supa("https://x.supabase.co", "k", transport=fake)
eps = [{"slug": f"2026-10-{i%28+1:02d}-e{i}", "state": "sent", "status": "발행", "metrics": {"views": i}} for i in range(86)]
doc = {"generated_at": "2026-10-28T13:40:00+09:00", "account": {"snapshots": [{"followers": 47}]}, "judgments": [{"slug": eps[0]["slug"], "verdict": "모름", "gate": "follow"}], "episodes": eps}
rows = sm.rows_from_episodes(doc, now="2026-10-28T13:40+09:00")
e0 = rows["mkt_episodes"][0]
print("ROWS", len(rows["mkt_episodes"]), len(rows["mkt_judgments"]), len(rows["mkt_account"]), e0["slug"] == eps[0]["slug"], e0["doc"]["status"], e0["state"], rows["mkt_judgments"][0]["verdict"], rows["mkt_account"][0]["id"], e0["updated_at"])
r = c.upsert("mkt_episodes", rows["mkt_episodes"]); print("UPSERT", r["sent"], r["requests"], "resolution=merge-duplicates" in calls[0][3].get("Prefer", ""), "on_conflict=slug" in calls[0][1], calls[0][0], len(json.loads(calls[0][2])))
calls.clear(); big = [{"slug": f"s{i}", "doc": {}} for i in range(450)]; r = c.upsert("mkt_episodes", big); print("CHUNK", r["requests"], r["sent"])
calls.clear(); r = c.upsert("mkt_episodes", [{"slug": "ok", "doc": {"x": 1}}, {"slug": "bad", "doc": {"x": float("nan")}}]); print("NAN", r["sent"], r["skipped"], len(calls))
def fake404(m, p, b, h): return (404, '{"code":"PGRST205","message":"Could not find the table public.mkt_episodes"}')
c2 = sm.Supa("https://x.supabase.co", "k", transport=fake404); r = c2.upsert("mkt_episodes", [{"slug": "a", "doc": {}}]); print("MISSING", r["missing_table"], r["sent"], sm.missing_table(404, "x"), sm.missing_table(400, "PGRST205"), sm.missing_table(500, "boom"))
pr = sm.rows_from_proposal({"slug": "2026-11-03-x", "status": "pending", "title": "t", "cuts": []}, now="n"); print("PROPOSAL", pr[0]["slug"], pr[0]["status"], pr[0]["doc"]["title"], pr[0]["updated_at"])
print("STRIP", sm.rows_from_strip({"alerts": [{"level": "red"}], "generated_at": "t"}, now="n")[0]["id"], sm.rows_from_events("2026-10-28", [{"at": "t", "text": "x"}], now="n")[0]["day"])
# 선택 upsert 의 on_conflict 는 표마다 PK — account 는 id · events 는 day
calls.clear(); c.upsert("mkt_account", rows["mkt_account"], on_conflict="id"); c.upsert("mkt_events", sm.rows_from_events("2026-10-28", [], now="n"), on_conflict="day"); print("PK", "on_conflict=id" in calls[0][1], "on_conflict=day" in calls[1][1])
# 리뷰 I1 — 401/5xx 는 «표 없음»이 아니다: 보낸 것 0 + 오류 → 종료 1 · ✓ 를 찍지 않는다
def fake401(m, p, b, h): return (401, '{"message":"Invalid API key"}')
c3 = sm.Supa("https://x.supabase.co", "k", transport=fake401); r = c3.upsert("mkt_episodes", [{"slug": "a", "doc": {}}]); print("ERR401", r["sent"], len(r["errors"]), r["missing_table"])
# 리뷰 I4 — 연결 실패(URLError)는 traceback 이 아니라 (0, 이유) 로 돌아와 오류로 센다 (localhost 9번 포트 · 네트워크 밖으로 안 나간다)
st, tx = sm._urllib_transport("GET", "http://127.0.0.1:9/rest/v1/x", None, {}); print("URLERR", st, bool(tx))
# CLI — 키 없음 → 종료 0 + ⓘ · --dry-run 은 전송 0 · 표 없음(404)은 종료 0
ep = os.path.join(R, "episodes.json"); json.dump(doc, open(ep, "w"), ensure_ascii=False)
env = {k: v for k, v in os.environ.items() if k not in ("WWAI_SUPABASE_URL", "WWAI_SUPABASE_SERVICE_KEY")}; env["LT_ENV_FILE"] = "/nonexistent"
script = os.path.join(sys.argv[1], "supabase-mirror.py")
out = subprocess.run([sys.executable, script, "--from-episodes", ep], capture_output=True, text=True, env=env); print("CLI_NOKEY", out.returncode, "ⓘ" in out.stdout)
env2 = dict(env, WWAI_SUPABASE_URL="https://x.supabase.co", WWAI_SUPABASE_SERVICE_KEY="k")
out = subprocess.run([sys.executable, script, "--from-episodes", ep, "--dry-run"], capture_output=True, text=True, env=env2); print("CLI_DRY", out.returncode, "mkt_episodes 86" in out.stdout, "mkt_judgments 1" in out.stdout)
# CLI 401 → 종료 1 · 🔺 · ✓ 없음 (LT_SUPA_FAKE_STATUS 로 전송을 꾸민다 · 시험 전용)
out = subprocess.run([sys.executable, script, "--from-episodes", ep], capture_output=True, text=True, env=dict(env2, LT_SUPA_FAKE_STATUS="401")); print("CLI_401", out.returncode, "🔺" in out.stdout, "✓" not in out.stdout)
pp = os.path.join(R, "p.json"); json.dump({"slug": "2026-11-03-x", "status": "pending"}, open(pp, "w"))
out = subprocess.run([sys.executable, script, "--proposal", pp, "--dry-run"], capture_output=True, text=True, env=env2); print("CLI_PROPOSAL", out.returncode, "mkt_proposals 1" in out.stdout)
# P5 (ADR-0755 D1) — 첫마디 후보 행: hooks-pack.py 가 만든 행을 그대로, updated_at 만 지금으로 · mkt_hooks 는 id 로 병합
hk = [{"id": "11111111-1111-4111-8111-111111111111", "week": "2026-11-02", "line": "아빠 죽어!", "status": "pending", "by": "cockpit-propose", "doc": {"topic": "t"}, "at": "a", "updated_at": "old"}]
hr = sm.rows_from_hooks(hk, now="n"); calls.clear(); c.upsert("mkt_hooks", hr); print("HOOKS", len(hr), hr[0]["updated_at"], hr[0]["line"], hr[0]["at"], "on_conflict=id" in calls[0][1], sm.PK.get("mkt_requests"))
hp = os.path.join(R, "h.json"); json.dump(hk, open(hp, "w"))
out = subprocess.run([sys.executable, script, "--hooks", hp, "--dry-run"], capture_output=True, text=True, env=env2); print("CLI_HOOKS", out.returncode, "mkt_hooks 1" in out.stdout)
PYEOF

OUT="$(python3 "$TMP" "$HERE" "$R" 2>&1)" || { echo "❌ 실행 실패:"; echo "$OUT" | tail -5; exit 1; }
g() { printf '%s\n' "$OUT" | grep "^$1 " | cut -d' ' -f2-; }
t "행 만들기 — 86편 · 판정 1 · 계정 1 · doc 그대로 · state 열 · updated_at" "$(g ROWS)" "86 1 1 True 발행 sent 모름 snapshots 2026-10-28T13:40+09:00"
t "upsert — 한 요청 · merge-duplicates · on_conflict=slug · POST · 배열 86" "$(g UPSERT)" "86 1 True True POST 86"
t "450행 → 200씩 3요청" "$(g CHUNK)" "3 450"
t "NaN 행은 건너뛰고 센다 (allow_nan=False)" "$(g NAN)" "1 1 1"
t "404/PGRST205 = 표 없음 → missing_table · 보낸 것 0 · 500 은 표 없음이 아니다" "$(g MISSING)" "True 0 True True False"
t "띠·사건 행" "$(g STRIP)" "today 2026-10-28"
t "제안 행 — 제안자 이중 쓰기용 (slug · status · doc)" "$(g PROPOSAL)" "2026-11-03-x pending t n"
t "표마다 PK 로 on_conflict" "$(g PK)" "True True"
t "CLI 키 없음 → 종료 0 + ⓘ" "$(g CLI_NOKEY)" "0 True"
t "CLI --dry-run → 전송 없이 표별 행 수" "$(g CLI_DRY)" "0 True True"
t "CLI --proposal → mkt_proposals 1" "$(g CLI_PROPOSAL)" "0 True"
t "리뷰 I1 — 401 은 표 없음이 아니다 · 보낸 것 0 · 오류 1" "$(g ERR401)" "0 1 False"
t "리뷰 I4 — 연결 실패는 (0, 이유)" "$(g URLERR)" "0 True"
t "리뷰 I1 — CLI 401 → 종료 1 · 🔺 · ✓ 없음" "$(g CLI_401)" "1 True True"
t "P5 — rows_from_hooks 는 updated_at 만 지금으로 · mkt_hooks·mkt_requests 의 PK 는 id" "$(g HOOKS)" "1 n 아빠 죽어! a True id"
t "P5 — CLI --hooks → mkt_hooks 1" "$(g CLI_HOOKS)" "0 True"
echo "PASS $PASS FAIL $FAIL"
[ "$FAIL" -eq 0 ]
