#!/usr/bin/env python3
"""첫마디 후보 목록 → `mkt_hooks` 행 (ADR-0755 D1 · P5 Task 2 · 2026-10-29).

왜: 월요일 07:30 제안자(`cockpit-propose` 3-1)가 reel-writer 의 첫마디 표를 받아 `/admin` 「첫마디 고르기」에 올린다.
  행의 꼴·번호(uuid4)·검사(18자 · 중복 · 개수)가 한 곳에 있어야 화면과 러너(`picked` 선점 · ADR-0755 D2)가 같은 것을 본다.
  🔴 LLM 산출을 그대로 올리지 않는다 — 18자 넘는 첫마디(자막 자 · `littletale-script` §1)와 같은 첫마디 둘은 **버리고 stderr 에 적는다.**

입력(`--from`): `[{line, reason, fun, source?, topic?, axis?, hyp?, material?: [{src, quote≤80, url?}]}]` 또는 `{"hooks": [...]}`.
출력(`--out`): `[{id(uuid4), week, line, reason, fun, source|null, status:"pending", by, doc:{topic, axis, hyp, material, week_by}, at, updated_at}]`
  → `python3 scripts/supabase-mirror.py --hooks <out>` 이 `mkt_hooks` 에 id 로 병합한다.
종료: 0 · 2 후보 0건(또는 입력을 못 읽음) · 사용법.

사용법:
  python3 scripts/hooks-pack.py --week 2026-11-02 --from "$T/hooks.json" --out "$T/rows.json" [--limit 6] [--by cockpit-propose] [--now <ISO>]
"""
import argparse, datetime as dt, json, os, sys, uuid

KST = dt.timezone(dt.timedelta(hours=9))
MAX_LINE = 18
DOC_KEYS = ("topic", "axis", "hyp", "material")


def _now():
    return dt.datetime.now(KST).isoformat(timespec="minutes")


def _load(path):
    data = json.load(open(path, encoding="utf-8"))
    if isinstance(data, dict):
        data = data.get("hooks") or data.get("candidates") or []
    return [c for c in (data or []) if isinstance(c, dict)]


def pack(cands, week, by="cockpit-propose", limit=6, now=None):
    """(rows, dropped) — dropped = [(line, 이유)]. 순서는 입력 순서 그대로 · 한도 넘침도 dropped 에 적는다."""
    now = now or _now()
    rows, dropped, seen = [], [], set()
    for c in cands:
        line = str(c.get("line") or "").strip()
        if not line:
            dropped.append((line, "빈 첫마디")); continue
        if len(line) > MAX_LINE:
            dropped.append((line, f"{MAX_LINE}자 넘음({len(line)}자)")); continue
        if line in seen:
            dropped.append((line, "중복")); continue
        if len(rows) >= limit:
            dropped.append((line, f"한도 {limit}개 넘침")); continue
        seen.add(line)
        doc = {k: c.get(k) for k in DOC_KEYS}
        doc["material"] = [{"src": m.get("src"), "quote": str(m.get("quote") or "")[:80], **({"url": m["url"]} if m.get("url") else {})}
                           for m in (doc.get("material") or []) if isinstance(m, dict)]
        doc["week_by"] = by
        rows.append({"id": str(uuid.uuid4()), "week": week, "line": line, "reason": c.get("reason"), "fun": c.get("fun"),
                     "source": c.get("source"), "status": "pending", "by": by, "doc": doc, "at": now, "updated_at": now})
    return rows, dropped


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--week", required=True, help="그 주 월요일 YYYY-MM-DD")
    ap.add_argument("--from", dest="src", required=True, metavar="JSON"); ap.add_argument("--out", required=True)
    ap.add_argument("--limit", type=int, default=6); ap.add_argument("--by", default="cockpit-propose"); ap.add_argument("--now")
    a = ap.parse_args()
    try:
        d = dt.date.fromisoformat(a.week)
    except ValueError:
        print(f"❌ --week 는 YYYY-MM-DD 여야 해요 (받음: {a.week})", file=sys.stderr); return 2
    if d.weekday() != 0:
        print(f"🔺 --week {a.week} 는 월요일이 아니에요(그 주 월요일은 {d - dt.timedelta(days=d.weekday())}) — 그대로 적어요", file=sys.stderr)
    try:
        cands = _load(a.src)
    except (OSError, json.JSONDecodeError) as e:
        print(f"❌ 후보 파일을 못 읽었어요: {e}", file=sys.stderr); return 2
    rows, dropped = pack(cands, a.week, by=a.by, limit=a.limit, now=a.now)
    for line, why in dropped:
        print(f"  🔺 버림 [{line}] — {why}", file=sys.stderr)
    if not rows:
        print("❌ 후보 0건 — 올릴 첫마디가 없어요", file=sys.stderr); return 2
    with open(a.out, "w", encoding="utf-8") as f:
        f.write(json.dumps(rows, ensure_ascii=False, indent=1) + "\n")
    print(f"✓ {a.out} — 첫마디 {len(rows)}행 (week {a.week} · 버림 {len(dropped)})")
    return 0


if __name__ == "__main__":
    sys.exit(main())
