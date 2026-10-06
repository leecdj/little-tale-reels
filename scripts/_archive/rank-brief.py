#!/usr/bin/env python3
"""브리프 주제 판 — 「무엇으로 만들 수 있나」를 센다.

🔴 **점수를 매기지 않는다.** [ADR-0114](../../docs/decisions/_archive/0114-reel-system-v2-mindreading-axis-and-cast.md)
   가 릴스에서 세운 규율 그대로다 — 「정렬만 한다. 가중치·점수화는 표본 20편까지 만들지
   않는다」. 브리프는 게시 실측이 **0편**이라 더하다. 지금 점수를 지어내면 그 점수가
   다음 편의 근거가 되고, 아무도 그게 어디서 왔는지 못 찾는다.

   대신 **재고를 센다**: 어떤 근거가 아직 안 쓰였나 · 무엇이 곧 만료되나 ·
   다음 편에 못 쓰는 훅 극은 무엇인가. 고르는 것은 사람이다.

왜 이게 주제 선정인가:
   이 트랙에서 편을 못 만드는 이유는 «아이디어가 없어서»가 아니라 **«근거가 없어서»**다.
   1차 출처를 못 찾으면 그 주제는 못 만든다(2026-09-03 실측 — 이 축에서 제일 후킹이
   센 수치 둘이 그렇게 떨어졌다). 그래서 재고표가 곧 주제 후보다.

사용법:
   python3 scripts/rank-brief.py
   python3 scripts/rank-brief.py --today 2026-09-03
"""
import argparse
import datetime
import json
import os
import re

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FACTS = os.path.join(ROOT, "data/facts-index.json")
DRAFTS = os.path.join(ROOT, "output/drafts")
DATE_RE = re.compile(r"^\d{4}-\d{2}-\d{2}$")
SOON_DAYS = 90          # 만료 임박선
FLOOR = 3               # 미사용 근거가 이 밑이면 «주제를 못 고른다»
HOOKS = {"N": "뉴스형", "Q": "질문형", "G": "격차형"}


def briefs():
    """이미 만든 브리프 편 — 슬러그 순(= 시간 순)."""
    out = []
    if not os.path.isdir(DRAFTS):
        return out
    for slug in sorted(os.listdir(DRAFTS)):
        p = os.path.join(DRAFTS, slug, "brief.json")
        if not os.path.exists(p):
            continue
        try:
            d = json.load(open(p, encoding="utf-8"))
        except (OSError, ValueError):
            continue
        hook = next((s.get("hook_type") for s in d.get("slides") or []
                     if s.get("t") == "cover"), None)
        used = sorted({s["fact"] for s in d.get("slides") or [] if s.get("fact")})
        out.append({"slug": slug, "hook": hook, "used": used})
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--today", default=datetime.date.today().isoformat())
    a = ap.parse_args()
    today = a.today

    if not os.path.exists(FACTS):
        print("❌ 근거 색인이 없다 — 먼저 `python3 scripts/index-facts.py`")
        return 2
    rows = (json.load(open(FACTS, encoding="utf-8")) or {}).get("rows") or {}
    made = briefs()
    used_all = {f for b in made for f in b["used"]}

    def alive(r):
        e = r.get("expires") or ""
        return not (DATE_RE.match(e) and e <= today)

    live = {k: v for k, v in rows.items() if alive(v)}
    free = {k: v for k, v in live.items() if k not in used_all}

    print(f"▶ 브리프 재고판 ({today})\n")
    print(f"  근거 원장 {len(rows)}행 · 유효 {len(live)} · **안 쓴 것 {len(free)}**")
    print(f"  만든 편 {len(made)}편\n")

    # ── 안 쓴 근거 = 다음 편의 재료 ────────────────────────────────────────
    print("── 안 쓴 근거 (여기서 주제를 고른다) ──")
    if not free:
        print("  (없음)")
    for k, v in sorted(free.items()):
        claim = re.sub(r"\*\*|🆕|\s+", " ", v.get("claim", "")).strip()
        print(f"  {k}  tier{v.get('tier')}·{v.get('verify')}  {claim[:76]}")
    print()

    # ── 만료 임박 ─────────────────────────────────────────────────────────
    soon = []
    for k, v in live.items():
        e = v.get("expires") or ""
        if DATE_RE.match(e):
            left = (datetime.date.fromisoformat(e) - datetime.date.fromisoformat(today)).days
            if left <= SOON_DAYS:
                soon.append((left, k, e))
    if soon:
        print("── 🔺 만료 임박 (재확인하거나, 지금 쓰거나) ──")
        for left, k, e in sorted(soon):
            print(f"  {k}  {e} 까지 {left}일")
        print()

    # ── 훅 로테이션 — 다음 편에 못 쓰는 극 ────────────────────────────────
    recent = [b["hook"] for b in reversed(made) if b["hook"]][:2]
    blocked = recent[0] if len(recent) == 2 and recent[0] == recent[1] else None
    print("── 표지 훅 극 ──")
    print(f"  최근 2편: {' · '.join(recent) if recent else '(없음)'}")
    if blocked:
        print(f"  🔴 다음 편에 **{blocked}({HOOKS.get(blocked,'')})는 못 쓴다** — 3연속 금지 (E12)")
    else:
        print(f"  쓸 수 있는 극: {' · '.join(f'{k}({v})' for k, v in HOOKS.items())}")
    print()

    # ── 재고 바닥 경고 ────────────────────────────────────────────────────
    if len(free) < FLOOR:
        print(f"🔴 안 쓴 근거가 {len(free)}행이다 (바닥선 {FLOOR}).")
        print("   주제를 고르기 전에 **근거부터 적재한다** — 이 트랙이 막히는 자리는")
        print("   아이디어가 아니라 1차 출처다. docs/EXTERNAL-FACTS.md 의 id 표에 적고")
        print("   `python3 scripts/index-facts.py` 를 돌린다.")
    else:
        print(f"✅ 안 쓴 근거 {len(free)}행 — 주제를 고를 수 있다")
    print("\n🔴 점수는 없다. 고르는 것은 사람이다 (ADR-0114 규율).")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
