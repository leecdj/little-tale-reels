#!/usr/bin/env python3
"""예약된 릴스의 **커버 제목만** 갈아끼운다 — 사람이 한 번 띄우면 끝까지 무인으로 돈다.

사용법:
    python3 scripts/retitle-queued.py                 # 드라이런 — 무엇을 할지만 보여준다
    python3 scripts/retitle-queued.py --yes           # 실제 실행
    nohup python3 scripts/retitle-queued.py --yes &   # 세션을 닫아도 계속 돈다

🔴 **왜 이 스크립트가 생겼나** (2026-09-06): 제목 6편을 승자축으로 고쳤는데
   (프로필 그리드 실측 — 상위 5편이 전부 「이유·속마음」축), 예약본은 옛 제목을 진 채였다.
   손으로 하면 편마다 ⓐ커버 렌더 ⓑ버퍼에서 mp4 받기 ⓒ머리 프레임 재기 ⓓ덮기 ⓔ교체 —
   다섯 단계 × 6편 = 30번이다. 한 번이라도 빠뜨리면 옛 제목이 그대로 나간다.

🔴 **다시 굽지 않는다.** 편 전체를 재합성하면 컷 길이·음성·전환이 전부 다시 계산되는데
   그건 사용자가 승인한 완성본이 아니다(원칙 `edit-master-not-pipeline`). 바뀌는 건
   머리 몇 프레임뿐이라 `swap-head-cover.sh` 로 **그 구간만** 덮는다. ADR-0260 ④ 가
   9편에 실제로 쓴 경로 그대로다(프레임 수·길이 불변, 오디오 무손질).

🔴 **원장이 아니라 버퍼에 묻는다** (ADR-0197 · ADR-0261 ⑤). `output/queued.log` 는
   갈린다 — 다른 워크트리에서 태어난 편이 안 밀려 있었고, 사용자가 Buffer 화면에서
   잡아 줬다. 그래서 대상은 **버퍼의 scheduled 전수**에서 고르고, 원장은 안 읽는다.
   페이지네이션도 끝까지 돈다(ADR-0263 — `first` 없이 물으면 최근 10건만 온다).

🔴 **조용히 틀리느니 건너뛴다.** 슬러그↔post 매칭은 캡션 대조로만 한다. 못 맞추면
   그 편은 **손대지 않고 보고**한다. 「대충 맞겠지」로 엉뚱한 편의 커버를 갈아끼우면
   되돌릴 수 없다(ADR-0260 이 남긴 실패 모드 그대로다).
"""
import argparse
import json
import os
import pathlib
import re
import shutil
import subprocess
import sys
import tempfile
import time
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent
BUFFER_API = "https://api.buffer.com"   # 🔴 루트다. `/2/graphql` 은 빈 응답을 준다(next-slot.py 실측)
UA = "little-tale-marketing/1.0"        # 🔴 R2 는 파이썬 기본 UA 에 403 을 준다 (download() 머리말)
PAGE = 100
MAX_PAGES = 40

# 이 실행이 손댈 편. 커버 방(output/covers/<슬러그>)이 있어야 한다 — 본편 폴더는
# 원본 장면 그림이 유실돼 통째로 못 돈다(ADR-0236). 커버만 거기서 굽는다.
TARGETS = [
    "2026-09-02-미워",
    "2026-09-02-아무렇지않은척",
    "2026-09-02-옆에서지켜볼때",
    "2026-09-02-비교당할때",
    "2026-08-29-부부싸움",
    "2026-09-02-자라고하면",
]


def log(msg, fh=None):
    line = f"[{time.strftime('%H:%M:%S')}] {msg}"
    print(line, flush=True)
    if fh:
        fh.write(line + "\n")
        fh.flush()


def load_env():
    """`.env` 는 **비어 있는 값만** 채운다 — 셸에서 준 값이 이긴다(publish-buffer.sh 와 같은 규칙)."""
    p = ROOT / ".env"
    if not p.exists() or os.environ.get("LT_IGNORE_ENV_FILE"):
        return
    for raw in p.read_text(encoding="utf-8").splitlines():
        raw = raw.strip()
        if not raw or raw.startswith("#") or "=" not in raw:
            continue
        k, v = raw.split("=", 1)
        k = k.strip()
        if not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*", k):
            continue
        v = v.strip().strip('"').strip("'")
        os.environ.setdefault(k, v)


def gql(query, key):
    req = urllib.request.Request(
        BUFFER_API, method="POST",
        data=json.dumps({"query": query}).encode(),
        headers={"Content-Type": "application/json", "Authorization": f"Bearer {key}"})
    with urllib.request.urlopen(req, timeout=30) as r:
        return json.loads(r.read().decode())


def download(url, dest):
    """R2 에서 파일을 받는다 — **User-Agent 를 반드시 준다.**

    🔴 `urlretrieve` 는 파이썬 기본 UA(`Python-urllib/x.y`)로 나가고 Cloudflare 는
       그걸 봇으로 보고 **403** 을 준다. 같은 URL·같은 시각에 curl 은 **206** 이다
       (2026-09-08 실측 — 예약 4편이 전부 여기서 떨어졌다. 렌더는 다 끝난 뒤라
       2분 30초짜리 커버 굽기 넷을 버렸다).
    🔴 **이 레포는 이미 이 함정을 알고 있었다** — `upload-r2.py:verify()` 가
       2026-08-19 에 같은 병을 앓고 머리말에 적어 뒀는데(「원인을 세 번 잘못 짚었다」)
       새 스크립트가 그 지식을 안 물려받았다. R2 를 파이썬으로 만지는 자리는
       **전부** UA 를 준다.
    """
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    with urllib.request.urlopen(req, timeout=180) as r, open(dest, "wb") as f:
        shutil.copyfileobj(r, f)


def fetch_scheduled(key, fh=None):
    """버퍼의 **예약된 게시물 전수**. 못 물으면 예외 — 조용한 빈 목록으로 안 떨어진다."""
    org = gql("query { account { organizations { id } } }", key)
    orgs = (((org.get("data") or {}).get("account") or {}).get("organizations") or [])
    if not orgs:
        raise RuntimeError("조직 ID 를 못 받았습니다 — BUFFER_API_KEY 를 확인하세요")
    oid = orgs[0]["id"]

    edges, after, pages = [], None, 0
    while True:
        a = ', after:"%s"' % after if after else ""
        res = gql(
            'query { posts(first:%d%s, input:{organizationId:"%s"}) '
            "{ pageInfo { hasNextPage endCursor } edges { node { id dueAt status text "
            "assets { __typename ... on VideoAsset { source } "
            "... on ImageAsset { source } } } } } }" % (PAGE, a, oid), key)
        if res.get("errors"):
            raise RuntimeError(f"posts 조회 실패: {res['errors']}")
        posts = ((res.get("data") or {}).get("posts") or {})
        edges += posts.get("edges") or []
        pages += 1
        info = posts.get("pageInfo") or {}
        if not info.get("hasNextPage"):
            break
        if pages >= MAX_PAGES:
            log(f"🔺 쪽 수 상한({MAX_PAGES}쪽·{len(edges)}건)에 닿아 끊었습니다 — "
                "그 뒤 예약분은 못 봅니다", fh)
            break
        after = info.get("endCursor")
        if not after:
            break

    out = []
    for e in edges:
        n = (e or {}).get("node") or {}
        if str(n.get("status") or "").lower() != "scheduled":
            continue
        out.append(n)
    return out


def norm(s):
    """캡션 대조용 정규화 — 공백·개행만 접는다. 글자는 안 건드린다."""
    return re.sub(r"\s+", "", s or "")


def match_posts(posts, fh=None):
    """슬러그 ↔ post 를 **캡션 대조로만** 맞춘다. 애매하면 안 맞춘 것으로 둔다.

    🔴 **캡션은 갈린다** (2026-09-06 실측 — 6편 중 5편이 여기서 떨어졌다).
       `sync-buffer.sh` 머리말이 이미 경고한 자리다: 「예약본이 폴더보다 앞서 있는
       경우가 있다 — 캡션을 다른 브랜치에서 고쳐 올렸거나, 첫 댓글을 사람이 지운
       경우다」. 실제로 본 체크아웃에 `caption.txt` 미커밋 변경이 쌓여 있었고,
       버퍼에는 **그 판**이 올라가 있는데 워크트리는 **커밋된 옛 판**을 읽었다.
       👉 그래서 «파일 전체 앞 60자» 하나로 보면 못 맞춘다. **줄 단위로** 본다 —
       캡션의 어느 한 줄이 예약본 안에 그대로 있으면 그 편이다. 머리말·꼬리말이
       바뀌어도 본문 한 줄은 살아남는다.
    🔴 **조각은 «이 편에만 있는 줄»이어야 한다** (짝 시험이 잡아 준 결함, 2026-09-06).
       처음엔 「예약분 중 한 건에만 걸리면 채택」으로 썼는데, 그러면 예약분이 한 건일 때
       CTA·서명처럼 **전 편이 공유하는 줄도 «유일»해 보인다** — 시험에서 6편이 전부
       같은 post 에 매칭됐다. 유일성은 버퍼 쪽만이 아니라 **우리 편들 사이에서도**
       따져야 한다. 그래서 다른 대상 편의 캡션에 있는 조각은 먼저 버린다.
       남는 것이 그 편의 지문이다.
    """
    caps = {}
    for s in TARGETS:
        p = ROOT / "output" / "drafts" / s / "caption.txt"
        if p.exists():
            caps[s] = p.read_text(encoding="utf-8")

    pairs, unmatched = [], []
    for slug in TARGETS:
        cover_dir = ROOT / "output" / "covers" / slug
        if slug not in caps:
            unmatched.append((slug, "caption.txt 가 없다"))
            continue
        if not cover_dir.is_dir():
            unmatched.append((slug, "커버 방(output/covers/) 이 없다"))
            continue
        raw = caps[slug]
        if len(norm(raw)) < 20:
            unmatched.append((slug, "캡션이 너무 짧아 대조 못 함"))
            continue

        # 후보 조각: ① 파일 전체 앞 60자 ② 12자 이상인 각 줄. 긴 것부터 본다 —
        # 길수록 남과 겹칠 확률이 낮다.
        probes = [norm(raw)[:60]]
        probes += sorted((norm(l) for l in raw.splitlines() if len(norm(l)) >= 12),
                         key=len, reverse=True)

        # 🔴 다른 대상 편에도 있는 조각은 **증거가 아니다** — 먼저 버린다.
        others = norm("\n".join(v for k, v in caps.items() if k != slug))
        probes = [pr for pr in probes if pr and pr not in others]
        if not probes:
            unmatched.append((slug, "이 편에만 있는 문구가 없다 — 캡션이 전부 공용이다"))
            continue

        hit = None
        for pr in probes:
            found = [p for p in posts if pr in norm(p.get("text"))]
            if len(found) == 1:
                hit = found[0]
                break
            # 여러 건에 걸리면 그 조각도 증거가 못 된다 — 다음 조각으로.
        if hit:
            pairs.append((slug, hit))
        else:
            unmatched.append((slug, "예약분에서 이 편을 못 찾았다 "
                                    "(이미 발행됐거나 캡션이 통째로 갈렸다)"))
    return pairs, unmatched


def show_queue(posts, fh=None):
    """버퍼 예약분을 **사람이 읽게** 찍는다 — 매칭이 어긋났을 때 눈으로 대조하는 자리."""
    log(f"── 버퍼 예약분 {len(posts)}건 ──", fh)
    for p in sorted(posts, key=lambda x: str(x.get("dueAt") or "")):
        kinds = {a.get("__typename") for a in (p.get("assets") or [])}
        kind = "영상" if "VideoAsset" in kinds else ("이미지" if kinds else "없음")
        head = " / ".join(l.strip() for l in (p.get("text") or "").splitlines()
                          if l.strip())[:52]
        log(f"   {str(p.get('dueAt'))[:16]}  {kind:3s}  {p.get('id')}  {head}", fh)


def run(cmd, fh=None, **kw):
    """헬퍼를 부르고 **출력은 관대하게 읽는다.**

    🔴 `text=True` 로 받으면 헬퍼가 뱉은 바이트 하나가 깨졌을 때 `UnicodeDecodeError` 가
       터지면서 **헬퍼의 진짜 실패 메시지를 통째로 삼킨다.** 2026-09-08 실측 —
       `sync-buffer.sh` 가 「i<0xEB>: unbound variable」로 죽었는데 이 함수가 보여준 건
       「'utf-8' codec can't decode byte 0xeb」였고, 그래서 실패 자리를 R2·네트워크로
       세 번 잘못 짚었다. 진단이 틀리면 엉뚱한 데를 고친다(`upload-r2.py:verify()` 가
       2026-08-19 에 적어 둔 그 교훈이다).
    """
    log("  $ " + " ".join(str(c) for c in cmd), fh)
    r = subprocess.run(cmd, cwd=ROOT, capture_output=True, **kw)
    r = subprocess.CompletedProcess(
        r.args, r.returncode,
        (r.stdout or b"").decode("utf-8", "replace"),
        (r.stderr or b"").decode("utf-8", "replace"))
    if r.returncode != 0:
        tail = (r.stderr or r.stdout or "").strip().splitlines()[-6:]
        raise RuntimeError(f"실패({r.returncode}): " + " / ".join(tail))
    return r.stdout


def head_frames(mp4, fh=None):
    """머리 정지 구간이 몇 프레임인가 — 커버 길이는 **편마다 다르다**(ADR-0260 배운 것 2)."""
    out = run([str(ROOT / "scripts" / "swap-head-cover.sh"), "--measure", str(mp4)], fh)
    m = re.search(r"=\s*(\d+)\s*프레임", out)
    if not m:
        raise RuntimeError(f"머리 프레임 수를 못 읽었습니다: {out.strip()[:200]}")
    n = int(m.group(1))
    if n <= 0:
        raise RuntimeError("머리 정지 구간이 0 프레임 — 커버가 없는 편이다")
    return n


def process(slug, post, dry, fh):
    cover_dir = ROOT / "output" / "covers" / slug
    pid = post["id"]
    src_url = next((a.get("source") for a in (post.get("assets") or [])
                    if a.get("__typename") == "VideoAsset" and a.get("source")), None)
    title = json.loads((cover_dir / "storyboard.json").read_text(encoding="utf-8"))["meta"]["title"]

    log(f"▶ {slug}  post={pid}  due={post.get('dueAt')}", fh)
    log(f"   제목 → {title}", fh)
    if not src_url:
        raise RuntimeError("예약본에 VideoAsset 이 없다 — 캐러셀이거나 미디어가 비었다")
    if dry:
        log("   (드라이런 — 여기까지)", fh)
        return "dry"

    # ① 커버만 다시 굽는다. 편 전체를 재합성하지 않는다.
    run([str(ROOT / "scripts" / "render-reel-frames.sh"), str(cover_dir)], fh)
    cover_png = cover_dir / "frames" / "f-cover.png"
    if not cover_png.exists():
        raise RuntimeError(f"커버 프레임이 안 나왔다: {cover_png}")

    # ② 지금 버퍼에 걸려 있는 **그 파일**을 받는다 — 로컬 마스터가 아니다.
    #    (부부싸움은 사용자가 CapCut 에서 손본 판이다 — ADR-0210 이 남긴 함정.)
    work = pathlib.Path(tempfile.mkdtemp(prefix=f"lt-retitle-{os.getpid()}-"))
    try:
        cur_mp4 = work / "cur.mp4"
        log(f"   ↓ {src_url[:70]}…", fh)
        download(src_url, cur_mp4)

        n = head_frames(cur_mp4, fh)
        log(f"   머리 정지 구간 = {n} 프레임", fh)

        out_mp4 = work / "new.mp4"
        run([str(ROOT / "scripts" / "swap-head-cover.sh"),
             str(cur_mp4), str(cover_png), str(n), str(out_mp4)], fh)

        # ③ sync-buffer 는 «폴더에 reel.mp4 가 있으면 그걸 올린다».
        shutil.copy2(out_mp4, cover_dir / "reel.mp4")

        # ④ 미디어만 갈고 문안·예약 시각·첫 댓글은 예약본 것을 그대로 되돌려 보낸다.
        out = run([str(ROOT / "scripts" / "sync-buffer.sh"), pid, str(cover_dir), "--media-only"], fh)
        # 🔴 **재실행은 수렴해야 한다.** R2 키에 내용 sha 가 들어가므로, 이미 같은 커버가
        #    올라가 있으면 `sync-buffer` 가 「이미 같습니다」로 아무것도 안 보낸다. 그때
        #    아래 ⑤ 는 URL 이 안 바뀐 걸 보고 **거짓 실패**를 낸다 — 앞 실행이 중간에
        #    넘어져 손으로 이어 붙인 뒤 다시 부르는 자리가 정확히 이 경우다
        #    (2026-09-08 실측: 4편 중 1편이 먼저 성공해 있었다). 「안 바꿨다」와
        #    「이미 그 상태다」는 다르다.
        if "이미 같습니다" in out:
            log("   ✅ 이미 새 커버입니다 (내용이 같아 안 보냈습니다)", fh)
            return "same"
    finally:
        shutil.rmtree(work, ignore_errors=True)

    # ⑤ 되읽어 에셋이 실제로 바뀌었는지 본다 — 「보냈다」가 아니라 「바뀌었다」를 확인한다.
    after = gql('query { post(input:{id:"%s"}) { assets { __typename '
                "... on VideoAsset { source } } } }" % pid, os.environ["BUFFER_API_KEY"])
    new_url = next((a.get("source") for a in
                    (((after.get("data") or {}).get("post") or {}).get("assets") or [])
                    if a.get("source")), "")
    if new_url == src_url:
        raise RuntimeError("에셋 URL 이 그대로다 — 교체가 안 먹었다")
    log(f"   ✅ 에셋 교체됨 {src_url[-12:]} → {new_url[-12:]}", fh)
    return "done"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--yes", action="store_true", help="실제로 실행한다 (없으면 드라이런)")
    ap.add_argument("--list", action="store_true",
                    help="버퍼 예약분을 찍고 끝낸다 (매칭이 어긋났을 때 눈으로 대조)")
    ap.add_argument("--log", default="output/covers/제목교체-실행기록.log")
    args = ap.parse_args()

    load_env()
    key = os.environ.get("BUFFER_API_KEY", "").strip()

    logp = ROOT / args.log
    logp.parent.mkdir(parents=True, exist_ok=True)
    with open(logp, "a", encoding="utf-8") as fh:
        fh.write(f"\n===== {time.strftime('%Y-%m-%d %H:%M:%S')} "
                 f"({'실행' if args.yes else '드라이런'}) =====\n")

        # 🔴 다른 세션의 정지 신호를 먼저 본다 (CLAUDE.md §10).
        h = subprocess.run([str(ROOT / "scripts" / "halt.sh"), "check", "publish"],
                           cwd=ROOT, capture_output=True, text=True)
        if h.returncode != 0:
            log("❌ 정지 신호가 걸려 있습니다 (scripts/halt.sh) — 해제 후 다시 부르세요", fh)
            return 3
        if not key:
            log("❌ BUFFER_API_KEY 가 없습니다 (.env 또는 환경변수) — 아무것도 안 했습니다", fh)
            return 2

        try:
            posts = fetch_scheduled(key, fh)
        except Exception as e:
            log(f"❌ 버퍼 예약분을 못 받았습니다: {e}", fh)
            return 2
        log(f"버퍼 예약분 {len(posts)}건 (원장이 아니라 버퍼에 물었습니다)", fh)
        if args.list:
            show_queue(posts, fh)
            return 0

        pairs, unmatched = match_posts(posts, fh)
        for slug, why in unmatched:
            log(f"⏭️  {slug} — 건너뜁니다: {why}", fh)
        if not pairs:
            log("처리할 편이 없습니다.", fh)
            return 0
        log(f"대상 {len(pairs)}편: " + ", ".join(s for s, _ in pairs), fh)

        ok, fail = [], []
        for slug, post in pairs:
            try:
                process(slug, post, dry=not args.yes, fh=fh)
                ok.append(slug)
            except Exception as e:
                # 한 편이 넘어져도 나머지는 간다. 실패는 반드시 남긴다.
                log(f"❌ {slug} 실패: {e}", fh)
                fail.append((slug, str(e)))

        log("─" * 56, fh)
        log(f"완료 {len(ok)} · 실패 {len(fail)} · 건너뜀 {len(unmatched)}", fh)
        for slug, why in fail:
            log(f"   ❌ {slug}: {why}", fh)
        if not args.yes:
            log("드라이런이었습니다. 실제로 바꾸려면 --yes 를 붙이세요.", fh)
        return 1 if fail else 0


if __name__ == "__main__":
    sys.exit(main())
