#!/usr/bin/env python3
"""편별 진단 — 원장 숫자를 «다음에 바꿀 것 하나»로 바꾼다.

왜 (2026-09-14): `rank-performance.py` 는 **정렬만** 한다. 그래서 「도달 N」를 보고도
그게 훅 문제인지 본문 문제인지 착지 문제인지를 사람이 매번 다시 판단했다.
이 스크립트는 그 판단을 **규칙으로 고정**한다 — 같은 숫자에 늘 같은 진단이 나온다.

🔴 **진단은 가설이지 사실이 아니다.** 규칙은 실측 14편에서 나왔고 표본이 작다.
   각 줄은 «무엇을 바꿔 볼지»를 말하지 «원인이 무엇인지»를 말하지 않는다.

🔴 **평균 시청이 페이오프보다 앞에서 끝난다** — 잰 5편 전부가 그랬다(28~38% vs 42~90%).
   그래서 D3(페이오프 위치)이 이 표의 중심 규칙이다. 훅(H)·전제(P) 구간에서 평균이 끝난
   편은 **한 편도 없었다** — 「첫 3초가 문제」라는 가설은 이 데이터가 지지하지 않는다.

사용법:
  python3 scripts/reel-diagnose.py                 # 공개·성숙 편 전부 + 이번 주 한 줄
  python3 scripts/reel-diagnose.py --all           # 지워진 편까지
  python3 scripts/reel-diagnose.py <슬러그>        # 한 편만
"""
import argparse, datetime as dt, glob, json, os, statistics as st, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LEDGER = os.path.join(ROOT, "data", "insights")
KST = dt.timezone(dt.timedelta(hours=9))
MATURE_DAYS = 3
BASE_N = 5                 # 기준선 = 직전 5편 도달 중앙값 (insights README «배수로 읽는다»)

# ── 판정선 — 실측 14편에서 나온 값 (2026-09-14) ─────────────────────────────
T_REACH_LOW = 0.5          # 기준선 대비 이 배수 미만이면 배포가 눌린 것
T_WATCH_LOW = 0.25         # 평균시청 ÷ 길이
T_PAYOFF_LATE = 0.50       # 페이오프가 이 지점보다 뒤면 평균 시청 밖이다
T_ENG_LOW = 0.50           # 참여율 % (현 중앙 0.77)
T_SAVE_LOW, T_SAVE_OK = 0.20, 0.30
T_SHARE_LOW, T_SHARE_OK = 0.15, 0.30

DIAGNOSES = [
    ("D1", "훅이 배포를 못 뚫었다",
     "훅 문형을 바꾼다 — 목록 예고(«N가지»)·메타 설명이면 그것부터 없앤다"),
    ("D2", "본문이 흘린다 — 평균 시청이 길이의 1/4 밖에 안 된다",
     "컷 수를 줄이고 페이오프를 앞으로 당긴다"),
    ("D3", "값이 평균 시청 밖에 있다 — 페이오프가 뒤쪽이다",
     "페이오프를 35% 지점으로 옮긴다 (20~24초면 7~9초)"),
    ("D4", "볼 이유는 있었는데 누를 이유가 없다",
     "착지에 «이 말 대신 이 말» 한 줄을 넣는다"),
    ("D5", "공감은 됐는데 가져갈 게 없다 (공유는 되고 저장이 안 된다)",
     "착지를 감상이 아니라 대사로 바꾼다"),
    ("D6", "유용한데 «내 얘기»는 아니다 (저장은 되고 공유가 안 된다)",
     "훅을 부모 자백형으로 바꾼다"),
    ("OK", "기준선 유지 — 눈에 띄는 병목 없음", "변수를 하나만 바꿔 다음 편으로 간다"),
]
CODES = {c: (why, act) for c, why, act in DIAGNOSES}


def load():
    rows = []
    for p in sorted(glob.glob(os.path.join(LEDGER, "*.json"))):
        try:
            rows.append(json.loads(open(p, encoding="utf-8").read()))
        except (json.JSONDecodeError, OSError) as e:
            print(f"⚠️ {os.path.basename(p)}: 못 읽음 ({e})", file=sys.stderr)
    return rows


def payoff_position(slug):
    """대본에서 페이오프 컷이 편의 몇 % 지점인지. 대본·라벨이 없으면 None."""
    for base in ("drafts", "approved"):
        p = os.path.join(ROOT, "output", base, slug, "storyboard.json")
        if not os.path.isfile(p):
            continue
        try:
            j = json.loads(open(p, encoding="utf-8").read())
        except (json.JSONDecodeError, OSError):
            return None
        pay = (j.get("meta") or {}).get("payoff")
        cuts = j.get("cuts") or []
        total = sum((c.get("sec") or 0) for c in cuts)
        if pay is None or not total:
            return None
        cum = 0.0
        for c in cuts:
            s = c.get("sec") or 0
            if c.get("n") == pay:
                return (cum + s / 2) / total
            cum += s
    return None


def age_days(r, now):
    p = r.get("posted_at")
    return (now - dt.datetime.fromisoformat(p)).total_seconds() / 86400 if p else None


def enrich(rows, now):
    for r in rows:
        r["_age"] = age_days(r, now)
        r["_mature"] = bool(r["_age"] is not None and r["_age"] >= MATURE_DAYS and r.get("views") is not None)
        rc = r.get("reach")
        pct = lambda k: (r[k] / rc * 100) if (rc and isinstance(r.get(k), (int, float))) else None
        r["_save"], r["_share"], r["_like"] = pct("saves"), pct("sends"), pct("likes")
        parts = [r.get(k) or 0 for k in ("likes", "saves", "sends", "comments")]
        r["_eng"] = (sum(parts) / rc * 100) if rc else None
        d, aw = r.get("duration_sec"), r.get("avg_watch_sec")
        r["_watch"] = (aw / d) if (aw and d) else None
        r["_payoff"] = payoff_position(r["slug"])
    return rows


def baselines(rows):
    """편마다 «직전 BASE_N 편»의 도달 중앙값. 앞쪽 편은 기준선이 없다 (None)."""
    seq = sorted([r for r in rows if r.get("posted_at") and r.get("reach") is not None],
                 key=lambda r: r["posted_at"])
    for i, r in enumerate(seq):
        prev = [x["reach"] for x in seq[max(0, i - BASE_N):i]]
        r["_base"] = st.median(prev) if len(prev) >= BASE_N else None
        r["_mult"] = (r["reach"] / r["_base"]) if r["_base"] else None
    return rows


def diagnose(r):
    """첫 매치 하나만 돌려준다 — 한 편에 고칠 것을 하나로 좁힌다."""
    if r.get("_mult") is not None and r["_mult"] < T_REACH_LOW:
        return "D1"
    if r.get("_watch") is not None and r["_watch"] < T_WATCH_LOW:
        return "D2"
    if r.get("_payoff") is not None and r["_payoff"] > T_PAYOFF_LATE:
        return "D3"
    if r.get("_eng") is not None and r["_eng"] < T_ENG_LOW:
        return "D4"
    s, h = r.get("_save"), r.get("_share")
    if s is not None and h is not None:
        if s < T_SAVE_LOW and h >= T_SHARE_OK:
            return "D5"
        if h < T_SHARE_LOW and s >= T_SAVE_OK:
            return "D6"
    return "OK"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("slug", nargs="?", help="한 편만 진단")
    ap.add_argument("--all", action="store_true", help="지워진 편까지 본다")
    a = ap.parse_args()

    now = dt.datetime.now(KST)
    rows = baselines(enrich(load(), now))
    live = [r for r in rows if r.get("status") == "live"]
    gone = [r for r in rows if r.get("status") != "live"]
    pool = rows if a.all else live
    if a.slug:
        pool = [r for r in rows if a.slug in r["slug"]]
        if not pool:
            print(f"❌ 원장에 없는 편: {a.slug}", file=sys.stderr); sys.exit(1)

    shown = [r for r in pool if r.get("_mature")] or pool
    shown.sort(key=lambda r: r.get("posted_at") or "")

    print(f"편별 진단 — {len(shown)}편 (공개 {len(live)} · 지워짐 {len(gone)})")
    print("🔴 진단은 «다음에 바꿀 것»이지 «원인»이 아니다. 표본 14편에서 나온 판정선이다.\n")
    hdr = f"{'게시':<6}{'편':<24}{'도달':>6}{'배수':>6}{'참여%':>7}{'저장%':>7}{'공유%':>7}{'시청':>6}{'페이오프':>8}  진단"
    print(hdr); print("─" * (len(hdr) + 26))
    tally = {}
    for r in shown:
        c = diagnose(r)
        tally[c] = tally.get(c, 0) + 1
        f = lambda k, w, d=2, suf="": (f"{r[k]:>{w}.{d}f}{suf}" if isinstance(r.get(k), (int, float))
                                       else f"{'—':>{w}}{' ' * len(suf)}")
        pay = f"{r['_payoff']*100:>7.0f}%" if r.get("_payoff") is not None else f"{'—':>8}"
        wat = f"{r['_watch']*100:>5.0f}%" if r.get("_watch") is not None else f"{'—':>6}"
        mark = "" if r.get("status") == "live" else " ⚰"
        print(f"{(r.get('posted') or '?')[5:]:<6}{r['slug'][11:]:<24}"
              f"{(r.get('reach') if r.get('reach') is not None else '—'):>6}"
              f"{f('_mult', 6, 2, '')}{f('_eng', 7)}{f('_save', 7)}{f('_share', 7)}{wat}{pay}  "
              f"{c} {CODES[c][0]}{mark}")

    print()
    ranked = sorted(((n, c) for c, n in tally.items() if c != "OK"), reverse=True)
    if ranked:
        n, c = ranked[0]
        print(f"▶ 이번 묶음에서 가장 많이 걸린 것: {c} — {CODES[c][0]} ({n}편)")
        print(f"  다음 편에 바꿀 것 하나: **{CODES[c][1]}**")
    else:
        print("▶ 걸린 편이 없습니다 — 기준선을 유지하고 변수를 하나만 바꿔 갑니다.")
    if not a.all and gone:
        print(f"\n🔺 지워진 편 {len(gone)}편은 세지 않았습니다 (--all 로 봅니다).")
        print("   🔴 지우면 배포 누적이 0이 되고 그 편의 판정도 사라집니다 — 게시하면 둡니다.")
    print("\n🔴 이 표가 못 보는 것: 프로필 방문 · 팔로우 · 시청 유지율 곡선."
          "\n   인스타 앱 «프로필 활동» 캡처가 주 1회 들어와야 팔로우 쪽 진단이 선다.")


if __name__ == "__main__":
    main()
