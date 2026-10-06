#!/usr/bin/env python3
"""caption.txt · comment.txt 규격 검사 — docs/CAPTION-COMMENT.md 의 기계 구현.

    python3 scripts/check-comment.py output/drafts/2026-08-16-미워
    python3 scripts/check-comment.py output/_archive/*/          # 여러 폴더
    python3 scripts/check-comment.py <폴더> --warn-only          # 실패해도 0 으로 끝낸다

🔴 이 검사기가 생긴 이유(2026-08-20): 규격을 문서에만 두면 다음 편이 옛 문법으로 돌아간다.
   실제로 계약 S37(투표용지)이 만든 첫 댓글을 사용자가 **5편 전부 다시 썼다**.
   기계가 통과시킨 카피를 사람이 전수 재작성하면 그건 카피 문제가 아니라 규격 문제다
   ([ADR-0154](../docs/decisions/_archive/0154-first-comment-is-confession-not-ballot.md)).

🔴 **못 재는 건 안 잰다.** B1(장면)·B4(교육관)는 문장의 «뜻»이라 어휘로 못 가른다.
   여기서 재는 건 형태뿐이고, 뜻은 사람이 본다. 형태를 통과했다고 좋은 고백이 아니다.
"""
from __future__ import annotations
import json
import argparse, glob, os, re, sys
from datetime import date

# 🔴 **이 검사기는 두 축을 동시에 받는다** (2026-09-02 병합). 양쪽이 각자 «한 곳»을
#    만들었는데 가른 축이 다르다 — 헷갈리면 다음 사람이 한쪽에 다른 쪽 값을 넣는다:
#      · `_caption_shape.py`  = **구조** — 캡션이라는 글의 «어디가 무엇인가»
#                               (훅부·착지 질문 줄·열린형 표지·인용·구분선). 언어 무관.
#      · `_locale_<lang>.py`  = **말**   — 그 자리에 «어느 언어의 어느 문구»가 오는가
#                               (서명·팔로우 한 줄·이모지 범위·독자 호명).
#    새 값을 놓을 때는 「언어가 바뀌면 값도 바뀌나?」로 고른다. 바뀌면 표, 안 바뀌면 구조.
#
# 🔴 캡션 «구조»를 재는 자는 `_caption_shape.py` 한 곳에 있다 (2026-08-31 전체 리뷰).
#    전에는 열린형 표지 목록이 여기·`mine-questions.py`·`CAPTION-COMMENT.md` 세 곳에
#    있었고 내용이 두 가지였다 — 채굴기는 하드 드롭, 게이트는 warn 이라 갈리면
#    「후보로는 안 나오는데 게이트는 통과」가 된다. 값을 고치려면 거기서 고친다.
# 🔴 언어별 «표»의 이름이 `_locale.py` 가 아닌 이유: `_locale` 은 CPython 빌트인
#    C 확장 모듈이라 `sys.path.insert` 뒤에도 절대 안 실린다(근거: `_locale_loader.py`
#    머리 주석). 언어의 단일 진실은 `storyboard.meta.lang` 이고, `--lang` 은 덮어쓰기용이다
#    (check-storyboard.py 와 같은 자리 — T8 은 그 관용구를 캡션 검사기로 옮긴다).
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _locale_loader as _locale  # noqa: E402
from _caption_shape import (                                            # noqa: E402
    OPEN_MARK, QUOTED, SEPARATOR, hook_of, is_open, last_question,
)
_LC_KO = _locale.load("ko")   # 폴더에 storyboard.json 이 없을 때(카드뉴스)의 기본값 — 회귀 0

# ── 해요체 (절대룰 1) ─────────────────────────────────────────────────────────
# 「합니다체」는 종결에서만 잡는다 — 「생각합니다만」 같은 연결형까지 잡으면 오탐이 난다.
# 🔴 **줄 끝만 보면 놓친다** (2026-08-27 실측). 옛 판은 `$`(줄 끝)를 요구해서
#    「…이어졌다고 합니다. (Murphy 외, PLOS ONE, 2018)」처럼 **뒤에 출처가 붙은** 합니다체를
#    통째로 놓쳤다 — A7 이 출처를 문장 뒤에 붙이게 만들었으니 이제 그 형태가 기본이다.
#    게이트가 «실패»가 아니라 **헛돈** 자리다(CLAUDE.md §9).
#    종결 부호를 요구해서 연결형(「합니다만」·「합니다라고」)은 계속 안 잡는다.
HAPNIDA = re.compile(r"(습니다|합니다|입니다|됩니다|립니다|십니다|랍니다|십시오)\s*[.!?]")

# ── 어투 — **한국어 밖** (T9 · `docs/EN-VOICE.md`) ────────────────────────────
# 🔴 왜 생겼나: 절대룰 1(해요체 하나)은 **한국어에만 걸린다.** 영문 편에는 캡션·첫 댓글의
#    어투를 보는 게이트가 **한 줄도 없었다** — `_locale_en.style_violations` 는
#    `check-storyboard.py`(자막 `cuts[].vo` · `cta`)에서만 돌고, `caption.txt`·
#    `comment.txt` 는 아무도 안 봤다. 규격을 문서에만 두면 다음 편이 옛 어투로 돌아간다는
#    게 이 검사기가 애초에 생긴 이유고(머리 주석), 영문 캡션이 정확히 그 상태였다.
#
# 🔴 **한국어 몫은 위 HAPNIDA 가 계속 든다 — 표로 갈아끼우지 않는다.** 둘은 판정이 다르다:
#    HAPNIDA 는 종결 부호를 요구해 연결형(「합니다만」)을 일부러 놓치고,
#    `_locale_ko.style_violations` 는 «받침 ㅂ + 니다» 조각을 전부 잡는다. 바꾸면 한국어
#    판정이 넓어지고 문구도 달라진다 = 회귀다. 그래서 표 쪽 검사는 **HAPNIDA 가 볼 수 없는
#    언어**에만 건다. 같은 위반을 두 줄로 찍지도 않는다.
#    (`check-storyboard.py` 는 반대 관용구다 — 거기엔 HAPNIDA 가 없어서 두 언어 다 표가 든다.)
_STYLE_BY_HAPNIDA = ("ko",)


def _style_errs(body: str, LC) -> list[str]:
    """표(`_locale_<lang>.py`)가 정의한 어투 위반 — 영문의 권위는 `docs/EN-VOICE.md` 다.

    🔴 **값은 여기에 없다.** 금지 오프너·훈계형·축약 안 한 형태의 목록은 표에만 산다
       (`_locale_en._forbidden_openers` · `_forbidden_phrases` · `_uncontracted`).
       검사기가 사본을 두면 둘이 갈리고, 갈려도 안 터진다(CLAUDE.md §9 ③).
    """
    if getattr(LC, "NAME", "ko") in _STYLE_BY_HAPNIDA:
        return []
    return [LC.STYLE_RULE_NOTE.format(hit=h) for h in LC.style_violations(body)]

# ── B2 안 되는 것 — **한 문단 안의 «막힌 시도» 나열** ─────────────────────────
# 🔴 어휘로 잡으려다 실패했다(2026-08-20). 「안 되고」만 찾으면 「못 읽어줬고 / 폰만 봤고 /
#    밀어냈고」 같은 정상 B2 가 통째로 빠진다. 나열은 **어휘가 아니라 형태**다 — 그래서
#    ① 「…고」로 끊는 줄이 한 문단에 2줄 이상이거나 ② 부정어를 쓴 줄이 2줄 이상이면 통과다.
CONJ_GO = re.compile(r"고\s*(요)?\s*[,.]?\s*$")
NEGATIVE = re.compile(r"(안\s|안[가-힣]|못\s|못[가-힣]|싫|말[구고]|아니)")


def _has_stuck_list(paras: list[str]) -> bool:
    for p in paras:
        lines = [l.strip() for l in p.splitlines() if l.strip()]
        if sum(1 for l in lines if CONJ_GO.search(l)) >= 2:
            return True
        if sum(1 for l in lines if NEGATIVE.search(l)) >= 2:
            return True
    return False

# ── B3 남한테 못 한 말 — «위험을 감수한 표지» ──────────────────────────────────
# 🔴 이건 «있으면 통과»가 아니라 «없으면 경고»다. 표지 없이도 잘 쓴 B3 이 있을 수 있다.
UNSAID = ("솔직히", "사실", "어디 가서", "아무한테도", "말한 적", "못 해요", "못 했어요",
          "저만 알", "남편한테도", "아내한테도", "부끄", "창피", "주워담")

# ── B5 답의 «보기» — 답을 유한하게 만드는 장치 ────────────────────────────────
# 형태가 넷이다: ①「A인지, B인지」 ②「A하시나요, B하시나요」 ③ 답의 **본보기 문장**을 준다
#   (「"그때 나는 이렇게 했다" 하는 경험담 좀 풀어주세요」 — 사용자 원고 2026-08-20).
#   ④ 🔴「A인가요, B인가요」·「A편인가요, B편인가요」 (2026-08-26 추가) — 사용자가 Buffer 에서
#      고친 4편이 전부 이 꼴인데 ②의 `나요,…나요` 가 «인가요»를 못 받아 정상 원고를 반려했다.
#      물음표로 갈라 쓴 「A하시나요? B하시나요?」 도 같은 장치라 구분자에 `?` 를 넣는다.
CHOICE = re.compile(r"(인지|시는지|하시는지|으신지)\s*[,·]"
                    r"|(나요|가요|까요)\s*[,·?].{0,40}(나요|가요|까요)"
                    r"|[\"“”«»'][^\"“”«»']{4,}[\"“”«»'].{0,20}(경험담|얘기|이야기|말씀)", re.M | re.S)

# ── 금지 ──────────────────────────────────────────────────────────────────────
BANNED = [
    (re.compile(r"1️⃣|2️⃣|숫자만\s*남겨"), "G5",
     "투표 골격은 폐지됐다 (ADR-0154) — 숫자 한 글자는 «못 한 말»이 아니다"),
    (re.compile(r"(잘\s*됐어요|효과가\s*있었어요|성공했어요|해결됐어요)"), "G1",
     "성공담 금지 — 얕은 노출은 얕은 답만 부른다"),
    (re.compile(r"(해보세요|하세요\s*!|이렇게\s*해\s*보|방법\s*[3-9]가지|꿀팁|팁\s*[:：])"), "G2",
     "팁 냄새 금지 — 우리가 «위»가 되는 순간 상호성이 끊긴다"),
]

# ── 캡션 A3 독자 호명 ─────────────────────────────────────────────────────────
# 🔴 2026-08-26 확장 — 「부모님에게는」처럼 조사가 붙은 꼴과, 호명 낱말 없이 **존대 종결**로
#   읽는 사람을 세우는 꼴(「…하시나요?」·「…물어보시나요?」)을 받는다. 사용자가 Buffer 에서
#   고친 4편 중 둘이 이 꼴인데 옛 목록이 「부모님은」만 봐서 정상 캡션을 반려했다.
#   호명의 목적은 «자기 얘기로 읽히는 것»이고, 존대 종결이 그 일을 한다.
# 🔴 T8 — 호명 낱말 자체는 표로 옮겼다(`_locale_<lang>.READER_ADDRESS`). 검사기를
#    포크하지 않고 표만 갈아끼운다 — 아래 `check_caption()` 이 `LC.READER_ADDRESS` 로 쓴다.
#    `ADDRESS_RE`(존대 종결 정규식)는 그대로 둔다 — 한국어 어미 전용이고 이 태스크가
#    받은 인터페이스에 영문 짝이 없다(en 은 A3 를 `READER_ADDRESS` 낱말로만 받는다).
ADDRESS_RE = re.compile(r"(시나요|세요\s*\?|십니까|하시죠|보시나요|이신가요)")

HASHTAG = re.compile(r"#[^\s#]+")
# 🔴 ZWJ 결합 이모지(😮‍💨)를 **한 개**로 센다 — 조각으로 세면 «2~4개» 규격이 흔들린다
EMOJI = re.compile(r"[\U0001F300-\U0001FAFF\u2600-\u27BF](?:️)?(?:‍[\U0001F300-\U0001FAFF☀-➿]️?)*")

# ── A7 연구 한 문단 (2026-08-27 · ADR-0093) ───────────────────────────────────
# 🔴 «항상»이다. ADR-0087 §2 는 «자막 있는 편은 캡션에 또 쓰지 않는다»였는데 전제가 틀렸다 —
#    연구 컷은 항목 뒤·착지 앞이라 **완주자만 본다**(평균 시청 3~7초). 훅에서 이탈한 사람에게
#    근거는 존재하지 않는다. 그리고 고정 서명의 「해외 아동발달 연구를 기반으로」가 매 편
#    값을 안 치르고 있었다.
# 재는 건 **자리와 개수**뿐이다. «되받기»(앞 문단의 구절을 받는가)는 뜻이라 사람이 본다.
CITE = re.compile(r"\(([^()\n]{2,70}?)(1[89]\d{2}|20\d{2})\s*\)")
NEWSY = re.compile(r"(연구에\s*따르면|조사에\s*따르면|연구\s*결과에\s*따르면"
                   r"|연구가\s*있습니다|연구\s*결과가\s*있습니다)")
A7_DATE = "2026-08-27"

# ── A8 · 대사는 «인용부호»가 아니라 «간접화법»으로 (2026-08-27 · ADR-0113) ──────
# 🔴 사용자 판정: *「이렇게 quote 가 있으면 AI 가 쓴 거 같고 실제 상황 같지가 않아」*.
#    실측 자리 — 2026-08-26-위험한물건 캡션의 「저는 «그거 위험해!» 하고 크게 소리쳤어요」.
#    인용부호가 박히는 순간 그 줄은 «겪은 일»이 아니라 **«받아 적은 대본»**으로 읽힌다.
#    고백부는 부모가 자기 밤을 떠올리는 자리라 그 한 칸이 전부를 무르게 만든다.
#    → 대사는 간접화법으로 푼다: 「위험하다고 크게 소리를 쳤어요」.
HARD_QUOTES = "«»“”\"「」『』《》"
# ASCII 홑따옴표는 「O'Brien」 같은 출처 표기와 겹친다 — **한 줄에 둘 이상**일 때만 인용으로 본다.
SOFT_QUOTE = re.compile(r"['‘’]")

# ── A9 · 문장이 끝나면 줄을 바꾼다 (2026-08-27 · ADR-0113) ─────────────────────
# 인스타는 줄 길이가 곧 «벽»이다. 한 줄에 문장을 둘 넣으면 「더 보기」 안에서 덩어리로 보인다.
# 🔴 재는 건 **«문장이 줄을 나눠 쓰는가»**지 «줄이 한 문장인가»가 아니다 — 사용자 원고는
#    긴 문장을 쉼표에서 끊어 두 줄로 쓴다(「…돌리고 있길래,」 / 「순간 너무 놀라서 …」).
#    그건 통과다. 막는 건 「그때 알았어요. 저는 …」처럼 **한 줄이 두 문장을 무는 것**이다.
SENT_END = re.compile(r"(?<![.…])[.!?](?=\s+\S)")
# 🔴 **v6 의 출처 줄은 괄호가 아니라 「📎 저자, 저널, 연도」다** (2026-09-21 · A16).
#    ADR-0113 이 「출처 표기는 겹쳐도 된다」를 세울 때는 인용 꼴이 괄호 하나뿐이라
#    이 정규식이 그걸 다 덮었다. v6 이 새 표기를 들여오면서 **같은 병이 새 꼴로 재발할
#    자리**가 생겼다 — 두 편이 같은 연구를 지면 그 줄은 **글자까지 같아야 맞는데**
#    `cross_check` 가 그걸 중복으로 신고한다(실측으로 확인하고 넓혔다).
#    겹침은 «표현»의 문제고 서지는 표현이 아니다.
CITE_ONLY = re.compile(r"\([^()]*\)|\U0001F4CE\s*.{0,120}")
# 🔴 소급 면제 — 이미 나간 편을 새 규격으로 반려하지 않는다(A7·ADR-0088 과 같은 장치).
#    2026-08-25 로 잡은 이유: 그날부터의 편이 전부 v2 고백 골격이고, **오늘 그 편들을
#    전부 새 규격으로 다시 써서 통과를 확인한 뒤** 걸었다. 날짜가 없는 폴더는 신규로 본다.
V3_DATE = "2026-08-25"

# ── A6 · 정체성 2줄 뒤 «다음 편» 팔로우 한 줄 (2026-08-25 · ADR-0067 D3) ────────
# 🔴 규칙은 2026-08-25 에 섰는데 **기계가 한 줄도 없었다.** 그래서 이틀 만에 예약 14편 중
#    **12편에서 사라졌다**(실측 2026-08-27 — 남아 있던 건 내사람 카드뉴스·내일이면 둘뿐).
#    CLAUDE.md §6 이 적어 둔 병과 같다: *규칙이 틀린 게 아니라 규칙에 기계가 없었다.*
#    엔드카드의 팔로우 버튼은 완주자만 보는데(평균 시청 3~7초) **캡션은 훅에서 이탈한
#    사람도 읽는다** — 그래서 이 한 줄이 두 번째 팔로우 경로다.
# 🔴 **여기가 두 축이 만나는 자리다** (2026-09-02 병합 · en-localization × consolidation).
#    양쪽이 각각 이 한 줄을 «한 곳»으로 옮겼는데 **가른 축이 다르다**:
#      · 언어축 — 상수로 두면 영문 편 캡션에 한국어 팔로우 줄이 그대로 붙고 **검사도
#        통과한다**(T9 F1). 위 «규칙은 섰는데 기계가 없었다»와 같은 병의 언어판이다.
#      · 날짜축 — 상수만 갈아끼우면 **이미 나가서 못 고치는 편이 전부 붉어진다**(A6 이
#        「고칠 수 없는 실패로 게이트를 붉게 두면 사람이 검사기를 안 믿는다」로 적어 둔
#        조항이고, `check-storyboard.py` 의 `FOLLOW_HISTORY`·`PROMISE_HISTORY` 와 같은 장치).
#    둘은 직교한다 — 팔로우 한 줄은 **언어마다 다르고, 같은 언어 안에서 시대마다 다르다.**
#    👉 **이력표 자체를 언어 표가 든다**: `_locale_<lang>.FOLLOW_HISTORY`.
#       고르는 순서는 언어 → 날짜다. 그래서 `follow_for()` 는 인자가 둘이다.
#       (ko 표의 두 줄은 origin/main 의 값을 글자까지 그대로 옮긴 것이다 — 한국어 회귀 0.
#        en 표는 아직 나간 편이 없어 줄이 하나다. 근거는 각 표의 주석에 같이 산다.)


def ep_date(name: str):
    """편 이름 앞의 `YYYY-MM-DD` — 아니면 None.

    🔴 **문자열 비교로 날짜를 재지 않는다.** `"pass-고백캡션"[:10]` 은 `"pass-고백캡"` 이고
       ASCII 로 `"p" > "2"` 라 `>= "2026-09-02"` 가 **참**이 된다 — 날짜 없는 표본 폴더가
       전부 «신설일 이후»로 판정된다. 2026-09-02 Q4 초판이 정확히 그렇게 틀렸다.
    """
    dt = name[:10]
    ok = (len(dt) == 10 and dt[4] == "-" and dt[7] == "-"
          and dt[:4].isdigit() and dt[5:7].isdigit() and dt[8:].isdigit())
    return dt if ok else None


def follow_for(name: str, LC=None) -> str:
    """이 편이 기다리는 팔로우 한 줄 — **언어**(LC)가 표를 고르고 **날짜**가 줄을 고른다.

    🔴 `LC` 가 없으면 ko 다. 조용한 기본값이 아니라 **이 레포의 기본 언어**고
       (`_locale_loader.DEFAULT`), `meta.lang` 이 없는 옛 편·카드뉴스가 정확히 그 자리다.
       날짜가 없으면 최신값 — 표본·임시 폴더는 «신규 규격»으로 본다(`_tags_in_caption` 과 같은 극성).
    """
    hist = (LC or _LC_KO).FOLLOW_HISTORY
    dt = ep_date(name)
    if dt is None:
        return hist[0][1]
    for since, line in hist:
        if dt >= since:
            return line
    return hist[-1][1]


def what_we_do_for(name: str, LC=None) -> str:
    """이 편이 기다리는 «하는 일» 한 줄 — `follow_for` 와 **같은 규율**이다 (언어 → 날짜).

    🔴 빈 문자열을 돌려주면 **그 언어엔 이 줄이 없다**는 뜻이다(en · `_locale_en` 주석).
       «아직 안 정했다»가 아니라 서명 골격 자체가 두 줄이라는 뜻이라, 부르는 쪽은
       빈 값이면 판정을 건너뛴다.
    """
    hist = (LC or _LC_KO).WHAT_WE_DO_HISTORY
    if not hist:
        return ""
    dt = ep_date(name)
    if dt is None:
        return hist[0][1]
    for since, line in hist:
        if dt >= since:
            return line
    return hist[-1][1]


# 🔴 «지금 값 · 한국어» — 다른 스크립트가 import 해서 쓰는 이름이라 남긴다 (가장 최신).
FOLLOW = _LC_KO.FOLLOW
WHAT_WE_DO = _LC_KO.WHAT_WE_DO

# 🔴 **부름표** — `make-caption.py` 의 `TALK_HEADER` 와 **글자까지 같아야 한다**
#    (FOLLOW·IDENTITY 와 같은 규율 · A6 주석 참고). 아래 Q4 가 기계로 본다.
# 🔴 **부름표의 권위는 `_caption_shape.py` 다** (2026-09-02). 여기 상수로 있었는데
#    `last_question()` 이 그걸 **벗겨야** 해서 옮겼다 — 캡션 훅부가 «부름표 + 질문»
#    한 줄이 되면서(ADR-0185 D3) 안 벗기면 Q1 이 자기 자신을 반려한다.
# 🔴 **이 값은 아직 언어 표로 안 갔다** (main 에서 온 주석 · 그대로 유효하다).
#    자리는 언어축이 맞다 — 아래 Q4 는 날짜(≥2026-09-01)로만 갈려서, 그 뒤 영문
#    편이 생기면 **한국어 부름표를 요구한다**(FOLLOW 가 앓던 병 그대로). 그런데
#    영문 부름표 문구가 **아직 확정 전이고**, 없는 문구를 여기서 지어내는 건
#    절대룰 7 위반이다. 게이트를 en 에서 조용히 끄는 것도 안 된다 — 그게 §9 가
#    막는 «안 터지고 조용히 틀리는» 쪽이다.
#    👉 영문 부름표가 확정되는 날 `_locale_<lang>.TALK_HEADER` 로 옮기고 Q4 를
#       `follow_for` 와 같은 «언어 → 날짜» 순서로 고친다.
from _caption_shape import TALK_HEADER            # noqa: E402
# 🔴 면제일이 규칙일(08-25)이 아니라 **기계가 생긴 다음 날**인 이유: 08-25~08-27 편은
#    이미 나갔거나 오늘 나가는 중이라 못 고친다. **고칠 수 없는 실패로 게이트를 붉게 두면
#    사람이 검사기를 안 믿게 된다**(`cross_check` 주석과 같은 조항). 그날까지의 큐 15편은
#    이 커밋에서 손으로 채웠으므로, 면제된 편도 실제로는 규격을 지키고 있다.
A6_DATE = "2026-08-28"


def _a6_required(name: str) -> bool:
    m = re.match(r"(\d{4}-\d{2}-\d{2})", name)
    return not m or m.group(1) >= A6_DATE


# 🔴 A10 의 경계는 **«고칠 수 없어서»가 아니라 «그 줄이 없던 시대라서»** 다 (ADR-0206 D4).
#    문구 자체는 갈래가 없다 — 이 줄을 **가진** 편은 전부 현행 문구여야 한다(사용자가
#    게시분까지 고치기로 했다). 그런데 08-26 이전 편은 꼬리 골격이 통째로 다르다
#    (「매일 밤 한 장, 리틀테일. / 아이 말에 뭐라고 답할지 같이 정해요.」 — ADR-0074 가
#    정체성 2줄을 캡션에 들인 날이 08-26 이다). 그 편에 이 줄을 «없다»고 반려하면
#    한 번도 존재한 적 없는 규격을 소급하는 것이라, 경고로 알리고 지나간다.
#    실측: 그렇게 안 하면 08-23~25 편 5개가 새로 붉어진다.
A10_DATE = "2026-08-26"


def _a10_required(name: str) -> bool:
    m = re.match(r"(\d{4}-\d{2}-\d{2})", name)
    return not m or m.group(1) >= A10_DATE



def _v3_required(name: str) -> bool:
    m = re.match(r"(\d{4}-\d{2}-\d{2})", name)
    return not m or m.group(1) >= V3_DATE


def _sentence_tail_ok(rest: str) -> bool:
    """문장 끝 뒤에 남은 게 «출처 표기» 나 «문단 끝 이모지» 뿐인가 — 그건 새 문장이 아니다."""
    r = rest.strip()
    if not r:
        return True
    if CITE_ONLY.fullmatch(r):
        return True
    return bool(EMOJI.fullmatch(r))


def _packed_lines(hook: str) -> list[str]:
    """한 줄이 문장을 둘 이상 물고 있는 줄들."""
    out: list[str] = []
    for line in hook.splitlines():
        for m in SENT_END.finditer(line):
            if not _sentence_tail_ok(line[m.end():]):
                out.append(line.strip())
                break
    return out


def _a7_required(name: str) -> bool:
    """이 편이 A7(연구 한 문단) 강제 대상인가 — 폴더명 날짜로 가른다.

    🔴 소급은 **면제지 강제가 아니다.** 옛 편도 연구 문단이 «있으면» 규격대로 검사한다
    (SUBSTANCE R2 — 대본을 다시 쓰면 새 편이다). 해시태그에서 한 번 배운 조항이다.
    """
    m = re.match(r"(\d{4}-\d{2}-\d{2})", name)
    return not m or m.group(1) >= A7_DATE


# ── Q · 착지 질문 (2026-08-31 · ADR-0144) ─────────────────────────────────────
# 캡션은 두 갈래로 닫고 있었다 —「그냥 또 읽어주시나요, 짚어가며 가르치시나요?」.
# 갈림을 우리가 만들어 주면 부모가 고를 수는 있어도 자기 말을 꺼낼 자리가 좁다.
# 맘카페에는 **이미 갈려 있는 질문**이 있고, 그걸 가져온 근거가 caption-question.json 이다.
Q_DATE = "2026-08-31"


def _q_required(name: str) -> bool:
    """🔴 `_a7_required` 와 **반대로** 판정한다 — 날짜가 없으면 «면제»다.

    A7 은 캡션 본문만 보면 되지만 Q1 은 **옆에 파일이 있어야** 성립하고, 그 파일은
    파이프라인(`mine-questions.py`)만 만든다. 날짜 없는 표본·임시 폴더까지 조르면
    정상 폴더가 반려된다. 실제 편은 전부 `YYYY-MM-DD-` 로 시작하므로 손실이 없다.
    """
    m = re.match(r"(\d{4}-\d{2}-\d{2})", name)
    return bool(m) and m.group(1) >= Q_DATE


# ── v4 · 캡션은 «질문 한 줄»이다 (2026-09-01 · ADR-0162) ───────────────────────
# 🔴 실측이 뒤집었다: 첫 v3 편이 조회 N · 댓글 **N** · 팔로우 **N** 이었다. 캡션은
#    250자였고 인스타는 «더 보기» 위에 **두 줄**만 보여준다 — 질문은 네 번째 덩어리라
#    아무도 그 줄까지 안 갔다. 사용자 확정(2026-09-01):
#      *「캡션 v4는 한덩어리로 수정할꺼야 "부모님들은 아이가 글자를 못 읽을 때 어떻게
#        하세요?" 이렇게 질문만 넣는거야.」*
#    고백은 **영상이 진다.** 캡션은 답할 자리 하나만 남긴다.
V4_DATE = "2026-09-01"


def _v4(name: str) -> bool:
    """이 편이 v4(질문 한 줄) 시대인가 — `_q_required` 와 **같은 극성**이다.

    🔴 날짜가 없으면 «옛 시대»다. v4 는 옛 규칙을 푸는 게 아니라 **새 상한을 거는**
    쪽이라, 날짜 없는 표본·임시 폴더까지 신규로 보면 v2·v3 를 재려고 박아 둔 표본이
    한꺼번에 반려된다(`tests/fixtures/caption/pass-고백캡션` 이 그 자리다).
    `_a7_required`(날짜 없으면 강제)와 극성이 반대인 이유가 이것이다.
    """
    m = re.match(r"(\d{4}-\d{2}-\d{2})", name)
    return bool(m) and m.group(1) >= V4_DATE


# ── Q3 «갈림 꼴» — 캡션 착지 전용 (2026-08-31 · ADR-0144) ─────────────────────
# 🔴 `CHOICE` 를 뒤집어 쓰지 않는다. 그건 첫 댓글에서 «있어야 하는» 것을 재는 자라
#    오탐 비용이 0이었다. err 로 극성을 뒤집으면 관용도까지 뒤집힌다 — 실측으로
#    「…어떻게 버티시는지, 저도 배워도 될까요?」(갈림 아님)가 걸렸다.
#    갈림은 «나란한 어미 두 개»다. 하나로는 갈림이 아니다.
#
# 🔴 **구분자에 «공백만»을 넣었다** (2026-08-31 전체 리뷰 · 재현율 58% → 100%).
#    옛 판은 구분자가 `[,·?]` 뿐이어서 **쉼표 없이 공백으로 가른 갈림**을 통째로 놓쳤다.
#    큐 실측(질문줄 21편 중 갈림 12개 · 옛 판은 7개만 잡음) — 놓친 것들:
#      · 2026-08-18-아기가된첫째   …받아**줄까요 선을** 그을까요?
#      · 2026-08-23-떼쓸때하는말5  …자리를 **뜨시나요 그** 자리에서 기다리시나요?
#      · 2026-08-23-울때하는말5    …먼저 **달래시나요 다** 울게 두시나요?
#      · 2026-08-23-화났을때하는말5 …그 자리에서 **사과하시나요 진정되고** 나서 하시나요?
#      · 2026-08-18-사과안하겠다는아이 …억지로 **시킬까요 미안해질** 때까지 기다릴까요?
#    구분자 자리를 «쉼표(있어도 없어도) 또는 공백»으로 넓혔다 — 전수 재확인에서
#    실제 캡션 58편(양 체크아웃 · drafts·approved·_archive) **오탐 0건**이고,
#    `tests/fixtures/caption/2026-09-01-pass-갈림아님`(「…어떻게 버티시는지, 저도 좀
#    배워도 될까요?」)도 그대로 통과한다. 🔴 옛 판의 «쉼표 뒤 공백 없음»도 계속 잡는다 —
#    `(?:\s*[,·?]\s*|\s+)` 는 옛 `\s*[,·?]\s*` 의 **진부분집합이 아니라 상위집합**이다.
#
# 🔴 못 잡는 것도 적어 둔다: `2026-08-27-여권사진`
#    (「증명사진 앞에서요, 결혼식 사진 앞에서요, 아니면…?」)은 어미가 «…에서요»라
#    이 자에 안 걸린다. 맨 「요」를 어미로 넣으면 잡히지만 해요체 캡션 전체가 「요」로
#    끝나므로 오탐이 폭발한다 — **안 넓힌다.** 세 갈래 나열은 사람이 본다.
_SEP = r"(?:\s*[,·?]\s*|\s+)"
FORK = re.compile(rf"(나요|가요|까요|세요){_SEP}[^?]{{0,40}}?(나요|가요|까요|세요)"
                  rf"|(인지|시는지|으신지){_SEP}[^?]{{0,40}}?(인지|시는지|으신지)")


def check_caption_question(text: str, folder: str) -> tuple[list[str], list[str]]:
    # 🔴 브리프는 질문으로 착지하지 않는다 (A12 · ADR-0280) — 맘카페 질문 원장도 없다
    if _is_brief(folder):
        return [], []
    """착지 질문이 «맘카페 실측 단일 열린 질문»인가 (ADR-0144)."""
    err: list[str] = []
    warn: list[str] = []
    name = os.path.basename(folder.rstrip("/"))
    p = os.path.join(folder, "caption-question.json")
    # 🔴 **소급 면제는 면제지 강제가 아니다** (2026-08-31 전체 리뷰 · 스펙 §8-3).
    #    옛 판은 `if not _q_required(name): return` 으로 **파일 존재를 안 보고** 통째로
    #    면제했다. 그러면 옛 편을 소급 채굴해 근거 파일이 생겨도 **아무도 안 읽는다** —
    #    `CONTRACTS` 가 적어 둔 「읽는 쪽이 사라지면 근거 없는 질문이 조용히 통과한다」가
    #    그 폴더에서 실현된다. 해시태그·A7 에서 이미 두 번 배운 조항이다.
    if not _q_required(name) and not os.path.exists(p):
        return (err, warn)

    hook = hook_of(text)
    qline = last_question(hook)

    # ── Q4. 부름표 «[같이 이야기해요 💬]» 가 첫 줄에 있다 (2026-09-02 사용자 확정) ──
    # 🔴 왜 기계로 두나: `make-caption.py` 가 붙여 주지만 캡션은 **사람이 손으로 고치는
    #    파일**이다(그 스크립트가 사람 소유 파일을 덮어쓰지 않으려고 `--force` 를 요구한다).
    #    붙이는 쪽만 있고 보는 쪽이 없으면 손으로 고친 편에서 조용히 빠진다 — A6 이
    #    「규칙은 섰는데 기계가 없어 이틀 만에 14편 중 12편에서 사라졌다」로 이미 겪었다.
    # 🔴 질문 한 줄만 있으면 «왜 나한테 묻나»가 없어서 그냥 문장으로 읽힌다. 대괄호 한 줄이
    #    그 줄을 **초대**로 바꾼다 — 댓글 N(조회 N)에 대는 자리다.
    # 🔴 소급 면제 — 신설일 이전 편은 이미 나갔거나 나가는 중이라 못 고친다
    #    (A6 면제일과 같은 조항: 고칠 수 없는 실패로 게이트를 붉게 두면 검사기를 안 믿는다).
    _HEADER_SINCE = "2026-09-01"   # 🔴 위 FOLLOW_HISTORY 와 같은 근거 (09-01 이후 게시 0편)
    # 🔴 날짜가 **있는** 편만 본다 — 없으면 표본·임시 폴더다(`_q_required` 와 같은 판정).
    _dt = ep_date(name)
    _hdr_on = _dt is not None and _dt >= _HEADER_SINCE
    if _hdr_on and hook and TALK_HEADER not in hook:
        err.append(f"Q4 부름표가 없다 — 캡션 첫 줄은 «{TALK_HEADER}» 여야 한다. "
                   f"질문만 있으면 «왜 나한테 묻나»가 없어서 문장으로 읽힌다. "
                   f"`python3 scripts/make-caption.py <편폴더> --force` 로 다시 뽑거나 "
                   f"첫 줄에 그대로 넣어라")
    elif _hdr_on and hook and not hook.lstrip().startswith(TALK_HEADER):
        err.append(f"Q4 부름표가 첫 줄이 아니다 — «{TALK_HEADER}» 는 질문 **위**에 온다. "
                   f"아래에 두면 초대가 아니라 꼬리말이 된다")

    # Q3 — 갈림 꼴 금지. 🔴 인용을 먼저 벗긴다(`_asking_marks` 와 같은 자, `QUOTED`) —
    #      안 벗기면 인용부호가 든 장면이 갈림으로 오탐한다.
    if qline and FORK.search(QUOTED.sub("", qline)):
        err.append("Q3 착지 질문이 아직 «두 갈래»다 — 갈림을 우리가 만들지 않는다. "
                   "맘카페에서 이미 갈리는 질문 하나로 닫는다 (ADR-0144). "
                   f"«{qline[:36]}»")

    # Q2 — 🔴 `chosen.line` 이 아니라 **캡션의 실제 착지 줄(`qline`)**을 본다
    #      (스펙 §8-2: 「마지막 질문에 열린형 표지가 있다」). 근거 파일이 갈리면 Q1 이
    #      이미 잡으므로 Q2 가 다시 볼 이유가 없고, `caption-question.json` 이 아예
    #      없는 편에서도 이 검사가 뜻을 갖도록 **Q1 의 파일 존재 확인보다 앞**에 둔다.
    if qline and not is_open(qline):
        warn.append(f"Q2 착지 질문이 열린형이 아니다 — {'·'.join(OPEN_MARK)} 로 물어야 "
                    f"답이 「네」로 안 닫힌다. «{qline[:36]}»")

    if not os.path.exists(p):
        err.append("Q1 caption-question.json 이 없다 — 착지 질문의 근거가 없다. "
                   "`python3 scripts/mine-questions.py <편폴더>` 로 후보를 뽑고 "
                   "`--adopt` 로 기록한다 (ADR-0144)")
        return (err, warn)
    try:
        d = json.loads(open(p, encoding="utf-8").read())
    except (OSError, ValueError) as e:
        err.append(f"Q1 caption-question.json 을 읽을 수 없다 — {e}")
        return (err, warn)

    # 🔴 **깨진 파일 하나가 검사기 전체를 죽이지 않는다** (2026-08-31 전체 리뷰).
    #    옛 판은 `json.loads` 예외만 잡고 꼴은 안 봐서, `null`·`[]`·`"x"`·
    #    `{"chosen":"abc"}`·`{"chosen":[1]}` 다섯이 전부 `AttributeError` 트레이스백으로
    #    **실행을 중단**시켰다 — 그 편 하나가 아니라 **뒤 편이 전부 검사되지 않는다.**
    #    CLAUDE.md §9 의 「안 터지고 조용히 틀리는」 자리가 아니라, 터져서 나머지를
    #    데려가는 자리다. 꼴이 틀리면 그 편만 `err` 로 떨어뜨린다.
    if not isinstance(d, dict):
        err.append(f"Q1 caption-question.json 의 꼴이 틀렸다 — 객체여야 하는데 "
                   f"{type(d).__name__} 이다. `mine-questions.py <편폴더>` 로 다시 만든다")
        return (err, warn)

    chosen = d.get("chosen")
    if not isinstance(chosen, dict):
        if chosen:
            err.append(f"Q1 `chosen` 의 꼴이 틀렸다 — 객체여야 하는데 "
                       f"{type(chosen).__name__} 이다 "
                       f"(`{{\"index\": 0, \"text\": \"…\", \"line\": \"…\"}}`)")
        else:
            err.append("Q1 caption-question.json 의 `chosen` 이 비었다 — 후보만 뽑고 "
                       "고르지 않았다. `--adopt <번호> --line \"<그 줄>\"`")
        return (err, warn)
    if not chosen.get("line"):
        err.append("Q1 caption-question.json 의 `chosen` 이 비었다 — 후보만 뽑고 "
                   "고르지 않았다. `--adopt <번호> --line \"<그 줄>\"`")
        return (err, warn)

    line = str(chosen["line"]).strip()
    # 🔴 부분 문자열로 보면 「?」 같은 조각도 통과한다 (2026-08-31 실측 — `--adopt` 쪽에서
    #    같은 구멍을 확인했다). 착지 질문 «줄»과 문자 그대로 같아야 한다.
    if line != qline:
        err.append(f"Q1 `chosen.line` 이 캡션의 착지 질문 줄과 다르다 — 캡션을 고치고 "
                   f"근거를 안 고쳤다. 근거: «{line[:36]}» / 캡션: «{qline[:36]}» "
                   f"(`mine-questions.py <편폴더> --adopt <번호> --line \"<그 줄>\"`)")

    if chosen.get("index") is None:
        why = chosen.get("offCorpus") or "이유 없음"
        warn.append(f"Q1 후보 밖에서 쓴 질문이다 ({why}) — 통과시키되 기록으로 남긴다. "
                    f"자주 뜨면 채굴 쪽(키워드·점수)이 편을 못 따라가고 있다는 뜻이다")

    return (err, warn)


def _latin_authors(cite_inner: str) -> list[str]:
    """출처 표기에서 저자로 볼 만한 라틴 토큰만 뽑는다 (저널명·연도는 뒤에 오므로 앞부분만)."""
    head = re.split(r"[,，]", cite_inner)[0]
    return [t for t in re.findall(r"[A-Za-z]{3,}", head)]

# ── A2 «묻는 물음표»만 센다 — 따옴표 안은 장면이지 질문이 아니다 ─────────────────
# 🔴 생짜로 `?` 를 세면 「"이것도 혼내야 하나?" 하루에 몇 번씩 고민하게 되죠」 같은 **인용된
#    장면**이 질문으로 잡힌다 (잘크는신호 편 실측: 생짜 3개 · 실제로 묻는 건 1개).
# 🔴 이 칸에 있던 셋이 **서로 다른 집으로** 갔다 (2026-09-02 병합) — 축이 다르기 때문이다:
#    · `QUOTED`·`SEPARATOR` → `_caption_shape` (**구조**). 파일 위쪽에서 받아 온다.
#      `mine-questions.py` 의 `--adopt` 가 «착지 질문 줄»을 같은 자로 재야 한다
#      (2026-08-31 전체 리뷰: 쓰는 쪽이 받아 준 줄을 읽는 쪽이 반려했다).
#    · `IDENTITY`            → `_locale_<lang>` (**말**). 상수로 두면 영문 편 캡션 끝에
#      한국어 서명이 그대로 붙고 검사도 통과했다(T9 F1).
#      ko="리틀테일" · en=2026-08-31 확정 두 줄의 첫 줄 (docs/EN-VOICE.md E8)


def _asking_marks(hook: str) -> int:
    """실제로 «묻는» 물음표 수 — 따옴표로 묶인 인용은 빼고 센다."""
    return QUOTED.sub("", hook).count("?")


# 🔴 ADR-0031(2026-08-18) 이후 편은 해시태그가 «캡션 맨 끝»이다. 그 전 편은 첫 댓글에
#    있고 ADR 이 소급을 면제했다(CAPTION-COMMENT §맺음). 폴더명 앞 날짜로 가른다 —
#    check-slides.py 의 date_exempt 와 같은 방식이다.
ADR0031_DATE = "2026-08-19"


def _tags_in_caption(name: str) -> bool:
    """이 편이 «해시태그는 캡션» 규격인가 (폴더명이 날짜로 시작하지 않으면 신규 규격으로 본다)."""
    m = re.match(r"(\d{4}-\d{2}-\d{2})", name)
    return not m or m.group(1) >= ADR0031_DATE


def check_comment(text: str, name: str = "", LC=None) -> tuple[list[str], list[str]]:
    err: list[str] = []
    warn: list[str] = []
    body = text.strip()
    if not body:
        return (["comment.txt 가 비었다"], [])

    if HAPNIDA.search(body):
        err.append("절대룰 1 — 합니다체가 섞였다. 해요체 하나다")
    err += _style_errs(body, LC or _LC_KO)      # 한국어는 위 줄이 이미 봤다 — 여기선 빈 목록

    for rx, code, why in BANNED:
        m = rx.search(body)
        if m:
            err.append(f"{code} 위반 «{m.group(0).strip()}» — {why}")

    # 해시태그 줄은 층 계산에서 뺀다
    tags = HASHTAG.findall(body)
    body_wo = "\n".join(l for l in body.splitlines() if not l.strip().startswith("#"))
    paras = [p for p in re.split(r"\n\s*\n", body_wo.strip()) if p.strip()]

    # B6 호흡 — 🔴 2026-08-20 사용자 재판정: *「너무 길어. 첫댓글 N~3문단으로 강렬해야 해」*
    #   첫 판은 7층을 7문단으로 폈다가 780자가 됐고 반려됐다. 층은 그대로, **배치를 접는다.**
    #   상한은 사용자 원고(115·159·161자 / 3~4문단)가 정했다.
    # 🔴 2026-08-26 재판정 — 상한을 5문단으로 올린다. 사용자가 Buffer 에서 직접 고친 4편이
    #   3·4·5·5문단이었다(못하면 5 · 내사람 5 · 내일이면 4 · 나는바보야 3). 문단을 늘린 게
    #   아니라 **한 문단을 짧은 줄로 쪼갠 것**이라 총량은 그대로다(167~264자, 상한 안쪽).
    #   길이는 아래 n_chars 가 이미 본다 — 문단 수를 이중으로 조일 이유가 없다.
    n_chars = len(body_wo.strip())
    if not (2 <= len(paras) <= 5):
        err.append(f"B6 문단이 {len(paras)}개 — **2~5문단**이다 (장면+막힘 / 못 한 말+교육관 / 질문+보기)")
    if n_chars > 320:
        err.append(f"B6 본문이 {n_chars}자 — 해시태그 빼고 **250자 안팎**이다. "
                   f"길면 B3(창피)이 「더 보기」 아래로 밀려서 제일 센 줄을 아무도 못 본다")
    elif n_chars > 280:
        warn.append(f"B6 본문이 {n_chars}자 — 250자 안팎이 기본이다")

    # B2 안 되는 것 (경고) — 나열의 «형태»가 여럿이라 기계가 다 못 잡는다.
    #   사용자 원고에도 「«근데 왜?» / «그럼 이건 왜?» / 끝이 없더라고요」처럼
    #   부정어도 「…고」도 없는 정상 B2 가 있다. 못 재는 건 막지 않는다.
    if not _has_stuck_list(paras):
        warn.append("B2 «안 되는 것» 나열이 안 보인다 — 「달래도 안 되고, 혼내도 안 되고」처럼 "
                    "막힌 시도를 한 문단 안에 2줄 이상 두었는지 눈으로 확인한다")

    # 🔴 A1 을 첫 댓글에도 건다 — 「짧게」를 「꼬아서」로 오해하면 말이 어려워진다.
    #   2026-08-20 사용자 판정: *「6번 이후부터 말들이 어려워」*. 7문단→3문단으로 접다가
    #   절을 붙이고 주어를 지우고 비유를 썼다. 줄일 건 «분량»이지 «문장»이 아니다.
    # 🔴 B5 «보기» 줄은 뺀다 — 「A인지, B인지, C인지」는 일부러 나열이라 길다. 복문이 아니다.
    sents = [s.strip() for s in re.split(r"(?<=[.?!])\s+|\n", body_wo)
             if s.strip() and not CHOICE.search(s)]
    if sents:
        mx = max(len(s) for s in sents)
        avg = sum(len(s) for s in sents) / len(sents)
        if mx > 48:
            warn.append(f"문장이 최장 {mx}자 — 45자 넘으면 한 문장이 두 가지를 말하고 있다. "
                        f"마침표로 자른다: «{max(sents, key=len)[:30]}…»")
        if avg > 35:
            warn.append(f"문장 평균이 {avg:.0f}자 — 30자 안팎이다. 절을 붙이지 말고 문장을 늘린다")

    # B3 못 한 말 (경고)
    if not any(w in body_wo for w in UNSAID):
        warn.append("B3 «남한테 못 한 말» 표지가 안 보인다 — 「솔직히…」「어디 가서 못 해요」류. "
                    "B3 도 B4 도 없으면 그냥 일기다 (ADR-0154 조항 3)")

    # B5 열린 질문 + 보기
    if "?" not in body_wo:
        err.append("B5 열린 질문이 없다 — 첫 댓글은 질문으로 착지한다")
    elif not (CHOICE.search(body_wo) or re.search(r"①.*②", body_wo, re.S)):
        warn.append("B5 질문 뒤에 «보기»가 안 보인다 — 「A인지, B인지, C인지」나 답의 본보기를 "
                    "깔아야 답이 온다. 「궁금해요」로만 닫으면 질문이 아니라 인사다 (G3)")

    # B7 해시태그 — **자리**는 편의 날짜가 정한다 (ADR-0031 이 ADR-0014 를 뒤집었다)
    if _tags_in_caption(name):
        if tags:
            err.append(f"B7 첫 댓글에 해시태그 {len(tags)}개 — ADR-0031 이후 편은 "
                       f"**캡션 맨 끝**이다. 첫 댓글에서는 뺀다")
    # 🔴 **해시태그가 아예 없으면 옛 규격을 강요하지 않는다** (2026-08-24 사용자 «해시태그로
    #    댓글, 첫 댓글이 없는 게 좋은 거고»). 날짜 소급은 «옛 재고를 조르지 않으려고» 있는
    #    것인데, 그 편을 **오늘 다시 쓰면** 반대로 «신규 규격을 쓰지 마라»가 되어버렸다.
    #    실측: 거짓말(08-17) 편의 첫 댓글을 새로 쓰자 «해시태그 0개»로 반려됐다 —
    #    ADR-0031 이 원하는 바로 그 모양인데. 소급 면제는 **면제지 강제가 아니다.**
    elif tags and not (3 <= len(tags) <= 5):
        err.append(f"B7 해시태그가 {len(tags)}개 — 3~5개다 (ADR-0014 시절 편)")
    eng = [t for t in tags if re.search(r"[A-Za-z]", t)]
    if eng:
        err.append(f"B7 영문 해시태그 {eng} — 한글이다. 영문은 한국어 검색량이 없다")

    # 이모지 — 개수만 본다 (주제 무게는 사람이 본다)
    emo = re.findall(r"[\U0001F300-\U0001FAFF☀-➿]", body_wo)
    if len(emo) > 2:
        warn.append(f"이모지 {len(emo)}개 — 최대 2개다. 아픈 주제엔 0개")

    return (err, warn)


# ── A12. 브리프 캡션은 «요약 블록»이다 ── (2026-09-04 · ADR-0280)
# 🔴 v4(A2)는 «질문 한 줄»을 강제한다. 그건 릴스·밀리 지면에서 맘카페 실측으로 나온
#    규격이고 **릴스는 그대로 간다**(사용자 확정 2026-09-04). 그런데 브리프는 근거를
#    파는 트랙이라 착지가 «답할 질문»이 아니라 «무엇이 옮겨갔나»다 — 사용자가 직접
#    쓴 캡션이 그 꼴이었고, A2 가 그걸 두 군데서 반려했다(덩어리 수 · 물음표 0개).
#
#    🔴 그때 게이트를 «경고»로 내리지 않는다. 이 파일 A2 주석이 그 조건을 이미 적어
#    뒀다: 「사용자가 손으로 쓴 편을 이 줄이 반려하면 틀린 건 게이트다 — 골격을
#    사용자 원고에 맞춘다」(ADR-0061). 그래서 브리프에는 **다른 골격**을 준다.
#    면제가 아니라 교체다 — A12 가 대신 지킨다.
def _is_brief(folder: str) -> bool:
    """이 편이 브리프 트랙인가 — `brief.json` 이 진실이다.

    🔴 `kind` 로는 못 가른다. 브리프도 밀리 지면도 `slides.json` 을 쓰므로 둘 다
    `cardnews` 로 잡힌다. 브리프만 `brief.json`(사람이 쓰는 계약)을 갖는다.
    """
    import os as _os
    return bool(folder) and _os.path.exists(_os.path.join(folder, "brief.json"))


# ══ 캡션 v5 — «훅 한 줄 + 간판» (2026-09-13~ · 사장님이 인스타에서 직접 바꿨다) ═══════
# 🔴 **규격의 출처가 문서가 아니라 «실제로 나간 글»이다.** 2026-09-14 에 사장님이
#    「지금 현재 버퍼시스템보면 캡션다는시스템이 바꼇을꺼야 확인해봐 앞으로 이걸 규칙으로」
#    라고 했고, Buffer 의 sent 게시물을 받아 보니 **2026-09-13 12:39 부터 다섯 편이 전부**
#    이 형태였다(그 전은 우리 생성기가 만든 v4 그대로).
#
#      엄마는 동생만 좋아하잖아          ← 훅 한 줄 = meta.coverQuote 를 한 줄로 편 것
#                                       (질문 아님 · 부름표 «[같이 이야기해요 💬]» 없음)
#      —
#      🎬 Little Tale (@littletale.kids) | 속마음 극장
#      아이의 속마음을 들려주는 공간
#
#      #육아 #훈육 #엄마마음 #아이마음 #리틀테일
#
# 🔴 v4 에서 **빠진 것 셋** — 되살리지 않는다:
#    ① 질문 한 줄(ADR-0162)과 부름표    ② 「다음 편이 궁금하면 팔로우해 두세요」
#    ③ 제품 줄(`cta.soft` · 동화를 읽는 아이에서…)
#    그래서 v5 에서는 `caption-question.json`(Q1) 이 캡션의 당사자가 아니다 — 채굴은 돌려도
#    되고 안 돌려도 된다. 대신 **첫 줄이 영상의 훅과 같은 말인가**를 본다(V3).
# 🔴 **소급하지 않는다** — 편 날짜가 이 날 이전이면 v4 규칙 그대로다.
# ══════════════════════════════════════════════════════════════════════════════
#  v6 — **릴스 캡션은 다섯 덩어리다** (2026-09-21 사장님 확정)
# ══════════════════════════════════════════════════════════════════════════════
# 🔴 지시는 한 줄이었다: 「지금 캡션 규칙 다삭제 릴스 캡션은 앞으로 이렇게 작성한다」.
#    그리고 규격 본문과 **사장님이 직접 쓴 원고 아홉 개**(영상 3편 × 안 3개)가 같이 왔다.
#    그 아홉이 `tests/fixtures/caption/*v6*` 에 있고, **그게 이 검사기의 답안지다.**
#
#    훅(1~2줄) → 아이 속마음(따옴표 1줄) → 연구 1~2줄 → 오늘의 한마디 → CTA·출처·해시태그
#
# 🔴 **v5 에서 통째로 빠진 것 둘 — 되살리지 않는다:**
#    ① 간판(서명) 블록 「🎬 Little Tale (@…) | 속마음 극장」 + 소개 한 줄
#    ② 팔로우 유도 — v6 의 CTA 는 **저장·공유·댓글 중 하나**다
#    🔺 둘 다 근거가 있던 줄이라 무엇을 잃는지 적어 둔다(되돌릴 때 여기를 본다):
#       간판은 시청자 피드백 ①「계정 정체성을 알기 어려움」이 세웠고(ADR-0074),
#       둘째 줄은 **어제** 배우 이름을 받았다(ADR-0442 · 캡션 47개에 「밀리」가 0개였다).
#       팔로우 한 줄은 «훅에서 이탈한 사람도 읽는 두 번째 팔로우 경로»였다(A6).
#       팔로우 자체는 **엔드카드가 계속 든다** — 캡션만 저장·공유 쪽으로 옮긴 것이다.
#
# 🔴 **연구는 캡션으로 돌아왔다.** v4 가 A7 을 폐지했던 이유(질문 한 줄에 자리가 없다)가
#    v6 에서는 사라졌다 — 연구 줄이 골격의 셋째 칸이다. 원장 대조(R2~A28 · 절대룰 7)는
#    그대로 산다.
#
# 🔴 **가르는 자는 «날짜 + 간판의 유무»다.** 날짜만으로 가르면 못 가른다 —
#    폴더 날짜는 Buffer 슬롯이라 «나갔는지»를 말해 주지 않고(`저리가` 는 폴더가 10-02 인데
#    슬롯은 09-25 다), 그 자리에서 이미 쓰여 예약까지 끝난 캡션 열 개가 한꺼번에 반려된다.
#    그래서 **이미 간판을 달고 쓰인 글은 그 시대의 자로 잰다.** 새로 쓰는 캡션에는 간판이
#    없으니 자동으로 v6 자를 받는다. 소급이 0 인 게 확인된 방식이다(78편 전수).
CAPTION_V6_SINCE = date(2026, 9, 21)
# 옛 간판/서명 줄 — 「🎬 Little Tale (@…」·「🔍 Little Tale (@…」·「리틀테일 (@…」
_OLD_SIGN = re.compile(r"^.{0,4}(Little Tale|리틀테일)\s*\(@", re.M)

# 이모지 — 길이 규칙 A20 이 센다. 「📎」(출처 표지)도 이모지로 센다(사장님 원고가 1개다).
_EMOJI = re.compile(
    "[\U0001F300-\U0001FAFF\U0001F000-\U0001F0FF☀-➿⬀-⯿️]")

# A17 — 카드에 없는 말. 「연구가 그렇게 말한 적 없는데 그렇게 들리는」 문형이다.
_V6_OVERCLAIM = [
    (re.compile(r"모든\s*아이(는|들은|가)"), "일반화 — 「모든 아이는」"),
    (re.compile(r"(뇌과학|과학|연구)(이|가)\s*(증명|입증)"), "과장 — 「…이 증명」"),
    (re.compile(r"반드시|무조건|100\s*%|틀림없"), "과장 — 단정어"),
]
# A19 — 부모를 탓하거나 죄책감을 주는 말
_V6_BLAME = [
    # 🔴 «하셨죠» 로만 잡으면 「소리치셨죠?」·「참으셨죠?」를 놓친다 — 어간을 열어 둔다.
    (re.compile(r"[가-힣]([셨시]죠|[셨시]잖아요)\s*[?？]"), "부모 탓 — 「…셨죠?」"),
    (re.compile(r"그러면\s*안\s*[돼되]|하면\s*안\s*[돼되]요"), "부모 탓 — 「그러면 안 돼요」"),
    (re.compile(r"부모(의)?\s*잘못|엄마\s*잘못|아빠\s*잘못"), "부모 탓 — 「…잘못」"),
]
# A21 — CTA 표지. 저장·공유·댓글 셋뿐이고, **최대 하나**다.
#       🔴 «정확히 하나»가 아니다 — 사장님 원고 중 「엄마처럼해줘 ①」에는 CTA 가 없다.
_V6_CTA = [
    (re.compile(r"저장해\s*(두세요|주세요|놓으세요)"), "저장"),
    (re.compile(r"공유해\s*(주세요|보세요)|보내\s*주세요"), "공유"),
    (re.compile(r"댓글(로|에)"), "댓글"),
]
# A21 — 제품 홍보 (절대룰 2). 캡션 본문은 제품을 말하지 않는다.
_V6_PRODUCT = re.compile(r"리틀테일|Little\s*Tale|프로필\s*링크|동화를\s*읽는\s*아이")
_V6_TAG_FIXED = "#속마음극장"
# 🔴 **시리즈 이름이 바뀐다 — 「속마음 극장」 → 「속마음 동화」** (2026-09-29 · ADR-0531 D1).
#    고정 해시태그도 이름의 일부라 같이 간다. 🔴 **날짜로 가른다** — 이미 나간 캡션을
#    소급해서 빨갛게 만들지 않는다(시행일 근거는 `check-storyboard.SERIES_RENAME_SINCE`).
#    인스타는 캡션은 고쳐 주지만(영상과 달리), 나간 편을 전부 손으로 고칠 일은 아니다.
_V6_TAG_FIXED_NEW = "#속마음동화"
_SERIES_RENAME_SINCE = date(2026, 10, 12)


def _fixed_tag(folder: str) -> str:
    """이 편이 달아야 하는 고정 해시태그 — 편 날짜로 가른다 (ADR-0531 D1)."""
    d = _ep_date(folder or "")
    return _V6_TAG_FIXED_NEW if (d or date(2026, 1, 1)) >= _SERIES_RENAME_SINCE else _V6_TAG_FIXED
_V6_TAGS_N = 5                      # 🔴 2026-09-21 사장님 지시 「해시태그만 5개로 줄여라」


# ── A29. v7 이야기형 — 여섯 칸의 머리와 순서 ── (2026-10-02 · ADR-0604)
#
# 🔴 사장님 확정 2026-10-02. 지시문은 `docs/CAPTION-COMMENT.md` §v7 머리에 그대로 있다:
#    「팁만 나열한 캡션보다 «부모가 겪는 상황을 먼저 알아주고 → 그때 아이 마음을 설명하고
#    → 팁을 주는» 이야기형 캡션에 댓글이 훨씬 많이 달린다」(벤치마크 @benchmark_j).
#    그래서 아래 **정보형 v7(A23·A24)은 은퇴**했다 — 지우지 않는 이유는 그 자로 쓰여
#    **이미 나간 편 열다섯**이 있어서다(소급 0 · `new-rules-apply-forward-not-backward`).
#
# 🔴 **사장님 문서의 C1~C5 가 여기 A29~A33 이다.** 번호를 바꿔 다는 이유는 이 레포에서
#    `C` 접두어가 **하네스 규칙**(check-harness · SCORECARD)의 것이고 C1~C9 가 이미
#    쓰이고 있기 때문이다 — 캡션은 `A`·`B`·`Q` 다(CLAUDE.md §세션이 여럿이다 6).
#    같은 번호를 두 규칙이 쓰면 **남의 시험이 내 규칙의 증거**가 된다(ADR-0193).
#    대응표: C1=A29 · C2=A30 · C3=A31 · C4=A32 · C5=A33.
#
# 🔴 **검사는 다섯뿐이다 — 문장 표현은 묶지 않는다.** 사장님 지시 그대로:
#    「§4 C1~C5만 검사로 넣는다. 문장 표현은 검사로 묶지 않는다(창의성을 막지 않기 위해)」.
#    §2 의 화자·문체(부모인 척 금지 · 은유 금지 · 처방 말투 금지)는 사람이 보는 칸이고,
#    그중 **기계로 이진 판정이 되는 것만**(부모인 척 · 부모 탓) A32 가 든다.
_V7S_HEADS = ("🙋", "🧠", "💡", "💬", "💾", "❤️")
# 옛 «칸 나열형»(정보형 v7)의 지문 — 이게 있으면 그 시대의 자로 잰다.
# 🔴 **가르는 자를 «날짜»로 두지 않았다.** 폴더 날짜는 Buffer 슬롯이 아니라서 «나갔는지»를
#    말해 주지 않는다(v6 이 같은 자리에서 앓았다 · CAPTION_V6_SINCE 주석). 그리고
#    **«빈 칸»이 옛 설계가 되면 안 된다**(ADR-0575) — 머리를 하나 빠뜨린 새 캡션이 조용히
#    정보형으로 떨어지면 A29 가 한 번도 안 걸린다. 그래서 **[EP.NN] 캡션의 기본은
#    이야기형**이고, 정보형은 **자기 지문을 들고 있을 때만** 예외다.
_V7S_INFO_MARK = re.compile(r"1️⃣|2️⃣|✨\s*왜\s*효과|📌\s*실천|───")
# 🔴 이 날짜는 **생성기(`make-caption.build`)만** 쓴다 — 어느 뼈대를 깔지 고르는 자리다.
#    검사기는 날짜를 안 본다(바로 위 주석). 자를 두 곳에 두는 게 아니라, 두 질문이 다르다:
#    «무엇을 깔까»는 날짜가 답하고 «무엇으로 잴까»는 원고 자신이 답한다.
CAPTION_V7S_SINCE = date(2026, 10, 2)
# A30 — 꺾쇠 괄호 · 강조용 작은따옴표 · 마크다운 굵게. 말과 생각은 **큰따옴표만** 쓴다.
_V7S_ANGLE = re.compile(r"[「」『』«»《》]")
_V7S_EMPH_SQ = re.compile(r"['‘’][^'‘’\n]{1,40}['‘’]")
_V7S_BOLD = re.compile(r"\*\*")
# A31 — 줄표. 사장님 문서는 «—» 를 들지만 en dash·horizontal bar 도 같은 자리에 선다.
_V7S_DASH = re.compile(r"[—―–]")
# A32 — 화자는 Little Tale 팀이다. 부모인 척하지 않고, 부모를 탓하지 않는다.
_V7S_PRETEND = [
    (re.compile(r"저도\s*(엄마|아빠|부모)"), "부모인 척 — 「저도 엄마라」"),
    (re.compile(r"저희\s*(애|아이|아들|딸)"), "부모인 척 — 「저희 애도」"),
    (re.compile(r"우리\s*(애|아이)도"), "부모인 척 — 「우리 아이도」"),
]
# 🔴 **부모 탓은 `_V6_BLAME` 을 그대로 쓰되 🙋 머리 줄은 뺀다** — 그러지 않으면
#    사장님 원고 **일곱 편이 전부 반려된다.** 실측(2026-10-02): 「🙋 이런 적 있으시죠?」가
#    `[셨시]죠\s*\?` 에 걸린다. 그 줄은 탓이 아니라 **이 포맷의 초대말**이고, 포맷이
#    고정한 문장이라 편마다 같다. 게이트가 규격을 준 사람의 원고를 반려하면 틀린 건
#    게이트다(ADR-0061 · 이 파일 머리 주석의 그 병이 네 번째로 같은 모양으로 왔다).
_V7S_INVITE_OK = re.compile(r"있으(시|셨)죠")
# A33 — 해시태그·링크·제품 홍보 0 (절대룰 2) · 인스타 상한 2,200자.
_V7S_URL = re.compile(r"https?://|\bwww\.|\.com\b|프로필\s*링크")
_V7S_LEN_MAX = 2200
# 🔴 경고선은 **사장님 원고 일곱의 실측**에서 왔다 — 592~710자(문서는 「600~750자 안팎,
#    엄격하지 않음」). 양쪽으로 넉넉히 벌려 둔다. 실패는 2,200자 하나뿐이다.
_V7S_WARN_LO, _V7S_WARN_HI = 450, 1200


def caption_is_v7_story(text: str) -> bool:
    """이 캡션을 v7 이야기형 자로 재는가 — **🙋 머리가 있고** 옛 정보형 지문이 없을 때.

    🔴 **판별자가 `[EP.NN]` 에서 🙋 로 옮겨 왔다** (2026-10-02 · ADR-0610).
       사장님 「ep.25 이거 번호는 캡션에서 이제 없애는거야」. 번호가 사라지면 그걸
       판별자로 쓰던 자리가 **조용히 무너진다** — 번호 없는 새 캡션이 v7 이야기형이
       아닌 것으로 떨어져 A29~A33 이 **한 번도 안 걸린다**(ADR-0575 의 「빈 칸은
       실패가 아니라 옛 설계가 된다」가 정확히 이 모양이다).
    🔴 🙋 가 더 좋은 판별자다 — 이 머리는 **이야기형에만** 있다. v6(다섯 덩어리)도
       v7 정보형(🧠 1️⃣ 2️⃣ ✨ 📌)도 안 쓴다. 번호는 포맷의 장식이었지 정체성이 아니었다.
    🔺 이미 나간 이야기형 캡션 아홉은 번호를 달고 있는데, 이 판별자로도 **그대로
       이야기형으로 재진다**(🙋 가 있으니까). 자가 바뀌어도 과거 판정이 안 뒤집힌다.
    """
    if "🙋" not in (text or ""):
        return False
    return not _V7S_INFO_MARK.search(text or "")


def _v7s_head_lines(body: str) -> list[int]:
    """여섯 머리가 **줄 맨 앞에** 선 줄 번호 — 없으면 -1 (순서 판정용)."""
    lines = body.splitlines()
    out = []
    for h in _V7S_HEADS:
        idx = -1
        for i, ln in enumerate(lines):
            if ln.lstrip().startswith(h):
                idx = i
                break
        out.append(idx)
    return out


def check_caption_v7_story(text: str, folder: str) -> tuple[list[str], list[str]]:
    """v7 이야기형 캡션 — 규칙 A29~A33 (= 사장님 문서 C1~C5) + 브랜드 규격."""
    err: list[str] = []
    warn: list[str] = []
    body = (text or "").strip()
    if not body:
        return (["caption.txt 가 비었다"], [])

    # 브랜드 규격 — 형식이 바뀌어도 사는 것들 (캡션 규격이 아니라 브랜드 규격이다)
    if HAPNIDA.search(body):
        err.append("절대룰 1 — 합니다체가 섞였다")
    if _OLD_SIGN.search(body):
        err.append("옛 간판 두 줄이 남아 있다 — v7 캡션은 간판을 안 단다")
    if re.search(r"\d[\d,]*\s*원", body):
        err.append("절대룰 5 — 가격이 적혔다")

    # ── A29. 여섯 칸의 머리와 순서 ── (첫 줄 = 훅 한 줄 + 머리 여섯이 순서대로)
    # 🔴 **회차 번호는 캡션에서 걷었다** (2026-10-02 사장님 · ADR-0610).
    #    훅 박스 v2 가 화면에서 번호를 뗀 그 결정(ADR-0607)과 같은 자리다 — 간판은
    #    「속마음 동화」 하나이고 회차는 어디에도 안 선다.
    #    🔴 **막는 쪽으로 심는다.** 생성기만 고치면 낡은 문서를 읽은 다음 세션이 한 줄로
    #       되살린다(CLAUDE.md §스레드 폐지 자리의 그 교훈).
    _first = (body.splitlines() or [""])[0].strip()
    if _V7_HEAD.match(body):
        err.append("A29 캡션 머리의 «[EP.NN]» 은 걷었다 (2026-10-02 · ADR-0610) — "
                   "첫 줄은 아이가 하는 행동 한 줄 + 이모지 하나다")
    elif not _first or any(_first.startswith(h) for h in _V7S_HEADS):
        err.append("A29 첫 줄이 없다 — 여섯 머리 앞에 «아이가 하는 행동 한 줄 + 이모지 하나»가 선다")
    idxs = _v7s_head_lines(body)
    missing = [h for h, i in zip(_V7S_HEADS, idxs) if i < 0]
    if missing:
        err.append(f"A29 칸 머리가 없다: {' '.join(missing)} — "
                   f"여섯은 «{' '.join(_V7S_HEADS)}» 이고 줄 맨 앞에 선다")
    else:
        seq = [i for i in idxs]
        if seq != sorted(seq):
            order = " ".join(h for h, _ in sorted(zip(_V7S_HEADS, seq), key=lambda x: x[1]))
            err.append(f"A29 칸 순서가 «{order}» 다 — «{' '.join(_V7S_HEADS)}» 순서로 둔다")

    # 🔴 생성기(`make-caption.build_v7_story`)가 깐 **자리표시자가 남으면 실패다.**
    #    사장님 지시 그대로: 「🙋·🧠·💡 칸은 자리표시자로 두고 사람이 채운다. 자리표시자가
    #    남으면 반려」. 없으면 뼈대가 그대로 인스타로 나간다.
    #    🔴 `[저장]`·`[공유]`·`[EP.NN]` 은 자리표시자가 **아니다** — 포맷이 쓰는 완성된 값이다.
    #    v6 의 A13 과 **같은 자**를 쓴다(안쪽 4자 이상): `[저장]` 은 2자라 안 걸린다.
    ph = [x for x in re.findall(r"\[[^\]]{4,}\]", body)
          if not re.fullmatch(r"\[EP\.\s*\d+\]", x)]
    if ph:
        err.append(f"A29 뼈대의 자리표시자가 남아 있다 — {ph[0]} · 사람이 채우는 칸이다")

    # ── A30. 꺾쇠·강조 부호는 쓰지 않는다 ── (꺾쇠 · 작은따옴표 · 굵게)
    if _V7S_ANGLE.search(body):
        err.append(f"A30 꺾쇠 괄호가 있다: {''.join(sorted(set(_V7S_ANGLE.findall(body))))} "
                   f"— 말과 생각은 큰따옴표만 쓴다")
    m = _V7S_EMPH_SQ.search(body)
    if m:
        err.append(f"A30 강조용 작은따옴표가 있다: {m.group(0)[:24]!r} — 큰따옴표만 쓴다")
    if _V7S_BOLD.search(body):
        err.append("A30 마크다운 굵게(**)가 있다 — 인스타에는 굵게가 없다, 글자로 나간다")

    # ── A31. 줄표(—)를 쓰지 않는다 ──
    if _V7S_DASH.search(body):
        err.append("A31 줄표(—)가 있다 — 쓰지 않는다")

    # ── A32. 부모인 척도, 부모 탓도 하지 않는다 ──
    for rx, why in _V7S_PRETEND:
        if rx.search(body):
            err.append(f"A32 {why} — 화자는 Little Tale 팀이다")
    # 🔴 🙋 머리 줄은 **뺀다** (위 `_V7S_INVITE_OK` 주석 — 원고 일곱이 여기 걸렸다)
    for ln in body.splitlines():
        s = ln.strip()
        if not s or s.startswith(_V7S_HEADS[0]) or _V7S_INVITE_OK.search(s):
            continue
        for rx, why in _V6_BLAME:
            if rx.search(s):
                err.append(f"A32 {why} — 부모를 탓하지 않는다: {s[:28]!r}")
                break

    # ── A33. 해시태그·링크·제품 홍보 없이, 2,200자 안 ──
    tags = HASHTAG.findall(body)
    if tags:
        err.append(f"A33 해시태그가 {len(tags)}개 있다 — v7 캡션은 해시태그를 안 단다")
    if _V7S_URL.search(body):
        err.append("A33 링크가 있다 — 캡션에 링크를 안 넣는다")
    if _V6_PRODUCT.search(body):
        err.append("A33 제품 홍보가 있다 (절대룰 2) — 캡션 본문은 100% 가치·후킹이다")
    if len(body) >= _V7S_LEN_MAX:
        err.append(f"본문이 {len(body)}자다 — 인스타 캡션 상한 {_V7S_LEN_MAX}자를 넘으면 잘린다")
    elif not (_V7S_WARN_LO <= len(body) <= _V7S_WARN_HI):
        warn.append(f"본문이 {len(body)}자다 — 600~750자 안팎이 목표다 "
                    f"(사장님 원고 일곱은 592~710자 · 합격선은 아니다)")

    # ── A34. 캡션은 한 번에 읽힌다 ── (2026-10-06 · ADR-0655)
    #
    # 🔴 사장님 2026-10-06: 「바로 직관적으로 이해가 안 되게 글들이 써졌어. **뇌의 흐름
    #    거치지 않고 바로 이해가 되어야** 하는데」. 그날 캡션을 세 번 다시 썼는데 세 번 다
    #    «뜻이 틀려서»가 아니라 **읽는 데 품이 들어서** 반려됐다. 재는 것은 «맞나»가
    #    아니라 **«연산 횟수»**다.
    #
    # 🔴 실측 — 반려된 판의 한 문장:
    #      「이 나이 아이가 제일 힘들어하는 건 노는 시간이 끝나는 게 **아니라** 하던 것을
    #       멈추고 다음으로 넘어가는 순간이에요」 (63자)
    #    읽는 사람이 ①A 를 올리고 ②지우고 ③B 를 올린다. 거기에 한국어는 서술어가 **끝**에
    #    있어서 63자를 끝까지 가야 뜻이 잡힌다. 통과한 판은 평균 47자 → **22자**였다.
    #
    # 🔺 **경고다 — 하드로 안 심는다.** 자는 「깨지면 영상을 못 쓰는가」인데(REEL-MASTER §6)
    #    긴 문장이 섞인 캡션도 나간다. 그리고 이 레포는 **문장 꼴을 하드로 묶었다가 사장님
    #    원고를 반려한 적이 세 번 있다**(이 파일 머리 주석 · v6 · A23). 세는 것까지만 한다.
    # 🔺 **소급 없음** — 폴더 날짜가 기준일 뒤인 편만 본다
    #    (`new-rules-apply-forward-not-backward`).
    # 🔺 **꼬리 셋(💬 💾 ❤️)은 안 잰다** — 문구가 포맷으로 고정이라 편마다 같다.
    warn += _a34_reads_in_one_pass(body, folder)
    return err, warn


_A34_SINCE = "2026-10-06"          # 폴더 날짜가 이 날 이후인 편만 본다
_A34_LONG = 35                     # 한 문장 글자 수 — 넘으면 센다
_A34_SPLIT = re.compile(r"(?<=[.!?])\s+|\n")
_A34_SLUG_DATE = re.compile(r"(\d{4}-\d{2}-\d{2})")
# 🔴 «A 가 아니라 B» — 띄어쓰기가 있든 없든 잡는다. 읽는 사람이 A 를 지웠다 B 를 올린다.
_A34_NEGFIRST = re.compile(r"[이가은는]\s*아니라\s*\S")
# 🔴 가리키는 말 — 앞 문장으로 되돌아가 찾게 만든다.
_A34_PRONOUN = re.compile(r"(그게|그걸|그건|그것|이게|이걸|그렇게)")


def _a34_reads_in_one_pass(body: str, folder: str) -> list[str]:
    """A34 — 🙋 🧠 💡 세 칸이 «한 번에» 읽히나. 세기만 하고 막지 않는다."""
    m = _A34_SLUG_DATE.search(os.path.basename(os.path.normpath(folder or "")))
    if not m or m.group(1) < _A34_SINCE:
        return []
    lines, on = [], False
    for ln in body.splitlines():
        s = ln.strip()
        if s.startswith(_V7S_HEADS[3]):        # 💬 부터는 꼬리다
            break
        if s.startswith(_V7S_HEADS[0]):        # 🙋 부터가 본문이다
            on = True
            continue
        if on and s and not s[0] in (_V7S_HEADS[1], _V7S_HEADS[2]):
            lines.append(s)
    if not lines:
        return []
    sents = [t.strip() for t in _A34_SPLIT.split("\n".join(lines)) if t.strip()]
    if not sents:
        return []
    out: list[str] = []
    neg = [t for t in sents if _A34_NEGFIRST.search(t)]
    if neg:
        out.append(f"A34 «A 가 아니라 B» 가 {len(neg)}곳이다 — 읽는 사람이 A 를 올렸다 "
                   f"지우고 B 를 올린다. B 를 먼저 쓰고 «A 가 아니고요»를 뒤에 붙여라: "
                   f"{neg[0][:34]!r}")
    long = sorted((t for t in sents if len(t) > _A34_LONG), key=len, reverse=True)
    if long:
        out.append(f"A34 {_A34_LONG}자 넘는 문장이 {len(long)}개다 — 한국어는 서술어가 끝에 "
                   f"있어 길수록 끝까지 가야 뜻이 잡힌다. 끊어라({len(long[0])}자): "
                   f"{long[0][:34]!r}")
    pron = [t for t in sents if _A34_PRONOUN.search(t)]
    if pron:
        out.append(f"A34 가리키는 말이 {len(pron)}곳이다 — 앞 문장으로 되돌아가 찾게 만든다. "
                   f"가리키지 말고 그 말을 다시 써라: {pron[0][:34]!r}")
    avg = sum(len(t) for t in sents) / len(sents)
    if avg > 30:
        out.append(f"A34 평균 문장이 {avg:.0f}자다 — 통과한 판은 22자였다 (목표 25자 안팎)")
    return out


# ── A23·A24. 정보형 캡션 v7 — 🔴 **은퇴했다** (2026-10-02 · ADR-0604) ──
#
# 🔴 이 자는 **이미 나간 편**에만 쓴다. 2026-09-23 ~ 10-01 에 이 자로 열다섯 편을 썼고
#    그중 열셋이 나갔다 — 그 글을 소급해서 빨갛게 만들지 않는다. 새 캡션은 위 A29~A33 이다.
#    가르는 자는 **옛 정보형의 지문**(`_V7S_INFO_MARK`)이다.
#
# 🔴 사장님 지시 그대로: 「버퍼 업로드 시, 캡션을 **또 다른 하나의 컨텐츠**라고 생각하고
#    심리학적·뇌과학적으로 부모한테 정보를 줘야 해. **규칙은 단 하나야** — 캡션 시작할 때
#    EP 번호를 적어 둔다. 이모지를 다양하게 써서 잘 보이게 한다. 그 외로는 항상 다양하게
#    부모한테 도움되도록 작성하면 돼.」
#
# 🔴 **그래서 이 자는 둘만 본다.** v5·v6 의 자(훅 1~2줄 · 본문 100~500자 · 이모지 0~2개 ·
#    해시태그 다섯 개로 끝)를 여기 대면 **사장님 원고가 전부 반려된다** — 실측으로 EP.14
#    원고에 ❌ 셋이 붙었다(A22·A20 길이·A20 이모지). 이 검사기가 세 번 앓은 그 병이다
#    (파일 머리 주석): **게이트가 사장님 원고를 반려하면 틀린 건 게이트다.**
#    길이·문단 수·해시태그는 이제 사장님의 자유다 — 「그 외로는 항상 다양하게」가 그 뜻이다.
#
# 🔴 안 푸는 것: 절대룰 1(해요체) · 옛 간판 금지 · 가격 금지. 그건 캡션 규격이 아니라
#    **브랜드 규격**이라 형식이 바뀌어도 산다.
_V7_HEAD = re.compile(r"^\s*\[\s*EP\.\s*\d+\s*\]")
_V7_EMOJI_MIN = 3          # 「다양하게」의 기계 값 — **서로 다른** 이모지 개수


def caption_is_v7(text: str) -> bool:
    """이 캡션을 v7 자로 재는가 — **머리가 `[EP.NN]` 이면** 그렇다.

    🔴 날짜가 아니라 **원고 자신**으로 가른다. v5·v6 은 편 날짜로 갈랐는데, 그러면
       「오늘부터」를 어딘가에 또 적어야 하고 재고 편을 소급으로 건드리게 된다.
       사장님이 준 규칙이 「머리에 EP 번호」라 그 자체가 판별자다 — 자를 두 곳에 안 둔다.
    """
    return bool(_V7_HEAD.match((text or "").lstrip()))


def check_caption_v7(text: str, folder: str) -> tuple[list[str], list[str]]:
    """v7 정보형 캡션 — 규칙 A23·A24 + 브랜드 규격."""
    err: list[str] = []
    warn: list[str] = []
    body = (text or "").strip()
    if not body:
        return (["caption.txt 가 비었다"], [])
    if HAPNIDA.search(body):
        err.append("절대룰 1 — 합니다체가 섞였다")
    if _OLD_SIGN.search(body):
        err.append("옛 간판 두 줄이 남아 있다 — v7 캡션은 간판을 안 단다")
    if re.search(r"\d[\d,]*\s*원", body):
        err.append("절대룰 5 — 가격이 적혔다")
    # ── A23. 머리에 EP 번호 ── (사장님 규칙 ①)
    if not _V7_HEAD.match(body):
        err.append("A23 캡션은 «[EP.NN]» 으로 시작한다 (사장님 확정 2026-09-23)")
    # ── A24. 이모지를 다양하게 ── (사장님 규칙 ②)
    _emo = EMOJI.findall(body)
    if len(set(_emo)) < _V7_EMOJI_MIN:
        err.append(f"A24 이모지가 {len(set(_emo))}종이다 — 서로 다른 것으로 "
                   f"{_V7_EMOJI_MIN}종 이상 써서 눈에 띄게 한다")
    # 🔺 길이는 **안 막는다** — 「또 하나의 컨텐츠」라 길어야 한다. 다만 인스타 상한(2200자)은
    #    플랫폼의 값이라 그건 말한다(넘으면 잘려 나간다).
    if len(body) > 2200:
        err.append(f"본문이 {len(body)}자다 — 인스타 캡션 상한 2200자를 넘으면 잘린다")
    elif len(body) < 300:
        warn.append(f"본문이 {len(body)}자다 — 정보형 캡션치고 짧다 (사장님 원고는 1300자 안팎)")
    return err, warn


def caption_is_v6(folder: str, text: str) -> bool:
    """이 캡션을 v6 자로 재는가 — 날짜가 지났고, 옛 간판이 **없을** 때."""
    d = _ep_date(folder or "")
    if not d or d < CAPTION_V6_SINCE:
        return False
    return not _OLD_SIGN.search(text or "")


def _v6_hi_line(folder: str) -> str:
    """연구 카드의 «그래서 할 말» — `research.steps` 중 `hi` 가 참인 칸 (A18 의 답)."""
    sb = os.path.join(folder or "", "storyboard.json")
    if not os.path.exists(sb):
        return ""
    try:
        m = (json.load(open(sb, encoding="utf-8")) or {}).get("meta") or {}
    except (OSError, ValueError):
        return ""
    for st in ((m.get("research") or {}).get("steps") or []):
        if st.get("hi"):
            return str(st.get("t") or "")
    return ""


def _norm_quote(s: str) -> str:
    """따옴표·끝 문장부호·공백을 벗긴 알맹이 — A18 비교용.

    🔴 **끝 문장부호를 벗기는 이유**: 사장님 원고 「오분만 ③」이 카드의 `"이 노래 끝나면"`
       을 `"이 노래 끝나면."` 으로 (마침표를 따옴표 안에) 썼다. 글자 그대로를 요구하면
       **사장님 원고가 반려된다** — 그건 게이트가 틀린 것이다(ADR-0061).
    """
    s = re.sub(r"[\"“”«»「」'‘’]", "", str(s or ""))
    return re.sub(r"\s+", "", s).rstrip(".!?。")


# ── v6 출처 대조 — R3 의 **둘째 강제 자리** ── (2026-09-21 · ADR-0470)
# 🔴 왜 따로 있나: `check_caption_research` 는 v6 캡션을 **한 줄도 안 본다.**
#    막힌 곳이 셋이었고 셋 다 조용했다(CLAUDE.md §9 의 «안 터지고 조용히 틀리는» 자리):
#      ① `_v4()` 가 2026-09-01 이후 편을 전부 True 로 잡아 A25 에서 early return 한다.
#         (v4·v5 는 캡션이 연구를 안 져서 옳았다 — v6 이 되살렸는데 이 문이 그대로 있었다)
#      ② `CITE_RE` 는 괄호 인용 `(저자, 저널, 연도)` 만 본다. v6 의 출처는 「📎 …」 꼴이라
#         **애초에 «인용이 없다»로 읽힌다.**
#      ③ `has_rcard` 면 통째로 건너뛴다 — 「화면이 지면 캡션에 또 안 쓴다」(ADR-0087 §2).
#         v4·v5 에선 참이었다. **v6 은 캡션도 연구를 진다.**
#    실측(2026-09-21): 예약 릴스 9편 중 **8편이 rcard 를 갖고 있고, 그 8편의 캡션 인용을
#    아무도 원장과 대조하지 않았다.** 절대룰 7 이 걸린 자리가 통째로 비어 있었다.
#
# 🔴 **원장 대조는 «첫 저자의 성» 하나로 한다.** 캡션은 「Anderson et al.」 인데 원장은
#    「Anderson DR, Choi HP, Lorch EP」 다 — 문자열을 통째로 맞추려 하면 **멀쩡한 9편 중
#    5편이 반려된다**(실측). 원장 문구와 캡션 문구는 같을 필요가 없고, 같기를 요구하면
#    둘이 붙어버린다(`check_caption_research` 의 R3 주석이 같은 말을 한다).
CITE_V6 = re.compile(r"^[ \t]*\U0001F4CE[ \t]*(\S.*)$", re.M)


def _cite_surname(s: str) -> str:
    """인용 문자열 → **첫 저자의 성** 하나. 「Anderson et al.」·「Evans & Saint-Aubin」 둘 다."""
    who = re.split(r"[,(·]", str(s or ""))[0]
    who = re.sub(r"\bet\s+al\.?", " ", who)
    who = re.split(r"&", who)[0].strip()
    return who.split()[0].strip(".") if who.split() else ""


def check_caption_cite_v6(text: str, folder: str) -> tuple[list[str], list[str]]:
    """v6 캡션의 「📎 저자, 저널, 연도」가 **원장에 있는 연구**를 가리키는가 (절대룰 7)."""
    err: list[str] = []
    warn: list[str] = []
    m = CITE_V6.search(text or "")
    if not m:
        # 🔴 **여기서 «인용이 없다»를 실패로 걸지 않는다.** A16 이 이미 경고로 든다.
        #    그리고 사장님 원고(잠만자잖아)가 **일부러** 연구 줄을 뺐다 — 카드와 내레이션이
        #    엇갈려서다. 하드로 걸면 규격을 준 사람의 원고가 반려된다(ADR-0061).
        return (err, warn)
    who = _cite_surname(m.group(1))
    if not who:
        err.append(f"A26 출처 줄에서 저자를 못 읽었다: {m.group(1)[:50]!r} — "
                   f"「📎 저자, 저널, 연도」 꼴이다")
        return (err, warn)

    sb = os.path.join(folder or "", "storyboard.json")
    led = "docs/EXTERNAL-FACTS.md"
    if os.path.exists(sb):
        try:
            _m = (json.load(open(sb, encoding="utf-8")) or {}).get("meta") or {}
        except (OSError, ValueError):
            _m = {}
        led = ((_m.get("captionResearch") or {}).get("ledger")) or led
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    led_p = led if os.path.isabs(led) else os.path.join(root, led)
    try:
        txt = open(led_p, encoding="utf-8").read()
    except OSError:
        err.append(f"A27 원장을 못 읽었다: {led} — 출처 없는 연구는 절대룰 7 위반이다")
        return (err, warn)
    if who not in txt:
        err.append(f"A27 캡션이 인용한 «{who}» 가 {led} 에 없다 — 원장에 먼저 적는다 "
                   f"(절차·수치·확인일·못 본 것). 출처 없는 연구는 절대룰 7 위반이다")
    return (err, warn)


def check_caption_v6(text: str, folder: str) -> tuple[list[str], list[str]]:
    """v6 캡션 — 규칙 A13~A22. 답안지는 `tests/fixtures/caption/*v6*` 아홉 개다."""
    err: list[str] = []
    warn: list[str] = []
    body_all = (text or "").strip()
    if not body_all:
        return (["caption.txt 가 비었다"], [])
    if HAPNIDA.search(body_all):
        err.append("절대룰 1 — 합니다체가 섞였다")
    # 🔴 둘째 방어선이다 — 간판이 있으면 `caption_is_v6` 가 이미 v5 로 보내므로 평소엔
    #    여기 안 온다. 이 함수를 직접 부르는 자리(생성기 자가검사·시험)를 위해 남긴다.
    if _OLD_SIGN.search(body_all):
        err.append("v5 간판(서명) 블록이 남아 있다 — v6 캡션에는 간판이 없다")

    blocks = [b.strip() for b in re.split(r"\n\s*\n", body_all) if b.strip()]

    # ── A13. 구조 — 덩어리 3~7개 · 끝은 해시태그 한 줄 ── (2026-09-21)
    if not 3 <= len(blocks) <= 7:
        err.append(f"A13 캡션은 덩어리 3~7개다 (지금 {len(blocks)}개) — "
                   f"훅 → 속마음 → 연구 → 오늘의 한마디 → CTA·출처·해시태그")
        return (err, warn)
    hook, tags = blocks[0], blocks[-1]
    body = "\n".join(blocks[:-1])

    # 🔴 생성기(`make-caption.build_v6`)가 깐 **자리표시자가 남아 있으면 실패다.**
    #    없으면 `cross_check` 가 「B3 중복」이라는 **엉뚱한 이름으로** 걸어 준다 — 두 편의
    #    뼈대에 같은 자리표시자가 있으니 중복으로 보이는 것이다(실측). 규칙이 제 이름으로
    #    걸려야 사람이 무엇을 고칠지 안다.
    # 🔴 회차표(`[EP.14]`)는 자리표시자가 아니다 — 생성기가 훅 맨 앞에 붙이는 **완성된 값**이다
    #    (2026-09-22 사장님 지시). 모양이 같아서 이 정규식에 걸렸고, 그러면 규칙이
    #    「채우세요」라고 하는데 이미 채워져 있다 — 사람이 지우면 회차가 사라진다.
    ph = [x for x in re.findall(r"\[[^\]]{4,}\]", body)
          if not re.fullmatch(r"\[EP\.\s*\d+\]", x)]
    if ph:
        err.append(f"A13 뼈대의 자리표시자가 남아 있다 — {ph[0]} · 사람이 채우는 칸이다")

    # ── A22. 해시태그 — 맨 끝 한 줄 · 정확히 5개 · #속마음극장 ── (2026-09-21)
    tg = tags.split()
    if "\n" in tags or not tg or any(not t.startswith("#") for t in tg):
        err.append("A22 마지막 덩어리는 해시태그 한 줄이다 (전부 «#» 로 시작)")
    else:
        if len(tg) != _V6_TAGS_N:
            err.append(f"A22 해시태그는 {_V6_TAGS_N}개다 (지금 {len(tg)}개)")
        _want_tag = _fixed_tag(folder)
        if _want_tag not in tg:
            err.append(f"A22 «{_want_tag}» 이 없다 — 고정 태그 1개 + 주제·일반 4개"
                       + ("  (2026-10-12 부터 시리즈 이름이 «속마음 동화»다 · ADR-0531)"
                          if _want_tag == _V6_TAG_FIXED_NEW else ""))
    if HASHTAG.findall(body):
        err.append("A22 해시태그가 본문에 있다 — 맨 끝 한 줄이다")

    # ── A14. 훅 — 1~2줄 · 첫 줄 30자 이하 ── (2026-09-21)
    hl = [l for l in hook.splitlines() if l.strip()]
    if len(hl) > 2:
        warn.append(f"A14 훅은 1~2줄이다 (지금 {len(hl)}줄) — 첫 줄에서 멈추게 하는 자리다")
    if len(hl[0]) > 30:
        warn.append(f"A14 첫 줄이 {len(hl[0])}자다 — 25자 안팎으로 접는다 "
                    f"(인스타는 «더 보기» 위에 두 줄만 보여준다)")

    # ── A15. 아이 속마음 — 따옴표 대사가 최소 1개 ── (2026-09-21)
    if not QUOTED.search(body):
        warn.append("A15 아이 속마음을 따옴표 한 줄로 넣는다 — 영상의 그 대사다")

    # ── A18. 오늘의 한마디 — 카드의 «그래서 할 말» 그대로 ── (2026-09-21)
    hi = _v6_hi_line(folder)
    if hi and _norm_quote(hi) not in _norm_quote(body):
        err.append(f"A18 «오늘의 한마디»가 연구 카드와 다르다 — 카드의 «그래서 할 말» 은 "
                   f"{hi.strip()} 다. 캡션은 이 말을 **글자 그대로** 따옴표로 쓴다")

    # ── A17. 과장·일반화 금지 ── (2026-09-21)
    for rx, why in _V6_OVERCLAIM:
        if rx.search(body):
            err.append(f"A17 {why} — 카드에 적힌 숫자·나이·대상·결과만 쓴다")
    # ── A19. 부모를 탓하지 않는다 ── (2026-09-21)
    for rx, why in _V6_BLAME:
        if rx.search(body):
            err.append(f"A19 {why} — 아이도 부모도 나쁘지 않다는 자리를 지킨다")

    # ── A21. CTA 최대 1개 · 제품 홍보 금지 ── (2026-09-21)
    hits = [n for rx, n in _V6_CTA if rx.search(body)]
    if len(hits) > 1:
        err.append(f"A21 CTA 는 하나다 — 지금 {len(hits)}개다 ({' · '.join(hits)}). "
                   f"저장·공유·댓글 중 하나만 고른다")
    if _V6_PRODUCT.search(body):
        err.append("A21 절대룰 2 — 캡션 본문에 제품·브랜드를 말하지 않는다")

    # ── A20. 길이·이모지 ── (2026-09-21)
    n = len(body)
    if not 100 <= n <= 500:
        err.append(f"A20 본문이 {n}자다 — 100~500자 밖이다 (목표 250~400)")
    elif not 250 <= n <= 400:
        warn.append(f"A20 본문이 {n}자다 — 목표는 250~400자다 "
                    f"(사장님 원고 아홉은 111~269자라 «합격선»이 아니라 목표로 둔다)")
    emo = len(_EMOJI.findall(body_all))
    if emo > 2:
        err.append(f"A20 이모지가 {emo}개다 — 0~2개다")

    # ── A16. 연구 한두 줄 ── (2026-09-21)
    src = [l for l in body.splitlines() if l.strip().startswith("\U0001F4CE")]
    if src and not re.search(r",\s*\d{4}\s*$", src[0].strip()):
        warn.append(f"A16 출처 줄은 「📎 저자, 저널, 연도」 한 줄이다 — 지금: {src[0].strip()[:50]!r}")
    if not re.search(r"\d", body):
        warn.append("A16 연구 줄이 안 보인다 — 나이·인원·결과 중 잰 것을 한두 줄로 넣는다")
    return (err, warn)


CAPTION_V5_SINCE = date(2026, 9, 13)
V5_SIG1 = "🎬 Little Tale (@littletale.kids) | 속마음 극장"
V5_SIG2 = "아이의 속마음을 들려주는 공간"

# 🔴 **간판 둘째 줄이 배우 이름을 진다** (2026-09-20 사장님 지시 · ADR-0442).
#    실측이 이 줄을 만들었다: 캡션 **47개 중 밀리라는 이름이 0개**, 화면(대사·제목·커버)은
#    40편 중 3편. 밀리는 `cuts[].face` 로 **181회** 연기 지시를 받는데 **부모 쪽에는 이름이
#    없다.** 부를 이름이 없으면 애착이 붙을 자리가 없다(`SCORECARD` **T6** 이 이미 그
#    가설을 세워 두고 표본 0 으로 기다리고 있었다).
#    🔴 **ADR-0157 D4 를 갈음하지 않는다.** 그 결정이 막은 것은 「간판을 밀리 **1인칭**으로
#    쓰는 것」이고(「바이오를 다섯 살 1인칭으로 쓰면 부모가 읽을 문장이 안 된다」), 이 줄은
#    밀리를 **3인칭으로 소개**한다. 간판의 화자는 여전히 브랜드다 — 밀리가 말하지 않는다.
#    나이(여섯 살)는 `scene-prompt.py` 의 영문 서명(`a 6-year-old girl`)과 같은 값이다.
V5_SIG2_MILLI = "여섯 살 밀리의 속마음을 들려주는 공간"
SIG2_MILLI_SINCE = date(2026, 9, 21)     # 이 날짜 편부터 새 줄이 «맞는» 줄이다
# 🔴 **전환 창** — 이미 폴더가 있는 편은 옛 줄로도 통과한다. 그중 셋(09-24·09-25·09-29)은
#    **이미 게시됐고**, 폴더 날짜는 Buffer 슬롯이라 «나갔는지»를 말해 주지 않는다. 창이
#    없으면 나간 편을 다시 구울 때 게이트가 캡션을 바꾸라고 요구한다 —
#    ADR-0439 가 밟은 「이미 나간 편은 만지지 않는다」 함정이 캡션 쪽에 그대로 있다.
SIG2_LEGACY_UNTIL = date(2026, 9, 29)


# 🔴 **시리즈가 둘이 됐다** (2026-09-21 사장님 지시 — 「항상 저렇게 나오도록」).
#    「육아 미스터리 WHY?」는 릴스가 아니라 카드뉴스 정보성 트랙이라 간판이 다르다.
#    🔴 **판정은 `series.txt` 한 줄이 가른다. 없으면 «속마음 극장»이다** —
#    그래야 기존 릴스 편 47개의 판정이 **한 글자도 안 바뀐다**(사장님: 「릴스 캡션은
#    스타일 유지해」). 새 시리즈를 열 때 여기에 두 줄을 추가하고 편 폴더에 series.txt 를 둔다.
SERIES_SIG = {
    "why": ("🔍 Little Tale (@littletale.kids) | 육아 미스터리 WHY?",
            "육아 속설, 연구로 확인해요."),
}


def _series_of(folder: str) -> str:
    """편 폴더의 series.txt 한 줄 (없으면 빈 문자열 = 속마음 극장)."""
    try:
        with open(os.path.join(folder or "", "series.txt"), encoding="utf-8") as f:
            return f.read().strip().lower()
    except OSError:
        return ""


def _sig2_allowed(folder: str) -> list[str]:
    """이 편의 캡션 간판 둘째 줄로 허용되는 문장들 (첫 번째가 «권장»)."""
    d = _ep_date(folder or "")
    if not d or d < SIG2_MILLI_SINCE:
        return [V5_SIG2]
    if d <= SIG2_LEGACY_UNTIL:
        return [V5_SIG2_MILLI, V5_SIG2]      # 전환 창 — 둘 다 통과
    return [V5_SIG2_MILLI]


def caption_is_v5(folder: str) -> bool:
    d = _ep_date(folder or "")
    return bool(d and d >= CAPTION_V5_SINCE)


def _flat_quote(s: str) -> str:
    """coverQuote → 캡션 첫 줄. `//` 는 공백, 마크업은 벗긴다.

    🔴 **따옴표는 «이어 붙인 뒤»가 아니라 «조각마다» 벗긴다** (2026-09-19 실측).
       옛 판은 `//` 로 나눈 조각을 먼저 잇고 그 결과에 `.strip('"')` 를 걸었다. 그래서
       대사 두 개를 대구로 놓은 제목이 **가운데 따옴표만 남기고 깨졌다**:
         `"오늘 뭐 했어?"//"몰라"` → `오늘 뭐 했어?" "몰라`
       팔로우 1위 편(몰라만해)의 캡션 첫 줄이 **그 상태로 게시됐다.**
       🔴 그런데 아무도 못 봤다 — `make-caption.py` 가 **이 함수로 캡션을 만들고**
       `check-comment.py` 가 **같은 함수로 «정답»을 만들어** 비교하니 늘 같았다.
       생성기와 검사기가 같은 자를 쓰면 검사기는 자기 자신을 검사한다
       (CLAUDE.md §커밋 위생 11 의 «헛도는 게이트»). 대사 두 개 대구는 실측 1위
       문형이라 재발이 보장돼 있었다.
    """
    out = str(s or "")
    for a in ("[[", "]]", "=="):
        out = out.replace(a, "")
    parts = [x.strip().strip('"\u201c\u201d') for x in out.split("//")]
    return " ".join(x for x in parts if x).strip()


def check_caption_v5(text: str, folder: str) -> tuple[list[str], list[str]]:
    """v5 캡션 — 훅 한 줄 + 구분선 + 간판 두 줄 + 해시태그. 그 밖은 없다."""
    err: list[str] = []
    warn: list[str] = []
    # 🔴 **생성기와 같은 함수로 «정답»을 만들어 비교하면 검사기는 자기를 검사한다**
    #    (2026-09-19 실측 — `_flat_quote` 버그가 그렇게 넉 달 살았다). 그래서 함수를
    #    거치지 않고 **결과를 직접** 본다: 첫 줄에 마크업 잔재가 남으면 실패다.
    _first = (text or "").strip().splitlines()[0] if (text or "").strip() else ""
    for _bad, _why in (('"', "따옴표"), ("“", "따옴표"), ("”", "따옴표"),
                       ("//", "줄바꿈 마크업"), ("==", "강조 마크업"), ("[[", "치환 마크업")):
        if _bad in _first:
            err.append(f"V7 첫 줄에 {_why}가 남아 있다: {_first[:40]!r} — coverQuote 평탄화가 샜다")
            break
    body = (text or "").strip()
    if not body:
        return (["caption.txt 가 비었다"], [])
    if HAPNIDA.search(body):
        err.append("절대룰 1 — 합니다체가 섞였다")

    blocks = [b.strip() for b in re.split(r"\n\s*\n", body) if b.strip()]
    if len(blocks) != 3:
        err.append(f"V1 캡션은 **덩어리 셋**이다 — 훅 한 줄 · 간판 · 해시태그 (지금 {len(blocks)}개). "
                   f"질문·팔로우 유도·제품 줄은 v5 에서 빠졌다")
        return (err, warn)

    hook, sig, tags = blocks
    if "\n" in hook:
        err.append("V2 첫 덩어리는 **한 줄**이다 — 훅을 여러 줄로 쪼개지 않는다")
    # 🔴 「육아 미스터리 WHY?」는 훅 앞에 **판정 꼬리표**를 단다 (「[진실 vs. 거짓] …」).
    #    막으려던 건 v2 부름표 «[같이 이야기해요 💬]» 지 대괄호 자체가 아니다.
    _ser = _series_of(folder)
    if (hook.startswith("[") and _ser not in SERIES_SIG) or "💬" in hook:
        err.append("V2 부름표 «[같이 이야기해요 💬]» 는 v5 에서 빠졌다 — 훅만 남긴다")

    # V3 — 첫 줄이 영상의 훅과 같은 말인가 (대본이 있을 때만)
    sb = os.path.join(folder or "", "storyboard.json")
    if os.path.exists(sb):
        try:
            m = (json.load(open(sb, encoding="utf-8")) or {}).get("meta") or {}
        except (OSError, ValueError):
            m = {}
        want = _flat_quote(m.get("coverQuote"))
        if want and _norm_sp(hook) != _norm_sp(want):
            warn.append(f"V3 첫 줄이 영상 훅과 다르다 — 캡션 「{hook}」 ↔ coverQuote 「{want}」. "
                        f"사장님이 손으로 다듬은 것이면 그대로 두고, 아니면 훅을 그대로 쓴다")

    # V4 — 간판 두 줄은 글자까지 같아야 한다
    sig_lines = [l.strip() for l in sig.split("\n") if l.strip()]
    if sig_lines[:1] != ["—"]:
        err.append("V4 둘째 덩어리는 «—» 로 연다")
    elif _ser in SERIES_SIG:
        want = list(SERIES_SIG[_ser])
        if sig_lines[1:] != want:
            err.append("V4 간판 두 줄이 다르다 — 이대로여야 한다:\n"
                       f"      {want[0]}\n      {want[1]}")
    elif not any(sig_lines[1:] == [V5_SIG1, s2] for s2 in _sig2_allowed(folder)):
        want2 = _sig2_allowed(folder)[0]
        err.append("V4 간판 두 줄이 다르다 — 이대로여야 한다:\n"
                   f"      {V5_SIG1}\n      {want2}")

    # V5 — 해시태그 3~5개 · 한 줄
    tg = tags.split()
    if "\n" in tags or not tg or any(not t.startswith("#") for t in tg):
        err.append("V5 마지막 덩어리는 해시태그 한 줄이다 (전부 «#» 로 시작)")
    elif not 3 <= len(tg) <= 5:
        err.append(f"V5 해시태그는 3~5개다 (지금 {len(tg)}개)")

    # V6 — v4 에서 걷어낸 것이 되살아나지 않았나
    for bad, why in (("팔로우", "팔로우 유도 줄은 v5 에서 빠졌다"),
                     ("프로필 링크", "제품 줄(cta.soft)은 v5 에서 빠졌다"),
                     ("동화를 읽는 아이", "제품 줄(cta.soft)은 v5 에서 빠졌다")):
        if bad in body:
            err.append(f"V6 «{bad}» — {why}")
    return (err, warn)


def _norm_sp(s: str) -> str:
    return re.sub(r"\s+", "", str(s or ""))


def check_caption(text: str, kind: str, name: str = "",
                  has_comment: bool = False, script: str = "",
                  LC=None, folder: str = "") -> tuple[list[str], list[str]]:
    """캡션 규격.

    `has_comment` = 이 편에 첫 댓글이 «아직» 있는가 — ADR-0087 이후 편은 없고,
    그때 고백을 지는 건 캡션이다.
    `script` = 이 편의 대본 — A7 이 «캡션에만 있는 연구»를 잡는 먹이다 (ADR-0093).
    `LC` = 이 편의 언어 표(`_locale_ko`/`_locale_en`, T8) — 기본은 ko(회귀 0).
    어투 규격도 여기서 갈린다 (ko = 절대룰 1 해요체 · en = `docs/EN-VOICE.md`, T9).
    """
    LC = LC or _LC_KO
    # 🔴 함수 첫머리에서 정한다 — A3·A8·이모지 상한이 A2 보다 **앞에서** 이걸 본다.
    #    A2 옆에 두었다가 UnboundLocalError 를 냈다 (2026-09-04 실측).
    BRIEF = _is_brief(folder)
    err: list[str] = []
    warn: list[str] = []
    body = text.strip()
    if not body:
        return (["caption.txt 가 비었다"], [])

    if HAPNIDA.search(body):
        err.append("절대룰 1 — 합니다체가 섞였다")
    # 🔴 영문 편의 어투는 여기서 선다 (T9 · docs/EN-VOICE.md). 한국어는 위 줄이 이미 봤다.
    err += _style_errs(body, LC)

    # 정체성·CTA 앞의 «훅부» 만 본다 (구분자 —)
    parts = SEPARATOR.split(body, maxsplit=1)
    hook = parts[0].strip()
    tail = parts[1] if len(parts) > 1 else ""
    paras = [x for x in re.split(r"\n\s*\n", hook) if x.strip()]

    # B7 — ADR-0031 이후 편은 해시태그가 여기 있어야 한다. 여태 캡션 쪽은 아무 검사도
    # 없어서, 첫 댓글에서 빼면 **어디에도 없는** 편이 조용히 통과했다.
    ctags = HASHTAG.findall(body)
    if _tags_in_caption(name):
        if not (3 <= len(ctags) <= 5):
            err.append(f"B7 캡션 해시태그가 {len(ctags)}개 — 맨 끝에 3~5개다 (ADR-0031)")
        if ctags and ctags[0] in hook:
            err.append("B7 해시태그가 훅부에 있다 — 구분선 아래 맨 끝 한 줄이다")

    if not any(w in hook for w in LC.READER_ADDRESS) and not ADDRESS_RE.search(hook):
        # 🔴 카드뉴스는 질문이 훅부의 착지라 호명이 없으면 허공에 던지는 게 된다 → 실패.
        #    릴스는 훅부가 상황·아이 머릿속·선택지까지 지고 있어 호명 없이도 대상이 선다
        #    (사용자 최종본 미워 편이 그렇다) → 경고.
        # 🔴 브리프는 A12 가 대신 진다 (ADR-0280) — 호명 대신 «마지막 덩어리가
        #    독자에게 말하는가»로 본다. 요약 블록에 「부모님들은」을 끼우면 문장이
        #    설명에서 호객으로 꺾인다. 의도(허공에 안 던진다)는 아래에서 지킨다.
        if not BRIEF:
            (err if kind == "cardnews" else warn).append(
                "A3 독자 호명이 없다 — 「여러분은」·「부모님들은」. 허공에 던지면 "
                "아무도 자기 얘기로 안 읽는다")

    first = hook.splitlines()[0] if hook.splitlines() else ""
    if len(first) < 12:
        warn.append(f"A1 첫 줄이 {len(first)}자 — 압축 헤드라인체일 수 있다. "
                    f"주어·연결어가 살아 있는지 본다")

    # ── A2 · 훅부는 «고백»이다 — 줄 수로 세지 않는다 (2026-08-27 · ADR-0087) ────────
    # 🔴 옛 A2 는 「카드뉴스 훅부는 질문 1줄」이었다(2026-08-20 확정). ADR-0087 이 첫 댓글을
    #    폐지하면서 7층 고백이 **캡션 안으로 들어왔는데** 그 줄 수 규칙이 카드뉴스에만 남아,
    #    **사용자가 Buffer 에 직접 쓴 원고를 반려했다.**
    #    실측(2026-08-27): 내사람 카드뉴스 = post 6a8f0c3633bdae0f299c5d25 ·
    #    ImageAsset 8개 · firstComment **빈칸** · 캡션 802바이트(장면 고백 → 실토 → 질문 →
    #    서명). ADR-0087 의 근거표가 릴스 두 편만 실어서 카드뉴스 칸이 안 지워진 것이다.
    #    🔴 게이트가 사용자 확정본을 떨어뜨리면 틀린 건 게이트다 (ADR-0061 · `user-rewrite-is-the-spec`).
    #
    # 🔴 **그냥 지우지 않는다.** 줄 수 대신 «고백이 실제로 있는가»를 본다 — 첫 댓글이 사라진
    #    편에서 캡션마저 질문 한 줄이면 7층이 통째로 증발하는데, 검사기는 «실패»가 아니라
    #    **헛돈다**. CLAUDE.md §9 가 세 번 겪은 «조용히 죽는 게이트»가 정확히 이 모양이다.
    #
    # ── 🔴 2026-09-01 · ADR-0162 — **위 문단의 전제가 사용자 확정으로 뒤집혔다** ────────
    #    위 경고를 지우지 않는 이유: **그때는 옳았다.** 2026-08-27 에는 «7층 고백이 어딘가에
    #    있어야 한다»가 참이었고, 첫 댓글이 폐지된 직후라 그 «어딘가»가 캡션밖에 없었다.
    #    지금 틀린 건 그 다음 칸이다 — 고백이 갈 곳은 캡션 말고 **영상**이 있었다.
    #
    #    무엇이 바뀌었나 (실측 · 2026-09-01):
    #      · 첫 v3 편 — 조회 **N** · 댓글 **N** · 팔로우 **N**. 캡션은 규격대로 250자였다
    #      · 인스타는 «더 보기» 위에 **두 줄**만 보여준다. v3 골격에서 질문은 **네 번째**
    #        덩어리라 그 자리에 장면 고백이 서고 **질문은 접힌 아래**에 있었다
    #      · 즉 7층이 «증발»한 게 아니라 **아무도 그 아래까지 안 갔다.** 위 문단은 «층이
    #        존재하는가»를 걱정했는데 실제 병은 «층이 읽히는가»였다
    #    사용자 확정: *「캡션 v4는 한덩어리로 수정할꺼야 … 이렇게 질문만 넣는거야」*
    #
    # 🔴 그래서 **하한이 상한으로 뒤집힌다.** v4 편에서 덩어리가 둘 이상이면 질문이 첫
    #    두 줄 밖으로 밀려난 것이고, 그게 v3 가 실패한 바로 그 모양이다.
    # 🔴 **경고가 아니라 실패로 잡는다.** 근거 셋:
    #      ① 이 레포에서 «규칙만 있고 기계가 없던» 규칙은 살아남지 못했다 — A6 는 규칙이
    #         선 지 **이틀 만에 예약 14편 중 12편에서 사라졌다**(CLAUDE.md §6). 그리고
    #         v4 로 되돌아가려는 힘이 특히 세다: 작가·SKILL·문서가 전부 v2·v3 골격을
    #         5일간 배웠고, `make-caption.py` 도 그 골격을 만들고 있었다
    #      ② 재는 게 **순수한 형태**다 — 빈 줄로 나뉜 덩어리 수. 뜻을 해석하지 않으므로
    #         「못 재는 건 안 잰다」에 걸리지 않는다
    #      ③ 값이 싸다 — 게시 **전에** 걸리고, 고치는 건 문단을 지우는 일이다. 반대로
    #         놓치면 편 하나가 통째로 나가고 되돌릴 수 없다(P8)
    #    🔴 되돌리는 조건도 적어 둔다: **사용자가 손으로 쓴 v4 편을 이 줄이 반려하면
    #    틀린 건 게이트다**(ADR-0061 · `user-rewrite-is-the-spec`). 그때는 상한을 warn 으로
    #    내리는 게 아니라 **골격을 사용자 원고에 맞춘다** — 그게 이 파일의 이력 전체다.
    if _tags_in_caption(name):
      if BRIEF:
        # ── A12 · 브리프 캡션 = 요약 블록 (ADR-0280) ──────────────────────
        # 카드뉴스를 «줄여 읽는» 자리다. 지키는 것은 셋이다:
        #   ① 덩어리 2~5 — 하나면 요약이 아니고, 여섯이면 «더 보기»가 다 먹는다
        #   ② 덩어리마다 이모지로 연다 — 훑는 눈이 칸을 세게 하는 장치다
        #   ③ 서명 블록은 그대로 (아래 공통 검사가 본다)
        if not (2 <= len(paras) <= 5):
            err.append(f"A12 브리프 캡션 훅부가 {len(paras)}덩어리 — 2~5개다 "
                       f"(ADR-0280). 하나면 요약이 아니고, 여섯이면 «더 보기» 위 "
                       f"두 줄에 첫 덩어리만 남아 나머지가 안 보인다")
        _no_emoji = [i + 1 for i, pg in enumerate(paras)
                     if not re.match(r"^\s*[\U0001F300-\U0001FAFF\u2600-\u27BF]", pg)]
        if _no_emoji:
            err.append(f"A12 브리프 캡션 {_no_emoji} 번째 덩어리가 이모지로 안 연다 "
                       f"— 훑는 눈이 칸을 세는 장치다 (ADR-0280)")
        # ④ 마지막 덩어리는 **독자에게** 말한다 — A3(호명)의 의도를 여기서 진다.
        #    요약만 넷 쌓고 끝나면 «남의 뉴스»로 읽힌다.
        if paras and not re.search(r"(세요|보세요|봐요|해요\.?$|물어봐)", paras[-1]):
            err.append("A12 브리프 캡션 마지막 덩어리가 독자에게 말하지 않는다 "
                       "— 요약만 쌓고 끝나면 «남의 뉴스»가 된다. 오늘 저녁에 "
                       "할 수 있는 한 마디로 닫는다 (ADR-0280)")
      else:
        if _v4(name):
            if len(paras) > 1:
                err.append(
                    f"A2 캡션 훅부가 {len(paras)}덩어리 — v4 캡션은 **질문 한 줄**이다 "
                    f"(ADR-0162). 인스타는 «더 보기» 위에 두 줄만 보여준다: 앞에 장면·실토·"
                    f"연구를 세우면 질문이 접힌 아래로 밀려서 답할 자리가 안 보인다. "
                    f"고백은 영상이 진다 — 캡션에서는 뺀다")
        elif not has_comment and len(paras) < 2:
            err.append(
                f"A2 캡션 훅부가 {len(paras)}덩어리 — 첫 댓글이 폐지됐으니(ADR-0087) "
                f"고백은 캡션이 진다. «장면 → 실토 → (연구) → 질문»을 빈 줄로 나눠 놓는다")

        # 물음표 — 「묻는」 것만 센다 (따옴표 안의 인용은 장면이다)
        # 🔴 2026-08-31 (ADR-0144): 착지가 **단일 열린 질문**이 되면서 1~2개 → 1개다.
        #    옛 편·날짜 없는 표본은 그대로 1~2개로 본다 (소급 면제).
        n_ask = _asking_marks(hook)
        cap_ask = 1 if _q_required(name) else 2
        if n_ask == 0:
            err.append("A2 캡션이 질문으로 착지하지 않는다 — 훅부는 "
                       "「부모님들은 ~ 어떻게 하세요?」로 닫는다")
        elif n_ask > cap_ask:
            # 🔴 설명 절을 `cap_ask` 에 안 맞추면 자기모순이 난다 — 면제 편(`cap_ask==2`)
            #    에서는 둘이 «허용»인데 고정 문구가 「둘이면 안 된다」고 말하게 된다.
            err.append(f"A2 묻는 물음표가 {n_ask}개 — {cap_ask}개다. "
                       f"묻는 게 여러 개면 어디에 답할지 몰라서 아무도 답을 안 단다")

      # 서명 블록 — 구분선 아래는 편마다 안 바뀌는 고정 꼬리다 (ADR-0031 · 절대룰 2·3)
      if len(parts) < 2:
          err.append("서명 블록이 없다 — 훅부 아래를 «—» 한 줄로 가르고 "
                     "정체성·CTA·해시태그를 그 아래 둔다 (ADR-0031)")
      elif LC.IDENTITY not in tail:
          err.append(LC.IDENTITY_NOTE.format(sig=LC.IDENTITY))

      # A6 · 고정 꼬리 둘째 줄 — 서명 블록이 **있는** 편에만 건다 (없으면 위 줄이 이미 잡았다)
      # 🔴 문구는 **언어 → 날짜** 순서로 고른다 (`follow_for` 주석). 판정 «문구»도 표가
      #    든다 — 「팔로우 한 줄」은 한국어 규격의 이름이라 영문 편에 찍히면 안 된다.
      _flw = follow_for(name, LC)
      if len(parts) >= 2 and LC.IDENTITY in tail and _flw not in tail:
          msg = LC.FOLLOW_NOTE.format(follow=_flw)
          (err if _a6_required(name) else warn).append(msg)

      # ── A10. «하는 일» 한 줄 ── (2026-09-02 · ADR-0206)
      # 🔴 이 줄은 **쓰는 쪽만 있고 읽는 쪽이 없었다.** `make-caption.py` 가 리터럴로
      #    찍기만 했고 게이트는 서명 블록에서 `IDENTITY` 와 A6 만 봤다 — 그래서
      #    ADR-0157 D2 가 문구를 갈았을 때 `check-slides.py` 만 따라가고 캡션은
      #    옛 문구를 계속 찍었는데 **아무도 안 막았다**(실측 47편 전부 옛 문구).
      # 🔴 **날짜 면제가 없다.** A6·A7 은 「이미 나가서 못 고치는 편」을 지키려고
      #    면제를 걸었는데, 이 문구는 사용자가 **게시분까지 전부 고치기로** 했다
      #    (2026-09-02 확정 · USER-TASKS U19). 고칠 수 있는 실패는 면제하지 않는다.
      _wwd = what_we_do_for(name, LC)
      if _wwd and len(parts) >= 2 and LC.IDENTITY in tail and _wwd not in tail:
          (err if _a10_required(name) else warn).append(LC.WHAT_WE_DO_NOTE.format(line=_wwd))

    # ── A8 · 인용부호 금지 — 대사는 간접화법으로 (2026-08-27 · ADR-0113) ──────────
    if _tags_in_caption(name):
        hard = sorted({c for c in HARD_QUOTES if c in hook})
        soft = [l.strip() for l in hook.splitlines() if len(SOFT_QUOTE.findall(l)) >= 2]
        if hard or soft:
            shown = "".join(hard) if hard else soft[0][:28] + "…"
            msg = (f"A8 고백부에 인용부호가 있다 ({shown}) — 대사는 **간접화법**으로 푼다. "
                   f"「«그거 위험해!» 하고 소리쳤어요」→「위험하다고 크게 소리를 쳤어요」. "
                   f"따옴표가 박히면 겪은 일이 아니라 받아 적은 대본으로 읽힌다 (ADR-0113)")
            # 🔴 브리프는 뺀다 (A12 · ADR-0280). A8 은 «겪은 일을 대본처럼 옮기지
            #    말라»는 규칙인데, 브리프의 따옴표는 장면 인용이 아니라 **부모가 오늘
            #    저녁 실제로 할 말**이다 — 간접화법으로 풀면 그 문장을 못 가져간다.
            #    같은 이유로 화면(카드 7)에서도 따옴표로 둔다(A8 이 이미 «화면은 규칙
            #    밖»이라 적어 뒀다).
            if not BRIEF:
                (err if _v3_required(name) else warn).append(msg)

        # ── A9 · 문장이 끝나면 줄을 바꾼다 ────────────────────────────────────────
        packed = _packed_lines(hook)
        if packed:
            msg = (f"A9 한 줄이 문장을 둘 이상 물고 있다 ({len(packed)}줄) — 예: "
                   f"«{packed[0][:36]}…». 문장이 끝나면 줄을 바꾼다. 긴 문장을 쉼표에서 "
                   f"끊어 두 줄로 쓰는 건 통과다 (ADR-0113)")
            (err if _v3_required(name) else warn).append(msg)

    # 이모지 — 🔴 **고백부에 3~4개**다 (2026-08-27 사용자 확정 · ADR-0113).
    #   옛 판은 «캡션 전체 2~4개»였고 서명의 🌙 를 같이 셌다 — 그러면 실제로 장면에 붙는
    #   이모지가 1~2개로 떨어졌고, 사용자 판정이 *「이모지도 다 상황에 적합한 게 아닌 경우가
    #   많아, 근데 상황 적합하게 3~4개는 있어야 해」* 였다. 그래서 세는 자리를 **고백부**로
    #   옮겼다 — 🌙 는 편마다 안 바뀌는 서명이라 «상황»을 지지 않는다.
    # 🔴 소급은 V3_DATE 로 면제한다. 안 걸면 옛 편이 한꺼번에 반려된다 — 그 편들은 서명
    #    블록(🌙)이 생기기 전이라 이모지가 구조적으로 0개다 (SUBSTANCE A26).
    # 🔴 **v4 에서는 «3~4개»가 성립하지 않는다** (2026-09-01 · ADR-0162). 저 규격의 근거는
    #    「자리는 문단 끝, 한 문단에 하나」였다 — 고백부가 문단 넷일 때 셋~넷이 나온다.
    #    v4 훅부는 **문단 하나**라 같은 규칙을 그대로 적용하면 상한이 **1개**다. 규격을
    #    안 갈면 v4 편이 전부 «이모지 부족»으로 반려된다 — 규칙이 «실패»가 아니라
    #    **엉뚱한 것을 실패시키는** 자리다(CLAUDE.md §9 와 같은 계열).
    # 🔴 여기는 err 가 아니라 warn 이다. A2 상한과 달리 이모지 개수는 **구조를 지지 않는다** —
    #    질문이 첫 두 줄에 오느냐는 v4 의 전부지만, 그 줄에 이모지가 둘이면 촌스러울 뿐이다.
    # 🔴 **부름표의 이모지는 안 센다** (2026-09-02). `[같이 이야기해요 💬]` 는 편마다 안
    #    바뀌는 고정 furniture 라 «이 편이 몇 개 썼나»의 예산이 아니다. 안 빼면 부름표를
    #    넣는 순간 전 편이 이모지 하나를 미리 쓴 상태가 되고, 상한 1개인 v4 규칙에서
    #    편이 자기 이모지를 하나도 못 쓴다 — 규칙이 «실패»가 아니라 엉뚱한 것을
    #    실패시키는 자리다(바로 위 주석과 같은 계열).
    emo = EMOJI.findall(hook.replace(TALK_HEADER, ""))
    if _v4(name) and _tags_in_caption(name) and not BRIEF:
        if len(emo) > 1:
            warn.append(f"이모지가 훅부에 {len(emo)}개 — v4 훅부는 문단 하나라 «문단 끝에 "
                        f"하나»가 곧 상한이다 (ADR-0162 · ADR-0113 의 3~4개는 고백부가 "
                        f"문단 넷이던 시절 값이다). 없어도 된다")
    # 🔴 v4 가 아닌 편은 **언어 표**가 범위를 든다 (T8 — `LC.EMOJI_RANGE_MIN/MAX`).
    #    ko 는 여전히 3~4라 한국어 판정은 글자까지 그대로다(회귀 0). 두 축이 겹치지
    #    않는 이유: 위 v4 상한은 «훅부가 문단 하나»라는 **구조** 규칙이라 언어를 안 타고,
    #    여기 범위는 «그 문단에 몇 개가 자연스러운가»라는 **말** 쪽이라 언어를 탄다.
    elif not (LC.EMOJI_RANGE_MIN <= len(emo) <= LC.EMOJI_RANGE_MAX):
        msg = (f"이모지가 고백부에 {len(emo)}개 — **{LC.EMOJI_RANGE_MIN}~{LC.EMOJI_RANGE_MAX}개**다 "
               f"(서명의 🌙 는 안 센다). "
               f"자리는 문단 끝, 한 문단에 하나, 연구 문단은 비운다. 무거운 편은 개수를 "
               f"줄이는 게 아니라 😂 대신 😮‍💨·🤍·🥹 처럼 숨 쉬는 쪽을 쓴다 (ADR-0113)")
        (err if (_v3_required(name) and not has_comment) else warn).append(msg)

    err_a7, warn_a7 = _check_a7(hook, name, script, has_comment)
    return (err + err_a7, warn + warn_a7)


def _check_a7(hook: str, name: str, script: str,
              has_comment: bool = False) -> tuple[list[str], list[str]]:
    """A7 — 캡션의 연구 한 문단 (ADR-0093). 자리·개수·도입만 잰다.

    🔴 `has_comment` 로 한 번 더 면제한다 (2026-08-27 병합에서 드러난 자리).
       A7 의 근거는 «첫 댓글이 폐지돼서 근거가 캡션 말고는 갈 데가 없다» 이다
       (ADR-0093 · ADR-0087 §3). 첫 댓글이 **아직 있는** 편은 그 전제가 안 서고,
       ADR-0087 조항 3 이 그런 편을 소급해서 조르지 말라고 못 박아 뒀다.
       날짜 면제(`_a7_required`)만으로는 안 걸린다 — 폴더명에 날짜가 없는 편은
       «신규 규격»으로 보기 때문이다. 있으면 경고로만 남긴다.
    """
    err: list[str] = []
    warn: list[str] = []
    paras = [p for p in re.split(r"\n\s*\n", hook.strip()) if p.strip()]
    cites = CITE.findall(hook)

    if not cites:
        # 🔴 **v4 는 캡션에 연구를 요구하지 않는다** (2026-09-01 · ADR-0162 이 ADR-0093 §1 을
        #    갈음). 훅부가 «질문 한 줄»이면 연구 문단이 들어갈 자리 자체가 없다 —
        #    A2 상한과 A7 강제를 같이 켜 두면 v4 편은 **어느 쪽으로도 통과할 수 없다.**
        # 🔴 **잃는 것**: 서명의 「해외 아동발달 연구를 기반으로」가 값을 치르는 자리가
        #    이제 **연구 컷뿐**이고, 그 컷은 항목 뒤·착지 앞이라 **완주자만 본다**
        #    (평균 시청 3~7초). ADR-0093 이 세워진 이유가 정확히 그것이었다. 되돌릴
        #    근거가 필요하면 여기다 — 「캡션에 근거가 없다」가 아프면 되돌릴 자리는
        #    **연구 문단**이 아니라 **연구를 지는 컷의 위치**다(훅 쪽으로 당긴다).
        # 🔴 «면제지 강제가 아니다» — 인용이 **있으면** 아래 자리·개수 검사는 그대로 돈다.
        if _v4(name):
            return (err, warn)
        msg = ("A7 연구 한 문단이 없다 — 캡션은 **항상** 연구를 진다 (ADR-0093). "
               "연구 컷은 완주자만 보고, 서명의 「해외 아동발달 연구를 기반으로」가 "
               "값을 치르는 자리가 여기다")
        if has_comment:
            warn.append(msg + " · 첫 댓글이 아직 있는 편이라 경고만 한다 (ADR-0087 조항 3)")
        elif _a7_required(name):
            err.append(msg)
        else:
            warn.append(msg + " · 2026-08-27 이전 편이라 경고만 한다")
        return (err, warn)

    if len(cites) > 1:
        err.append(f"A7 출처 표기가 {len(cites)}개 — **편당 하나**다. 둘을 넣으면 캡션이 "
                   f"영상 요약이 된다. «내가 한 게 왜 안 먹혔나»를 설명하는 쪽만 남기고 "
                   f"«어떻게 하면 되나»는 영상에 둔다")

    # 자리 — 실토 다음 · 질문 바로 앞
    ci = next((i for i, p in enumerate(paras) if CITE.search(p)), None)
    qi = next((i for i in range(len(paras) - 1, -1, -1) if "?" in paras[i]), None)
    if ci is not None and qi is not None and ci > qi:
        err.append("A7 연구 문단이 **질문 뒤**에 있다 — 질문 바로 앞이다. "
                   "뒤로 가면 착지가 둘이 된다 (ADR-0093 §2)")
    if ci == 0 and len(paras) >= 3:
        err.append("A7 연구 문단이 캡션 **첫 문단**이다 — 자리는 «실토 다음»이다. "
                   "첫 줄이 논문이면 훅이 죽는다 (ADR-0093 §2)")

    # 🔴 **경고지 실패가 아니다** (2026-08-27 · 사용자 원고가 반려됐다).
    #    A7 첫 판은 「연구에 따르면」을 실패로 잡았는데, 같은 날 사용자가 손으로 쓴
    #    2026-08-27-충전완료 캡션이 정확히 그 형태였다 — *「실제로 400여 명을 조사한
    #    연구에 따르면, …」*. 그리고 그 문장은 **표본과 절차를 이미 말하고 있다**
    #    (SUBSTANCE A27 이 원하는 바로 그것). 막아야 할 건 «연결어»가 아니라
    #    «절차 없이 결론만 옮기는 것»인데, 그건 어휘로 못 잰다. → 경고로 내린다.
    #    (원칙: 기계가 통과시킨 카피를 사람이 다시 쓰면 규격 문제고, 사람이 쓴 카피를
    #     기계가 반려하면 **기계 문제**다.)
    m = NEWSY.search(hook)
    if m:
        warn.append(f"A7 «{m.group(0).strip()}» — 뉴스체 도입이다. 「{{표본}}에게 {{무엇}}을 "
                    f"해 본 실험이 있어요」처럼 **절차**로 여는 쪽이 기본이다(SUBSTANCE A27). "
                    f"표본·절차가 이 문장 안에 이미 있으면 그대로 둬도 된다")

    # 캡션에만 있는 연구는 지어낸 것일 수 있다 — 대본에 같은 저자가 있는지 본다 (경고)
    if script and cites:
        authors = _latin_authors(cites[0][0])
        if authors and not any(a in script for a in authors):
            warn.append(f"A7 출처 «{authors[0]}» 가 이 편 대본에 안 보인다 — 캡션에만 있는 "
                        f"연구는 원장(EXTERNAL-FACTS.md)에 행이 있는지 눈으로 확인한다")

    return (err, warn)


# ── 캡션이 지는 연구 ──────────────────────────────────────────────────────────
# 🔴 왜 생겼나 (2026-08-27 사용자 지시 「캡션을 쓸 때 **무조건** 연구 내용이 들어가야
#    되거든 … 이번 영상에서는 특히나 연구가 없으니까 관련된 연구를 넣어서」).
#
#    ADR-0087 §2 는 「자막이 있는 편은 연구를 **연구 컷**이 지므로 캡션에 또 쓰지 않는다」
#    고 쓴다. 그런데 `meta.noResearch` 편은 **연구 컷 자체가 없어서** 그 문장이 이 편에서는
#    「연구가 아무 데도 없다」로 떨어진다. 실제로 위험한물건 편이 그 상태로 완성됐고,
#    사용자가 게시 직전에 잡았다. 규격의 빈틈이라 지시가 아니라 **기계로 메운다.**
#
#    🔴 `meta.density` 에 넣으면 안 된다 — S54 는 «claim 이 어느 컷 **자막**에 있나»를
#    보는 화면 규격이라 캡션 연구를 거기 넣으면 «자막에 없다»로 반려되고 그건 검사기가
#    맞다(실측: 실제로 그렇게 반려됐다). 자리를 따로 둔다: `meta.captionResearch`.
CITE_RE = re.compile(r"\((?=[^)]*(?:19|20)\d\d)[^)]{6,120}\)")
# 🔴 **소급 면제** — 규칙이 생긴 날 이후 편에만 건다 (S54·S58·ADR-0088 과 같은 장치).
#    실측: 이 검사를 처음 켜자 재고 2편(미워 08-16 · 깜깜한방 08-18)이 떨어졌다.
#    그 편들은 이 규격이 없을 때 승인된 것이고, 이미 나간 편을 반려하는 것은
#    «문구를 바꾸는 것»과 다른 일이다(ADR-0088 이 같은 자리에서 배운 것).
RESEARCH_SINCE = date(2026, 8, 26)   # 🔴 첫 적용 편 = 2026-08-26-위험한물건.
#    27 로 두면 그 편이 **면제에 들어가 검사가 헛돈다** — 「픽스처가 소급 면제일 이전이면
#    그 스위트는 아무것도 검사하지 않는다, 초록불인 채로」(LESSONS). 실제로 한 번 그랬다.


def _ep_date(folder: str):
    m = re.match(r"(\d{4})-(\d{2})-(\d{2})", os.path.basename(folder.rstrip("/")))
    if not m:
        return None
    try:
        return date(*(int(x) for x in m.groups()))
    except ValueError:
        return None


def check_caption_research(text: str, folder: str) -> tuple[list[str], list[str]]:
    """연구 컷이 없는 편은 캡션이 연구를 진다 — 인용이 있나, 그 출처가 레포에 있나."""
    err: list[str] = []
    warn: list[str] = []
    sb_p = os.path.join(folder, "storyboard.json")
    if not os.path.exists(sb_p):
        return (err, warn)
    try:
        sb = json.loads(open(sb_p, encoding="utf-8").read())
    except (OSError, ValueError):
        return (err, warn)
    if (_ep_date(folder) or RESEARCH_SINCE) < RESEARCH_SINCE:
        return (err, warn)          # 규격 신설일 이전 편 — 소급 적용하지 않는다
    meta = sb.get("meta") or {}
    cuts = sb.get("cuts") or []
    has_rcard = any(c.get("rcard") for c in cuts)
    if has_rcard:
        # 연구 «컷»이 있으면 화면이 진다 — 캡션에 또 쓰지 않는다 (ADR-0087 §2)
        return (err, warn)

    cr = meta.get("captionResearch") or {}
    hook = re.split(r"^\s*—\s*$", text.strip(), maxsplit=1, flags=re.M)[0]
    if not CITE_RE.search(hook):
        # 🔴 **A7 과 같은 지시를 두 세션이 따로 구현한 자리다** (이 파일 `main()` 주석).
        #    그러면 갈음도 **양쪽에 걸어야 한다** — A7 만 v4 로 풀고 A25 을 두면 v4 편이
        #    여기서 대신 반려된다. 규칙이 «실패»가 아니라 **옆문으로 되살아나는** 모양이고,
        #    고친 사람은 A7 만 보고 있어서 원인을 못 찾는다 (2026-09-01 · ADR-0162).
        if _v4(os.path.basename(folder.rstrip("/"))):
            return (err, warn)
        err.append("A25 연구 컷이 없는 편인데 캡션에 **연구 인용이 없다** — 「(저자, 저널, "
                   "연도)」 꼴로 한 문단을 넣는다. 연구 컷도 없고 캡션에도 없으면 "
                   "이 편은 근거가 **아무 데도 없다** (ADR-0087 §2 의 빈틈 · 2026-08-27)")
        return (err, warn)
    if not cr.get("cite"):
        err.append("A26 캡션에 인용이 있는데 `meta.captionResearch.cite` 가 없다 — "
                   "무엇을 인용했는지 대본에 안 적으면 다음 사람이 못 찾는다")
        return (err, warn)
    # 🔴 절대룰 7 — 출처가 레포 원장에 있어야 한다. 문장이 아니라 **저자 이름**으로 찾는다
    #    (원장 문구와 캡션 문구는 같을 필요가 없고, 같기를 요구하면 둘이 붙어버린다).
    who = re.split(r"[,·(]", str(cr["cite"]))[0].strip()
    led = cr.get("ledger") or "docs/EXTERNAL-FACTS.md"
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    led_p = led if os.path.isabs(led) else os.path.join(root, led)
    try:
        txt = open(led_p, encoding="utf-8").read()
    except OSError:
        err.append(f"A27 원장을 못 읽었다: {led} — 출처 없는 연구는 절대룰 7 위반이다")
        return (err, warn)
    if who and who not in txt:
        err.append(f"A27 인용 «{who}» 가 {led} 에 없다 — 원장에 먼저 적는다 "
                   f"(확인일·만료일 포함). 출처 없는 연구는 절대룰 7 위반이다")
    if who and who not in text:
        warn.append(f"A28 `captionResearch.cite` 의 «{who}» 가 캡션 본문에 안 보인다 — "
                    f"대본과 캡션이 다른 연구를 가리키고 있을 수 있다")
    return (err, warn)


# ── 편을 가로지르는 중복 ────────────────────────────────────────────────────────
# 🔴 2026-08-20: 두 편의 B3 이 거의 같았다 — 서로 베낀 게 아니라 **둘 다 규격 문서의
#    «✅ 이렇게 쓰세요» 칸을 읽고 썼다.** 본보기가 템플릿이 된다. 문서에 「그대로 쓰지 마라」를
#    적는 것으로는 안 막힌다(다음 사람은 그 경고도 같이 읽고 또 쓴다). **기계가 본다.**
#    한 편만 검사하면 절대 안 잡히는 종류라, 폴더를 둘 이상 줄 때만 돈다.
def _norm(s: str) -> str:
    """비교용 정규화 — 따옴표·공백·문장부호를 지운다 (겹침은 «표현»이지 «표기»가 아니다)."""
    return re.sub(r"[\s«»\"“”'’,.!?…·]", "", s)


def cross_check(docs: list[tuple[str, str, str]]) -> list[str]:
    """docs = [(편이름, 어느 면, 본문)] → 두 편 이상에 나타나는 문장을 보고한다.

    «어느 면»은 caption | comment 다 — 첫 댓글이 폐지되면서(ADR-0087) 고백이 캡션으로
    옮겨 갔고, 옛 편은 아직 첫 댓글에 있다. 둘을 한 통에 넣고 본다: 같은 말을 옛 편의
    첫 댓글과 새 편의 캡션에서 두 번 하는 것도 똑같이 중복이다.

    🔴 **겹침은 «편 사이»에만 있다 — 한 편 안에서는 아니다** (2026-08-27 고침).
       ADR-0087 이 먹이에 캡션을 더하면서 세는 단위를 `편(면)` 으로 뒀더니, **한 편의
       캡션과 첫 댓글이 서로를 중복으로 신고**했다. 그런데 ADR-0074 는 정반대를 시킨다 —
       *«캡션 질문과 착지 질문의 갈림이 같아야 한다»*. 실측으로 내사람·배터리 두 편이
       규격대로 썼다는 이유로 실패했다. 고칠 수 없는 실패는 사람이 검사기를 안 믿게 만든다.
       → 센다: **몇 «편»에 나왔나.** 보여준다: 그 편의 어느 면이었나.
    """
    where: dict[str, dict[str, list[str]]] = {}
    text: dict[str, str] = {}
    for name, surface, body in docs:
        # 🔴 **묶음은 «편»이지 «면»이 아니다** (2026-08-27 · ADR-0087 §3 · ADR-0093).
        #    옛 판은 키를 `편이름(면)` 으로 잡아서 **한 편의 caption 과 comment 가 서로 다른
        #    두 편으로 세어졌다.** 그런데 첫 댓글 폐지의 정상 경로가 바로 «고백을 캡션으로
        #    옮기고 옛 comment.txt 는 그대로 둔다» 다 — 그 상태의 편이 **전부 자기 자신과
        #    중복**으로 반려된다. 두 세션이 같은 병을 각각 고쳤고(2026-08-27 병합),
        #    셈은 둘 다 편 이름으로 했다. 표시는 «면을 전부 보여주는» 쪽을 남긴다.
        for s in re.split(r"(?<=[.?!])\s+|\n", body):
            s = s.strip()
            if not s or s.startswith("#"):
                continue
            # 🔴 **출처 표기는 겹쳐도 된다** (2026-08-27 · ADR-0113). 두 편이 같은
            #    연구를 지면 「(Sénéchal·LeFevre, Child Development, 2002)」는 **글자까지
            #    같아야 맞다** — 겹치지 않으려고 서지를 비틀면 절대룰 7 을 어긴다.
            #    실측: 아직글을못읽어요·이미읽고있어요4 가 같은 연구를 각각 다른 문장으로
            #    썼는데 **인용 줄 하나 때문에** 중복으로 반려됐다. 겹침은 «표현»의 문제고
            #    서지는 표현이 아니다.
            if CITE_ONLY.fullmatch(s.strip()):
                continue
            k = _norm(s)
            if len(k) < 14:          # 「저만 알아요」처럼 짧은 건 겹쳐도 상관없다
                continue
            text.setdefault(k, s)
            surfaces = where.setdefault(k, {}).setdefault(name, [])
            if surface not in surfaces:
                surfaces.append(surface)
    return [f"«{text[k][:44]}…» — "
            + " · ".join(f"{n}({'·'.join(sfs)})" for n, sfs in v.items())
            for k, v in where.items() if len(v) >= 2]


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("folders", nargs="+")
    ap.add_argument("--warn-only", action="store_true")
    # 🔴 기본값이 `None` 인 게 핵심이다 (check-storyboard.py 와 같은 관용구) — 기본은
    #    언제나 이 편의 `storyboard.json` 의 `meta.lang`(없으면 ko)이고, 이 플래그는
    #    **덮어쓰기**다. 여러 폴더를 한 번에 줄 수 있으므로(각기 다른 편) 여기서 한
    #    언어로 못박지 않는다 — 편마다 자기 storyboard.json 을 다시 본다.
    ap.add_argument("--lang", choices=["ko", "en"], default=None,
                    help="기본값은 각 편의 storyboard.json 의 meta.lang (없으면 ko)")
    a = ap.parse_args()

    folders: list[str] = []
    for f in a.folders:
        folders.extend(sorted(glob.glob(f))) if any(c in f for c in "*?[") else folders.append(f)

    bad = 0
    corpus: list[tuple[str, str, str]] = []
    for d in folders:
        d = d.rstrip("/")
        if not os.path.isdir(d):
            continue
        # 🔴 `reel.mp4` 로 가르면 안 된다 — mp4 는 커밋 대상이 아니라서 **워크트리·새 클론에서는
        #    릴스가 전부 카드뉴스로 잡힌다**(2026-08-20 병합 검증 중 발견). 카드뉴스 규칙 A2 가
        #    릴스 캡션에 잘못 걸려서 멀쩡한 편이 실패로 뜬다.
        #    커밋되는 대본 파일로 가른다: 릴스=storyboard.json · 카드뉴스=slides.json
        # 🔴 **모르면 «카드뉴스»로 떨어뜨리지 않는다** (2026-08-27 · ADR-0087).
        #    옛 판은 `storyboard.json` 이 없으면 무조건 카드뉴스였다. 그래서 대본 파일이
        #    없는 편(무자막 릴스 — 자막이 0줄이라 storyboard 를 안 쓴다)이 카드뉴스로 잡혀
        #    **A2(「훅부는 질문 1줄」)가 릴스 캡션에 걸렸다.** 멀쩡한 원고가 반려됐다.
        #    2026-08-20 에 같은 병을 한 번 고쳤는데(그때는 `reel.mp4` 로 갈랐다) 판정을
        #    «둘 중 하나»로 둔 채 고쳐서 반쪽만 나았다. 셋째 칸을 만든다.
        if os.path.exists(os.path.join(d, "storyboard.json")) \
                or os.path.exists(os.path.join(d, "compose.sh")):
            kind = "reel"
        elif os.path.exists(os.path.join(d, "slides.json")):
            kind = "cardnews"
        else:
            kind = "unknown"      # 형식 전용 규칙을 안 건다 — 추측하느니 안 본다
        name = os.path.basename(d)
        errs: list[str] = []
        warns: list[str] = []

        # 🔴 언어의 단일 진실은 **이 편의 storyboard.json 의 meta.lang** 이다(없으면 ko).
        #    `--lang` 은 덮어쓰기다. storyboard.json 이 없는 편(카드뉴스)은 늘 ko —
        #    지금 영문 카드뉴스 파이프라인이 없으므로 그게 곧 현재 동작이기도 하다(회귀 0).
        sb_meta = None
        sb_p = os.path.join(d, "storyboard.json")
        if os.path.exists(sb_p):
            try:
                sb_meta = (json.loads(open(sb_p, encoding="utf-8").read()).get("meta")) or {}
            except (OSError, ValueError):
                sb_meta = {}
        lang = _locale.resolve(sb_meta, a.lang)
        LC = _locale.load(lang)

        # 🔴 **첫 댓글의 «유무»를 캡션 검사가 먼저 알아야 한다** (ADR-0087). 첫 댓글이
        #    있는 옛 편은 고백이 거기 있고, 없는 새 편은 캡션이 진다 — 같은 캡션이라도
        #    합격선이 다르다. 비어 있는 파일은 «없는 것»으로 본다(publish-buffer.sh 와 같다).
        com_p = os.path.join(d, "comment.txt")
        has_comment = os.path.exists(com_p) and os.path.getsize(com_p) > 0

        # A7-4 용 대본 — 캡션에만 있는 연구(=지어냈을 수 있는 것)를 잡는 먹이다
        _script = ""
        for f in ("manuscript.txt", "slides.json", "storyboard.json", "meta.json"):
            fp = os.path.join(d, f)
            if os.path.exists(fp):
                _script += open(fp, encoding="utf-8").read()

        cap_p = os.path.join(d, "caption.txt")
        if os.path.exists(cap_p):
            _cap = open(cap_p, encoding="utf-8").read()
            # 🔴 **두 세션이 같은 요구를 따로 구현했다** (2026-08-27 병합에서 발견).
            #    ADR-0093(A7) 과 R1~A28 는 같은 지시(「캡션에 무조건 연구」)에서 나왔는데
            #    재는 게 다르다 — **둘 다 돌린다** (CLAUDE.md §5: 먼저 심은 쪽을 살리되
            #    옆 구현이 더 재는 게 있으면 버리지 않는다).
            #    · A7  = 캡션의 **형태** — 인용이 있나 · 몇 개인가 · 실토 다음인가 (모든 편)
            #    · R1~4 = 그 인용이 **진짜인가** — `meta.captionResearch` 기록 · 원장 대조
            #             (절대룰 7). 대본이 있는 릴스에만, 연구 컷이 없을 때만 돈다.
            #    소급 면제일도 다르다(A7=08-27 · R=08-26). 겹치는 자리는
            #    「인용이 아예 없다」 하나뿐이고, 그때 08-26 편은 R 만 · 08-27 편은 둘 다
            #    뜬다. 하나로 합치려면 면제일부터 정해야 하므로 병합에서 하지 않는다.
            # 🔴 **v5 편은 갈래가 통째로 다르다** (2026-09-13~ · 위 `check_caption_v5` 주석).
            #    v4 규칙(A·Q 계열)은 «질문 한 줄 + 팔로우 + 제품 줄»을 전제로 서 있어서
            #    v5 캡션에 대면 **전부 반려한다.** 섞어 돌리지 않고 갈래를 가른다.
            #    연구 검사(R)는 v5 에도 산다 — 캡션에 연구를 쓰지 않는 건 그대로다.
            # 🔴 **v6 을 맨 앞에서 가른다** (2026-09-21 사장님 확정 — 「지금 캡션 규칙
            #    다삭제 릴스 캡션은 앞으로 이렇게 작성한다」). v5 자를 먼저 대면 간판이
            #    없는 v6 캡션이 «V4 간판 두 줄이 다르다» 로 반려된다 — 옛 규격이 새 원고를
            #    반려하는, 이 검사기가 세 번 앓은 바로 그 병이다(check-comment.test.sh 머리).
            if caption_is_v7_story(_cap):
                # 🔴 **v7 이야기형이 맨 앞이다** (2026-10-02 사장님 확정 · ADR-0604).
                #    「이 규칙이 «항상» 적용되도록 … 옛 규칙이 한 곳이라도 남으면 그게
                #    이긴다」 — 그래서 `[EP.NN]` 캡션의 **기본**이 이 갈래다. 옛 정보형은
                #    자기 지문을 들고 있을 때만 아래로 떨어진다.
                e, w = check_caption_v7_story(_cap, d)
            elif caption_is_v7(_cap):
                # 🔴 **v7 을 맨 앞에서 가른다** — 아래 v6·v5 자를 먼저 대면 사장님 원고가
                #    길이·이모지·해시태그로 전부 반려된다(실측 ❌ 셋). 같은 병의 네 번째다.
                e, w = check_caption_v7(_cap, d)
            elif caption_is_v6(d, _cap):
                e, w = check_caption_v6(_cap, d)
                e2, w2 = check_caption_research(_cap, d)
                e += e2
                w += w2
                # 🔴 **v6 의 출처 대조는 여기서만 돈다** — 위 `check_caption_research` 는
                #    v6 캡션을 한 줄도 안 본다(세 겹으로 막혀 있다 · `check_caption_cite_v6`
                #    머리 주석). 둘 다 부르는 이유는 v4·v5 경로를 한 글자도 안 건드리기
                #    위해서다 — 회귀 0 이 확인된 방식이다(기존 78편 diff 0).
                e3, w3 = check_caption_cite_v6(_cap, d)
                e += e3
                w += w3
            elif caption_is_v5(d):
                e, w = check_caption_v5(_cap, d)
                e2, w2 = check_caption_research(_cap, d)
                e += e2
                w += w2
            else:
                e, w = check_caption(_cap, kind, name, has_comment, _script, LC, d)
                e2, w2 = check_caption_research(_cap, d)
                e += e2
                w += w2
                e3, w3 = check_caption_question(_cap, d)
                e += e3
                w += w3
            errs += [f"caption · {x}" for x in e]
            warns += [f"caption · {x}" for x in w]
            # 🔴 **중복 검사가 조용히 죽는 걸 막는다** (2026-08-27 · ADR-0087).
            #    B3 중복 검사는 `comment.txt` 만 먹었다. 첫 댓글이 폐지되면 먹이가 0이 되고,
            #    검사는 «실패»가 아니라 **헛돈다** — 게이트가 사라진 걸 아무도 모른다
            #    (CLAUDE.md §9 가 세 번 겪은 병이다). 고백이 캡션으로 옮겼으니 먹이도 옮긴다.
            #    🔴 서명 블록(구분선 «—» 아래)은 편마다 **글자까지 같으므로** 반드시 뺀다.
            #    안 빼면 모든 편 쌍이 중복으로 잡혀 검사가 통째로 쓸모없어진다.
            _hook = SEPARATOR.split(_cap.strip(), maxsplit=1)[0].strip()
            # 🔴 **v7 이야기형은 «칸 머리 줄»을 먹이에서 뺀다** (2026-10-02 · ADR-0604).
            #    이 포맷은 여섯 머리의 문장이 편마다 같아도 된다 — 「🧠 그런데 그때 아이
            #    마음은 이래요.」는 정규화하면 14자라 **두 편만 있어도 중복으로 잡힌다.**
            #    위 문단이 서명 블록에서 걸러낸 것과 같은 종류다: 포맷이 고정한 문장은
            #    «표현의 겹침»이 아니다. 머리 아래 본문(= 실제로 쓴 글)은 그대로 본다.
            if caption_is_v7_story(_cap):
                _hook = "\n".join(
                    ln for ln in _cap.splitlines()
                    if not ln.lstrip().startswith(_V7S_HEADS)).strip()
            if _hook:
                corpus.append((name, "caption", _hook))

        # 🔴 **첫 댓글은 폐지됐다** (2026-08-27 사용자 확정 · ADR-0087 이 ADR-0154 를 갈음).
        #    없는 게 정상이다. 옛 편에는 남아 있으므로 있으면 여전히 검사하되,
        #    새로 쓰지 말라고 경고한다 — 규격이 바뀐 걸 모르고 또 쓰는 걸 막는다.
        if os.path.exists(com_p):
            _body = open(com_p, encoding="utf-8").read()
            corpus.append((name, "comment", _body))
            e, w = check_comment(_body, name, LC)
            errs += [f"comment · {x}" for x in e]
            warns += [f"comment · {x}" for x in w]
            warns.append("comment.txt 가 있다 — 첫 댓글은 2026-08-27 에 폐지됐다 "
                         "(ADR-0087). 옛 편이면 그대로 두고, 새 편이면 내용을 캡션으로 옮긴다")

        if errs:
            bad += 1
            print(f"❌ {name} ({kind})")
            for x in errs:
                print(f"   · {x}")
        else:
            print(f"✅ {name} ({kind})")
        for x in warns:
            print(f"   ⚠️  {x}")

    # ── 편을 가로질러 본다 — 한 편만 주면 안 돈다 ────────────────────────────
    dup = cross_check(corpus) if len(corpus) >= 2 else []
    if dup:
        bad += 1
        print(f"\n❌ 편을 가로지르는 중복 문장 {len(dup)}건 — 같은 계정에서 같은 말을 두 번 한다")
        for x in dup:
            print(f"   · {x}")
        print("   → B3 은 «그 편의 장면»에서 나와야 한다. 옆 편에 갖다 붙여도 말이 되면 실패다")

    print(f"\n{len(folders)}편 검사 · 실패 {bad}편")
    return 0 if (a.warn_only or bad == 0) else 1


if __name__ == "__main__":
    sys.exit(main())
