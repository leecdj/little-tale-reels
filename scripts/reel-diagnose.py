#!/usr/bin/env python3
"""편별 진단 — 원장 숫자를 «다음에 바꿀 것 하나»로 바꾼다.

왜 (2026-09-14): `rank-performance.py` 는 **정렬만** 한다. 그래서 「도달 N」를 보고도
그게 훅 문제인지 본문 문제인지 착지 문제인지를 사람이 매번 다시 판단했다.
이 스크립트는 그 판단을 **규칙으로 고정**한다 — 같은 숫자에 늘 같은 진단이 나온다.

🔴 **진단은 가설이지 사실이 아니다.** 규칙은 실측 14편에서 나왔고 표본이 작다.
   각 줄은 «무엇을 바꿔 볼지»를 말하지 «원인이 무엇인지»를 말하지 않는다.

🔴 **2026-09-15 전면 교정 — 앞 판은 틀렸다.** 옛 판은 평균 시청 시간이 컷 타임라인의
   본문(B) 구간에서 끝난다는 이유로 「훅은 통과한다」고 적었다. **평균의 함정이었다.**
   사용자가 인스타 «건너뛰기 비율»을 들고 왔고, 인스타의 공식 정의는
   **「첫 3초 동안 릴스를 건너뛴 사람들의 조회수 비율」**이다. 실측 범위가 **55~75%** 다.
   즉 평균 6초는 「대부분이 6초까지 봤다」가 아니라 **「3분의 2가 3초 안에 나가고, 남은
   3분의 1이 길게 봐서 평균이 6초」**다. 그래서 **첫 3초가 1순위 병목**이 맞다.

🔴 그래서 판정을 **A/B/C/D** 로 둔다 —
   A 훅 병목 · B 본문 병목 · C 둘 다 · **D 판정 불가**(건너뛰기 값이 없으면 여기다).
   건너뛰기 없이 A·B·C 를 고르지 않는다.

🔴 **2026-09-15 저녁 재교정 — 스킵은 «가르는 축»이 아니다.** 사용자가 게시 릴스를 전수로
   확인했고 **전부 55~75%** 였다. 산수: 그 띠가 만드는 3초 통과자 폭은 **1.8배**인데
   우리 도달 폭은 **22배**(235~N)다 — **스킵으로 설명되는 몫이 최대 8%.**
   그래서 편별 스킵을 더 모아도 «어느 훅이 이겼나»는 안 나온다.
   `_account.json` 의 `skip_range` 가 이 사실을 들고 있고, 이 스크립트는 그게 좁으면
   **「스킵을 적어라」고 조르지 않는다** — 대신 본문·반응 쪽을 본다.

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

# ── 판정선 ─────────────────────────────────────────────────────────────────
# 🔴 건너뛰기 선(70%)은 **우리 실측 범위 55~75% 의 위쪽**에서 잡았다. 인스타는 한 편의
#    64.1% 를 «더 낮음»(= 평균보다 좋음)으로 표시했으므로, 절대 기준이 아니라 **우리 안의
#    상대 기준**이다 — 우리 최고가 55% 이니 70% 를 넘으면 우리 것 중에서도 나쁜 쪽이다.
T_SKIP_BAD = 70.0          # 건너뛰기 % — 이 위면 훅 병목
T_SURV_LOW = 0.50          # 3초 통과자의 시청 비율 — 이 아래면 본문 병목
SKIPPER_SEC = 1.5          # 건너뛴 사람의 평균 시청 «가정». 0~3초의 중간. 🔴 추정이다
T_REACH_LOW = 0.5          # 기준선 대비 배수
T_ENG_LOW = 0.50           # 참여율 %
T_PV_LOW = 0.50            # (계정) 프로필 방문 ÷ 조회한 사람 %

DIAGNOSES = [
    ("A", "훅 병목 — 첫 3초에서 우리 편 중에서도 많이 나간다",
     "첫 3초를 바꾼다: 제목 카드보다 장면이 먼저 · 첫 프레임이 이미 움직이는 중 · 대사를 앞으로"),
    ("B", "본문 병목 — 3초를 넘긴 사람도 절반을 못 본다",
     "길이를 26초 아래로 줄이고 컷을 8~10개로 — 38초 편은 통과자도 37~43%만 봤다"),
    ("C", "훅 + 본문 둘 다 — 3초에서도 나가고 그 뒤로도 흘린다",
     "길이부터 줄이고(26초) 훅을 장면으로 바꾼다. 한 번에 하나씩, 훅부터"),
    ("D", "판정 불가 — 건너뛰기 비율이 없다",
     "릴스 인사이트 → 개요 → «건너뛰기 비율»을 log-insight.py 로 적는다"),
    ("B?", "스킵은 전 편이 같은 띠 — 본문·반응 쪽을 본다",
     "길이를 26초 아래로 · 착지에 «이 말 대신 이 말». 스킵은 우리 편을 가르지 않는다"),
    ("D-low", "판정 불가 + 도달이 눌렸다 — 배포 단계에서 걸렸을 수 있다",
     "건너뛰기 값을 먼저 적는다. 목록형(«N가지»)이면 그것부터 없앤다"),
    ("D-eng", "판정 불가 + 본 사람이 아무것도 안 눌렀다",
     "건너뛰기 값을 먼저 적는다. 착지에 «이 말 대신 이 말»이 있는지 본다"),
    ("OK", "훅·본문 둘 다 기준선 안", "다음 변수로 넘어간다 — 프로필 방문이 다음 자리다"),
]
CODES = {c: (why, act) for c, why, act in DIAGNOSES}


def account_skip_uniform(spread_max=25.0):
    """계정 원장에 «전 편이 좁은 띠 안»이라고 적혀 있으면 True.

    🔴 이게 있으면 스킵은 편을 «가르는» 축이 아니다 — 띠가 좁을수록 설명력이 없다.
       근거는 `_account.json` 의 `skip_range.note` 에 산수로 적혀 있다.
    """
    p = os.path.join(LEDGER, "_account.json")
    if not os.path.isfile(p):
        return None
    try:
        r = (json.loads(open(p, encoding="utf-8").read()).get("skip_range") or {})
    except (json.JSONDecodeError, OSError):
        return None
    lo, hi = r.get("min"), r.get("max")
    if lo is None or hi is None:
        return None
    return (hi - lo) <= spread_max


def load():
    """편 원장만 읽는다.

    🔴 **`_` 로 시작하는 파일은 편이 아니다** — `_account.json`(계정 단위 실측)이 그렇다.
       2026-09-15 에 그 파일을 만들자마자 이 글롭이 주워서 `slug` 없다고 죽었다.
       한 디렉터리에 «편»과 «편이 아닌 것»을 같이 두면 모든 글롭이 이 병을 앓는다.
    """
    rows = []
    for p in sorted(glob.glob(os.path.join(LEDGER, "*.json"))):
        if os.path.basename(p).startswith("_"):
            continue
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


def survivor_ratio(avg_watch, duration, skip_pct):
    """3초를 넘긴 사람이 편의 몇 %를 보았나.

    🔴 **추정이다.** 건너뛴 사람의 평균 시청을 SKIPPER_SEC(1.5초)으로 «가정»하고 역산한다.
       인스타는 그 값을 주지 않는다. 가정이 틀리면 결과가 같이 틀린다 —
       그래서 이 값으로 A/B 를 가를 때 경계 근처면 사람이 본다.
       (검산: 결과가 100% 를 넘으면 그 편의 건너뛰기 값이나 가정이 잘못된 것이다)
    """
    if not (avg_watch and duration) or skip_pct is None:
        return None
    s = skip_pct / 100
    if s >= 1:
        return None
    return (avg_watch - s * SKIPPER_SEC) / (1 - s) / duration


def enrich(rows, now):
    uniform = account_skip_uniform()
    for r in rows:
        r["_skip_uniform"] = uniform
        r["_age"] = age_days(r, now)
        r["_mature"] = bool(r["_age"] is not None and r["_age"] >= MATURE_DAYS and r.get("views") is not None)
        rc = r.get("reach")
        pct = lambda k: (r[k] / rc * 100) if (rc and isinstance(r.get(k), (int, float))) else None
        r["_save"], r["_share"], r["_like"] = pct("saves"), pct("sends"), pct("likes")
        parts = [r.get(k) or 0 for k in ("likes", "saves", "sends", "comments")]
        r["_eng"] = (sum(parts) / rc * 100) if rc else None
        d, aw = r.get("duration_sec"), r.get("avg_watch_sec")
        r["_watch"] = (aw / d) if (aw and d) else None
        r["_skip"] = r.get("skip_rate")
        r["_surv"] = survivor_ratio(aw, d, r["_skip"])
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
    """A(훅) · B(본문) · C(둘 다) · D(판정 불가) 중 하나.

    🔴 **건너뛰기 비율이 없으면 A·B·C 를 고르지 않는다.** 평균 시청만으로 첫 3초 이탈을
       추론하면 틀린다 — 2026-09-14 에 이 스크립트의 앞 판이 정확히 그렇게 틀렸다.
    """
    skip, surv = r.get("_skip"), r.get("_surv")
    if skip is None:
        # 판정은 못 하되, 눈에 띄는 다른 신호는 알려 준다
        if r.get("_mult") is not None and r["_mult"] < T_REACH_LOW:
            return "D-low"
        if r.get("_eng") is not None and r["_eng"] < T_ENG_LOW:
            return "D-eng"
        # 🔴 계정 전수로 스킵 띠가 좁다고 확인됐으면 «적어라»고 조르지 않는다
        if r.get("_skip_uniform"):
            return "B?"
        return "D"
    bad_hook = skip > T_SKIP_BAD
    bad_body = surv is not None and surv < T_SURV_LOW
    if bad_hook and bad_body:
        return "C"
    if bad_hook:
        return "A"
    if bad_body:
        return "B"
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
    hdr = (f"{'게시':<6}{'편':<24}{'도달':>6}{'배수':>6}{'참여%':>7}{'저장%':>7}{'공유%':>7}"
           f"{'길이':>6}{'평균시청':>7}{'건너뜀':>7}{'통과자':>7}  진단")
    print(hdr); print("─" * (len(hdr) + 26))
    tally = {}
    for r in shown:
        c = diagnose(r)
        tally[c] = tally.get(c, 0) + 1
        f = lambda k, w, d=2, suf="": (f"{r[k]:>{w}.{d}f}{suf}" if isinstance(r.get(k), (int, float))
                                       else f"{'—':>{w}}{' ' * len(suf)}")
        dur = f"{r['duration_sec']:>5.1f}s" if r.get("duration_sec") else f"{'—':>6}"
        aw = f"{r['avg_watch_sec']:>6.1f}s" if r.get("avg_watch_sec") else f"{'—':>7}"
        sk = f"{r['_skip']:>6.1f}%" if r.get("_skip") is not None else f"{'—':>7}"
        sv = f"{r['_surv']*100:>6.0f}%" if r.get("_surv") is not None else f"{'—':>7}"
        mark = "" if r.get("status") == "live" else " ⚰"
        print(f"{(r.get('posted') or '?')[5:]:<6}{r['slug'][11:]:<24}"
              f"{(r.get('reach') if r.get('reach') is not None else '—'):>6}"
              f"{f('_mult', 6, 2, '')}{f('_eng', 7)}{f('_save', 7)}{f('_share', 7)}{dur}{aw}{sk}{sv}  "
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
    if account_skip_uniform():
        print("\n🔴 계정 원장에 «건너뛰기 전 편 55~75%»가 적혀 있습니다 — **스킵은 편을 가르는 축이 아닙니다.**"
              "\n   그 띠가 만드는 3초 통과자 폭은 1.8배인데 도달 폭은 22배입니다(설명력 최대 8%)."
              "\n   편별 스킵을 더 모아도 «어느 훅이 이겼나»는 안 나옵니다 — 본문·반응 쪽을 보세요.")
    else:
        nod = sum(1 for r in shown if diagnose(r).startswith("D"))
        if nod:
            print(f"\n🔴 {nod}편이 **판정 불가(D)** 다 — 건너뛰기 비율이 없기 때문이다."
                  f"\n   릴스 인사이트 → 개요 → «조회수에 영향을 미치는 요인» → 건너뛰기 비율을 읽어"
                  f"\n   `python3 scripts/log-insight.py <슬러그> --skip 64.1` 로 적으면 A/B/C 가 갈린다.")
    print("\n🔴 이 표가 못 보는 것: 편별 프로필 방문 · 편별 팔로우 · 구간별 유지율 곡선."
          "\n   계정 단위 프로필 방문은 `log-insight.py --account` 로 들어온다.")


if __name__ == "__main__":
    main()
