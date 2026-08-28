#!/usr/bin/env python3
"""게시 실측 정렬 — 주제 선정(make-reel Phase 1-0)이 처음 읽는 표 (ADR-0114 D1).

`data/insights/*.json` 을 조회수(없으면 도달) 내림차순으로 찍는다. **정렬만 한다** —
가중치·점수화는 표본 20편까지 만들지 않는다(ADR-0114 «하지 않는 것»). 축 판정
(속마음 번역인가)은 사람이 한다: 제목·컨셉이 «아이 행동·말 → 진짜 이유»인가.
배수·1급 지표 읽는 법은 `data/insights/README.md` 가 권위다.
"""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def main():
    rows = []
    for p in sorted((ROOT / "data" / "insights").glob("*.json")):
        try:
            rows.append(json.loads(p.read_text(encoding="utf-8")))
        except (json.JSONDecodeError, OSError) as e:
            print(f"⚠️ {p.name}: 못 읽음 ({e})")

    def num(x):
        return x if isinstance(x, (int, float)) else None

    rows.sort(key=lambda d: num(d.get("views")) or num(d.get("reach")) or -1,
              reverse=True)

    print(f"게시 실측 {len(rows)}편 — 조회수(없으면 도달) 내림차순 · 원장: data/insights/")
    print(f"{'조회':>6} {'도달':>6} {'팔로우':>4}  {'화자':<7}{'형식':<5}슬러그")
    for d in rows:
        cell = lambda k, w: f"{d.get(k):>{w}}" if num(d.get(k)) is not None else f"{'—':>{w}}"
        print(f"{cell('views', 6)} {cell('reach', 6)} {cell('follows', 4)}  "
              f"{str(d.get('speaker') or '—'):<7}{str(d.get('format') or '—'):<5}"
              f"{d.get('slug', '?')}")
    print("\n🔴 축 판정은 사람이 한다 — 상위 편의 공통 프레임(속마음 번역)은 ADR-0114 Context.")
    print("   표본 5편 미만 지표는 배수를 만들지 않는다 (insights README).")


if __name__ == "__main__":
    main()
