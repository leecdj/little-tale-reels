#!/usr/bin/env python3
"""카드뉴스 초안 자동 검수 — 게시 전 마지막 기계 게이트.

왜 필요한가: `make-cardnews` Phase 3-5의 자가채점은 **문서로만** 존재해서, 09:00 cron이
무인 생성할 때 건너뛰어도 검출되지 않았다(2026-08-06 감사 BKL-P1-001). 사람 눈이 유일한
검출기면 그건 게이트가 아니라 권고다. 이 스크립트가 그 항목들을 실제로 검사한다.

한계(중요): **텍스트만 본다.** 렌더된 PNG는 보지 않으므로 글자 잘림·배우 외형 드리프트는
잡지 못한다. 그건 렌더 후 픽셀 QA의 몫이다(BKL-P1-004, 미구현).

사용법:
  check-slides.py output/drafts/2026-08-06-슬러그
  check-slides.py output/drafts/슬러그 --quiet    # 실패만 출력

종료 코드: 0 = 통과(경고는 있을 수 있음) · 1 = 실패 · 2 = 입력 오류
"""
import argparse
import glob
import json
import os
import re
import sys
from datetime import date

# 산문 필드만 검사한다. 마크업 토큰·경로·영문 프롬프트는 문장이 아니다.
#   ⚠️ 템플릿 SLIDES 스키마 전체를 덮어야 한다. `big`을 빼먹었더니 stat 장의 **가장 큰 글씨**가
#   검사 밖이라 4~7세 오기를 놓쳤다(2026-08-06 자체 검증에서 발견).
#   ⚠️ 2026-08-07 Task 9: `mind`(quote 하단 부모 속마음 카드, cardnews.html:193-198)도
#   빠져 있었다 — 추가 안 하면 해요체·제품위치·길이 검사가 이 필드를 그냥 건너뛴다.
#   ⚠️ 2026-08-07 최종 리뷰 F1: `proof`(note 하단 근거 밴드, cardnews.html:589)도 형제 필드
#   `mind`와 같이 빠져 있었다 — proof에 합니다체·가격·제품 홍보가 들어가도 검수를 그냥 통과했다
#   (daily-run.sh가 이 종료코드로 폰 전송을 막으므로 fail-open이었다).
#   ⚠️ 2026-08-18 ADR-0022: `fork` 타입의 네 필드(a·b·aTag·bTag)를 추가했다. 안 넣으면
#   갈림길 두 갈래가 해요체·제품위치·가격 검사를 통째로 건너뛴다 — `bad`/`good` 과 같은 자리다.
PROSE_KEYS = {
    "headline", "punch", "sub", "title", "text", "said", "after",
    "line", "big", "label", "caption", "promise", "follow", "soft",
    "kicker", "badge", "bad", "good", "badTag", "goodTag",
    "foot", "hint", "sign", "mind", "proof",
    "a", "b", "aTag", "bTag",
}
# 제목류는 2줄, 본문류는 3줄.
TITLE_KEYS = {"headline", "title", "punch", "line", "big"}
BODY_KEYS = {"text", "sub", "label", "caption", "said", "after", "promise", "soft", "foot", "mind", "proof"}

# 무거운 폼 — 화면 전체를 자기 구조로 채우는 타입. 편당 1회 (규칙 4-2).
#   `fork` 는 `compare` 와 화면 점유가 같다(2026-08-18 신설). R7 은 규칙 28 이 «정확히 1회»를
#   따로 강제하지만, 여기 넣어야 R7 이 아닌 편이 fork 를 두 번 쓰는 경로까지 막힌다.
HEAVY_TYPES = ("script", "comic", "quote", "compare", "fork")

# ── 토론형(R7) 상수 — ADR-0022 ────────────────────────────────────────
# 갈림길 두 갈래는 «둘 다 맞다»를 그린다. 한쪽이 길거나 한쪽에만 강조가 붙으면 그게
# 정답 표시로 읽히고, 그 순간 댓글이 안 갈린다. 그래서 길이를 기계로 잰다.
#   상한 근거(실측 2026-08-18, brand/templates/cardnews.html §7-2 렌더):
#   칸 안쪽 폭 ≈ 337px · 글자 40px → 줄당 한글 8자쯤 · 칸 높이 ≈ 6줄.
#   40자 = 5줄로 한 줄 여유를 남긴다.
DEBATE_RECIPE = "R7"
FORK_MAX = 40      # 한 갈래 글자 수 상한 (줄바꿈 제외)
FORK_DIFF = 12     # 두 갈래 글자 수 차이 상한 — 12자 ≈ 1.5줄. 그 이상이면 눈에 띈다
FORK_TAG_MAX = 10  # aTag·bTag 는 한 줄 라벨

# 토론 구걸 금지 (ADR-0022 조항 5 · ADR-0013 조항 2와 같은 논리).
# 요청해서 느는 게 아니다 — 토론은 문구가 아니라 구조로 만든다.
BEG_PATTERNS = [
    "댓글 남겨", "댓글남겨", "댓글 달아", "댓글달아", "댓글로 알려", "댓글로 남겨",
    "댓글 부탁", "댓글로 투표", "공유해주세요", "공유해 주세요", "친구한테 보내",
    "친구에게 보내", "저장해두세요", "저장해 두세요",
]

# 개념어 상한 (규칙 13). 2~7장 본문에서 [[ ]] 로 감싼 서로 다른 낱말의 수.
# 1장·마지막 장은 세지 않는다 — 훅과 CTA 는 개념 전개가 아니라 호명이라 별개다.
CONCEPT_MAX = 2

# 캡션 본문(구분선 앞) 상한. 질문 하나만 쓴다 — 인스타는 첫 줄만 보이고 나머지는 접힌다.
CAPTION_MAX = 80

# 🔴 2026-08-26 개정 — 사용자가 Buffer 에서 4편을 직접 고쳐 확정한 블록으로 갈아탄다
#   (ADR-0074 가 ADR-0009 의 문구를 갈음한다). 바뀐 것 셋:
#     ① 정기성 약속에 **핸들**이 붙었다 — 릴스는 비팔로워 도달이라 계정 이름이 본문에 있어야 한다
#     ② 둘째 줄이 「같이 정해요」(토론) → **「해외 아동발달 연구를 기반으로…」**(연구 기반 포지셔닝).
#        연구 카드(ADR-0066 §7)가 편마다 서면서 캡션도 같은 정체성을 말하게 됐다
#     ③ 런칭 예고가 **North Star 두 줄**로 바뀌었다 — 「곧 나와요/프로필 링크」 대신
#        「동화를 읽는 아이에서, / 동화를 만드는 아이로.」
#   🔴 ③은 CLAUDE.md 의 「North Star 를 말로 집어넣지 않는다」와 겹쳐 보이지만 아니다 —
#      그 규칙은 **본문·장면**에 대한 것이고, 여기는 계정을 소개하는 CTA 블록이다.
CAPTION_SANCTUARY = [
    ("구분선", "\n—\n"),
    # 🔴 «매일 밤 한 장,» 을 뗐다 (2026-09-04). `make-caption.py:74` 가 사용자 판단
    #    (「매일밤 한편 올리는게 어려울거같아서」)으로 **정기성 문구를 일부러 뺐는데**
    #    이 사본만 옛 문구로 남아 있었다 — 생성기가 만든 캡션이 검사기에서 반려됐다.
    #    바로 위 주석이 「값이 갈릴 때 같이 고친다」고 경고한 그 자리다.
    ("계정 이름", "리틀테일 (@littletale_official)"),
    # 🔴 문구의 정본은 `_locale_ko.WHAT_WE_DO_HISTORY` 다 (2026-09-02 · ADR-0206).
    #    여기 사본이 옛 문구로 남아 있던 자리다 — 캡션 생성기(`make-caption.py`)는
    #    「…부모 말로 통역해요」를 찍는데 이 표만 ADR-0157 D2 를 따라가서, 실제
    #    카드뉴스 캡션 전부가 규칙 12 «연구 기반 소개»에 걸려 있었다. 사본을 지울 수
    #    없으면(이 표는 «성역 문자열» 목록이다) 값이 갈릴 때 같이 고친다.
    ("연구 기반 소개", "해외 아동발달 연구를 기반으로, 아이의 속마음을 동화로 풀어내요."),
    # 🔴 마침표를 뗐다 (2026-09-04). 생성기는 「…동화를 만드는 아이로, **곧 나와요.**」로
    #    쓰는데 바늘에 마침표가 박혀 있어 영영 안 맞았다. 문장 끝을 바늘에 넣지 않는다.
    ("North Star 착지", "동화를 만드는 아이로"),
]

# 이력 규칙 — RECIPES.md 규칙 1 · DESIGN-STANDARD §1-2.
#   ⚠️ "1장 스타일 번갈기"는 넣지 않는다. 2026-08-06 폐기됐다(1장은 hook 팝업북 고정,
#      RECIPES.md 규칙 2). 폐기된 규칙을 코드로 되살리면 문서와 코드가 싸운다.
HIST_N = 3
# 유효한 훅 레이아웃. H3(가운데 띠)·H7(대각 분할)은 설계·렌더 뒤 폐기됐고 번호를 재사용하지 않는다.
LAYOUTS_OK = ("H1", "H2", "H4", "H5", "H6")


def load_log(path):
    """제작 로그(1편 = 1줄 JSON)를 날짜순으로 읽는다. 없으면 빈 이력.

    무인 배치(--append-log)가 도중에 끊기면 마지막 줄이 깨질 수 있다. 그 한 줄 때문에
    이후 모든 실행이 죽으면 게이트가 fail-closed로 통째로 멈춘다 — viz-coverage.py와
    같은 방식(경고 후 건너뜀)으로 관대하게 읽는다.
    """
    entries = []
    try:
        with open(path, encoding="utf-8") as f:
            for i, line in enumerate(f, 1):
                line = line.strip()
                if not line:
                    continue
                try:
                    entries.append(json.loads(line))
                except json.JSONDecodeError:
                    print(f"  (경고) {path} {i}행 JSON 파싱 실패 — 건너뜀", file=sys.stderr)
                    continue
    except FileNotFoundError:
        pass
    # intro 계급 줄은 다양성 이력에서 뺀다 (ADR-0024 조항 추가분 — 읽기 쪽 방어).
    #   판별: main()의 --append-log 는 meta.json 전체를 record 로 복사해 남기므로,
    #   meta.json 에 "kind":"intro" 가 있던 편은 로그 줄에도 그 필드가 그대로 실린다.
    #   그래서 로그 형식을 바꾸거나 마이그레이션할 필요 없이 e.get("kind")=="intro" 로
    #   골라낼 수 있다. 정규 편 줄은 애초에 kind 필드가 없으므로(.get() → None) 이 필터에
    #   안 걸린다 — 기존 줄의 뜻은 그대로 "정규 편"이다. 적재 쪽(main())도 intro 는 애초에
    #   append 하지 않게 막지만, 그 방어가 새기 전에 이미 로그에 실린 줄이 있을 수 있어
    #   읽기 쪽에도 같은 필터를 이중으로 건다(둘 중 하나만 막으면 순서에 따라 샌다).
    entries = [e for e in entries
               if not (isinstance(e, dict) and e.get("kind") == "intro")]
    entries.sort(key=lambda e: e.get("date", ""))
    return entries


def hook_signature(slides):
    """훅의 (유형, 마지막 줄 끝 2글자, 레이아웃)을 뽑는다 — 규칙 A7·A8·A9 와 로그 기록용.

    끝 2글자는 **종결 어미의 근사치**다. 형태소 분석기가 없어서 쓰는 대용이고,
    실측(2026-08-16)에서 잡으려던 것 — 재고 11편이 전부 `…셨죠` 로 끝난 것 — 은 이걸로 잡힌다.
    완벽하진 않다는 사실은 `docs/HOOKS.md` §5 에 적어뒀다.

    레이아웃(2026-08-19 추가)은 **워딩 유형과 다른 축이다.** 묶지 않는다 —
    묶으면 SCORECARD T2(거울형 vs 선언형) 판정이 오염된다(스펙 §7).
    """
    if not slides:
        return None, None, None
    h = slides[0]
    if h.get("type") not in ("hook", "cover"):
        return None, None, None
    ht = str(h.get("hook_type", "")).strip() or None
    hl = str(h.get("hook_layout", "")).strip() or None
    raw = str(h.get("headline") or h.get("title") or "")
    lines = [l.strip() for l in raw.split("\n") if l.strip()]
    if not lines:
        return ht, None, hl
    tail = re.sub(r'[^\w가-힣]+$', "", lines[-1])
    return ht, (tail[-2:] if len(tail) >= 2 else None), hl


def log_key(e):
    """한 편을 식별하는 키.

    `check_history` 의 «자기 제외» 와 `--append-log` 의 «중복 방지» 가 **같은 정의**를
    써야 한다 — 어긋나면 한쪽은 자기 줄을 빼는데 다른 쪽은 또 쌓아서, 로그에는 같은 편이
    두 줄인데 판정은 멀쩡해 보인다(그 상태로 viz-coverage 만 2편으로 센다).
    """
    return (e.get("date"), e.get("subtopic"), e.get("title"))


def log_keys_raw(path):
    """로그에 이미 실린 편들의 키 집합.

    `load_log()` 와 달리 intro 줄도 **센다** — 여기 목적은 다양성 판정이 아니라
    "이미 적혔는가" 이므로 계급을 가릴 이유가 없다. 깨진 줄은 load_log 와 같은 방식으로
    조용히 건너뛴다(그 한 줄 때문에 append 가 멈추면 안 된다).
    """
    keys = set()
    try:
        with open(path, encoding="utf-8") as f:
            for line in f:
                line = line.strip()
                if not line:
                    continue
                try:
                    e = json.loads(line)
                except json.JSONDecodeError:
                    continue
                if isinstance(e, dict):
                    keys.add(log_key(e))
    except FileNotFoundError:
        pass
    return keys


def check_history(meta, log, hook_type=None, hook_end=None, kind="", hook_layout=None):
    """최근 편들과 겹치는지 본다. `(실패 목록, 경고 목록)` 을 낸다.

    🔴 2026-08-18: 반환이 실패 하나였는데 A7-2(3극 밖 훅 유형)가 «막을 일은 아니지만
    알려야 하는» 항목이라 경고 채널이 필요해졌다. 호출부는 한 군데뿐이라 계약을 넓혔다.

    kind — ADR-0024 조항 추가분. "intro"(프로필 고정 3칸)면 A1·A3·A4·A6·A7·A8을
    건너뛴다. 이 여섯은 전부 «브랜드가 지루해 보이는» 로테이션 규칙인데,
    intro-trio-design.md §7이 핀 커버 3종을 레이아웃 고정·색과 번호만 다른 **한 세트**로
    만들라 정했다 — A7·A8("훅을 매번 다르게")과 정반대로 부딪힌다. 규칙 2(제품 언급 위치)
    예외와 같은 패턴으로 kind 하나로 가른다.
    🔴 A5(서브토픽 중복)는 안 건너뛴다 — 이건 로테이션이 아니라 **내용이 겹치는** 문제라
    intro에도 그대로 유효하다(건너뛰는 여섯 개 목록에 A5가 없는 이유).
    """
    # 🔴 이식편은 레시피 로테이션(A1)을 건너뛴다 (2026-08-25 · ADR-0066 §6, ADR-0062 의
    #   원리를 카드뉴스로): meta.benchmark 가 있으면 흐름이 원본에서 «주어진 것»이라
    #   고를 수 있는 축이 아니다. A3~A9(캐스팅·팔레트·질감·훅)는 여전히 우리가 고르므로
    #   그대로 강제한다. benchmark 는 {ref,url,account,why} — why 가 비면 면제도 없다.
    _bm = (meta or {}).get("benchmark")
    skip_recipe_rotation = isinstance(_bm, dict) and bool(str(_bm.get("why", "")).strip())

    fails = []
    warns = []
    # 🔴 자기 자신은 이력에서 뺀다 (2026-08-07).
    #   한 번 통과해 --append-log 로 기록된 편을 다시 검사하면 **자기 줄과 비교해서** A1·A4·A5·A6
    #   가 전부 실패한다. daily-run.sh:107 은 drafts/ 의 모든 폴더를 매일 검사하므로,
    #   초안이 하루 안에 승인되지 않으면 다음날부터 폰 전송이 끊긴다 — fail-closed 사고다.
    key = log_key(meta)
    log = [e for e in log if log_key(e) != key]
    recent = log[-HIST_N:]
    prev = log[-1] if log else None

    if kind != "intro":
        # 🔴 A1 은 **정보형 레시피끼리의** 로테이션이다 — R7 은 창에서 뺀다 (2026-08-18 · ADR-0027).
        #   ADR-0022 가 정한 건 「R1~R6 + R7」 일곱 형제가 아니라 **두 축**이다
        #   (정보형 = 부모가 모르는 것 · 토론형 = 부모끼리 갈리는 것). 그런데 A1 이 R7 을
        #   HIST_N=3 창에 같이 넣으면 **토론형은 구조적으로 4편에 1편**으로 묶인다.
        #   실측 2026-08-18: 재고 13편이 정보형 12 : 토론형 1 이었고, 사용자가 그 비율을
        #   역전하라고 판정했다(「부모끼리 토론할 수 있는 주제를 원한다」).
        #   🔴 그럼 토론형끼리의 다양성은 누가 보나 — **규칙 31 의 `meta.fork`** 다.
        #      같은 갈림을 반복하는 것이 진짜 중복이지, 「R7 을 또 썼다」가 중복이 아니다.
        DEBATE = "R7"
        my_recipe = meta.get("recipe")
        recipes = [e.get("recipe") for e in recent if e.get("recipe") != DEBATE]
        if log and my_recipe and my_recipe != DEBATE and my_recipe in recipes \
                and not skip_recipe_rotation:
            fails.append(f"A1 레시피: {my_recipe} 가 최근 {HIST_N}편(토론형 제외) {recipes} 에 이미 있음")

        castings = [e.get("casting") for e in recent]
        if (len(castings) == HIST_N and len(set(castings)) == 1
                and meta.get("casting") == castings[0]):
            fails.append(f"A3 캐스팅: 최근 {HIST_N}편이 전부 {castings[0]} — 이번엔 다른 부모로")

        if prev and meta.get("palette") and meta.get("palette") == prev.get("palette"):
            fails.append(f"A4 팔레트: 직전 편과 같은 {meta.get('palette')} — 연속 중복 금지")

    # A5 는 A1~A4(브랜드가 지루해 보이는 문제)와 결이 다르다. 이건 **내용이 겹치는** 문제다.
    #   실측(2026-08-07): 5편 중 2편이 P1/이야기 만들기로 같은 칸이었고,
    #   서브토픽 31칸 중 4칸만 쓰고 있었다. 흐름을 아무리 바꿔도 소재가 같으면 같아 보인다.
    #   🔴 intro 도 받는다 — kind 로 안 가른다(ADR-0024 조항 추가분).
    subtopics = [e.get("subtopic") for e in recent]
    if log and meta.get("subtopic") and meta.get("subtopic") in subtopics:
        fails.append(
            f"A5 서브토픽: {meta.get('subtopic')} 가 최근 {HIST_N}편 {subtopics} 에 이미 있음 — "
            f"빈 칸에서 고를 것: python3 scripts/viz-coverage.py "
            f"--topics docs/TOPICS.md --log data/log.jsonl --list-gaps")

    if kind != "intro":
        # A6 — 질감 조합. 폼이 같아도 질감이 다르면 다르게 보인다(스펙 §2 확장 ③).
        #      순서는 의미가 없으므로 집합으로 비교한다.
        tx = meta.get("texture")
        if prev and tx and prev.get("texture") and set(tx) == set(prev["texture"]):
            fails.append(f"A6 질감: 직전 편과 같은 조합 {sorted(tx)} — 5종(rip·grid·tape·hl·arrow) 중 "
                         f"편당 2개를 직전 편과 다르게 고를 것")

        # ── A7·A8 훅 다양성 (2026-08-16 신설 · C1 — docs/HOOKS.md) ──
        #   실측: 재고 11편이 hook_type 도 하나, headline 마지막 줄 어미도 `…셨죠` 하나였다.
        #   레시피를 6종으로 돌려도 훅이 같으면 같은 글로 읽힌다.
        #   🔴 창 크기를 A1(3편)이 아니라 **2편**으로 잡았다. 3극 로테이션이라
        #   3편 창이면 매번 남는 유형이 0개가 되어 아무 편도 못 만든다.
        HOOK_N = 2
        hook_recent = log[-HOOK_N:]

        prev_types = [e.get("hook_type") for e in hook_recent if e.get("hook_type")]
        if hook_type and hook_type in prev_types:
            fails.append(f"A7 훅 유형: «{hook_type}» 가 최근 {HOOK_N}편 {prev_types} 에 이미 있음 — "
                         f"docs/HOOKS.md 3극(순수 거울형·선언형·거울-선언 복합형)에서 다른 걸 고를 것")

        # 🔴 A7-2. 3극 밖 유형이 표본을 갉아먹는 것을 막는다 (2026-08-18 신설).
        #   규칙 22 는 SWIPE-FILE 후킹 라이브러리 **전체**를 유효값으로 받고, A7 은 최근 2편과의
        #   **일치**만 본다. 그래서 3극 밖 유형(갈림길형·대사 인용형·오해 해제형…)은 **둘 다 통과**하면서
        #   `SCORECARD` T2 가 재려는 3극 표본은 한 편도 안 늘린다 — 게이트가 조용히 헛돈다.
        #   실측 2026-08-18: 로그에 `hook_type` 이 있는 편이 2건인데 거울형 1 · 갈림길형 1 이다.
        #   T2 판정선은 **유형당 3편**이라 이대로면 영영 판정 불가다.
        #   🔴 실험을 금지하지 않는다 — R8 처럼 새 포맷이 새 훅을 요구하는 일이 실제로 있다.
        #      **연속으로 쓰는 것만** 막는다.
        POLE = ("거울형", "선언형 훅", "거울-선언 복합형")   # docs/HOOKS.md 3극 = T2 판정 대상
        if hook_type and hook_type not in POLE:
            off = [e.get("hook_type") for e in log[-3:]
                   if e.get("hook_type") and e["hook_type"] not in POLE]
            msg = (f"A7-2 훅 표본: «{hook_type}» 는 3극(거울형·선언형 훅·거울-선언 복합형) 밖이라 "
                   f"SCORECARD T2 표본에 안 들어갑니다")
            if len(off) >= 2:
                fails.append(msg + f" — 최근 3편에 이미 3극 밖이 {len(off)}편({off}) 있습니다. "
                             "이번엔 3극에서 고르세요 (T2 는 유형당 3편이 필요합니다)")
            else:
                warns.append(msg + " — 실험 유형입니다. 다음 편은 3극에서 고르세요")

        prev_ends = [e.get("hook_ending") for e in hook_recent if e.get("hook_ending")]
        if hook_end and hook_end in prev_ends:
            fails.append(f"A8 훅 어미: 제목 마지막 줄이 «…{hook_end}» 로 끝나는데 최근 {HOOK_N}편 "
                         f"{['…'+e for e in prev_ends]} 와 겹침 — 어미를 돌릴 것 (docs/HOOKS.md §5)")

        # ── A9 훅 레이아웃 (2026-08-19 신설 — 훅 레이아웃 스펙 §5-1) ──
        #   실측: 재고 훅 9편을 실제 프로필 그리드(3열·칸당 360px·3:4)로 재현하니
        #   현행 판 6칸의 매스가 픽셀 단위로 같았다. 종이색도 하나로 고정이라 색조까지 같다.
        #   🔴 창을 3편으로 잡는다 — 5안이므로 3편을 빼도 후보가 2개 남는다.
        #      A7(훅 유형)이 2편인 건 3극뿐이라 3편 창이면 남는 게 0이 되기 때문이고,
        #      여기는 안이 5개라 그 문제가 없다.
        #   🔴 순수 난수를 쓰지 않는다 — 난수는 연속 중복을 낸다.
        LAYOUT_N = 3
        if hook_layout:
            if hook_layout not in LAYOUTS_OK:
                fails.append(
                    f"A9 훅 레이아웃: «{hook_layout}» 은 유효한 안이 아닙니다 "
                    f"(H3·H7 은 폐기됐고 번호는 재사용하지 않습니다). "
                    f"쓸 수 있는 값: {', '.join(LAYOUTS_OK)}")
            else:
                prev_layouts = [e.get("hook_layout") for e in log[-LAYOUT_N:]
                                if e.get("hook_layout")]
                if hook_layout in prev_layouts:
                    left = [x for x in LAYOUTS_OK if x not in prev_layouts]
                    fails.append(
                        f"A9 훅 레이아웃: «{hook_layout}» 이 최근 {LAYOUT_N}편 {prev_layouts} 에 "
                        f"이미 있음 — 남은 후보 {left} 중에서 고를 것. "
                        f"어느 쪽이 그림에 맞는지는 "
                        f"`python3 scripts/measure-hook-art.py <훅 그림>` 이 점수로 알려줍니다")

    return fails, warns


# 규칙 17 — 부정문의 주어. 「…는 게 아니에요」는 **무엇이 아닌지**를 지목하는 문형이라
#   그 자리에 주어가 없으면 읽는 사람이 앞 문장 주어를 그대로 끌고 온다.
#   실측(2026-08-08 copy-referee 5편): 훅 punch 에서 세 번 터졌고 전부 이 꼴이었다.
#     ❌ 「답을 원하는 게 아니에요」   → headline 이 2인칭이라 **부모** 얘기로 읽힌다
#     ❌ 「지겨워서 고르는 게 아니에요」 → 누가 지겨운지 없어 뜻이 갈린다
#     ⭕ 「아이는 답을 원한 게 아니에요」·「이 말이 전부가 아니에요」
#   ⚠️ 「거예요」·「~가 아니에요」(게 없음)는 넣지 않는다 — 정상 문장까지 걸린다.
NEG_NO_SUBJ = re.compile(r"(?:는|은|ㄴ)\s*(?:게|것이|거)\s*아니")
HAS_SUBJ = re.compile(r"(?:아이|아기|애|얘|엄마|아빠|저|제|우리)|[가-힣]+(?:이|가|은|는|한텐|에겐)\s")

# 레포 루트 — 규칙 40 이 density.source 상대경로를 절대경로로 바꿀 때 쓴다.
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def _norm_ws(s):
    """공백·줄바꿈 차이로 인용이 어긋나는 걸 막는다."""
    return re.sub(r"\s+", "", s)


# 소급 적용 안 함 — 신설일(2026-08-19 사용자 판정, docs/audits/2026-08-19-density-labeling.md).
#   기준일은 «하루 봐주기»가 아니라 **규칙의 생일**이다. 2026-08-18 로 내리면 그날 쓴 편도
#   여전히 걸린다 — 그 편들도 규칙이 생기기 전에 나갔다.
#   🔴 규칙 36(캐스팅 시트 서명)도 이 값·이 판정을 쓴다(2026-08-19 사용자 추가 판정) — 시트는
#   2026-08-18 확정이지만, 경계를 다시 캘린더로 쪼개지 않고 규칙 40 과 같은 생일에 맞춘다.
#   check-storyboard.py 규칙 S54 도 같은 값·같은 판정이다(다른 프로세스라 그 파일에 따로 둔다).
RETRO_CUTOFF = date(2026, 8, 19)


def _episode_date(folder):
    """폴더명 앞의 YYYY-MM-DD 를 읽는다. 없거나 깨졌으면 None.

    🔴 meta.json 의 date 가 아니라 **폴더명**에서 읽는다 — 폴더명은 파이프라인 전체가
    식별자로 쓰는 값이라 조작하면 다른 게 같이 깨진다. meta.json 의 date 는 한 줄
    수정으로 끝나서 대가가 없다. None 은 **면제 안 함**으로 읽는다(fail-closed) —
    「못 읽었다」를 「건너뛴다」로 바꾸면 어제 고친 밀도 규칙의 오프 스위치가
    모양만 바꿔 돌아온다.
    """
    name = os.path.basename(os.path.normpath(folder))
    m = re.match(r"^(\d{4})-(\d{2})-(\d{2})-", name)
    if not m:
        return None
    try:
        return date(int(m.group(1)), int(m.group(2)), int(m.group(3)))
    except ValueError:
        return None


def _retro_exempt(folder):
    """폴더명 날짜가 소급 기준일(2026-08-19) 이전이면 True — 규칙 36·40 이 함께 쓴다.

    fail-closed: `_episode_date` 가 None(무라벨·깨진 날짜)이면 False 다 — 못 읽은 걸
    건너뛰는 쪽으로 해석하지 않는다.
    """
    ep = _episode_date(folder)
    return ep is not None and ep < RETRO_CUTOFF


def load_banned(path="data/banned-phrases.tsv"):
    """은유 금지 표현을 읽는다. (표현, 왜, 대안) 목록.

    brand/voice.md §1-5 톤 기준선 B 를 기계로 지키는 층이다. 반려될 때마다 이 파일이
    자란다. 파일이 없거나 깨져도 검수 전체가 죽으면 안 된다 — 조용히 건너뛴다.
    """
    out = []
    try:
        with open(path, encoding="utf-8") as f:
            for line in f:
                line = line.rstrip("\n")
                if not line.strip() or line.lstrip().startswith("#"):
                    continue
                parts = line.split("\t")
                if len(parts) >= 3 and parts[0].strip():
                    out.append((parts[0].strip(), parts[1].strip(), parts[2].strip()))
    except OSError:
        pass
    return out


def load_hook_types(path="docs/SWIPE-FILE.md"):
    """후킹 라이브러리 표에서 유효한 훅 유형 이름을 읽는다 (공백 제거해 비교).

    🔴 목록을 여기 복제하지 않는다. `SWIPE-FILE.md` 후킹 포맷 라이브러리가 그 표의
    머리말에 스스로 적어둔 대로 **유일한 권위**다 — 새 유형을 그 표에 추가하면
    이 게이트가 자동으로 받아준다. 복제하면 두 곳이 어긋나는 순간 낡은 쪽으로 막는다.

    표 형식: `| 8 | **거울형** — 관객이 자기를 목격한다 | 출처 | ... |`
    → 첫 칸이 숫자이고 둘째 칸이 `**이름**`으로 시작하는 줄에서 이름만 뽑는다.
    파일이 없거나 표가 바뀌어 0개가 나오면 **검사를 건너뛴다** — 게이트가 오작동해
    전편을 막는 것보다 조용히 비활성이 낫다(그 사실은 경고로 알린다).

    🔴 **「후킹 포맷 라이브러리」 절 안에서만 읽는다.** 같은 파일의 「1단계 이식 규칙」 표도
    `| 숫자 | **이름** |` 형태라, 절을 안 자르면 "화자는부모다" 같은 이식 규칙이 훅 유형으로
    통과된다 (2026-08-16 실측: 유효값이 9개가 아니라 19개로 불었다).
    """
    names = set()
    inside = False
    try:
        with open(path, encoding="utf-8") as f:
            for line in f:
                if line.startswith("## "):
                    inside = line.strip() == "## 후킹 포맷 라이브러리"
                    continue
                if not inside:
                    continue
                m = re.match(r"\|\s*\d+\s*\|\s*(?:[^\w|]*\s*)?\*\*([^*]+)\*\*", line)
                if m:
                    names.add(re.sub(r"\s+", "", m.group(1)))
    except OSError:
        pass
    return names


def hapnida(text):
    """합니다체 어미를 전부 찾는다.

    `합니다|습니다|입니다` 세 개만 보면 갑니다·옵니다·모릅니다·바뀝니다를 통째로 놓친다
    (2026-08-06 테스트에서 발견). 합니다체의 실제 구조는 **받침 ㅂ + 니다**이고,
    한글 음절에서 종성 ㅂ의 인덱스는 17이다. 그래서 종성만 보면 전부 잡힌다.
    """
    return [m.group(0) for m in re.finditer(r"([가-힣])니다", text)
            if (ord(m.group(1)) - 0xAC00) % 28 == 17]


def collect(slides):
    """(슬라이드번호, 필드명, 값, 그 장에 이미지가 있나) 목록으로 편다."""
    out = []
    for i, s in enumerate(slides):
        # `art`(구석 캐릭터컷)는 글자와 안 겹친다. 2줄 제한은 `img`(전면 사진) 장에만 건다.
        has_img = "img" in s
        for k, v in s.items():
            if k in PROSE_KEYS and isinstance(v, str):
                out.append((i + 1, k, v, has_img))
            elif k == "items":
                # 🔴 `top5` 항목은 문자열이 아니라 {said, why, alt} 세 층이다 (2026-08-24).
                #   여기서 문자열로 가정하는 바람에 `hapnida()` 가 dict 를 받고 **터졌고**,
                #   그래서 TOP 5 세 편은 카피 게이트가 **한 번도 안 돌았다**. 세 층 다
                #   화면에 나가는 글이므로 셋 다 편다.
                for x in v:
                    if isinstance(x, dict):
                        out += [(i + 1, f"items.{kk}", vv, has_img)
                                for kk, vv in x.items() if isinstance(vv, str)]
                    elif isinstance(x, str):
                        out.append((i + 1, "items", x, has_img))
            elif k == "lines":
                out += [(i + 1, "lines", l.get("text", ""), has_img) for l in v]
    return out


def check(folder, log_path="data/log.jsonl"):
    """(실패목록, 경고목록, 수동목록)을 낸다."""
    fails, warns, manual = [], [], []
    sj = os.path.join(folder, "slides.json")
    if not os.path.exists(sj):
        sys.exit(f"❌ slides.json 이 없습니다: {sj}")
    slides = json.load(open(sj, encoding="utf-8"))
    fields = collect(slides)
    types = [s.get("type", "?") for s in slides]

    # 소급 적용 안 함 (2026-08-19 사용자 판정) — 규칙 36·40 이 공유해서 한 번만 판정한다.
    # 두 규칙이 각자 다시 읽으면 한쪽만 고쳐 어긋나는 사고가 난다.
    date_exempt = _retro_exempt(folder)

    # `intro` 계급 — 프로필 상단 고정 3칸. ADR-0024.
    # meta.json 이 명시적으로 선언해야 하고, 없으면 지금까지와 완전히 같이 동작한다.
    # 🔴 여기서 파싱한 값을 규칙 5도 재사용한다 — 각자 다시 열면 문법이 깨진 meta.json 에서
    #   규칙 5 쪽이 try/except 없이 죽는다(리뷰 2026-08-18 Important 1). 같은 파일을
    #   호출 하나에서 두 번 여는 것도 그 자체로 낭비였다.
    # 🔴 대입 지점을 하나로 좁혀 「meta_obj 에 값이 있으면 dict 다」를 구조로 강제한다
    #   (리뷰 2026-08-18 라운드 2). `.get()`이 실패해서 meta_broken 을 True 로 바꾸는
    #   방식은 meta_obj 를 되돌리는 걸 잊으면 다시 깨진다 — top-level 이 배열·문자열·
    #   숫자처럼 **문법은 맞지만 dict 가 아닌** JSON이 바로 그 경우였다(규칙 5가
    #   `meta_obj.get("date")`에서 AttributeError로 죽음). dict 판정을 통과한 값만
    #   `meta_obj` 에 넣고, 통과 못 하면 `meta_obj` 는 손대지 않은 `None` 그대로 둔다.
    kind = ""
    meta_obj = None      # 확정 dict. 이 파일에서 대입 지점은 아래 한 줄뿐이다.
    meta_broken = False  # 파일은 있는데 못 읽었다(문법 오류 또는 객체가 아님) — "없다"와 다르다.
    mj = os.path.join(folder, "meta.json")
    if os.path.exists(mj):
        try:
            parsed = json.load(open(mj, encoding="utf-8"))
        except (json.JSONDecodeError, OSError):
            parsed = None
        if isinstance(parsed, dict):
            meta_obj = parsed
            kind = (meta_obj.get("kind") or "").strip()
        else:
            meta_broken = True
            kind = ""   # 깨진 meta 는 예외를 주지 않는다 — 못 읽으면 정규 편으로 본다

    # 1. 해요체 하나 (절대룰 1) — 한 편에 두 어투가 섞이면 계정 목소리가 무너진다
    for n, k, v, _ in fields:
        hits = hapnida(v)
        if hits:
            fails.append(f"1 해요체: {n}장 {k} — 합니다체 «{', '.join(hits)}» in «{v.splitlines()[0]}»")

    # 🔴 `asset` 계급 — DM·인쇄로 나가는 문서다 (2026-08-24 · ADR-0058).
    #   피드 캐러셀 전제로 만든 규칙 넷이 여기서는 «안 나가는 것»으로 문서를 막는다:
    #     4  타입 5종·연속 중복 → 문서는 같은 판형이 이어지는 게 정상이다
    #     13 개념어 상한 2      → 8쪽짜리 문서는 개념이 그보다 많은 게 당연하다
    #     29 첫 댓글            → 문서에는 댓글창이 없다
    #     40 밀도 레시피 라벨    → 레시피(R1~R8)는 카드뉴스 흐름 규격이다
    #   나머지(1 해요체·3 가격·16 은유·34 폭…)는 **그대로 건다** — 글의 규격이지 포맷 규격이 아니다.
    is_asset = kind == "asset"

    # 2. 제품 언급은 마지막 cta에만 (절대룰 2)
    #    🔴 예외는 `intro` 하나뿐이다 — 프로필 고정 3칸은 제품 설명이 본문이다(ADR-0024).
    #    나머지 규칙(1 해요체·3 가격·4 타입…)은 intro 도 그대로 받는다.
    if kind not in ("intro", "asset"):
        for n, k, v, _ in fields:
            if re.search(r"(동화책|리틀테일|프로필 링크)", v) and n != len(slides):
                fails.append(f"2 제품위치: {n}장 {k} — 마지막 장이 아닌데 제품을 말함")

    # 2-1. intro 정원 3편 (ADR-0024). 예외 계급이 예외로 남는 유일한 방어선이다.
    if kind == "intro":
        sibs = glob.glob(os.path.join(os.path.dirname(os.path.abspath(folder)), "*", "meta.json"))
        n_intro = 0
        for p in sibs:
            try:
                if (json.load(open(p, encoding="utf-8")).get("kind") or "") == "intro":
                    n_intro += 1
            except (json.JSONDecodeError, OSError, AttributeError):
                pass
        if n_intro > 3:
            fails.append(f"2-1 정원: intro 가 {n_intro}편 — 정원은 3편입니다 (ADR-0024)")

    # 3. 가격·할인 (절대룰 5). "무료"는 맥락에 따라 쓸 수 있어 경고로만 둔다
    for n, k, v, _ in fields:
        if re.search(r"\d[\d,]*\s*원|할인|세일|반값|프로모|쿠폰", v):
            fails.append(f"3 가격: {n}장 {k} — «{v}»")
        elif "무료" in v:
            warns.append(f"3 가격(경고): {n}장 {k} — «무료» 표현 확인 필요")

    # 4. 타입 다양성 (DESIGN-STANDARD §1) — 🔴 자산(문서)은 제외한다(위 `is_asset` 주석)
    #   🔴 예외 — meta.format == "scene-story" (2026-08-25 · ADR-0066): 전 장이 전면
    #   장면(scene) + 겹쳐 쓴 대사 하나로 이어지는 그림책 형식이다. 이 형식의 리듬은
    #   레이아웃 타입이 아니라 «그림(구도·명암·시점)»에서 나오므로, «연속 중복·최소
    #   5종»이 구조적으로 성립하지 않는다. top5 포스터가 check-slides 를 못 타는 것과
    #   같은 병을 라벨 하나로 좁게 연다 — scene-story 가 아니면 그대로 강제한다.
    #   4-2(무거운 폼)·해요체·가격·훅 로테이션 등 나머지 규칙은 scene-story 도 다 받는다.
    fmt = str((meta_obj or {}).get("format", "")).strip()
    if fmt != "scene-story":
        dup = [f"{i+1}장" for i in range(1, len(types)) if types[i] == types[i - 1]]
        if dup and not is_asset:
            fails.append(f"4 타입: 연속 중복 {', '.join(dup)}")
        if len(set(types)) < 5 and not is_asset:
            fails.append(f"4 타입: {len(set(types))}종뿐 (최소 5종)")
    elif not all(t in ("scene", "cta") for t in types):
        fails.append("4 타입: scene-story 인데 scene·cta 밖 타입이 섞였습니다 — "
                     "형식 라벨은 전 장이 scene 일 때만 씁니다 (ADR-0066)")

    # 4-2. 무거운 폼은 편당 1회 (2026-08-07 신설)
    #   연속 중복만 막으면 2장과 6장이 둘 다 script 여도 통과한다 — 실제로 통과했고,
    #   사용자가 "2,6 두개가 겹친다"고 지적했다. 아래 넷은 화면 전체를 자기 구조로 채워서
    #   떨어져 있어도 "또 봤다"가 된다. note·list·stat·big 은 구조가 가벼워 2회까지 둔다.
    for t in HEAVY_TYPES:
        at = [f"{i+1}장" for i, x in enumerate(types) if x == t]
        if len(at) > 1:
            fails.append(f"4 타입: 무거운 폼 «{t}» 이 {len(at)}회 ({', '.join(at)}) — 편당 1회")

    # 5. 이력 규칙 — meta.json 이 있어야 판정된다. 없으면 지어내지 말고 사람에게 넘긴다.
    #    🔴 위에서 이미 파싱한 meta_obj 를 재사용한다 — 같은 파일을 다시 열지 않는다.
    if meta_obj is not None:
        _ht, _he, _hl = hook_signature(slides)
        _hist_f, _hist_w = check_history(meta_obj, load_log(log_path), _ht, _he, kind, _hl)
        fails += _hist_f
        warns += _hist_w
    elif meta_broken:
        # 문법 오류와 "문법은 맞는데 객체가 아님"을 문구에서 안 가른다 — 어느 쪽이든
        # 사람이 할 일은 같다(파일을 열어 확인). 가르면 「문법 오류」를 보고 문법이
        # 멀쩡한 파일 앞에서 헤매게 된다(리뷰 2026-08-18 라운드 2).
        manual.append("5 이력: meta.json 을 읽을 수 없습니다(문법 오류 또는 객체가 아님) — "
                      "레시피·캐스팅·팔레트 중복을 검사하지 못했습니다. 파일을 직접 열어 고치세요")
    else:
        manual.append("5 이력: meta.json 이 없어 레시피·캐스팅·팔레트 중복을 검사하지 못했습니다"
                      " — docs/SWIPE-FILE.md 제작 로그로 직접 확인")

    # 6. 훅 계약 — 🔴 **훅 유형별로 갈라서 본다** (2026-08-18 개정 · `docs/HOOKS.md` §4)
    #   2026-08-07 판은 계약이 하나였다: headline 2줄째가 **2인칭 «…하셨죠»**. 재고 11편이
    #   전부 거울-선언 복합형이었으니 그때는 맞았다. 그런데 `HOOKS.md` 가 **3극 로테이션**을
    #   시작하면서(A7 이 기계로 강제한다) 거울형·선언형·갈림길형 훅은 계약상 «…하셨죠» 를
    #   **쓰면 안 되는데** 매번 경고가 떴다.
    #   🔴 **매번 뜨는 경고는 곧 아무도 안 읽는다** — 그러면 진짜 결함도 같이 묻힌다.
    #   그래서 공통 검사와 유형별 검사를 가른다. 계약의 권위는 `docs/HOOKS.md` §4 다.
    #   판정이 거칠어 여전히 전부 **경고**다(무인 배치를 막지 않는다).
    h0 = slides[0]
    head = (h0.get("headline") or h0.get("said") or "").replace("\n", " ")
    punch = (h0.get("punch") or "").replace("\n", " ")
    htype = re.sub(r"\s+", "", str(h0.get("hook_type", "")))
    head_lines = [ln for ln in str(h0.get("headline", "")).split("\n") if ln.strip()]

    def scene_drawn(t):
        return bool(re.search(r"[“\"'‘][^”\"'’]+[”\"'’]", t)
                    or re.search(r"(아이|아빠|엄마|우리|아기|첫째|둘째|동생)", t))

    # ── 공통 (유형 무관) ──
    # punch 가 답을 주면 넘길 이유가 사라진다 — 어느 유형이든 방법은 본문에서 한다
    if re.search(r"(세요|십시오)", punch):
        warns.append(f"6 훅(경고): punch 가 답을 준다 — «{punch}»"
                     " (punch 는 전제만 깨고, 방법은 본문에서)")

    # ── 유형별 (docs/HOOKS.md §4) ──
    if htype == "거울-선언복합형":
        # [아이 대사·장면] / [부모 반응]. 2줄째가 부모를 2인칭으로 지목한다.
        if not scene_drawn(head):
            warns.append(f"6 훅(경고·MD): 장면이 안 그려짐 — 아이 대사도 등장인물도 없다 «{head}»")
        if not re.search(r"(셨|시죠|세요|시나요|십니까)", head):
            warns.append(f"6 훅(경고·MD): 부모를 2인칭으로 안 부름 — «{head}»"
                         " (계약: “…를 듣고” / “…하셨죠”)")
    elif htype == "거울형":
        # 🔴 이 유형의 전부는 «안 고치는 것»이다. 명사구 2줄, 종결 어미를 쓰지 않는다.
        if not scene_drawn(head):
            warns.append(f"6 훅(경고·M): 장면이 안 그려짐 — 거울형은 장면이 전부다 «{head}»")
        if head_lines and re.search(r"(요|다|죠|까)[.!?]?$", head_lines[-1].strip()):
            warns.append(f"6 훅(경고·M): 마지막 줄이 종결 어미로 끝난다 — «{head_lines[-1]}»"
                         " (거울형은 명사구 2줄. 어미를 붙이면 교정이 되고 그 순간 MD 다)")
        if re.search(r"(아니에요|이에요|거든요|랍니다)", punch):
            warns.append(f"6 훅(경고·M): punch 가 교정한다 — «{punch}»"
                         " (거울형은 장면을 한 겹 더 얹지 뒤집지 않는다)")
    elif htype == "선언형훅":
        # [통념] / [단정으로 뒤집기]. 등장인물이 없어도 정상이라 장면 검사를 걸지 않는다.
        # 🔴 2026-08-18 넓힘(미탐 수정): 「꼭 고쳐주지 않아도 돼요」가 명백한 단정인데
        #   안 걸렸다. 「…않아도 돼요」류는 통념을 정면으로 부정하는 D 의 전형이다.
        #   오탐이 아니라 **미탐**이라 넓히는 게 맞다 — 좁힐 때와 방향이 다르다.
        if not re.search(r"(아니에요|아니라|없어요|맞아요|이에요|예요|"
                         r"않아도 돼요|안 해도 돼요|아니어도 돼요)", head):
            warns.append(f"6 훅(경고·D): 단정이 안 보인다 — «{head}»"
                         " (계약: “[통념]” / “[단정으로 뒤집기]”)")
        # 🔴 ADR-0011 — 선언형은 공포로 가기 쉽다. 그 축은 우리가 안 쓴다.
        fear = re.search(r"(늦어요|늦습니다|망가져|큰일|위험해요|놓치면|평생)", head + " " + punch)
        if fear:
            warns.append(f"6 훅(경고·D): 불안을 증폭한다 — «{fear.group(0)}»"
                         " (ADR-0011: 단정의 방향은 경이·놀람이지 공포가 아니다)")
    elif htype == "갈림길형":
        # 결론을 안 주고 부모끼리 갈리는 지점만 보여준다 (SWIPE-FILE 후킹 #6).
        if not scene_drawn(head):
            warns.append(f"6 훅(경고·갈림길): 장면이 안 그려짐 — «{head}»")
        if re.search(r"(셨|시죠|시나요|십니까)", head):
            warns.append(f"6 훅(경고·갈림길): 2인칭 교정형 어미를 쓴다 — «{head}»"
                         " (그러면 MD 와 구분이 안 된다. 갈림길형은 장면만 세우고 판정을 미룬다)")
        # 🔴 2026-08-18 즉시 정정: 처음엔 «단정 종결(…이에요/…예요/…거든요)»을 통째로 잡았는데,
        #   사용자가 쓴 「그날 밤 답은 집마다 다를 거예요」가 걸렸다. 그건 결론이 아니라
        #   **추정**이고, 오히려 갈림을 여는 문장이다. 오탐 하나면 게이트가 곧 꺼진다
        #   (LESSONS 2026-08-17 「금지 규칙은 오탐 없이 잡히는 최소 형태로 좁힌다」).
        #   → **한쪽을 고르는 말만** 잡는다. 추정·설명은 통과시킨다.
        pick = re.search(r"(정답은|맞아요|맞습니다|해야 해요|하는 게 좋아요|하는 게 맞|해야겠어요)", punch)
        if pick:
            warns.append(f"6 훅(경고·갈림길): punch 가 한쪽을 고른다 — «{pick.group(0)}»"
                         " (판정은 부모가 댓글에서 한다)")
    elif htype:
        # 계약이 아직 안 쓰인 유형 — 공통만 보고 넘긴다. 없는 계약으로 경고하지 않는다.
        pass

    # 6-2. 연구 카드는 1장(훅)에 두지 않는다 (2026-08-26 사용자 확정 · ADR-0066 §7).
    #   훅은 스크롤을 멈추는 자리다 — 근거는 2장부터가 자리다. scene 편 실측(못하면어떡해)에서
    #   1장 CDC 통계 카드를 사용자가 2장으로 내렸다.
    if slides and isinstance(slides[0], dict) and slides[0].get("foot"):
        fails.append("6-2 연구 위치: 1장(훅)에 연구 카드(foot)가 있음 — 2장부터가 자리 (ADR-0066 §7)")

    # 7. 길이 상한 (문장 규칙 2)
    for n, k, v, has_img in fields:
        lines = v.count("\n") + 1
        # 🔴 2026-08-18 좁혀서 연다 — 제목 상한이 **자리마다 달라야 한다.**
        #   2026-08-01 규칙의 근거는 「후킹 제목이 3줄 되면 임팩트 죽는다」였고, 그건
        #   1장 훅과 `big`(전면 한 문장) 얘기다. **본문 장 `title` 은 다르다** —
        #   「사실 아이의 말들은 / 틀린 게 아니라 / 아이가 정한 거예요」처럼 세 박자로
        #   끊는 게 더 잘 읽히는 자리가 있고, 2줄로 누르면 한 줄이 15자로 길어진다.
        #   훅·big 은 그대로 2줄이다(규칙 20·34 가 폭까지 따로 잰다).
        cap = 2 if k in ("headline", "line", "big", "punch") else 3
        if k in TITLE_KEYS and lines > cap:
            fails.append(f"7 길이: {n}장 {k} {lines}줄 (제목 상한 {cap}줄)")
        elif k in BODY_KEYS and lines > (2 if has_img else 3):
            fails.append(f"7 길이: {n}장 {k} {lines}줄 (이미지 있는 장 상한 2줄)"
                         if has_img else f"7 길이: {n}장 {k} {lines}줄 (본문 상한 3줄)")

    # 8. 타겟 연령 — 정본은 4~8세(CLAUDE.md). 다른 구간이 섞이면 8세 부모가 이탈한다
    for n, k, v, _ in fields:
        for m in re.finditer(r"(\d)\s*[~\-–]\s*(\d)\s*세", v):
            if (m.group(1), m.group(2)) != ("4", "8"):
                fails.append(f"8 연령: {n}장 {k} — «{m.group(0)}» (정본 4~8세)")

    # 9. badge 는 원형 번호 배지다(cardnews.html:338). 길면 알약 밖으로 새어 글자가 사라진다.
    #    kicker·label 은 넓은 라벨이라 12자에서도 정상이므로 일괄 규칙을 걸지 않는다.
    for n, k, v, _ in fields:
        if k == "badge" and len(v.replace("\n", "").strip()) > 2:
            fails.append(f"9 badge: {n}장 — «{v}» ({len(v)}자). 번호 배지는 1~2자, 설명은 kicker로")

    # 10. em dash — 슬라이드 산문에는 쓰지 않는다(캡션 구분선만 예외)
    for n, k, v, _ in fields:
        if "—" in v or "–" in v:
            fails.append(f"10 em dash: {n}장 {k} — «{v}»")

    # 14. 훅 슬롯 중복 — punch 와 sub 가 같은 말을 하면 안 된다 (2026-08-07 신설)
    #   사고: punch «무슨 일이 있었는지는 안 말해요» + sub «저도 무슨 일이 있었는지는 안
    #   물어봤더라고요» — 네 슬롯 중 둘이 같은 말이라 훅이 실제로는 세 슬롯이었다.
    #   훅 4슬롯 계약은 .claude/agents/cardnews-writer.md 를 보라.
    if slides:
        h = slides[0]
        def toks(s):
            # 마크업을 걷어내고 두 글자 이상 어절만 센다 — "안"·"그" 같은 한 글자는
            # 우연히 겹쳐도 중복이 아니다.
            s = re.sub(r"\[\[|\]\]|==|\*\*|\{\{|\}\}", "", s or "")
            return {w for w in re.split(r"\s+", s) if len(w.strip(".,?!“”\"'")) >= 2}
        dup = toks(h.get("punch")) & toks(h.get("sub"))
        if len(dup) >= 2:
            fails.append(
                f"14 훅 슬롯: punch 와 sub 가 «{'», «'.join(sorted(dup))}» 를 같이 씁니다. "
                "punch 는 전제 깨기, sub 는 1인칭 고백이라 같은 낱말을 쓰면 슬롯 하나가 죽는다")

    # 17. 부정문에 주어가 없다 (2026-08-08 신설)
    #   copy-referee 셋이 독립적으로 같은 결함을 짚었다. 계약 문서에 "punch 에 주어를
    #   빠뜨리지 않는다"고 써두고도 세 편에서 반복했다 — 문서만으론 안 지켜진다.
    #   🔴 **1장(훅)에만 건다.** 본문에서는 그 장 `title` 이 주어를 세워주므로
    #   「속이려는 게 아니에요」 같은 문장이 자연스럽다 — 전 장에 걸었더니 정상 카피가 걸렸다.
    #   훅은 다르다: 계약상 `headline` 이 **2인칭(부모)**이라, 주어 없는 다음 줄은
    #   반드시 부모 얘기로 읽힌다. 그래서 훅에서만 확정적으로 뒤집힌다.
    #   본문의 주어 누락은 기계로 못 가른다 — `copy-referee` 검사 항목 2가 맡는다.
    for n, k, v, _ in fields:
        if n != 1 or k not in ("punch", "sub", "headline"):
            continue
        for ln in v.split("\n"):
            m = NEG_NO_SUBJ.search(ln)
            if m and not HAS_SUBJ.search(ln[:m.start()] + " "):
                fails.append(
                    f"17 주어: 1장 {k} — «{ln}» 에 **무엇이** 아닌지가 없다. "
                    "훅은 headline 이 2인칭이라 주어 없는 줄이 부모 얘기로 읽힌다")

    # 16. 은유 금지 표현 (2026-08-07 신설 — brand/voice.md §1-5 톤 기준선 B)
    #   규칙 13은 [[ ]] 로 감싼 개념어만 센다. 마크업 없는 은유("이야기의 마지막 줄")는
    #   그냥 통과했다. 반려된 표현을 목록에 쌓아 기계로 막는다.
    #   목록에 없는 **새** 은유는 copy-referee 에이전트가 잡는다 — 이 규칙만으론 안 된다.
    banned = load_banned()
    for n, k, v, _ in fields:
        for phrase, why, alt in banned:
            if phrase in v:
                fails.append(f"16 은유: {n}장 {k} — «{phrase}» ({why}). 대안: {alt}")

    # 15. 훅 제목이 렌더에서 3줄로 밀리지 않는가 (2026-08-07 신설 · 2026-08-15 재조준)
    #   `headline` 은 92px 이라 한 줄에 한글 9자쯤밖에 안 들어간다(2026-08-07 풀블리드 훅
    #   기준). 소스에 \n 이 하나여도 줄이 길면 브라우저가 3줄로 접는다 — 줄 수만 세는
    #   규칙은 이걸 못 잡았고, 실제로 4편 중 3편이 3줄로 나왔다. 폭을 재서 막는다.
    #   원래 폭 = 1080 - 좌우 104px 여백. 글자폭은 실측 근사치다(정확한 조판이 아니라 하한선).
    #   2026-08-15 재조준: 훅이 종이 2슬롯(배지+제목)으로 바뀌며(Task 1, 커밋 9d03538)
    #   여백·서체가 통째로 바뀌었다 — 종이 안쪽 여백 84px·제목 72px·letter-spacing -.025em.
    #   새 폭 = 1080 - 84×2 = 912px. 자당 폭은 72px × (1 - .025) ≈ 70.2px 의 하한 근사로
    #   70을 쓴다. `punch`는 더 이상 1장에 렌더되지 않으므로(설계 스펙 §3 "폐지되는 슬롯")
    #   검사에서 뺀다.
    #   🔴 2026-08-15 재리뷰에서 바로잡음: 자당 가중치는 한글 70이 최대이고 라틴·전각(35)·
    #   공백(23)은 그보다 낮다 — "라틴·전각 혼용을 대비한 하한선"이라던 이전 서술은 반대로
    #   틀렸다(혼용 입력은 오히려 폭이 더 낮게 잡힌다). 규칙 20(≤12자)을 통과한 줄은
    #   최대 12×70=840px 이라 912px 를 넘을 수 없으므로, **규칙 15는 headline에 대해
    #   지금 독립적으로 발화하지 않는다.** 그런데도 지우지 않고 남기는 이유는 하나뿐이다:
    #   규칙 20의 글자 수 상한이 다시 오르면 이 규칙이 되살아난다 — 그 상한은 이번 건에서만도
    #   13→12로 한 번 움직였다(scripts/check-slides.py 규칙 20 참고). 지운 뒤 상한이 오르면
    #   이 폭 게이트를 처음부터 다시 설계해야 한다.
    #   🔴 2026-08-15 재리뷰 F1: 위 재조준은 1장의 **타입**을 안 가리고 상수를 통째로
    #   갈아끼웠다. 그런데 렌더러는 타이포형 훅을 `cover` 타입으로도 지원한다
    #   (brand/templates/cardnews.html:632, "1장은 타입이 hook이든 cover든 훅이므로" —
    #   :559-560의 2026-08-06 주석). cover 의 `.headline`은 이번 개정에서 **안 바뀌었다**:
    #   여전히 92px(:401)이고 `padding-right: 260px`(:412)이 걸려 가용 폭이 약 612px다.
    #   그리고 규칙 20은 타입이 정확히 `hook`인 장만 본다(`s.get("type") != "hook"`) —
    #   cover 는 규칙 20의 보호를 받지 못하므로 규칙 15가 cover 경로의 유일한 방어선이다.
    #   상수를 새 훅 규격(912/70)으로 일괄 적용하면 cover 장에는 실제 가용폭(≈612px)보다
    #   훨씬 느슨한 상한이 걸려, 규칙 15가 애초에 생긴 이유(2026-08-07, 4편 중 3편이
    #   3줄로 밀림)로 되돌아간다. 그래서 1장의 타입으로 상수를 가른다:
    #   type == "hook" → 새 값(912/70, 이번 개정 그대로) · 그 외(cover 등) → 옛 값
    #   (872/90, 2026-08-07 원안 그대로 — cover 렌더가 안 바뀌었으므로 옛 게이트가 맞다).
    hook1_type = slides[0].get("type") if slides else None
    if hook1_type == "hook":
        HOOK_W, per, char_limit_msg = 912, 70, "12"   # 72px × (1 - .025em 근사) 한글 한 글자
    else:
        HOOK_W, per, char_limit_msg = 872, 90, "9"    # cover — 92px 풀블리드 훅, 안 바뀜
    for n, k, v, _ in fields:
        if n != 1 or k != "headline":
            continue
        for ln in v.split("\n"):
            w = sum(per if "\uac00" <= c <= "\ud7a3" else (23 if c == " " else per // 2)
                    for c in ln)
            if w > HOOK_W:
                fails.append(
                    f"15 훅 폭: 1장 {k} «{ln}» 이 한 줄에 안 들어간다(추정 {w}px > {HOOK_W}px)"
                    f" — 렌더에서 3줄로 밀린다. 한글 {char_limit_msg}자 안쪽으로 줄일 것")

    # 13. 개념어 사슬 — 한 개념을 여러 낱말로 돌려쓰지 않는다 (2026-08-07 신설)
    #   사고: 「마지막 줄 / 결론 / 앞부분 / 장면」 넷이 전부 같은 뜻이었다. 매 장 새 낱말을
    #   배워야 해서 아무도 못 알아들었다. humanizer §11 Elegant Variation 그대로인데,
    #   humanizer 는 필드 단위로만 봐서 편 전체를 관통하는 낱말을 못 본다.
    #   1장(훅)·마지막 장(CTA)은 개념 전개가 아니라 호명이라 세지 않는다.
    concepts = {}
    for n, k, v, _ in fields:
        if n == 1 or n == len(slides):
            continue
        for w in re.findall(r"\[\[(.+?)\]\]", v):
            concepts.setdefault(w.strip(), []).append(f"{n}장")
    if not is_asset and len(concepts) > CONCEPT_MAX:
        detail = " · ".join(f"«{w}»({at[0]})" for w, at in concepts.items())
        fails.append(
            f"13 개념어: 본문에 서로 다른 개념어 {len(concepts)}개 (상한 {CONCEPT_MAX}) — {detail}. "
            "같은 뜻이면 한 낱말로 통일하고, 다른 뜻이면 한 편에 담지 말고 다음 편으로 뺀다")

    # 11~12. 캡션
    cf = os.path.join(folder, "caption.txt")
    if not os.path.exists(cf):
        if not is_asset:      # 자산(문서)은 캡션 없이 DM 으로 나간다
            fails.append("11 캡션: caption.txt 가 없습니다 (자동 게시가 실패한다)")
    else:
        cap = open(cf, encoding="utf-8").read()
        # 본문 = 구분선 앞. 예전엔 `#`(해시태그) 앞으로 잘랐지만 해시태그를 안 쓰기로
        # 하면서 기준이 사라졌다. 구분선은 성역이라 항상 있다.
        body = cap.split("\n—\n")[0].strip()
        # 연령·해요체는 캡션에도 똑같이 건다 — 슬라이드만 보면 캡션으로 새어 나간다
        for m in re.finditer(r"(\d)\s*[~\-–]\s*(\d)\s*세", body):
            if (m.group(1), m.group(2)) != ("4", "8"):
                fails.append(f"8 연령: 캡션 — «{m.group(0)}» (정본 4~8세)")
        for h in hapnida(body):
            fails.append(f"1 해요체: 캡션 — 합니다체 «{h}»")
        for phrase, why, alt in load_banned():
            if phrase in body:
                fails.append(f"16 은유: 캡션 — «{phrase}» ({why}). 대안: {alt}")

        # 11. 캡션 본문 = 질문 하나 (2026-08-07 사용자 확정)
        #   인스타는 두 줄쯤에서 "더보기"로 접힌다. 접히기 전에 보이는 건 첫 줄뿐이니
        #   거기에 질문을 놓고 끝낸다. 이야기는 이미 8장이 했다.
        #   (2026-08-04: 1,185자 캡션 사고 → 400자로 줄임 → 2026-08-07: 질문 하나로 확정)
        if len(body) > CAPTION_MAX:
            fails.append(f"11 캡션: 본문 {len(body)}자 (상한 {CAPTION_MAX}자 — 질문 하나만 쓴다)")
        if not body.endswith("?"):
            fails.append(f"11 캡션: 본문이 물음표로 안 끝난다 — «{body[-30:]}»")
        # 🔴 인용된 아이 대사 안의 물음표는 세지 않는다 (2026-08-07 오탐 수정).
        #   «아이가 “왜?”라고 물으면 뭐라고 답하세요?» 는 읽는 사람에게 던지는 질문이 하나다.
        #   우리 목소리는 아이 말을 자주 인용하므로 안 고치면 계속 걸린다.
        # 🔴 2026-08-26 완화 — 상한을 2개로 올린다. 사용자가 Buffer 에서 확정한 캡션 중 둘이
        #   갈림을 **물음표로 갈라** 썼다: 「바로 아니라고 하시나요? 먼저 이유를 물어보시나요?」.
        #   그건 질문이 둘인 게 아니라 **두 갈래를 나란히 세운 하나**다. 세 개부터가 진짜
        #   «헷갈리게 만드는 것»이라 거기서 막는다.
        outside = re.sub(r"[“\"'‘«][^”\"'’»]*[”\"'’»]", "", body)
        if outside.count("?") > 2:
            fails.append(f"11 캡션: 인용 밖 물음표가 {outside.count('?')}개 — 갈림 하나(최대 2문)로 쓴다")

        for name, needle in CAPTION_SANCTUARY:
            if needle not in cap:
                fails.append(f"12 캡션 성역: {name} 블록이 없습니다")

        # 12. 해시태그의 «자리» — 편의 날짜가 정한다.
        #   ADR-0014(2026-08-15) 「첫 댓글에 3~5개」 → **ADR-0031(2026-08-18)이 뒤집었다**:
        #   「캡션 맨 끝 한 줄. 첫 댓글에서는 뺀다」. 0031 은 옛 편의 소급을 면제했다.
        #   🔴 2026-08-23 실측: 이 규칙이 **0014 시절 그대로**여서, ADR-0031 대로 만든 편을
        #      「캡션에 해시태그가 있다」로 **실패시켰다.** 폐기된 결정을 기계가 강제하면
        #      옳은 산출물이 통과할 수 없다 — 규칙이 없는 것보다 나쁘다.
        #   🔴 브리프 원문은 "규칙 17"이라 적었으나 이 파일엔 이미 규칙 17(부정문 주어,
        #   2026-08-08 신설)이 있다 — 도달 패키지는 18~19로 밀어서 번호 충돌을 피한다.
        tags = cap.count("#")
        if _retro_exempt(folder):
            if tags:
                fails.append(f"12 해시태그: 캡션에 {tags}개 — 이 편은 옛 규격(ADR-0014)이라 첫 댓글로 간다")
        else:
            body_cap = cap.split("\n—\n")[0]
            if body_cap.count("#"):
                fails.append("12 해시태그: 캡션 «본문»에 해시태그 — 자리는 구분선 아래 맨 끝 한 줄입니다 (ADR-0031)")
            elif not tags:
                fails.append("12 해시태그: 캡션에 0개 — ADR-0031 이후 편은 캡션 맨 끝에 3~5개입니다")

    # 18~19. 도달 패키지 (ADR-0014 · 2026-08-15 신설)
    #   게시물이 사람에게 닿을 경로가 하나도 없어 3편의 도달이 0이었다. 그 경로를 여기서 강제한다.
    #   🔴 브리프 원문 번호는 17~18이지만, 이 파일은 이미 규칙 17(부정문 주어)을 쓰고 있어
    #   충돌한다 — 18~19로 밀었다.
    rf = os.path.join(folder, "reach.json")
    if not os.path.exists(rf):
        if not is_asset:      # 자산은 피드에 안 올라가므로 도달 설계가 없다
            fails.append("18 도달: reach.json 이 없습니다 (make-reach.py 로 만듭니다)")
    else:
        reach = json.load(open(rf, encoding="utf-8"))
        n = len(reach.get("hashtags", []))
        if not (3 <= n <= 5):
            fails.append(f"18 도달: 해시태그 {n}개 — 3~5개입니다 (ADR-0031 이 0014 에서 승계)")
        if not reach.get("alt", "").strip():
            fails.append("18 도달: alt(대체 텍스트)가 비어 있습니다 — 검색 표면이라는 전제는 미확인입니다(EXTERNAL-FACTS.md 미검증)")
        # 19. 키워드가 캡션에 실제로 들어 있는가.
        #   reach.json 에만 적고 캡션에 없으면 추천 분류에 아무 영향이 없다.
        #   절단 기준(구분선 앞 · strip)은 규칙 11의 `body = cap.split("\n—\n")[0].strip()`과
        #   동일해야 한다 — 두 곳이 갈리면 조용히 어긋난다.
        cap_body = ""
        if os.path.exists(cf):
            cap_body = open(cf, encoding="utf-8").read().split("\n—\n")[0].strip()
        for kw in reach.get("keywords", []):
            if kw not in cap_body:
                fails.append(f"19 도달: 키워드 «{kw}» 가 캡션 본문에 없습니다")
        if not reach.get("keywords"):
            fails.append("19 도달: 키워드가 0개입니다 — 추천 분류가 캡션을 읽습니다")

    # 20. 훅 제목은 2줄까지 (2026-08-15 신설)
    #   3줄이면 종이(912px)를 넘고, 한 줄이 길면 자동 줄바꿈이 일어나 결과적으로 3줄이 된다.
    #   ~~줄당 12자~~ 🔴 폐기(2026-08-16) — 사용자가 직접 고친 제목 11편(22줄)을 재보니
    #   6줄이 이 글자 수 상한에 걸렸는데, 실제 폭으로는 22줄 **전부** 통과했다
    #   (가장 긴 줄도 909px < 종이 안쪽 폭 912px). 원인은 이 셈법이 공백·따옴표를 한글과
    #   똑같이 "1글자"로 셌기 때문이다 — 실측 폭은 한글 70px, 공백 23px(≈1/3), 따옴표
    #   35px(≈1/2)로 서로 다르다(규칙 15 참고). 즉 글자 수는 틀린 잣대였고, 조판 폭을 직접
    #   재는 규칙 15가 이미 있었다(HOOK_W=912, 자당 70/23/35). 그래서 여기서는 줄 수만
    #   본다 — 3줄 방지는 이 규칙, 폭 방지는 규칙 15 하나로 역할을 나눈다.
    HOOK_MAX_LINES = 2
    for s in slides:
        if s.get("type") != "hook":
            continue
        lines = [ln for ln in str(s.get("headline", "")).split("\n") if ln.strip()]
        if len(lines) > HOOK_MAX_LINES:
            fails.append(f"20 훅: 제목 {len(lines)}줄 — {HOOK_MAX_LINES}줄까지입니다")

    # 36. 그림 프롬프트가 고정 캐스팅 시트를 따르는가 (2026-08-18 신설).
    #   🔴 실제 사고: 재고 편들의 아빠 프롬프트가 「하늘색 **셔츠**·**회색** 바지·**안경 없음**」
    #   이었는데 참조 시트(`brand/assets/character/README.md`)는 「둥근 안경·파란 니트·남색 청바지」
    #   다. 새 편이 옛 프롬프트를 복사해 쓰다가 구석 캐릭터컷(`dad-cut.png`, 시트를 따른다)만
    #   안경을 써서 **한 편 안에서 배우가 갈렸다.** 더 나쁜 건 그때 «시트를 따른 쪽»을
    #   드리프트로 오판해 지운 것이다 — 표가 한국어로만 있으면 프롬프트는 표를 안 읽는다.
    #   서명 낱말이 다 들어 있는지만 본다(문장 전체를 강제하면 장면 묘사를 못 쓴다).
    CAST_SIGN = {
        "Dad":   ["ROUND GLASSES", "KNIT SWEATER", "NAVY"],
        "Mom":   ["YELLOW CARDIGAN", "MINT DRESS"],
        "Milli": ["yellow raincoat", "red rain boots"],
    }
    # 🔴 소급 적용 안 함 (2026-08-19 사용자 판정 — 규칙 40 과 같은 기준일·같은 판정 함수,
    #   docs/audits/2026-08-19-density-labeling.md). 캐릭터 시트는 2026-08-18 확정이고, 렌더된
    #   옛 그림은 실제로 시트와 **다르다**(아빠: 안경 없음·니트 아닌 칼라·단추 셔츠·회색 바지·
    #   수염). 그런데도 프롬프트만 여기서 고쳐 통과시키지 않는다 — 그러면 게이트는 초록이 되고
    #   그림은 그대로 옛 아빠다. 그건 규칙 36 이 막으려던 «표는 있는데 그림이 다른» 그 사고를
    #   게이트 통과용으로 재현하는 것이다. 피드에 아빠가 두 모습으로 남는 대가는 사용자가 이미
    #   보고 받아들였다(2026-08-19 판정) — 새로 그리기 전엔 재고를 그대로 둔다. 새 편은 그대로
    #   걸린다: 이 면제는 옛 프롬프트 텍스트에만 적용되고, 다시 렌더할 때는 시트를 따라야 한다.
    if date_exempt:
        warns.append("36 캐스팅(면제): 이 편은 규칙 신설(2026-08-19) 이전이라 건너뜁니다 — "
                     "소급 적용 안 함")
    else:
        for i, s in enumerate(slides):
            pr = s.get("imgPrompt")
            if not isinstance(pr, str) or not pr.strip():
                continue
            for who, signs in CAST_SIGN.items():
                if who not in pr:
                    continue
                miss = [t for t in signs if t.lower() not in pr.lower()]
                if miss:
                    fails.append(f"36 캐스팅: {i+1}장 imgPrompt 의 «{who}» 에 시트 서명이 빠졌습니다 — "
                                 f"{', '.join(miss)}. 프롬프트는 옛 편에서 복사하지 말고 "
                                 "`brand/assets/character/README.md` 의 영문 서명에서 가져옵니다")

    # 39. 화면에 선 사람은 **표정을 연기한다** (2026-08-19 사용자 지시 신설).
    #   지시: 「엄마 아빠 표정도 카드뉴스·릴스 상황을 잘 반영하게. 우리 릴스·카드뉴스는
    #   표정연기가 제일 중요하다, 일순위로 해」.
    #
    #   🔴 왜 기계로 보나: 표정은 **적게 만들면 안 적는다.** 릴스는 그래서 파생으로 갔는데
    #      (`brand/acting-map.json`), 카드뉴스의 `imgPrompt` 는 작가가 손으로 쓰는 자유문이라
    #      파생할 자리가 없다. 실제로 재고 두 편의 CTA 장에서 밀리 몫이 「laughing too」
    #      한 마디였다 — 그게 모델이 지시 없이도 그리는 **기본 얼굴**이라 사실상 빈칸이다.
    #
    #   합격선은 **눈썹·입·눈 중 두 갈래**다. 하나면 「smiling」 한 마디로 통과하는데
    #   그 한 마디가 바로 병이다. 둘을 요구하면 작가가 «얼굴이 무엇을 하는지»를 쓰게 된다.
    #   (릴스 프롬프트가 「eyebrows and mouth line first」로 같은 두 갈래를 세운다.)
    #
    #   🔴 **이 규칙이 못 보는 것** (다음 사람이 과신하지 않게 적어둔다):
    #      · 표정이 **상황과 맞는지** 못 본다 — 급한 아침에 「눈썹을 올리고 활짝 웃는」도 통과한다
    #      · 그려진 그림을 못 본다. 프롬프트에 썼다고 모델이 그렸다는 뜻이 아니다(층 2가 본다)
    #      · 사람 이름이 안 적힌 프롬프트는 건너뛴다
    #   그래서 **이미 구운 그림은 경고**다 — 되박으면 규칙 37(프롬프트 동기화)이 깨지고,
    #   고치려면 다시 구워야 한다. 아직 안 구운 프롬프트만 하드 실패다(그때가 고칠 때다).
    #   🔴 **단어 경계로 본다.** 처음에 `brow` 를 부분일치로 잡았더니 «SHORT DARK **BROWN**
    #      hair» 가 눈썹으로 세어졌다 — 거의 모든 프롬프트에 머리색이 있으니 규칙이 통째로
    #      무력해진다(재고 편 검증에서 부모가 전부 «눈썹 있음»으로 나왔다).
    FACE_PARTS = {
        "눈썹": r"\beyebrows?\b|\bbrows?\b",
        "입": r"\bmouth\b|\blips?\b|smil|grin|frown|laugh|\bteeth\b|\btongue\b",
        "눈": r"\beyes?\b|\bgaze\b|wide-eyed|squint|eyelid|\btears\b",
    }
    for i, s in enumerate(slides):
        pr = s.get("imgPrompt")
        if not isinstance(pr, str) or not pr.strip():
            continue
        hits = sorted((m.start(), who) for who in CAST_SIGN
                      for m in re.finditer(r"\b" + who + r"\b", pr))
        by_who = {}
        for k, (pos, who) in enumerate(hits):
            end = hits[k + 1][0] if k + 1 < len(hits) else len(pr)
            by_who.setdefault(who, "")
            by_who[who] += " " + pr[pos:end].lower()
        # 이미 구운 그림인가 — 규칙 37 과 같은 근거(생성기가 남기는 프롬프트 파일)를 쓴다
        ref = s.get("img") or s.get("art")
        baked = bool(ref and str(ref).startswith("/assets/") and os.path.exists(
            os.path.join("brand", "assets",
                         os.path.splitext(os.path.basename(str(ref)))[0] + ".prompt.txt")))
        for who, body in by_who.items():
            got = [k for k, pat in FACE_PARTS.items() if re.search(pat, body)]
            if len(got) >= 2:
                continue
            msg = (f"39 표정: {i+1}장 imgPrompt 의 «{who}» 에 표정이 안 적혔습니다 "
                   f"(찾은 것: {'·'.join(got) or '없음'}) — 눈썹·입·눈 중 **두 갈래**를 "
                   f"씁니다. 「laughing too」처럼 한 마디면 모델이 기본 얼굴을 그립니다. "
                   f"표정연기가 이 계정의 1순위입니다")
            if baked:
                warns.append(msg.replace("39 표정:", "39 표정(경고·이미 구움):")
                             + " — 고치려면 그림을 다시 구워야 합니다(규칙 37)")
            else:
                fails.append(msg)

    # 34. `big` 장의 큰 줄도 폭으로 잰다 (2026-08-18 신설).
    #   🔴 규칙 15(폭)는 `hook.headline` 에만 걸려 있었다. 그래서 `big.line` 은 **소스가 2줄이면
    #   통과**하고, 렌더에서 브라우저가 접어 3줄이 돼도 아무도 못 잡았다 — 실제로 났다:
    #   「아이가 상상력을 통해 지어냈기 때문이에요」가 1468px 로 가용폭 904px 의 1.6배였다.
    #   `big` 은 «전면 한 문장, 숨 고르는 장»이라 3줄이 되면 그 장의 존재 이유가 사라진다.
    #   실측 규격: font-size 76px · letter-spacing -1.5px · `--safe` 88px 양쪽
    #   → 가용폭 1080-176 = 904. 자당 폭은 한글 74(76 에서 자간 보정) · 공백 25 · 그 외 38.
    BIG_W, BIG_KO, BIG_SP, BIG_ETC = 904, 74, 25, 38
    for i, s in enumerate(slides):
        if s.get("type") != "big":
            continue
        for ln in str(s.get("line", "")).split("\n"):
            if not ln.strip():
                continue
            w = sum(BIG_KO if "가" <= c <= "힣" else (BIG_SP if c == " " else BIG_ETC) for c in ln)
            if w > BIG_W:
                fails.append(f"34 큰 줄: {i+1}장 «{ln}» 이 폭 {w} — 한계 {BIG_W} 입니다. "
                             "렌더에서 한 줄이 더 접혀 3줄이 됩니다 (big 은 전면 한 문장입니다)")

    # 21. 성과·서열 언어 금지 (2026-08-16 신설 — 이식 규칙 T4)
    #   근거: 같은 카테고리 안에서 브랜드가 두 축으로 갈린다.
    #     놀이 축 — Toca Boca "게임이 아니라 디지털 장난감"·"규칙도 레벨도 정해진 결말도 없다"
    #     성과 축 — 밀크T "1등 교과서가 만든 스마트학습"·"최상위권의 공식"
    #   우리는 N원 단일가에 성적을 약속하지 않는 창작 제품이라 성과 축에서 이길 근거가 없다.
    #   판정 일정과 합격선은 docs/SCORECARD.md 규칙 원장 T4 가 권위다.
    #
    #   🔴 목록을 좁게 잡았다. "완성"·"점수" 같은 낱말은 우리 맥락에서 멀쩡히 쓰인다
    #   ("아이가 이야기를 완성했어요"). **서열·성취를 재는 말만** 넣는다 —
    #   넓은 금지어는 카피를 죽이고, 죽은 게이트는 곧 꺼진다.
    RANK_WORDS = [
        "1등", "일등", "최상위", "상위권", "등수", "석차",
        "레벨업", "선행학습", "학습 효과", "학습효과", "경쟁력", "실력 향상",
    ]
    rank_hits = []
    for n, k, v, _ in fields:
        for w in RANK_WORDS:
            if w in v:
                rank_hits.append(f"{n}장 {k}: «{w}»")
    if os.path.exists(cf):
        cap_all = open(cf, encoding="utf-8").read()
        for w in RANK_WORDS:
            if w in cap_all:
                rank_hits.append(f"캡션: «{w}»")
    for hit in rank_hits:
        fails.append(f"21 놀이 언어: 성과·서열 표현 — {hit} (SCORECARD T4)")

    # ── 라벨 게이트 (2026-08-16 신설 — SCORECARD 층 1의 절반은 라벨 강제다) ──
    #   무엇을 썼는지 안 적으면 도달 데이터가 와도 편을 가를 수 없다.
    #   금지가 아니라 **기록 강제**라 카피를 제약하지 않는다.
    # 🔴 2026-08-18 라운드 2: non-dict 최상위 JSON(문법은 맞지만 dict 가 아님)이면
    #   `.get()`이 그대로 죽는다 — 규칙 5와 같은 버그 클래스다. 이 블록이 meta.json 을
    #   세 번째 읽는 구조 자체는 손대지 않는다(리뷰가 이번 라운드 범위 밖으로 지정) —
    #   크래시만 같은 방식(isinstance 가드)으로 막는다. 규칙 5의 크래시가 없어지면서
    #   실행이 여기까지 도달하게 됐고, 라운드 2 필수 테스트(non-dict 무크래시)가 이 블록을
    #   거친다 — 안 막으면 그 테스트를 통과시킬 수 없다.
    meta = {}
    mp = os.path.join(folder, "meta.json")
    if os.path.exists(mp):
        try:
            parsed22 = json.load(open(mp, encoding="utf-8"))
        except (OSError, ValueError):
            parsed22 = None
        if isinstance(parsed22, dict):
            meta = parsed22
    series = str(meta.get("series", "")).upper()

    # 22. 훅 유형 라벨 (T2)
    hook_slide = slides[0] if slides else {}
    if hook_slide.get("type") in ("hook", "cover"):
        ht = str(hook_slide.get("hook_type", "")).strip()
        if not ht:
            fails.append("22 라벨: 1장에 hook_type 이 없습니다 — "
                         "라벨이 없으면 도달 데이터가 와도 훅 유형을 못 가릅니다 (SCORECARD T2)")
        else:
            valid = load_hook_types()
            if not valid:
                warns.append("22 라벨: SWIPE-FILE 후킹 라이브러리를 못 읽어 hook_type 값 검사를 건너뜁니다")
            elif re.sub(r"\s+", "", ht) not in valid:
                fails.append(f"22 라벨: hook_type «{ht}» 가 SWIPE-FILE 후킹 라이브러리에 없습니다 — "
                             "새 유형이면 그 표에 줄을 먼저 추가하세요")

    # 40. 훅 레이아웃 라벨 (2026-08-19 신설 — ADR-0038 뒤 사용자 지적).
    #   🔴 왜 필수인가: A9(로테이션)는 `if hook_layout:` 가드 안에 있어서 **값이 있을 때만**
    #   발화한다. 그래서 필드를 그냥 빼면 게이트가 한 마디도 안 하고 템플릿이 조용히 H1 으로
    #   떨어뜨린다 — 훅이 옛날처럼 하나로 돌아간다. 다양성이 «강제»가 아니라 «성의»에 달리면
    #   바쁜 날 한 번 빠지고 그다음부터 안 적힌다.
    #   형제 필드 hook_type 은 규칙 22 가 이미 같은 방식으로 막고 있다 — 그 모양에 맞춘다.
    #   🔴 `cover` 는 제외한다. 템플릿에서 hook_layout 을 읽는 건 `s.type === "hook"` 분기
    #      하나뿐이고 cover 분기는 아예 안 읽는다(R7 이 같은 이유로 == "hook" 을 썼다).
    if hook_slide.get("type") == "hook":
        hl_label = str(hook_slide.get("hook_layout", "")).strip()
        if not hl_label:
            fails.append("40 훅 레이아웃: 1장에 hook_layout 이 없습니다 — "
                         f"{', '.join(LAYOUTS_OK)} 중 하나를 적으세요. 비워두면 A9 가 안 걸리고 "
                         "H1 으로 조용히 렌더돼 훅이 매번 같아집니다 "
                         "(고르는 법: .claude/skills/make-cardnews/SKILL.md Phase 4-1)")
        elif hl_label == "H5" and " " not in str(hook_slide.get("imgPos", "")).strip():
            # H5 는 보이는 폭이 460px 뿐이라 가로값이 없으면 밀리가 종이 패널에 가린다.
            # 템플릿이 trim 먼저 하므로(cardnews.html) 여기서도 trim 뒤에 공백을 본다.
            fails.append("40 훅 레이아웃: H5 인데 imgPos 에 가로값이 없습니다 — "
                         "밀리가 종이에 가립니다. "
                         "`python3 scripts/measure-hook-art.py <훅 그림>` 의 H5 imgPos 값을 "
                         '"91% 44%" 꼴로 적으세요(가로는 측정값, 세로는 44%)')

    # 26. CTA 약속 라벨 (T5) — negative(안 하는 것) | regular(정기성) | none
    cta_slide = next((s for s in slides if s.get("type") == "cta"), None)
    if cta_slide is not None:
        cp = str(cta_slide.get("cta_promise", "")).strip()
        if cp not in ("negative", "regular", "none"):
            fails.append(f"26 라벨: cta 장의 cta_promise 가 «{cp or '없음'}» 입니다 — "
                         "negative|regular|none 중 하나여야 합니다 (SCORECARD T5)")

    # 40. 정보 밀도 (T17) — 「검색하면 나오는 말」로만 본문을 채웠는가
    #   🔴 기계는 «검색하면 나오나»를 판정할 수 없다. 그건 manuscript-referee 가 본다.
    #   여기서 막는 건 두 가지뿐이다 — 라벨만 적고 본문엔 없는 것(유령 인용),
    #   출처가 레포에 없는 파일을 가리키는 것(유령 출처). score-rules.py 의
    #   「유령 배선」 검사와 같은 클래스다.
    #   적용 범위 — 정보형 R1~R6 과 역질문형 R8([ADR-0028]). 둘 다 「구체적인 말 한마디」로
    #   착지해서 «검색하면 안 나오는 항목»을 놓을 자리가 있다. 빠지는 건 토론형 R7 하나뿐이다 —
    #   처방을 안 주는 게 설계라 그 자리가 구조적으로 없다(RECIPES.md 토론형 절).
    #   근거: docs/audits/2026-08-19-density-labeling.md — 재고 0/16
    #   🔴 startswith("R") 도, 옛 정규식 R[1-6] 도 쓰지 않는다. 앞쪽은 R7 까지 끌어들이고,
    #   뒤쪽은 R8 을 조용히 빠뜨렸다(리뷰 2026-08-19) — 밀도 감사가 분모에 넣어 둔 편이었다.
    #   아는 값을 전부 적고 **모르는 값은 실패**시킨다. R9 가 생기면 여기도 같이 고친다.
    #   🔴 라벨을 못 읽으면 실패다 — 예전엔 조용히 건너뛰어서 «meta.json 을 지우는 쪽»이
    #   라벨을 쓰는 쪽보다 쌌다(빈 meta.json 하나로 초록불이 떴다). 릴스 쪽 S11(format
    #   누락·미지값 거절)과 같은 형태로 맞춘다. «없다»와 «깨졌다»는 규칙 5와 같은 말로 가른다.
    #   🔴 `kind == "intro"` 만 규칙 전체를 안 탄다 (2026-08-19 사용자 판정). 프로필 고정
    #   핀 커버 3칸은 흐름 레시피가 아니라 «레이아웃 고정 한 세트»라 `recipe` 가 설계상 없다
    #   (ADR-0024). 위 fail-closed 를 그대로 두면 daily-run.sh 가 매일 그 초안에서 죽는다.
    #   🔴 **이건 새 오프 스위치가 아니다.** 차이는 «지운 필드»와 «선언한 계급»이다 —
    #   `recipe` 를 지우는 데는 아무 대가가 없었고(그게 구멍이었다, 그대로 닫아 둔다),
    #   `kind:"intro"` 를 사칭하면 값을 치른다: 규칙 2-1 이 intro 를 **3편으로 못박고**
    #   (`n_intro > 3` 실패), A1·A3·A4·A6·A7·A8 로테이션이 통째로 꺼지며(위 150행 주석),
    #   규칙 2(제품 언급 위치)의 intro 예외까지 같이 딸려온다. 밀도를 피하려고 켤 라벨이 아니다.
    KNOWN_RECIPES = ("R1", "R2", "R3", "R4", "R5", "R6", "R7", "R8")
    NO_DENSITY_RECIPES = ("R7",)
    recipe = str((meta_obj or {}).get("recipe", "")).strip().upper()
    # 🔴 소급 적용 안 함 (2026-08-19 사용자 판정 — 「40 밀도 이거는 필요없어 너무 과한 거
    #   같아」→ 옛 재고는 면제, 규칙은 새 편부터 살린다. docs/audits/2026-08-19-density-labeling.md
    #   말미). 신설일 이전 편은 이 규칙을 몰랐던 채로 이미 나갔다 — 재고를 규칙으로 반려하지
    #   않는다. `date_exempt` 는 함수 앞머리에서 한 번만 판정한다(규칙 36 과 공유).
    EXEMPT_NOTICE = ("40 밀도(면제): 이 편은 규칙 신설(2026-08-19) 이전이라 건너뜁니다 — "
                     "소급 적용 안 함")
    if kind == "intro":
        pass   # 적용 범위 밖 — 아래 어느 갈래도 안 탄다 (ADR-0024 핀 커버)
    elif recipe not in KNOWN_RECIPES:
        if date_exempt:
            warns.append(EXEMPT_NOTICE)
        elif not os.path.exists(mj):
            why = "meta.json 이 없습니다"
        elif meta_broken:
            why = "meta.json 을 읽을 수 없습니다(문법 오류 또는 객체가 아님)"
        elif not recipe:
            why = "meta.json 에 recipe 가 없습니다"
        else:
            why = f"meta.json 의 recipe 가 «{recipe}» 입니다"
        if not date_exempt and not is_asset:
            fails.append(f"40 밀도: {why} — 레시피 라벨은 필수입니다. "
                         f"{'|'.join(KNOWN_RECIPES)} 중 하나를 적으세요. 라벨이 없으면 "
                         "밀도를 걸어야 하는 편인지 판정할 수 없습니다 (SCORECARD T17)")
    elif recipe not in NO_DENSITY_RECIPES:
        DENSITY_KINDS = ("quote", "threshold", "caveat", "observation")
        # 🔴 출처는 «레포에 있는 아무 파일»이 아니라 **근거 원장**이다. SWIPE-FILE T17 이
        #   이식을 번역한 문장이 「출처를 레포 원장(`data/trends/` 질문 원문 · `EXTERNAL-FACTS`)
        #   으로 갈고」인데, 이 검사가 없을 때는 `README.md` 도 통과했다 — 출처 칸이 장식이 된다.
        #   감사 리포트(`docs/audits/`)도 원장으로 친다.
        DENSITY_LEDGERS = ("data/trends/", "docs/EXTERNAL-FACTS.md", "docs/audits/")
        dens = (meta_obj or {}).get("density")
        if date_exempt:
            warns.append(EXEMPT_NOTICE)
        elif not isinstance(dens, dict):
            fails.append("40 밀도: meta.json 에 density 가 없습니다 — "
                         "본문에 «검색하면 안 나오는 것» 한 줄과 그 출처를 적으세요 (SCORECARD T17)")
        else:
            dk = str(dens.get("kind", "")).strip()
            claim = str(dens.get("claim", "")).strip()
            src = str(dens.get("source", "")).strip()
            if dk not in DENSITY_KINDS:
                fails.append(f"40 밀도: density.kind 가 «{dk or '없음'}» 입니다 — "
                             f"{'|'.join(DENSITY_KINDS)} 중 하나여야 합니다")
            if not claim:
                fails.append("40 밀도: density.claim 이 비었습니다 — 본문의 그 문장을 그대로 적으세요")
            else:
                body = "".join(v for _, _, v, _ in fields)
                if _norm_ws(claim) not in _norm_ws(body):
                    fails.append(f"40 밀도: density.claim «{claim}» 이 본문에 없습니다 — "
                                 "라벨만 있고 화면엔 없으면 밀도가 아닙니다")
            if not src:
                fails.append("40 밀도: density.source 가 비었습니다 — 근거 파일 경로를 적으세요")
            else:
                # 🔴 리뷰 지적(2026-08-19): os.path.join(ROOT, src) 는 src 가 절대경로면
                #   ROOT 를 버리고 src 를 그대로 쓴다(Python 표준 동작) — "/etc/hosts" 가
                #   그대로 통과했다. "../" 상위 이동도 마찬가지로 레포를 벗어난다. 둘 다
                #   realpath 로 풀어(심볼릭 링크도 같이 해소) ROOT 포함 여부로 막는다 —
                #   존재 여부보다 **레포 안**인지를 먼저 본다. 검사가 없는 것보다,
                #   레포 밖 파일을 "출처 확인됨"으로 통과시키는 쪽이 더 나쁘다.
                real_root = os.path.realpath(ROOT)
                real_src = os.path.realpath(os.path.join(ROOT, src))
                inside = real_src == real_root or real_src.startswith(real_root + os.sep)
                if os.path.isabs(src) or not inside:
                    fails.append(f"40 밀도: density.source «{src}» 가 레포 밖입니다 — "
                                 "절대경로·상위 이동(../)은 못 씁니다. 근거는 레포 안 파일이어야 "
                                 "합니다 (절대룰 7)")
                elif not os.path.exists(real_src):
                    fails.append(f"40 밀도: density.source «{src}» 가 레포에 없습니다 — "
                                 "출처 없는 밀도는 절대룰 7 위반입니다")
                elif not os.path.relpath(real_src, real_root).startswith(DENSITY_LEDGERS):
                    fails.append(f"40 밀도: density.source «{src}» 가 근거 원장이 아닙니다 — "
                                 f"{' · '.join(DENSITY_LEDGERS)} 아래여야 합니다. "
                                 "근거 원장이 아니면 출처가 아닙니다 (절대룰 7)")

    # 24. 아이 호칭 금지 (T1) — 수신자는 부모다
    #   🔴 인용 대사는 건너뛴다. `script`의 lines·`quote`의 said 는 아이·부모가 실제로 하는
    #   말이라 거기서 아이를 부르는 건 정상이다. 서술문에서 독자를 아이로 부르는 것만 잡는다.
    KID_ADDRESS = ["친구들", "어린이 여러분", "얘들아", "우리 친구", "여러분!"]
    QUOTED_KEYS = {"lines", "said", "after", "bad", "good", "items", "a", "b"}
    for n, k, v, _ in fields:
        if k in QUOTED_KEYS:
            continue
        for w in KID_ADDRESS:
            if w in v:
                fails.append(f"24 화자: {n}장 {k} 가 아이를 부릅니다 — «{w}». "
                             "수신자는 부모입니다 (SCORECARD T1)")

    # 23·25. 시리즈 B(아이 창작 쇼케이스) 전용 게이트
    #   🔴 시리즈 A(부모 조언)에는 안 건다. T6·T3 둘 다 근거가 **캐릭터 주도 시리즈**에서 나왔고
    #   (핑크퐁 캐릭터별 채널 · Things I Have Drawn 병치), 재고 11편은 전부 A다.
    #   유예가 아니라 적용 범위다 — 날짜로 봐주면 규칙이 흐려진다.
    if series == "B":
        # 23. 밀리 고유명 (T6)
        cap_txt = open(cf, encoding="utf-8").read() if os.path.exists(cf) else ""
        cta_txt = json.dumps(cta_slide, ensure_ascii=False) if cta_slide else ""
        if "밀리" not in cap_txt and "밀리" not in cta_txt:
            fails.append("23 고유명: 시리즈 B인데 캡션·CTA 어디에도 «밀리» 가 없습니다 — "
                         "캐릭터는 고유명으로 앞세웁니다 (SCORECARD T6)")

        # 25. 원본↔결과 병치 (T3)
        has_pair = any(s.get("type") in ("compare", "before_after") for s in slides)
        if not has_pair:
            fails.append("25 병치: 시리즈 B인데 원본→결과를 나란히 놓는 장(compare)이 없습니다 — "
                         "병치를 빼면 감탄이 안 납니다 (SCORECARD T3, 실측 2,600배)")

    # ── 27~30. 토론형 게이트 (2026-08-18 신설 — ADR-0022) ────────────────
    #   토론은 «댓글 남겨주세요»로 안 난다. 반대편이 있는 주제 + 판정하지 않는 착지,
    #   이 둘이 구조로 서 있을 때만 난다. 그 구조를 여기서 강제한다.
    recipe = str(meta.get("recipe", "")).strip().upper()
    fork_at = [i + 1 for i, t in enumerate(types) if t == "fork"]

    # 27. 갈림길 두 갈래는 서로 같은 무게여야 한다.
    #   한쪽이 길거나 한쪽에만 강조가 붙으면 부모가 "정답은 저쪽"으로 읽는다.
    #   `compare` 를 라벨만 바꿔 쓰지 못하게 한 것과 같은 이유다(ADR-0022 조항 3).
    for i, s in enumerate(slides):
        if s.get("type") != "fork":
            continue
        n = i + 1
        a, b = str(s.get("a", "")), str(s.get("b", ""))
        if not a.strip() or not b.strip():
            fails.append(f"27 갈림: {n}장 fork 에 a·b 두 갈래가 다 있어야 합니다")
            continue
        la, lb = len(a.replace("\n", "")), len(b.replace("\n", ""))
        for side, ln in (("a", la), ("b", lb)):
            if ln > FORK_MAX:
                fails.append(f"27 갈림: {n}장 fork.{side} 가 {ln}자 (상한 {FORK_MAX}자) — 칸을 넘칩니다")
        if abs(la - lb) > FORK_DIFF:
            fails.append(f"27 갈림: {n}장 fork 두 갈래 길이 차 {abs(la - lb)}자 "
                         f"(상한 {FORK_DIFF}자, a={la} b={lb}) — 긴 쪽이 정답으로 읽힙니다")
        for side, tag in (("aTag", s.get("aTag")), ("bTag", s.get("bTag"))):
            if tag and len(str(tag).replace("\n", "")) > FORK_TAG_MAX:
                fails.append(f"27 갈림: {n}장 fork.{side} 라벨이 {len(str(tag))}자 "
                             f"(상한 {FORK_TAG_MAX}자) — 한 줄 라벨입니다")
        # 강조가 한쪽에만 있으면 그게 정답 표시다. 둘 다 없거나 둘 다 있어야 한다.
        emph = lambda t: bool(re.search(r"==.+?==|\[\[.+?\]\]|\*\*.+?\*\*", t))
        if emph(a) != emph(b):
            fails.append(f"27 갈림: {n}장 fork — 강조(==·[[ ]]·**)가 한쪽에만 있습니다. "
                         "한쪽만 강조하면 정답 표시로 읽힙니다")

    # 28. 토론형 레시피와 fork 는 서로를 요구한다.
    #   ①R7 인데 처방(list·checklist)으로 착지하면 댓글에 쓸 말이 없어진다
    #   ②fork 가 있는데 레시피가 R7 이 아니면 이력·다양성 판정(A1)이 이 편을 정보형으로 센다
    if recipe == DEBATE_RECIPE:
        if len(fork_at) != 1:
            fails.append(f"28 토론형: {DEBATE_RECIPE} 인데 fork 장이 {len(fork_at)}개입니다 — 정확히 1개입니다")
        presc = [f"{i+1}장({t})" for i, t in enumerate(types) if t in ("list", "checklist")]
        if presc:
            fails.append(f"28 토론형: {DEBATE_RECIPE} 인데 처방 착지가 있습니다 — {', '.join(presc)}. "
                         "list·checklist 는 토론형에서 쓰지 않습니다 (RECIPES R7)")
    elif fork_at:
        fails.append(f"28 토론형: fork 장({', '.join(str(x)+'장' for x in fork_at)})이 있는데 "
                     f"meta.recipe 가 «{recipe or '없음'}» 입니다 — fork 는 {DEBATE_RECIPE} 전용입니다")

    # 29. 첫 댓글은 **전 편** 필수다 (ADR-0022 조항 4 · 2026-08-18 확대).
    #   처음엔 토론형(R7)에만 걸었는데 그게 틀렸다 — **계정 자체가 부모들의 토론장**이다
    #   (「아이 말에 뭐라고 답할지 같이 정해요」). 정보형 편의 첫 댓글이 해시태그뿐이면
    #   그 편만 방송이 되고 계정 정체성이 편마다 갈린다.
    #   🔴 릴스는 이미 전 편 필수였다 — `check-storyboard.py` **S23**(`meta.ask`).
    #      카드뉴스만 R7 전용으로 좁아 있었던 것이고, 그게 이식 누락이다 (사용자 지적).
    #
    #   레시피에 따라 «무엇을 쓰나»가 다르다 (규격은 make-cardnews Phase 4-6-2):
    #     · 토론형 R7  — 우리 답. 한쪽을 고르고 이유를 짧게
    #     · 정보형 R1~R6 — 우리 집이 그 처방을 어떻게 썼는지 한 줄 + 각자 집을 여는 한 줄
    #   둘 다 «우리 얘기를 먼저 한다»가 같다. 요청(규칙 30)이 아니라 자기 얘기로 연다.
    mp_comment = os.path.join(folder, "comment.txt")
    # 🔴 «없어도 되는가»와 «없으니 읽지 마라»는 다르다. 앞엣것만 껐다가 아래 else 로
    #    흘러들어 없는 파일을 열고 죽었다 (2026-08-24 실측). 존재 여부로 먼저 가른다.
    # 🔴 **없어도 반려하지 않는다** (2026-09-04 · ADR-0087 이 첫 댓글을 폐지했다).
    #    이 요구는 ADR-0022 조항 4 위에 서 있었는데 그 조항의 «첫 댓글»이라는 자리 자체가
    #    사라졌다 — `ACCOUNTS.md` 는 「comment.txt 가 없는 것이 **정상**」이라고 적는다.
    #    카드뉴스 트랙이 멈춰 있는 동안(ADR-0152) 아무도 이 규칙을 밟지 않아 낡은 채
    #    남았고, ADR-0266 으로 인용편이 트랙을 다시 열자 **첫 편에서 바로 걸렸다** —
    #    ADR-0266 Consequences 가 「잠든 코드를 깨우면 규칙 낡음이 드러난다」고 적어 둔 그 자리다.
    #    🔴 **읽는 쪽은 남긴다.** 파일이 있으면 내용은 그대로 검사한다 — 재고 편에는 남아
    #    있고, 있는데 안 보는 것은 「없어도 된다」와 다른 얘기다.
    if not os.path.exists(mp_comment):
        pass
    else:
        if True:
            ctxt = open(mp_comment, encoding="utf-8").read()
            # 해시태그 줄은 답이 아니다(ADR-0014). 답 본문만 재서 «해시태그만 있는 첫 댓글»을 막는다.
            body_lines = [ln for ln in ctxt.splitlines() if ln.strip() and not ln.strip().startswith("#")]
            answer = "\n".join(body_lines).strip()
            if len(answer) < 20:
                fails.append(f"29 첫 댓글: 답 본문이 {len(answer)}자입니다 — 해시태그 말고 우리 답을 씁니다")
            hits = hapnida(answer)
            if hits:
                fails.append(f"29 첫 댓글: 합니다체 «{', '.join(hits)}» (절대룰 1)")
            # 해시태그의 «자리»는 규칙 12 와 같은 근거로 갈린다.
            #   옛 편(ADR-0014): comment.txt 가 붙여넣기용 완제품이라 해시태그가 들어간다.
            #     권위는 reach.json 하나이므로 «있어도 되지만 같아야 한다»로 막는다(P2).
            #   새 편(ADR-0031): 첫 댓글에서 **뺀다.** 있으면 자리가 둘이 된다.
            tag_line = " ".join(ln.strip() for ln in ctxt.splitlines() if ln.strip().startswith("#"))
            if not _retro_exempt(folder):
                if tag_line:
                    fails.append("29 첫 댓글: 해시태그가 있습니다 — ADR-0031 이후 편은 캡션 맨 끝입니다")
            elif tag_line and os.path.exists(rf):
                want = json.load(open(rf, encoding="utf-8")).get("first_comment", "")
                if tag_line.split() != str(want).split():
                    fails.append(f"29 첫 댓글: 해시태그가 reach.json 과 다릅니다 — "
                                 f"comment «{tag_line}» / reach «{want}» (권위는 reach.json)")

    # 30. 토론·공유·저장을 구걸하지 않는다 (ADR-0022 조항 5 · ADR-0013 조항 2).
    #   요청한다고 느는 게 아니다. 구조가 요구하지 않으면 안 움직인다.
    beg_hits = []
    for n, k, v, _ in fields:
        for w in BEG_PATTERNS:
            if w in v:
                beg_hits.append(f"{n}장 {k}: «{w}»")
    for label, path in (("캡션", cf), ("첫 댓글", os.path.join(folder, "comment.txt"))):
        if os.path.exists(path):
            txt = open(path, encoding="utf-8").read()
            for w in BEG_PATTERNS:
                if w in txt:
                    beg_hits.append(f"{label}: «{w}»")
    for hit in beg_hits:
        fails.append(f"30 구걸: 행동을 문구로 요청했습니다 — {hit}. "
                     "토론·공유는 구조로 만듭니다 (ADR-0022 조항 5)")

    # 33. 같은 질문을 두 번 던지지 않는다 (2026-08-18 신설 — 사용자 지적).
    #   실제 사고: `big` 장이 「어느 쪽이세요?」(line) + 「우리 집은 그날 밤 어땠나요.」(sub) 로
    #   **같은 질문을 두 번** 했다. 되묻기는 한 번일 때 힘이 있고, 두 번이면 둘 다 흐려진다.
    #   그리고 4·5·6장 제목이 연달아 물음표로 끝나 되묻기 장(6장)이 묻혔다 —
    #   토론형은 질문이 무기라서 **아껴 써야** 무기가 된다.
    for i, s in enumerate(slides):
        if s.get("type") != "big":
            continue
        line, sub = str(s.get("line", "")), str(s.get("sub", ""))
        if line.rstrip().endswith("?") and sub.rstrip().endswith("?"):
            warns.append(f"33 질문(경고): {i+1}장 big 의 line·sub 가 둘 다 질문입니다 — "
                         f"«{line}» / «{sub}». 되묻기는 한 번일 때 힘이 있습니다")
    # 🔴 `kicker` 도 센다 — 실제 사고에서 연타를 만든 건 4장 **kicker**(「뭐라고 대답해야 할까요?」)
    #   + 5장 title + 6장 line 이었다. title·line 만 보면 그 셋 중 하나를 놓친다.
    q_slides = [i + 1 for i, s in enumerate(slides)
                if any(str(s.get(k) or "").rstrip().endswith("?")
                       for k in ("title", "line", "kicker"))]
    if len(q_slides) >= 3:
        warns.append(f"33 질문(경고): 제목이 물음표로 끝나는 장이 {len(q_slides)}개입니다 "
                     f"({', '.join(str(x)+'장' for x in q_slides)}) — 되묻기 장이 묻힙니다. "
                     "토론형이라도 질문은 아껴 씁니다")

    # 🔴 규칙 35(착지 되묻기)는 2026-08-19 삭제됐다 — ADR-0036.
    #   하루 만에 뗀 이유: 규칙이 요구하는 형태(「A할까요, B할까요?」)와 사용자가 읽히는
    #   형태(짧은 한 박자)가 양립하지 않았다. 재고 11편이 전부 걸렸고, 사용자 판정은
    #   「7편은 착지 질문이 아예 없는 게 낫다」였다. 되묻기 자체는 폐기가 아니라 «필요할 때만»이다.
    #   🔴 다시 심으려거든 ADR-0036 의 Alternatives 를 먼저 읽어라 — 셋 다 검토하고 뺀 것이다.

    # 32. 배경 토큰이 살아 있는가 (2026-08-18 신설).
    #   `bg` 는 렌더러에서 `.bg-{값}` 클래스가 된다(cardnews.html:46-52). 죽은 이름을 쓰면
    #   클래스가 없어 **아무 배경도 안 칠해지고 순백으로 나간다** — 그런데 텍스트 게이트는
    #   그걸 못 보고, 픽셀 게이트 R2에서야 「렌더 실패 의심」으로 잡힌다. 8장을 다 굽고 나서다.
    #   🔴 실제 사고(2026-08-18): `DESIGN-STANDARD` §1-2 팔레트 표가 2026-08-16에 폐기된
    #      `mint`(사용자 지시 «초록 금지», `butter` 로 대체)를 P1·P4 에 그대로 달고 있었고,
    #      그 표대로 쓴 편이 순백 2장으로 나왔다. **문서와 코드가 갈리면 문서를 믿은 쪽이 진다** —
    #      그래서 판정을 문서가 아니라 `tokens.css` 에 건다.
    live_bg = set()
    css = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "brand", "tokens.css")
    if os.path.exists(css):
        live_bg = set(re.findall(r"^\s*--bg-([a-z]+)\s*:", open(css, encoding="utf-8").read(), re.M))
    live_bg.add("note")  # note 는 --bg-note 변수가 아니라 .bg-note 규칙으로 그려진다
    if live_bg:
        for i, s in enumerate(slides):
            bg = str(s.get("bg", "")).strip()
            if bg and bg not in live_bg:
                fails.append(f"32 배경: {i+1}장 bg «{bg}» 는 죽은 토큰입니다 — "
                             f"살아 있는 것: {', '.join(sorted(live_bg))}. "
                             "없는 이름은 배경이 안 칠해져 순백으로 렌더됩니다")

    # 31. 쓴 갈림을 meta 에 남긴다 (`TOPICS.md` 갈림 지수).
    #   안 적으면 다음 편이 같은 갈림을 다시 쓴다 — 레시피 중복(A1)과 같은 문제인데,
    #   토론형은 «갈림»이 소재라서 흐름보다 이쪽이 먼저 닳는다. 기록 강제라 카피를 안 막는다.
    if recipe == DEBATE_RECIPE:
        fk = str(meta.get("fork", "")).strip()
        if not fk:
            fails.append("31 갈림 기록: meta.json 에 fork 필드가 없습니다 — "
                         "«받아주기 / 선 긋기» 처럼 두 갈래를 적습니다 (TOPICS.md 갈림 지수)")
        elif "/" not in fk:
            fails.append(f"31 갈림 기록: meta.fork «{fk}» 에 두 갈래가 안 보입니다 — "
                         "«A / B» 형식입니다")

    # 37. imgPrompt 는 «실제로 쓴 프롬프트»와 같아야 한다 (2026-08-18 신설).
    #   🔴 두 편 연속 터졌다. 디자이너가 그림이 잘려서 프롬프트 꼬리를 고쳐 다시 생성하는데,
    #      `slides.json` 은 «확정본이라 고치지 마라»는 계약이라 그대로 둔다. 그러면 다음에
    #      이 편을 재생성할 때 **잘리던 옛 프롬프트가 되살아난다.** 2026-08-18 에
    #      그림만보는아이·사과안하겠다는아이 둘 다 사람이 손으로 되박아서 넘겼다.
    #   계약을 이렇게 가른다 — **문장(카피)은 고치지 마라. `imgPrompt` 는 실제 사용본으로 되박아라.**
    #   `gen-scene.sh` 가 생성할 때마다 `brand/assets/{이름}.prompt.txt` 를 남기므로 그걸 정본으로 본다.
    for i, s in enumerate(slides):
        want = s.get("imgPrompt")
        ref = s.get("img") or s.get("art")
        if not want or not ref or not str(ref).startswith("/assets/"):
            continue
        stem = os.path.splitext(os.path.basename(str(ref)))[0]
        pf = os.path.join("brand", "assets", stem + ".prompt.txt")
        if not os.path.exists(pf):
            continue          # 아직 안 만든 그림 — 렌더 전이라 비교할 대상이 없다
        try:
            used = open(pf, encoding="utf-8").read().strip()
        except OSError:
            continue
        if " ".join(used.split()) != " ".join(str(want).split()):
            fails.append(
                f"37 프롬프트 동기화: {i+1}장 imgPrompt 가 실제로 쓴 «{pf}» 와 다릅니다 — "
                "그림을 다시 생성했으면 그 프롬프트를 slides.json 에 되박습니다. "
                "안 그러면 다음 재생성 때 옛 프롬프트가 되살아납니다")

    # 38. 부모 화자가 자기를 다른 호칭으로 부르지 않는다 (2026-08-18 신설).
    #   🔴 2026-08-18: 캐스팅이 «아빠» 인 편의 `script` 대사가 「안 하면 **엄마** 혼자 집에 갈 거야」
    #      였다. A3(캐스팅 로테이션)가 엄마→아빠로 바꾸게 했는데 대사가 안 따라온 것이다.
    #      화자가 자기를 다른 부모로 부르면 그 자리에서 사람이 깨진다.
    #   🔴 제3자 언급은 정상이다 — 「그 친구 **엄마** 눈치를 봤어요」. 그래서 **부모 화자의 대사**
    #      (`script` 의 who=="parent")만 본다. 서술문(`after`·`mind`)은 3인칭 언급이 흔해 안 본다.
    cast = str(meta.get("casting", "")).strip() if isinstance(meta, dict) else ""
    if cast in ("엄마", "아빠"):
        other = "아빠" if cast == "엄마" else "엄마"
        for i, s in enumerate(slides):
            if s.get("type") != "script":
                continue
            for ln in s.get("lines", []) or []:
                if not isinstance(ln, dict) or ln.get("who") != "parent":
                    continue
                if other in str(ln.get("text", "")):
                    fails.append(
                        f"38 화자 호칭: {i+1}장 {cast} 대사에 «{other}» 가 있습니다 — "
                        f"«{str(ln.get('text',''))[:24]}». 화자가 자기를 다른 부모로 부릅니다 "
                        f"(meta.casting={cast})")

    return fails, warns, manual


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("folder")
    ap.add_argument("--quiet", action="store_true", help="실패만 출력")
    ap.add_argument("--log", default="data/log.jsonl", help="제작 로그(이력 규칙의 근거)")
    ap.add_argument("--append-log", action="store_true",
                    help="전부 통과했을 때만 meta.json 을 로그에 1줄 추가")
    a = ap.parse_args()

    if not os.path.isdir(a.folder):
        sys.exit(2)

    fails, warns, manual = check(a.folder, a.log)
    name = os.path.basename(a.folder.rstrip("/"))

    if fails:
        print(f"❌ 검수 실패 — {name} ({len(fails)}건)")
        for f in fails:
            print(f"   {f}")
    elif not a.quiet:
        print(f"✅ 검수 통과 — {name}")

    if not a.quiet:
        for w in warns:
            print(f"   ⚠️  {w}")
        for m in manual:
            print(f"   👤 {m}")

    # 통과 + meta.json 이 있을 때만 이력에 남긴다. 실패한 편이 다음 편의 기준이 되면 안 된다.
    mf = os.path.join(a.folder, "meta.json")
    if a.append_log and not fails and os.path.exists(mf):
        record = json.load(open(mf, encoding="utf-8"))
        # intro 계급은 다양성 이력에 안 쌓는다 (ADR-0024 조항 추가분 — 적재 쪽 방어).
        #   3편뿐이고 스펙 §7이 "한 세트"로 고정하라 정했다 — 이력에 남으면 다음
        #   정규 편 3개의 A1 로테이션 창(HIST_N=3)이 intro·intro·intro로 오염된다.
        #   읽기 쪽(load_log)도 같은 필터를 이중으로 걸어 둔다(둘 중 하나만 막으면 샌다).
        if str(record.get("kind", "")).strip() == "intro":
            if not a.quiet:
                print(f"   ⏭️  intro — 다양성 이력에 기록하지 않습니다 (ADR-0024)")
        # 🔴 멱등 — 같은 편을 두 번 적지 않는다 (2026-08-18).
        #   Phase 4-9(텍스트 왕복)는 되박기마다 check-slides.py 를 다시 돌린다. 그 재실행이
        #   --append-log 를 달고 있으면 한 편이 로그에 여러 줄이 된다. 판정 쪽은 자기 줄을
        #   빼서(check_history) 멀쩡해 보이는데 viz-coverage 만 조용히 2편·3편으로 세는,
        #   가장 늦게 발견되는 종류의 어긋남이다. 그래서 «절차로 한 번만 부르기»에 기대지
        #   않고 스크립트가 막는다 (PRINCIPLES P0 — 규율이 아니라 구조).
        elif log_key(record) in log_keys_raw(a.log):
            if not a.quiet:
                print(f"   ⏭️  이미 기록된 편 — 로그를 건드리지 않습니다 ({a.log})")
        else:
            # 🔴 훅 서명을 로그에 같이 싣는다 — A7·A8 이 다음 편에서 이걸 읽는다.
            #    meta.json 에 중복 저장하지 않는 이유: 훅 유형의 원본은 slides.json 이고,
            #    두 곳에 적으면 어긋나는 순간 낡은 쪽으로 판단한다.
            try:
                _sl = json.load(open(os.path.join(a.folder, "slides.json"), encoding="utf-8"))
                _ht, _he, _hl = hook_signature(_sl)
                if _ht:
                    record["hook_type"] = _ht
                if _he:
                    record["hook_ending"] = _he
                if _hl:
                    record["hook_layout"] = _hl
            except (OSError, ValueError):
                pass
            with open(a.log, "a", encoding="utf-8") as f:
                f.write(json.dumps(record, ensure_ascii=False) + "\n")
            if not a.quiet:
                print(f"   📝 이력 추가됨: {a.log}")

    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
