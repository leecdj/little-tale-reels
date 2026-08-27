#!/usr/bin/env python3
"""recent-reels.py — 최근 릴스 편들의 다양성 축을 뽑는다 (기둥·테마·형식·질문).

해결하는 것: `make-reel` Phase 1 은 "최근 3편의 기둥·테마·질문을 먼저 읽는다"고
지시하면서 **`data/log.jsonl` 을 가리키고 있었다.** 릴스는 게시 0편이라 그 파일에
`type:"reel"` 줄이 하나도 없다 — 에이전트는 빈 결과를 받고 아무 경고 없이 다음으로
갔다. 그래서 재고 3편의 `theme` 가 **전부 «가족»** 이 됐는데도 아무도 몰랐다
(2026-08-18 확인). 규칙이 있는데 근거가 비어 있으면 규칙이 없는 것과 같다.

진실은 **재고 폴더**다 — `check-storyboard.py` 의 `format_history()` 와 **같은 출처**를
쓴다. 두 곳이 갈리면 안 되므로 읽는 대상(`drafts/` + `approved/` 의 `storyboard.json`
→ `meta`)을 맞춰 둔다.

🔴 그 `format_history()` 는 이제 **아무 검사도 막지 않는다** — S12(형식 로테이션)가
폐기됐다(ADR-0077). 남은 건 「릴스 이력의 진실은 재고 폴더」라는 정의뿐이고,
이 스크립트가 그 정의의 유일한 소비자다.

⚠️ `_archive/` 는 일부러 안 읽는다 — 치운 편은 이력에서 빠지는 게 맞다
(`format_history()` 와 같은 판단).

사용:
  python3 scripts/recent-reels.py            # 최근 3편
  python3 scripts/recent-reels.py -n 5       # 최근 5편
  python3 scripts/recent-reels.py --axis theme   # 그 축의 값만 (중복 확인용)

의존성: python3 표준 라이브러리만.
"""
import argparse
import glob
import json
import os
import sys

AXES = ("pillar", "theme", "format", "casting", "ask")


def recent(root=".", n=3):
    """오래된 것부터 정렬한 뒤 뒤에서 n편. 폴더명이 날짜로 시작해 이름순 = 시간순."""
    rows = []
    for base in ("drafts", "approved"):
        pattern = os.path.join(root, "output", base, "*", "storyboard.json")
        for path in glob.glob(pattern):
            try:
                meta = (json.load(open(path, encoding="utf-8")) or {}).get("meta") or {}
            except (OSError, ValueError):
                continue          # 깨진 한 편이 전체를 죽이면 안 된다
            slug = os.path.basename(os.path.dirname(path))
            rows.append((slug, {a: meta.get(a) for a in AXES}))
    rows.sort(key=lambda r: r[0])
    return rows[-n:] if n > 0 else rows


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("-n", type=int, default=3, help="최근 몇 편 (0=전부)")
    ap.add_argument("--root", default=".", help="레포 루트 (테스트가 픽스처를 가리킬 때 쓴다)")
    ap.add_argument("--axis", choices=AXES, help="이 축의 값만 한 줄씩 — 중복 확인용")
    a = ap.parse_args()

    rows = recent(a.root, a.n)
    if not rows:
        print("최근 릴스 없음 — 재고가 비어 있다 (첫 편이면 무엇이든 된다)", file=sys.stderr)
        return 0

    if a.axis:
        for _, meta in rows:
            print(meta.get(a.axis) or "")
        # 겹치면 조용히 넘어가지 않는다 — 이게 이 스크립트를 만든 이유다
        vals = [meta.get(a.axis) for _, meta in rows if meta.get(a.axis)]
        if len(vals) > 1 and len(set(vals)) == 1:
            print(f"⚠️  최근 {len(vals)}편의 {a.axis} 가 전부 '{vals[0]}' 다 — 축을 바꿔라",
                  file=sys.stderr)
        return 0

    for slug, meta in rows:
        print(f"{slug}")
        for ax in AXES:
            print(f"   {ax:8} {meta.get(ax) or '—'}")
    for ax in ("pillar", "theme", "format"):
        vals = [meta.get(ax) for _, meta in rows if meta.get(ax)]
        if len(vals) > 1 and len(set(vals)) == 1:
            print(f"⚠️  최근 {len(vals)}편의 {ax} 가 전부 '{vals[0]}' 다 — 축을 바꿔라",
                  file=sys.stderr)
    return 0


if __name__ == "__main__":
    sys.exit(main())
