#!/usr/bin/env python3
"""threads-resync.py — 예약된 스레드 글의 «본문만» 현행 post.md 로 맞춘다.

왜 삭제·재적재가 아닌가: 지우고 다시 넣으면 **예약 시각과 순서가 바뀐다.**
`editPost` 는 `dueAt` 을 그대로 두고 본문만 간다 — 원고를 고쳤을 때 쓰는 길이다.

🔴 `editPost` 는 **병합이 아니라 교체**다 (2026-08-20 실측 · 캡션만 고쳤더니 영상이 사라졌다).
   그래서 이 스크립트는 **예약본에서 에셋·topic·dueAt 을 읽어 그대로 되돌려 보낸다.**
   보내지 않은 칸은 비워지는 것으로 본다.

짝: 원장 `output/threads/.queued.tsv` (슬러그 → post id). 원장에 없는 예약은 **안 건드린다**
   — 어느 편인지 모르는 글을 덮어쓰는 게 제일 나쁘다.

사용법:
  python3 scripts/threads-resync.py --dry-run     # 무엇이 바뀌는지만 본다
  python3 scripts/threads-resync.py               # 실제로 맞춘다
  python3 scripts/threads-resync.py --only 2026-08-18-깜깜한방
"""
import argparse, importlib.util, json, os, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

import importlib.util as _ilu, os as _os
_s = _ilu.spec_from_file_location("_tr", _os.path.join(
    _os.path.dirname(_os.path.abspath(__file__)), "_threads_retired.py"))
_TR = _ilu.module_from_spec(_s); _s.loader.exec_module(_TR)
CHANNEL = "BUFFER_CHANNEL_THREADS"   # 2026-10-16 정정 — 옛 BUFFER_CHANNEL_THREADS_OLD… 은 2026-10-06 끊긴 채널 (Aside(사용자가 쓰는 다른 AI 개발 환경 · 사람이 아님) 확인) · 이 스크립트는 가드로 멈춰 있다


def _load(name, path):
    spec = importlib.util.spec_from_file_location(name, os.path.join(ROOT, "scripts", path))
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


tr = _load("tr", "threads-refill.py")
pt = _load("pt", "publish-threads.py")


def fetch_queue():
    """🔴 쪽을 끝까지 넘긴다 — `tr.fetch_posts()` 한 곳에만 그 로직을 둔다.

    옛 판은 `posts(input:{...})` 를 한 번만 불러 **첫 10건**만 봤다. 지금은 대기 상한이
    10 이라 «마침» 대기가 다 들어왔지만, Buffer 의 정렬이 바뀌거나 발행분이 앞에 오면
    **예약본을 못 찾아 조용히 건너뛴다**(「원장에 없음」으로 보인다). 같은 병을
    `threads-refill.py` 가 앓았고 거기서 발행된 편이 다시 올라갔다 (2026-09-12).
    """
    return tr.fetch_posts(CHANNEL,
        'id status dueAt schedulingType '
        'assets { ... on ImageAsset { source } } '
        'metadata { ... on ThreadsPostMetadata { type topic thread { text } } }')


def build(slug, node):
    """현행 post.md 로 editPost 뮤테이션을 짓는다. 에셋·topic·dueAt 은 예약본에서 되돌린다."""
    topic, posts = pt.parse_post(os.path.join(ROOT, "output", "threads", slug, "post.md"))
    topic = topic or (node.get("metadata") or {}).get("topic")

    # 🔴 에셋은 «예약본에 있는 것»을 그대로 되돌린다 — 다시 업로드하지 않는다.
    urls = [a["source"] for a in (node.get("assets") or []) if a.get("source")]
    root_assets = "[" + ", ".join(f"{{ image: {{ url: {pt.gql_str(u)} }} }}" for u in urls) + "]"

    items = []
    for i, p in enumerate(posts):
        asset = f", assets: {root_assets}" if (i == 0 and urls) else ""
        items.append(f"{{ text: {pt.gql_str(p)}{asset} }}")
    meta = ("threads: { type: post"
            + (f", topic: {pt.gql_str(topic)}" if topic else "")
            + f", thread: [{', '.join(items)}] }}")

    return posts, (
        "mutation { editPost(input: { "
        f"id: {pt.gql_str(node['id'])}, "
        f"text: {pt.gql_str(posts[0])}, "
        f"assets: {root_assets}, "
        f"metadata: {{ {meta} }}, "
        f"dueAt: {pt.gql_str(node['dueAt'])}"
        " }) { __typename"
        " ... on PostActionSuccess { post { id status dueAt } }"
        " ... on InvalidInputError { message }"
        " ... on NotFoundError { message }"
        " ... on UnauthorizedError { message }"
        " ... on UnexpectedError { message }"
        " } }")


def main():
    _TR.die_if_retired("스레드 Buffer 예약 동기화(threads-resync.py)")
    ap = argparse.ArgumentParser()
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--only", default=None, help="슬러그 하나만")
    a = ap.parse_args()

    tr.load_env()
    rev = {pid: slug for slug, pid in tr.read_ledger().items()}
    nodes = [n for n in fetch_queue()
             if n["status"] in ("scheduled", "sending", "needs_approval")]
    nodes.sort(key=lambda x: x.get("dueAt") or "")

    changed = skipped = failed = 0
    for n in nodes:
        slug = rev.get(n["id"])
        if not slug:
            print(f"   ⏭  {n['dueAt'][:10]}  원장에 없음 ({n['id']}) — 안 건드립니다")
            skipped += 1
            continue
        if a.only and slug != a.only:
            continue

        live_thread = [t["text"] for t in ((n.get("metadata") or {}).get("thread") or [])]
        posts, mut = build(slug, n)
        if live_thread == posts:
            print(f"   =  {n['dueAt'][:10]}  {slug} — 이미 같습니다")
            continue

        if a.dry_run:
            old = (live_thread[0] if live_thread else "").splitlines()
            new = posts[0].splitlines()
            print(f"   ▶  {n['dueAt'][:10]}  {slug}")
            print(f"        원글 {len(old)}줄 → {len(new)}줄 · 착지 「{(old[-1] if old else '')[:24]}」"
                  f" → 「{new[-1][:24]}」")
            changed += 1
            continue

        r = tr.gql(mut)["editPost"]
        if r["__typename"] == "PostActionSuccess":
            print(f"   ✅ {n['dueAt'][:10]}  {slug}")
            changed += 1
        else:
            print(f"   ❌ {n['dueAt'][:10]}  {slug}: {r.get('message','?')}")
            failed += 1

    print(f"\n{'(드라이런) ' if a.dry_run else ''}맞춘 편 {changed} · 건너뜀 {skipped} · 실패 {failed}")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
