#!/usr/bin/env python3
"""미국 영어 표.

🔴 안 잰 값은 `None` 으로 둔다 (절대룰 7). 소비자가 큰 소리로 실패해야 하고,
   «그럴듯한 기본값»으로 조용히 통과하면 안 된다.
"""
import re

NAME = "en"

# ══ 폭 상한 — 🔴 2026-09-01 재측정 (T8b · ADR-0159 · `scripts/calibrate-en-width.sh`) ══
#
# 어떻게 쟀나: 영문 계단 대본(`meta.lang="en"` · `voiced:false` · 27컷)을 **실제 렌더
#   경로**(`render-reel-frames.sh` · 1080×1920)로 굽고, 나온 PNG 의 알파 픽셀에서
#   «자막 상자가 한 줄에서 두 줄로 넘어가는 지점»을 찾았다. 글자수로 유추하지 않았다.
# 자면: **Quicksand 400** (`brand/fonts/Quicksand-400.woff2`) · 크기 **5.6cqw**(=60.48px).
#   🔴 7.4cqw 에서 내려온 값이다 (ADR-0159). 크기는 스크립트가 CSS 에서 **읽는다** —
#   여기와 `brand/reel-frame-en.css` 가 갈릴 자리를 없앴다.
# 영문 경로였다는 증거 (넷 다 통과해야 스크립트가 숫자를 내놓는다):
#   ① 렌더 서버 로그 — en 실행만 Quicksand woff2 를 받아갔고 ko 실행은 Jua 만 받아갔다
#   ② 45자 한 낱말(예측 1233px · 상자 907px) — en 2줄 / ko 1줄.
#      낱말을 쪼개는 `overflow-wrap:break-word` 는 `brand/reel-frame-en.css` 에만 있다
#   ③ 같은 자막의 en·ko 프레임이 픽셀에서 다르다
#   ④ **양성 확인** — 잰 상자 폭이 woff2 의 hmtx 전진폭과 맞는다:
#      en↔Quicksand 평균 **2.35px** / en↔Jua 33.24px · ko↔Jua 9.39px / ko↔Quicksand 33.10px.
#      낱자 단위로도 맞았다(i·l·n·o·m 한 글자 차이 · **최대 오차 1.0px**).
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
#    그건 «한국어 경로 회귀 0» 위반이다. 그 일곱에 언어를 물리는 건 이 태스크 밖이다.
CAP_W_SPACE, CAP_W_LATIN = 0.35, 0.55   # ko 와 **같게 유지**. 실측치는 0.3289 / 0.6048 (위 주석)

# 🔴 **자막 한 줄에는 상한이 둘이고, 작은 쪽이 진짜다** (ADR-0159).
#    ① 템플릿 `brCap` — 가중 폭 13.5 를 넘으면 <br> 를 **직접 박는다**
#       (`brand/templates/reel-frame.html` · 한국어 상수 · 언어 구분 없음 · 자면 무관).
#       부동소수 여유 0.1 을 뺀다 — 같은 덧셈이 JS 에서 13.500000000000004 가 된다.
#    ② CSS 줄바꿈 — 가용폭 ÷ 자면. 5.6cqw 실측은 **13.6** 이라 ①보다 **높다**.
#    즉 지금은 **템플릿이 유일한 제약**이고 자면은 아니다. 크기를 더 줄여도 이 값은 안 오른다.
#    실측 증거: 가중 13.15 는 한 줄인데 13.70 은 두 줄인데, 두 줄이 된 쪽 글자 폭이
#    **428px** 뿐이었다(상자 906px). 상자와 무관하게 꺾인 것 — 꺾은 건 템플릿이다.
#
# 🔴 상한을 «평균»이 아니라 «가장 넓게 나오는 쪽»으로 잡는 규칙은 그대로다. 라틴 낱자 폭이
#    0.21~0.93em 로 흩어져서 **가중폭이 같아도 실제 픽셀이 −35%~+16% 흔들린다**(한글은
#    0.83em 정폭이라 한국어 표에는 없던 문제다). CSS 쪽 상한은 코퍼스 24줄의 최대 비율
#    (em/가중폭 = 1.0394)로 나눠 13.6 이 나왔다.
#
# 🔴 **남는 구멍**: 1.0394 는 상계가 아니라 그 코퍼스의 최댓값이다. 더 넓은 조합
#    (예: 「Wow, Wow, Mom, Wow.」 비율 1.1057)은 13.4 안에서도 넘칠 수 있다.
#    마지막 방어선은 렌더 뒤 `check-render.py` R11-3(상자 높이 · `CAP_H_MAX` 145)이다.
# 🔴 **오탐은 이제 거의 없다.** 10.2 시절엔 코퍼스 24줄 중 물리적으로 들어가는 15줄의
#    60%를 반려했다. 13.4 에서는 코퍼스 24줄이 **전부** 통과하고 전부 실제로 한 줄이다.
CAP_WIDTH_MAX = 13.4        # 자막 `.cap` — 5.6cqw(60.48px) · 상자 84%(907.2px) − .ci 패딩 47.5px
                            #   한 줄 가용폭 실측 A ∈ (858.5, 869.1] px  (CSS 기하 859.7)
                            #   CSS 기준 상한은 13.6 · 채택값은 템플릿 brCap 천장 13.4
LABEL_WIDTH_MAX = 13.1      # 판 글귀 `.lst li .tx` — 4.2cqw(45.36px) · 판 72% − 패딩 − 순번 칸
                            #   한 줄 가용폭 실측 A ∈ (622.1, 653.7] px  (CSS 기하 632.9)
                            #   🔴 자면이 안 바뀐 표면이라 2026-08-31 값과 같다 (재측정으로 확인)
BADGE_WIDTH_MAX = 25.8      # 연구 배지 `.evbadge` — 2.9cqw(31.32px) · nowrap 이라 «꺾임»이
                            #   아니라 «상자 밖으로 나감»으로 쟀다. 글자 832px 은 들어가고
                            #   901px 은 넘쳤다 · 가용 841.4px (상자 907.2 − 잰 패딩 65.8)
                            #   🔴 25.7 → 25.8 — 자면은 그대로고 잰 패딩이 68.0 → 65.8 로
                            #      좁게 나왔다. 재측정값을 쓴다 (계산으로 되돌리지 않는다).
# 🔴 **이건 «못 쟀다»가 아니라 «잴 것이 없다»다.** `CAP_WIDTH_OLD` 는 상한 신설일
#    (`check-storyboard.CAP_WIDTH_CUTOFF` = 2026-08-24) **이전** 폴더에만 쓰는 소급 유예다.
#    영문 편은 2026-08-29 이후에만 생기므로 `_episode_date(folder) >= CUTOFF` 가 언제나
#    참이고, 이 값을 읽는 가지에 **닿을 수가 없다**. 유예할 재고도, 잴 화면도 없다.
#    그래서 그럴듯한 숫자를 넣지 않는다 — 닿는 날이 오면 큰 소리로 죽는 게 맞다 (절대룰 7).
CAP_WIDTH_OLD = None

# ── 픽셀 게이트 좌표 — 🔴 2026-09-01 실측 (T8b · ADR-0159) ─────────────────────────
# 같은 렌더에서 나온 값이다(위 계단 대본 · 5.6cqw):
#   · 1줄 상자 **86px** (7.4cqw 때 111px) · 2줄 167px
#   · 아랫변 **y1558** (7.4cqw 때 y1557 — 1px 이동)
#   · `CAP_H_MAX`=145 는 **공유로 남는다** — 2줄 167px 이 22px 차로 계속 걸린다.
#     (검산: 5.2cqw 는 157px · 5.1cqw 는 155px — `CAP_TOL` 12 여유가 5.2 에서 딱 끝난다)
CAP_H1 = 86                     # 연기 자막 형광펜 상자 높이 (Quicksand 400 · 5.6cqw)
CAP_BOTTOM = 1558               # 연기 자막 아랫변
# ── 연구(선생님) 자막 — 🔴 2026-09-02 실측 (ADR-0160 · `scripts/calibrate-en-rc.sh`) ──
# 🔴 **연구 자막도 5.6cqw 로 내려왔다.** ADR-0159 는 연기 자막만 줄이고 연구 자막을 7.4 로
#    뒀는데, 그래서 ① 한 편 안에서 자막 두 종의 자면이 갈렸고 ② 1호 영문 편의
#    「But when a child sits beside them and joins in,」(가중폭 24.05)이 **세 줄**로 앉아
#    연구 카드를 덮었다. 그리고 그 프레임을 픽셀 게이트가 **한 줄로 읽고 통과시켰다** —
#    맨 위 두 줄이 카드 덩어리에 붙어 알파 띠가 병합됐기 때문이다(실측 f-7-2).
#
# 어떻게 쟀나: 연구 계단 대본(`cuts[].rcard` · **연구 카드 없이**)을 실제 렌더 경로로 굽고
#   자막 자리(y≥1104)의 알파 띠를 **개수로** 셌다. 🔴 카드를 넣으면 세 줄짜리의 맨 윗줄이
#   카드 덩어리에 병합돼 «2줄»로 세어진다 — 그게 위 사고의 정체라 계단에서는 카드를 뺀다.
# 영문 경로였다는 증거: ①en 실행만 Quicksand woff2 를 받아갔다 ②45자 한 낱말이 en 2줄 /
#   ko 1줄 ③같은 자막의 en·ko 프레임이 픽셀에서 다르다 ④**양성 확인** — 잰 잉크 폭이
#   Quicksand hmtx 전진폭과 맞는다(en↔Quicksand 0.02em / en↔Jua 0.41em · 낱자 한 글자
#   차이까지 hmtx 와 일치).
#
# 실측 (Quicksand 400 · 5.6cqw = 60.48px · 줄높이 81.0px · 문장 코퍼스 10줄):
#   · 1줄 잉크 높이 **54~68px** — 내림글자(g·p·y)·올림글자 유무로 갈린다
#   · 1줄 잉크 아랫변 **y1617~1629** — 같은 이유 (한글은 정폭·정높이라 없던 산포)
#   · 2줄 **120~148px** · 3줄 216px · 4줄 297px
CAP_BOTTOM_RC = 1623            # 연구 자막 아랫변 — 1617~1629 의 가운데 (양 끝 ±6, CAP_TOL 12 안)
CAP_H1_RC = 61                  # 연구 자막 한 줄 잉크 높이 — 54~68 의 가운데 (양 끝 ±7)
# 🔴 **«두 줄» 가드다.** ko 의 140 이 1줄(75)과 2줄(≈185) 사이인 것과 **같은 자리**다 —
#    연구 자막은 한 줄이 규격이고, 두 줄이 되면 여기서 걸려야 한다.
#    공유 N 을 그대로 쓰면 영문 두 줄이 **120~148** 이라 140 을 넘었다 못 넘었다 한다:
#    내림글자 없는 두 줄(135)·눈금자 두 줄(120)은 **통과해 버린다.** 그게 CSS 주석이
#    경고하던 «가드가 헛돈다»다 (CLAUDE.md §9 ③). 1줄 최대 68 과 2줄 최소 120 의 가운데.
CAP_H_MAX_RC = 94               # 연구 자막 «두 줄» 가드 (1줄 68 ↔ 2줄 120 사이 · 여유 ±26)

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
# 🔴 **이력이 한 줄인 이유** (2026-09-02 병합): 날짜 이력은 «이미 나가서 못 고치는 편»을
#    지키는 장치다(`_locale_ko.FOLLOW_HISTORY` 주석). 영문 편은 **아직 한 편도 안 나갔다** —
#    지킬 옛 편이 없으니 시대도 하나다. 시작일은 ko 표의 «태초» 값과 같은 자리다.
#    영문 문구가 실제로 바뀌는 날, 줄을 **쌓는다**(갈아끼우지 않는다).
FOLLOW_HISTORY = [
    ("2026-01-01", "For parents raising little minds."),                # 2줄 · 약속
]
FOLLOW = FOLLOW_HISTORY[0][1]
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
