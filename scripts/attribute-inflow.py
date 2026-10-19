#!/usr/bin/env python3
"""48시간 귀속 — 게시 뒤 48시간 창의 프로필 방문·제품 방문·결제를 편에 귀속한다 (설계서 §3-9 D3 · P3 Task 4 · 2026-10-19).

왜: 「유입」은 지금 캡처 숫자 하나(프로필 방문)다. 어느 편이 사람을 데려왔는지는 **시간 창**으로만 말할 수 있다 — 게시 뒤 48시간의
  일별 합을 «직전 7일 일평균 × 2» 기준선과 견준다. 전문가가 하는 가장 단순한 중단 시계열이다.

원본(요약이 아니라): `data/insights/_account.json["ig_api_daily"][day]["profile_views"]`(인스타 API 계정 일별 · 토큰이 와야 찬다)
  · `data/insights/_product_daily.json[day]{visits, payments, books}`(wonder-words-ai `admin_daily_trend` · 아침 시계가 적는다 · 잠기면 없다).
🔴 일별 원본이 창의 **하루라도** 없으면 그 창은 **null** 이다 — 0 이 아니다(절대룰 7). 날짜 경계는 **비례**로 자른다(19:00 게시면 첫날 5시간).
🔴 원장의 `inflow` 블록만 쓴다(내용이 바뀐 편만 · 리뷰 C1). 다른 칸은 안 건드린다. git 은 안 쓴다.
🔺 확인 필요(리뷰 I4): 인스타 `period=day` 버킷은 태평양 자정(≈ KST 16:00)에 끝난다. 여기서는 KST 자정 날짜로 비례하므로 첫 일별 데이터가 오면
   `collect-ig-insights.py` 가 버킷을 [start,end) 로 적는지 보고 위상을 맞춘다. 지금은 일별 원본이 없어 null 이다.

사용법:
  python3 scripts/attribute-inflow.py [--root R] [--json] [--now ISO]
"""
import argparse, datetime as dt, glob, json, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
KST = dt.timezone(dt.timedelta(hours=9))
WINDOW_H = 48
BASE_DAYS = 7


def parse_ts(s):
    if not s:
        return None
    try:
        t = dt.datetime.fromisoformat(str(s).replace("Z", "+00:00"))
    except ValueError:
        return None
    return (t if t.tzinfo else t.replace(tzinfo=KST)).astimezone(KST)


def _num(v):
    return v if isinstance(v, (int, float)) and not isinstance(v, bool) else None


def window_sum(series, start_iso, hours=WINDOW_H):
    """[start, start+hours) 의 일별 합 — 경계 날은 비례. 창의 어느 날이든 값이 없으면 None."""
    start = parse_ts(start_iso)
    if not start or not series:
        return None
    end = start + dt.timedelta(hours=hours)
    total = 0.0
    day = start.date()
    while dt.datetime.combine(day, dt.time.min, tzinfo=KST) < end:
        d0 = dt.datetime.combine(day, dt.time.min, tzinfo=KST)
        d1 = d0 + dt.timedelta(days=1)
        frac = (min(d1, end) - max(d0, start)).total_seconds() / 86400.0
        v = _num(series.get(day.isoformat()))
        if v is None:
            return None
        total += v * frac
        day += dt.timedelta(days=1)
    return round(total, 3)


def baseline_daily(series, start_iso, days=BASE_DAYS):
    """게시일 직전 `days` 일의 일평균. 하루라도 없으면 None."""
    start = parse_ts(start_iso)
    if not start or not series:
        return None
    vals = []
    for i in range(1, days + 1):
        v = _num(series.get((start.date() - dt.timedelta(days=i)).isoformat()))
        if v is None:
            return None
        vals.append(v)
    return round(sum(vals) / len(vals), 3)


def attribute(posted_at, series):
    """{window, baseline2d, lift, source} — 창에 값이 없으면 None(귀속 불가). 기준선이 없으면 lift 만 None."""
    if not series:
        return None
    w = window_sum(series, posted_at)
    if w is None:
        return None
    b = baseline_daily(series, posted_at)
    b2 = round(b * 2, 3) if b is not None else None
    return {"window": w, "baseline2d": b2, "lift": (round(w - b2, 3) if b2 is not None else None), "hours": WINDOW_H, "base_days": BASE_DAYS}


# ── 원본 시계열 ──────────────────────────────────────────────────────────────
def series_from_account(account, key="profile_views"):
    daily = (account or {}).get("ig_api_daily") or {}
    out = {d: _num((v or {}).get(key)) for d, v in daily.items()}
    return {d: v for d, v in out.items() if v is not None} or None


def series_from_product(product, key):
    out = {d: _num((v or {}).get(key)) for d, v in (product or {}).items()}
    return {d: v for d, v in out.items() if v is not None} or None


def ingest_trend(rows):
    """wonder-words-ai `admin_daily_trend` 응답 → {day: {visits, payments, books}}. 칸 이름이 확실치 않아 **관대하게** 읽는다 —
    날짜는 day|date|d|dt, 방문은 visits|visitors|sessions|pv, 결제는 payments|orders|paid|purchases, 책은 books|stories.
    모르는 꼴이면 빈 dict (아침 시계는 soft 라 안 멈춘다). 🔺 실제 꼴은 토큰·RPC 가 열리면 확인 필요."""
    if isinstance(rows, dict):
        for k in ("rows", "data", "days", "trend"):
            if isinstance(rows.get(k), list):
                rows = rows[k]; break
        else:
            rows = [dict(day=k, **(v or {})) for k, v in rows.items() if isinstance(v, dict)]
    out = {}
    for r in rows or []:
        if not isinstance(r, dict):
            continue
        day = next((str(r[k])[:10] for k in ("day", "date", "d", "dt", "ds") if r.get(k)), None)
        if not day or len(day) != 10:
            continue
        pick = lambda *ks: next((_num(r[k]) for k in ks if _num(r.get(k)) is not None), None)  # noqa: E731
        out[day] = {"visits": pick("visits", "visitors", "sessions", "pv", "users"),
                    "payments": pick("payments", "orders", "paid", "purchases"),
                    "books": pick("books", "stories", "books_created")}
    return out


# ── 원장 ─────────────────────────────────────────────────────────────────────
def run(root, now):
    led = os.path.join(root, "data", "insights")
    acc = _load(os.path.join(led, "_account.json")) or {}
    prod = _load(os.path.join(led, "_product_daily.json")) or {}
    s_visits = series_from_account(acc)
    s_pvisits = series_from_product(prod, "visits")
    s_pay = series_from_product(prod, "payments")
    done = []
    for p in sorted(glob.glob(os.path.join(led, "*.json"))):
        if os.path.basename(p).startswith("_"):
            continue
        rec = _load(p)
        if not rec or not rec.get("slug") or not parse_ts(rec.get("posted_at")):
            continue
        new = {"visits": attribute(rec["posted_at"], s_visits),
               "product_visits": attribute(rec["posted_at"], s_pvisits),
               "payments": attribute(rec["posted_at"], s_pay),
               "sources": {"visits": "ig_api_daily.profile_views" if s_visits else None,
                           "product": "_product_daily.json" if (s_pvisits or s_pay) else None}}
        # 🔴 리뷰 C1 (2026-10-19): 내용이 같으면 **다시 쓰지 않는다** — computed_at 만 바꿔 매 실행 원장을 더럽히면
        #    러너 워크트리의 ff-only 동기화가 막히고(주간 커밋 뒤) 러너가 멈춘다. 바뀐 블록만 새 computed_at 을 받는다.
        old = dict(rec.get("inflow") or {}); old.pop("computed_at", None)
        if old == new:
            done.append({"slug": rec["slug"], "inflow": rec.get("inflow"), "unchanged": True}); continue
        rec["inflow"] = dict(new, computed_at=now.astimezone(KST).isoformat(timespec="minutes"))
        with open(p, "w", encoding="utf-8") as f:
            json.dump(rec, f, ensure_ascii=False, indent=2)
        done.append({"slug": rec["slug"], "inflow": rec["inflow"]})
    return done


def _load(p):
    try:
        return json.load(open(p, encoding="utf-8"))
    except (json.JSONDecodeError, OSError):
        return None


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--root", default=ROOT); ap.add_argument("--json", action="store_true"); ap.add_argument("--now")
    a = ap.parse_args()
    now = parse_ts(a.now) or dt.datetime.now(KST)
    done = run(a.root, now)
    n_v = sum(1 for d in done if (d["inflow"] or {}).get("visits")); n_p = sum(1 for d in done if (d["inflow"] or {}).get("product_visits") or (d["inflow"] or {}).get("payments"))
    n_w = sum(1 for d in done if not d.get("unchanged"))
    if a.json:
        print(json.dumps(done, ensure_ascii=False, indent=1))
    print(f"✓ 귀속 {len(done)}편(다시 씀 {n_w}) — 프로필 방문 창 있음 {n_v} · 제품 창 있음 {n_p} (없으면 null · 일별 원본은 토큰·RPC 가 열려야 찬다)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
