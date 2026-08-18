#!/usr/bin/env python3
"""릴스 대본 계약 검사 — `storyboard.json` 이 릴스 문법 v2를 지켰나.

규격의 권위는 [`docs/REEL-GRAMMAR.md`](../docs/REEL-GRAMMAR.md) 다. 이 파일은 그 문서를
**기계가 읽을 수 있는 형태로 옮긴 것**이고, 둘이 어긋나면 문서가 맞다.

왜 따로 있나: 2026-08-16까지 이 검사는 `make-storyboard.sh` 안 히어독 파이썬이었다.
셸과 파이썬이 한 파일이라 **테스트를 붙일 수 없었고**, 그래서 규칙이 낡아도 아무도 몰랐다 —
길이 34~42초 규칙은 [K15](../docs/LESSONS.md)로 기각된 뒤에도 게이트로 살아 있었다.
지금은 `check-storyboard.test.sh` 가 규칙 하나하나를 재현한다.

🔴 이 검사가 **못 하는 것** (사람·에이전트 몫):
  · 훅에서 "사건이 일어나는가" — `sec`·`motion` 유무는 재지만 그 장면이 사건인지는 못 본다
  · 거울이 진짜 거울인가 — `mirror` 는 작가가 붙이는 라벨이지 판정이 아니다
  · 자막이 자연스러운가 — 글자수와 어투만 본다

사용법:
  check-storyboard.py output/drafts/2026-08-02-슬러그
  check-storyboard.py <폴더> --quiet    # 실패만 출력

종료 코드: 0 = 통과 · 1 = 실패 · 2 = 입력 오류
"""
import argparse
import glob
import json
import os
import re
import sys

# ── 릴스 문법 v2 상수 (REEL-GRAMMAR.md) ────────────────────────────────
# 🔴 자막 1종 — §5. `brand/reel-frame.css` 의 `.cap` 과 계약 관계다.
#    CAP_MAX 는 실측이다: 공백 없이 19자·공백 포함 21자가 한 줄 한계였고 한 글자 아래로 잡았다.
# 🔴 **글자수가 아니라 글자폭으로 잰다** (2026-08-17). 옛 CAP_MAX=18 은 한글만 가정한 값이라
#    「아이가 거짓말하는 순간 TOP 5예요」(20자)를 막았다 — 그런데 이 줄은 실제로 한 줄에 들어간다.
#    한글은 정폭에 가깝지만 **공백·라틴·숫자는 절반쯤**이다. 실측 한계가 「공백 없이 19자 ·
#    공백 포함 21자」로 갈렸던 이유가 바로 이것이다. 폭으로 재면 한 기준으로 둘을 다 설명한다.
#    단위 = «한글 한 자». 한계 19.0 은 공백 없는 19자 실측에서 왔다.
CAP_WIDTH_MAX = 19.0
# 🔴 **목소리를 얹는 편은 상한이 다르다** (2026-08-18 · 사용자 확정 「자막 폭 13으로 줄여」).
# 19 는 **묵음으로 읽는** 속도에서 나온 값이다. 밀리 목소리를 얹으면 기준이 «읽는 시간»이
# 아니라 «말하는 시간»으로 바뀌고, 그건 훨씬 느리다.
#
# 실측 회귀 (거짓말 편 19줄 · Leda 1.25배): **발화시간 ≈ 폭 × 0.152 + 0.49초**
#   자리 2.0초 → 폭 10 · 자리 2.5초 → 폭 **13** · 자리 3.0초 → 폭 17
# 자리 2.5초를 골랐다: S32(한 줄 3초 상한) 아래이면서 F3 항목 컷(5초에 3줄 = 1.67초)에
# 재굴림 여유를 남긴다. 이 상한을 안 걸었더니 8컷 중 7컷이 넘쳤다 —
# 최악은 컷0 으로 **3초 자리에 발화 7.2초**였다.
#
# `meta.voiced: true` 인 편에만 적용한다. 자막만 나가는 편까지 13 으로 묶으면
# 정보량이 이유 없이 반토막 난다.
CAP_WIDTH_VOICED = 13.0
CAP_W_SPACE, CAP_W_LATIN = 0.35, 0.55
# 🔴 `==강조==` 는 2026-08-18 에 열렸다 (ADR-0034 ④ · T11 부분 개방).
#    `//`(줄바꿈)와 `[[개념]]`(코랄 덩어리)은 자막에서 여전히 금지다 — 그 둘은 CTA 문법이다.
CAP_MARKUP = ("//", "[[")
# 강조 — **낱말 하나만 코랄**. 크기·굵기·폰트·위치·박스는 전부 고정이다.
# 상한 없는 개방은 개방이 아니라 T11 폐기라, 컷당 1개·편당 3개를 같이 건다.
EMPH_RE = re.compile(r"==([^=]+)==")
EMPH_PER_CUT, EMPH_PER_EP = 1, 3
# 훅 강도 (ADR-0034 ②) — 평서 라벨만 막는 약한 게이트다. 「강한 문장인가」는 기계가 못 본다.
HOOK_NEG = ("안", "못", "아니")
HOOK_NUM_WORDS = ("하나", "둘", "셋", "넷", "다섯", "한 가지", "두 가지", "세 가지", "네 가지")
# 🔴 같은 클립에서 나온 인접 두 컷은 구간이 «이어지면» 안 된다 (ADR-0034 ①).
#    0~2.5 / 2.5~5.0 을 연달아 붙이면 화면상 컷이 아니라 **그냥 연속 재생**이다 —
#    「클립을 쪼갠다」가 아무 일도 안 하게 된다. 건너뛰어야(점프컷) 눈에 컷으로 보인다.
JUMPCUT_GAP = 0.5

# ── 화자 축 (ADR-0033) ─────────────────────────────────────────────────
# 🔴 **한 편 안에서는 화자가 하나다.** 목소리는 «편과 편 사이»에서 갈린다.
#    2026-08-18 에 나레이터 분리를 3시간 만에 뒤집은 사유가 «한 편 안에서 갈리는 것»이었다
#    (사용자: «화자가 왔다갔다 하니까 주제가 이해가 안 돼»). 그래서 「둘 다」는 없다.
#    자막이 1종이라(T11) 화면에서 화자를 가를 방법도 없다.
SPEAKERS = ("child", "parent")
SPEAKER_WINDOW = 3     # 편성 아이 2 : 부모 1 — 창이 3보다 좁으면 판정이 안 선다

# 🔴 2026-08-17 — 화면에 새로 나가게 된 글들의 상한. 전부 `brand/reel-frame.css` 와 계약 관계다.
#   TITLE_MAX   `.ttl`    5.2cqw(=56px) · **띠 안쪽 950px**(padding 6cqw) → 한글 16.9자.
#     🔴 16 → 18 로 올렸다 (2026-08-17). 16 은 옛 «떠 있는 제목»(안전폭 84%=907px) 기준이라
#     보수적이었고, 지금은 폭 100% 띠라 안쪽이 950px 다. 라틴·숫자(`Top 5`)와 공백은 한글보다
#     좁아서 18자가 한 줄에 들어간다 — **실측으로 확인했다**(띠 아랫변 y180 유지).
#   INSIGHT_MAX `.blk .ln`     6.2cqw(=67px) · 카드 안쪽 907px → 한 줄 13자. **두 줄까지** 허용
#   TAKE_MAX    `.blk.act .ln` 5.4cqw(=58px) · 한 줄 15자. 역시 두 줄까지
# takeaway 는 원래 40자였다(브리프 필드였으니까). 화면에 찍히기 시작했으므로 줄인다.
TITLE_MAX = 18
INSIGHT_MAX = 24
TAKE_MAX = 28
ASK_MAX = 40           # 첫 댓글 질문 — 화면에 안 나가고 댓글로만 간다(캡션 문법)

# 🔴 자막은 **밀리의 목소리**다 — 인물 대사가 아니다 (§5 · 2026-08-16 정정).
#    대사 자막은 "누가 말하는가"를 알아야 성립하는데, 자막이 1종이라 화자를 가를 방법이 없다.
#    그래서 `speaker` 필드 자체가 폐기됐다 — 목소리는 항상 하나다.
#
# 해설형의 유일한 위험은 그게 다시 **설교**가 되는 것이다(C-4가 그거였다). 둘로 막는다:
#   ① `세요` 종결 — 2인칭 명령이다. 밀리는 관객에게 시키지 않는다
#   ② 3인칭 **일반론** 주어 — 밀리는 "아이는 ~해요"라고 말하지 않는다.
#      v1의 선생님 자막 `아이는 시계를 못 봐요` 가 정확히 이 형태였고,
#      그게 «자기를 보는데 혼나는 구조» = 「재미없다」의 1순위 원인이었다 (C0 진단).
#
# 🔴 2026-08-17 좁혔다 (사용자 지적 「훈계 주어 없애자, 그게 꼭 필요한가」).
#    「아이가 」·「부모가 」를 뺐다 — **오탐의 원인이 이 둘이었다.**
#    `-가` 는 평범한 문장도 그렇게 시작한다(「아이가 거짓말하는 순간」).
#    `-는` 은 다르다: **주제 표시**라서 「아이는 ~하다」자체가 일반론이고 그게 훈계 문형이다.
#    즉 규칙을 없앤 게 아니라 **일반론 주어만 남겼다.** 없애면 v1 회귀가 다시 열린다.
PREACH_END = ("세요",)
PREACH_WORDS = ("중요해", "필요해", "소중해")
NOT_MILLI = ("아이는", "아이들은", "부모는", "엄마들은", "우리 아이")

# 🔴 상대역 — 자막에 **상대가 보여야** 한다 (S28 · 2026-08-18 신설).
#    casting 이 아이 본인(F3 의 「밀리」)인 편은 상대역이 없으므로 검사에서 빠진다.
PEERS = ("엄마", "아빠")
# 🔴 **상대는 화자에 따라 뒤집힌다** (2026-08-19 · parent 편 1호를 쓰다가 드러났다).
#    child 편의 상대는 `casting`(엄마·아빠)이지만, parent 편은 화자가 그 부모 본인이라
#    상대가 **아이**다. 안 뒤집으면 부모가 자막에서 자기를 3인칭으로 부르게 된다
#    (「엄마는 그렇게 말했어」 — 부모 속마음으로는 안 들린다).
#    S28 의 근거(«누구와의 일»이 자막만 읽는 사람에게 전달돼야 한다)는 양쪽에 그대로 산다.
PEERS_CHILD = ("아이", "애", "얘")

# 시간 구간 — §2. L(루프)은 **보류**다: CTA 엔드카드와 구조적으로 양립하지 않고
# (마지막 5초가 네이비 판이면 첫 프레임으로 못 돌아간다), 우리는 CTA 쪽을 골랐다
# (2026-08-16 사용자 확정 — 릴스 게시 0편에서 팔로우 장치를 먼저 뺄 수는 없다).
SEGMENTS = ("H", "P", "B")
SEG_ORDER = re.compile(r"^H+PB+$")   # 훅 → 약속 1개 → 본문
HOOK_MAX_SEC = 3      # C-1: 현행 편이 첫 3.8초 정지였고 인스타는 0.5초에 넘길지 정한다
PROMISE_BY_SEC = 5    # §2: 약속은 1.5~5초 자리다
# Kling 클립 길이. `clipFrom + sec` 이 이걸 넘으면 합성이 조용히 짧아진다 (S27)
# 🔴 5 → **5.04** (2026-08-19). 실측값은 5.04 이고 `compose-reel.sh`·`fit-to-voice.py` 가
#    둘 다 5.04 를 쓴다. 계약만 5 라서 **실제보다 0.04초 엄격**했고, 5.06초짜리 컷이
#    「클립보다 길다」로 반려됐다 — 클립은 실제로 5.04 라 0.02 만 넘는 값이었다.
#    상수가 세 파일에 있고 하나만 옛값이면 그 하나가 조용히 다른 판정을 낸다.
CLIP_SEC = 5.04

# ── 🔴 길이·정지 예산 (ADR-0032) ─────────────────────────────────────────
# 실측 (ffmpeg freezedetect n=0.003 d=0.4 · 재고 4편 전수):
#   미워 60.9% · 거짓말 67.4% · 깜깜한방 50.0% · 말안듣는게아니에요 48.8% 가 **정지 화면**이었다.
# 꼬리가 아니라 **컷 한가운데**서 얼어 있었고, 원인은 compose-reel.sh 가 「컷 > 클립」을
# setpts(1.25배) + tpad(마지막 프레임 정지)로 때우는 것이었다. 음성판이 되면서 컷 길이를
# 자막 낭독 시간이 정하게 된 것이 방아쇠다.
#
# 🔴 **K15(34~42초) 재론이 아니다.** K15 가 기각한 것은 「N초면 더 퍼진다」는 **도달 레버**고,
#    이건 사용자 시청 판정(「너무 길다」)에서 나온 **상한**이다. 20/30초가 도달에 유리하다는
#    주장은 하지 않는다 — 그래서 EXTERNAL-FACTS 에도 안 들어갔다. 하한은 여전히 없다.
# 🔴 **드라마 20 → 25초** (2026-08-19 사용자 확정 「가」). 무음(자막만)으로 돌리면서 올렸다.
#    20초는 «음성판»에서 나온 값이다 — 발화가 폭 13을 강제하고, 그래서 컷당 자막이 사실상
#    한 줄이었다. 사용자가 직접 쓴 대본은 컷당 **두 줄**(상황 + 감정)이었고 그게 훨씬 나았다:
#    「십 분째 신발을 안 신는 아이를 보며 / 마음이 급해졌어」.
#    🔴 병은 길이가 아니라 **정지**였다(꼬리 10초 + tpad) — 그건 이미 5초로 잡혔다.
#    문장을 깎아 20초를 지키는 건 «고친 것»이 아니라 «되돌린 것»이다.
# 🔴 **드라마 25 → 32초** (2026-08-19 사용자 확정 「A」). 목소리를 살리기로 하면서 올렸다.
#    실측: 같은 대본이 무음 19.0초 · 음성 약 31초 — **음성이 1.8배**다(Kore 1.15배로 5줄 실측).
#    🔴 20초는 이번 작업 **초반에** 정한 값이고, 그때는 진짜 병이 정지(48.8~67.4%)라는 걸
#    몰랐다. 그건 이미 꼬리 5초로 잡혔다 — 31초짜리 음성판의 정지 비율은 **16%** 다.
#    「너무 길다」의 대상은 48초 + 정지 절반짜리였지 31초 + 정지 16% 가 아니다.
TOTAL_MAX = {"F1": 32.0, "F2": 32.0, "F3": 30.0}
# 컷 하나가 화면에 머무는 상한. 2초 고정은 ADR-0018 이 실측으로 기각했다
# (자막 폭 상한이 19 → 약 7 로 내려간다) — **재론 금지**.
# 🔴 3.0 → 4.5 (2026-08-19). 3.0 은 «컷당 자막 한 줄» 전제에서 나온 값이다.
#    자막이 두 줄이 되면 컷 하나가 두 줄을 담아야 하므로 컷 상한만으로는 못 잡는다 —
#    대신 **줄 상한**(LINE_MAX_SEC)을 같이 걸어 «화면이 얼마나 자주 갱신되나»를 지킨다.
#    화면(클립)은 컷마다 바뀌고 자막은 줄마다 바뀐다. 둘 다 걸어야 리듬이 산다.
# 🔴 음성판은 상한이 다르다 — 컷 길이를 «말하는 시간»이 정하므로 짧게 걸면 말이 끝나기 전에
#    컷이 넘어간다. 음성판의 실질 상한은 S38(컷 ≤ 클립 가용 5.04초)이 이미 잡는다.
CUT_MAX_SEC, CUT_MAX_SEC_VOICED = 4.5, 5.0
# 자막 한 줄이 화면에 머무는 상한. ADR-0018 ③ 의 원래 취지가 이것이었다
# (「한 자막이 머무는 시간」 — 컷이 아니라). 2.2 는 사용자 대본 실측 최대(2.01초) 위다.
LINE_MAX_SEC = 2.2
# 🔴 가속 구조 (S50 · 2026-08-19 사용자 확정). 뒤로 갈수록 컷이 짧아져야 텐션이 오른다.
#    🔴 **엄격한 단조 감소는 안 건다** — 도입은 상황을 세울 자리가 필요하고, 컷 길이는
#    자막 줄 수가 정하므로 줄마다 오르내린다. 그걸 막으면 대본이 규칙을 피해 다니게 된다.
#    대신 **덩어리로 본다**: 뒤 절반 평균이 앞 절반 평균을 넘지 않는다.
#    그리고 **마지막 컷이 제일 길면 안 된다** — 끝이 늘어지면 완주 직전에 놓친다.
#    (실측 계기: parent 1호가 2.50·2.72·2.63·2.58·2.54·**3.25** 로 끝이 제일 길었다)
# 🔴 정지는 «비율»이 아니라 «초»로 잰다 (ADR-0032 ②). 비율은 **짧은 편에 불리하다** —
#    꼬리가 고정이라 총 길이가 줄면 비율이 올라간다. 깜깜한방은 정지를 14.5 → 5.0초로
#    줄여도 비율이 29.1% 라 20% 상한에 걸린다. 한 편만 통과시키는 자는 틀린 자다.
TAIL_STILL_MAX = 5.0
CTA_SEC = 2.5      # ADR-0032 ④ — ADR-0009 네 덩어리는 그대로. 초만 준다
LAND_STILL = 2.5   # 열린 착지 카드만. 닫힌 착지는 마지막 컷 자막으로 흡수한다(정지 0)
COVER_STILL = 0.0  # 커버는 정지가 아니라 **첫 컷 위 오버레이**다 (compose-reel.sh)

# 🔴 정지 카드 길이 — **글자수 기반 읽기 시간**이다 (2026-08-18 사용자 지적: 「너무 느려」).
# 자막은 5cqw 인데 착지 카드 글자는 6.2cqw 로 **훨씬 크고 두 줄뿐**이라 빨리 읽힌다.
# 자막 기준 읽기 속도(초당 8자)를 그대로 쓰면 정지 화면이 길어져 리듬이 죽는다.
#   읽기 속도 = 초당 **12자** (큰 글씨 기준) · 하한 2.5초(눈이 옮겨갈 시간) · 상한 4.0초
# 자동 계산이 기본이고 `meta.landSec` 으로 덮어쓸 수 있지만 **범위를 벗어나면 반려한다** —
# 「느리다」는 판정이 두 번 나오지 않게 상한을 규칙으로 둔다.
CARD_CPS = 12.0
LAND_MIN, LAND_MAX = 2.5, 4.0
# 한 자막이 화면에 머무는 시간 상한 (초) — ADR-0018 ③ 사용자 확정.
# 🔴 컷 길이가 아니라 **컷 길이 ÷ 자막 줄 수** 에 걸린다 (S32 주석 참고).
CUT_SHARE_MAX = 3.0

# 🔴 착지 두 종류 (`meta.landing` · 2026-08-18 신설 · ADR-0017) ────────────────
#   resolved  ② 자리에 **오늘 밤 할 행동**을 준다 (현행 · `meta.takeaway`)
#   open      ② 자리를 **질문 + 선택 두 칸**으로 바꾼다. 판정하지 않는다
#             (`meta.landQ` · `meta.landChoices`)
#
# 왜 생겼나: 우리 재고는 전부 닫힌 착지라 «닫는 게 나은가»를 판정할 대조군이 없다.
# 갈림길형(SWIPE-FILE #6)은 외부 실측에서 댓글률 표본 1위였는데 우리는 한 번도 안 냈다.
#
# 🔴 **처방을 두 곳에 두지 않는다.** open 편에 `takeaway` 가 남아 있으면 그건 화면에
#    안 나가는 처방이다 — 1호에서 터진 사고가 정확히 그것이었다(takeaway 가 승인
#    미리보기에만 있었고 부모는 못 봤다). 그래서 open 은 takeaway 를 **반려**한다.
LANDINGS = ("resolved", "open")
LANDQ_MAX = 15         # `.frame.k .q` 5.4cqw · 카드 안쪽 907px → 한 줄 15자. **한 줄만** 허용
CHOICE_MAX = 14        # `.frame.k .opts div` 4.2cqw · 칸 폭 ≈46% → 두 줄까지
CHOICES_N = 2          # 셋이 되는 순간 갈림이 아니라 객관식이 된다

# 형식 탐색 — §6. 이긴 포맷이 아직 없으니 고정이 아니라 탐색이다.
FORMATS = ("F1", "F2", "F3")
# F3 정보성 리스트 규격 (§6 F3). 항목 수 상한은 비용·길이 판단이다 —
# 상한 5는 **픽셀 제약**이다(1차 렌더로 확정): 6항목이면 판 아랫변이 y1184 로 자막(y1272)과
# 16px 만 남는다. 길이·비용도 같은 방향이다. 길이 «상한 규칙» 자체는 K15 로 기각됐다.
LIST_MIN, LIST_MAX = 3, 5
# 🔴 항목 컷의 자막 줄 수 — 2~3 (2026-08-18 범위로 넓혔다).
# 3줄(상황·이유·아이의 말)이 `rank` 골격의 실측 형태다. 그런데 **목소리를 얹으면 3줄은 컷이
# 9초**가 되고, 5초 클립을 1.8배 늘려야 해서 합성 보정 범위(1.25배 + 정지)를 넘는다.
# 2줄이면 6초라 그 안에 들어간다 — 골격 문제를 대본 설계로 푸는 길을 막지 않는다.
# 🔴 2026-08-18 (ADR-0032 · 스펙 §4-2): **1줄**로 내렸다. 한 항목이 2컷이고 줄마다 컷 하나다.
# 왜 1이 되나 — 이건 새 제약이 아니라 **S40 의 산술적 결과**다: 컷 상한 3.0초에
# 음성판 자막 폭 13(발화 ≈ 0.152×13 + 0.49 + 숨 0.15 = 2.62초)이면 두 줄은 5.2초라 안 들어간다.
ITEM_LINES_MIN, ITEM_LINES_MAX = 1, 1
# 🔴 융합 줄이 «이유»를 흘리지 않게 기계가 본다 (S39). 3줄을 2줄로 줄인 사용자 판정이
# *"2줄로 했을 때 너무 이해가 안 돼서"* 였으므로, 이유가 사라지면 그 병이 그대로 돌아온다.
CAUSAL_MARKERS = ("아서", "어서", "라서", "니까", "때문에", "려고", "거든")

# ── F3 골격 넷 (ADR-0021) ──────────────────────────────────────────────
# 🔴 **고르는 기준은 «그 서열·순서가 실재하는가»** 다. 없는 순서를 매기면 우리가 만든 서열이고
#    그건 절대룰 7(팩트 추측 금지) 위반이다. 그래서 **기본값이 `list`** 다 — 순위는 근거가 있을 때만.
#    (1호 「거짓말 순간 TOP 5」는 빈도 순서가 실재해서 `rank` 다.)
LIST_KINDS = ("rank", "list", "step", "compare")
LIST_KIND_DEFAULT = "list"
# 🔴 **`rank`·`list` 만 규칙이 있다.** ADR-0021 은 넷을 정의하지만 `step`·`compare` 는
#    아직 그 골격으로 만든 편이 **하나도 없다.** 실물 없이 규칙을 지어내면 그게 곧
#    「전제보다 오래 사는 규칙」이 된다(오늘만 다섯 번 겪었다). 그래서 값은 받되
#    `list` 규칙으로 검사하고 **검증 안 됐다고 화면에 띄운다** — 첫 편이 나오면 그 실물로 정한다.
KIND_PROVEN = ("rank", "list")
# 판이 채워지는 방향 · 컷 배열이 그 방향과 같아야 화면과 대본이 안 어긋난다
KIND_DESC = {"rank": "N→1 (아래에서 위로)", "list": "1→N", "step": "1→N", "compare": "1→N"}
# 열린 고리 — **페이오프가 어디 있는지**를 훅·약속 자막이 말해야 한다. 표현이 골격마다 다르다.
#   rank    순번으로 건다 — 「1위」
#   list    서열이 없으니 **위치**로 건다 — 「마지막」
#   step    끝까지 가야 한다 — 「끝까지」·「마지막」
#   compare 둘을 맞대니 **두 번째**가 페이오프다
KIND_HOOK = {
    "rank":    ("1위",),
    "list":    ("마지막", "끝"),
    "step":    ("끝까지", "마지막", "끝"),
    "compare": ("두 번째", "둘째", "뒤"),
}
# 주제 선언에 쓰이는 수 표기 — 숫자든 한글이든 받는다 (§6 F3 도입 3박자 ①)
# 🔴 관형사(세·네)와 수사(셋·넷)를 **둘 다** 받는다 — 「이유가 넷 있어요」가 반려됐다(2026-08-18).
NUM_WORD = {3: ("세", "셋"), 4: ("네", "넷"), 5: ("다섯",)}
# 항목 마지막 줄은 **아이의 말**이다 — 인용부호로 기계가 확인한다 (§6 F3 골격 ③)
QUOTE_MARKS = ("«", "\u201c", '"', "'")
# 🔴 판 글귀도 **글자수가 아니라 폭**으로 잰다 (2026-08-18 · 자막에서 겪은 것과 같은 병).
# 실측 한 줄 한계가 «한글 15.4자»인데 이걸 `len()` 으로 재면 공백과 «» 를 한글과 같게 세서
# 실제로 들어가는 글귀를 반려한다 — 「들키기 싫어서 «내가 안 했어»」는 17자지만 폭은 13.5 다.
LABEL_WIDTH_MAX = 15.0

# v1 잔재 필드 — 렌더 경로가 사라졌다. 조용히 무시하면 승인본과 영상이 갈린다.
DEAD_FIELDS = {
    "title":    "제목 카드 폐기 — 상황 라벨은 훅이 아니다 (§2 H). 열린 고리를 vo 자막으로 옮겨라",
    "question": "제목 카드 폐기 — 질문은 자막(vo)으로 낸다 (§2 H)",
    "board":    "해설(칠판) 프레임 폐기 — 해설자를 지운다 (§1)",
    "sub":      "해설(칠판) 프레임 폐기 (§1)",
    "midCta":   "중간 CTA 폐기 (2026-08-08) — 페이오프를 깔고 앉았다",
    "caption":  "❌ 마커 폐기 — 부모를 고치지 않는다 (§3). 대신 mirror: true 를 쓴다",
    "beat":     "기승전결 폐기 — 기계가 못 재는 라벨이다. 시간 구간 seg(H·P·B)로 대체됐다",
    "teacherCommentary": "해설자 삭제 (§1) — 착지는 아이의 선택이다 (ADR-0007 고정 캐스팅)",
}

# ── 첫 댓글 설계 (S37) — 🔴 2026-08-18 사용자 주문으로 생겼다 ────────────────────
# *"댓글을 좀 더 자극적으로 · 가독성 있게 · 부모들의 댓글을 유도하도록 · 생각하는 질문"*
# 앞 판(「어떻게 하세요? / A? B? 댓글로 알려주세요」)이 안 먹히는 이유는 **질문이 물러서**다.
# 「어떻게 하세요」는 답이 무한하고 대립이 없다 — 밝힐 «편»이 없으면 아무도 안 쓴다.
SOFT_ASK = ("어떻게 하세요", "어떻게 하시나요", "어떻게 하시는지", "뭐라고 하시나요",
            "뭐라고 하세요", "어떠세요", "어떤가요", "어떻게 생각하세요", "공유해주세요")
ASK_MAX = 30           # 인스타 댓글 첫 줄이 접히지 않는 길이 (실측 대신 보수적으로 잡았다)
SIDEWHY_MAX = 40       # 우리 쪽 이유 한 줄 — 길면 «설교»가 된다

# ── F1·F2 대사 문법 (S35·S36) — 🔴 2026-08-18 사용자 판정으로 생겼다 ─────────────
# 잘된 편(2026-08-16-미워)과 안 된 편(깜깜한방 초판)을 줄 단위로 대조해 얻은 것이다.
#   미워:      혼났어 / **미워하면 어쩌지?** / 등만 보여주네 / **일부러 쿵쿵 걸었어** /
#              눈이 마주쳤어 / **나를 미워하는 표정이 아니야**
#   깜깜한방:  뭐가 있어 / 안 보이는 거야 / «아무것도 없어» 해 / 내가 생각한 거야 /
#              **생각하니까 진짜로 보여** / «어떻게 생겼어?»
# 차이가 셋이고 전부 기계로 볼 수 있다:
#   ① 감정어가 미워 1줄 · 깜깜한방 **0줄** — 제목은 「무섭다」인데 대사는 안 무서워한다
#   ② 아이의 «행동»이 미워 1줄 · 깜깜한방 **0줄** — 「일부러 쿵쿵 걸었어」가 공감의 자리다
#   ③ 마지막 줄이 미워는 **상태 변화**(…아니야) · 깜깜한방은 사건으로 끝난다 — 결론이 없다
# 🔴 넷째(인과 설명 금지)는 **일부러 안 넣었다** — 「같이 보니까 안 무서워」처럼
#    좋은 결론도 «니까»를 쓴다. 어휘로는 못 가른다. 그건 원고 심판(사람)이 본다.
EMOTION_WORDS = ("무서", "미워", "싫", "좋아", "슬퍼", "슬프", "화나", "속상", "어쩌지",
                 "걱정", "보고 싶", "부끄", "창피", "샘나", "억울", "심심", "신나", "설레")
# 아이가 «한 일» — 과거형 서술. 관찰(…네/…있어)이 아니라 자기가 움직인 줄이다.
ACTION_STATIVE = ("있", "없", "겠")   # 받침 ㅆ 이지만 과거가 아니다 — 상태·추측


def is_action(text):
    """아이가 «한 일»인가 — 한국어 과거는 낱말이 아니라 **음절 받침 ㅆ** 에 있다.
    「사라졌어」·「불렀어」·「혼났어」가 다 걸리고 「있어」·「없어」·「겠지」는 빠진다.
    (초판은 «했|봤|었어» 낱말 목록이었는데 「사라졌어」를 놓쳤다 — 2026-08-18 테스트로 발견)"""
    for ch in text:
        if "가" <= ch <= "힣" and (ord(ch) - 0xAC00) % 28 == 20 and ch not in ACTION_STATIVE:
            return True
    return False
# 마지막 줄 = 결론. 상태가 **바뀌었다**는 표지가 있어야 한다.
RESOLVE_RE = re.compile(r"(안 |안돼|아니|이제|괜찮|덜 |더는|더 이상|풀렸|나았)")
# 어미를 잘라 글자수를 맞추는 것 — 「«아무것도 없어» 해」. 길이는 기계가 재는데
# **문장이 끝났는지는 아무도 안 봤다**(2026-08-18 사용자 지적: "안 친절해").
CLIPPED_RE = re.compile(r'''[»”'"]\s*(해|함|하|했)$''')

# 🔴 제목이 «약속»을 거는 낱말 (S34). 이게 제목에 있으면 본문이 갚아야 한다.
#    2026-08-18: 「진짜 이유」로 걸고 안 갚은 대본이 통과한 뒤 생겼다.
PROMISE_WORDS = ("이유", "왜", "때문", "비밀", "진짜", "차이", "속마음", "정체")

# CTA 는 이야기 밖 엔드카드다 — 권위는 ADR-0009 이고 §5 자막 1종의 대상이 아니다.
SOFT = "아이가 직접 만드는 동화책, 곧 나와요.//[[프로필 링크]]에서 먼저 알려드려요."
FOLLOW = "팔로우하고 받기"
PROMISE_PHRASE = "매일 밤 한 장"


def cap_lines(cut):
    """컷의 자막 줄 목록. `vo` 는 한 줄짜리 dict 도, 문자열도 허용한다."""
    vo = cut.get("vo")
    if isinstance(vo, list):
        return vo
    return [vo] if vo else []


def cap_width(text):
    """자막의 «한글 한 자» 단위 폭. 한글=1.0 · 공백=0.35 · 라틴/숫자/기호=0.55.

    🔴 `==강조==` 표시는 **빼고 잰다** (ADR-0034 ④). 안 빼면 `==엄마==`(2자)가 6자로
    세어져 폭 상한 13이 조용히 깎인다 — 강조를 쓸수록 자막이 짧아지는 이상한 게이트가 된다."""
    text = EMPH_RE.sub(r"\1", str(text or ""))
    w = 0.0
    for ch in str(text or ""):
        if ch.isspace():
            w += CAP_W_SPACE
        elif "\uac00" <= ch <= "\ud7a3" or "\u3131" <= ch <= "\u318e":
            w += 1.0
        else:
            w += CAP_W_LATIN
    return w


def cap_text(line):
    """자막 한 줄의 텍스트. 해설형 전환 뒤로는 **문자열이 정상**이고,
    `{"text": …}` 은 옛 대사 스키마의 잔재라 호환용으로만 받는다."""
    if isinstance(line, str):
        return line
    if isinstance(line, dict):
        return line.get("text") or ""
    return ""


def hapnida(text):
    """합니다체를 찾는다 (절대룰 1 · ADR-0001).

    `합니다|습니다|입니다` 세 개만 보면 갑니다·나옵니다·모릅니다를 통째로 놓친다.
    합니다체의 실제 구조는 **받침 ㅂ + 니다**다 (`check-slides.py` 와 같은 판정).
    """
    return [m.group(0) for m in re.finditer(r"([가-힣])니다", text or "")
            if (ord(m.group(1)) - 0xAC00) % 28 == 17]


def format_history(folder):
    """지난 릴스 편들의 `meta.format` — 오래된 것부터.

    `data/log.jsonl` 이 아니라 **재고 폴더**를 본다 — 릴스는 게시 0편이라 로그에 줄이 없다.
    게시가 시작되면 로그로 옮겨도 된다(그때는 승인본이 진실이 된다).

    🔴 이력은 **검사 대상 폴더의 형제들** + 같은 `output/` 아래 `approved/` 다.
    레포 루트를 고정으로 박으면 테스트가 진짜 재고를 읽어버려 격리가 안 된다 —
    경로를 상대로 잡으면 픽스처 둘을 나란히 놓는 것만으로 로테이션을 재현할 수 있다.
    """
    here = os.path.abspath(folder.rstrip("/"))
    parent = os.path.dirname(here)                      # 보통 output/drafts
    approved = os.path.join(os.path.dirname(parent), "approved")
    found = []
    for base in (parent, approved):
        for path in glob.glob(os.path.join(base, "*", "storyboard.json")):
            if os.path.abspath(os.path.dirname(path)) == here:
                continue          # 자기 자신은 이력이 아니다
            try:
                d = json.load(open(path, encoding="utf-8"))
            except (OSError, ValueError):
                continue
            fmt = (d.get("meta") or {}).get("format")
            if fmt:
                found.append((os.path.basename(os.path.dirname(path)), fmt))
    # 폴더명이 날짜로 시작한다 — 이름순 = 시간순
    # 🔴 **자기보다 «앞선» 편만 이력이다** (2026-08-18 실측 버그).
    # 전에는 형제 폴더를 전부 모아 정렬하고 마지막을 「직전」으로 썼다. 그러면 **나중에 만든 편이
    # 「직전」이 된다** — 거짓말(08-17)을 검사하는데 08-18 편을 직전으로 집어
    # 「F3 연속」이라고 반려했다. 통과하던 편이 **다른 세션이 새 폴더를 만들자 깨졌다.**
    mine = os.path.basename(here)
    return [f for n, f in sorted(found) if n < mine]


def previous_format(folder):
    """직전 릴스 편의 `meta.format`. 없으면 None."""
    h = format_history(folder)
    return h[-1] if h else None


def check(folder):
    src = os.path.join(folder, "storyboard.json")
    if not os.path.exists(src):
        sys.exit(f"❌ storyboard.json 없음: {src}")
    d = json.load(open(src, encoding="utf-8"))
    meta, cuts, cta = d.get("meta") or {}, d.get("cuts") or [], d.get("cta") or {}
    err = []
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    # 🔴 여기서 한 번만 읽는다. 전에는 S6 블록(훅 컷이 있을 때만 도는 자리) 안에서 정의해서,
    #    훅 컷이 없는 대본이 오면 뒤쪽 규칙이 NameError 로 죽었다.
    voiced_ep = bool(meta.get("voiced"))

    # ── S1. 에셋 ── 없는 파일로 렌더하면 빈 칸이 조용히 나온다
    for c in cuts:
        if c.get("card") and not os.path.exists(
                os.path.join(root, "brand", "assets", "cards", c["card"])):
            err.append(f"S1 컷{c.get('n')}: 없는 카드 {c['card']}")

    # ── S2. 폐기 필드 ── 렌더가 안 받는 걸 들고 있으면 승인본과 영상이 갈린다
    for c in cuts:
        for k, why in DEAD_FIELDS.items():
            if c.get(k):
                err.append(f"S2 컷{c.get('n')}.{k}: 폐기된 필드 — {why}")

    # ── S3. 컷 종류 ── 전부 움직이는 장면. 제목 카드도 정지 해설도 없다
    kinds = [c.get("kind") for c in cuts]
    if set(kinds) != {"scene"}:
        err.append(f"S3 컷은 전부 kind='scene' 이어야 한다 (제목 카드·해설 프레임 폐기): {kinds}")

    # ── S4. 컷 수 ──
    # 🔴 F3 는 컷 수가 다르다 (ADR-0032 · 스펙 §4-2) — 한 항목이 2컷이라
    #    도입 3 + 항목 5×2 + 되짚 1 = 최대 14 다. 드라마는 그대로 5~8 이다.
    #    🔴 `fmt` 는 아직 아래(S12)에서 안 잡혔다 — meta 에서 직접 읽는다
    lo, hi = (5, 14) if meta.get("format") == "F3" else (5, 8)
    if not (lo <= len(cuts) <= hi):
        err.append(f"S4 장면이 {len(cuts)}개 — {lo}~{hi}개여야 한다"
                   + (" (F3 는 항목당 2컷이라 더 많다 · ADR-0032)"
                      if meta.get("format") == "F3" else ""))

    # ── S5·S6·S7. 시간 구간 (§2) ──
    # 🔴 길이 상한·하한은 없다. 34~42초 고정은 K15로 기각됐고(알고리즘은 길이가 아니라
    #    리텐션을 본다), 기각된 규칙을 게이트로 두면 규칙 전체가 못 믿을 것이 된다.
    #    완주율은 층 2가 잰다 (SCORECARD T11).
    segs = [c.get("seg") for c in cuts]
    bad_seg = [s for s in segs if s not in SEGMENTS]
    if bad_seg:
        err.append(f"S5 seg 값이 틀렸다 {bad_seg} — H(훅)·P(약속)·B(본문) 중 하나여야 한다 (§2)")
    elif not SEG_ORDER.match("".join(segs)):
        err.append(f"S5 구간 순서가 H…→P→B… 가 아니다: {''.join(segs)} "
                   f"— 훅으로 열고, 약속 한 컷으로 «뭘 보여줄지» 말하고, 본문으로 갚는다 (§2)")

    if cuts:
        h0 = cuts[0]
        # 🔴 음성판은 훅 길이를 **말하는 시간**이 정한다 (2026-08-18 사용자 지시).
        #    막으면 훅 자막이 말 끝나기 전에 넘어간다 — 금지된 어긋남이다.
        #    다만 **리텐션 위험은 사라지지 않는다**: 훅이 3초를 넘으면 인스타에서 깎인다(C-1).
        #    막는 대신 **화면에 띄운다** — 조용히 봐주면 다음 편에서 그대로 반복된다.
        if voiced_ep and h0.get("sec", 0) > HOOK_MAX_SEC:
            print(f"   🔺 S6 훅 컷이 {h0.get('sec')}초입니다 (음성판이라 막지 않습니다) — "
                  f"{HOOK_MAX_SEC}초를 넘으면 인스타에서 완주가 깎입니다(C-1). "
                  f"훅 자막을 더 짧게 쓰는 게 유일한 해결입니다")
        if not voiced_ep and h0.get("sec", 0) > HOOK_MAX_SEC:
            err.append(f"S6 훅 컷이 {h0.get('sec')}초 — {HOOK_MAX_SEC}초 이하여야 한다. "
                       f"인스타는 0.5초에 넘길지 정하는데 현행 편은 첫 3.8초가 정지였다 (C-1)")
        # 약속이 언제 시작하나 — 그 앞 컷들의 초 합
        before = 0
        for c in cuts:
            if c.get("seg") == "P":
                if before > PROMISE_BY_SEC and voiced_ep:
                    print(f"   🔺 S6 약속(P)이 {before}초에 시작합니다 (음성판이라 막지 않습니다) — "
                          f"§2 기준은 {PROMISE_BY_SEC}초입니다")
                elif before > PROMISE_BY_SEC:
                    err.append(f"S6 약속(P)이 {before}초에 시작 — {PROMISE_BY_SEC}초 안에 와야 한다 (§2)")
                break
            before += c.get("sec", 0)

    for c in cuts:
        if not str(c.get("motion") or "").strip():
            err.append(f"S7 컷{c.get('n')}.motion 이 비었다 — 정지 화면은 정보량이 0이다 (K13)")

    # ── S8. 자막은 해설이다 — 인물 대사가 아니다 (§5) ──
    # `speaker` 가 있다는 건 대사 자막으로 돌아갔다는 뜻이다. 그러면 자막 1종으로는
    # 누가 말하는지 표시할 방법이 없어 화자가 뒤섞인다 (릴스 1호에서 실제로 그랬다).
    for c in cuts:
        for i, line in enumerate(cap_lines(c)):
            if isinstance(line, dict) and "speaker" in line:
                err.append(f"S8 컷{c.get('n')}.vo[{i}].speaker — 폐기된 필드다. "
                           f"자막은 **밀리의 목소리** 하나이고 인물 대사가 아니다 (§5). "
                           f"어른은 말하지 않고 몸으로만 등장한다")

    # 🔴 형식을 먼저 읽는다 (2026-08-17) — 아래 규칙 셋이 **형식별로 갈린다.**
    #    F1·F2 는 재현물(드라마)이고 F3 는 정보성 리스트다. 재현물에서 설교는 공감을 죽이지만,
    #    「알려주는」 형식에서 「알려주지 마라」는 자기모순이다 (§6 F3).
    fmt = meta.get("format")
    drama = fmt in ("F1", "F2")

    # ── S9. 설교 금지 ── 해설형의 유일한 위험이 이것이다 (C-4). **F1·F2 에만 적용된다.**
    if drama:
        for c in cuts:
            for i, line in enumerate(cap_lines(c)):
                t = cap_text(line)
                where = f"S9 컷{c.get('n')}.vo[{i}]"
                if t.rstrip("!?. ").endswith(PREACH_END):
                    err.append(f"{where}: {t!r} — `…세요`는 **2인칭 명령**이다. "
                               f"밀리는 보는 사람을 가르치지 않는다 (§5). "
                               f"정보를 직접 알려주려면 형식이 F3 다")
                for w in PREACH_WORDS + NOT_MILLI:
                    if w in t:
                        err.append(f"{where}: {t!r} 에 {w!r} — 밀리의 목소리가 아니라 **훈계**다. "
                                   f"밀리가 «본 것»을 적어라 (§5)")

    # ── S10. 거울 (§3) ── ❌ 필수를 갈음한다. 부모가 자기를 보되 **고쳐지지는 않는다**
    # F3 는 공감이 아니라 **유용성**으로 공유를 만든다 — 거울 컷을 요구하지 않는다(§6 F3).
    if drama and not any(c.get("mirror") for c in cuts):
        err.append("S10 mirror: true 컷이 없다 — 부모가 자기 장면을 목격하는 컷이 하나는 있어야 한다 (§3). "
                   "🔴 그 부모를 고치는 컷이 아니다")

    # ── S17. 구성 기록 ── 왜 이 구성이었나가 편에 남아야 다음 편이 참고할 수 있다.
    # `reel-strategist` 가 낸 3안 중 고른 것의 한 줄 요약이다 (make-reel Phase 1-5 · 게이트 ⓪).
    # 🔴 자유 서술이라 기계가 내용을 판정하지 못한다 — **있는지만** 본다. 그래도 값이 있다:
    #    없으면 "3안을 만들고 골랐다"는 과정 자체가 통째로 생략된다.
    concept = str(meta.get("concept") or "").strip()
    if not concept:
        err.append("S17 meta.concept 누락 — 이 편이 어떤 구성인지 한 줄. "
                   "reel-strategist 3안 중 고른 것의 요약이다 (make-reel Phase 1-5)")
    elif len(concept) > 40:
        err.append(f"S17 meta.concept 이 {len(concept)}자 — 한 줄(40자 이하)이다. "
                   f"길어지면 그건 요약이 아니라 대본이다: {concept!r}")

    # ── S18. 부모가 가져갈 것 ── §4 가 요구하는데 2026-08-16까지 **배선이 0**이었다.
    # 그래서 릴스 1호를 다 만들고도 "이 편이 하고자 하는 말이 뭐냐"에 답할 수 없었다
    # (사용자 질문으로 드러남). `concept` 은 **장면 흐름**이고 `format` 은 **무엇을 시험하나**다 —
    # 둘 다 제작 지시지 메시지가 아니다.
    #
    # 🔴 화면에 나가는 문구가 아니다. §4: "문구를 주는 게 아니라 콘텐츠에 있다".
    #    그래서 자막과 달리 2인칭이어도 된다 — 다만 **추상 교훈이면 안 된다.**
    #    "오늘 밤 쓸 말 한 줄"이어야 하고, `중요해`·`소중해` 류는 쓸 수 있는 말이 아니다.
    #
    # 🔴 열린 착지(S31)에서는 이 줄이 **없어야 한다.** 처방을 안 주는 게 그 편의 설계라
    #    takeaway 를 들고 있으면 화면에 안 나가는 처방이 남는다. 아래 S31 이 그걸 반려한다.
    landing = str(meta.get("landing") or "resolved").strip()
    land_open = landing == "open"
    take = str(meta.get("takeaway") or "").strip()
    if not take and not land_open:
        err.append("S18 meta.takeaway 누락 — **부모가 이 편에서 가져가는 것** 한 줄 (§4). "
                   "이게 없으면 무엇을 겨눴는지 아무도 모르고, 맞았는지도 잴 수 없다")
    elif take:
        if take == concept:
            err.append("S18 meta.takeaway 가 concept 과 같다 — 「무슨 장면인가」와 "
                       "「부모가 뭘 가져가나」는 다른 질문이다")
        if len(take) > TAKE_MAX:
            err.append(f"S18 meta.takeaway 가 {len(take)}자 — 이제 **착지 카드에 찍혀 나가므로** "
                       f"{TAKE_MAX}자 이하다 (2026-08-17). 넘으면 카드에서 세 줄이 된다: {take!r}")
        for w in PREACH_WORDS:
            if w in take:
                err.append(f"S18 meta.takeaway 에 {w!r} — 추상 교훈은 **오늘 밤 쓸 말**이 아니다 (§4). "
                           f"부모가 실제로 할 수 있는 것으로 적어라")

    # ── S19. 아이 속마음 ── 🔴 2026-08-17 신설. 사용자 지적으로 생겼다:
    # "아이들은 이때 어떤 생각을 하고 있는지에 대한 정보가 전혀 나타나지 않는다."
    #
    # 1호는 자막 6장이 **전부 감정**이었다(혼났어·화나 있을까·눈이 마주쳤어). 부모가 이미
    # 아는 것들이라 26초를 보고도 가져갈 게 0이었다. `takeaway`(행동)만으로는 안 된다 —
    # **왜 그래야 하는지**가 없으면 그건 잔소리다. insight 가 그 «왜» 다.
    #
    # 배선: 착지 카드(`.frame.k`)에 insight → takeaway 순서로 찍힌다. 둘 중 하나라도
    # 없으면 카드가 통째로 안 나가고 그 편은 1호와 같은 상태가 된다.
    ins = str(meta.get("insight") or "").strip()
    if not ins:
        err.append("S19 meta.insight 누락 — **아이가 이때 하는 생각** 한 줄. "
                   "부모가 몰랐던 것이어야 한다 («혼나면 속상해요» 는 아는 것이다). "
                   "이게 없으면 착지 카드가 안 나가고 편은 분위기로 끝난다")
    else:
        if len(ins) > INSIGHT_MAX:
            err.append(f"S19 meta.insight 가 {len(ins)}자 — 착지 카드에서 두 줄을 넘지 않으려면 "
                       f"{INSIGHT_MAX}자 이하다: {ins!r}")
        if ins == take:
            err.append("S19 meta.insight 와 takeaway 가 같다 — 「아이가 무슨 생각을 하나」와 "
                       "「부모가 뭘 하나」는 다른 줄이다. 같으면 카드가 같은 말을 두 번 한다")
        for w in PREACH_WORDS:
            if w in ins:
                err.append(f"S19 meta.insight 에 {w!r} — 속마음은 교훈이 아니라 **관찰**이다")
        if any(ins.endswith(e) for e in PREACH_END):
            err.append(f"S19 meta.insight 가 {PREACH_END} 로 끝난다 — 이건 지시다. "
                       f"아이가 무슨 생각을 하는지를 적어라: {ins!r}")

    # ── S31. 착지 종류 ── 🔴 2026-08-18 신설 (ADR-0017 · 사용자 확정).
    #
    # 닫힌 착지는 ②에서 행동을 정해주고, 열린 착지는 그 자리에서 **묻고 만다**.
    # 열린 착지가 노리는 건 「부모가 자기 쪽을 말하고 싶어지는 것」이다 —
    # 판정을 우리가 해버리면 말할 게 없어지므로, 아래 셋을 기계로 지킨다:
    #
    #   ① 선택은 **정확히 둘**이고 서로 달라야 한다 (셋이면 객관식이 된다)
    #   ② 선택 두 칸의 **형태가 같아야** 한다 — 한쪽만 명사구·한쪽만 서술구면
    #      형태가 갈리고, 형태가 갈리면 «둘 중 하나»가 아니라 «본문과 곁가지»로 읽힌다
    #      (S26 이 F3 리스트에서 같은 판정을 한다 — 근거를 복제하지 규칙을 복제하지 않는다)
    #   ③ 선택에 **처방 어휘가 없어야** 한다 — 「~하세요」가 붙는 순간 그건 선택지가 아니다
    #
    # 🔴 이 규칙은 **주제까지는 못 본다.** 근거가 한쪽으로 나온 것(체벌 같은)을 갈림으로
    #    포장하면 거짓 균형이고 육아 브랜드에서 제일 위험한데, 그건 사람이 판정한다
    #    (`docs/REEL-GRAMMAR.md` §5 「열어도 되는 주제인가」 세 줄).
    if landing not in LANDINGS:
        err.append(f"S31 meta.landing={landing!r} — {LANDINGS} 중 하나다. "
                   f"닫으면 resolved(행동을 준다), 열면 open(묻고 만다)")
    elif land_open:
        if take:
            err.append(f"S31 열린 착지인데 meta.takeaway 가 있다: {take!r} — "
                       f"화면에 안 나가는 처방이 남는다(1호 사고와 같은 형태). "
                       f"빼거나 landing 을 resolved 로 둬라")
        q = str(meta.get("landQ") or "").strip()
        if not q:
            err.append("S31 meta.landQ 누락 — 열린 착지는 **화면에 나가는 질문 한 줄**이 "
                       "takeaway 자리를 대신한다 («우리집은 어느 쪽인가요?»)")
        else:
            if not q.endswith("?"):
                err.append(f"S31 meta.landQ 가 물음표로 안 끝난다: {q!r} — "
                           f"묻는 화면인데 묻는 모양이 아니면 부모는 답할 생각을 안 한다")
            if len(q) > LANDQ_MAX:
                err.append(f"S31 meta.landQ 가 {len(q)}자 — 한 줄에 앉으려면 {LANDQ_MAX}자 "
                           f"이하다(5.4cqw). 두 줄로 접히면 물음표가 눈에서 멀어진다: {q!r}")
        ch = meta.get("landChoices") or []
        if not isinstance(ch, list) or len(ch) != CHOICES_N:
            err.append(f"S31 meta.landChoices 가 {len(ch) if isinstance(ch, list) else ch!r} — "
                       f"정확히 {CHOICES_N}개다. 셋이 되면 갈림이 아니라 객관식이고, "
                       f"하나면 그냥 처방이다")
        else:
            ch = [str(x).strip() for x in ch]
            if ch[0] == ch[1]:
                err.append("S31 meta.landChoices 두 칸이 같다 — 고를 게 없다")
            for c0 in ch:
                if not c0:
                    err.append("S31 meta.landChoices 에 빈 칸이 있다")
                elif len(c0) > CHOICE_MAX:
                    err.append(f"S31 선택지가 {len(c0)}자 — 칸 폭(≈46%)에 들어가려면 "
                               f"{CHOICE_MAX}자 이하다: {c0!r}")
                for w in PREACH_WORDS:
                    if w in c0:
                        err.append(f"S31 선택지에 {w!r} — 선택지는 처방이 아니다: {c0!r}")
                if any(c0.endswith(e) for e in PREACH_END):
                    err.append(f"S31 선택지가 {PREACH_END} 로 끝난다 — 그건 시키는 말이다: {c0!r}")
            tails = {c0[-1] for c0 in ch if c0}
            if len(tails) > 1:
                err.append(f"S31 선택지 형태가 섞였다: {sorted(tails)} — 끝 글자를 맞춰 "
                           f"«둘 중 하나»로 읽히게 해라(「안아준다」/「기다린다」). "
                           f"형태가 갈리면 한쪽이 본문, 한쪽이 곁가지로 보인다")

    # ── S20. 고정 제목 ── 본문 컷 **전부**의 상단에 찍힌다(2026-08-17 신설).
    # 1호는 제목 노출이 0초였다 — 중간에 들어온 시청자에게 「지금 뭘 보고 있나」가 없었다.
    # 레퍼런스 릴스(TOP 6)는 같은 제목이 재생 구간 100% 에 붙어 있다.
    title = str(meta.get("title") or "").strip()
    if not title:
        err.append("S20 meta.title 누락 — 본문 내내 상단에 붙는 고정 제목이다")
    elif len(title) > TITLE_MAX:
        err.append(f"S20 meta.title 이 {len(title)}자 — 한 줄로 앉으려면 {TITLE_MAX}자 이하다 "
                   f"(4.3cqw · 안전폭 84%): {title!r}")

    # ── S21. 폭로 컷 ── 속마음이 착지 카드에만 있으면 **끝까지 본 사람만** 가져간다.
    # 이야기 안에도 한 번은 나와야 한다 — `mirror` 와 같은 방식으로 컷에 표시한다.
    # F3 는 항목 전부가 폭로다(순위 하나하나가 「몰랐던 것」) — 별도 표시를 요구하지 않는다.
    if drama and not any(c.get("reveal") for c in cuts):
        err.append("S21 reveal: true 컷이 없다 — 아이의 생각이 **부모의 예상과 어긋나는** 컷이 "
                   "하나는 있어야 한다 (2026-08-17). 감정만 나열하면 부모는 이미 아는 걸 다시 본다")

    # ── S22. F3 정보성 리스트 ── 순위·이름표·열린 고리 (§6 F3 · 2026-08-17) ────────
    if fmt == "F3":
        kind = meta.get("listKind") or LIST_KIND_DEFAULT
        if kind not in LIST_KINDS:
            err.append(f"S22 meta.listKind={kind!r} — {LIST_KINDS} 중 하나다 (ADR-0021). "
                       f"고르는 기준은 «그 서열·순서가 실재하는가» 이고, 없으면 «list» 다")
            kind = LIST_KIND_DEFAULT
        elif kind not in KIND_PROVEN:
            print(f"   🔺 S22 listKind=«{kind}» 는 **아직 만든 편이 없어 규칙이 검증되지 않았다** — "
                  f"지금은 «list» 규칙으로 봅니다. 이 편이 첫 편이면 실물을 보고 규칙을 "
                  f"다시 정하세요 (ADR-0021)")
        ranked = [c for c in cuts if c.get("rank")]
        # 🔴 **한 항목 = 2컷** (ADR-0032 · 스펙 §4-2). 자막이 [상황+이유 융합] [아이의 말] 둘이고
        #    줄마다 컷 하나라, `rank` 가 **같은 값으로 정확히 두 번** 나온다.
        #    항목 수·순서 판정은 그래서 «중복을 없앤 등장 순서»로 본다.
        pair = {}
        for c in ranked:
            pair.setdefault(c["rank"], []).append(c)
        odd = sorted(r for r, g in pair.items() if len(g) != 2)
        if odd:
            err.append(f"S22 항목 {odd} 이 2컷이 아니다 — 한 항목은 [상황+이유] [아이의 말] "
                       f"두 컷이다 (스펙 §4-2). 지금 컷 수: "
                       f"{ {r: len(g) for r, g in sorted(pair.items())} }")
        ranks, _seen = [], set()
        for c in ranked:
            if c["rank"] not in _seen:
                _seen.add(c["rank"]); ranks.append(c["rank"])
        if not (LIST_MIN <= len(ranks) <= LIST_MAX):
            err.append(f"S22 순위 항목이 {len(ranks)}개 — {LIST_MIN}~{LIST_MAX}개다 (기본 5). "
                       f"늘리면 클립이 늘고 길이가 상한을 넘는다 (§6 F3 규격 · S47)")
        if sorted(ranks) != list(range(1, len(ranks) + 1)):
            err.append(f"S22 순위가 1..N 이 아니다: {ranks} — 리스트 판이 빈 칸을 그리지 못한다. "
                       f"1위부터 빠짐없이 이어져야 한다")
        # 🔴 컷 배열이 **판이 채워지는 방향**과 같아야 화면과 대본이 안 어긋난다 (ADR-0021).
        #    `rank` 만 역순(N→1)이다 — 마지막에 1위가 오는 게 페이오프이기 때문이다.
        #    `list`·`step`·`compare` 는 서열이 없거나 순서가 실재하므로 **1→N** 이다.
        elif kind == "rank" and ranks != sorted(ranks, reverse=True):
            err.append(f"S22 컷 순서가 역순이 아니다: {ranks} — `rank` 는 판이 **아래에서부터** "
                       f"채워진다(N위 → 1위). 서열이 없으면 `meta.listKind` 를 «list» 로 두어라")
        elif kind != "rank" and ranks != sorted(ranks):
            _dir = KIND_DESC.get(kind, "1→N")
            err.append(f"S22 컷 순서가 1→N 이 아니다: {ranks} — `{kind}` 는 판이 "
                       f"{_dir} 로 채워진다 (ADR-0021)")
        for c in ranked:
            lab = str(c.get("label") or "").strip()
            if not lab:
                err.append(f"S22 컷{c.get('n')}.label 누락 — 리스트 판에 찍히는 항목 이름이다")
            elif cap_width(lab) > LABEL_WIDTH_MAX:
                err.append(f"S22 컷{c.get('n')}.label 이 {len(lab)}자 — 판 폭(62%)에 들어가려면 "
                           f"{LABEL_WIDTH_MAX} (폭) 이하다: {lab!r}")
        # ── S24. 항목 자막의 «모양» ── 🔴 2026-08-17 레퍼런스 실측으로 생긴 규칙.
        # 1호 초안이 여기서 틀렸다: 「두 살 반에 시작」·「금방 들통나요」는 한 설명을 네 토막으로
        # 쪼갠 것이라 **순서를 바꿀 수 없었다.** 그건 순위가 아니라 단계다.
        #
        # 「항목이 나란한가」는 기계가 못 잰다. 대신 **모양**을 강제하면 작가가 나란하게 쓴다:
        #   ① 첫 자막이 `N위` 로 시작한다 — 호명이 없으면 항목이 아니라 서술이다
        #   ② 자막이 3줄이다 — 호명 · 조건 · 결과. 한 줄이면 사실을 던진 것이고,
        #      「조건 → 결과」 인과 한 쌍이 없으면 정보가 아니라 주장이다 (§6 F3 골격 ②)
        for c in ranked:
            ls = [cap_text(x) for x in cap_lines(c)]
            if not (ITEM_LINES_MIN <= len(ls) <= ITEM_LINES_MAX):
                err.append(f"S24 컷{c.get('n')} 자막이 {len(ls)}줄 — "
                           f"{ITEM_LINES_MIN}~{ITEM_LINES_MAX}줄이다 "
                           f"(상황 · 이유 · **아이의 말**). §6 F3 골격 ②")
                continue
            # 🔴 마지막 줄은 **아이가 실제로 하는 말**이다 (2026-08-17 사용자 대본으로 교체).
            #    내 초안은 3번째 줄이 「안 했다고 먼저 말해요」 — **해설**이었다.
            #    사용자 것은 「"나 안 했어"」 — **인용**이다. 부모가 실제로 듣는 그 말이 화면에
            #    뜨면 0.5초에 알아본다. 정보성인데 거울까지 붙는다.
            # 🔴 «아이의 말»로 닫는 것은 **`rank` 골격의 장치**다 (ADR-0021 로 한정).
            #    `list` 는 항목이 나란한 «현상»이라 마지막 줄이 이유로 끝나는 게 자연스럽다.
            #    전 골격에 인용을 요구하면 없는 대사를 지어내게 되고 그게 더 나쁘다.
            # 🔴 자막이 1줄이 되면서 «아이의 말»은 **항목의 두 번째 컷**으로 옮겨갔다.
            #    첫 컷인지 둘째 컷인지는 pair 로 안다.
            _idx = pair.get(c.get("rank"), []).index(c) if c in pair.get(c.get("rank"), []) else 0
            # ── S39. ① 줄에 «인과 표지» ── 스펙 §4-1
            #    상황과 이유를 한 줄로 합쳤으므로, 인과 표지가 없으면 이유가 빠진 것이다.
            if _idx == 0:
                _l0 = cap_text(ls[0]) if ls else ""
                if not any(m in _l0 for m in CAUSAL_MARKERS):
                    err.append(f"S39 컷{c.get('n')} 항목 {c.get('rank')} 의 첫 줄에 인과 표지가 "
                               f"없다: {_l0!r} — {'·'.join(CAUSAL_MARKERS)} 중 하나가 있어야 "
                               f"«이유»가 산다. 상황만 남으면 3줄을 2줄로 줄인 뜻이 사라진다 "
                               f"(스펙 §4-1)")
            if kind == "rank" and _idx == 1 and ls and not any(q in ls[0] for q in QUOTE_MARKS):
                err.append(f"S24 컷{c.get('n')} 둘째 컷 자막이 인용이 아니다: {ls[0]!r} — "
                           f"**아이가 실제로 하는 말**을 따옴표로 적어라(«나 안 했어»). "
                           f"해설이 오면 부모는 알아보지 못한다 (§6 F3 골격 ③)")
            # 🔴 「N위는」 호명은 **안 쓴다** (2026-08-17). 리스트 판이 순위를 보여주므로
            #    자막에 번호를 또 넣으면 중복이고, 그 글자만큼 내용이 밀린다.
            #    레퍼런스는 판이 없어서 말로 번호를 불렀다 — 우리는 판이 그 일을 한다.
            if kind == "rank" and ls[0].startswith(f"{c.get('rank')}위"):
                err.append(f"S24 컷{c.get('n')} 첫 자막이 «{c.get('rank')}위»로 시작한다: {ls[0]!r} — "
                           f"순위는 **리스트 판**이 보여준다. 자막의 글자는 내용에 쓴다 "
                           f"(레퍼런스는 판이 없어서 말로 불렀다)")

        # ── S49. 되짚는 질문 컷 ── REEL-GRAMMAR §6 은 F3 에 «항목 뒤 되짚는 질문 컷»을 요구한다.
        # 🔴 열린 착지에서는 `meta.landQ` 가 그 일을 이미 한다 — 「몇 번까지 참아야 할까요?」가
        #    되짚는 질문이다. 30초 안에 둘 다 넣을 수 없고 둘은 사실상 중복이다 (스펙 §8-3).
        #    닫힌 착지에는 겸할 landQ 가 없으므로 그대로 요구한다.
        if landing == "resolved":
            _last = max((i for i, c in enumerate(cuts) if c.get("rank")), default=-1)
            if _last >= 0 and not any(
                    cap_text((cap_lines(c) or [""])[0]).rstrip().endswith("?")
                    for c in cuts[_last + 1:]):
                err.append("S49 되짚는 질문 컷이 없다 — 항목 뒤에 «?» 로 끝나는 컷이 하나 "
                           "있어야 한다 (REEL-GRAMMAR §6). 열린 착지였다면 landQ 가 겸하지만 "
                           "이 편은 landing=resolved 다 (스펙 §8-3)")

        # ── S25. 주제 선언 ── 🔴 2026-08-17 사용자 지적으로 생긴 규칙.
        # 첫 대본은 도입이 자막 2줄이었고 「너무 짧아서 무엇을 말하려는 건지 모르겠다」가 나왔다.
        # 원인은 **주제 선언을 자막으로 안 한 것**이다 — 제목 띠에만 있었다.
        # 🔴 시청자는 자막을 읽고 띠는 안 읽는다. 「띠에 있으니 됐다」는 1호의
        #    「미리보기에만 있었다」와 같은 종류의 실수다 (§6 F3 도입 3박자 ①).
        # 기계 검사: **첫 컷 자막에 항목 수(숫자)가 있어야 한다.** 「5가지」·「TOP 5」·「다섯」
        first = " ".join(cap_text(x) for x in cap_lines(cuts[0])) if cuts else ""
        # 🔴 한 항목이 2컷이므로 «항목 수»는 컷 수가 아니라 **중복 없는 rank 개수**다
        #    (ADR-0032 · 스펙 §4-2). len(ranked) 를 쓰면 「6가지」를 요구해 대본이 거짓말이 된다.
        n_items = len(ranks)
        words = (str(n_items),) + NUM_WORD.get(n_items, ())
        if not any(w and w in first for w in words):
            err.append(f"S25 첫 자막에 항목 수가 없다: {first!r} — «{n_items}가지»·«TOP {n_items}»처럼 "
                       f"**무엇을 몇 개 알려줄지 자막으로** 말해야 한다. 제목 띠에만 있으면 "
                       f"시청자는 못 읽는다 (§6 F3 도입 3박자 ①)")

        # ── S26. 판 글귀의 «형태»가 통일돼야 한다 (2026-08-17 사용자 지적) ─────────
        # 초판 label 은 「혼날까 봐 감출 때」(~할 때) · 「무서운데 아니라고」(불완전) ·
        # 「마음에 안 드는데 좋다고」(불완전) 로 **어미가 세 종류로 섞이고 셋은 문장이 안 끝났다.**
        # 레퍼런스는 전부 「~하기」로 통일돼 **판만 읽어도 리스트가 이해된다.**
        #
        # 「완결된 구인가」는 기계가 못 잰다. **형태가 섞였나**는 잴 수 있다 —
        # 전부 인용이거나 전부 아니어야 하고, 인용이 아니면 어미가 같아야 한다.
        labs = [str(c.get("label") or "") for c in ranked]
        quoted = [any(q in l for q in QUOTE_MARKS) for l in labs]
        if any(quoted) and not all(quoted):
            mixed = [ranked[i].get("n") for i, q in enumerate(quoted) if not q]
            err.append(f"S26 판 글귀 형태가 섞였다 — 컷{mixed} 만 인용이 아니다. "
                       f"전부 «아이의 말»이거나 전부 «행동구»여야 판만 읽어도 리스트가 이해된다")
        elif labs and not any(quoted):
            tails = {l.strip()[-2:] for l in labs if len(l.strip()) >= 2}
            if len(tails) > 1:
                err.append(f"S26 판 글귀 어미가 섞였다: {sorted(tails)} — 「~할 때」·「~하기」처럼 "
                           f"**하나로 통일**해라. 섞이면 판이 목록으로 안 읽힌다")

        # ── S33. 판 글귀는 **혼자 읽혀야 한다** ── 🔴 2026-08-18 사고로 생겼다.
        # 판 글귀를 「라고 부인해요 / 라고 자랑해요」 형태로 바꿔 내보냈더니 판이 이렇게 나갔다:
        #     1. 라고 배려해요   2. 라고 자랑해요   3. 라고 남 탓해요 …
        # 붙을 데가 없는 조각 다섯 줄이다. 리스트 판은 **항목이 쌓여서 끝까지 남으므로**
        # 각 줄이 앞 자막 없이도 혼자 읽혀야 한다 — 자막과 달리 «그 순간»의 맥락이 없다.
        #
        # 🔴 나는 이 위험을 말로 경고까지 하고도 **판을 렌더해 보지 않고** 내보냈다.
        #    그래서 규칙을 둘로 만든다: 여기서 «의존 형태»를 막고,
        #    `make-reel` 규칙 ⑬ 이 «판이 바뀌면 다 찬 판을 굽어 눈으로 본다»를 절차로 만든다.
        DEPENDENT = ("라고", "하고", "그리고", "면서", "라며", "처럼", "때문에", "해서")
        for c in ranked:
            lab = str(c.get("label") or "").strip()
            first = lab.split()[0] if lab.split() else ""
            if first in DEPENDENT:
                err.append(f"S33 컷{c.get('n')} 판 글귀가 «{first}»로 시작한다: {lab!r} — "
                           f"앞말에 붙어야 뜻이 서는 조각이다. 판은 항목이 **쌓여서 끝까지 남으므로** "
                           f"각 줄이 혼자 읽혀야 한다. 아이의 말(«…») 이나 완결된 구로 써라")

        # 열린 고리 — 페이오프 위치를 **자막으로** 못박는다.
        # 🔴 별도 필드(`meta.tease`)로 두지 않는다. 화면에 안 나가는 필드를 또 만들면
        #    그게 바로 1호에서 터진 사고다(takeaway 가 미리보기에만 있었다).
        lead = [cap_text(l) for c in cuts if c.get("seg") in ("H", "P") for l in cap_lines(c)]
        toks = KIND_HOOK.get(kind, KIND_HOOK["list"])
        if not any(any(k in t for k in toks) for t in lead):
            err.append(f"S22 열린 고리 없음 — 훅·약속 **자막**에 {' 또는 '.join('«%s»' % t for t in toks)} "
                       f"가 나와야 한다. 페이오프가 **어디 있는지** 미리 알려주는 게 F3 의 리텐션 "
                       f"엔진이다. `{kind}` 는 서열이 아니라 **위치**로 건다 (ADR-0021)"
                       if kind != "rank" else
                       "S22 열린 고리 없음 — 훅·약속 **자막**에 «1위» 가 나와야 한다. "
                       "«특히 마지막 1위가…» 처럼 페이오프 위치를 미리 알려주는 게 F3 의 "
                       "리텐션 엔진이다 (§6 F3 이식 장치 3)")
    else:
        stray = [c.get("n") for c in cuts if c.get("rank") or c.get("label")]
        if stray:
            err.append(f"S22 컷{stray} 에 rank/label 이 있는데 형식이 {fmt} 다 — "
                       f"리스트 판은 F3 전용이다. 형식을 F3 로 두거나 필드를 빼라")

    # ── S29. 착지 카드 길이 ── 🔴 ADR-0032 가 «글자수 기반»을 «고정»으로 바꿨다.
    # 옛 규칙은 글자수 ÷ 12자/초 로 2.5~4.0초를 냈다. 그런데 정지 예산(꼬리 5초)이 생기면서
    # 착지에 쓸 수 있는 초가 CTA(2.5) 를 빼면 **2.5초 하나뿐**이다. 계산할 게 없어졌으므로
    # 계산을 지운다. 닫힌 착지는 정지 카드 자체가 없다 — 착지 문구가 마지막 컷 자막이 된다.
    if landing == "open":
        got = meta.get("landSec")
        if got is None:
            err.append(f"S29 meta.landSec 누락 — 열린 착지는 {LAND_STILL}초 고정이다 (ADR-0032 ④)")
        elif abs(float(got) - LAND_STILL) > 0.05:
            err.append(f"S29 meta.landSec={got} — {LAND_STILL}초 고정이다. "
                       f"정지 예산이 꼬리 {TAIL_STILL_MAX}초뿐이고 CTA 가 {CTA_SEC}초를 쓴다")
    elif meta.get("landSec"):
        err.append(f"S29 landing=resolved 인데 meta.landSec={meta.get('landSec')} — "
                   f"닫힌 착지는 정지 카드가 없다. 착지 문구는 **마지막 컷 자막**으로 "
                   f"들어간다 (ADR-0032 ④ · 스펙 §3-3)")

    # ── S40. 컷과 «자막 한 줄» 이 각각 상한을 넘지 않는다 ── ADR-0032 ① (2026-08-19 개정)
    # 화면은 컷마다 바뀌고 자막은 줄마다 바뀐다 — 둘 다 걸어야 리듬이 산다.
    _cut_cap = CUT_MAX_SEC_VOICED if voiced_ep else CUT_MAX_SEC
    for c in cuts:
        _sec = float(c.get("sec") or 0)
        if _sec > _cut_cap + 0.001:
            err.append(f"S40 컷{c.get('n')} 이 {_sec}초 — 컷 상한 {_cut_cap}초다. "
                       f"컷을 쪼개라 (ADR-0032)")
        # 🔴 줄 상한은 **자막만 나가는 편에만** 건다. 음성판은 한 줄이 머무는 시간이
        #    «그 줄을 말하는 시간»으로 고정돼서, 상한을 걸면 말이 끝나기 전에 자막이 넘어간다
        #    — S32 가 같은 이유로 음성판을 이미 뺐다(ADR-0018 ③).
        if not voiced_ep:
            _n = max(1, len(cap_lines(c)))
            if _sec / _n > LINE_MAX_SEC + 0.001:
                err.append(f"S40 컷{c.get('n')} 은 자막 {_n}줄에 {_sec}초 = 한 줄이 "
                           f"{_sec / _n:.2f}초 머문다 — 줄 상한 {LINE_MAX_SEC}초다. "
                           f"자막을 줄이거나 줄을 하나 더 쪼개라")

    # ── S38. 컷이 «클립 가용 길이»를 넘지 않는다 ──
    # 🔴 전에는 넘으면 슬로모(1.25배) + 마지막 프레임 정지로 때웠다. ADR-0032 ③ 이 그 길을
    #    없앴으므로 이제 여기서 죽어야 한다. 고칠 곳은 자막(짧게)이나 클립(새로 굽기)이다.
    for c in cuts:
        cf = float(c.get("clipFrom") or 0)
        avail = round(CLIP_SEC - cf, 2)
        if float(c.get("sec") or 0) > avail + 0.001:
            err.append(f"S38 컷{c.get('n')}: {c.get('sec')}초인데 클립 가용은 {avail}초 "
                       f"(클립 {CLIP_SEC}초 − clipFrom {cf}). 슬로모·정지 보정은 폐지됐다 "
                       f"(ADR-0032 ③) — 자막을 줄이거나 클립을 새로 구워라")

    # ── S41. 훅 강도 ── ADR-0034 ②
    _hooks = [c for c in cuts if c.get("seg") == "H"]
    if _hooks:
        _joined = " ".join(cap_text(x) for c in _hooks for x in cap_lines(c))
        if not ("?" in _joined
                or any(ch.isdigit() for ch in _joined)
                or any(w in _joined for w in HOOK_NEG)
                or any(w in _joined for w in HOOK_NUM_WORDS)):
            err.append(f"S41 훅에 ?·숫자·부정어가 하나도 없다: {_joined!r} — 셋 중 하나는 "
                       f"있어야 한다 (ADR-0034 ②). 평서 라벨은 훅이 아니다")

    # ── S42. 같은 클립 인접 컷은 점프컷 ── ADR-0034 ①
    for _a, _b in zip(cuts, cuts[1:]):
        if _a.get("clip", _a.get("n")) != _b.get("clip", _b.get("n")):
            continue
        _end = float(_a.get("clipFrom") or 0) + float(_a.get("sec") or 0)
        _start = float(_b.get("clipFrom") or 0)
        if _start - _end < JUMPCUT_GAP - 0.001:
            err.append(f"S42 컷{_b.get('n')} 이 컷{_a.get('n')} 과 같은 클립인데 구간이 "
                       f"이어진다 ({_end:.2f}초 → {_start:.2f}초). {JUMPCUT_GAP}초 이상 "
                       f"건너뛰어야 화면에 컷으로 보인다 — 이어 붙이면 그냥 연속 재생이다 "
                       f"(ADR-0034 ①)")

    # ── S43. 자막 강조 상한 ── ADR-0034 ④ · T11 부분 개방
    _emph_total = 0
    for c in cuts:
        _k = sum(len(EMPH_RE.findall(cap_text(x))) for x in cap_lines(c))
        _emph_total += _k
        if _k > EMPH_PER_CUT:
            err.append(f"S43 컷{c.get('n')} 에 강조가 {_k}개 — 컷당 {EMPH_PER_CUT}개다 "
                       f"(ADR-0034 ④). 바뀌는 것은 «색 하나»뿐이다")
    if _emph_total > EMPH_PER_EP:
        err.append(f"S43 편에 강조가 {_emph_total}개 — 편당 {EMPH_PER_EP}개다. "
                   f"상한 없는 개방은 개방이 아니라 T11 폐기다")

    # ── S44. 화자 ── ADR-0033
    speaker = str(meta.get("speaker") or "").strip()
    if speaker not in SPEAKERS:
        err.append(f"S44 meta.speaker={speaker!r} — {SPEAKERS} 중 하나다 (ADR-0033). "
                   f"«둘 다»는 없다: 한 편 안에서 화자가 갈리면 «누구 얘기인지»를 매번 다시 "
                   f"잡아야 하고, 자막 1종(T11)으로는 화면에서 못 가른다")

    # ── S45. 대칭 화자 규칙 ── REEL-GRAMMAR §5 를 speaker 로 갈라 적용한다.
    # child 편은 어른이 자막으로 말하지 않고, parent 편은 **아이가** 자막으로 말하지 않는다.
    # 기계가 보는 것은 «인용부호가 있나» 하나뿐이다 — 약한 게이트다.
    # 🔴 **인용 금지를 걷어냈다** (2026-08-19 · parent 편 1호에서 드러났다).
    #    초판은 parent 편의 인용을 전부 막았다 — «인용 = 아이의 말 = 화자가 둘» 로 봤기 때문이다.
    #    그런데 **부모가 자기가 한 말을 인용하는 것**은 화자가 안 갈린다. 같은 사람이다.
    #    그리고 그게 이 형식의 핵심이다: 거울 재현(F1)에서 부모가 목격하는 대상이 자기 목소리인데,
    #    인용을 막으면 「그 말을 했어」로 뭉개져 **자막만 읽는 사람은 무슨 말인지 모른다**
    #    (사용자 판정 2026-08-19: *"무슨 말을 했다는 건데"*). 삽질 방지 규칙 ⑦ 위반을
    #    계약이 강제하고 있었던 셈이다.
    #
    # 🔴 **기계는 «누구의 인용인가»를 못 본다.** 그래서 검사를 없애고 사람이 보는 항목으로 내린다
    #    (REEL-GRAMMAR §5 가 원래 그렇게 한다 — "판정 못 하는 것도 있다"). 규칙 자체는 살아 있다:
    #    parent 편에서 **아이가** 자막으로 말하지 않는다. 그건 `REEL-SCRIPT` §4 사람 반려 목록에 있다.

    # ── S46. 화자 로테이션 ── 아이 2 : 부모 1 (ADR-0033 ⑦)
    # 🔴 이력은 data/log.jsonl 이 아니라 **재고 폴더**에서 읽는다 — 게시 0편이라 로그가 비었다.
    #    형식 로테이션(S12)이 같은 사정으로 같은 방식을 쓴다.
    _hist, _parent_dir = [], os.path.dirname(os.path.abspath(folder))
    if os.path.isdir(_parent_dir):
        for _name in sorted(os.listdir(_parent_dir), reverse=True):
            _p = os.path.join(_parent_dir, _name, "storyboard.json")
            if os.path.abspath(os.path.join(_parent_dir, _name)) == os.path.abspath(folder):
                continue
            if os.path.exists(_p):
                try:
                    _sp = (json.load(open(_p, encoding="utf-8")).get("meta") or {}).get("speaker")
                except (ValueError, OSError):
                    continue
                if _sp:
                    _hist.append(_sp)
            if len(_hist) >= SPEAKER_WINDOW - 1:
                break
    _win = ([speaker] + _hist)[:SPEAKER_WINDOW]
    if len(_win) == SPEAKER_WINDOW and _win.count("parent") != 1:
        err.append(f"S46 최근 {SPEAKER_WINDOW}편의 화자가 {_win} — parent 가 정확히 1편이어야 "
                   f"한다 (아이 2 : 부모 1 · ADR-0033 ⑦). 로테이션이 없으면 한쪽으로 쏠려 "
                   f"대조군이 안 생긴다 — 카드뉴스에서 실제로 그랬다")

    # ── S48. 닫힌 착지를 «잘라 붙이지» 마라 ── 스펙 §3-3
    if landing == "resolved" and take and cuts:
        _last = cap_text((cap_lines(cuts[-1]) or [""])[-1])
        if _last and _last == str(take).strip():
            err.append(f"S48 마지막 컷 자막이 meta.takeaway 와 글자가 같다: {_last!r} — "
                       f"takeaway 는 40자까지 받고 자막은 폭 {CAP_WIDTH_VOICED} 다. "
                       f"착지 한 줄은 **다시 써야** 한다 (스펙 §3-3)")

    # ── S50. 가속 구조 ── ADR-0032 (2026-08-19 사용자 확정)
    # 🔴 **본문(B)에서만 잰다** (2026-08-19 정정). 훅·약속은 «여는 자리»라 리듬이 다르다 —
    #    훅을 일부러 짧게 쪼개면 앞 절반 평균이 떨어져서 «가속했는데 규칙에 걸리는» 일이 난다
    #    (parent 1호에서 실제로 났다: 훅을 2컷으로 쪼개니 앞 3.25 · 뒤 3.82 로 실패).
    #    가속은 «이야기가 조여드는 것»이고 그건 본문의 일이다.
    _body = [c for c in cuts if c.get("seg") == "B"]
    if len(_body) >= 4:
        _secs = [float(c.get("sec") or 0) for c in _body]
        _h = (len(_secs) + 1) // 2                 # 앞 절반(홀수면 앞이 하나 더)
        _front = sum(_secs[:_h]) / _h
        _back = sum(_secs[_h:]) / max(1, len(_secs) - _h)
        if _back > _front + 0.001:
            err.append(f"S50 본문 뒤 절반이 앞보다 길다 (앞 {_front:.2f}초 · 뒤 {_back:.2f}초) — "
                       f"뒤로 갈수록 짧아져야 텐션이 오른다. 뒤쪽 자막을 줄여라 "
                       f"(훅·약속은 안 센다 — 여는 자리라 리듬이 다르다)")
        if _secs and _secs[-1] > max(_secs[:-1]) + 0.001:
            err.append(f"S50 마지막 본문 컷이 제일 길다 ({_secs[-1]:.2f}초) — 끝이 늘어지면 "
                       f"완주 직전에 놓친다. 착지는 짧을수록 세다")

    # ── S47. 예상 총 길이 ── 🔴 계약이 «실물»을 보게 되는 자리다.
    # 넉 달 동안 계약은 Σcuts[].sec 만 봤고 커버·착지·CTA 는 그 밖의 필드라
    # 계약 19.0초가 실물 29.0초였다. 실물은 ship-check.sh ③-2 가 ffprobe 로 다시 잰다.
    if cta and float(cta.get("sec") or 0) != CTA_SEC:
        err.append(f"S47 cta.sec={cta.get('sec')} — {CTA_SEC}초 고정이다 (ADR-0032 ④). "
                   f"ADR-0009 네 덩어리는 그대로 두고 초만 줄인 것이다")
    tail = (LAND_STILL if landing == "open" else 0.0) + float(cta.get("sec") or 0)
    if tail > TAIL_STILL_MAX + 0.001:
        err.append(f"S47 꼬리 정지가 {tail}초 — 상한 {TAIL_STILL_MAX}초다 (ADR-0032 ②)")
    total = round(COVER_STILL + sum(float(c.get("sec") or 0) for c in cuts) + tail, 2)
    cap_total = TOTAL_MAX.get(fmt)
    if cap_total and total > cap_total + 0.001:
        err.append(f"S47 예상 총 길이 {total}초 > {fmt} 상한 {cap_total}초 "
                   f"(컷 {round(total - tail, 2)} + 꼬리 {tail}). 자막을 줄이거나 컷을 빼라")

    # ── S32. 한 화면이 머무는 시간 상한 ── 🔴 ADR-0018 ③ (사용자 확정 2026-08-18):
    #   *"장면을 2초로 다 컷팅하고 싶다 — 릴스는 빠를수록 집중한다."*
    #
    # 🔴 **상한을 «컷»에 걸면 안 된다 — «한 자막이 화면에 머무는 시간»에 걸어야 한다.**
    #   F1·F2 는 컷당 자막 1줄이라 둘이 같다. 그런데 F3 는 컷당 3줄(항목·이유·인용)이라
    #   컷에 3초를 걸면 줄마다 1초가 되고, 자연 낭독이 1.3~2.7초인 걸 실측했으니
    #   전부 넘친다 — **고칠 수 없는 계약**이 된다. 사용자가 원한 건 「화면이 빨리 넘어가는 것」이고
    #   F3 는 클립이 5초 흘러도 자막이 1.67초마다 바뀌므로 이미 그 조건을 만족한다.
    #
    # 그래서 판정식은 `sec / 자막 줄 수 ≤ 3.0` 이다.
    # 2초 고정은 ADR-0018 이 실측으로 기각했다(자막 폭 상한이 19 → 7 로 내려간다) — 재론 금지.
    #
    # 🔴 번호가 S29 → S31 → S32 로 두 번 밀렸다. ADR-0018 본문은 이걸 S31 로 적고 있는데
    #    S29 는 착지 카드 길이, S31 은 착지 종류가 먼저 차지했다(두 세션이 같은 날 신설).
    #    **계약 번호의 권위는 이 파일이다** — 문서와 어긋나면 여기가 맞다.
    # 🔴 **음성판은 빠진다.** 한 줄이 머무는 시간이 «그 줄을 말하는 시간»으로 고정되므로
    #    3초 상한을 걸면 말이 끝나기 전에 자막이 넘어간다 — 사용자가 금지한 바로 그 어긋남이다.
    for c in cuts:
        ls = cap_lines(c)
        sec = float(c.get("sec") or 0)
        if not sec or not ls or c.get("voSec"):
            continue
        share = sec / len(ls)
        if share > CUT_SHARE_MAX + 0.05:
            err.append(f"S32 컷{c.get('n')} 은 자막 {len(ls)}줄에 {sec}초 = 한 줄이 "
                       f"{share:.1f}초 머문다 — 상한 {CUT_SHARE_MAX}초다. "
                       f"컷을 {round(CUT_SHARE_MAX * len(ls), 1)}초 이하로 줄이거나 자막을 한 줄 더 쪼개라 "
                       f"(ADR-0018 ③ · 한 화면이 오래 머물면 넘긴다)")

    # ── S30. 표정 ── 🔴 **필수에서 «선택»으로 내렸다** (2026-08-18, 같은 날 두 번째 판단).
    #
    # 사용자 지시(「모든 릴스는 연기할 때 표정도 상황을 연기해야」)를 받아 `cuts[].face` 를
    # **필수**로 만들었는데, 다른 세션이 같은 문제를 **더 나은 방식**으로 이미 풀고 있었다:
    # `brand/acting-map.json` + `scripts/acting-direction.py` 가 표정·톤·속도를
    # **대본에 이미 있는 필드(seg·emotion·reveal·mirror·rank)에서 기계적으로 파생**한다.
    #
    # 그쪽이 옳은 이유가 그 파일에 적혀 있다: *"사람이 컷마다 톤을 새로 적지 않는다 —
    # 적게 만들면 안 적는다."* 필드를 늘리면 결국 빈칸이 되거나 형식적으로 채워진다.
    #
    # 🔴 두 기제를 동시에 실으면 스키마가 썩는다. 파생이 기본이고 이 필드는 **덮어쓰기**다 —
    #    파생으로 안 나오는 특정 표정이 필요할 때만 쓴다. 있으면 검사하고, 없으면 통과한다.
    #
    # 🔴 **배우별 딕셔너리도 받는다** (2026-08-19 사용자 지시 「엄마 아빠 표정도 상황을
    #    반영하게 — 표정연기 일순위」). 문자열은 «감정의 주인» 한 명 몫이라 부모 얼굴을
    #    컷에서 집을 자리가 없었다. `{"밀리": "…", "엄마": "…"}` 로 배우를 집는다.
    #    파생은 그대로 기본이다 — 이건 여전히 덮어쓰기 자리다.
    CAST = ("밀리", "엄마", "아빠")
    for c in cuts:
        motion = str(c.get("motion") or "").strip()
        for key in ("face", "faceStart"):
            v = c.get(key)
            if isinstance(v, dict):
                for who, t in v.items():
                    if who not in CAST:
                        err.append(f"S30 컷{c.get('n')}.{key} 의 «{who}» 는 배우가 아니다 — "
                                   f"{' · '.join(CAST)} 중에서 고른다 "
                                   f"(brand/assets/character/README.md 가 정본)")
                    if str(t or "").strip() == motion and motion:
                        err.append(f"S30 컷{c.get('n')}.{key}[{who}] 가 motion 과 같다 — "
                                   f"「몸이 무엇을 하나」와 「표정이 무엇을 하나」는 다른 줄이다")
            elif str(v or "").strip() and str(v).strip() == motion:
                err.append(f"S30 컷{c.get('n')}.{key} 가 motion 과 같다 — 「몸이 무엇을 하나」와 "
                           f"「표정이 무엇을 하나」는 다른 줄이다. 같게 쓸 거면 {key} 를 빼라")

    # ── S51. SCENE 에 표정을 쓰지 않는다 ── 2026-08-19 신설 (A/B 실측으로 발견).
    #
    # 🔴 무엇을 봤나: 같은 컷을 프롬프트만 갈아 두 장 구웠다(미워 cut4). SCENE 에
    #    「엄마는 말이 없다 — **입은 다물려 있다**」가 적혀 있었는데, 파생 표정이
    #    「입꼬리가 풀린다」였다. 결과는 **입을 벌린 얼굴** — FACE 블록이 SCENE 을 이겼다.
    #
    # 두 곳이 같은 것을 지시하면 이기는 쪽이 매번 같다는 보장이 없다. 어떤 컷은 SCENE 대로,
    # 어떤 컷은 FACE 대로 나오고, 그때 «왜 이 컷만 다르지»의 원인을 아무도 못 찾는다.
    # 재고 33컷 중 **11컷**이 이미 이 상태였다.
    #
    # 계약: **SCENE 은 «무엇이 일어나나»(위치·동작·조명·소품)만 쓴다. 표정은 FACE 소관이다**
    #   (`brand/acting-map.json` 파생 + `cuts[].face`·`faceStart` 덮어쓰기 · ADR-0035).
    #   시선은 SCENE 에 남는다 — 그건 표정이 아니라 «어디를 보나»이고 FRAME 의 GAZE 가 쓴다.
    #
    # 🔴 이미 구운 컷은 **경고**다 (ADR-0035 ⑦ · 신규 편부터). 고치려면 다시 구워야 하는데
    #    사용자가 재고를 다시 굽지 않기로 정했다. 아직 안 구운 컷만 하드 실패 — 그때가 고칠 때다.
    FACE_WORDS = ("눈썹", "입꼬리", "미소", "표정", "찡그", "울먹", "눈물",
                  "웃지", "웃는", "웃고", "웃음", "다물", "입이 벌어", "입을 벌",
                  "눈을 감", "눈이 커")
    for c in cuts:
        sc = str(c.get("scene", ""))
        got = [w for w in FACE_WORDS if w in sc]
        if not got:
            continue
        baked = os.path.exists(os.path.join(folder, "scenes", f"cut{c.get('n')}.png"))
        msg = (f"S51 컷{c.get('n')}.scene 에 표정이 적혀 있다 — «{'·'.join(got)}». "
               f"SCENE 은 «무엇이 일어나나»만 쓰고 표정은 FACE 가 쓴다(ADR-0035). "
               f"두 곳이 같은 것을 지시하면 이기는 쪽이 컷마다 달라진다 — 실측에서 "
               f"FACE 가 SCENE 을 이겼다. 필요하면 `cuts[].face` 로 덮어써라")
        if baked:
            print(f"   🔺 {msg} (이미 구운 컷이라 막지 않습니다)")
        else:
            err.append(msg)

    # ── S27. 클립 시작 오프셋 ── 2026-08-17 신설.
    # Kling 은 5초에 움직임을 균등 배분한다. 컷이 3초면 앞 60% 만 쓰여서 훅의 첫 0.5초가
    # 사실상 정지다(1호 실측 미달). `clipFrom` 으로 **뒷구간**을 쓰면 같은 클립에서
    # 「이미 움직이는 중」을 얻는다 — 재생성이 0원이다.
    # 🔴 clipFrom + sec 이 클립 길이를 넘으면 ffmpeg 가 **조용히** 짧게 낸다(2026-08-08 함정).
    #    클립은 항상 CLIP_SEC 초라 그 검사를 소스에서 미리 할 수 있다.
    # 🔴 **음성판은 빠진다** (2026-08-18 사용자 지시 「음성 읽을 때 그 장면이 나와야 한다」).
    #    거기서는 음성이 컷 길이를 정해서 컷이 클립보다 **길다.** 합성이 1.25배까지 느리게 +
    #    마지막 프레임 정지로 채우므로 「조용히 짧아진다」가 일어나지 않는다.
    #    대신 `fit-to-voice.py` 가 늘림비·정지 초를 찍는다 — 그게 여기 대신 보는 눈이다.
    for c in cuts:
        cf = c.get("clipFrom")
        if cf is None or c.get("voSec"):
            continue
        if not isinstance(cf, (int, float)) or cf < 0:
            err.append(f"S27 컷{c.get('n')}.clipFrom={cf!r} — 0 이상의 초여야 한다")
        elif cf + float(c.get("sec", 0) or 0) > CLIP_SEC + 0.05:
            err.append(f"S27 컷{c.get('n')}: clipFrom {cf} + sec {c.get('sec')} = "
                       f"{cf + float(c.get('sec', 0) or 0)}초 > 클립 {CLIP_SEC}초 — "
                       f"합성에서 **조용히** 짧아진다. clipFrom 을 줄여라")

    # ── S23. 첫 댓글 질문 ── 2026-08-17 신설. 릴스에는 캡션이 아예 없었다(카드뉴스엔 있다).
    # 인스타 릴스는 기본 무음으로 재생되고 우리 릴스는 아예 무음이라, 캡션이 「무슨 말인지」를
    # 전하는 유일한 문자 통로다. 캡션 본문은 storyboard 에서 자동으로 조립되고(make-caption.py)
    # **손으로 쓸 건 질문 한 줄뿐**이라 그것만 받는다.
    # 질문을 캡션이 아니라 첫 댓글로 내리는 이유: 캡션에 넣으면 CTA 가 셋이 된다(절대룰 3).
    ask = str(meta.get("ask") or "").strip()
    if not ask:
        err.append("S23 meta.ask 누락 — **첫 댓글로 낼 질문** 한 줄. 댓글은 공유 다음 신호이고, "
                   "질문이 없으면 첫 댓글 자리가 빈다 (scripts/make-caption.py)")
    else:
        if len(ask) > ASK_MAX:
            err.append(f"S23 meta.ask 가 {len(ask)}자 — {ASK_MAX}자 이하다. 길면 아무도 안 읽는다: {ask!r}")
        if not ask.rstrip().endswith("?"):
            err.append(f"S23 meta.ask 가 물음표로 끝나지 않는다 — 댓글을 부르는 건 질문이다: {ask!r}")

    # ── S11·S12. 형식 탐색 (§6) ── fmt 는 S9 앞에서 이미 읽었다
    if fmt not in FORMATS:
        err.append(f"S11 meta.format={fmt!r} — {'·'.join(FORMATS)} 중 하나여야 한다 "
                   f"(F1 거울 재현 · F2 아이의 논리 · F3 정보성 리스트 — §6)")
    else:
        # ── S12. 로테이션 ── 🔴 2026-08-17 «F3 주력 + F1·F2 교대» 로 바뀌었다 (사용자 확정).
        #
        # 왜: 목적이 「부모가 정보성 있게 배우는 것」인데 편당 정보량이 F1·F2 는 1개
        # (`insight` 하나), F3 는 5개다. 셋을 균등하게 돌리면 정보 축이 1/3 밖에 안 된다.
        #
        # 순서:  F3 → F1 → F3 → F2 → F3 → F1 → …
        #   · F3 는 **한 편 걸러** 나온다 (주력)
        #   · 사이에 들어가는 드라마는 F1·F2 를 **번갈아** 쓴다 (대조군을 계속 만든다)
        #
        # 대가: F1·F2 표본이 절반 속도로 쌓인다 — 판정이 늦어진다. 사용자가 알고 택했다.
        hist = format_history(folder)
        prev = hist[-1] if hist else None
        prev_drama = next((f for f in reversed(hist) if f in ("F1", "F2")), None)
        if prev is None:
            pass                       # 첫 편 — 무엇이든 된다
        elif prev != "F3":
            if fmt != "F3":
                err.append(f"S12 직전 편이 {prev} 였다 — 이번은 **F3** 다. F3 는 한 편 걸러 "
                           f"나오는 주력 형식이다 (§6 · 2026-08-17). 정보성이 목적이라면 "
                           f"드라마 두 편을 연속으로 내면 안 된다")
        elif fmt == "F3":
            err.append("S12 F3 가 연속이다 — 사이에 F1(거울 재현) 또는 F2(아이의 논리)를 "
                       "한 편 넣는다. 드라마가 끊기면 대조군이 안 생겨 «어떤 형식이 이기나»를 "
                       "영영 판정할 수 없다 (§6)")
        elif prev_drama and fmt == prev_drama:
            err.append(f"S12 직전 드라마 편도 {fmt} 였다 — F1·F2 는 번갈아 쓴다. "
                       f"이번엔 {'F2' if fmt == 'F1' else 'F1'} 이다 (§6)")

    # ── S13·S14. 자막 1종 (§5) ──
    # 여기가 화면에 나가는 유일한 글이다. 2026-08-16 이전에는 vo[].text 를 아무도 안 봤다.
    for c in cuts:
        for i, line in enumerate(cap_lines(c)):
            t = cap_text(line)
            if not t:
                err.append(f"S13 컷{c.get('n')}.vo[{i}]: 자막이 비었다")
                continue
            w = cap_width(t)
            # 목소리를 얹는 편은 «말하는 시간»이 기준이라 상한이 내려간다 (CAP_WIDTH_VOICED 주석)
            # 🔴 **상한은 «그 줄의 자리»에서 파생한다** (2026-08-18 · 병행 세션 제안).
            # 고정 13 은 «자리 2.5초»에서 역산한 값이라, 자리가 그보다 길면 멀쩡한 문장을 막는다
            # (2호 훅 「반항 아니에요, 이유가 네가지 있어요」 폭 16.9 · 자리 3.5초 — 들어가는데 반려됐다).
            # 자리는 `voSec`(음성이 정한 값)이 있으면 그것, 없으면 `sec / 줄 수` 다.
            # 화면 한 줄 한계(19)가 언제나 위를 막는다.
            # 🔴 **음성이 자리를 정하는 편은 좁은 상한이 필요 없다** (2026-08-18 정정).
            # `CAP_WIDTH_VOICED = 13` 은 «자리가 고정일 때» 나온 값이다 — 자막 자리가 컷 길이를
            # 균등 분할한 값이라 말이 그 안에 들어가야 했다. 그런데 `fit-to-voice.py` 가 들어오면서
            # **자리가 음성 길이를 따라간다.** 길면 자리가 길어질 뿐 어긋나지 않는다.
            # 그래서 13 은 근거를 잃었고, 실제로 사용자가 쓰고 싶어한 훅(폭 15.6)을 막고 있었다.
            # 남는 위험은 **길이**뿐이고 그건 `S6`(훅 3초 경고)가 본다 — 폭으로 두 번 막지 않는다.
            # 🔴 `voSec` 으로 역산하면 **순환**이다 — voSec 은 «이미 만들어진 음성»에서 나온 값이라
            #    그걸로 자막을 제한하면 「빨리 읽힌 줄은 짧게 쓰라」가 된다(2026-08-18 자체 발견).
            #    자리가 음성을 따라가는 편에는 **길이 제한이 아예 필요 없다** — 화면 폭만 본다.
            if meta.get("voiced") and not any(c2.get("voSec") for c2 in cuts):
                # 아직 음성이 없는 편: 자리는 대본이 정한 `sec / 줄 수` 다 — 이건 순환이 아니다
                slot = float(c.get("sec") or 0) / max(1, len(cap_lines(c)))
                soft = min(CAP_WIDTH_MAX, round((slot - 0.49) / 0.152, 1)) if slot > 0.6 \
                    else CAP_WIDTH_VOICED
                # 🔴 이건 **경고지 반려가 아니다** (2026-08-18 · 병행 세션이 실물로 잡아준 조임).
                # 음성이 붙으면 `fit-to-voice` 가 자리를 늘려 해소한다 — 지금 막으면
                # `S32`(자리 ≤3초)와 함께 폭을 16.5 로 조여 **사용자가 고른 문장을 반려**한다.
                # 반려는 화면 한 줄 한계(19)만 한다.
                if soft < w <= CAP_WIDTH_MAX:
                    print(f"   🔺 S13 컷{c.get('n')}.vo[{i}] 폭 {w:.1f} — 지금 자리({slot:.1f}초)엔 "
                          f"{soft} 까지다. 음성을 구우면 자리가 늘어 해소되지만, 그만큼 편이 길어집니다")
                wmax = CAP_WIDTH_MAX
            else:
                wmax = CAP_WIDTH_MAX
            if w > wmax:
                why = ("목소리를 얹는 편이라 «읽는 시간」이 아니라 «말하는 시간»이 기준이다 "
                       f"(발화 ≈ 폭×0.152+0.49초 → 폭 {wmax:.0f} 이 자리 2.5초다)"
                       if meta.get("voiced") else
                       "넘치면 박스가 두 줄이 되거나 화면 밖으로 나간다")
                err.append(f"S13 컷{c.get('n')}.vo[{i}]: 자막 폭 {w:.1f} — {wmax} 이하여야 한다 "
                           f"(한글 1.0 · 공백 {CAP_W_SPACE} · 라틴 {CAP_W_LATIN} 단위. "
                           f"{why}): {t!r} ({len(t)}자)")
            for mk in CAP_MARKUP:
                if mk in t:
                    err.append(f"S13 컷{c.get('n')}.vo[{i}]: 자막에 {mk!r} — 자막은 순수 텍스트 한 줄이다 "
                               f"(강조·줄바꿈이 붙으면 자막이 2종이 된다)")
            for hit in hapnida(t):
                err.append(f"S14 컷{c.get('n')}.vo[{i}]: 합니다체 '{hit}' — 해요체 하나 (절대룰 1)")

    # ── S28. 자막에 상대가 보이나 (2026-08-18 신설 · 사용자 수정 ①) ──
    # 🔴 **회귀를 잡는 규칙이다.** 릴스 1편(엄마는없을때)은 자막 9줄 중 5줄에 「엄마」가 있었는데
    #    F1 1호는 **0줄**이었다 — 사용자가 손으로 여섯 줄 중 다섯에 「엄마」를 넣어 고쳤다.
    #    아이 독백은 실제로 주어를 생략한다. 그런데 그 생략은 **장면을 보는 사람**에게만
    #    복원되고, 자막은 «중간에 들어와 소리 없이 글자만 읽는 사람»이 읽는다 (삽질 방지 규칙 ⑦).
    # 바닥선은 **한 줄**이다 — 과반이 좋지만 그건 사람이 본다 (reel-writer 자가확인).
    # 🔴 상대는 **화자에 따라 뒤집힌다** (2026-08-19 · ADR-0033).
    #    child 편: 화자가 아이 → 상대는 casting(엄마·아빠)
    #    parent 편: 화자가 그 부모 → 상대는 **아이**. 안 뒤집으면 부모가 자기를 3인칭으로 부른다.
    if speaker == "parent":
        peers, peer_label = PEERS_CHILD, "아이"
        hint = "(「대답을 안 했어」 → 「우리 애는 대답을 안 했어」)"
    else:
        _c = str(meta.get("casting") or "").strip()
        peers = (_c,) if _c in PEERS else ()
        peer_label = _c
        hint = "(「나 아까 엄청 혼났어」 → 「나 아까 엄마한테 엄청 혼났어」)"
    if fmt in ("F1", "F2") and peers:
        caps_all = [cap_text(l) for c in cuts for l in cap_lines(c)]
        if not any(p in t for t in caps_all for p in peers):
            err.append(f"S28 자막 {len(caps_all)}줄 어디에도 «{peer_label}» 가 없다 — 상대가 "
                       f"안 보이면 «누구와의 일»이 자막만 읽는 사람에게 전달되지 않는다. "
                       f"최소 한 줄, 되도록 절반에 명시한다 "
                       f"(쓸 수 있는 말: {'·'.join(peers)}) {hint}")

    # ── S34. 제목의 약속을 본문이 갚나 (2026-08-18 신설 · 사용자 지적) ──────────────
    # 🔴 왜 생겼나: 「밤에 무섭다는 아이의 **진짜 이유**」로 걸어놓고 본문 자막이 그 이유를
    #    한 줄도 대지 않은 대본이 **계약을 통과했다.** 사용자 판정이 *"질문에 답을 해야 하는데
    #    전혀 안 그러잖아. 워크플로우에 그런 게이트가 없어?"* 였다 — 없었다.
    #    F3 에는 열린 고리 규칙(KIND_HOOK)이 있는데 **F1·F2 에는 아무것도 없었다.**
#    🔴 번호가 S34 인 이유: `S30` 은 ADR-0018 이 «face 필수 → 덮어쓰기 자리로 완화» 로
#    이미 말을 붙여둔 번호다. 구현이 없다고 재사용하면 그 ADR 을 읽는 사람이 헷갈린다.
    #
    # 🔴 이 규칙이 **할 수 없는 것**을 분명히 한다 (check-layer2.py 와 같은 철학):
    #    답이 «진짜 답인지»는 기계가 못 본다. `meta.payoff` 에 적힌 컷을 그대로 믿는다.
    #    할 수 있는 것: **답을 지정하지 않은 것**과 **훅·약속 컷을 답이라고 우기는 것**은 잡는다.
    #    즉 판단을 강제하진 못해도 «갚을 자리를 안 정한 채 넘어가는 것»은 막는다.
    if fmt in ("F1", "F2"):
        hit = [w for w in PROMISE_WORDS if w in title]
        if hit:
            pay = meta.get("payoff")
            body_ns = [c.get("n") for c in cuts if c.get("seg") == "B"]
            if pay is None:
                err.append(f"S34 제목이 «{hit[0]}»(으)로 약속을 걸었는데 meta.payoff 가 없다 — "
                           f"그 약속을 **갚는 컷 번호**를 적어라(본문 컷 {body_ns} 중 하나). "
                           f"기계는 «지정했는지»만 본다. 그 줄이 진짜 답인지는 사람이 읽는다")
            elif not str(meta.get("insight") or "").strip():
                err.append(f"S34 제목이 «{hit[0]}»(으)로 설명을 약속했는데 meta.insight 가 비었다 — "
                           f"F1·F2 는 아이 독백이라 **아이 입으로 설명하면 어른 문장이 된다**. "
                           f"답은 착지 카드(부모 목소리)가 말한다 (2026-08-18 실측: "
                           f"「생각하니까 진짜로 보여」가 6세 대사로 나왔다)")
            elif pay not in body_ns:
                err.append(f"S34 meta.payoff={pay} 가 본문(B) 컷이 아니다 — 훅(H)·약속(P) 은 "
                           f"약속을 «거는» 자리지 «갚는» 자리가 아니다. 본문 컷 {body_ns} 중에서 고른다")

    # ── S35·S36. F1·F2 대사 문법 ── 🔴 2026-08-18 신설 (사용자 판정 · 위 상수 주석에 대조표)
    if fmt in ("F1", "F2"):
        lines = [cap_text(l) for c in cuts for l in cap_lines(c)]
        if not any(w in t for t in lines for w in EMOTION_WORDS):
            err.append(f"S35 자막 {len(lines)}줄에 **감정어가 하나도 없다** — 아이가 무엇을 느꼈는지 "
                       f"말하지 않으면 부모가 자기 아이를 못 본다. 미워 1호는 「엄마가 나를 계속 "
                       f"미워하면 어쩌지?」가 그 자리였다")
        if not any(is_action(t) for t in lines):
            err.append(f"S35 자막에 **아이가 «한 일»이 없다** — 관찰만 있고 행동이 없으면 이야기가 "
                       f"아니라 설명이다. 미워 1호는 「그래서 일부러 쿵쿵 걸었어」가 그 자리였다 "
                       f"(…했어·…봤어·…불렀어 같은 과거형 한 줄)")
        for t in lines:
            if CLIPPED_RE.search(t):
                err.append(f"S35 어미가 잘렸다: {t!r} — 「«아무것도 없어» 해」가 아니라 "
                           f"「엄마는 아무것도 없다고 했어」다. 글자수를 맞추려고 말을 자르면 "
                           f"자막만 읽는 사람에게 상황이 안 전달된다")
        last = [cap_text(l) for l in cap_lines(cuts[-1])] if cuts else []
        if last and not any(RESOLVE_RE.search(t) or any(w in t for w in EMOTION_WORDS) for t in last):
            err.append(f"S36 마지막 자막 {last!r} 에 **결론이 없다** — 마지막 컷은 사건이 아니라 "
                       f"아이의 «상태가 바뀌었다»여야 한다(미워 1호: 「나를 미워하는 표정이 "
                       f"아니야」). 사건으로 끝나면 보고 나서 남는 게 없다")

    # ── S37. 첫 댓글 설계 ── 🔴 2026-08-18 신설 (사용자 주문 · 위 상수 주석에 근거)
    #    열린 착지 편만 본다 — 두 칸이 이미 대립을 세워놨고 첫 댓글이 그걸 이어받는다.
    if str(meta.get("landing") or "") == "open":
        q = str(meta.get("ask") or "").strip()
        if q:
            for w in SOFT_ASK:
                if w in q:
                    err.append(f"S37 meta.ask 가 무른 질문이다: «{w}» — 답이 무한하고 대립이 없어서 "
                               f"밝힐 «편»이 없다. **둘 다 그럴듯한데 대가가 다르다**를 드러내는 "
                               f"질문으로 바꿔라 (「혼내놓고 사과하면 만만해 보일까요?」)")
                    break
            if len(q) > ASK_MAX:
                err.append(f"S37 meta.ask 가 {len(q)}자 — 첫 줄이 접히지 않게 {ASK_MAX}자 이하다")
        side, why = meta.get("side"), str(meta.get("sideWhy") or "").strip()
        if side not in (0, 1):
            err.append(f"S37 meta.side 가 {side!r} — 우리가 어느 쪽인지(0 또는 1) 밝혀야 한다. "
                       f"**우리가 먼저 밝히지 않으면 남도 안 밝힌다**(ADR-0022 「우리 답은 첫 댓글에」). "
                       f"고르기 싫으면 그 갈림이 약한 것이다")
        elif not why:
            err.append("S37 meta.sideWhy 누락 — 우리 쪽을 고른 이유 한 줄. 이유 없이 편만 밝히면 "
                       "«정답 공표»로 읽혀서 반대쪽이 입을 닫는다")
        elif len(why) > SIDEWHY_MAX:
            err.append(f"S37 meta.sideWhy 가 {len(why)}자 — {SIDEWHY_MAX}자 이하다. 길면 설교가 된다")

    # ── S15·S16. CTA 엔드카드 (ADR-0009) ──
    for k in ("title", "promise", "follow", "soft", "variant"):
        if not cta.get(k):
            err.append(f"S15 cta.{k} 누락 — ADR-0009 네 덩어리 + 변형 표기")
    # 🔴 **파일이 있는지는 안 본다 — 이름이 적혔는지만 본다.** (2026-08-16 릴스 1호에서 발견)
    #    이 계약은 승인 게이트 ① 에서 돌고, 그때는 그림이 **아직 없다**(Phase 4에서 만든다).
    #    파일 존재를 여기서 요구하면 게이트 ①을 원리적으로 통과할 수 없고, 그러면
    #    "그림 만들기 전에 대본을 승인한다"는 게이트의 취지 자체가 무너진다.
    #    실제 파일은 렌더가 필요할 때 `render-reel-frames.sh` 가 본다.
    if not cta.get("img"):
        err.append("S15 cta.img 누락 — CTA에 장면 그림이 없으면 카드뉴스보다 확실히 약하다")
    if cta.get("promise", "").count(PROMISE_PHRASE) != 1:
        err.append(f"S16 promise에 '{PROMISE_PHRASE}'이 정확히 한 번 있어야 한다 (ADR-0009 §3)")
    if cta.get("follow") and cta["follow"] != FOLLOW:
        err.append(f"S16 버튼 문구 고정 위반: {cta['follow']!r} ≠ {FOLLOW!r}")
    if cta.get("soft") and cta["soft"] != SOFT:
        err.append("S16 soft(런칭 예고) 토씨 변경 — ADR-0009 §4는 전 편 동일을 요구한다")
    for k in ("title", "promise", "follow", "soft"):
        for hit in hapnida(cta.get(k)):
            err.append(f"S14 cta.{k}: 합니다체 '{hit}' — 해요체 하나 (절대룰 1)")

    # 🔴 요약도 **예상 총 길이**로 낸다 (S47 과 같은 식). 전에는 커버·착지를 빼고 세서
    #    요약이 실물보다 짧았고, 그 차이를 아무도 못 봤다.
    secs = round(COVER_STILL + sum(c.get("sec", 0) for c in cuts)
                 + (LAND_STILL if landing == "open" else 0.0) + cta.get("sec", 0), 2)
    caps = sum(len(cap_lines(c)) for c in cuts)
    return err, {"secs": secs, "cap": TOTAL_MAX.get(fmt, "—"), "cuts": len(cuts), "caps": caps,
                 "format": fmt, "speaker": speaker, "variant": cta.get("variant")}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("folder")
    ap.add_argument("--quiet", action="store_true")
    a = ap.parse_args()
    if not os.path.isdir(a.folder):
        # 🔴 **조용히 죽지 않는다.** 옛 코드는 메시지 없이 2 로 나갔다 — storyboard.json 경로를
        #    주면 «검사가 통과한 것처럼» 보이고(출력이 없으니), 종료코드를 안 보면 못 알아챈다.
        hint = " (파일 말고 그 파일이 든 **폴더**를 주세요)" if a.folder.endswith(".json") else ""
        print(f"❌ 폴더가 아닙니다: {a.folder}{hint}")
        sys.exit(2)

    err, info = check(a.folder)
    if err:
        print("❌ 계약 검사 실패:")
        for e in err:
            print("   -", e)
        return 1
    if not a.quiet:
        # 🔴 2026-08-18: 길이는 이제 **게이트다** (S47 · ADR-0032). 옛 주석은 「참고값이다(K15)」
        #    였는데, K15 가 죽인 것은 «도달 레버»고 여기 선 것은 «시청 상한»이다. 하한은 여전히 없다.
        #    🔴 이 숫자는 «예상»이다 — 실물은 ship-check.sh ③-2 가 ffprobe 로 다시 잰다.
        print(f"✓ 계약 통과 · {info['secs']} / {info['cap']}초 · 장면 {info['cuts']}컷 · "
              f"자막 {info['caps']}장(1종) · 형식 {info['format']} · 화자 {info['speaker']} · "
              f"CTA {info['variant']}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
