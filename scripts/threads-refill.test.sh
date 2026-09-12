#!/usr/bin/env bash
# threads-refill.py 동작 검증 (실행 기반 — 이 저장소엔 테스트 프레임워크가 없다)
#
# 🔴 왜 생겼나 (2026-09-12 실측): 이 스크립트는 «이미 나간 편»을 원장 ∩ 라이브 id 로
#    판정한다. 그런데 Buffer 의 `posts` 는 기본 **10건**만 주고, 이 채널의 대기 상한이
#    마침 **10**이라 첫 쪽이 대기로 꽉 찼다 — **발행분이 한 건도 안 왔다.**
#    그래서 «지워진 편»과 «발행된 편»이 구분되지 않아 **나간 편이 다시 후보가 됐고**
#    실제로 3편이 두 번 나갔다. **아무것도 실패하지 않았다** (CLAUDE.md §9).
#
# 🔴 네트워크를 타지 않는다 — `gql` 을 가로채 **쪽을 나눠 주는 가짜 서버**를 세운다.
#    한 쪽만 읽는 회귀가 생기면 여기서 잡힌다.
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT

t()  { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi; }
# 🔴 «없어야 한다» 는 부정 lookahead 로 쓰지 않는다 — grep -E 가 못 읽는다 (2026-09-12).
tn() { if echo "$2" | grep -qE "$3"; then echo "  ✗ $1 — 받음: '$2'"; FAIL=1; else echo "  ✓ $1"; fi; }

echo "▶ threads-refill.py"

OUT="$(python3 - "$TMP" <<'PY' 2>&1
import importlib.util, os, sys, json
TMP = sys.argv[1]
spec = importlib.util.spec_from_file_location("tr", "scripts/threads-refill.py")
tr = importlib.util.module_from_spec(spec); spec.loader.exec_module(tr)

# ── 가짜 Buffer: 1쪽 = 대기 10건, 2쪽 = 발행 8건 ────────────────────────────
PAGE1 = [{"id": f"s{i}", "status": "scheduled"} for i in range(10)]
PAGE2 = [{"id": f"p{i}", "status": "sent"}      for i in range(8)]
calls = []

def fake_gql(q):
    calls.append(q)
    first_page = 'after:' not in q.replace(" ", "")
    nodes = PAGE1 if first_page else PAGE2
    return {"posts": {
        "pageInfo": {"hasNextPage": first_page, "endCursor": "CURSOR1"},
        "edges": [{"node": n} for n in nodes]}}
tr.gql = fake_gql

nodes = tr.fetch_posts("CH", "id status")
print("COUNT", len(nodes))
print("CALLS", len(calls))
print("SENT", sum(1 for n in nodes if n["status"] == "sent"))
print("FIELDARG", "yes" if "posts(first:" in calls[0] else "no")
print("CURSOR", "yes" if 'after: "CURSOR1"' in calls[1] else "no")

# ── 발행된 편이 «처리됨»으로 잡히나 ────────────────────────────────────────
led = os.path.join(TMP, "q.tsv")
open(led, "w", encoding="utf-8").write(
    "# 슬러그\tid\t적재일\n"
    "already-sent-episode\tp3\t2026-09-01\n"      # 발행됨 → 다시 올리면 안 된다
    "still-scheduled\ts5\t2026-09-02\n"           # 대기 중 → 당연히 안 올린다
    "human-deleted\tGONE\t2026-09-03\n")          # 사람이 지웠다 → 다시 후보가 맞다
tr.LEDGER = led
live = {n["id"] for n in nodes}
done = {s for s, pid in tr.read_ledger().items() if pid in live}
print("DONE", ",".join(sorted(done)))

# ── 쪽 수 상한에서 조용히 안 끊나 ──────────────────────────────────────────
tr.BUFFER_MAX_PAGES = 2
def endless(q):
    return {"posts": {"pageInfo": {"hasNextPage": True, "endCursor": "C"},
                      "edges": [{"node": {"id": "x", "status": "sent"}}]}}
tr.gql = endless
import io, contextlib
err = io.StringIO()
with contextlib.redirect_stderr(err):
    tr.fetch_posts("CH", "id status")
print("CAPWARN", "yes" if "상한" in err.getvalue() else "no")
PY
)"

t "쪽을 끝까지 받는다 (10 + 8 = 18)"        "$OUT" "COUNT 18"
t "한 번이 아니라 두 번 부른다"              "$OUT" "CALLS 2"
t "발행분(sent)이 실제로 들어온다"           "$OUT" "SENT 8"
t "페이지 인자는 필드 인자다 (posts(first:)" "$OUT" "FIELDARG yes"
t "둘째 쪽은 endCursor 로 받는다"            "$OUT" "CURSOR yes"
# 🔴 이 줄이 이 시험의 핵심이다 — 발행된 편이 빠지면 그 편이 다시 나간다.
t "발행된 편이 «처리됨»에 든다"              "$OUT" "DONE already-sent-episode,still-scheduled"
tn "사람이 지운 편은 «처리됨»에 안 든다"      "$OUT" "human-deleted"
t "쪽 수 상한에 닿으면 알린다 (조용히 X)"     "$OUT" "CAPWARN yes"

if [ "$FAIL" = 0 ]; then echo "✅ threads-refill.py 통과"; else echo "❌ 실패"; fi
exit "$FAIL"
