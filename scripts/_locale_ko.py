#!/usr/bin/env python3
"""한국어 표. 🔴 값은 전부 «지금 돌고 있는 것»에서 그대로 옮긴다 — 회귀 0."""
import re

NAME = "ko"

# 🔴 아래는 전부 `check-storyboard.py` 에서 **복사**한 값이다 — 다시 정하지 않았다.
#    근거·이력(왜 27.0 인가, 왜 속도별로 따로 재는가)은 그 파일 머리 주석이 계속 권위다.
CAP_W_SPACE, CAP_W_LATIN = 0.35, 0.55
CAP_WIDTH_MAX = 27.0
VOICE_SPEED = 1.25
SPEECH_CAL = {                  # SPEED: (기울기, 상수항) — 실측 회귀
    1.3: (0.1097, 0.2914),      # 2026-08-23 · 46줄 · 평균오차 0.26초
    1.6: (0.0799, 0.2550),      # 2026-08-25 재측정 · 44줄 · 평균오차 0.20초 · 최대 0.84초
}
ORDINAL_RE = re.compile(r"^(\d+위|첫째|둘째|셋째|넷째|다섯째)[,·]?\s")
ORDINAL_WORDS = ["첫째", "둘째", "셋째", "넷째", "다섯째"]


def ordinal_word(kind, rank):
    if kind == "rank":
        return f"{rank}위"
    return ORDINAL_WORDS[min(max(int(rank or 1) - 1, 0), len(ORDINAL_WORDS) - 1)]


def style_violations(text):
    """합니다체를 찾는다 (절대룰 1 · ADR-0001).

    받침 ㅂ + 니다 로 판정한다 — `합니다|습니다|입니다` 셋만 보면
    갑니다·나옵니다·모릅니다를 통째로 놓친다."""
    return [m.group(0) for m in re.finditer(r"([가-힣])니다", text or "")
            if (ord(m.group(1)) - 0xAC00) % 28 == 17]
