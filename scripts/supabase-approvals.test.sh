#!/usr/bin/env bash
# supabase-approvals.py 짝 시험 — 가짜 전송 · 네트워크 0 · 키 안 읽음 (ADR-0746 D3 · P4 Task 3)
# 🔴 왜: 두 러너가 같은 승인을 집으면 크레딧이 두 번 나간다 — 선점은 «status=eq.pending 조건의 PATCH 하나»여야 하고 0행이면 남의 것이다.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
TMP="$(mktemp "${TMPDIR:-/tmp}/lt-sa-test-$$-XXXXXX.py")"
trap 'rm -f "$TMP"' EXIT
PASS=0; FAIL=0
t() { if [ "$2" = "$3" ]; then PASS=$((PASS+1)); else FAIL=$((FAIL+1)); echo "❌ $1: 기대 [$3] 실제 [$2]"; fi; }
cat > "$TMP" <<'PYEOF'
import sys, os, json, importlib.util, subprocess
spec = importlib.util.spec_from_file_location("sa", os.path.join(sys.argv[1], "supabase-approvals.py")); sa = importlib.util.module_from_spec(spec); spec.loader.exec_module(sa)
calls = []
def fake(method, url, body, headers):
    calls.append((method, url, body, headers))
    if method == "GET": return (200, json.dumps([{"id": "u1", "slug": "s", "kind": "script", "status": "pending", "at": "t"}]))
    if method == "PATCH" and "id=eq.u1" in url: return (200, json.dumps([{"id": "u1", "status": "running"}]))
    if method == "PATCH": return (200, "[]")
    return (500, "boom")
c = sa.Approvals("https://x.supabase.co", "k", transport=fake)
p = c.pending(); print("PENDING", len(p), p[0]["kind"], "status=eq.pending" in calls[-1][1], "order=at.asc" in calls[-1][1], "mkt_approvals" in calls[-1][1])
r = c.claim("u1", now="2026-10-28T14:00+09:00"); u = calls[-1][1]; h = calls[-1][3]; b = json.loads(calls[-1][2])
print("CLAIM", r["status"], "id=eq.u1" in u, "status=eq.pending" in u, "return=representation" in h.get("Prefer", ""), b["status"], b["started_at"])
print("CLAIM_LOST", c.claim("u2", now="n"))
ok = c.finish("u1", "done", note="그림 4장", now="n2"); b = json.loads(calls[-1][2]); print("FINISH", ok, b["status"], b["note"], b["finished_at"], "id=eq.u1" in calls[-1][1])
cp = c.pending(table="mkt_captures"); print("CAPTURES", "mkt_captures" in calls[-1][1])
out3 = subprocess.run([sys.executable, os.path.join(sys.argv[1], "supabase-approvals.py"), "pending", "--table", "mkt_proposals"], capture_output=True, text=True,
                      env=dict(os.environ, LT_ENV_FILE="/nonexistent", WWAI_SUPABASE_URL="https://x.supabase.co", WWAI_SUPABASE_SERVICE_KEY="k", LT_SUPA_FAKE_STATUS="200"))
print("CLI_TABLE", out3.returncode, out3.stdout.strip() == "[]")
def fake404(m, u, b, h): return (404, '{"code":"PGRST205"}')
c2 = sa.Approvals("https://x.supabase.co", "k", transport=fake404); print("MISSING", c2.pending(), c2.claim("u1", now="n"), c2.finish("u1", "done", now="n"))
# 리뷰 I2 — 401/5xx 는 «없음»도 «남이 집음»도 아니다: pending → None · claim → "error" · finish → False (CLI 는 종료 1 + stderr)
def fake401(m, u, b, h): return (401, '{"message":"Invalid API key"}')
c3 = sa.Approvals("https://x.supabase.co", "k", transport=fake401); print("ERR401", c3.pending(), c3.claim("u1", now="n"), c3.finish("u1", "done", now="n"))
# 리뷰 I3 — 끊긴 running 쓸기: PATCH ?status=eq.running&started_at=lt.<ts> → failed + note · 반환 행 수
calls.clear()
def fakesweep(m, u, b, h): calls.append((m, u, b, h)); return (200, json.dumps([{"id": "u9"}, {"id": "u8"}]))
c4 = sa.Approvals("https://x.supabase.co", "k", transport=fakesweep); n = c4.sweep(minutes=45, now="2026-10-28T14:00+09:00"); u = calls[-1][1]; b = json.loads(calls[-1][2])
print("SWEEP", n, "status=eq.running" in u, "started_at=lt." in u, b["status"], "시간 초과" in (b.get("note") or ""), calls[-1][0])
# finish 는 --note 가 없으면 note 를 안 보낸다 (있는 메모를 null 로 덮지 않게)
calls.clear(); c4.finish("u1", "done", now="n"); print("FINISH_NONOTE", "note" in json.loads(calls[-1][2]))
env = {k: v for k, v in os.environ.items() if k not in ("WWAI_SUPABASE_URL", "WWAI_SUPABASE_SERVICE_KEY")}; env["LT_ENV_FILE"] = "/nonexistent"
out = subprocess.run([sys.executable, os.path.join(sys.argv[1], "supabase-approvals.py"), "pending"], capture_output=True, text=True, env=env)
print("CLI_NOKEY", out.returncode, out.stdout.strip())
PYEOF
OUT="$(python3 "$TMP" "$HERE" 2>&1)" || { echo "❌ 실행 실패:"; echo "$OUT" | tail -5; exit 1; }
g() { printf '%s\n' "$OUT" | grep "^$1 " | cut -d' ' -f2-; }
t "pending — GET mkt_approvals?status=eq.pending&order=at.asc" "$(g PENDING)" "1 script True True True"
t "claim — PATCH id=eq.<id>&status=eq.pending · return=representation · running + started_at" "$(g CLAIM)" "running True True True running 2026-10-28T14:00+09:00"
t "claim 0행 → None (남이 집었다)" "$(g CLAIM_LOST)" "None"
t "finish — status·note·finished_at · id 조건" "$(g FINISH)" "True done 그림 4장 n2 True"
t "captures 표도 같은 함수로" "$(g CAPTURES)" "True"
t "CLI --table mkt_proposals (3단계 · 제안자가 pending 을 센다 · 가짜 200 은 빈 본문이라 [])" "$(g CLI_TABLE)" "0 True"
t "표 없음(404) → 빈 목록 · None · False (조용히)" "$(g MISSING)" "[] None False"
t "CLI 키 없음 → 종료 0 · 빈 배열" "$(g CLI_NOKEY)" "0 []"
t "리뷰 I2 — 401 은 None · error · False" "$(g ERR401)" "None error False"
t "리뷰 I3 — sweep: running 이고 started_at 이 45분 전보다 이르면 failed(시간 초과) · 2행" "$(g SWEEP)" "2 True True failed True PATCH"
t "finish 는 note 없으면 note 를 안 보낸다" "$(g FINISH_NONOTE)" "False"
echo "PASS $PASS FAIL $FAIL"
[ "$FAIL" -eq 0 ]
