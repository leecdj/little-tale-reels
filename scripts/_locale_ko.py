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
# 🔴 아래 셋도 `CAP_WIDTH_MAX` 와 **같은 성격**이다 — 한국어 화면에서 픽셀로 잰 값이라
#    라틴 자면(Quicksand)에서는 다시 재야 한다. 그래서 en 표에서는 `None` 이고,
#    소비 지점(`check-storyboard.measured()`)이 큰 소리로 죽는다.
LABEL_WIDTH_MAX = 15.0          # 판 글귀 한 줄 (판 폭 62% 실측)
# 🔴 **정수다.** S54 메시지가 이 값을 그대로 찍는데(「… — 24 이하다」) 24.0 으로 두면
#    한국어 편의 판정 문구가 한 글자 달라진다 — 회귀 0 이 깨진다.
BADGE_WIDTH_MAX = 24            # 연구 배지 pill (2.9cqw × 안전폭 84%)
CAP_WIDTH_OLD = 19.0            # 실측 전 값 — 신설일 이전 재고에만 쓴다

ORDINAL_RE = re.compile(r"^(\d+위|첫째|둘째|셋째|넷째|다섯째)[,·]?\s")
ORDINAL_WORDS = ["첫째", "둘째", "셋째", "넷째", "다섯째"]


def ordinal_word(kind, rank):
    if kind == "rank":
        return f"{rank}위"
    return ORDINAL_WORDS[min(max(int(rank or 1) - 1, 0), len(ORDINAL_WORDS) - 1)]


# 🔴 어투 위반 메시지를 표가 든다 — 「합니다체」는 한국어에만 있는 말이라
#    공유 코드가 이 낱말을 찍으면 영문 편에서 **엉뚱한 규칙 이름**이 나간다.
#    `{hit}` 자리에 잡힌 조각이 들어간다. 🔴 문구를 고치면 한국어 판정이 달라진다.
STYLE_RULE_NOTE = "합니다체 '{hit}' — 해요체 하나 (절대룰 1)"


def style_violations(text):
    """합니다체를 찾는다 (절대룰 1 · ADR-0001).

    받침 ㅂ + 니다 로 판정한다 — `합니다|습니다|입니다` 셋만 보면
    갑니다·나옵니다·모릅니다를 통째로 놓친다."""
    return [m.group(0) for m in re.finditer(r"([가-힣])니다", text or "")
            if (ord(m.group(1)) - 0xAC00) % 28 == 17]
