#!/usr/bin/env python3
"""한국어 표. 🔴 값은 전부 «지금 돌고 있는 것»에서 그대로 옮긴다 — 회귀 0."""
import importlib.util
import os
import re

NAME = "ko"

# 🔴 아래는 전부 `check-storyboard.py` 에서 **복사**한 값이다 — 다시 정하지 않았다.
#    근거·이력(왜 27.0 인가, 왜 속도별로 따로 재는가)은 그 파일 머리 주석이 계속 권위다.
CAP_W_SPACE, CAP_W_LATIN = 0.35, 0.55
CAP_WIDTH_MAX = 27.0
VOICE_SPEED = 1.25
# 🔴 **회귀 숫자는 이 파일에 없다** (2026-08-31 병합 · ADR-0132).
#    `scripts/speech-rate.py` 의 `BY_SPEED` 가 «자막 폭 → 낭독 초»의 **유일한 원장**이다 —
#    같은 표를 `plan-clips.py` 도 읽으므로 사본을 만들면 갈린다 (CLAUDE.md §5).
#    여기 옛 사본({1.3, 1.6})은 그 원장이 «옛 SPEECH_CAL 그대로»라고 적고 이미 품고 있고,
#    원장엔 지금 쓰는 1.25 의 실측(n=48 · 평균오차 0.137초)까지 있다.
#    🔴 그러니 이 이름이 하는 일은 **언어 갈래 하나**다: ko 는 원장을 그대로 가리키고,
#       en 은 `{}` 라 `check-storyboard.speech_ab()` 가 큰 소리로 죽는다 (절대룰 7).
#    새 속도를 재면 **원장에** 줄을 넣는다 — 여기가 아니다.
_sr_spec = importlib.util.spec_from_file_location(
    "_speech_rate", os.path.join(os.path.dirname(os.path.abspath(__file__)), "speech-rate.py"))
_sr = importlib.util.module_from_spec(_sr_spec)
_sr_spec.loader.exec_module(_sr)
SPEECH_CAL = _sr.BY_SPEED       # 실효속도: (기울기, 상수항) — 사본이 아니라 원장 그 자체
# 🔴 아래 셋도 `CAP_WIDTH_MAX` 와 **같은 성격**이다 — 한국어 화면에서 픽셀로 잰 값이라
#    라틴 자면(Quicksand)에서는 다시 재야 한다. 그래서 en 표에서는 `None` 이고,
#    소비 지점(`check-storyboard.measured()`)이 큰 소리로 죽는다.
LABEL_WIDTH_MAX = 15.0          # 판 글귀 한 줄 (판 폭 62% 실측)
# 🔴 **정수다.** S54 메시지가 이 값을 그대로 찍는데(「… — 24 이하다」) 24.0 으로 두면
#    한국어 편의 판정 문구가 한 글자 달라진다 — 회귀 0 이 깨진다.
BADGE_WIDTH_MAX = 24            # 연구 배지 pill (2.9cqw × 안전폭 84%)
CAP_WIDTH_OLD = 19.0            # 실측 전 값 — 신설일 이전 재고에만 쓴다

# ── 픽셀 게이트 좌표 — `check-render.py` 가 프레임에서 재는 값 (T8b · ADR-0159) ────────
# 🔴 값은 `check-render.py` 의 모듈 상수를 **그대로** 옮긴 것이다 — 다시 정하지 않았다.
#    근거·이력(형광펜 전환·아랫변 1547 고정)은 그 파일 머리 주석이 계속 권위다. 회귀 0.
# 🔴 왜 표로 왔나: 이 셋은 **Gowun Dodum/Jua 자면에서 잰 픽셀**인데 `check-render.py` 에는
#    언어 구분이 한 줄도 없었다(`grep -c lang` = 0). 그래서 영문 프레임 전부가 R11-3
#    경고를 냈고(상자 111px vs 91), 연구 프레임은 아랫변으로 **반려**됐다(y1627 vs 1611).
#    «실패»가 아니라 **엉뚱한 자로 재는** 게이트였다 (CLAUDE.md §9 ③).
CAP_H1 = 91                     # 연기 자막 형광펜 상자 높이 (안가면안돼 16장 실측)
CAP_BOTTOM = 1547               # 연기 자막 아랫변 (bottom 19% · 고정)
CAP_BOTTOM_RC = 1611            # 연구(선생님) 자막 아랫변 (bottom 15%)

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


# ── 캡션·첫 댓글 문법 (T8) — `check-comment.py` 에서 그대로 옮긴다 · 회귀 0 ──────
# 🔴 **고백부 이모지는 3~4개다, 2~4가 아니다.** 계획 문서(브리프)의 시험 문구가
#    「2~4」였는데 그건 ADR-0087 이전 `comment.txt` 시절 값(최대 2)의 잔상이다.
#    지금 실제로 도는 규칙은 `check_caption()` 의 `if not (3 <= len(emo) <= 4)`
#    (2026-08-27 · ADR-0113 · 사용자 확정 *"상황 적합하게 3~4개는 있어야 해"*) 다.
#    실측 표본(`tests/fixtures/caption/pass-고백캡션/caption.txt`)도 고백부에
#    😮‍💨·🥲·🤍 **3개**다 — 2개였다면 그 표본부터 떨어진다. 값을 브리프대로 2 로
#    두면 «다시 정하지 않는다»는 지시를 어기고 실제로 통과 중인 편을 반려하게 된다.
EMOJI_RANGE_MIN, EMOJI_RANGE_MAX = 3, 4     # check_caption() 의 emo 개수 상한선(3~4개)

# A3 독자 호명 — `ADDRESS` 튜플을 그대로 옮긴다 (check-comment.py:77)
READER_ADDRESS = ("여러분", "부모님", "어머님", "아버님", "다들")

# 🔴 B5 «보기» 구분자 — check-comment.py 에 리터럴 튜플로 있던 값이 아니라, 그 파일이
#    B5 형태로 적어 둔 넷(check-comment.py:52-60) 중 **구분자 역할을 하는 셋**을 그대로
#    옮겨 적은 것이다: 「A인지, B인지」·「A하시나요, B하시나요」·「A인가요, B인가요」.
#    (넷째 형태는 본보기 문장을 통째로 주는 것이라 구분자가 아니라서 뺐다.)
#    실측: make-caption.py:96 이 실제로 찍는 골격이 `"{ch[0]}인지, {ch[1]}인지"`고,
#    표본 caption.txt 의 실사용도 「…하시나요, 그냥 넘기시나요?」꼴이다.
ASK_SPLIT = ("인지, ", "하시나요, ", "인가요, ")

# 🔴 둘 다 False — «이 언어가 자기만의 해시태그 관행을 쓸 수 있는가»의 스위치다.
#    지금은 두 언어 다 한국어 규칙(B7: 캡션 끝 3~5개·한글만)을 물려받는다.
#    영문 인스타는 관행이 다르다는 게 알려져 있지만(더 많이·다르게 배치) **실측 없이는
#    안 뒤집는다** — 스펙 §8.
HASHTAGS_ALLOWED = False

# ── 서명 블록 — 구분선 «—» 아래의 고정 꼬리 (T9 F1 · ADR-0031 · ADR-0067 D3) ─────
# 🔴 값은 `check-comment.py` 의 모듈 상수를 **글자까지 그대로** 옮긴 것이다 — 다시 정하지
#    않았다. 회귀 0 이 걸린 자리다(실제 편 47편 출력이 바이트 동일해야 한다).
# 🔴 왜 표로 왔나: 상수로 두면 **영문 편 캡션 끝에 한국어 서명이 그대로 붙고 검사도 통과한다.**
#    아무도 안 막았다 — «실패»가 아니라 헛도는 게이트다(CLAUDE.md §9 ③).
IDENTITY = "리틀테일"                                  # 서명 블록에 반드시 있는 표지
FOLLOW = "내일 밤 편이 궁금하면 팔로우해 두세요."        # A6 · 정체성 2줄 바로 뒤 한 줄

# 🔴 판정 «문구»도 표가 든다 — `STYLE_RULE_NOTE` 와 같은 이유다. 「팔로우 한 줄」은 한국어
#    규격의 이름이라, 공유 코드가 그 낱말을 찍으면 영문 편에 엉뚱한 규칙 이름이 나간다.
#    🔴 아래 두 문구를 고치면 **한국어 판정이 달라진다** (지금 문구 그대로여야 한다).
IDENTITY_NOTE = "서명 블록에 «{sig}»가 없다 — 구분선 아래는 편마다 안 바뀌는 고정 꼬리다"
FOLLOW_NOTE = ("A6 팔로우 한 줄이 없다 — 정체성 2줄 바로 뒤에 «{follow}» "
               "(ADR-0067 D3). 엔드카드의 팔로우 버튼은 완주자만 보는데 캡션은 "
               "훅에서 이탈한 사람도 읽는다. 전 편 **같은 문구**다")
