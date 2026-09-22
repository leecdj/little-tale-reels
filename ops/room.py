#!/usr/bin/env python3
"""리틀테일 운영실 — 엔진.

원장·Buffer·제품 admin 을 읽어 **판정**하고 구글 시트에 적는다.

  python3 ops/room.py ping      연결 확인 (시트·캘린더·제품 admin)
  python3 ops/room.py perf      성과 탭 갱신 (원장 → 신호등 + 중앙값 배수)
  python3 ops/room.py brief     아침 브리핑 생성 → «오늘» 탭 맨 위
  python3 ops/room.py morning   ① 지표 수집 ② 성과 ③ 브리핑 — 예약 작업이 부르는 것
  ... --dry-run                 시트에 안 쓰고 화면에만

🔴 판정은 «중앙값 대비 배수»로 한다. 평균이 아니다 — 이 계정은 멱법칙이라
   한 편(N)이 평균을 통째로 망가뜨린다. 2026-09-22 사장님 확정.
🔴 표본이 얇은 지표는 «모름»으로 둔다. 빈칸을 0 으로 읽지 않는다(절대룰 7).
   특히 follows 는 Buffer 가 안 준다 — 손 실측(앱 캡처)만 있다.
"""
from __future__ import annotations
import json, os, statistics as st, sys, time, urllib.request, urllib.error
from datetime import datetime, timedelta, timezone

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
KST = timezone(timedelta(hours=9))

# 신호등 문턱 — 중앙값 대비 배수
GOOD, BAD = 1.5, 0.7


# ── .env ──────────────────────────────────────────────────────────
def env() -> dict:
    out = {}
    for p in (os.path.join(REPO, ".env"),
              os.path.expanduser("~/dev/little-tale-marketing/.env")):
        if not os.path.exists(p):
            continue
        for line in open(p, encoding="utf-8"):
            line = line.strip()
            if line and not line.startswith("#") and "=" in line:
                k, v = line.split("=", 1)
                out.setdefault(k.strip(), v.strip().strip('"').strip("'"))
        break
    return out


E = env()


# ── 구글 다리 ─────────────────────────────────────────────────────
def bridge(action: str, tries: int = 3, **kw):
    """Apps Script 웹앱에 말을 건다. 설치 전이면 None.

    🔴 재시도가 있는 이유 (2026-09-22 실측): Apps Script 는 응답을 302 로 넘겨주는데
       그 리디렉션 대상이 **가끔 404 로 온다.** 같은 호출이 곧바로 다시 하면 된다.
       아침 작업이 이걸로 조용히 실패하면 시트가 어제 값으로 남는다.
    """
    url, tok = E.get("OPSROOM_URL"), E.get("OPSROOM_TOKEN")
    if not url or not tok:
        return None
    body = json.dumps({"action": action, "token": tok, **kw}).encode()
    last = None
    for i in range(tries):
        try:
            req = urllib.request.Request(
                url, data=body, headers={"Content-Type": "application/json"}, method="POST")
            with urllib.request.urlopen(req, timeout=60) as r:
                res = json.loads(r.read().decode())
            if not res.get("ok"):
                raise RuntimeError(f"다리 오류: {res.get('error')}")   # 이건 재시도해도 같다
            return res
        except RuntimeError:
            raise
        except Exception as e:
            last = e
            if i < tries - 1:
                time.sleep(1.5 * (i + 1))
    raise RuntimeError(f"다리에 {tries}번 말을 걸었는데 다 실패: {type(last).__name__} {last}")


# ── 제품 admin ────────────────────────────────────────────────────
def admin(fn: str, **args):
    """wonder-words-ai 의 집계 RPC. 잠겨 있으면 None 을 돌려주고 조용히 넘어간다."""
    raw = (E.get("WWAI_SUPABASE_URL") or "").strip().rstrip("/")
    key = E.get("WWAI_SUPABASE_SERVICE_KEY")
    if not raw or not key:
        return None
    url = raw if raw.startswith("http") else (
        f"https://{raw}" if "." in raw else f"https://{raw}.supabase.co")
    req = urllib.request.Request(
        f"{url}/rest/v1/rpc/{fn}", data=json.dumps(args).encode(),
        headers={"apikey": key, "Authorization": f"Bearer {key}",
                 "Content-Type": "application/json"}, method="POST")
    try:
        with urllib.request.urlopen(req, timeout=25) as r:
            return json.loads(r.read().decode() or "null")
    except urllib.error.HTTPError:
        return None          # 42501 등 — PR #1495 머지 전에는 여기로 온다
    except Exception:
        return None


# ── 원장 ──────────────────────────────────────────────────────────
def ledger() -> list[dict]:
    """공개 중인 편만. 지워진 판·계정 메타는 뺀다."""
    import glob
    out = []
    for f in glob.glob(os.path.join(REPO, "data/insights/*.json")):
        slug = os.path.basename(f)[:-5]
        if slug.startswith("_"):
            continue
        try:
            d = json.load(open(f, encoding="utf-8"))
        except Exception:
            continue
        if not isinstance(d, dict) or not d.get("reach"):
            continue
        if str(d.get("status", "live")).lower() in ("gone", "deleted"):
            continue
        d["slug"] = slug
        # 🔴 파생값 — 원장에 «필드»로 없는 것들. 이름이 갈리면 여기만 고친다.
        #    체류 = 평균 시청 ÷ 편 길이 (rank-performance.py 와 같은 정의)
        aw, dur = d.get("avg_watch_sec"), d.get("duration_sec")
        d["retention"] = (aw / dur * 100) if isinstance(aw, (int, float)) and dur else None
        d["shares"] = d.get("sends")          # 원장의 공유 필드 이름은 sends 다
        out.append(d)
    return out


def medians(rows: list[dict]) -> dict:
    """표본 5편 미만인 지표는 중앙값을 만들지 않는다 (insights README)."""
    def med(key=None, tf=None):
        get = tf if tf is not None else (lambda d, k=key: d.get(k))
        vals = [get(d) for d in rows]
        vals = [v for v in vals if isinstance(v, (int, float))]
        return st.median(vals) if len(vals) >= 5 else None
    return {
        "reach":  med("reach"),
        "saves":  med("saves"),
        "shares": med("shares"),
        "retention": med("retention"),
        "spr": med(tf=lambda d: (d["shares"] / d["reach"] * 100)
                   if isinstance(d.get("shares"), (int, float)) and d.get("reach") else None),
        "fpr": med(tf=lambda d: (d["follows"] / d["reach"] * 100)
                   if isinstance(d.get("follows"), (int, float)) and d.get("reach") else None),
    }


def verdict(value, median) -> tuple[str, str]:
    """(신호, 배수문구). 잴 수 없으면 «모름» — 0 으로 읽지 않는다."""
    if not isinstance(value, (int, float)) or not median:
        return "—", "모름"
    mult = value / median
    sig = "🟢" if mult >= GOOD else ("🔴" if mult <= BAD else "🟡")
    return sig, f"{mult:.1f}배"


# ── 성과 탭 ───────────────────────────────────────────────────────
def perf_rows(rows: list[dict], m: dict) -> list[list]:
    rows = sorted(rows, key=lambda d: -d["reach"])
    now = datetime.now(KST).strftime("%m-%d %H:%M")
    out = []
    for d in rows:
        fpr = (d["follows"] / d["reach"] * 100
               if isinstance(d.get("follows"), (int, float)) and d.get("reach") else None)
        sig_r, mult_r = verdict(d.get("reach"), m["reach"])
        sig_f, mult_f = verdict(fpr, m["fpr"])
        sig_t, mult_t = verdict(d.get("retention"), m["retention"])
        out.append([
            d["slug"][11:] if len(d["slug"]) > 11 else d["slug"],
            d.get("format") or "—",
            d.get("reach") or "",
            d.get("saves") if d.get("saves") is not None else "",
            d.get("shares") if d.get("shares") is not None else "",
            d.get("follows") if d.get("follows") is not None else "모름",
            f"{fpr:.2f}%" if fpr is not None else "모름",
            f"{d['retention']:.0f}%" if d.get("retention") else "모름",
            f"{sig_r}도달 {mult_r} · {sig_f}팔로우 {mult_f} · {sig_t}체류 {mult_t}",
            now,
        ])
    return out


# ── 브리핑 ────────────────────────────────────────────────────────
def brief_lines(rows: list[dict], m: dict) -> list[str]:
    today = datetime.now(KST)
    L = [f"[{today.strftime('%Y-%m-%d (%a) %H:%M')} 브리핑]"]

    # D-100 — 중단선 (인터뷰 확정)
    dday = (datetime(2026, 12, 31, tzinfo=KST) - today).days
    kpi = admin("admin_kpi_summary", p_days=30, p_from=None, p_to=None, p_market=None)
    if kpi:
        pay = kpi.get("payment") or {}
        got = pay.get("confirmed") or 0
        L.append(f"첫 결제까지 D-{dday}. 지금 확정 결제 {got}건 · 매출 {pay.get('revenue', 0):,}원.")
    else:
        L.append(f"첫 결제까지 D-{dday}. (제품 숫자는 아직 못 읽어요 — PR #1495 머지·적용 대기)")

    # 최근 편
    if rows:
        newest = max(rows, key=lambda d: d["slug"])
        sig, mult = verdict(newest.get("reach"), m["reach"])
        L.append(f"최근 편 «{newest['slug'][11:]}» 도달 {newest['reach']:,} — 중앙 대비 {mult} {sig}")

        # 팔로우 1위 (잴 수 있는 편만)
        withf = [d for d in rows
                 if isinstance(d.get("follows"), (int, float)) and d.get("reach")]
        if withf:
            top = max(withf, key=lambda d: d["follows"] / d["reach"])
            L.append(f"팔로우 1위는 «{top['slug'][11:]}» — 팔/도달 "
                     f"{top['follows'] / top['reach'] * 100:.2f}% ({verdict(top['follows'] / top['reach'] * 100, m['fpr'])[1]})")

    # 손 실측이 비어 있는 편
    blank = [d for d in rows if not isinstance(d.get("follows"), (int, float))]
    if blank:
        L.append(f"🔴 팔로우 실측이 빈 편 {len(blank)}개 — Buffer 가 안 주는 숫자라 "
                 f"앱 캡처만 길입니다. 한 번에 묶어 주세요.")
    return L


# ── 명령 ──────────────────────────────────────────────────────────
def cmd_dash():
    """웹 대시보드가 읽을 JSON. 시트가 진실이고 이건 «보기»다."""
    rows = ledger()
    m = medians(rows)
    top = sorted(rows, key=lambda d: -d["reach"])
    def cell(d):
        fpr = (d["follows"] / d["reach"] * 100
               if isinstance(d.get("follows"), (int, float)) and d.get("reach") else None)
        return {
            "slug": d["slug"][11:] if len(d["slug"]) > 11 else d["slug"],
            "date": d["slug"][:10],
            "format": d.get("format") or "—",
            "reach": d.get("reach"),
            "saves": d.get("saves"),
            "shares": d.get("shares"),
            "follows": d.get("follows") if isinstance(d.get("follows"), (int, float)) else None,
            "fpr": round(fpr, 2) if fpr is not None else None,
            "retention": round(d["retention"]) if d.get("retention") else None,
            "v": {k: verdict(v, m[k2]) for k, (v, k2) in {
                "reach": (d.get("reach"), "reach"),
                "fpr": (fpr, "fpr"),
                "retention": (d.get("retention"), "retention"),
            }.items()},
        }
    today = datetime.now(KST)
    byfmt = {}
    for d in rows:
        byfmt.setdefault(d.get("format") or "—", []).append(d["reach"])
    return {
        "updatedAt": today.isoformat(),
        "dday": (datetime(2026, 12, 31, tzinfo=KST) - today).days,
        "counts": {"live": len(rows),
                   "noFollowData": sum(1 for d in rows
                                       if not isinstance(d.get("follows"), (int, float)))},
        "medians": {k: (round(v, 2) if v else None) for k, v in m.items()},
        "formats": {k: {"n": len(v), "median": round(st.median(v))}
                    for k, v in sorted(byfmt.items()) if len(v) >= 2},
        "episodes": [cell(d) for d in top],
        "product": None,   # PR #1495 머지 뒤 admin_kpi_summary 가 여기 들어온다
    }


def cmd_ping():
    print("· 구글 다리 :", end=" ")
    if not E.get("OPSROOM_URL"):
        print("❌ OPSROOM_URL 없음 — ops/apps-script/Code.gs 설치 먼저")
    else:
        try:
            r = bridge("ping")
            print(f"✅ «{r['sheet']}» · 탭 {len(r['tabs'])}개 ({', '.join(r['tabs'])})")
        except Exception as e:
            print(f"❌ {e}")
    print("· 제품 admin:", end=" ")
    k = admin("admin_kpi_summary", p_days=7, p_from=None, p_to=None, p_market=None)
    print("✅ 읽힘" if k else "❌ 아직 잠김 (PR #1495 머지 + SQL 적용 대기)")
    rows = ledger()
    print(f"· 성과 원장 : ✅ 공개 {len(rows)}편")


def cmd_perf(dry: bool):
    rows = ledger()
    m = medians(rows)
    out = perf_rows(rows, m)
    print(f"공개 {len(rows)}편 · 중앙: 도달 {m['reach']:.0f} · "
          f"팔/도달 {m['fpr']:.2f}% · 체류 {m['retention']:.0f}%"
          if m["reach"] and m["fpr"] and m["retention"] else f"공개 {len(rows)}편")
    for r in out[:8]:
        print(f"  {r[0][:16]:16s} {str(r[2]):>7s}  {r[8]}")
    if dry or not E.get("OPSROOM_URL"):
        print(f"\n(안 씀) {len(out)}행 — 시트 설치 후 다시 부르면 적힙니다")
        return
    bridge("writeTab", tab="성과", rows=out)
    print(f"\n✅ «성과» 탭 {len(out)}행 기록")


def cmd_brief(dry: bool):
    rows = ledger()
    L = brief_lines(rows, medians(rows))
    for line in L:
        print("  " + line)
    if dry or not E.get("OPSROOM_URL"):
        print("\n(안 씀)")
        return
    now = datetime.now(KST).strftime("%m-%d %H:%M")
    bridge("writeTab", tab="오늘",
           rows=[["브리핑", line, "", now] for line in L])
    print("\n✅ «오늘» 탭 기록")


def main():
    args = sys.argv[1:]
    dry = "--dry-run" in args
    cmd = next((a for a in args if not a.startswith("-")), "ping")
    if cmd == "ping":
        cmd_ping()
    elif cmd == "perf":
        cmd_perf(dry)
    elif cmd == "dash":
        print(json.dumps(cmd_dash(), ensure_ascii=False, indent=2))
    elif cmd == "brief":
        cmd_brief(dry)
    elif cmd == "morning":
        os.system(f"cd {REPO} && python3 scripts/collect-ig-metrics.py >/dev/null 2>&1")
        cmd_perf(dry)
        print()
        cmd_brief(dry)
    else:
        print(__doc__)
        sys.exit(1)


if __name__ == "__main__":
    main()
