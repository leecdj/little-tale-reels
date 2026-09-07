#!/usr/bin/env python3
"""slides.json 에서 구조를 벗겨 산문(manuscript.txt)으로 잇는다.

이 스크립트는 **판정하지 않는다.** 판정은 manuscript-referee 에이전트가 한다.
왜 벗기나: 게이트가 전부 장 단위라 "8장을 이어 읽으면 이야기가 되는가"를 아무도 안 봤다.
심판이 장 경계를 보면 "장마다 말은 되네"에 속는다 — 그래서 기계로 먼저 벗긴다.
(설계: docs/superpowers/specs/2026-08-16-manuscript-gate-design.md)
"""
import json
import os
import re
import sys

# 타입별로 "독자가 실제로 읽는 텍스트" 필드만, 읽는 순서대로.
#   · hook 의 kicker 는 고정 라벨(4~8세 부모님께)이라 원고가 아니다
#   · hook 의 punch·sub 는 2026-08-15부터 렌더되지 않는다(데이터만 보존)
#   · list 의 foot 는 brand/templates/cardnews.html:601 에서 실제로 렌더된다 —
#     checklist 의 foot 와 같은 자리다. 재고 3편(읽어주는법·자존감·주인공되기)이
#     실제로 이 필드를 쓴다(2026-08-16 확인, 원래 설계 문서엔 빠져 있었다)
#   · 🔴 cta 는 통째로 뺀다 — 제품이 정당하게 있는 유일한 자리(절대룰 2)라,
#     빼고 나면 "산문에서 제품 냄새가 나면 곧 위반"이 성립한다
FIELDS = {
    "hook":      ["headline"],
    "cover":     ["kicker", "headline", "sub"],
    "note":      ["kicker", "title", "text", "proof"],
    "quote":     ["said", "after", "mind"],
    "list":      ["kicker", "title", "items", "foot"],
    "checklist": ["kicker", "title", "items", "foot"],
    "compare":   ["kicker", "title", "bad", "good"],
    # fork 는 토론형(R7)의 갈림길 장이다 (2026-08-18 · ADR-0022). 여기를 안 넣으면
    # 추출기가 종료 코드 2로 멈춰 R7 편이 원고 게이트에 아예 못 올라간다.
    # aTag·bTag 를 같이 뽑는다 — 「받아주는 집」·「선을 긋는 집」이 없으면 산문에서
    # 대사 두 개가 누구 말인지 안 보여 심판이 갈림을 못 읽는다.
    "fork":      ["kicker", "title", "aTag", "a", "bTag", "b"],
    "script":    ["kicker", "title", "lines"],
    "comic":     ["kicker", "title", "lines"],
    "stat":      ["big", "label", "caption"],
    "big":       ["line", "sub"],
    # 🔴 아래 넷은 2026-08-25 에 등재했다. 렌더 템플릿(cardnews.html)은 16종을 아는데
    #    여기는 12종만 알아서, 그 타입을 쓴 편 5개가 **원고 게이트에 아예 못 올라갔다**
    #    (종료 코드 2). 검사기가 «실패»가 아니라 헛돈 게 아니라 아예 멈춰 선 경우다.
    #    👉 새 장 타입을 만들면 **여기와 렌더 둘 다** 고친다. 한쪽만 고치면 조용히 갈린다
    #       (scripts/check-harness.py ② 목록 계약이 이 어긋남을 본다).
    "top5":      ["title", "items", "foot"],
    # 🔴 `fig` 를 2026-09-04 에 붙였다. 그림 장의 **막대에 적힌 이름과 값**이 산문에
    #   한 글자도 안 실려서, 작가가 「심판이 이름을 못 본다」고 판단해 **같은 숫자를
    #   말로 되풀이하는 장을 하나 더** 지었다. 독자는 87·70·68·66·66·61 을 연달아 두
    #   번 보게 됐다 — 추출기의 구멍이 **지면을 망가뜨린** 경우다.
    "paper":     ["kicker", "title", "lead", "quote", "fig", "limit", "foot"],
    "screen":    ["kicker", "title"],
    "sheet":     ["kicker", "title", "groups", "foot"],
    # scene 은 전면 장면 + 겹쳐 쓴 대사다 (2026-08-25 벤치마크 이식 편).
    # lines 는 [{at, who, text}] 라 field_lines 의 dict 갈래(text)로 뽑힌다.
    # foot(연구 각주)도 독자가 읽는 산문이라 같이 뽑는다 — 심판이 근거 줄까지 이어 읽어야
    # «위로»가 «근거 있는 위로»인지 판정할 수 있다.
    "scene":     ["lines", "foot"],
    # 🔴 브리프 트랙 (2026-09-03 · ADR-0255). `paper` 는 위에서 이미 등재돼 있어
    #    그대로 쓰고, 브리프가 새로 심은 장만 여기 붙인다. 등재를 빼면 이 트랙 편이
    #    원고 게이트에 **아예 못 올라간다**(종료 코드 2) — 2026-08-25 에 다섯 편이
    #    그렇게 멈춰 섰던 그 자리다.
    #    · badge(「근거 3편」)는 우리가 센 수라 원고가 아니다
    #    · quote·limit 는 근거 장의 인용·한계다. 심판 ④(근거가 주장을 지탱하나)가
    #      한계 문장을 못 읽으면 «과장인가»를 판정할 수 없어서 같이 뽑는다
    # 🔴 `hookline`(훅 인용)도 독자가 **제일 먼저 읽는 줄**이다 — 산문에서 빼면
    #   심판이 편의 첫인상을 못 본다(K88 계열).
    "brief-cover": ["hookline", "title", "sub"],
    # 인용 전면 — 화자(who·name)까지 산문에 든다. «누가 한 말인가»가 이 장의 절반이다
    "saying":      ["who", "line", "name", "src"],
    "alarm":       ["kicker", "title", "lead"],
    "bridge":      ["sign", "kicker", "title", "lead"],
    # 🔴 `skip`(«안 해도 되는 것»)도 산문이다 — 심판 ③(안도 착지)이 「마지막이 뺄
    #   것이다」를 근거로 쓴다. 새 필드를 여기 안 적으면 화면엔 있고 원고엔 없다(K88).
    # 🔴 `title` 을 2026-09-05 에 붙였다. 화면은 `.slide.today .title` 을 58px 로 그리는데
    #   (cardnews.html) 여기에 없어서 **착지 장의 제목이 심판한테 한 번도 안 갔다** —
    #   2026-09-06·09-09 편도 같이 앓았다(「답을 아는 순간, 한 번만 되물어요」가 산문에 없다).
    #   바로 아래 `skip` 주석이 말하는 K88 과 같은 병인데, 그 옆에서 열흘을 살아 있었다.
    "today":       ["kicker", "title", "line", "how", "skip"],
    # 🔴 `skip` 은 **라벨을 달아야** 뜻이 산다 (2026-09-04). 화면은 「안 해도 돼요」
    #   알약을 앞에 달지만 산문은 값만 실어서, 「정답을 바로 알려주기」가 **할 일 셋째**로
    #   읽혔다 — 화면에서 고친 바로 그 사고를 원고가 그대로 되풀이했다.
    #   라벨은 지어내지 않고 **화면이 쓰는 말**을 그대로 쓴다(cardnews.html 의 `.skipit .lb`).
    # 🔴 에디터의 생각 (2026-09-05 · ADR-0298). `sign` 을 같이 뽑는다 — 심판이 「이건
    #   누구 말인가」를 못 보면 전망을 **근거로** 읽고 ④(근거가 주장을 지탱하나)를
    #   틀리게 판정한다. 화면엔 서명이 있는데 산문엔 없으면 그게 K88 이 말한 그 어긋남이다.
    # 🔴 `sign` 이 **맨 앞**이다 (2026-09-05 개정). 처음엔 화면 순서대로 끝에 뒀는데,
    #   같은 장을 심은 다른 세션의 실측이 그걸 깼다 — 앞 장들이 **출처 줄로 끝나는**
    #   리듬이라 문단 끝에 붙은 이름도 «출처»로 읽혀서, 심판이 그 장을 「기관이 한 말」로
    #   읽고 반려했다. 화자가 바뀐 표시는 **문단이 시작할 때** 있어야 한다.
    #   지면은 이름을 위에 세워서(사설 꼴) 같은 일을 한다 — 산문과 지면이 같은 순서다.
    "editor":      ["sign", "kicker", "title", "lead"],
    "tool":        ["name", "lead"],
    # beats: 아이콘 목록. rows 는 {ic,tx} 또는 취소선 대조 {ic,from,to} 다 —
    # field_lines 의 dict-in-list 갈래가 tx 를 뽑는다. 대조 줄은 아래 KEYS 확장이 받는다.
    "beats":       ["kicker", "title", "rows", "foot"],
    "brief-cta":   [],
    "cta":       [],
}

# 인라인 마크업은 표기만 지우고 글자는 남긴다.
# re.DOTALL: 표기 안에 \n 이 끼어도(재고 11편엔 없지만) . 이 줄바꿈까지 먹게 해
# 표기가 산문으로 새는 걸 막는다 — clean() 이 어차피 공백을 나중에 정리한다.
MARKUP = [
    (re.compile(r"==(.+?)==", re.DOTALL), r"\1"),        # 형광
    (re.compile(r"\[\[(.+?)\]\]", re.DOTALL), r"\1"),    # 코랄
    (re.compile(r"\*\*(.+?)\*\*", re.DOTALL), r"\1"),    # 파랑
    (re.compile(r"\{\{(.+?)\}\}", re.DOTALL), r"\1"),    # 단위·각주
    # 🔴 2026-09-04 에 뒤늦게 붙였다. 템플릿은 2026-09-03 부터 __물결__ 을 알았는데
    #    (cardnews.html 의 fmt() — `__(.+?)__` → <b class="wv">) 여기만 몰라서,
    #    심판이 읽는 산문에 **표기가 그대로 실렸다**. 안 죽고 조용히 틀린 자리다.
    (re.compile(r"__(.+?)__", re.DOTALL), r"\1"),        # 손그림 밑줄
]


# 위 MARKUP 정규식은 여는 표기·닫는 표기가 짝을 이뤄야 벗긴다. 홀수로 쓰이면
# (예: "==그러니까==가 아니라==") 남은 표기가 산문에 그대로 실린다. 짝 매칭이
# 끝난 뒤 남아 있는 표기 문자를 마저 지운다 — 🔴 판정하지 않는다. 오타인지
# 의도한 것인지 가리지 않고 조용히 지우고 글자만 남긴다(스펙 §3-3의 연장).
LEFTOVER_MARKS = ["==", "[[", "]]", "**", "{{", "}}", "__"]


def clean(s):
    """마크업을 벗기고 공백을 정리한다.

    장 안의 \\n 은 디자인상의 줄나눔이지 문장 경계가 아니라 공백으로 만든다.
    """
    for pat, rep in MARKUP:
        s = pat.sub(rep, s)
    for mark in LEFTOVER_MARKS:
        s = s.replace(mark, "")
    return " ".join(s.split())


def field_lines(value, cols=None):
    """필드 하나를 산문 줄 목록으로 바꾼다.

    배열 필드(items·lines)는 원소가 각각 독립된 단위라 줄을 따로 준다.
    문자열 안의 \\n 과는 성격이 다르다 — 그건 조판이고 이건 항목이다.

    `cols` 는 표 장(`beats`)의 두 칸 이름 `(colL, colR)` 이다. 표의 셀은 칸 이름이
    없으면 뜻이 없다 — 「1위 · 69%」와 「55」만 이어 붙이면 심판이 **무엇을 잰 값인지**
    모른다. 화살표로 잇는 것도 안 된다: 두 칸은 재는 단위가 서로 다른데(순위 대 순증)
    화살표는 «이게 저렇게 됐다»로 읽혀 없는 변화를 지어낸다.
    """
    if isinstance(value, str):
        text = clean(value)
        return [text] if text else []
    # 🔴 **맨 dict** 필드 (2026-09-03 · 브리프 `paper.quote`). 아래 list 갈래는 «dict 의
    #    목록»만 보므로, 맨 dict 는 어느 갈래에도 안 걸려 **조용히 빈 목록**이 됐다 —
    #    화면에는 인용이 떠 있는데 산문에는 없어서, 심판 ④(근거가 주장을 지탱하나)가
    #    판정할 근거를 못 받는다. `sheet.groups` 가 2026-08-25 에 앓은 병과 같은 모양이고,
    #    그때는 장이 통째로 비어 죽기라도 했다. 이번 건 **안 죽고 틀린다**.
    #    👉 아는 모양이면 뽑고, 모르는 모양이면 **소리를 낸다.**
    if isinstance(value, dict):
        # 그림 판(`fig`): 캡션과 **그림 안의 글자**가 둘 다 원고다. SVG 의 <text> 를
        # 나오는 순서대로 읽으면 막대 이름과 값이 짝을 이뤄 나온다(「AI·빅데이터 87」).
        # 🔴 `no`(「그림 1」)는 안 뽑는다 — 우리가 붙인 번호지 원고가 아니다.
        if "svg" in value or "cap" in value:
            out = []
            texts = re.findall(r"<text\b[^>]*>(.*?)</text>",
                               value.get("svg") or "", re.S)
            texts = [clean(re.sub(r"<[^>]+>", "", t)) for t in texts]
            texts = [t for t in texts if t]
            if texts:
                out.append(" ".join(texts))
            cap = clean(value.get("cap") or "")
            if cap:
                out.append(cap)
            return out
        # 인용 판: 부모가 읽는 건 우리말 줄과 출처 줄이다.
        # 🔴 원문(en)은 안 뽑는다 — 같은 주장을 두 번 세면 심판이 «두 근거»로 읽는다.
        out = [clean(value[k]) for k in ("ko", "src")
               if isinstance(value.get(k), str) and clean(value[k])]
        if not out:
            raise ValueError(
                f"모르는 dict 필드예요: 키 {sorted(value)} — field_lines 에 갈래를 "
                f"추가하세요. 조용히 건너뛰면 화면에는 있는 글이 원고에서 사라집니다")
        return out
    if isinstance(value, list):
        out = []
        for item in value:
            if isinstance(item, str):
                text = clean(item)
                if text:
                    out.append(text)
            elif isinstance(item, dict):
                # script·comic 의 대사: 독자는 이름과 대사를 같이 읽는다
                name, text = clean(item.get("name", "")), clean(item.get("text", ""))
                if text:
                    out.append(f"{name}: {text}" if name else text)
                    continue
                # 🔴 브리프 `beats.rows` 는 {label, old, new} 다 (2026-09-04).
                #    같은 `beats` 타입인데 밀리 지면은 {ic,tx}·{ic,from,to} 를 쓴다 —
                #    **타입 이름은 하나인데 행 모양이 둘**이라, 아래 KEYS 루프가 브리프
                #    행에서 **한 글자도 못 뽑고 조용히 넘어갔다.** 장이 통째로 비지는
                #    않아서(kicker·title·foot 이 남는다) 추출기가 안 죽고 지나갔고,
                #    심판은 표 내용을 **한 번도 못 본 채** 판정했다.
                # 🔴 `top5.items` 는 {said, why, alt} 다 (2026-08-23 「하는말5」 세 편).
                #    이 갈래를 세우자마자 그 세 편이 걸렸다 — 카드 **본문 전체**가
                #    산문에서 빠진 채 심판을 통과해 있었다. 라벨은 지어내지 않고
                #    화면이 실제로 쓰는 말을 그대로 쓴다(cardnews.html 의 «대신 이렇게
                #    말해봐요») — 산문에만 있는 낱말을 심어 놓으면 심판이 그걸 원고의
                #    일부로 읽는다.
                said, why = clean(item.get("said", "")), clean(item.get("why", ""))
                alt = clean(item.get("alt", ""))
                if said or why or alt:
                    if said or why:
                        out.append(" — ".join(x for x in (said, why) if x))
                    if alt:
                        out.append(f"대신 이렇게 말해봐요: {alt}")
                    continue
                label = clean(item.get("label", ""))
                l, r = clean(item.get("old", "")), clean(item.get("new", ""))
                if label and (l or r):
                    cl, cr = (cols or ("", ""))
                    lt = f"{cl}: {l}" if (cl and l) else l
                    rt = f"{cr}: {r}" if (cr and r) else r
                    out.append(f"{label} — " + " / ".join(x for x in (lt, rt) if x))
                    continue
                # 🔴 `sheet.groups` 는 모양이 다르다 — {step,name,rule,lines} 다 (2026-08-25).
                #    `text` 가 없어서 위 분기가 **아무것도 안 내보내고 조용히 넘어갔고**,
                #    그러면 장이 통째로 비어 「뽑힌 원고가 없어요」로 죽는다. 심판이 읽어야
                #    하는 건 이름·규칙·대사 줄 전부다.
                got = False
                for key in ("name", "rule", "tx", "from", "to"):
                    v = clean(item.get(key, ""))
                    if v:
                        out.append(v)
                        got = True
                for key in ("lines", "items"):
                    sub = field_lines(item.get(key, ""), cols)
                    out += sub
                    got = got or bool(sub)
                # 🔴 **모르는 모양이면 소리 낸다** — 위 «맨 dict» 갈래가 2026-09-03 에
                #    세운 규율인데 이 갈래에만 없었고, 그래서 브리프 beats 행이 조용히
                #    사라졌다. 새 행 모양이 생길 때마다 같은 사고를 되풀이하지 않으려면
                #    막는 자리가 여기여야 한다.
                if not got:
                    raise ValueError(
                        f"모르는 행 모양이에요: 키 {sorted(item)} — field_lines 의 "
                        f"dict 갈래에 뽑는 법을 추가하세요. 조용히 건너뛰면 화면에는 "
                        f"있는 글이 원고에서 사라지고, 심판이 그걸 못 본 채 판정합니다")
        return out
    return []


def extract(slides):
    """슬라이드 배열을 문단 목록으로. 모르는 타입·구멍 난 장을 만나면 ValueError.

    ValueError 가 나는 두 경우 모두 종료 코드 2로 같이 죽는다(main() 에서 합쳐 잡는다):
      · 모르는 타입 — FIELDS 에 아예 등재가 안 됨
      · 빈 장 — FIELDS[t] 는 뽑을 필드가 있는데(원고가 있어야 하는 타입인데) 실제로
        뽑힌 줄이 0개. 렌더러가 필드 이름을 바꿨거나(예: lines→panels) 작성자가
        본문을 몽땅 비웠을 때 생긴다. 조용히 넘기면 심판이 8장을 7문단으로 읽고
        "이야기가 된다"고 통과시킨다 — 모르는 타입과 같은 급의 구멍이라 같이 막는다.
    🔴 FIELDS[t] 가 **빈 목록**(cta)인 건 다르다 — 그건 "이 타입은 원고에서 아예
    뺀다"는 의도된 설계라 여기서 계속 조용히 건너뛴다.
    """
    paragraphs = []
    for n, s in enumerate(slides, 1):
        t = s.get("type")
        if t not in FIELDS:
            raise ValueError(f"{n}장: 모르는 타입 «{t}» 예요 — FIELDS 에 등재하고 어떤 필드를 읽을지 정해주세요")
        fields = FIELDS[t]
        if not fields:
            continue  # cta 처럼 뽑을 필드가 원래 없는 타입 — 의도된 제외
        lines = []
        # 표 장의 칸 이름은 «필드»가 아니라 행을 읽는 **자**다 — 줄로 뽑지 않고
        # 행에 붙인다(FIELDS 에 colL·colR 을 넣으면 이름 둘이 따로 떠서 안 읽힌다).
        cols = (clean(s.get("colL", "") or ""), clean(s.get("colR", "") or ""))
        for key in fields:
            got = field_lines(s.get(key, ""), cols)
            if key == "skip":
                got = [f"안 해도 돼요: {t}" for t in got]
            lines += got
        # 🔴 «누가 하는 말인가»는 문단 **맨 앞**에 선다 — 그건 FIELDS 의 `editor` 가
        #    `sign` 을 첫 칸에 두어서 이미 그렇다. 뒤에 붙이면 부모가 이미 근거로 읽은
        #    뒤이고, 화면도 같은 이유로 이름을 맨 위에 세운다(ADR-0298 D4).
        # 🔴 **라벨을 지어 넣지 않는다** (2026-09-05 병합에서 걷음). 한때 여기서
        #    「작가의 생각」을 문단 앞에 끼우고 서명에 «—» 를 붙였는데, **그 글자가
        #    화면엔 없다.** 심판이 지면에 없는 신호를 읽고 판정하게 되는데, 그건
        #    K88(화면엔 있고 원고엔 없다)의 **거울상**이라 같은 병이다.
        #    실측으로도 필요 없었다 — 이름 한 줄만으로 심판이 「앞 근거 장의 연장으로
        #    안 읽힌다」고 판정했다(2026-09-05 · F-0007 편 3차).
        if not lines:
            raise ValueError(
                f"{n}장: «{t}» 장인데 뽑힌 원고가 없어요 — "
                f"{', '.join(fields)} 필드가 다 비었거나 필드 이름이 바뀐 것 같아요"
            )
        paragraphs.append("\n".join(lines))
    return paragraphs


def main():
    if len(sys.argv) != 2:
        print("사용법: extract-manuscript.py output/drafts/슬러그", file=sys.stderr)
        return 1
    folder = sys.argv[1]
    src = os.path.join(folder, "slides.json")
    if not os.path.exists(src):
        print(f"slides.json 이 없어요: {src}", file=sys.stderr)
        return 1

    try:
        slides = json.load(open(src, encoding="utf-8"))
    except json.JSONDecodeError as e:
        # json.JSONDecodeError 는 ValueError 의 하위 타입이라, 아래 "모르는 타입"
        # 처리(except ValueError → 2)와 섞이지 않게 여기서 따로 잡는다.
        # 파일이 있긴 한데 못 읽는 문제라 slides.json 없음과 같은 계열(1)로 죽는다.
        print(f"{src} 이 깨졌어요 — {e}", file=sys.stderr)
        return 1

    try:
        paragraphs = extract(slides)
    except ValueError as e:
        # 🔴 조용히 건너뛰지 않는다. 건너뛰면 심판이 구멍 난 원고를 온전한 원고로
        #    읽고 통과시킨다 — 게이트가 있는데 없는 상태가 가장 나쁘다.
        #    (모르는 타입·빈 장 둘 다 여기로 온다 — 안내 문구는 extract() 의
        #    ValueError 메시지 안에 이미 들어 있다)
        print(f"{e}", file=sys.stderr)
        return 2

    out = os.path.join(folder, "manuscript.txt")
    with open(out, "w", encoding="utf-8") as f:
        f.write("\n\n".join(paragraphs) + "\n")
    print(f"{out} — {len(paragraphs)}문단")
    return 0


if __name__ == "__main__":
    sys.exit(main())
