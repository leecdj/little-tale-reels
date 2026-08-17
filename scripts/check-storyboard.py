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
CAP_W_SPACE, CAP_W_LATIN = 0.35, 0.55
CAP_MARKUP = ("//", "==", "[[")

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

# 시간 구간 — §2. L(루프)은 **보류**다: CTA 엔드카드와 구조적으로 양립하지 않고
# (마지막 5초가 네이비 판이면 첫 프레임으로 못 돌아간다), 우리는 CTA 쪽을 골랐다
# (2026-08-16 사용자 확정 — 릴스 게시 0편에서 팔로우 장치를 먼저 뺄 수는 없다).
SEGMENTS = ("H", "P", "B")
SEG_ORDER = re.compile(r"^H+PB+$")   # 훅 → 약속 1개 → 본문
HOOK_MAX_SEC = 3      # C-1: 현행 편이 첫 3.8초 정지였고 인스타는 0.5초에 넘길지 정한다
PROMISE_BY_SEC = 5    # §2: 약속은 1.5~5초 자리다
# Kling 클립 길이. `clipFrom + sec` 이 이걸 넘으면 합성이 조용히 짧아진다 (S27)
CLIP_SEC = 5

# 형식 탐색 — §6. 이긴 포맷이 아직 없으니 고정이 아니라 탐색이다.
FORMATS = ("F1", "F2", "F3")
# F3 정보성 리스트 규격 (§6 F3). 항목 수 상한은 비용·길이 판단이다 —
# 상한 5는 **픽셀 제약**이다(1차 렌더로 확정): 6항목이면 판 아랫변이 y1184 로 자막(y1272)과
# 16px 만 남는다. 길이·비용도 같은 방향이다. 길이 «상한 규칙» 자체는 K15 로 기각됐다.
LIST_MIN, LIST_MAX = 3, 5
ITEM_LINES = 3        # 항목 컷의 자막 줄 수 — 호명 · 조건 · 결과 (§6 F3 골격 실측)
# 주제 선언에 쓰이는 수 표기 — 숫자든 한글이든 받는다 (§6 F3 도입 3박자 ①)
NUM_WORD = {3: "세", 4: "네", 5: "다섯"}
# 항목 마지막 줄은 **아이의 말**이다 — 인용부호로 기계가 확인한다 (§6 F3 골격 ③)
QUOTE_MARKS = ("«", "\u201c", '"', "'")
LABEL_MAX = 15        # 리스트 판 4.2cqw · 판 폭 78% → 안쪽 698px → 한 줄 15.4자 (2026-08-17 확대)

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
    """자막의 «한글 한 자» 단위 폭. 한글=1.0 · 공백=0.35 · 라틴/숫자/기호=0.55."""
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
    return [f for _, f in sorted(found)]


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
    if not (5 <= len(cuts) <= 8):
        err.append(f"S4 장면이 {len(cuts)}개 — 5~8개여야 한다")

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
        if h0.get("sec", 0) > HOOK_MAX_SEC:
            err.append(f"S6 훅 컷이 {h0.get('sec')}초 — {HOOK_MAX_SEC}초 이하여야 한다. "
                       f"인스타는 0.5초에 넘길지 정하는데 현행 편은 첫 3.8초가 정지였다 (C-1)")
        # 약속이 언제 시작하나 — 그 앞 컷들의 초 합
        before = 0
        for c in cuts:
            if c.get("seg") == "P":
                if before > PROMISE_BY_SEC:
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
    take = str(meta.get("takeaway") or "").strip()
    if not take:
        err.append("S18 meta.takeaway 누락 — **부모가 이 편에서 가져가는 것** 한 줄 (§4). "
                   "이게 없으면 무엇을 겨눴는지 아무도 모르고, 맞았는지도 잴 수 없다")
    else:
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
        ranked = [c for c in cuts if c.get("rank")]
        ranks = [c.get("rank") for c in ranked]
        if not (LIST_MIN <= len(ranked) <= LIST_MAX):
            err.append(f"S22 순위 항목이 {len(ranked)}개 — {LIST_MIN}~{LIST_MAX}개다 (기본 5). "
                       f"늘리면 클립이 늘고 길이가 50초를 넘는다 (§6 F3 규격)")
        if sorted(ranks) != list(range(1, len(ranked) + 1)):
            err.append(f"S22 순위가 1..N 이 아니다: {ranks} — 리스트 판이 빈 칸을 그리지 못한다. "
                       f"1위부터 빠짐없이 이어져야 한다")
        # 🔴 **채워지는 순서는 N → 1** 이다. 컷 배열도 그 순서여야 화면과 대본이 안 어긋난다.
        elif ranks != sorted(ranks, reverse=True):
            err.append(f"S22 컷 순서가 역순이 아니다: {ranks} — 리스트는 **아래에서부터** "
                       f"채워진다(N위 → 1위). 레퍼런스가 그 순서로 끝까지 보게 만든다")
        for c in ranked:
            lab = str(c.get("label") or "").strip()
            if not lab:
                err.append(f"S22 컷{c.get('n')}.label 누락 — 리스트 판에 찍히는 항목 이름이다")
            elif len(lab) > LABEL_MAX:
                err.append(f"S22 컷{c.get('n')}.label 이 {len(lab)}자 — 판 폭(62%)에 들어가려면 "
                           f"{LABEL_MAX}자 이하다: {lab!r}")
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
            if len(ls) != ITEM_LINES:
                err.append(f"S24 컷{c.get('n')} 자막이 {len(ls)}줄 — {ITEM_LINES}줄이다 "
                           f"(상황 · 이유 · **아이의 말**). §6 F3 골격 ②")
                continue
            # 🔴 마지막 줄은 **아이가 실제로 하는 말**이다 (2026-08-17 사용자 대본으로 교체).
            #    내 초안은 3번째 줄이 「안 했다고 먼저 말해요」 — **해설**이었다.
            #    사용자 것은 「"나 안 했어"」 — **인용**이다. 부모가 실제로 듣는 그 말이 화면에
            #    뜨면 0.5초에 알아본다. 정보성인데 거울까지 붙는다.
            if not any(q in ls[2] for q in QUOTE_MARKS):
                err.append(f"S24 컷{c.get('n')} 마지막 자막이 인용이 아니다: {ls[2]!r} — "
                           f"**아이가 실제로 하는 말**을 따옴표로 적어라(«나 안 했어»). "
                           f"해설이 오면 부모는 알아보지 못한다 (§6 F3 골격 ③)")
            # 🔴 「N위는」 호명은 **안 쓴다** (2026-08-17). 리스트 판이 순위를 보여주므로
            #    자막에 번호를 또 넣으면 중복이고, 그 글자만큼 내용이 밀린다.
            #    레퍼런스는 판이 없어서 말로 번호를 불렀다 — 우리는 판이 그 일을 한다.
            if ls[0].startswith(f"{c.get('rank')}위"):
                err.append(f"S24 컷{c.get('n')} 첫 자막이 «{c.get('rank')}위»로 시작한다: {ls[0]!r} — "
                           f"순위는 **리스트 판**이 보여준다. 자막의 글자는 내용에 쓴다 "
                           f"(레퍼런스는 판이 없어서 말로 불렀다)")

        # ── S25. 주제 선언 ── 🔴 2026-08-17 사용자 지적으로 생긴 규칙.
        # 첫 대본은 도입이 자막 2줄이었고 「너무 짧아서 무엇을 말하려는 건지 모르겠다」가 나왔다.
        # 원인은 **주제 선언을 자막으로 안 한 것**이다 — 제목 띠에만 있었다.
        # 🔴 시청자는 자막을 읽고 띠는 안 읽는다. 「띠에 있으니 됐다」는 1호의
        #    「미리보기에만 있었다」와 같은 종류의 실수다 (§6 F3 도입 3박자 ①).
        # 기계 검사: **첫 컷 자막에 항목 수(숫자)가 있어야 한다.** 「5가지」·「TOP 5」·「다섯」
        first = " ".join(cap_text(x) for x in cap_lines(cuts[0])) if cuts else ""
        n_items = len(ranked)
        words = (str(n_items), NUM_WORD.get(n_items, ""))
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

        # 열린 고리 — 페이오프 위치를 **자막으로** 못박는다.
        # 🔴 별도 필드(`meta.tease`)로 두지 않는다. 화면에 안 나가는 필드를 또 만들면
        #    그게 바로 1호에서 터진 사고다(takeaway 가 미리보기에만 있었다).
        lead = [cap_text(l) for c in cuts if c.get("seg") in ("H", "P") for l in cap_lines(c)]
        if not any("1위" in t for t in lead):
            err.append("S22 열린 고리 없음 — 훅·약속 **자막**에 «1위» 가 나와야 한다. "
                       "«특히 마지막 1위가…» 처럼 페이오프 위치를 미리 알려주는 게 F3 의 "
                       "리텐션 엔진이다 (§6 F3 이식 장치 3)")
    else:
        stray = [c.get("n") for c in cuts if c.get("rank") or c.get("label")]
        if stray:
            err.append(f"S22 컷{stray} 에 rank/label 이 있는데 형식이 {fmt} 다 — "
                       f"리스트 판은 F3 전용이다. 형식을 F3 로 두거나 필드를 빼라")

    # ── S27. 클립 시작 오프셋 ── 2026-08-17 신설.
    # Kling 은 5초에 움직임을 균등 배분한다. 컷이 3초면 앞 60% 만 쓰여서 훅의 첫 0.5초가
    # 사실상 정지다(1호 실측 미달). `clipFrom` 으로 **뒷구간**을 쓰면 같은 클립에서
    # 「이미 움직이는 중」을 얻는다 — 재생성이 0원이다.
    # 🔴 clipFrom + sec 이 클립 길이를 넘으면 ffmpeg 가 **조용히** 짧게 낸다(2026-08-08 함정).
    #    클립은 항상 CLIP_SEC 초라 그 검사를 소스에서 미리 할 수 있다.
    for c in cuts:
        cf = c.get("clipFrom")
        if cf is None:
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
            if w > CAP_WIDTH_MAX:
                err.append(f"S13 컷{c.get('n')}.vo[{i}]: 자막 폭 {w:.1f} — {CAP_WIDTH_MAX} 이하여야 한다 "
                           f"(한글 1.0 · 공백 {CAP_W_SPACE} · 라틴 {CAP_W_LATIN} 단위. "
                           f"넘치면 박스가 두 줄이 되거나 화면 밖으로 나간다): {t!r} ({len(t)}자)")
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
    peer = str(meta.get("casting") or "").strip()
    if fmt in ("F1", "F2") and peer in PEERS:
        caps_all = [cap_text(l) for c in cuts for l in cap_lines(c)]
        if not any(peer in t for t in caps_all):
            err.append(f"S28 자막 {len(caps_all)}줄 어디에도 «{peer}» 가 없다 — 상대가 안 보이면 "
                       f"«누구와의 일»이 자막만 읽는 사람에게 전달되지 않는다. "
                       f"최소 한 줄, 되도록 절반에 «{peer}»를 명시한다 "
                       f"(「나 아까 엄청 혼났어」 → 「나 아까 엄마한테 엄청 혼났어」)")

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

    secs = sum(c.get("sec", 0) for c in cuts) + cta.get("sec", 0)
    caps = sum(len(cap_lines(c)) for c in cuts)
    return err, {"secs": secs, "cuts": len(cuts), "caps": caps,
                 "format": fmt, "variant": cta.get("variant")}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("folder")
    ap.add_argument("--quiet", action="store_true")
    a = ap.parse_args()
    if not os.path.isdir(a.folder):
        sys.exit(2)

    err, info = check(a.folder)
    if err:
        print("❌ 계약 검사 실패:")
        for e in err:
            print("   -", e)
        return 1
    if not a.quiet:
        # 🔴 길이는 게이트가 아니라 **참고값**이다 (K15). 숫자를 보되 막지 않는다.
        print(f"✓ 계약 통과 · {info['secs']}초 · 장면 {info['cuts']}컷 · "
              f"자막 {info['caps']}장(1종) · 형식 {info['format']} · CTA {info['variant']}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
