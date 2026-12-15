#!/usr/bin/env python3
"""스레드 큐가 비면 남은 편으로 채운다 (하루 한 번 도는 자동 보충).

왜 필요한가 (2026-09-04 · 사용자 「남은 4편도 자리 나면 자동으로 올라가게」):
  Buffer 무료 플랜은 **채널당 동시 대기 10개**다. 우리는 14편을 써 뒀는데 10편만 들어간다.
  발행되면 자리가 하나 돌아오고, 그때 손으로 넣으면 **사람이 매일 기억해야 하는 일**이 된다.
  이 스크립트가 그 자리를 메운다.

🔴 «무엇이 이미 나갔나»를 어떻게 아나 — **원장 + 실물 대조** 두 겹이다.
  ① 원장 `output/threads/.queued.tsv` (슬러그 → Buffer post id)
  ② Buffer 에 그 id 가 **아직 있는지** 확인 (status 무관 — `sent` 도 조회된다)
     🔴 그 «status 무관»은 **쪽을 끝까지 넘겨야** 성립한다 — `fetch_posts()` 를 읽어라.
        2026-09-12 까지 한 쪽만 읽어서 발행분이 안 왔고, 나간 편이 다시 올라갔다.
  둘을 다 보는 이유: 원장만 믿으면 Buffer 에서 지운 편이 영영 안 올라가고,
  실물만 믿으면 «본문 첫 줄»로 맞춰야 하는데 **원고를 고치는 순간 키가 바뀌어**
  같은 편이 두 번 올라간다. 실제로 2026-09-04 에 질문 제거로 전 편의 첫 문단이 바뀌었다.

사용법:
  scripts/threads-refill.py [--limit 10] [--dry-run] [--channel ID]
    · 대기(scheduled) 수가 --limit 미만이면 그 차이만큼 «아직 안 올린 편»을 넣는다
    · 순서는 폴더 이름순 — 순서를 정하고 싶으면 손으로 먼저 올려 두면 된다
"""
import argparse, json, os, re, subprocess, sys, urllib.request

API = "https://api.buffer.com"
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

import importlib.util as _ilu, os as _os
_s = _ilu.spec_from_file_location("_tr", _os.path.join(
    _os.path.dirname(_os.path.abspath(__file__)), "_threads_retired.py"))
_TR = _ilu.module_from_spec(_s); _s.loader.exec_module(_TR)
LEDGER = os.path.join(ROOT, "output", "threads", ".queued.tsv")
ORG = "BUFFER_ORG_ID"

# 🔴 `posts` 는 **쪽으로 준다 — 기본 10건**이다 (next-slot.py 가 2026-09-04 에 같은 병을
#    앓았다 · ADR-0263). 페이지 인자는 `input` 안이 아니라 **필드 인자**다.
BUFFER_PAGE = 100
BUFFER_MAX_PAGES = 20      # 2,000건 — 커서가 안 움직이는 서버 버그의 무한 루프 방지


def die(m):
    print(f"❌ {m}", file=sys.stderr); sys.exit(1)


def load_env():
    p = os.path.join(ROOT, ".env")
    os.path.exists(p) or die(f".env 가 없습니다: {p}")
    for line in open(p, encoding="utf-8"):
        line = line.strip()
        if line and not line.startswith("#") and "=" in line:
            k, v = line.split("=", 1)
            os.environ.setdefault(k.strip(), v.strip().strip('"').strip("'"))


def gql(q):
    r = urllib.request.Request(API, data=json.dumps({"query": q}).encode(),
        headers={"Content-Type": "application/json",
                 "Authorization": f"Bearer {os.environ['BUFFER_API_KEY']}"})
    try:
        body = json.loads(urllib.request.urlopen(r).read())
    except urllib.error.HTTPError as e:
        body = json.loads(e.read() or b"{}")
        win = (body.get("errors") or [{}])[0].get("extensions", {}).get("window")
        # 🔴 재시도 루프 금지 — 24h 창이면 몇 시간이다 (EXTERNAL-FACTS).
        die(f"Buffer 한도 소진 (창: {win or '?'}). 다음 실행 때 다시 시도합니다.")
    if body.get("errors"):
        die("GraphQL: " + body["errors"][0].get("message", "?"))
    return body["data"]


def read_ledger():
    if not os.path.exists(LEDGER):
        return {}
    out = {}
    for line in open(LEDGER, encoding="utf-8"):
        parts = line.rstrip("\n").split("\t")
        if len(parts) >= 2 and not line.startswith("#"):
            out[parts[0]] = parts[1]
    return out


def append_ledger(slug, post_id, when):
    os.makedirs(os.path.dirname(LEDGER), exist_ok=True)
    head = ("" if os.path.exists(LEDGER) else
            "# 슬러그\tBuffer post id\t적재일 — scripts/threads-refill.py 가 쓰고 읽는다\n")
    # 🔴 한 줄에 «파일 손잡이 + 쓰기 호출»을 같이 둔다 — check-harness C1 이 그 모양으로
    #    «쓰는 쪽»을 증명한다. with 블록으로 흩어 놓으면 쓰기 증거가 LEDGER 줄에 안 남아
    #    「더 이상 쓰지 않는다」로 하드 실패한다 (2026-09-04 실측).
    open(LEDGER, "a", encoding="utf-8").write(f"{head}{slug}\t{post_id}\t{when}\n")


def fetch_posts(channel, fields="id status"):
    """채널의 편을 **끝까지** 받는다 — 상태를 안 가린다(`sent` 포함).

    🔴 **왜 쪽을 넘겨야 하나** (2026-09-12 실측). 옛 판은 `posts(input:{...})` 를 **한 번**
       불렀다. Buffer 는 기본 **10건**만 주고, 이 채널의 대기 상한이 마침 **10**이라
       첫 쪽이 대기로 꽉 찼다 — **발행분(`sent`)이 한 건도 안 왔다.**
       실측: 한 번 부르면 `{scheduled: 10}` · `status:[sent]` 로 물으면 **8건**이 따로 있었다.

    🔴 그래서 «지워진 편»과 «발행된 편»이 **구분되지 않았다.** 둘 다 조회 결과에서 사라지니
       `main()` 의 `done` 판정에서 같이 빠졌고, 발행된 편이 **후보로 되돌아왔다.**
       후보는 이름순이라 날짜가 이른 편이 앞으로 와서, 실제로 **3편이 두 번 나갔다**
       (안가면안돼 09-04→09-08 · 말안듣는3가지이유 09-04→09-10 · 깜깜한방 09-04→09-11).
       한 번도 안 나간 편 7편이 뒤에 밀려 있는데도 그랬다.

    🔴 **이 함수의 머리말이 이미 «sent 도 조회된다»고 약속하고 있었다.** 약속은 맞고
       기계가 못 지켰다 — 그리고 **아무것도 실패하지 않았다.** CLAUDE.md §9 의 그 자리다.
    """
    edges, after, pages = [], None, 0
    while True:
        _a = ', after: "%s"' % after if after else ""
        q = ('query { posts(first: %d%s, input: { organizationId: "%s", '
             'filter: { channelIds: ["%s"] } }) '
             '{ pageInfo { hasNextPage endCursor } edges { node { %s } } } }'
             % (BUFFER_PAGE, _a, ORG, channel, fields))
        p = gql(q)["posts"]
        edges += p.get("edges") or []
        pages += 1
        info = p.get("pageInfo") or {}
        if not info.get("hasNextPage"):
            break
        if pages >= BUFFER_MAX_PAGES:
            # 🔴 조용히 자르지 않는다 — 못 본 발행분이 있으면 그 편이 다시 올라간다.
            print(f"🔺 Buffer 쪽 수 상한({BUFFER_MAX_PAGES}쪽 · {len(edges)}건)에 닿아 끊었습니다 "
                  f"— 그 뒤에 발행분이 있으면 그 편이 다시 후보가 될 수 있습니다.",
                  file=sys.stderr)
            break
        after = info.get("endCursor")
        if not after:
            break
    return [e["node"] for e in edges if e and e.get("node")]


def main():
    _TR.die_if_retired("스레드 큐 자동 적재(threads-refill.py)")
    ap = argparse.ArgumentParser()
    ap.add_argument("--limit", type=int, default=10, help="목표 대기 수 (무료 플랜 상한 10)")
    ap.add_argument("--channel", default=None)
    ap.add_argument("--dry-run", action="store_true")
    a = ap.parse_args()

    load_env()
    # 2026-10-16 정정 — 옛 BUFFER_CHANNEL_THREADS_OLD… 은 2026-10-06 에 끊긴 채널 (현행 littletale.kids · Aside(사용자가 쓰는 다른 AI 개발 환경 · 사람이 아님) 확인). 이 스크립트는 가드로 멈춰 있다.
    ch = a.channel or os.environ.get("BUFFER_CHANNEL_ID_THREADS") or "BUFFER_CHANNEL_THREADS"

    nodes = fetch_posts(ch, "id status")
    live_ids = {n["id"] for n in nodes}
    sent = sum(1 for n in nodes if n["status"] == "sent")
    waiting = [n for n in nodes if n["status"] in ("scheduled", "sending", "needs_approval")]
    print(f"▶ 스레드 큐: 대기 {len(waiting)} · 발행 {sent} · 전체 {len(nodes)} · 목표 {a.limit}")

    room = a.limit - len(waiting)
    if room <= 0:
        print("   자리 없음 — 아무것도 안 합니다.")
        return

    # 🔴 원장에 있고 **Buffer 에도 아직 있는** 편만 «처리됨»이다.
    #    Buffer 에서 사라진 편(사람이 지웠다)은 다시 후보가 된다.
    done = {s for s, pid in read_ledger().items() if pid in live_ids}

    base = os.path.join(ROOT, "output", "threads")
    cands = []
    for name in sorted(os.listdir(base)):
        d = os.path.join(base, name)
        if name.startswith(".") or not os.path.isdir(d):
            continue
        if not os.path.exists(os.path.join(d, "post.md")):
            continue
        if name not in done:
            cands.append(name)

    if not cands:
        print("   올릴 편이 없습니다 — 14편을 다 썼습니다.")
        return
    print(f"   자리 {room}칸 · 후보 {len(cands)}편 → {min(room, len(cands))}편 올립니다")

    from datetime import datetime, timezone
    for name in cands[:room]:
        r = subprocess.run(
            [sys.executable, os.path.join(ROOT, "scripts", "publish-threads.py"),
             os.path.join(base, name), "--channel", ch] + (["--dry-run"] if a.dry_run else []),
            capture_output=True, text=True, cwd=ROOT)
        out = (r.stdout or "") + (r.stderr or "")
        if r.returncode != 0:
            print(f"   ❌ {name}: {out.strip().splitlines()[0][:120]}")
            # 🔴 한 편이 실패해도 멈추지 않는다 — 다음 편은 될 수 있다(500자 초과 등 편별 문제).
            continue
        m = re.search(r"✅ 적재 (\S+)", out)
        pid = m.group(1) if m else "?"
        due = re.search(r"dueAt=(\S+)", out)
        print(f"   ✅ {name} → {pid} {due.group(1) if due else ''}")
        if not a.dry_run and m:
            append_ledger(name, pid, datetime.now(timezone.utc).strftime("%Y-%m-%d"))


if __name__ == "__main__":
    main()
