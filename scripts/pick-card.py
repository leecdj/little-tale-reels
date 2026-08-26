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
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def _cards_dir():
    """카드 그림 폴더. 🔴 **워크트리에서 끊기는 상대 심링크**를 되살린다 (2026-08-25).

    `brand/assets/cards` 는 옆 레포로 가는 상대 심링크다:
        ../../../wonder-words-ai/public/assets/choice-cards
    본 체크아웃(`~/dev/little-tale-marketing/`)에서는 `../../../` 가 `~/dev/` 라 맞다.
    그런데 워크트리는 `.claude/worktrees/<이름>/` 이라 **깊이가 3단 더 깊고**, 같은
    상대 경로가 엉뚱한 곳을 가리켜 **링크가 끊긴다.**

    실측: 이 스위트가 본 체크아웃에서는 통과하고 워크트리에서는 실패했다. 그래서
    「main 이 빨간불」로 오진됐다 — 빨간 건 main 이 아니라 **워크트리에서 본 것**이었다.
    CLAUDE.md §커밋 위생 8 이 워크트리를 강제하므로 이 함정은 앞으로 계속 밟힌다.
    👉 끊겨 있으면 **본 작업 트리 기준**으로 다시 찾는다(`--git-common-dir` 의 부모).
    """
    p = os.path.join(ROOT, "brand", "assets", "cards")
    if os.path.isdir(p):
        return p
    try:
        common = subprocess.run(["git", "-C", ROOT, "rev-parse", "--git-common-dir"],
                                capture_output=True, text=True, timeout=5).stdout.strip()
        if common:
            main_root = os.path.dirname(os.path.abspath(os.path.join(ROOT, common)))
            q = os.path.join(main_root, "brand", "assets", "cards")
            if os.path.isdir(q):
                return q
    except Exception:
        pass
    return p          # 못 찾으면 원래 경로 — 부르는 쪽이 제 에러를 낸다


CARDS = _cards_dir()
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
