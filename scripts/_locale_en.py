#!/usr/bin/env python3
"""미국 영어 표.

🔴 안 잰 값은 `None` 으로 둔다 (절대룰 7). 소비자가 큰 소리로 실패해야 하고,
   «그럴듯한 기본값»으로 조용히 통과하면 안 된다.
"""
import re

NAME = "en"

# ══ 폭 상한 — 🔴 2026-08-31 실측 (계획 T6 · `scripts/calibrate-en-width.sh`) ═══════
#
# 어떻게 쟀나: 영문 계단 대본(`meta.lang="en"` · `voiced:false` · 24컷)을 **실제 렌더
#   경로**(`render-reel-frames.sh` · 1080×1920)로 굽고, 나온 PNG 의 알파 픽셀에서
#   «자막 상자가 한 줄에서 두 줄로 넘어가는 지점»을 찾았다. 글자수로 유추하지 않았다.
# 자면: **Quicksand 400** (`brand/fonts/Quicksand-400.woff2`) — `.cap` 은 font-weight 를
#   안 정하므로 400 이다(브리프의 «600» 은 실물과 다르다).
# 영문 경로였다는 증거 (넷 다 통과해야 스크립트가 숫자를 내놓는다):
#   ① 렌더 서버 로그 — en 실행만 Quicksand woff2 를 받아갔고 ko 실행은 안 받아갔다
#   ② 36자 한 낱말(예측 1259px · 상자 907px) — en 2줄 / ko 1줄.
#      낱말을 쪼개는 `overflow-wrap:break-word` 는 `brand/reel-frame-en.css` 에만 있다
#   ③ 같은 자막의 en·ko 프레임이 픽셀에서 다르다
#   ④ **양성 확인** — 잰 상자 폭이 woff2 의 hmtx 전진폭과 맞는다:
#      en↔Quicksand 평균 2.82px / en↔Jua 30.57px · ko↔Jua 9.39px / ko↔Quicksand 33.10px.
#      낱자 단위로도 맞았다(l·n·o·m 한 글자 차이, 최대 오차 1.3px).
#      «ko 와 다르다»만 보면 Quicksand 가 404 로 떨어져 시스템 폰트가 그려져도 통과한다.
#
# 🔴 **다시 재야 하는 때**: `.cap`·`.lst li`·`.evbadge` 의 `font-size` 나 상자 폭(84%·72%)이
#    바뀔 때, 서체가 바뀔 때, 렌더 폭 1080px 이 바뀔 때. 계약 관계다.
#
# 🔴 **가중치는 안 바꾼다 — 그런데 이유가 «안 쟀다»가 아니다.**
#    쟀다: 단위를 한국어 표와 같은 물리량(«한글 한 자» = Jua 한글 전진폭 0.83em)으로 두면
#    Quicksand 실측은 **공백 0.3289 · 라틴 0.6048** 이다(코퍼스 라틴 평균 0.5020em).
#    그런데 이 값을 넣는 순간 `check-storyboard._shared_weights_or_die()` 가 터진다 —
#    `cap_width()` 를 언어 없이 부르는 **한국어 전용 호출부 일곱**(edit-texts · gen-voice ·
#    gen-voice-onetake · gen-copy · make-copydesk-reel · make-copydesk-ref)이 죽고,
#    그건 «한국어 경로 회귀 0» 위반이다. 그 일곱에 언어를 물리는 건 이 태스크 파일 목록 밖이다.
#    **기능 손실은 없다**: 가중치를 바꿔도 아래 상한이 같은 비율로 커질 뿐 판정은 그대로다
#    (상한을 «코퍼스 최대 비율»로 잡기 때문이다 — 바로 아래).
CAP_W_SPACE, CAP_W_LATIN = 0.35, 0.55   # ko 와 **같게 유지**. 실측치는 0.3289 / 0.6048 (위 주석)

# 🔴 상한은 «평균»이 아니라 «가장 넓게 나오는 쪽»이다. 라틴 낱자 폭이 0.21~0.93em 로
#    흩어져서, **가중폭이 같아도 실제 픽셀이 −35%~+16% 흔들린다**(한글은 0.83em 정폭이라
#    한국어 표에는 없던 문제다). 실측 예: 「Mom, look what I made.」(11.30)은 두 줄로
#    꺾이는데 「The story is the point.」(11.85)는 한 줄이다 — 저울이 둘을 구별 못 한다.
#    그래서 **캘리브레이션 코퍼스 24줄의 최대 비율**(em/가중폭 = 1.0394)로 나눴다.
#
# 🔴 **이건 상계(upper bound)가 아니다 — 그 코퍼스의 최댓값일 뿐이다.**
#    1.0394 를 넘는 조합은 얼마든지 만들 수 있고, 그런 줄은 상한 안에서도 넘친다.
#    반례(폰트 실측): 「Wow, Wow, Mom, Wow.」 가중폭 **9.85** 로 10.2 이하인데
#    실제 870.4px > 가용 854.5px 라 **두 줄로 꺾인다**(비율 1.1057).
#    저울이 낱자 폭을 평균 하나로 뭉개는 한 이 구멍은 안 막힌다 — 마지막 방어선은
#    렌더 뒤 `check-render.py` R11-3(상자 높이)이다.
#
# 🔴 **오탐률도 알고 써라 — 상한이 짜다.** 같은 코퍼스 24줄 중 **물리적으로 한 줄에
#    들어가는 것이 15줄**인데, 10.2 는 그중 **9줄을 반려**한다(들어가는 것의 60% ·
#    전체의 37.5%). 예: 「Do not correct it. Ask.」(11.85 · 784.5px) · 「That is
#    imagination.」(10.60 · 720.6px) 는 분명히 한 줄인데 막힌다.
#    🔴 그래도 더 못 올린다: 넘치는 줄 중 **가장 좁은 것이 10.55**(「So we made a new
#    one.」)라, 코퍼스에서 «넘치는 것을 하나도 안 통과시키는» 최대값이 10.5 다.
#    들어가는 것의 최대 가중폭(11.85)과 **구간이 겹쳐서**, 어떤 임계값도 둘을 못 가른다.
#    10.2 는 그 겹침의 아래쪽 끝(10.5)에서 3% 여유를 둔 값이다.
#    평균 기준으로 잡으면 각각 11.96 / 15.30 / 29.96 이지만, 그러면 넘친 자막이 렌더까지
#    가서야 R11-3 에 걸린다 — 계약이 먼저 막는 게 싸다.
#    👉 상한을 올리고 싶으면 «저울을 바꾸는» 쪽이지 «숫자를 올리는» 쪽이 아니다
#       (낱자 표를 쓰는 폭 함수 — 지금 저울로는 여기가 천장이다).
CAP_WIDTH_MAX = 10.2        # 자막 `.cap` — 7.4cqw(79.92px) · 상자 84%(907.2px) − .ci 패딩 47.5px
                            #   한 줄 가용폭 실측 A ∈ (854.5, 867.7] px  (CSS 기하 859.7)
LABEL_WIDTH_MAX = 13.1      # 판 글귀 `.lst li .tx` — 4.2cqw(45.36px) · 판 72% − 패딩 − 순번 칸
                            #   한 줄 가용폭 실측 A ∈ (620.5, 652.0] px  (CSS 기하 632.9)
BADGE_WIDTH_MAX = 25.7      # 연구 배지 `.evbadge` — 2.9cqw(31.32px) · nowrap 이라 «꺾임»이
                            #   아니라 «상자 밖으로 나감»으로 쟀다. 글자 830px 은 들어가고
                            #   898px 은 넘쳤다 · 가용 839.2px (상자 907.2 − 잰 패딩 68.0)
# 🔴 **이건 «못 쟀다»가 아니라 «잴 것이 없다»다.** `CAP_WIDTH_OLD` 는 상한 신설일
#    (`check-storyboard.CAP_WIDTH_CUTOFF` = 2026-08-24) **이전** 폴더에만 쓰는 소급 유예다.
#    영문 편은 2026-08-29 이후에만 생기므로 `_episode_date(folder) >= CUTOFF` 가 언제나
#    참이고, 이 값을 읽는 가지에 **닿을 수가 없다**. 유예할 재고도, 잴 화면도 없다.
#    그래서 그럴듯한 숫자를 넣지 않는다 — 닿는 날이 오면 큰 소리로 죽는 게 맞다 (절대룰 7).
CAP_WIDTH_OLD = None

VOICE_SPEED = 1.25                      # 🔴 잠정 — T12 가 청음·실측으로 확정한다
SPEECH_CAL = {}                         # 🔴 영어 회귀 없음. T12 가 첫 편을 굽고 채운다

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

# ── 서명 블록 — 구분선 «—» 아래의 고정 꼬리 (T9 F1) ─────────────────────────────
# 🔴 **2026-08-31 사용자 확정 두 줄.** 포지셔닝 → 약속 순서다. 한국어는 한 문장에 넷
#    (정기성·시간대·부담없음·브랜드)을 욱여넣었는데 영어는 나누는 편이 자연스럽다는 판정이었다.
#    프로필·엔드카드·캡션 서명이 전부 여기서 파생된다 — 편마다 다시 쓰지 않는다.
#    문서 권위는 `docs/EN-VOICE.md` E8.
IDENTITY = "Turning what's on your kid's mind into stories."   # 1줄 · 포지셔닝
FOLLOW = "One insight every night."                            # 2줄 · 약속
# 🔴 **영문 «팔로우 유도» 한 줄은 아직 확정이 아니다.** 한국어 A6 의 자리는 팔로우 CTA 인데
#    사용자가 확정한 영문 두 줄에는 그 문장이 없다(핸들·링크 U1 도 미정). 그래서 여기 값은
#    «약속 한 줄»이고, 없는 문구를 지어내지 않는다 (절대룰 7). 확정되면 이 값을 바꾼다.

# 🔴 「팔로우 한 줄」은 한국어 규격의 이름이다 — 영문 편에는 영문 규격 이름을 찍는다
#    (`STYLE_RULE_NOTE` 와 같은 이유).
IDENTITY_NOTE = ("서명 블록에 «{sig}»가 없다 — 구분선 아래는 편마다 안 바뀌는 고정 꼬리다 "
                 "(docs/EN-VOICE.md E8 · 2026-08-31 사용자 확정 두 줄)")
FOLLOW_NOTE = ("A6 약속 한 줄이 없다 — 정체성 줄 바로 뒤에 «{follow}» "
               "(docs/EN-VOICE.md E8). 확정된 두 줄은 편마다 안 바뀐다 — "
               "영문 «팔로우» 문구는 아직 확정 전이라 이 자리가 약속 줄을 든다")
