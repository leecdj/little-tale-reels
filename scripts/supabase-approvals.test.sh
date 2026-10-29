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
print("CLAIM", r["status"], "id=eq.u1" in u, "status=eq.pending" in u, "return=representation" in h.get("Prefer", ""), b["status"], b["started_at"], b.get("updated_at"))
print("CLAIM_LOST", c.claim("u2", now="n"))
ok = c.finish("u1", "done", note="그림 4장", now="n2"); b = json.loads(calls[-1][2]); print("FINISH", ok, b["status"], b["note"], b["finished_at"], "id=eq.u1" in calls[-1][1], b.get("updated_at"))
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
print("SWEEP", n, "status=eq.running" in u, "started_at=lt." in u, b["status"], "시간 초과" in (b.get("note") or ""), calls[-1][0], "updated_at" in b)
# finish 는 --note 가 없으면 note 를 안 보낸다 (있는 메모를 null 로 덮지 않게)
calls.clear(); c4.finish("u1", "done", now="n"); print("FINISH_NONOTE", "note" in json.loads(calls[-1][2]))
env = {k: v for k, v in os.environ.items() if k not in ("WWAI_SUPABASE_URL", "WWAI_SUPABASE_SERVICE_KEY")}; env["LT_ENV_FILE"] = "/nonexistent"
out = subprocess.run([sys.executable, os.path.join(sys.argv[1], "supabase-approvals.py"), "pending"], capture_output=True, text=True, env=env)
print("CLI_NOKEY", out.returncode, out.stdout.strip())
# ── P5 (ADR-0755 · 2026-10-29) — 표·조건 일반화: hooks 의 picked 선점은 «slug 를 채우는 PATCH» 하나 · requests 의 답은 reply 열
calls.clear()
def fakep5(m, u, b, h):
    calls.append((m, u, b, h))
    if m == "GET": return (200, "[]")
    if m == "PATCH" and "id=eq.h1" in u: return (200, json.dumps([{"id": "h1", "status": "running", "slug": "x"}]))
    if m == "PATCH": return (200, "[]")
    return (500, "boom")
c5 = sa.Approvals("https://x.supabase.co", "k", transport=fakep5)
c5.pending(table="mkt_hooks", status="picked", where=["slug=is.null"]); print("PATH_PICKED", calls[-1][1].split("/rest/v1/", 1)[1])
r5 = c5.claim("h1", table="mkt_hooks", from_status="picked", where=["slug=is.null"], set_={"slug": "x"}, now="n"); b5 = json.loads(calls[-1][2])
print("CLAIM_PICKED", calls[-1][0], calls[-1][1].split("/rest/v1/", 1)[1], f"slug={b5.get('slug')}", f"status={b5.get('status')}", "started_at" in b5, r5["slug"])
# mkt_hooks 엔 시각 열이 없다(2026-10-29 PostgREST 스키마 실측) — finish 는 finished_at 을 안 보내고 --doc-note 는 있는 doc 을 읽어 note 만 얹는다
def fakehook(m, u, b, h):
    calls.append((m, u, b, h))
    if m == "GET": return (200, json.dumps([{"doc": {"topic": "센 말", "axis": "a"}}]))
    return (204, "")
c6 = sa.Approvals("https://x.supabase.co", "k", transport=fakehook); calls.clear()
ok6 = c6.finish("h1", "failed", table="mkt_hooks", doc_note="S47 길이", now="n"); b8 = json.loads(calls[-1][2])
print("FINISH_HOOK", ok6, calls[0][0], "select=doc" in calls[0][1], calls[-1][0], "finished_at" in b8, b8["status"], b8["doc"]["note"], b8["doc"]["topic"], len(calls))
c6.finish("h1", "done", table="mkt_hooks", now="n"); b9 = json.loads(calls[-1][2]); print("FINISH_HOOK_DONE", sorted(b9), len(calls))
# 리뷰 I4 — doc 를 읽는 GET 이 실패하면(503·연결) doc 를 보내지 않는다 — 통째로 지우는 것보다 메모를 포기한다
def fake503(m, u, b, h):
    calls.append((m, u, b, h))
    if m == "GET": return (503, "<html>unavailable</html>")
    return (204, "")
c7 = sa.Approvals("https://x.supabase.co", "k", transport=fake503); calls.clear()
ok7 = c7.finish("h1", "failed", table="mkt_hooks", doc_note="S47", now="n"); b10 = json.loads(calls[-1][2]); print("DOCNOTE_503", ok7, "doc" in b10, b10["status"])
# 리뷰 I2 — mkt_proposals 엔 at 열이 없다(slug·status·doc·updated_at) → order 는 updated_at · 리뷰 I3 — --status any 는 상태 필터를 뺀다
calls.clear(); c5.pending(table="mkt_proposals"); print("ORDER_PROPOSALS", calls[-1][1].split("/rest/v1/", 1)[1])
calls.clear(); c5.pending(table="mkt_hooks", status="any", where=["week=eq.2026-11-02"]); print("STATUS_ANY", calls[-1][1].split("/rest/v1/", 1)[1])
print("CLAIM_RACE", c5.claim("h2", table="mkt_hooks", from_status="picked", where=["slug=is.null"], set_={"slug": "y"}, now="n"), c3.claim("h1", table="mkt_hooks", from_status="picked", now="n"))
c5.finish("h1", "done", table="mkt_requests", reply="컷 2 고침", now="n"); b6 = json.loads(calls[-1][2]); print("FINISH_REPLY", f"reply={b6.get('reply')}", f"note_absent={'note' not in b6}", "id=eq.h1" in calls[-1][1])
envp5 = dict(os.environ, LT_ENV_FILE="/nonexistent", WWAI_SUPABASE_URL="https://x.supabase.co", WWAI_SUPABASE_SERVICE_KEY="k", LT_SUPA_FAKE_STATUS="200")
S = os.path.join(sys.argv[1], "supabase-approvals.py")
o1 = subprocess.run([sys.executable, S, "pending", "--table", "mkt_hooks", "--status", "picked", "--where", "slug=is.null"], capture_output=True, text=True, env=envp5)
o2 = subprocess.run([sys.executable, S, "claim", "h1", "--table", "mkt_hooks", "--from", "picked", "--where", "slug=is.null", "--set", "slug=x"], capture_output=True, text=True, env=envp5)
o3 = subprocess.run([sys.executable, S, "finish", "h1", "--table", "mkt_requests", "--status", "done", "--reply", "컷 2 고침"], capture_output=True, text=True, env=envp5)
o4 = subprocess.run([sys.executable, S, "finish", "h1", "--table", "mkt_requests", "--status", "picked"], capture_output=True, text=True, env=envp5)
print("CLI_P5", o1.returncode, o1.stdout.strip(), o2.returncode, o3.returncode, o4.returncode)
# P5 — 끊긴 running 쓸기를 mkt_requests 에도: 그 표엔 note 열이 없어 reply 에 적는다(안 그러면 400 으로 쓸기 전체가 죽는다)
calls.clear(); c4.sweep(table="mkt_requests", minutes=45, now="2026-10-28T14:00+09:00", field="reply"); b7 = json.loads(calls[-1][2])
print("SWEEP_FIELD", "mkt_requests" in calls[-1][1], "reply" in b7, "note" in b7, b7["status"])
o5 = subprocess.run([sys.executable, S, "sweep", "--table", "mkt_requests", "--field", "reply"], capture_output=True, text=True, env=envp5)
print("CLI_SWEEP_FIELD", o5.returncode)
o6 = subprocess.run([sys.executable, S, "pending", "--table", "mkt_hooks", "--status", "any", "--where", "week=eq.2026-11-02"], capture_output=True, text=True, env=envp5); print("CLI_ANY", o6.returncode, o6.stdout.strip())
PYEOF
OUT="$(python3 "$TMP" "$HERE" 2>&1)" || { echo "❌ 실행 실패:"; echo "$OUT" | tail -5; exit 1; }
g() { printf '%s\n' "$OUT" | grep "^$1 " | cut -d' ' -f2-; }
t "pending — GET mkt_approvals?status=eq.pending&order=at.asc" "$(g PENDING)" "1 script True True True"
t "claim — PATCH id=eq.<id>&status=eq.pending · return=representation · running + started_at + updated_at(화면의 «1시간 멈춤» 표시가 이걸 본다)" "$(g CLAIM)" "running True True True running 2026-10-28T14:00+09:00 2026-10-28T14:00+09:00"
t "claim 0행 → None (남이 집었다)" "$(g CLAIM_LOST)" "None"
t "finish — status·note·finished_at·updated_at · id 조건" "$(g FINISH)" "True done 그림 4장 n2 True n2"
t "captures 표도 같은 함수로" "$(g CAPTURES)" "True"
t "CLI --table mkt_proposals (3단계 · 제안자가 pending 을 센다 · 가짜 200 은 빈 본문이라 [])" "$(g CLI_TABLE)" "0 True"
t "표 없음(404) → 빈 목록 · None · False (조용히)" "$(g MISSING)" "[] None False"
t "CLI 키 없음 → 종료 0 · 빈 배열" "$(g CLI_NOKEY)" "0 []"
t "리뷰 I2 — 401 은 None · error · False" "$(g ERR401)" "None error False"
t "리뷰 I3 — sweep: running 이고 started_at 이 45분 전보다 이르면 failed(시간 초과) · 2행 · updated_at 도" "$(g SWEEP)" "2 True True failed True PATCH True"
t "finish 는 note 없으면 note 를 안 보낸다" "$(g FINISH_NONOTE)" "False"
t "P5 — pending --status picked --where slug=is.null 이 그 조건을 경로에 그대로 싣는다" "$(g PATH_PICKED)" "mkt_hooks?status=eq.picked&slug=is.null&order=at.asc&limit=10"
t "P5 — claim --from picked --where slug=is.null --set slug=x 가 한 PATCH · 본문에 slug·status running · mkt_hooks 엔 started_at 없음(열이 없다)" "$(g CLAIM_PICKED)" "PATCH mkt_hooks?id=eq.h1&status=eq.picked&slug=is.null slug=x status=running False x"
t "P5 — finish mkt_hooks: finished_at 안 보냄 · --doc-note 는 GET select=doc 뒤 note 만 얹음(topic 보존) · done 은 status·updated_at 만" "$(g FINISH_HOOK) $(g FINISH_HOOK_DONE)" "True GET True PATCH False failed S47 길이 센 말 2 ['status', 'updated_at'] 3"
t "P5 — claim 반환 0행은 None(남이 집었다) · 401 은 error" "$(g CLAIM_RACE)" "None error"
t "P5 — finish --reply 는 reply 열에 · --note 없으면 note 를 안 보낸다" "$(g FINISH_REPLY)" "reply=컷 2 고침 note_absent=True True"
t "P5 — sweep --field reply 는 시간 초과 메모를 reply 열에 (note 는 안 보낸다) · CLI 도 받는다" "$(g SWEEP_FIELD) $(g CLI_SWEEP_FIELD)" "True True False failed 0"
t "리뷰 I4 — --doc-note 의 GET 이 503 이면 doc 를 안 보내고 status 만(True · doc 없음)" "$(g DOCNOTE_503)" "True False failed"
t "리뷰 I2 — mkt_proposals 는 at 열이 없어 order=updated_at.asc" "$(g ORDER_PROPOSALS)" "mkt_proposals?status=eq.pending&order=updated_at.asc&limit=10"
t "리뷰 I3 — --status any 는 상태 필터를 빼고 where 만 · CLI 도 받는다" "$(g STATUS_ANY) $(g CLI_ANY)" "mkt_hooks?week=eq.2026-11-02&order=at.asc&limit=10 0 []"
t "P5 — CLI 가 --status·--from·--where·--set·--reply 를 받는다 (가짜 200 · 빈 본문 → pending [] · claim 3 · finish 0 · finish 의 status 는 done|failed 만 → 2)" "$(g CLI_P5)" "0 [] 3 0 2"
echo "PASS $PASS FAIL $FAIL"
[ "$FAIL" -eq 0 ]
