#!/usr/bin/env python3
"""스레드 한 편(원글 + 자답 체인)을 Buffer 큐에 적재한다.

왜 별도 스크립트인가 (2026-09-04 · ADR-0262):
  `publish-buffer.sh` 는 **인스타 릴스 전용**이다 — `metadata.instagram.type` 을 필수로
  싣고 `reel.mp4` 를 전제한다. 스레드는 ①서비스 메타데이터가 다르고 ②본문이 «체인»이라
  구조 자체가 다르다. 같은 스크립트에 갈래를 하나 더 파면 인스타 쪽 실수 자리가 늘어난다.

🔴 Buffer 는 스레드 체인을 **네이티브로** 받는다 (2026-09-04 스키마 실측):
     metadata.threads.thread: [ThreadedPostInput]
       "...every post in the thread, including the root post, must be provided here.
        Posts are published in order, each replying to the previous one.
        The first item is the root post and should match the top-level `text`."
   → 우리 «원글 + 자답 3단»이 그대로 한 요청에 들어간다. 자답을 사람이 달 필요가 없다.
   → 자답이 참여를 42% 올린다는 실측이 여기에 걸린다 (docs/EXTERNAL-FACTS.md).

🔴 **`mode: addToQueue` 를 쓴다 — `dueAt` 을 쓰지 않는다.**
   Buffer 의 `dueAt` 은 **다음 날 이후를 못 잡는다**(날짜를 «오늘»로 당기고 시각만 지킨다 ·
   EXTERNAL-FACTS 실측). 그래서 「하루에 하나씩 14일」을 `dueAt` 으로는 만들 수 없다.
   `addToQueue` 는 **채널의 게시 스케줄에서 다음 빈 슬롯**을 Buffer 가 배정하므로,
   스케줄이 「하루 1회」면 넣는 순서대로 하루 하나씩 깔린다.
   ⚠️ **스케줄 자체는 API 로 못 바꾼다** — 뮤테이션이 없다(2026-09-04 전수 확인).
      publish.buffer.com 에서 사람이 «매일 1회 21:00» 으로 맞춰 둬야 한다.

🔴 이건 «게시»가 아니라 «큐 적재»다. 다만 `schedulingType: automatic` 이라 슬롯이 오면
   **사람 손 없이 나간다** — 적재가 곧 승인이다(ADR-0186). 확신이 없으면 `--draft`.

사용법:
  scripts/publish-threads.py <편폴더> [--dry-run] [--draft] [--channel ID]
    예: scripts/publish-threads.py output/threads/2026-09-02-미워 --dry-run
  --draft   : 초안으로 저장. **게시 한도를 안 세고 발행도 안 된다** — 무료 10칸을 안 먹는다.
  --dry-run : 아무것도 안 보내고 payload 만 찍는다 (R2 업로드도 안 한다).

입력 = `output/threads/<편>/post.md` + (있으면) `image.png`
  · `## 원글` · `## 자답 N` 아래 첫 코드블록이 각 글의 본문이다
  · 태그는 머리말의  `- ... 태그: `육아``  에서 읽는다 (스레드는 글당 1개다)
  · 사진은 **원글에만** 붙인다 (자답에 붙이면 체인이 산만해진다)
"""
import argparse, json, os, re, subprocess, sys, urllib.request

API = "https://api.buffer.com"
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

import importlib.util as _ilu, os as _os
_s = _ilu.spec_from_file_location("_tr", _os.path.join(
    _os.path.dirname(_os.path.abspath(__file__)), "_threads_retired.py"))
_TR = _ilu.module_from_spec(_s); _s.loader.exec_module(_TR)


def die(msg, code=1):
    print(f"❌ {msg}", file=sys.stderr)
    sys.exit(code)


def load_env():
    """.env 를 읽는다 — 워크트리마다 갈리므로 ROOT 기준으로 찾는다 (CLAUDE.md §8)."""
    path = os.path.join(ROOT, ".env")
    if not os.path.exists(path):
        die(f".env 가 없습니다: {path}\n   워크트리라면 scripts/_link-worktree.sh 로 이어 주세요.")
    for line in open(path, encoding="utf-8"):
        line = line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        k, v = line.split("=", 1)
        os.environ.setdefault(k.strip(), v.strip().strip('"').strip("'"))


def gql(query):
    req = urllib.request.Request(
        API,
        data=json.dumps({"query": query}).encode(),
        headers={
            "Content-Type": "application/json",
            "Authorization": f"Bearer {os.environ['BUFFER_API_KEY']}",
        },
    )
    try:
        with urllib.request.urlopen(req) as r:
            body = json.loads(r.read())
    except urllib.error.HTTPError as e:
        body = json.loads(e.read() or b"{}")
        # 🔴 429 면 «어느 창»인지 본문이 말해 준다 — 헤더를 안 봐도 된다 (EXTERNAL-FACTS).
        #    재시도 루프를 돌리지 않는다: 24h 창이면 어떤 간격으로도 안 풀린다.
        win = (body.get("errors") or [{}])[0].get("extensions", {}).get("window")
        if win:
            die(f"Buffer 한도 소진 (창: {win}). retry-after: {e.headers.get('retry-after')}초.\n"
                f"   🔴 재시도하지 마세요 — 24h 창이면 몇 시간입니다.")
        die(f"HTTP {e.code}: {json.dumps(body, ensure_ascii=False)[:400]}")
    if body.get("errors"):
        die("GraphQL: " + body["errors"][0].get("message", "?"))
    return body["data"]


def parse_post(md_path):
    """post.md → (태그, [글1, 글2, ...]). 글1 이 원글이고 나머지가 자답이다."""
    text = open(md_path, encoding="utf-8").read()

    m = re.search(r"태그:\s*`([^`]+)`", text)
    topic = m.group(1) if m else None

    posts = []
    # `## 원글 ...` / `## 자답 N ...` 헤딩 뒤의 **첫** 코드블록만 가져온다.
    # 🔴 `[^\n]*` 를 **괄호 밖**에 둔다. 안에 두면 («원글|자답[^\n]*») 「원글」 갈래가
    #    줄 끝까지를 요구해서 `## 원글  `사진 1장`` 을 **안 잡는다** — 2026-09-04 실측에서
    #    원글이 통째로 빠지고 자답부터 읽혔는데 14편이 전부 «통과»로 나왔다.
    #    이 레포가 계속 밟는 «안 터지고 조용히 틀리는» 자리다 (CLAUDE.md §9).
    heads = list(re.finditer(r"^##\s+(원글|자답)[^\n]*$", text, re.M))
    for hm in heads:
        rest = text[hm.end():]
        cb = re.search(r"```[a-z]*\n(.*?)\n```", rest, re.S)
        if not cb:
            die(f"코드블록을 못 찾았습니다: {hm.group(0)!r} ({md_path})")
        body = cb.group(1).strip()
        if not body:
            die(f"본문이 비었습니다: {hm.group(0)!r}")
        # 🔴 500자 한도는 «글마다» 걸린다 (EXTERNAL-FACTS). 넘으면 Buffer 가 거절한다.
        if len(body) > 500:
            die(f"{hm.group(1)}: {len(body)}자 — 스레드 한도 500자를 넘습니다.")
        posts.append(body)

    # 🔴 «조용히 틀림»을 막는 자물쇠 셋 — 위 버그가 이 셋 중 어느 것에도 안 걸렸었다.
    if len(posts) < 2:
        die(f"원글 + 자답이 최소 둘은 있어야 합니다 (찾은 것 {len(posts)}개): {md_path}")
    if not heads or not heads[0].group(1) == "원글":
        die(f"첫 헤딩이 «원글» 이 아닙니다 (읽은 것: {heads[0].group(0) if heads else '없음'}).\n"
            f"   원글을 건너뛰고 자답부터 읽으면 **엉뚱한 글이 원글로 나간다.**")
    if sum(1 for h in heads if h.group(1) == "원글") != 1:
        die(f"«원글» 헤딩이 하나가 아닙니다: {md_path}")
    return topic, posts


def upload_image(slug, path):
    out = subprocess.run(
        [sys.executable, os.path.join(ROOT, "scripts", "upload-r2.py"), slug, path],
        capture_output=True, text=True, cwd=ROOT,
    )
    if out.returncode != 0:
        die(f"R2 업로드 실패:\n{out.stderr.strip()[:400]}")
    for line in out.stdout.splitlines():
        if "\t" in line:
            return line.split("\t", 1)[1].strip()
    die(f"R2 URL 을 못 읽었습니다: {out.stdout[:200]!r}")


def gql_str(s):
    """GraphQL 문자열 리터럴. 입력 객체는 «키가 따옴표 없는» 리터럴이라 JSON 을 통째로 못 쓴다."""
    return json.dumps(s, ensure_ascii=False)


def main():
    _TR.die_if_retired("스레드 Buffer 적재(publish-threads.py)")
    ap = argparse.ArgumentParser()
    ap.add_argument("folder")
    ap.add_argument("--channel", default=os.environ.get("BUFFER_CHANNEL_ID_THREADS"))
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--draft", action="store_true")
    ap.add_argument("--skip-readable", action="store_true",
                    help="가독성 심판을 건너뛴다 (ADR-0359 — 사람이 이미 읽은 편에만)")
    a = ap.parse_args()

    folder = a.folder.rstrip("/")
    md = os.path.join(folder, "post.md")
    os.path.exists(md) or die(f"post.md 가 없습니다: {md}")
    slug = os.path.basename(folder)

    load_env()
    channel = a.channel or os.environ.get("BUFFER_CHANNEL_ID_THREADS")
    if not channel:
        die("스레드 채널 ID 가 없습니다.\n"
            "   → .env 에 BUFFER_CHANNEL_ID_THREADS 를 넣거나 --channel 로 주세요.\n"
            "   원장: docs/ACCOUNTS.md (2026-10-16 현행 BUFFER_CHANNEL_THREADS · 옛 BUFFER_CHANNEL_THREADS_OLD… 은 10-06 끊김)")

    topic, posts = parse_post(md)
    img = os.path.join(folder, "image.png")
    has_img = os.path.exists(img)

    print(f"▶ {slug}")
    print(f"   글 {len(posts)}개 (원글 1 + 자답 {len(posts)-1}) · 태그 {topic or '(없음)'} · "
          f"사진 {'1장' if has_img else '없음'}")
    for i, p in enumerate(posts):
        head = p.splitlines()[0][:44]
        print(f"     {'원글' if i == 0 else f'자답{i}'}  {len(p):>3}자  {head}…")

    # ── 가독성 심판 (ADR-0359) ───────────────────────────────────────────────
    # 🔴 여기가 유일한 문이다 — threads-refill.py 도 이 스크립트를 부른다.
    #    쓴 쪽은 자기 글이 읽히는지 못 잰다. 그래서 «적재 직전»에 다른 모델이 한 번 읽는다.
    #    🔴 심판을 못 부른 것(키·네트워크)은 **실패가 아니다** — 안 터지고 조용히 막히면
    #       큐가 마른다. 판정이 실제로 «안 읽힌다»로 나왔을 때만 막는다.
    if not a.skip_readable:
        judge = os.path.join(ROOT, "scripts", "check-threads-readable.py")
        r = subprocess.run([sys.executable, judge, folder],
                           capture_output=True, text=True, cwd=ROOT)
        out = (r.stdout or "") + (r.stderr or "")
        if r.returncode == 0:
            for ln in out.splitlines():
                if "읽은 것" in ln:
                    print(f"   심판 {ln.strip()}")
        elif "❌" in out:
            print(out.rstrip())
            die("가독성 심판이 막았습니다 (ADR-0359).\n"
                "   → 위에 인용된 줄을 고치고 다시 부르세요.\n"
                "   → 사람이 이미 읽고 승인한 편이면 --skip-readable")
        else:
            print(f"   🔺 심판을 못 불렀습니다 (막지 않습니다): {out.strip()[:120]}")

    url = None
    if has_img and not a.dry_run:
        url = upload_image(slug, img)
        print(f"   ✅ R2: {url}")
    elif has_img:
        print("   (dry-run — R2 업로드 생략)")

    # ── metadata.threads ─────────────────────────────────────────────────────
    # 🔴 root 의 text 는 thread[0].text 와 **같아야** 한다 (스키마 주석).
    items = []
    for i, p in enumerate(posts):
        asset = f", assets: [{{ image: {{ url: {gql_str(url)} }} }}]" if (i == 0 and url) else ""
        items.append(f"{{ text: {gql_str(p)}{asset} }}")
    # 🔴 `type` 은 **`post`** 다 — `thread` 가 아니다. `PostType` enum 에 `thread` 가 «있지만»
    #    스레드 채널은 거절한다: "Threads does not support the 'thread' post type.
    #    Valid types are post or ghost_post." (2026-09-04 실측)
    #    체인은 `type` 이 아니라 아래 `thread:` 배열이 만든다. 인스타의 `carousel` 과 같은 함정이다
    #    — enum 에 있다고 그 채널이 받는다는 뜻이 아니다(publish-buffer.sh 주석과 같은 교훈).
    meta = (f"threads: {{ type: post"
            + (f", topic: {gql_str(topic)}" if topic else "")
            + f", thread: [{', '.join(items)}] }}")

    root_assets = f"[{{ image: {{ url: {gql_str(url)} }} }}]" if url else "[]"

    if a.draft:
        sched = "saveToDraft: true"
    else:
        # addToQueue = 채널 스케줄의 다음 빈 슬롯. dueAt 을 안 쓰는 이유는 파일 머리 참조.
        sched = "mode: addToQueue, schedulingType: automatic"

    mutation = (
        "mutation { createPost(input: { "
        f"channelId: {gql_str(channel)}, "
        f"text: {gql_str(posts[0])}, "
        f"assets: {root_assets}, "
        f"metadata: {{ {meta} }}, "
        f"{sched}"
        # 🔴 반환은 **유니온**(PostActionPayload)이다 — 성공만 받으면 실패가 «빈 응답»으로
        #    조용히 지나간다. 특히 `LimitReachedError` 는 우리가 제일 자주 만날 실패다
        #    (무료 플랜 = 채널당 동시 대기 10개). 에러 갈래를 전부 편다.
        " }) { __typename"
        " ... on PostActionSuccess { post { id status dueAt } }"
        " ... on LimitReachedError { message }"
        " ... on InvalidInputError { message }"
        " ... on NotFoundError { message }"
        " ... on UnauthorizedError { message }"
        " ... on UnexpectedError { message }"
        " } }"
    )

    if a.dry_run:
        print("\n── dry-run · 보낼 mutation ──")
        print(mutation[:1400] + ("…" if len(mutation) > 1400 else ""))
        print(f"\n   (전체 {len(mutation)}자 · 실제 전송 안 함)")
        return

    res = gql(mutation).get("createPost") or {}
    kind = res.get("__typename")
    if kind != "PostActionSuccess":
        msg = res.get("message", "(메시지 없음)")
        if kind == "LimitReachedError":
            die(f"큐가 찼습니다 — {msg}\n"
                f"   🔴 무료 플랜은 **채널당 동시 대기 10개**다. 발행되면 자리가 돌아온다.\n"
                f"   → 이미 넣은 것부터 나가길 기다리거나, --draft 로 쌓아 두세요"
                f"(초안은 한도를 안 센다).")
        die(f"{kind}: {msg}")
    post = res.get("post") or {}
    print(f"   ✅ 적재 {post.get('id')} · status={post.get('status')} · dueAt={post.get('dueAt')}")


if __name__ == "__main__":
    main()
