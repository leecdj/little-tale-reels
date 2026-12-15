#!/usr/bin/env python3
"""로그 ↔ Buffer 대조기 — **우리 적재 로그는 증인이 아니다.** Buffer 글 상태로 편의 자리를 다시 센다.

왜 (2026-10-16 · EP.34 「아빠죽어」): 적재 로그(`output/queued.log`)는 같은 편 글 둘을 「10-17 19:00
예약」으로 적어 두었는데, Buffer 에선 둘 다 **10-16 14:14 · 14:45 에 `sent`**(`sharedNow: true` —
사람이 «지금 공유»를 누른 것)였다. `next-slot.py` 는 Buffer 를 물어 「10-17 은 빈 자리」라 했고 로그는
「찬 자리」라 했다 — 두 원장이 다른 답을 하는 것이 「뭐가 나갔고 뭐가 남았는지 안 잡힌다」의 실체다.
근거·설계: docs/superpowers/specs/2026-10-16-reel-ops-performance-os-design.md §2-3 · §3-1 · §3-3.

🔴 **이 스크립트는 Buffer 에 아무것도 쓰지 않는다.** 읽고, 대조하고, 말한다. Buffer 를 바꾸는 자리는
   `publish-buffer.sh --replace` 하나뿐이다(설계서 §3-0 원칙 4).
🔴 Buffer 클라이언트·매핑은 `collect-ig-metrics.py` 의 것을 **그대로 불러 쓴다**(gql · map_slug ·
   read_queued · folder_captions · shortcode). 같은 코드를 두 번 두지 않는다.

발견(kind) — 설계서 §3-3 의 세 시계가 쓴다:
  duplicate        같은 슬러그가 scheduled/sending/sent 둘 이상            🔴 red
  unexpected_sent  sent 인데 sharedNow 이거나 로그 예약보다 10분 넘게 이르게 나갔거나,
                   로그에 없는 글이 오늘 슬롯(19:00 KST) 밖 시각에 나갔다    🔴 red
  slot_mismatch    scheduled 인데 Buffer dueAt ≠ 로그 due_at                 🔺 yellow
  missing          로그엔 있는데(최근 7일~미래) Buffer 에 없다               🔺 yellow
  unknown_slot     scheduled 인데 dueAt 이 비어 있다                         🔺 yellow
  today_slot       (--preflight) 오늘 19:00 KST 에 scheduled 가 정확히 1편이 아니다  🔴 red
  not_sent         (--postflight) 오늘 19:00 글이 아직 sent 가 아니다        🔴 red
draft 는 세지 않는다 — Aside(사용자가 쓰는 다른 AI 개발 환경 · 사람이 아님) 레인의 초안이다.

사용법:
  python3 scripts/reconcile-buffer.py                    # 전체 대조 표
  python3 scripts/reconcile-buffer.py --preflight        # 18:30 시계
  python3 scripts/reconcile-buffer.py --postflight --write-posted   # 19:30 시계 · sent 를 posted.log 에(멱등)
  ... --notify                                            # red 가 있으면 send-telegram.sh --text 한 통
  ... --json                                              # 기계용
  ... --now 2026-10-16T19:30:00+09:00 --channel <id>      # «지금»·채널 주입
종료코드: 0 red 없음 · 1 red 있음 · 2 Buffer 조회 실패
"""
import argparse, datetime as dt, importlib.util, json, os, re, subprocess, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
KST = dt.timezone(dt.timedelta(hours=9))
REEL_SLOT_HOUR = 19          # 릴스 매일 19:00 KST (ADR-0604)
TOL_SEC = 10 * 60            # 자리 허용 오차
MISSING_LOOKBACK_DAYS = 7    # 이보다 옛 것은 «없음»·«이르게 나감»으로 세지 않는다 — 옛 삭제 판이 전부 걸려 소음이 된다
DUP_WINDOW_SEC = 48 * 3600   # 같은 편 글 둘이 이 안에 붙어 있으면 중복이다 (EP.34 는 31분)
ACTIVE = ("scheduled", "sending", "sent")
KIND_KO = {"duplicate": "같은 편 둘", "unexpected_sent": "예정 없던 발행", "slot_mismatch": "자리 어긋남",
           "missing": "Buffer 에 없음", "unknown_slot": "자리 모름", "today_slot": "오늘 19:00 자리",
           "not_sent": "아직 안 나감"}

_spec = importlib.util.spec_from_file_location("cig", os.path.join(ROOT, "scripts", "collect-ig-metrics.py"))
cig = importlib.util.module_from_spec(_spec); _spec.loader.exec_module(cig)

POST_FIELDS = "id status dueAt sentAt createdAt updatedAt sharedNow externalLink text assets { type source }"


# ── 읽기 ────────────────────────────────────────────────────────────────────
def parse_ts(s):
    """ISO8601(Z 허용) → aware datetime. 비어 있으면 None."""
    if not s:
        return None
    try:
        return dt.datetime.fromisoformat(str(s).replace("Z", "+00:00"))
    except ValueError:
        return None


def load_queued(path):
    """queued.log 5열 → 행 목록. 4열 옛 줄은 due_at=None(자리를 모르는 줄 · next-slot.py 와 같은 규칙)."""
    out = []
    if not os.path.exists(path):
        return out
    for line in open(path, encoding="utf-8"):
        line = line.rstrip("\n")
        if not line.strip() or line.startswith("#"):
            continue
        p = line.split("\t")
        if len(p) < 4:
            continue
        out.append({"logged_at": p[0], "slug": p[1], "kind": p[2], "post_id": p[3],
                    "due_at": p[4] if len(p) >= 5 and p[4] and p[4] != "-" else None})
    return out


# 🔴 2026-10-19 실측: Buffer GraphQL 이 HTTP 429(RATE_LIMIT_EXCEEDED · window 24h). 러너가 실행마다 export + reconcile 로 **두 번**
#    치고, 5분 주기로 돌던 동안 한도를 소진했다. → 글 목록을 `data/.cache/` 에 적고 `cache_min` 안이면 다시 안 친다(실행당 한 번).
#    한도에 걸리면(예외) 24시간 안의 캐시가 있으면 그걸로 간다(🔺 표시) — 거울이 멈추는 것보다 20분 낡은 것이 낫다.
#    🔴 기본은 **캐시 없음**(cache_min=None) — 적재·슬롯 같은 «지금» 판정은 그대로 신선하다. 거울·대조만 켠다.
CACHE_DIR = os.path.join(ROOT, "data", ".cache")
CACHE_FALLBACK_H = 24


def _cache_path(channel_id, statuses, root=None):
    key = f"buffer-posts-{channel_id}-{'-'.join(sorted(statuses))}.json"
    return os.path.join(root or CACHE_DIR, key)


def cache_get(path, max_min, now=None):
    """max_min 분 안의 캐시면 nodes, 아니면 None."""
    try:
        c = json.load(open(path, encoding="utf-8"))
        at = parse_ts(c.get("fetched_at"))
    except (OSError, json.JSONDecodeError, ValueError):
        return None
    if not at or max_min is None:
        return None
    age = ((now or dt.datetime.now(KST)) - at).total_seconds() / 60.0
    return c.get("nodes") if 0 <= age <= max_min else None


def cache_put(path, nodes, now=None):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        json.dump({"fetched_at": (now or dt.datetime.now(KST)).isoformat(timespec="seconds"), "nodes": nodes}, f, ensure_ascii=False)


def fetch_posts(channel_id, statuses, cache_min=None, cache_dir=None, now=None):
    """Buffer 글 전부(상태 목록) — 쪽수 끝까지. 읽기만 한다. cache_min 이 있으면 그 안의 캐시를 쓰고, 한도(예외)면 24h 캐시로 폴백."""
    cp = _cache_path(channel_id, statuses, cache_dir)
    if cache_min is not None:
        hit = cache_get(cp, cache_min, now)
        if hit is not None:
            return hit
    try:
        nodes = _fetch_posts_live(channel_id, statuses)
    except (Exception, SystemExit) as e:  # noqa: BLE001 — 429 등 · 🔴 collect-ig-metrics.die() 는 sys.exit(1)=SystemExit(BaseException)라 Exception 으로는 못 잡는다(리뷰 I1)
        if cache_min is not None:
            old = cache_get(cp, CACHE_FALLBACK_H * 60, now)
            if old is not None:
                print(f"🔺 Buffer 를 못 읽어({str(e)[:60]}) {CACHE_FALLBACK_H}h 안의 캐시로 간다 — 상태가 최대 그만큼 낡을 수 있다")
                return old
        raise
    if cache_min is not None:
        cache_put(cp, nodes, now)
    return nodes


def _fetch_posts_live(channel_id, statuses):
    nodes, after = [], None
    for _ in range(cig.MAX_PAGES):
        a = f', after: "{after}"' if after else ""
        st = ", ".join(statuses)
        d = cig.gql(f'{{ posts(first: {cig.PAGE}{a}, input: {{ organizationId: "{cig.ORG}", '
                    f'filter: {{ channelIds: ["{channel_id}"], status: [{st}] }} }}) '
                    f'{{ pageInfo {{ hasNextPage endCursor }} edges {{ node {{ {POST_FIELDS} }} }} }} }}')
        p = d["posts"]; nodes += [e["node"] for e in p["edges"]]
        if not p["pageInfo"]["hasNextPage"]:
            break
        after = p["pageInfo"]["endCursor"]
    return nodes


# ── 대조 (순수 함수) ─────────────────────────────────────────────────────────
def _finding(kind, level, slug, post_id, detail):
    return {"kind": kind, "level": level, "slug": slug, "post_id": post_id, "detail": detail}


def _fmt(t):
    return t.astimezone(KST).strftime("%m-%d %H:%M") if t else "?"


def _today_slot(now):
    d = now.astimezone(KST)
    return d.replace(hour=REEL_SLOT_HOUR, minute=0, second=0, microsecond=0)


def _near(t, target):
    return t is not None and abs((t - target).total_seconds()) <= TOL_SEC


def reconcile(queued, posts, now, slug_of, mode="full"):
    """로그 행 + Buffer 글 → 발견 목록. mode: full | preflight | postflight."""
    findings = []
    logged = {r["post_id"]: r for r in queued}
    by_id = {p["id"]: p for p in posts}
    active = [p for p in posts if p.get("status") in ACTIVE]
    today_slot = _today_slot(now)
    today = now.astimezone(KST).date()

    def slug(p):
        return slug_of(p) or (logged.get(p["id"]) or {}).get("slug")

    # 같은 편 글 둘
    groups = {}
    for p in active:
        s = slug(p)
        if s:
            groups.setdefault(s, []).append(p)
    # 🔴 «지금 상태»만 본다 — 옛 재업로드(지운 판 → 다시 올린 판)는 sent 둘이지만 사고가 아니다.
    #    그건 원장 attempts[] 의 몫이다(실측: 전 편으로 세면 155건이 뜬다). 사고는 둘이다:
    #    ① 같은 편이 scheduled 둘 이상(같은 편이 두 번 나갈 예정) ② 같은 편 글 둘이 48시간 안에
    #    서로 붙어 있다(EP.34 — 31분 간격으로 둘 다 sent · 옛 글을 안 지우고 새로 올린 자리).
    for s, ps in groups.items():
        if len(ps) < 2:
            continue
        n_sched = sum(1 for p in ps if p.get("status") == "scheduled")
        times = sorted(t for t in (parse_ts(p.get("sentAt") or p.get("dueAt")) for p in ps) if t)
        close = any((b - a).total_seconds() <= DUP_WINDOW_SEC for a, b in zip(times, times[1:]))
        recent = n_sched >= 1 or any(t >= now - dt.timedelta(days=MISSING_LOOKBACK_DAYS) for t in times)
        if (n_sched >= 2 or close) and recent:
            findings.append(_finding("duplicate", "red", s, ",".join(p["id"] for p in ps),
                                     f"같은 편 글 {len(ps)}개: " + " · ".join(f"{p['id'][-6:]}={p.get('status')}" for p in ps)))

    # 글 하나씩
    for p in active:
        st, s, r = p.get("status"), slug(p), logged.get(p["id"])
        due, sent = parse_ts(p.get("dueAt")), parse_ts(p.get("sentAt"))
        if st == "scheduled":
            if due is None:
                findings.append(_finding("unknown_slot", "yellow", s, p["id"], "Buffer 가 dueAt 을 안 줬다 — 자리를 모른다"))
                continue
            if r and r["due_at"] and parse_ts(r["due_at"]) != due:
                findings.append(_finding("slot_mismatch", "yellow", s, p["id"],
                                         f"로그 {r['due_at']} ↔ Buffer {p.get('dueAt')}"))
            continue
        # sending · sent — 최근 것만 (옛 «이르게 나감»은 ADR-0553 이 그때 말했고 원장에 있다)
        if sent and sent < now - dt.timedelta(days=MISSING_LOOKBACK_DAYS):
            continue
        why = []
        if p.get("sharedNow"):
            why.append("«지금 공유»(sharedNow)")
        if r and r["due_at"] and sent:
            logged_due = parse_ts(r["due_at"])
            if logged_due and (logged_due - sent).total_seconds() > TOL_SEC:
                why.append(f"로그 예약 {_fmt(logged_due)} 보다 이르게 나감")
        if not r and sent and sent.astimezone(KST).date() == today and not _near(sent, today_slot):
            why.append("로그에 없는 글이 슬롯 밖 시각에 나감")
        if why:
            findings.append(_finding("unexpected_sent", "red", s, p["id"], " · ".join(why) + f" · sent {_fmt(sent)}"))

    # 로그엔 있는데 Buffer 에 없다 (최근 것만)
    floor = now - dt.timedelta(days=MISSING_LOOKBACK_DAYS)
    for r in queued:
        if r["post_id"] in by_id or not r["due_at"]:
            continue
        d = parse_ts(r["due_at"])
        if d and d >= floor:
            findings.append(_finding("missing", "yellow", r["slug"], r["post_id"], f"로그 예약 {r['due_at']} 인데 Buffer 에 없다"))

    if mode == "preflight":
        n = sum(1 for p in active if p.get("status") == "scheduled" and _near(parse_ts(p.get("dueAt")), today_slot))
        if n != 1:
            findings.append(_finding("today_slot", "red", None, None, f"오늘 {REEL_SLOT_HOUR}:00 에 scheduled {n}편 — 정확히 1편이어야 한다"))
    if mode == "postflight":
        for p in active:
            if p.get("status") in ("scheduled", "sending") and _near(parse_ts(p.get("dueAt")), today_slot) \
                    and now >= today_slot + dt.timedelta(seconds=TOL_SEC):
                findings.append(_finding("not_sent", "red", slug(p), p["id"], f"오늘 {REEL_SLOT_HOUR}:00 글이 {_fmt(now)} 에도 {p.get('status')}"))
    return findings


# ── posted.log ───────────────────────────────────────────────────────────────
def posted_rows(posts, slug_of, queued=None):
    """sent 글 → (게시일 KST, 슬러그, 종류, shortcode|post_id). 슬러그를 모르는 글은 뺀다.

    🔴 종류(reel/cardnews)는 로그 행이 1순위, 없으면 링크(`/p/` = 카드뉴스 · `/reel/` = 릴스)다 (리뷰 I3 —
       전부 reel 로 적으면 카드뉴스 40건이 릴스로 원장에 남는다).
    """
    kinds = {r["post_id"]: r["kind"] for r in (queued or []) if r.get("kind")}
    rows = []
    for p in posts:
        if p.get("status") != "sent":
            continue
        s = slug_of(p)
        sent = parse_ts(p.get("sentAt"))
        if not s or not sent:
            continue
        kind = kinds.get(p["id"]) or ("cardnews" if "/p/" in (p.get("externalLink") or "") else "reel")
        rows.append((sent.astimezone(KST).strftime("%Y-%m-%d"), s, kind, cig.shortcode(p.get("externalLink")) or p["id"]))
    return rows


def write_posted(path, rows):
    """4열 원장에 없는 (슬러그, 게시ID)만 덧붙인다. 덧붙인 줄 수를 돌려준다(멱등)."""
    have = set()
    if os.path.exists(path):
        for line in open(path, encoding="utf-8"):
            p = line.rstrip("\n").split("\t")
            if len(p) >= 4:
                have.add((p[1], p[3]))
    added = 0
    with open(path, "a", encoding="utf-8") as f:
        for day, s, kind, pid in rows:
            if (s, pid) in have:
                continue
            f.write(f"{day}\t{s}\t{kind}\t{pid}\n"); have.add((s, pid)); added += 1
    return added


# ── CLI ──────────────────────────────────────────────────────────────────────
def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    g = ap.add_mutually_exclusive_group()
    g.add_argument("--preflight", action="store_true"); g.add_argument("--postflight", action="store_true")
    ap.add_argument("--write-posted", action="store_true"); ap.add_argument("--notify", action="store_true")
    ap.add_argument("--json", action="store_true"); ap.add_argument("--now"); ap.add_argument("--channel", default=cig.CHANNEL_KR)
    a = ap.parse_args()
    mode = "preflight" if a.preflight else ("postflight" if a.postflight else "full")
    now = parse_ts(a.now) if a.now else dt.datetime.now(KST)
    # 🔴 리뷰 I2 — 조회 실패는 **종료 2 + 알림**이다. 「점검을 못 했다」가 「이상 없다」와 같은 침묵이 되면
    #    18:30 에 Buffer 가 안 답한 날 폰에 아무것도 안 온다. cig.gql/load_env 는 실패를 SystemExit(1)로 말하므로 여기서 받는다.
    try:
        cig.load_env()
        posts = fetch_posts(a.channel, ["scheduled", "sending", "sent"], cache_min=int(os.environ.get("LT_BUFFER_CACHE_MIN", "20")))
    except (SystemExit, Exception) as e:  # noqa: BLE001
        why = (str(e) if not isinstance(e, SystemExit) else "키 없음 또는 GraphQL/HTTP 오류 (위 메시지)")[:160]
        print(f"❌ Buffer 조회 실패 — {why}", file=sys.stderr)
        if a.notify:
            r = subprocess.run([os.path.join(ROOT, "scripts", "send-telegram.sh"), "--text",
                                f"🔴 Buffer 대조({mode}) — Buffer 를 못 읽었어요. 오늘 점검을 못 했어요 — {why}"],
                               capture_output=True, text=True)
            if r.returncode != 0:
                print(f"  🔺 텔레그램 전송 실패 (exit {r.returncode})", file=sys.stderr)
        sys.exit(2)
    queued = load_queued(os.path.join(ROOT, "output", "queued.log"))
    qmap, caps = cig.read_queued(), cig.folder_captions()
    slug_of = lambda n: cig.map_slug(n, qmap, caps)[1]  # noqa: E731
    findings = reconcile(queued, posts, now, slug_of, mode=mode)
    reds = [f for f in findings if f["level"] == "red"]

    added = None
    if a.write_posted:
        added = write_posted(os.path.join(ROOT, "output", "posted.log"), posted_rows(posts, slug_of, queued))

    if a.json:
        print(json.dumps({"mode": mode, "now": now.isoformat(timespec="minutes"), "posts": len(posts),
                          "findings": findings, "posted_added": added}, ensure_ascii=False, indent=1))
    else:
        print(f"Buffer 대조 — {mode} · 글 {len(posts)}개 · 발견 {len(findings)}건 (red {len(reds)}) · {now.astimezone(KST):%m-%d %H:%M} KST")
        for f in findings:
            icon = "🔴" if f["level"] == "red" else "🔺"
            print(f"  {icon} {KIND_KO.get(f['kind'], f['kind']):<10} {f['slug'] or '—':<30} {(f['post_id'] or '—')[-6:]:>6}  {f['detail']}")
        if added is not None:
            print(f"  posted.log 에 {added}줄 덧붙임")
        if not findings:
            print("  ✓ 로그와 Buffer 가 같은 말을 한다")

    if a.notify and reds:
        msg = f"🔴 Buffer 대조 — 발견 {len(reds)}건\n" + "\n".join(
            f"· {KIND_KO.get(f['kind'], f['kind'])} {f['slug'] or ''} — {f['detail']}" for f in reds)
        r = subprocess.run([os.path.join(ROOT, "scripts", "send-telegram.sh"), "--text", msg], capture_output=True, text=True)
        if r.returncode != 0:
            print(f"  🔺 텔레그램 전송 실패 (exit {r.returncode}) — 발견은 위 표에 있다")
    sys.exit(1 if reds else 0)


if __name__ == "__main__":
    main()
