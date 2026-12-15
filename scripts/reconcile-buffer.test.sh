#!/usr/bin/env bash
# reconcile-buffer.py 짝 시험 — 네트워크 없이 reconcile()·posted_rows()·write_posted()·load_queued() 만 본다.
#
# 🔴 왜 생겼나 (2026-10-16): EP.34 「아빠죽어」가 우리 로그엔 10-17 19:00 예약으로 적힌 채
#    Buffer 에선 10-16 14:14·14:45 에 두 번 `sent`(sharedNow) 였다. 로그는 증인이 아니다 —
#    Buffer 글 상태로 다시 세는 자가 필요했고, 그 판정이 틀리면 알림이 거짓이 된다.
# 🔴 파이썬을 `$(python3 - <<EOF)` 로 부르지 않는다 — bash 3.2 가 못 읽는다. 임시 파일로 낸다.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
TMP="$(mktemp "${TMPDIR:-/tmp}/lt-rb-test-$$-XXXXXX.py")"
POSTED="$(mktemp "${TMPDIR:-/tmp}/lt-rb-posted-$$-XXXXXX")"
trap 'rm -f "$TMP" "$POSTED"' EXIT
PASS=0; FAIL=0
t() { if [ "$2" = "$3" ]; then PASS=$((PASS+1)); else FAIL=$((FAIL+1)); echo "❌ $1: 기대 [$3] 실제 [$2]"; fi; }

cat > "$TMP" <<'PYEOF'
import sys, os, importlib.util, datetime as dt, tempfile
spec = importlib.util.spec_from_file_location("rec", os.path.join(sys.argv[1], "reconcile-buffer.py"))
rec = importlib.util.module_from_spec(spec); spec.loader.exec_module(rec)
KST = dt.timezone(dt.timedelta(hours=9))
now = dt.datetime(2026, 10, 16, 10, 0, tzinfo=KST)

def row(slug, pid, due):
    return {"logged_at": "2026-10-16", "slug": slug, "kind": "reel", "post_id": pid, "due_at": due}

def post(pid, status, due=None, sent=None, shared_now=False, text="x"):
    return {"id": pid, "status": status, "dueAt": due, "sentAt": sent,
            "createdAt": "2026-10-16T00:00:00.000Z", "updatedAt": "2026-10-16T00:00:00.000Z",
            "sharedNow": shared_now, "externalLink": "https://www.instagram.com/reel/SC%s/" % pid,
            "text": text, "assets": []}

SLUG = {"A": "2026-10-30-아빠죽어", "B": "2026-10-30-아빠죽어", "C": "2026-10-31-엄마싫어",
        "D": "2026-09-26-불끄고", "E": "2026-10-20-x", "F": "2026-10-16-f"}
slug_of = lambda n: SLUG.get(n["id"])

# EP.34 실측 꼴: 로그는 둘 다 10-17 19:00 예약, Buffer 는 둘 다 오늘 sent(sharedNow)
q = [row("2026-10-30-아빠죽어", "A", "2026-10-17T10:00:00.000Z"),
     row("2026-10-30-아빠죽어", "B", "2026-10-17T10:00:00.000Z"),
     row("2026-10-31-엄마싫어", "C", "2026-10-18T10:00:00.000Z")]
posts = [post("A", "sent", due="2026-10-16T05:14:20.699Z", sent="2026-10-16T05:15:18.903Z", shared_now=True),
         post("B", "sent", due="2026-10-16T05:44:46.021Z", sent="2026-10-16T05:45:42.998Z", shared_now=True),
         post("C", "scheduled", due="2026-10-18T10:00:00.000Z"),
         post("D", "draft", due="2026-09-29T11:00:00.000Z")]           # Aside(사용자가 쓰는 다른 AI 개발 환경 · 사람이 아님) 초안 — 센 안 된다
f = rec.reconcile(q, posts, now, slug_of)
print("DUP", sum(1 for x in f if x["kind"] == "duplicate"))
print("UNEXP", sorted(x["post_id"] for x in f if x["kind"] == "unexpected_sent"))
print("DRAFT_IGNORED", any(x["post_id"] == "D" for x in f))
print("LEVELS", sorted({x["level"] for x in f}))
print("NO_DUE", [x["kind"] for x in rec.reconcile([], [post("E", "scheduled", due=None)], now, slug_of)])
print("PREFLIGHT", "today_slot" in [x["kind"] for x in rec.reconcile(q, posts, now, slug_of, mode="preflight")])
today = post("F", "scheduled", due="2026-10-16T10:00:00.000Z")       # 오늘 19:00 KST
print("PREFLIGHT_OK", "today_slot" in [x["kind"] for x in rec.reconcile([], [today], now, slug_of, mode="preflight")])
now2 = dt.datetime(2026, 10, 16, 19, 30, tzinfo=KST)
print("POSTFLIGHT", "not_sent" in [x["kind"] for x in rec.reconcile([], [today], now2, slug_of, mode="postflight")])
print("MISMATCH", [x["kind"] for x in rec.reconcile([row("2026-10-31-엄마싫어", "C", "2026-10-19T10:00:00.000Z")],
                                                      [post("C", "scheduled", due="2026-10-18T10:00:00.000Z")], now, slug_of)])
print("MISSING", [x["kind"] for x in rec.reconcile([row("2026-10-31-엄마싫어", "Z", "2026-10-18T10:00:00.000Z")], [], now, slug_of)])
# 🔴 옛 재업로드는 사고가 아니다 — 같은 편 sent 둘이 20일 떨어져 있으면 duplicate 가 아니다 (원장 attempts[] 의 몫)
SLUG.update({"G": "2026-09-05-소리친밤", "H": "2026-09-05-소리친밤", "I": "2026-10-19-i", "J": "2026-10-19-i", "K": "2026-09-20-k"})
old2 = [post("G", "sent", due="2026-09-10T10:00:00.000Z", sent="2026-09-10T10:00:30.000Z"),
        post("H", "sent", due="2026-09-30T10:00:00.000Z", sent="2026-09-30T10:00:30.000Z")]
print("DUP_OLD", sum(1 for x in rec.reconcile([], old2, now, slug_of) if x["kind"] == "duplicate"))
# 🔴 15일 전에 31분 간격으로 둘 다 나간 것도 «지금» 할 일이 아니다 — 원장 attempts[] 에 있다
SLUG.update({"L": "2026-10-01-l", "M": "2026-10-01-l"})
old3 = [post("L", "sent", due="2026-10-01T05:00:00.000Z", sent="2026-10-01T05:00:30.000Z"),
        post("M", "sent", due="2026-10-01T05:31:00.000Z", sent="2026-10-01T05:31:30.000Z")]
print("DUP_OLD_CLOSE", sum(1 for x in rec.reconcile([], old3, now, slug_of) if x["kind"] == "duplicate"))
sched2 = [post("I", "scheduled", due="2026-10-19T10:00:00.000Z"), post("J", "scheduled", due="2026-10-20T10:00:00.000Z")]
print("DUP_SCHED", sum(1 for x in rec.reconcile([], sched2, now, slug_of) if x["kind"] == "duplicate"))
# 7일 넘게 지난 «이르게 나감»은 이 자리의 일이 아니다 (ADR-0553 이 그때 말했다)
oldk = [post("K", "sent", due="2026-09-20T05:00:00.000Z", sent="2026-09-20T05:01:00.000Z")]
print("UNEXP_OLD", any(x["kind"] == "unexpected_sent" for x in rec.reconcile([row("2026-09-20-k", "K", "2026-09-25T10:00:00.000Z")], oldk, now, slug_of)))
rows = rec.posted_rows(posts, slug_of)
n1 = rec.write_posted(sys.argv[2], rows); n2 = rec.write_posted(sys.argv[2], rows)
print("POSTED", n1, n2)
print("POSTED_LINE", open(sys.argv[2], encoding="utf-8").readline().rstrip("\n").split("\t"))
# 🔴 리뷰 I3 — posted.log 의 종류 열은 로그 행(cardnews/reel)을 따른다 · 로그에 없으면 링크(/p/ · /reel/)로 가른다
qk = [row("2026-10-20-카드", "K1", "2026-10-20T12:00:00.000Z")]; qk[0]["kind"] = "cardnews"; SLUG["K1"] = "2026-10-20-카드"
pk = post("K1", "sent", due="2026-10-20T12:00:00.000Z", sent="2026-10-20T12:00:30.000Z"); pk["externalLink"] = "https://www.instagram.com/p/SCK1/"
print("KIND", [r[2] for r in rec.posted_rows([pk, posts[0]], slug_of, qk)])
# 🔴 리뷰 I2 — Buffer 조회 실패는 종료 2 + 「못 읽었어요」 한 통. 「점검을 못 했다」가 「이상 없다」와 같은 침묵이 되면 안 된다
import io, contextlib
sent_msgs = []
rec.cig.load_env = lambda: None
rec.fetch_posts = lambda ch, st: (_ for _ in ()).throw(SystemExit(1))
rec.subprocess.run = lambda argv, **kw: (sent_msgs.append(argv[-1]) or type("R", (), {"returncode": 0})())
sys.argv = ["reconcile-buffer.py", "--notify"]
code = None
try:
    with contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
        rec.main()
except SystemExit as e:
    code = e.code
print("FETCHFAIL", code, any("못 읽었어요" in m for m in sent_msgs))
qf = tempfile.NamedTemporaryFile("w", delete=False, suffix=".log", encoding="utf-8")
qf.write("2026-08-20\t2026-08-16-미워\treel\tP0\n2026-10-16\t2026-10-31-엄마싫어\treel\tC\t2026-10-18T10:00:00.000Z\n"); qf.close()
lq = rec.load_queued(qf.name); os.unlink(qf.name)
print("LOADQ", len(lq), lq[0]["due_at"], lq[1]["due_at"])
PYEOF

OUT="$(python3 "$TMP" "$HERE" "$POSTED" 2>&1)" || { echo "❌ 실행 실패:"; echo "$OUT"; exit 1; }
g() { printf '%s\n' "$OUT" | grep "^$1 " | cut -d' ' -f2-; }
t "같은 편 글 둘(scheduled/sent) → duplicate 1" "$(g DUP)" "1"
t "sharedNow sent 둘 → unexpected_sent" "$(g UNEXP)" "['A', 'B']"
t "draft 는 센 안 된다" "$(g DRAFT_IGNORED)" "False"
t "발견에 red 가 있다" "$(g LEVELS)" "['red']"
t "dueAt 없음 → unknown_slot (안 터진다)" "$(g NO_DUE)" "['unknown_slot']"
t "preflight: 오늘 19:00 scheduled 0편 → today_slot" "$(g PREFLIGHT)" "True"
t "preflight: 오늘 19:00 정확히 1편 → today_slot 없음" "$(g PREFLIGHT_OK)" "False"
t "postflight: 19:30 에 아직 scheduled → not_sent" "$(g POSTFLIGHT)" "True"
t "slot_mismatch" "$(g MISMATCH)" "['slot_mismatch']"
t "missing" "$(g MISSING)" "['missing']"
t "같은 편 sent 둘이 20일 떨어짐 → duplicate 아님" "$(g DUP_OLD)" "0"
t "15일 전 31분 간격 sent 둘 → 지금 할 일 아님" "$(g DUP_OLD_CLOSE)" "0"
t "같은 편 scheduled 둘 → duplicate" "$(g DUP_SCHED)" "1"
t "7일 넘은 «이르게 나감»은 안 센다" "$(g UNEXP_OLD)" "False"
t "posted.log 멱등 (2 then 0)" "$(g POSTED)" "2 0"
t "posted.log 4열 (게시일·슬러그·reel·shortcode)" "$(g POSTED_LINE)" "['2026-10-16', '2026-10-30-아빠죽어', 'reel', 'SCA']"
t "load_queued: 4열 옛 줄 due_at None" "$(g LOADQ)" "2 None 2026-10-18T10:00:00.000Z"
t "I3 — posted.log 종류 열은 로그 행 → 링크 순" "$(g KIND)" "['cardnews', 'reel']"
t "I2 — Buffer 조회 실패 = 종료 2 + 「못 읽었어요」 알림" "$(g FETCHFAIL)" "2 True"
# ── 글 목록 캐시 (2026-10-19 · Buffer 429 실측) — 실행당 한 번 · 한도면 24h 폴백 · 기본은 캐시 없음
CT="$(mktemp "${TMPDIR:-/tmp}/lt-rb-cache-$$-XXXXXX.py")"; CD="$(mktemp -d "${TMPDIR:-/tmp}/lt-rb-cachedir-$$-XXXXXX")"
trap 'rm -rf "$TMP" "$POSTED" "$CT" "$CD"' EXIT
cat > "$CT" <<'PYC'
import sys, os, importlib.util, datetime as dt
spec = importlib.util.spec_from_file_location("rb", os.path.join(sys.argv[1], "reconcile-buffer.py")); rb = importlib.util.module_from_spec(spec); spec.loader.exec_module(rb)
CD = sys.argv[2]; KST = dt.timezone(dt.timedelta(hours=9)); t0 = dt.datetime(2026, 10, 19, 15, 0, tzinfo=KST)
calls = []
def fake(ch, st): calls.append(1); return [{"id": "p%d" % len(calls)}]
rb._fetch_posts_live = fake
a = rb.fetch_posts("c", ["sent"], cache_min=20, cache_dir=CD, now=t0)
b = rb.fetch_posts("c", ["sent"], cache_min=20, cache_dir=CD, now=t0 + dt.timedelta(minutes=5))
c = rb.fetch_posts("c", ["sent"], cache_min=20, cache_dir=CD, now=t0 + dt.timedelta(minutes=30))
d = rb.fetch_posts("c", ["sent"], cache_dir=CD, now=t0 + dt.timedelta(minutes=31))
print("CACHE", len(calls), a == b, c[0]["id"], d[0]["id"])
def boom(ch, st): raise RuntimeError("HTTP 429")
rb._fetch_posts_live = boom
e = rb.fetch_posts("c", ["sent"], cache_min=20, cache_dir=CD, now=t0 + dt.timedelta(hours=3))
try:
    rb.fetch_posts("c", ["sent"], cache_min=20, cache_dir=CD, now=t0 + dt.timedelta(hours=30)); f = "no-raise"
except RuntimeError: f = "raise"
try:
    rb.fetch_posts("c", ["sent"], cache_dir=CD, now=t0 + dt.timedelta(hours=3)); g = "no-raise"
except RuntimeError: g = "raise"
print("FALLBACK", e[0]["id"], f, g)
def die429(ch, st): raise SystemExit(1)          # collect-ig-metrics.die() 는 sys.exit(1) — BaseException 이라 except Exception 을 지나친다 (리뷰 I1)
rb._fetch_posts_live = die429
h = rb.fetch_posts("c", ["sent"], cache_min=20, cache_dir=CD, now=t0 + dt.timedelta(hours=4))
try:
    rb.fetch_posts("c", ["sent"], cache_dir=CD, now=t0 + dt.timedelta(hours=4)); i = "no-raise"
except SystemExit: i = "raise"
print("SYSEXIT", h[0]["id"], i)
PYC
COUT="$(python3 "$CT" "$HERE" "$CD" 2>&1)" || { echo "❌ 캐시 시험 실행 실패:"; echo "$COUT" | tail -3; exit 1; }
gc() { printf '%s\n' "$COUT" | grep "^$1 " | cut -d' ' -f2-; }
t "캐시 — 20분 안은 다시 안 친다(두 번 중 한 번) · 30분 뒤 다시 침 · 기본(cache_min 없음)은 매번" "$(gc CACHE)" "3 True p2 p3"
t "폴백 — 한도(예외)면 24h 안 캐시(p2)로 · 24h 밖이면 예외 · 캐시 안 켠 호출은 예외" "$(gc FALLBACK)" "p2 raise raise"
t "리뷰 I1 — die() 의 SystemExit 도 폴백을 탄다 · 캐시 없으면 그대로 올라간다" "$(gc SYSEXIT)" "p2 raise"
echo "PASS $PASS FAIL $FAIL"
[ "$FAIL" -eq 0 ]
