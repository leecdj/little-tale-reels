#!/usr/bin/env python3
"""`data/episodes.json` — 편별 상태·예약·게시·지표를 **한 파일**로 내보낸다 (Aside(사용자가 쓰는 다른 AI 개발 환경 · 사람이 아님) 와의 계약 · 설계서 §3-7).

왜 (2026-10-16): 「뭐가 나갔고 뭐가 남았는지」의 답은 세 원장(편 폴더 · Buffer · data/insights)을 **대조해야** 나온다.
Aside 의 보기 화면과 다음 단계의 조종간이 같은 숫자를 읽으려면 그 대조 결과가 한 파일에 있어야 한다.

🔴 **파생물이다 — 원장이 아니다.** 세 시계(07:00·18:30·19:30)가 매번 다시 쓴다. main 에 커밋한다(Aside 는 로컬 파일을 읽는다).
🔴 **모르는 값은 null.** 0 이 아니다(절대룰 7).
🔴 **상태는 레포가 계산한 값 그대로** — Aside 는 다시 계산하지 않는다(Aside 답 9). 11단계(설계서 §3-1)를 Aside 의 다섯
   낱말(계획 · 제작 중 · 예약 · 발행 · 삭제)로 접는 표는 `fold_status()` 한 곳이다.
🔴 EP 번호는 **표시용**이다 — 겹친 편(EP.23 셋)도 각자 슬러그로 나간다. 조인 키는 슬러그 ← Buffer post_id ← shortcode.
🔴 Buffer 조회가 실패해도 **파일은 쓴다**(buffer 블록 null) — 아침 작업이 Buffer 때문에 멈추면 안 된다.

꼴:
  {"generated_at": "...+09:00", "episodes": [{"slug","ep","band","status","planned_at","buffer":{"post_id","status","channel_id"},
                                              "posted_at","permalink","cover","metrics":{"views","reach","saves","shares","follows",
                                              "profile_visits","skip_rate","measured_at"}}]}
사용법:
  python3 scripts/export-episodes.py [--out data/episodes.json] [--no-buffer] [--root <레포>]
"""
import argparse, datetime as dt, glob, importlib.util, json, os, re, sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
KST = dt.timezone(dt.timedelta(hours=9))
CHANNEL_KR = "BUFFER_CHANNEL_IG_KR"
MEASURED_AFTER_DAYS = 3
FOLDERS = ("output/drafts", "output/approved", "output/held")

_rb = importlib.util.spec_from_file_location("rb", os.path.join(HERE, "reconcile-buffer.py"))
rb = importlib.util.module_from_spec(_rb); _rb.loader.exec_module(rb)


# ── 상태 ─────────────────────────────────────────────────────────────────────
def folder_state(d):
    """편 폴더의 파일 증거로 11단계 중 하나 (설계서 §3-1). `.ship-check.ok` 는 `ops/runner.sh ship` 이 쓴다(P2) ·
    `.approved-script` 는 `approve-script.sh`. 🔴 `output/held/` 아래는 **held** — 넘긴 편이다(리뷰 #4 · 2026-10-16):
    거울이 이걸 scripted 로 되살리면 조종간 진행판에 다시 뜬다. 접으면 계획이고 진행판은 state 로 걸러낸다."""
    if os.path.basename(os.path.dirname(os.path.abspath(d))) == "held":
        return "held"
    if not os.path.isfile(os.path.join(d, "storyboard.json")):
        return "planned"
    if os.path.isfile(os.path.join(d, ".ship-check.ok")):
        return "ship-checked"
    if os.path.isfile(os.path.join(d, "reel.mp4")):
        return "baked"
    if glob.glob(os.path.join(d, "clips", "*.mp4")):
        return "clipping"
    if os.path.isfile(os.path.join(d, "scenes", ".approved")) and glob.glob(os.path.join(d, "scenes", "*.png")):
        return "pictures-approved"
    if glob.glob(os.path.join(d, "scenes", "*.png")):
        return "pictured"
    if os.path.isfile(os.path.join(d, ".approved-script")):     # 게이트 ① 기록 (approve-script.sh · P2)
        return "script-approved"
    return "scripted"


FOLD = {"planned": "계획", "scripted": "계획", "script-approved": "계획", "held": "계획",
        "pictured": "제작 중", "pictures-approved": "제작 중", "clipping": "제작 중", "baked": "제작 중",
        "ship-checked": "제작 중", "final-approved": "제작 중",
        "queued": "예약", "sent": "발행", "measured": "발행", "judged": "발행"}


def fold_status(state, ledger_status):
    # 🔴 리뷰 C1 (2026-10-16): 올렸다 지운 편(원장 gone)을 다시 큐에 넣으면 — --replace 가 만든 바로 그 경로 —
    #    Buffer 의 scheduled 가 원장의 gone 보다 새 사실이다. 거꾸로 읽으면 계약 파일이 「삭제」라 말하고 사람이
    #    또 올린다(EP.34 재현). sent 는 반대다: Buffer 는 영원히 sent 라 하지만 공개 조회가 지워졌다고 했으면(gone) 그게 맞다.
    if state == "queued":
        return "예약"
    if str(ledger_status or "").lower().startswith(("gone", "deleted")):
        return "삭제"
    return FOLD.get(state, "계획")


# ── 조각 읽기 ────────────────────────────────────────────────────────────────
def _kst(s):
    t = rb.parse_ts(s)
    return t.astimezone(KST).isoformat(timespec="seconds") if t else None


def _r2_urls(path):
    """{"이름": "https://…"} 를 이름순(cut1, cut2 …)으로 — 파일이 없거나 깨졌으면 []. https 가 아닌 값은 버린다."""
    try:
        d = json.load(open(path, encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        return []
    if not isinstance(d, dict):
        return []
    def _k(name):
        m = re.search(r"(\d+)", name)
        return (int(m.group(1)) if m else 10**6, name)
    return [v for k, v in sorted(d.items(), key=lambda kv: _k(kv[0])) if isinstance(v, str) and v.startswith("https://")]


def _ep_int(s):
    m = re.search(r"(\d+)", str(s or ""))
    return int(m.group(1)) if m else None


def _post_slug(post, qmap):
    if post.get("id") in qmap:
        return qmap[post["id"]]
    for a in post.get("assets") or []:
        m = re.search(r"r2\.dev/([^/]+)/", a.get("source") or "")
        if m:
            import urllib.parse
            return urllib.parse.unquote(m.group(1))
    return None


def _pick_post(posts):
    """편의 «지금» 글 — scheduled 가 있으면 그중 가장 이른 것, 없으면 마지막 sent."""
    sched = sorted((p for p in posts if p.get("status") == "scheduled"), key=lambda p: p.get("dueAt") or "")
    if sched:
        return sched[0]
    sent = sorted((p for p in posts if p.get("status") in ("sent", "sending")), key=lambda p: p.get("sentAt") or "")
    return sent[-1] if sent else (posts[-1] if posts else None)


def episode_row(root, slug, folder, meta, ledger, post, now):
    state = folder_state(folder) if folder else ("sent" if ledger else "planned")
    if post and post.get("status") == "scheduled":
        state = "queued"
    elif (post and post.get("status") in ("sent", "sending")) or (ledger and ledger.get("posted_at")):
        state = "sent"
        posted = rb.parse_ts((ledger or {}).get("posted_at") or (post or {}).get("sentAt"))
        if ledger and ledger.get("measured_at") and posted and now - posted >= dt.timedelta(days=MEASURED_AFTER_DAYS):
            state = "measured"
    cover, pictures, video, note = None, [], None, None
    if folder:
        pics = sorted(glob.glob(os.path.join(folder, "scenes", "cut1*.png")))
        if pics:
            cover = os.path.relpath(pics[0], root)
        # ADR-0753 D2 — 러너가 폴더에 적은 R2 공개 URL. 거울이 이걸 doc 에 싣고 /admin 이 https 만 그린다. 러너는 db 에 직접 안 쓴다.
        pictures = _r2_urls(os.path.join(folder, "scenes", ".r2-urls.json"))
        if pictures:
            cover = pictures[0]
        vids = _r2_urls(os.path.join(folder, ".r2-video.json"))
        video = vids[0] if vids else None
        np_ = os.path.join(folder, ".runner-note")
        if os.path.isfile(np_):
            try:
                note = open(np_, encoding="utf-8").read().strip() or None
            except OSError:
                note = None
    L = ledger or {}
    requeued = bool(post and post.get("status") == "scheduled")   # 다시 큐에 선 편 — 옛 판의 게시일·링크는 그 편의 것이 아니다 (C1)
    return {
        "slug": slug,
        "ep": _ep_int(meta.get("ep")),
        "band": meta.get("title"),
        "status": fold_status(state, L.get("status")),
        # 조종간이 쓰는 칸(Aside 는 모르는 칸을 무시한다 · P2): 11단계 상태 + 라벨 넷
        "state": "gone" if str(L.get("status") or "").startswith(("gone", "deleted")) and state != "queued" else state,
        "tv": meta.get("test_variable") or L.get("test_variable"), "hyp": meta.get("hypothesis") or L.get("hypothesis"),
        "ending": meta.get("ending") or L.get("ending"), "place": meta.get("place") or L.get("place"),
        "pictures": pictures, "video": video, "note": note,
        "hook_id": meta.get("hook_id"),      # P5 (ADR-0755 D2) — 첫마디 행(mkt_hooks.id) · 없으면 null
        "pictures_approved": bool(folder and os.path.isfile(os.path.join(folder, "scenes", ".approved"))),
        "planned_at": _kst(post.get("dueAt")) if requeued else None,
        "buffer": {"post_id": post["id"], "status": post.get("status"), "channel_id": CHANNEL_KR} if post else None,
        "posted_at": None if requeued else (L.get("posted_at") or (_kst(post.get("sentAt")) if post else None)),
        "permalink": None if requeued else (L.get("url") or (post or {}).get("externalLink")),
        "cover": cover,
        "metrics": {"views": L.get("views"), "reach": L.get("reach"), "saves": L.get("saves"), "shares": L.get("sends"),
                    "follows": L.get("follows"), "profile_visits": L.get("profile_visits"),
                    "skip_rate": L.get("skip_rate"), "measured_at": L.get("measured_at"),
                    "retention": L.get("retention"),    # {2s,5s,15s} % · 캡처(log-insight --ret*) · 없으면 null (P3)
                    "inflow": L.get("inflow"),          # 48시간 귀속(attribute-inflow.py) · 없으면 null (P3 D3)
                    "triangulation": L.get("triangulation")},   # 세 출처 대조(triangulate-metrics.py) · 없으면 null (P3 D4)
    }


def build(root, posts, now, slug_of=None):
    """편 폴더 ∪ 원장 → episodes. slug_of(post) 는 부르는 쪽의 매핑(수집기 MANUAL_MAP·캡션)이고, 없으면 로그·R2 키만 쓴다."""
    folders, metas = {}, {}
    for sub in FOLDERS:
        for p in glob.glob(os.path.join(root, sub, "*", "storyboard.json")):
            d = os.path.dirname(p); slug = os.path.basename(d)
            if slug in folders:
                continue
            try:
                metas[slug] = (json.load(open(p, encoding="utf-8")).get("meta") or {})
            except (json.JSONDecodeError, OSError):
                metas[slug] = {}
            folders[slug] = d
    ledger = {}
    for f in glob.glob(os.path.join(root, "data", "insights", "*.json")):
        slug = os.path.basename(f)[:-5]
        if slug.startswith("_"):
            continue
        try:
            ledger[slug] = json.load(open(f, encoding="utf-8"))
        except (json.JSONDecodeError, OSError):
            continue
    qmap = {r["post_id"]: r["slug"] for r in rb.load_queued(os.path.join(root, "output", "queued.log"))}
    by_slug = {}
    for p in posts or []:
        s = (slug_of(p) if slug_of else None) or _post_slug(p, qmap)
        if s:
            by_slug.setdefault(s, []).append(p)
    slugs = sorted(set(folders) | set(ledger))
    eps = [episode_row(root, s, folders.get(s), metas.get(s, {}), ledger.get(s), _pick_post(by_slug.get(s, [])), now) for s in slugs]
    # P3 (설계서 §3-9 D2·D5): 판정 원장 data/judgments/<slug>.json → episodes.json["judgments"] 전체 + 편마다 요약 한 칸 "judgment"
    judgments = []
    for jp in sorted(glob.glob(os.path.join(root, "data", "judgments", "*.json"))):
        try:
            judgments.append(json.load(open(jp, encoding="utf-8")))
        except (json.JSONDecodeError, OSError):
            continue
    by_slug = {j.get("slug"): j for j in judgments if j.get("slug")}
    for e in eps:
        j = by_slug.get(e["slug"])
        e["judgment"] = ({"verdict": j.get("verdict"), "gate": j.get("gate"), "value": j.get("value"), "baseline": j.get("baseline"),
                          "ci": j.get("ci"), "preregistered": (j.get("evidence") or {}).get("preregistered"), "judged_at": j.get("judged_at")}
                         if j else None)
    # P3 (설계서 §3-9 D5): 계정 블록 — _account.json 그대로(스냅샷 · 귀속 메모 · API 일별). Aside 는 모르는 칸을 무시한다. 없으면 null.
    account = None
    acc_p = os.path.join(root, "data", "insights", "_account.json")
    if os.path.isfile(acc_p):
        try:
            a = json.load(open(acc_p, encoding="utf-8"))
            account = {"snapshots": a.get("snapshots") or [], "follow_attribution": a.get("follow_attribution"),
                       "ig_api_daily": a.get("ig_api_daily") or {}, "updated_at": now.astimezone(KST).isoformat(timespec="seconds")}
        except (json.JSONDecodeError, OSError):
            account = None
    return {"generated_at": now.astimezone(KST).isoformat(timespec="seconds"), "buffer_read": posts is not None,
            "account": account, "judgments": judgments, "episodes": eps}


# ── 조종간 db 거울 (P2 Task 4) ───────────────────────────────────────────────
# 🔴 db 경로 세그먼트는 [A-Za-z0-9_-.~:@+] 만이라 한글 슬러그를 doc_id 로 못 쓴다 → sha1(slug)[:16]. 문서 안에 slug 를 둔다.
# 🔴 기존 문서는 update(병합)+if_version — set 으로 갈아끼우면 러너가 쓴 pictures·video·pictures_approved 가 지워진다.
BATCH_MAX = 50
# 🔴 리뷰 #2 (2026-10-16): Buffer 가 말해 주는 칸이다. Buffer 를 못 읽은 거울이 이 칸을 폴더 상태로 덮으면 queued 편이
#    ship-checked 로 되돌아가 조종간에 «적재» 버튼이 다시 서고, 그 적재는 --replace 없이 올라간다(EP.34 류 중복).
#    → 기존 문서(update)에서는 Buffer 를 읽었을 때만 이 칸을 쓴다. 새 문서(set)는 폴더 상태가 최선이라 그대로.
VOLATILE = ("state", "status", "buffer", "planned_at", "posted_at", "permalink")


def id16(slug):
    import hashlib
    return hashlib.sha1(slug.encode("utf-8")).hexdigest()[:16]


def db_batches(episodes, existing, buffer_ok=True, account=None, judgments=None):
    """episodes/{id16} 쓰기 묶음(50개씩). existing = {slug 또는 doc_id(id16) 또는 "collection/doc_id": version} (이미 있는 문서).
    buffer_ok=False(Buffer 를 못 읽음)면 update 의 data 에서 VOLATILE 을 뺀다 — 지표·라벨만 간다.
    account 가 있으면 `account/snapshots` 문서 하나, judgments 가 있으면 `judgments/{id16}` 문서들을 같은 묶음에 더한다(P3 · 키는 "collection/doc_id")."""
    writes = []
    def _extra(collection, doc_id, data):
        ver = existing.get(f"{collection}/{doc_id}")
        w = {"op": "update" if ver else "set", "collection": collection, "doc_id": doc_id, "data": dict(data)}
        if ver:
            w["if_version"] = int(ver)
        return w
    if account:
        writes.append(_extra("account", "snapshots", account))
    for j in (judgments or []):
        writes.append(_extra("judgments", id16(j["slug"]), j))
    for e in episodes:
        slug = e["slug"]; did = id16(slug)
        ver = existing.get(slug) or existing.get(did)
        if ver:
            data = dict(e) if buffer_ok else {k: v for k, v in e.items() if k not in VOLATILE}
            w = {"op": "update", "collection": "episodes", "doc_id": did, "data": data, "if_version": int(ver)}
        else:
            w = {"op": "set", "collection": "episodes", "doc_id": did, "data": dict(e)}
        writes.append(w)
    return [writes[i:i + BATCH_MAX] for i in range(0, len(writes), BATCH_MAX)]


def read_existing(path):
    """{slug 또는 doc_id: version}.
    🔴 리뷰 #1 (2026-10-16 실측): ArtifactData `list --out_dir` 는 문서 **본문만** 파일로 남기고 version 은 **도구 결과 글에만** 뜬다
    (`"<doc_id>"  N bytes  version V  "<path>"`). 그래서 러너는 결과 글에서 {doc_id: version} 을 긁어 **파일 하나**(versions.json)로
    넘긴다 — `path` 가 파일이면 그 지도다. 이게 없으면 모든 항목이 if_version 없는 set 이 되고 **배치 전체가 거절**돼 거울이 한 번도
    안 돈다(첫 적재 뒤 진행판·성과판이 영영 안 바뀐다). `path` 가 폴더면 옛 꼴(<dir>/episodes/<doc_id>.json 안에 version 이
    있을 때)도 받고, <dir>/versions.json 이 있으면 합친다."""
    out = {}

    def _take(m):
        for k, v in (m or {}).items():
            try:
                out[str(k)] = int(v)
            except (TypeError, ValueError):
                pass
    if os.path.isfile(path):
        try:
            _take(json.load(open(path, encoding="utf-8")))
        except (json.JSONDecodeError, OSError):
            pass
        return out
    listing_dir = path
    vj = os.path.join(listing_dir, "versions.json")
    if os.path.isfile(vj):
        try:
            _take(json.load(open(vj, encoding="utf-8")))
        except (json.JSONDecodeError, OSError):
            pass
    for p in glob.glob(os.path.join(listing_dir, "episodes", "*.json")):
        try:
            j = json.load(open(p, encoding="utf-8"))
        except (json.JSONDecodeError, OSError):
            continue
        body = j.get("data") if isinstance(j.get("data"), dict) else j
        slug = body.get("slug"); ver = j.get("version") or j.get("_version") or j.get("__version__")
        if slug and ver:
            out[slug] = int(ver)
    return out


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--out"); ap.add_argument("--no-buffer", action="store_true"); ap.add_argument("--root", default=ROOT)
    ap.add_argument("--db-batch", nargs=2, metavar=("VERSIONS_JSON_OR_LISTING_DIR", "OUT_PREFIX"),
                    help="조종간 db 거울용 ArtifactData batch 파일들(OUT_PREFIX-1.json …)을 함께 쓴다. 첫 인자는 {doc_id: version} 지도 파일(러너가 list 결과 글에서 긁은 것) 또는 listing 폴더")
    a = ap.parse_args()
    now = dt.datetime.now(KST)
    posts = None
    if not a.no_buffer:
        try:
            rb.cig.load_env()
            posts = rb.fetch_posts(CHANNEL_KR, ["scheduled", "sending", "sent"], cache_min=int(os.environ.get("LT_BUFFER_CACHE_MIN", "20")))
        except SystemExit:
            print("🔺 Buffer 조회를 못 했다(키 없음 또는 API 오류) — buffer 블록은 null 로 쓴다")
        except Exception as e:  # noqa: BLE001
            print(f"🔺 Buffer 조회 실패 — {str(e)[:120]} · buffer 블록은 null 로 쓴다")
    # 레포에서 돌 때는 수집기의 매핑(queued.log → R2 키 → MANUAL_MAP → 캡션 첫 줄)을 그대로 쓴다 — 손 업로드 판도 편에 붙는다
    slug_of = None
    if posts is not None and os.path.abspath(a.root) == os.path.abspath(ROOT):
        qm, caps = rb.cig.read_queued(), rb.cig.folder_captions()
        slug_of = lambda p: rb.cig.map_slug(p, qm, caps)[1]  # noqa: E731
    out = build(a.root, posts, now, slug_of=slug_of)
    path = a.out or os.path.join(a.root, "data", "episodes.json")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, indent=1); f.write("\n")
    from collections import Counter
    c = Counter(e["status"] for e in out["episodes"])
    print(f"✓ {os.path.relpath(path, a.root)} — 편 {len(out['episodes'])} · " + " · ".join(f"{k} {v}" for k, v in sorted(c.items()))
          + ("" if posts is not None else " · (Buffer 없이)"))
    if a.db_batch:
        listing, prefix = a.db_batch
        existing = read_existing(listing)
        files = []
        # 🔴 문서는 파일 하나씩(<prefix>-docs/<doc_id>.json) · writes 는 file_path 로 가리킨다 — ArtifactData batch 호출에
        #    50편의 본문을 대화에 붙여 넣지 않기 위해(항목당 한 줄).
        docs_dir = f"{prefix}-docs"; os.makedirs(docs_dir, exist_ok=True)
        for i, b in enumerate(db_batches(out["episodes"], existing, buffer_ok=posts is not None,
                                         account=out.get("account"), judgments=out.get("judgments")), 1):
            entries = []
            for w in b:
                # 🔴 러너 실측 2026-10-19: judgments 의 doc_id 가 episodes 와 같은 id16 이라 파일 이름이 충돌했다 → collection 을 앞에 붙인다
                fp = os.path.join(docs_dir, f"{w['collection']}-{w['doc_id']}.json")
                with open(fp, "w", encoding="utf-8") as f:
                    json.dump(w["data"], f, ensure_ascii=False)
                e = {k: v for k, v in w.items() if k != "data"}; e["file_path"] = os.path.abspath(fp)
                entries.append(e)
            p = f"{prefix}-{i}.json"
            with open(p, "w", encoding="utf-8") as f:
                json.dump({"writes": entries}, f, ensure_ascii=False)
            files.append(p)
        n_upd = sum(1 for f_ in files for w in json.load(open(f_, encoding="utf-8"))["writes"] if w["op"] == "update")
        print(f"✓ db 배치 {len(files)}개 — 기존 {n_upd} update · 새 {len(out['episodes']) - n_upd} set → {', '.join(files)}"
              + ("" if posts is not None else " · 🔺 Buffer 없이 — 기존 문서의 상태 칸(state·status·buffer·…)은 보존"))
    return 0


if __name__ == "__main__":
    sys.exit(main())
