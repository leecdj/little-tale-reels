#!/usr/bin/env python3
"""미국 영어 표.

🔴 안 잰 값은 `None` 으로 둔다 (절대룰 7). 소비자가 큰 소리로 실패해야 하고,
   «그럴듯한 기본값»으로 조용히 통과하면 안 된다.
"""
import re

NAME = "en"

# 🔴 라틴 전용이라 «한글 한 자» 단위가 그대로는 안 맞는다. 서체도 Gowun Dodum →
#    Quicksand 로 바뀐다. T6 캘리브레이션이 이 셋을 실측으로 채운다.
CAP_W_SPACE, CAP_W_LATIN = 0.35, 0.55   # 🔴 잠정 — T6 가 덮어쓴다
CAP_WIDTH_MAX = None                    # 🔴 안 쟀다. 소비자가 큰 소리로 실패한다
VOICE_SPEED = 1.25                      # 🔴 잠정 — T12 가 청음·실측으로 확정한다
SPEECH_CAL = {}                         # 🔴 영어 회귀 없음. T12 가 첫 편을 굽고 채운다

# 🔴 한국어 화면에서 픽셀로 잰 값들이다 — 라틴 자면에서 그대로 쓸 수 없다.
#    `None` 으로 둔다: 소비자가 큰 소리로 실패해야 하고, 그럴듯한 기본값으로
#    조용히 통과하면 안 된다 (절대룰 7). T6 캘리브레이션이 채운다.
LABEL_WIDTH_MAX = None                  # 🔴 안 쟀다
BADGE_WIDTH_MAX = None                  # 🔴 안 쟀다
CAP_WIDTH_OLD = None                    # 🔴 영어 재고가 없다 — 소급 상한이라는 게 아직 없다

ORDINAL_RE = re.compile(r"^(#\d+|First|Second|Third|Fourth|Fifth)[,.]?\s")
ORDINAL_WORDS = ["First", "Second", "Third", "Fourth", "Fifth"]

# docs/EN-VOICE.md 가 권위다. 여기는 그 기계 강제분이다.
# 🔴 **이름이 소문자인 이유** — 로케일 «표»의 계약은 `_locale.test.sh` 가 보는
#    «두 모듈의 대문자 이름 집합이 같다»이다. 아래 셋은 표가 아니라 en 쪽
#    `style_violations` 의 재료라 ko 에 짝이 없다. 대문자로 두면 그 검사가
#    ko 에 빈 껍데기 세 개를 심으라고 요구하게 된다 — 표에 «안 쓰는 이름»이
#    늘어나는 건 이 레포가 §9 에서 경계하는 «헛도는 계약»의 시작이다.
_forbidden_openers = ("As a parent,", "In today's world,", "It's important to", "Studies show")
_forbidden_phrases = ("You should",)
# 축약을 안 하면 즉시 stiff 하다 — 영어 어투 규격의 1번
_uncontracted = ("It is ", "you are ", "do not ", "does not ", "did not ",
                 "cannot ", "will not ", "they are ", "that is ")


# 🔴 「합니다체」는 한국어에만 있는 말이다 — 영문 편에는 영문 규격 이름을 찍는다.
STYLE_RULE_NOTE = "어투 위반 '{hit}' — docs/EN-VOICE.md 규격이다 (금지 오프너 · 훈계형 · 축약 안 함)"


def ordinal_word(kind, rank):
    if kind == "rank":
        return f"#{rank}"
    return ORDINAL_WORDS[min(max(int(rank or 1) - 1, 0), len(ORDINAL_WORDS) - 1)]


def style_violations(text):
    t = text or ""
    hits = [p for p in _forbidden_openers if t.startswith(p)]
    hits += [p for p in _forbidden_phrases if p in t]
    hits += [p.strip() for p in _uncontracted if p in t or t.startswith(p.capitalize())]
    return hits


# ── 캡션·첫 댓글 문법 (T8) — 계획 문서가 준 en 값 그대로 (한국어는 실측·이 값은 설계) ──
# 🔴 이 넷은 `CAP_WIDTH_MAX` 류(픽셀 실측)와 다르다 — 화면에 대고 잰 값이 아니라
#    어휘·문법 설계값이라 계획 단계에서 정할 수 있다. 그래도 **실측이 아니므로**
#    Phase 2 파일럿에서 실제 영문 캡션을 몇 편 굽고 나면 다시 볼 값들이다.
EMOJI_RANGE_MIN, EMOJI_RANGE_MAX = 2, 4
READER_ADDRESS = ("do you", "have you", "does your", "how do you", "what do you")
ASK_SPLIT = (", or ", "? Or ", " or do you ")
HASHTAGS_ALLOWED = False        # 🔴 한국 규칙을 물려받는다. 뒤집으려면 실측 근거로 ADR (스펙 §8)
