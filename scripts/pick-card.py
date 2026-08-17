#!/usr/bin/env python3
"""감정 태그 → 제품 에셋 카드 1장 선정.

왜 필요한가: 밀리 포즈를 매번 새로 생성하지 않고 제품 에셋 823장에서 골라 쓴다.
같은 카드가 연속으로 나오면 그리드가 도배돼 보이므로 --exclude로 최근 사용분을 뺀다.

사용법:
  pick-card.py 호기심
  pick-card.py 기쁨 --theme 가족 --exclude a.webp,b.webp
"""
import argparse
import json
import os
import random
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CARDS = os.path.join(ROOT, "brand", "assets", "cards")
MAP = os.path.join(ROOT, "brand", "card-map.json")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("emotion")
    ap.add_argument("--theme", default=None)
    ap.add_argument("--exclude", default="")
    a = ap.parse_args()

    with open(MAP, encoding="utf-8") as f:
        m = json.load(f)

    slots = m["emotions"].get(a.emotion)
    if not slots:
        sys.exit(f"알 수 없는 감정: {a.emotion} (가능: {', '.join(m['emotions'])})")

    theme_prefix = m["themes"].get(a.theme) if a.theme else None
    excluded = {x.strip() for x in a.exclude.split(",") if x.strip()}

    pool = []
    for name in os.listdir(CARDS):
        if not name.endswith(".webp") or name in excluded:
            continue
        if theme_prefix and not name.startswith(theme_prefix + "."):
            continue
        # 슬롯은 파일명 안에 점으로 구분돼 들어 있다: growth.ep0.obstacle.a.webp
        parts = name[:-5].split(".")
        if any(s in parts for s in slots):
            pool.append(name)

    if not pool:
        sys.exit(f"조건에 맞는 카드 없음: emotion={a.emotion} theme={a.theme}")

    # 재현 가능성보다 다양성이 중요하다 — 매 호출 무작위
    print(random.choice(sorted(pool)))


if __name__ == "__main__":
    main()
