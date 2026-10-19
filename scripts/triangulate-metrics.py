#!/usr/bin/env python3
"""삼각 대조 — 같은 릴스의 같은 지표를 세 출처(Buffer · 앱 캡처 · 인스타 API)로 견준다 (설계서 §3-9 D4 · P3 Task 5 · 2026-10-19).

왜: 보드의 숫자가 «누구 말»인지 모르면 믿을 수 없다. 지금은 Buffer 글 **상태**만 대조하지 **수치**는 안 한다. 같은 편의 views·reach·
  saves·shares 를 최상위(Buffer 가 되파는 인스타 지표) · `hand`(앱 캡처) · `ig_api`(공식 API)로 놓고 ±2% 밖이면 빨간 줄이다.
  🔴 출처가 둘 미만이면 `ok: null` — «모른다»지 «맞다»가 아니다. 출처마다 측정 시각이 달라 수치가 자라는 건 당연하니, 2% 는 «같은 날» 기준이고
  오래된 캡처와 오늘 Buffer 가 어긋나는 건 **캡처 시각**을 보고 사람이 판단한다(pairs 에 시각을 같이 적는다).
🔴 원장의 `triangulation` 블록만 쓴다. git 안 씀. 네트워크 안 씀(원장에 이미 적힌 것만 본다).

사용법:
  python3 scripts/triangulate-metrics.py [--root R] [--json] [--tol 0.02]     불일치가 하나라도 있으면 exit 1 (러너가 띠에 빨간 줄)
"""
import argparse, datetime as dt, glob, json, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
KST = dt.timezone(dt.timedelta(hours=9))
TOL = 0.02
# 지표 → 출처별 칸 이름 (Buffer 최상위는 공유를 `sends` 로 적는다 · API 는 `shares`)
METRICS = {"views": {"buffer": "views", "hand": "views", "ig_api": "views"},
           "reach": {"buffer": "reach", "hand": "reach", "ig_api": "reach"},
           "saves": {"buffer": "saves", "hand": "saves", "ig_api": "saves"},
           "shares": {"buffer": "sends", "hand": "sends", "ig_api": "shares"}}


def _num(v):
    return float(v) if isinstance(v, (int, float)) and not isinstance(v, bool) else None


MAX_SKEW_H = 24   # 두 출처의 측정 시각이 이보다 멀면 «못 견준다»(ok None) — 지표는 자라므로 다른 날의 수를 같은 자로 재면 거짓 빨강이다 (실측 2026-10-19 · 18편 중 8편)


def _hours_between(a, b):
    try:
        ta = dt.datetime.fromisoformat(str(a).replace("Z", "+00:00")); tb = dt.datetime.fromisoformat(str(b).replace("Z", "+00:00"))
    except (ValueError, TypeError):
        return None
    if ta.tzinfo is None: ta = ta.replace(tzinfo=KST)
    if tb.tzinfo is None: tb = tb.replace(tzinfo=KST)
    return abs((ta - tb).total_seconds()) / 3600.0


def compare(values, tol=TOL, ats=None):
    """values = {출처: 값|None} · ats = {출처: 측정 시각|None}. 있는 출처가 둘 미만이면 ok None.
    짝의 측정 시각이 둘 다 있고 MAX_SKEW_H 보다 멀면 그 짝은 안 견준다(skipped). 견줄 짝이 없으면 ok None.
    견준 짝의 상대차(큰 값 분모) 최댓값이 tol 이하면 True."""
    ats = ats or {}
    have = [(k, _num(v)) for k, v in values.items() if _num(v) is not None]
    if len(have) < 2:
        return {"ok": None, "spread": None, "pairs": [], "skipped": [], "n": len(have), "why": "출처가 둘 미만"}
    pairs, skipped, worst = [], [], 0.0
    for i in range(len(have)):
        for j in range(i + 1, len(have)):
            (a, va), (b, vb) = have[i], have[j]
            gap = _hours_between(ats.get(a), ats.get(b)) if (ats.get(a) and ats.get(b)) else None
            if gap is not None and gap > MAX_SKEW_H:
                skipped.append({"a": a, "b": b, "gap_h": round(gap, 1)}); continue
            big = max(abs(va), abs(vb))
            rel = (abs(va - vb) / big) if big else 0.0
            worst = max(worst, rel)
            pairs.append({"a": a, "b": b, "va": va, "vb": vb, "rel": round(rel, 4), "gap_h": (round(gap, 1) if gap is not None else None)})
    if not pairs:
        return {"ok": None, "spread": None, "pairs": [], "skipped": skipped, "n": len(have), "why": f"측정 시각이 {MAX_SKEW_H}h 넘게 달라 못 견준다"}
    return {"ok": worst <= tol, "spread": round(worst, 4), "pairs": pairs, "skipped": skipped, "n": len(have), "why": None}


def triangulate(rec, tol=TOL):
    out = {}
    hand, api = rec.get("hand") or {}, rec.get("ig_api") or {}
    for metric, cols in METRICS.items():
        vals = {"buffer": rec.get(cols["buffer"]), "hand": hand.get(cols["hand"]), "ig_api": api.get(cols["ig_api"])}
        ats = {"buffer": rec.get("measured_at"), "hand": hand.get("measured_at"), "ig_api": api.get("measured_at")}
        c = compare(vals, tol, ats)
        c["at"] = ats
        out[metric] = c
    return out


def run(root, tol, now):
    led = os.path.join(root, "data", "insights")
    mism, done = [], 0
    for p in sorted(glob.glob(os.path.join(led, "*.json"))):
        if os.path.basename(p).startswith("_"):
            continue
        try:
            rec = json.load(open(p, encoding="utf-8"))
        except (json.JSONDecodeError, OSError):
            continue
        if not rec.get("slug"):
            continue
        tg = triangulate(rec, tol)
        # 🔴 리뷰 C1: 내용이 같으면 다시 쓰지 않는다(computed_at 재도장 금지 — 러너 워크트리의 ff-only 가 막힌다)
        old = dict(rec.get("triangulation") or {}); old.pop("computed_at", None)
        if old != tg:
            rec["triangulation"] = dict(tg, computed_at=now.astimezone(KST).isoformat(timespec="minutes"))
            with open(p, "w", encoding="utf-8") as f:
                json.dump(rec, f, ensure_ascii=False, indent=2)
        done += 1
        bad = [m for m in METRICS if tg[m]["ok"] is False]
        if bad:
            mism.append({"slug": rec["slug"], "metrics": bad, "spread": {m: tg[m]["spread"] for m in bad}})
    return done, mism


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--root", default=ROOT); ap.add_argument("--json", action="store_true"); ap.add_argument("--tol", type=float, default=TOL)
    ap.add_argument("--now")
    a = ap.parse_args()
    now = dt.datetime.fromisoformat(a.now) if a.now else dt.datetime.now(KST)
    if now.tzinfo is None:
        now = now.replace(tzinfo=KST)
    done, mism = run(a.root, a.tol, now)
    if a.json:
        print(json.dumps(mism, ensure_ascii=False, indent=1))
    print(f"{'🔴' if mism else '✓'} 삼각 대조 {done}편 · 불일치 {len(mism)}편 (허용 ±{a.tol:.0%})")
    for m in mism:
        print(f"  🔴 {m['slug']} — " + " · ".join(f"{k} {v:.1%}" for k, v in m["spread"].items()))
    return 1 if mism else 0


if __name__ == "__main__":
    sys.exit(main())
