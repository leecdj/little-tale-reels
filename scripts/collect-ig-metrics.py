#!/usr/bin/env python3
"""인스타 릴스 편별 실측을 Buffer API 에서 받아 성과 원장(data/insights/<슬러그>.json)에 적는다.

왜 (2026-09-14 · Content OS): 원장이 «사용자 스크린샷»으로만 채워져서 9편에 멈춰 있었다.
그런데 Buffer 의 `posts { metrics }` 가 인스타 공식 지표를 편마다 준다 —
views · reach · reactions(좋아요) · comments · shares · saves · engagementRate,
그리고 최근 편은 averageTimeWatched 까지. 사람이 캡처를 안 넣어도 원장이 자란다.

🔴 Buffer 가 «못 주는» 것 — 여기서 절대 지어내지 않는다 (절대룰 7):
  · `follows` — 필드는 있는데 전 편 0 이다(사용자가 +30 을 귀속한 편도 0). 미제공으로 보고
    **손 실측(스크린샷)만** 남긴다. 이 스크립트는 `follows` 를 덮어쓰지 않는다.
  · 프로필 방문 · 비팔로워 도달 · 시청 유지율 곡선 — 인스타 앱 캡처(«참여»·«타겟» 탭)뿐이다.
  · `comments` 는 2026-08-27 이전 편에서 1 = 우리 첫 댓글(ADR-0087 폐지 전)이다. 유기 댓글이 아니다.

🔴 «지금 공개된 편»만 원장의 대표값이 된다. 이 계정은 한 편을 여러 번 올리고 지웠다
(2026-09-14 실측: 38편 · 게시 시도 62 · 삭제 45). 그래서 편마다 `attempts[]` 에 시도 전부를
남기고, 최상위 숫자는 **살아 있는 판**(없으면 마지막 판)의 값이다. 생존 편향을 표에서 숨기지 않는다.

살아 있는가는 두 겹으로 본다:
  ① 휴리스틱 — Buffer 가 지표를 최근 3일 안에 갱신했거나 게시 3일 미만 (`status_basis: buffer-refresh`)
  ② `--verify` — 그 후보를 yt-dlp 로그아웃 조회로 확인 (`status_basis: public-fetch` · ADR-0045 공개 취득)

사용법:
  python3 scripts/collect-ig-metrics.py                 # 적재 (원장 갱신)
  python3 scripts/collect-ig-metrics.py --dry-run       # 표만 찍고 파일은 안 건드린다
  python3 scripts/collect-ig-metrics.py --verify        # 생존 후보를 공개 조회로 확정 (느림 · 편당 수 초)
  python3 scripts/collect-ig-metrics.py --duration      # 길이 없는 편은 에셋을 ffprobe 로 잰다

읽는 쪽: scripts/rank-performance.py · performance-planner · performance-analyst.
손으로 잰 값(스크린샷·구두)은 `hand` 블록과 `follows`·`density_kind` 에 남고 덮이지 않는다.
"""
import argparse, datetime as dt, glob, json, os, re, subprocess, sys, time, urllib.request

API = "https://api.buffer.com"
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LEDGER = os.path.join(ROOT, "data", "insights")
QUEUED = os.path.join(ROOT, "output", "queued.log")
ORG = "BUFFER_ORG_ID"
CHANNEL_KR = "BUFFER_CHANNEL_IG_KR"        # @littletale_official 인스타 (docs/ACCOUNTS.md)
PAGE, MAX_PAGES = 50, 20
FRESH_DAYS = 3
KST = dt.timezone(dt.timedelta(hours=9))

# Buffer UI 에서 사람이 직접 올린 판(S3 에셋 · 캡컷 손질본)은 queued.log 에도 R2 키에도 없다.
# 캡션 본문으로 확인해 손으로 잇는다 — 새 손 업로드가 생기면 이 표에 한 줄 는다.
MANUAL_MAP = {
    "DcS8mHsD-3O": "2026-08-16-미워", "DcLB0d_Aq72": "2026-08-16-미워", "DcLKlIACWk_": "2026-08-16-미워",
    "DcXcfGnCNP_": "2026-08-18-말안듣는게아니에요",
    "DcLgfOZAHvr": "2026-08-17-거짓말", "DcXsq5dgFU_": "2026-08-17-거짓말", "DcX7pvHCUfX": "2026-08-17-거짓말",
    "DcdSAVUFaL1": "2026-08-23-떼쓸때하는말5", "DcflHifjkR-": "2026-08-25-못하면어떡해",
    "Dcf8lzAEuWW": "2026-08-25-울컥하는순간",
    "DcqYFVmgZrU": "2026-08-26-이미읽고있어요4", "DctA1wQDf9n": "2026-08-26-이미읽고있어요4",
    "DcvFIU1iLWE": "2026-08-29-부부싸움", "DcvZbl9katT": "2026-08-29-부부싸움",
    "DdO1Xsdvd3C": "2026-09-15-그말이안나와",   # 09-13 판을 지우고 09-14 에 손으로 다시 올린 것
    # 🔴 계정 최고 편(조회 N)이 여기 없어서 원장에 **한 달 내내 안 붙어 있었다** (2026-09-19).
    #    캡션이 편의 caption.txt 와 한 글자 달라(「엄마 물 먹고싶어」 vs 「엄마, 물 먹고 싶어」)
    #    캡션 매칭이 빗나갔다. 주제 선정이 읽는 표(rank-performance)에서 1등이 통째로 빠졌다.
    "DdRNZZcvo63": "2026-09-18-물먹고싶어",
    # 2026-10-16 · 매핑 실패 셋을 닫는다 (설계서 P1-6). 셋 다 Buffer 화면에서 손으로 올린 판(S3/인스타 CDN 에셋)이다.
    #   · 그거언제사줘 — 캡션 첫 줄이 폴더와 **따옴표 글리프만** 다르다(”“ ↔ "") · 물먹고싶어와 같은 병
    #   · 엄마처럼해줘 · 안아줘다시 — 캡션 문구가 폴더보다 옛 판이지만 첫 줄의 **[EP.NN] 배지 + 제목 인용**이
    #     편을 가른다([EP.23]「엄마가 해줘」🍼 · [EP.18]「엄마가 안 보여」). 둘 다 09-30 에 나간 판이다.
    "Dd_Z2usvTtf": "2026-10-21-그거언제사줘",
    "Dd6yo0gP2YZ": "2026-10-15-엄마처럼해줘",
    "Dd6v-TMPCTH": "2026-10-18-안아줘다시",
}

# 편 폴더가 **없는** 게시물 — 파이프라인 밖에서 만들어 올렸다. 매핑 실패가 아니라 원장 밖이다.
OFF_PIPELINE = {
    "Dc-jWPXjD9K": "자존감 질문 릴스 (2026-09-07 · 편 폴더 없음 · [확인 필요])",
    # 🔴 사장님이 직접 올린 «퀴즈 릴스» 둘 — 우리 편이 아니다 (2026-09-30 확인).
    #    가르는 표시가 둘이다: ⓐ캡션에 편 서명(«— 🎬 Little Tale (@…) | 속마음»)이 없다
    #    ⓑ에셋이 `reel-<해시>.mp4` 가 아니라 인스타 CDN 블롭(`AQ…`)이다 — 앱에서 올렸다는 뜻.
    #    이 둘이 9/20~9/21 에 있어서 «일찍 나간 두 편»(ADR-0553)을 좇을 때 EP.25·26 이
    #    같이 나간 것으로 오해할 자리였다. 나간 게 아니다.
    "DdgdqB_v-VL": "퀴즈 릴스 「엄마 저리 가!라고 했을 때 나는?」 (2026-09-20 · 사장님 직접 게시)",
    "DdjUo86P448": "퀴즈 릴스 「[QUIZ] 영상 속 거짓말을 줄인 한마디는?」 (2026-09-21 · 사장님 직접 게시)",
    # 🔴 Aside(사용자가 쓰는 다른 AI 개발 환경 · 사람이 아님) 레인 — 정보 릴스(«🎁 부모님들을 위한 정보») · 밀리 판타지(«밀리네 자기 전 루틴»). 우리 편 폴더가 없고
    #    에셋이 Buffer S3 `*_transcoded.mp4` 다(Buffer 화면에서 직접 올린 판). 2026-10-16 Aside 답변으로 확인.
    "DeeOxp5DSbu": "Aside 정보 릴스 「미성년 자녀에게 준 돈」 (2026-10-14 · Aside 레인)",
    "Debp-RukQnC": "Aside 정보 릴스 「밤·주말에 아이가 아플 때, 응급」 (2026-10-13 · Aside 레인)",
    "DeZFEDvFRWa": "Aside 정보 릴스 「자녀장려금 못 받았다면」 (2026-10-12 · Aside 레인)",
    "DeWDkfGAtt9": "Aside 밀리 판타지 「밀리네 자기 전 루틴 🌙」 (2026-10-11 · Aside 레인)",
}


def die(m):
    print(f"❌ {m}", file=sys.stderr); sys.exit(1)


def load_env():
    p = os.path.join(ROOT, ".env")
    if os.path.exists(p):
        for line in open(p, encoding="utf-8"):
            line = line.strip()
            if line and not line.startswith("#") and "=" in line:
                k, v = line.split("=", 1)
                os.environ.setdefault(k.strip(), v.strip().strip('"').strip("'"))
    os.environ.get("BUFFER_API_KEY") or die(".env 에 BUFFER_API_KEY 가 없습니다")


def gql(q):
    r = urllib.request.Request(API, data=json.dumps({"query": q}).encode(),
                               headers={"Content-Type": "application/json",
                                        "Authorization": f"Bearer {os.environ['BUFFER_API_KEY']}"})
    try:
        body = json.loads(urllib.request.urlopen(r, timeout=60).read())
    except urllib.error.HTTPError as e:
        die(f"Buffer HTTP {e.code}: {(e.read() or b'')[:200]!r}")
    if body.get("errors"):
        die("GraphQL: " + body["errors"][0].get("message", "?"))
    return body["data"]


FIELDS = ("id status sentAt externalLink metricsUpdatedAt metrics { type value } text "
          "assets { type source }")


def fetch_sent(channel):
    nodes, after = [], None
    for _ in range(MAX_PAGES):
        a = f', after: "{after}"' if after else ""
        d = gql(f'{{ posts(first: {PAGE}{a}, input: {{ organizationId: "{ORG}", '
                f'filter: {{ channelIds: ["{channel}"], status: [sent] }} }}) '
                f'{{ pageInfo {{ hasNextPage endCursor }} edges {{ node {{ {FIELDS} }} }} }} }}')
        p = d["posts"]; nodes += [e["node"] for e in p["edges"]]
        if not p["pageInfo"]["hasNextPage"]:
            return nodes
        after = p["pageInfo"]["endCursor"]
    print(f"🔺 Buffer 쪽 수 상한({MAX_PAGES})에 닿았다 — 그 뒤 발행분은 못 봤다", file=sys.stderr)
    return nodes


# ── 매핑: Buffer 게시물 → 편 슬러그 ─────────────────────────────────────────
def read_queued():
    out = {}
    if os.path.exists(QUEUED):
        for line in open(QUEUED, encoding="utf-8"):
            parts = line.rstrip("\n").split("\t")
            if len(parts) >= 4:
                out[parts[3]] = parts[1]
    return out


def storyboard_labels():
    """편 폴더의 storyboard.json 에서 «편을 가르는 라벨»을 읽는다.

    🔴 SCORECARD 의 「판정의 전제는 측정이 아니라 라벨링이다」가 이 함수의 이유다 —
       숫자가 아무리 쌓여도 형식·화자·훅 문형이 원장에 없으면 편을 갈라 볼 수 없다.
       진실은 대본 한 곳이고 여기서는 **복사만** 한다.
    """
    out = {}
    for d in (glob.glob(os.path.join(ROOT, "output", "drafts", "*"))
              + glob.glob(os.path.join(ROOT, "output", "approved", "*"))):
        p = os.path.join(d, "storyboard.json")
        if not os.path.isfile(p):
            continue
        try:
            j = json.load(open(p, encoding="utf-8"))
        except (json.JSONDecodeError, OSError):
            continue
        m = j.get("meta") or {}
        cuts = j.get("cuts") or []
        out[os.path.basename(d)] = {
            "format": m.get("format"), "speaker": m.get("speaker"), "pillar": m.get("pillar"),
            "hook_type": m.get("hook_type"), "hook_formula": m.get("hookFormula"),
            "landing": m.get("landing"), "title": m.get("title"), "concept": m.get("concept"),
            # 🔴 **제목이 누구 편을 드는가** (ADR-0439 D5). defend-child · correct-parent · inform.
            #    실측 8편에서 팔/도달이 이 축으로 **겹치지 않게** 갈렸다 — 부모 편 최고(0.11%)가
            #    아이 편 최저(0.15%)보다 낮았다. 라벨이 없으면 다음 표본으로 재판정을 못 한다.
            "stance": m.get("stance"),
            # 🔴 **무대가 집 안이냐 집 밖이냐** (2026-09-29 · ADR-0532 D5 · SCORECARD C17).
            #    게시 26편 중 첫 장면이 집 밖인 편은 **둘**이었고 그중 하나가 조회·공유 1위다.
            #    라벨이 없으면 8편 2×2 를 돌려도 원장이 장소를 못 갈라서 사람이 손으로 센다.
            #    🔴 **불리언을 새로 만들지 않는다** — 「집 밖인가」를 낱말로 추측하면
            #    «병원 채혈실»·«할머니 댁»에서 조용히 틀린다. 표에 `place` 를 그대로 세우고
            #    가르는 것은 사람이 한다(표본이 8편이라 손으로 세도 된다).
            "place": m.get("place"),
            # 🔴 **편별 변수 넷** (2026-10-16 · Content OS Phase 1 의 빚). 대본엔 2026-09-15 부터 있었는데
            #    원장엔 0/63 이었다 — 수집기가 안 날라서 「어느 변수가 움직였나」(G5)를 원리적으로 못 물었다.
            #    `rank-performance.py --by test_variable` 이 이 칸을 읽는다.
            "test_variable": m.get("test_variable"), "role": m.get("role"),
            "hypothesis": m.get("hypothesis"), "ending": m.get("ending"),
            "cuts": len(cuts) or None,
            "cta_variant": (j.get("cta") or {}).get("variant"),
        }
    return out


def folder_captions():
    out = {}
    for d in glob.glob(os.path.join(ROOT, "output", "drafts", "*")) + glob.glob(os.path.join(ROOT, "output", "approved", "*")):
        cap = os.path.join(d, "caption.txt")
        if os.path.isfile(cap):
            first = open(cap, encoding="utf-8").readline()
            out[re.sub(r"\s+", "", first)[:24]] = os.path.basename(d)
    return out


def shortcode(link):
    m = re.search(r"/(?:reel|p)/([A-Za-z0-9_-]+)/?", link or "")
    return m.group(1) if m else None


def map_slug(node, queued, captions, manual=MANUAL_MAP):
    """queued.log(id) → R2 키의 슬러그 → 수동표 → 캡션 첫 줄 24자. (근거 · 슬러그) 를 돌려준다."""
    if node["id"] in queued:
        return "queued.log", queued[node["id"]]
    for a in node.get("assets") or []:
        m = re.search(r"r2\.dev/([^/]+)/", a.get("source") or "")
        if m:
            return "r2-key", urllib.request.unquote(m.group(1))
    sc = shortcode(node.get("externalLink"))
    if sc in manual:
        return "manual", manual[sc]
    key = re.sub(r"\s+", "", (node.get("text") or "").splitlines()[0] if node.get("text") else "")[:24]
    if key and key in captions:
        return "caption", captions[key]
    return None, None


# ── 상태·지표 ───────────────────────────────────────────────────────────────
def parse_ts(s):
    return dt.datetime.fromisoformat(s.replace("Z", "+00:00")).astimezone(KST) if s else None


def attempt_of(node, now):
    m = {x["type"]: x["value"] for x in (node.get("metrics") or [])}
    posted = parse_ts(node.get("sentAt")); upd = parse_ts(node.get("metricsUpdatedAt"))
    fresh = (upd and (now - upd).days < FRESH_DAYS) or (posted and (now - posted).days < FRESH_DAYS)
    return {
        "buffer_post_id": node["id"], "shortcode": shortcode(node.get("externalLink")),
        "url": node.get("externalLink"), "posted_at": posted.isoformat(timespec="minutes") if posted else None,
        "metrics_at": upd.isoformat(timespec="minutes") if upd else None,
        "status": "live?" if fresh else "gone", "status_basis": "buffer-refresh",
        "views": m.get("views"), "reach": m.get("reach"), "likes": m.get("reactions"),
        "comments": m.get("comments"), "sends": m.get("shares"), "saves": m.get("saves"),
        "avg_watch_sec": m.get("averageTimeWatched"), "eng_rate_buffer": m.get("engagementRate"),
        "asset": next((a.get("source") for a in (node.get("assets") or []) if a.get("source")), None),
    }


def verify_public(url, retry_wait=6):
    """로그아웃 공개 조회(ADR-0045). 산 게시물이면 True, 지워졌으면 False.

    🔴 **실패는 «지워짐»과 구분되지 않는다** (2026-09-14 실측). 인스타는 몇십 번 조회하면
       스로틀을 거는데, 그때 돌아오는 오류가 삭제된 게시물의 오류와 **같은 문장**이다
       (「Instagram sent an empty media response」). 첫 판은 그걸 그대로 믿어서
       **살아 있는 편(자라고하면 · 도달 N)을 «gone» 으로 적었다** — 같은 편이
       10분 전 조회에서는 성공했었다. 그래서 한 번 더 물어보고, 그래도 안 되면
       «못 봤다»를 «없다»로 바꾸지 않는다(부르는 쪽의 차단기가 받는다).
    """
    for attempt in (1, 2):
        r = subprocess.run(["yt-dlp", "--no-warnings", "--skip-download", "--ignore-no-formats-error",
                            "--dump-single-json", url], capture_output=True, text=True, timeout=90)
        if r.returncode == 0 and r.stdout.strip().startswith("{"):
            return True
        if attempt == 1:
            time.sleep(retry_wait)
    return False


def probe_duration(url):
    r = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", url],
                       capture_output=True, text=True, timeout=120)
    return round(float(r.stdout.strip()), 2) if r.stdout.strip() else None


HAND_KEYS = ("follows", "profile_visits", "density_kind", "posted_note", "duration_sec", "format", "speaker")


def merge(old, slug, attempts, now, labels=None):
    """원장 한 편을 갱신한다. 손 실측은 `hand` 로 보존하고 follows 는 절대 덮지 않는다."""
    old = dict(old or {})
    lab = labels or {}
    # 🔴 **살아 있는 판이 둘이면 «나중 판»이 그 편의 성적이다** (2026-09-19 실측).
    #    예전엔 `next(...)` 로 **첫 번째** live 를 잡았다 — 그말이안나와는 09-14 판(274)과
    #    09-19 판(599)이 둘 다 살아 있었는데 낡은 쪽이 최상위에 섰고, 실측(N)과
    #    6배 어긋난 채로 표에 올랐다. 지운 판은 `gone` 이 되므로 여기 걸리지 않는다.
    lives = [a for a in attempts if a["status"].startswith("live")]
    rep = max(lives, key=lambda a: a["posted_at"] or "") if lives else attempts[-1]
    hand = old.get("hand") or {}
    if old.get("measure_source") and "buffer" not in old["measure_source"] and "hand" not in old:
        hand = {k: old.get(k) for k in ("reach", "views", "likes", "comments", "sends", "saves",
                                        "avg_watch_sec", "follows", "measured_at", "measure_source") if old.get(k) is not None}
    rec = {
        "slug": slug, "kind": "reel",
        "status": rep["status"], "status_basis": rep["status_basis"],
        "shortcode": rep["shortcode"], "url": rep["url"], "buffer_post_id": rep["buffer_post_id"],
        "posted": (rep["posted_at"] or "")[:10] or old.get("posted"), "posted_at": rep["posted_at"],
        "posted_note": old.get("posted_note"),
        "measured_at": now.isoformat(timespec="minutes"), "measure_source": "buffer-api (Instagram 공식 지표 · Buffer 갱신 " + (rep["metrics_at"] or "?") + ")",
        # 라벨은 대본이 진실이다 — 있으면 대본 값이 이기고, 없으면 원장의 옛 값을 지킨다
        "format": lab.get("format") or old.get("format"),
        "speaker": lab.get("speaker") or old.get("speaker"),
        "pillar": lab.get("pillar") or old.get("pillar"),
        "hook_type": lab.get("hook_type") or old.get("hook_type"),
        "hook_formula": lab.get("hook_formula") or old.get("hook_formula"),
        "stance": lab.get("stance") or old.get("stance"),          # ADR-0439 D5
        "landing": lab.get("landing") or old.get("landing"),
        "cta_variant": lab.get("cta_variant") or old.get("cta_variant"),
        "test_variable": lab.get("test_variable") or old.get("test_variable"),   # 2026-10-16 · 변수 넷
        "role": lab.get("role") or old.get("role"),
        "hypothesis": lab.get("hypothesis") or old.get("hypothesis"),
        "ending": lab.get("ending") or old.get("ending"),
        "cuts": lab.get("cuts") or old.get("cuts"),
        "title": lab.get("title") or old.get("title"),
        "duration_sec": old.get("duration_sec") or rep.get("duration_sec"),
        "reach": rep["reach"], "views": rep["views"], "likes": rep["likes"], "comments": rep["comments"],
        "sends": rep["sends"], "saves": rep["saves"],
        "avg_watch_sec": rep["avg_watch_sec"] if rep["avg_watch_sec"] is not None else hand.get("avg_watch_sec"),
        "eng_rate_buffer": rep["eng_rate_buffer"],
        "profile_visits": old.get("profile_visits"),
        "follows": old.get("follows"),          # 🔴 Buffer 값이 아니다 — 손 실측만
        "density_kind": old.get("density_kind"),
        "hand": hand or None,
        "attempts": [{k: v for k, v in a.items() if k != "asset"} for a in attempts],
    }
    # 🔴 다른 손이 쓴 칸은 지키기만 한다 — `ig_api`(인스타 공식 API 블록 · collect-ig-insights.py) ·
    #    `follows_source`·`profile_visits_source`(«누가 적었나») · `skip_rate`. 여기서 안 지키면 아침 수집이
    #    매일 그 칸을 지운다(ADR-0575 의 «빈 칸 = 옛 설계» 와 같은 병).
    for k in ("views_prev", "follows_prev", "approx", "ig_api", "follows_source", "profile_visits_source", "skip_rate"):
        if k in old:
            rec[k] = old[k]
    return rec


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--verify", action="store_true", help="생존 후보를 yt-dlp 공개 조회로 확정")
    ap.add_argument("--duration", action="store_true", help="길이 없는 편은 에셋을 ffprobe 로 잰다")
    ap.add_argument("--recheck", action="store_true",
                    help="--verify 와 함께: 지난번 «live» 판정도 다시 묻는다 (편이 나중에 지워졌을 수 있다)")
    ap.add_argument("--channel", default=CHANNEL_KR)
    a = ap.parse_args()
    load_env()
    now = dt.datetime.now(KST)
    nodes = [n for n in fetch_sent(a.channel) if "/reel/" in (n.get("externalLink") or "")]
    queued, captions, labels = read_queued(), folder_captions(), storyboard_labels()
    by, unmapped = {}, []
    for n in nodes:
        how, slug = map_slug(n, queued, captions)
        att = attempt_of(n, now); att["mapped_by"] = how
        if not slug:
            unmapped.append(att); continue
        by.setdefault(slug, []).append(att)

    # ── 지난 판정 승계 ──────────────────────────────────────────────────────
    # 🔴 --verify 없이 다시 돌린다고 **이미 확인한 생존 판정을 지우지 않는다.** 안 그러면
    #    싼 실행이 비싼 지식을 덮어 원장이 매번 휴리스틱으로 되돌아간다.
    prev = {}
    for slug in by:
        p_old = os.path.join(LEDGER, f"{slug}.json")
        if os.path.exists(p_old):
            try:
                o = json.load(open(p_old, encoding="utf-8"))
            except (json.JSONDecodeError, OSError):
                continue
            for x in o.get("attempts") or []:
                if x.get("status_basis") == "public-fetch" and x.get("buffer_post_id"):
                    prev[x["buffer_post_id"]] = x["status"]
    carried = 0
    for atts in by.values():
        for att in atts:
            pv = prev.get(att["buffer_post_id"])
            if pv and not (a.recheck and pv == "live"):
                att["status"], att["status_basis"] = pv, "public-fetch"
                carried += 1

    # ── 생존 확정 (--verify) ────────────────────────────────────────────────
    # 🔴 차단기: 연속 실패가 BREAKER 번이면 «지워졌다»가 아니라 «스로틀»로 본다. 그 뒤로는
    #    확인을 멈추고 남은 편을 휴리스틱 값 그대로 둔다 — 못 본 것을 없다고 적지 않는다.
    BREAKER, run, tripped, probed = 4, [], False, 0
    for slug, atts in by.items():
        atts.sort(key=lambda x: x["posted_at"] or "")
    for slug, atts in by.items():
        for att in atts:
            if tripped or not (a.verify and att["status"] == "live?"):
                # 승계된 판정("live"/"gone" · public-fetch)은 다시 묻지 않는다.
                # 🔴 단 «산 편»은 나중에 지워질 수 있다 — --recheck 로 다시 묻는다.
                continue
            probed += 1
            if verify_public(att["url"]):
                att["status"], att["status_basis"] = "live", "public-fetch"
                run = []
            else:
                att["status"], att["status_basis"] = "gone", "public-fetch"
                run.append(att)
                if len(run) >= BREAKER:
                    tripped = True
                    for x in run:      # 차단 직전의 연속 실패는 판정이 아니다 — 되돌린다
                        x["status"], x["status_basis"] = "live?", "buffer-refresh"
                    print(f"🔺 공개 조회가 {BREAKER}번 연속 실패했습니다 — 삭제가 아니라 스로틀로 봅니다. "
                          f"그 {BREAKER}편과 남은 편은 Buffer 갱신일 휴리스틱(live?)으로 둡니다. "
                          f"잠시 뒤 --verify 를 다시 돌리세요.", file=sys.stderr)
    written = 0
    print(f"Buffer 발행 릴스 {len(nodes)}건 → 편 {len(by)} · 매핑 실패 {len(unmapped)}")
    print(f"{'슬러그':<30}{'시도':>3} {'상태':<6}{'조회':>6}{'도달':>6}{'❤':>3}{'공유':>4}{'저장':>4}  게시")
    for slug, atts in sorted(by.items(), key=lambda kv: kv[1][-1]["posted_at"] or ""):
        old_p = os.path.join(LEDGER, f"{slug}.json")
        old = json.load(open(old_p, encoding="utf-8")) if os.path.exists(old_p) else None
        rec = merge(old, slug, atts, now, labels.get(slug))
        if a.duration:
            # 🔴 길이는 «지금 올라가 있는 파일»을 잰다. 대본의 컷 합이나 옛 원장 값이 아니다 —
            #    사람이 캡컷으로 손질해 올린 판은 우리 합성본보다 짧다(거짓말: 원장 42.1 · 실물 38.6).
            src = next((x["asset"] for x in atts if x["status"].startswith("live") and x.get("asset")), None)
            if src:
                try:
                    d = probe_duration(src)
                    if d:
                        rec["duration_sec"], rec["duration_src"] = d, "published-asset"
                except Exception as e:
                    print(f"  🔺 {slug}: ffprobe 실패 — 옛 길이를 둡니다 ({e})", file=sys.stderr)
        c = lambda k, w: f"{rec[k]:>{w}}" if isinstance(rec.get(k), (int, float)) else f"{'—':>{w}}"
        print(f"{slug:<30}{len(atts):>3} {rec['status']:<6}{c('views',6)}{c('reach',6)}{c('likes',3)}{c('sends',4)}{c('saves',4)}  {rec['posted'] or '?'}")
        if not a.dry_run:
            os.makedirs(LEDGER, exist_ok=True)
            json.dump(rec, open(old_p, "w", encoding="utf-8"), ensure_ascii=False, indent=2)
            written += 1
    unmapped_big = []
    for u in unmapped:
        why = OFF_PIPELINE.get(u["shortcode"])
        if why:
            print(f"ⓘ 원장 밖 — {u['shortcode']} ({(u['posted_at'] or '')[:10]} · 조회 {u['views']}) : {why}")
        else:
            # 🔴 **«한 줄 경고로 찍히고 지나가는 자리»가 넉 달을 삼켰다** (2026-09-19 · ADR-0439).
            #    계정 최고 편(조회 N · 2위의 7.6배)이 여기 매번 찍혔고 매번 묻혔다 —
            #    스크롤 위쪽에 편 40줄이 있으니 사람 눈에 안 든다. 그래서 **크기로 가른다**:
            #    원장 상위권만 한 조회수가 안 붙어 있으면 그건 경고가 아니라 사고다.
            _live_v = sorted((x for x in (
                (json.load(open(_q, encoding="utf-8")).get("views")
                 for _q in glob.glob(os.path.join(LEDGER, "*.json"))
                 if not os.path.basename(_q).startswith("_"))) if isinstance(x, (int, float))), reverse=True)
            _big = bool(u["views"]) and bool(_live_v) and u["views"] >= (_live_v[min(4, len(_live_v) - 1)] or 0)
            print(f"{'🔴🔴 매핑 실패 — 이 게시물은 원장 상위권입니다' if _big else '🔺 매핑 실패'} — "
                  f"{u['shortcode']} ({(u['posted_at'] or '')[:10]} · 조회 {u['views']}) : "
                  f"편 폴더가 있으면 MANUAL_MAP 에, 없으면 OFF_PIPELINE 에 적어라")
            if _big:
                unmapped_big.append(u)
    if unmapped_big:
        # 마지막에 **한 번 더** 부른다 — 위 한 줄은 편 목록에 묻힌다.
        print()
        for u in unmapped_big:
            print(f"🔴🔴 {u['shortcode']} (조회 {u['views']}) 가 **원장에 안 붙어 있습니다** — "
                  f"주제 선정이 읽는 표에서 이 편이 통째로 빠집니다. MANUAL_MAP 에 한 줄 적으세요.")
        print()
    if carried:
        print(f"ⓘ 지난 공개 조회 판정 {carried}건 승계 (다시 묻기: --verify --recheck)")
    # 🔴 **Buffer 를 안 거친 편은 이 스크립트가 영영 못 본다** (2026-09-14 신설).
    #    사장님이 인스타 앱에서 직접 올리면 Buffer 에 게시물이 없고, 그러면 위 루프가 그 편을
    #    **한 번도 안 지나간다** — 원장 파일은 있는데 지표가 영원히 null 로 남고 아무도 안 터진다.
    #    (CLAUDE.md §9 «안 터지고 조용히 틀리는 자리»의 그 모양이다.)
    #    👉 매번 이름을 불러 준다. 고치는 길은 사람 캡처뿐이고, 그건 사람이 해야 안다.
    _pending = []
    for _f in sorted(glob.glob(os.path.join(LEDGER, "*.json"))):
        try:
            _r = json.load(open(_f, encoding="utf-8"))
        except (OSError, ValueError):
            continue
        if _r.get("slug") in by:
            continue                      # 이번에 Buffer 에서 본 편이면 위에서 갱신됐다
        if _r.get("buffer_post_id") or _r.get("views") is not None:
            continue                      # Buffer 가 아는 편이거나 이미 숫자가 있다
        _pending.append(_r.get("slug") or os.path.basename(_f)[:-5])
    if _pending:
        print(f"🔺 Buffer 밖 게시 {len(_pending)}편 — 이 스크립트로는 지표가 안 들어온다 "
              f"(인스타 앱 캡처로만): {' · '.join(_pending)}")
    print(f"\n{'(dry-run · 안 씀)' if a.dry_run else f'원장 {written}편 갱신'} · 살아 있음 {sum(1 for r in by.values() if r[-1]['status'].startswith('live') or any(x['status'].startswith('live') for x in r))}"
          f" · follows·프로필 방문·유지율 곡선은 여전히 사람 캡처다")


if __name__ == "__main__":
    main()
