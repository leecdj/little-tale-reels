#!/usr/bin/env python3
"""caption.txt · comment.txt 규격 검사 — docs/CAPTION-COMMENT.md 의 기계 구현.

    python3 scripts/check-comment.py output/drafts/2026-08-16-미워
    python3 scripts/check-comment.py output/_archive/*/          # 여러 폴더
    python3 scripts/check-comment.py <폴더> --warn-only          # 실패해도 0 으로 끝낸다

🔴 이 검사기가 생긴 이유(2026-08-20): 규격을 문서에만 두면 다음 편이 옛 문법으로 돌아간다.
   실제로 계약 S37(투표용지)이 만든 첫 댓글을 사용자가 **5편 전부 다시 썼다**.
   기계가 통과시킨 카피를 사람이 전수 재작성하면 그건 카피 문제가 아니라 규격 문제다
   ([ADR-0038](../docs/decisions/0038-first-comment-is-confession-not-ballot.md)).

🔴 **못 재는 건 안 잰다.** B1(장면)·B4(교육관)는 문장의 «뜻»이라 어휘로 못 가른다.
   여기서 재는 건 형태뿐이고, 뜻은 사람이 본다. 형태를 통과했다고 좋은 고백이 아니다.
"""
from __future__ import annotations
import json
import argparse, glob, os, re, sys
from datetime import date

# ── 해요체 (절대룰 1) ─────────────────────────────────────────────────────────
# 「합니다체」는 종결에서만 잡는다 — 「생각합니다만」 같은 연결형까지 잡으면 오탐이 난다.
HAPNIDA = re.compile(r"(습니다|합니다|입니다|됩니다|립니다|십니다|랍니다|십시오)\s*[.!?]?\s*$", re.M)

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
     "투표 골격은 폐지됐다 (ADR-0038) — 숫자 한 글자는 «못 한 말»이 아니다"),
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
ADDRESS = ("여러분", "부모님", "어머님", "아버님", "다들")
ADDRESS_RE = re.compile(r"(시나요|세요\s*\?|십니까|하시죠|보시나요|이신가요)")

HASHTAG = re.compile(r"#[^\s#]+")


# 🔴 ADR-0031(2026-08-18) 이후 편은 해시태그가 «캡션 맨 끝»이다. 그 전 편은 첫 댓글에
#    있고 ADR 이 소급을 면제했다(CAPTION-COMMENT §맺음). 폴더명 앞 날짜로 가른다 —
#    check-slides.py 의 date_exempt 와 같은 방식이다.
ADR0031_DATE = "2026-08-19"


def _tags_in_caption(name: str) -> bool:
    """이 편이 «해시태그는 캡션» 규격인가 (폴더명이 날짜로 시작하지 않으면 신규 규격으로 본다)."""
    m = re.match(r"(\d{4}-\d{2}-\d{2})", name)
    return not m or m.group(1) >= ADR0031_DATE


def check_comment(text: str, name: str = "") -> tuple[list[str], list[str]]:
    err: list[str] = []
    warn: list[str] = []
    body = text.strip()
    if not body:
        return (["comment.txt 가 비었다"], [])

    if HAPNIDA.search(body):
        err.append("절대룰 1 — 합니다체가 섞였다. 해요체 하나다")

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
                    "B3 도 B4 도 없으면 그냥 일기다 (ADR-0038 조항 3)")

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


def check_caption(text: str, kind: str, name: str = "") -> tuple[list[str], list[str]]:
    err: list[str] = []
    warn: list[str] = []
    body = text.strip()
    if not body:
        return (["caption.txt 가 비었다"], [])

    if HAPNIDA.search(body):
        err.append("절대룰 1 — 합니다체가 섞였다")

    # 정체성·CTA 앞의 «훅부» 만 본다 (구분자 —)
    hook = re.split(r"^\s*—\s*$", body, maxsplit=1, flags=re.M)[0].strip()

    # B7 — ADR-0031 이후 편은 해시태그가 여기 있어야 한다. 여태 캡션 쪽은 아무 검사도
    # 없어서, 첫 댓글에서 빼면 **어디에도 없는** 편이 조용히 통과했다.
    ctags = HASHTAG.findall(body)
    if _tags_in_caption(name):
        if not (3 <= len(ctags) <= 5):
            err.append(f"B7 캡션 해시태그가 {len(ctags)}개 — 맨 끝에 3~5개다 (ADR-0031)")
        if ctags and ctags[0] in hook:
            err.append("B7 해시태그가 훅부에 있다 — 구분선 아래 맨 끝 한 줄이다")

    if not any(w in hook for w in ADDRESS) and not ADDRESS_RE.search(hook):
        # 🔴 카드뉴스는 캡션이 질문 1줄뿐이라 호명이 없으면 허공에 던지는 게 된다 → 실패.
        #    릴스는 훅부가 상황·아이 머릿속·선택지까지 지고 있어 호명 없이도 대상이 선다
        #    (사용자 최종본 미워 편이 그렇다) → 경고.
        (err if kind == "cardnews" else warn).append(
            "A3 독자 호명이 없다 — 「여러분은」·「부모님들은」. 허공에 던지면 "
            "아무도 자기 얘기로 안 읽는다")

    first = hook.splitlines()[0] if hook.splitlines() else ""
    if len(first) < 12:
        warn.append(f"A1 첫 줄이 {len(first)}자 — 압축 헤드라인체일 수 있다. "
                    f"주어·연결어가 살아 있는지 본다")

    if kind == "cardnews":
        # A2 는 릴스 전용 — 카드뉴스 훅부는 질문 1줄이다 (2026-08-20 사용자 확정)
        qs = [l for l in hook.splitlines() if l.strip()]
        if len(qs) > 2:
            err.append(f"A2 카드뉴스 캡션 훅부가 {len(qs)}줄 — 질문 1줄이다. "
                       f"«아이 머릿속» 한 줄은 릴스 전용이고, 카드뉴스는 1장과 겹친다")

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
        err.append("R1 연구 컷이 없는 편인데 캡션에 **연구 인용이 없다** — 「(저자, 저널, "
                   "연도)」 꼴로 한 문단을 넣는다. 연구 컷도 없고 캡션에도 없으면 "
                   "이 편은 근거가 **아무 데도 없다** (ADR-0087 §2 의 빈틈 · 2026-08-27)")
        return (err, warn)
    if not cr.get("cite"):
        err.append("R2 캡션에 인용이 있는데 `meta.captionResearch.cite` 가 없다 — "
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
        err.append(f"R3 원장을 못 읽었다: {led} — 출처 없는 연구는 절대룰 7 위반이다")
        return (err, warn)
    if who and who not in txt:
        err.append(f"R3 인용 «{who}» 가 {led} 에 없다 — 원장에 먼저 적는다 "
                   f"(확인일·만료일 포함). 출처 없는 연구는 절대룰 7 위반이다")
    if who and who not in text:
        warn.append(f"R4 `captionResearch.cite` 의 «{who}» 가 캡션 본문에 안 보인다 — "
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
    """
    where: dict[str, list[str]] = {}
    text: dict[str, str] = {}
    for name, surface, body in docs:
        name = f"{name}({surface})"
        for s in re.split(r"(?<=[.?!])\s+|\n", body):
            s = s.strip()
            if not s or s.startswith("#"):
                continue
            k = _norm(s)
            if len(k) < 14:          # 「저만 알아요」처럼 짧은 건 겹쳐도 상관없다
                continue
            text.setdefault(k, s)
            if name not in where.setdefault(k, []):
                where[k].append(name)
    return [f"«{text[k][:44]}…» — {' · '.join(v)}"
            for k, v in where.items() if len(v) >= 2]


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("folders", nargs="+")
    ap.add_argument("--warn-only", action="store_true")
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

        cap_p = os.path.join(d, "caption.txt")
        if os.path.exists(cap_p):
            _cap = open(cap_p, encoding="utf-8").read()
            e, w = check_caption(_cap, kind, name)
            e2, w2 = check_caption_research(_cap, d)
            e += e2
            w += w2
            errs += [f"caption · {x}" for x in e]
            warns += [f"caption · {x}" for x in w]
            # 🔴 **중복 검사가 조용히 죽는 걸 막는다** (2026-08-27 · ADR-0087).
            #    B3 중복 검사는 `comment.txt` 만 먹었다. 첫 댓글이 폐지되면 먹이가 0이 되고,
            #    검사는 «실패»가 아니라 **헛돈다** — 게이트가 사라진 걸 아무도 모른다
            #    (CLAUDE.md §9 가 세 번 겪은 병이다). 고백이 캡션으로 옮겼으니 먹이도 옮긴다.
            #    🔴 서명 블록(구분선 «—» 아래)은 편마다 **글자까지 같으므로** 반드시 뺀다.
            #    안 빼면 모든 편 쌍이 중복으로 잡혀 검사가 통째로 쓸모없어진다.
            _hook = re.split(r"^\s*—\s*$", _cap.strip(), maxsplit=1, flags=re.M)[0].strip()
            if _hook:
                corpus.append((name, "caption", _hook))

        # 🔴 **첫 댓글은 폐지됐다** (2026-08-27 사용자 확정 · ADR-0087 이 ADR-0038 을 갈음).
        #    없는 게 정상이다. 옛 편에는 남아 있으므로 있으면 여전히 검사하되,
        #    새로 쓰지 말라고 경고한다 — 규격이 바뀐 걸 모르고 또 쓰는 걸 막는다.
        com_p = os.path.join(d, "comment.txt")
        if os.path.exists(com_p):
            _body = open(com_p, encoding="utf-8").read()
            corpus.append((name, "comment", _body))
            e, w = check_comment(_body, name)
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
