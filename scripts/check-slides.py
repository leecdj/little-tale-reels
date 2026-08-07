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
import json
import os
import re
import sys

# 산문 필드만 검사한다. 마크업 토큰·경로·영문 프롬프트는 문장이 아니다.
#   ⚠️ 템플릿 SLIDES 스키마 전체를 덮어야 한다. `big`을 빼먹었더니 stat 장의 **가장 큰 글씨**가
#   검사 밖이라 4~7세 오기를 놓쳤다(2026-08-06 자체 검증에서 발견).
#   ⚠️ 2026-08-07 Task 9: `mind`(quote 하단 부모 속마음 카드, cardnews.html:193-198)도
#   빠져 있었다 — 추가 안 하면 해요체·제품위치·길이 검사가 이 필드를 그냥 건너뛴다.
#   ⚠️ 2026-08-07 최종 리뷰 F1: `proof`(note 하단 근거 밴드, cardnews.html:589)도 형제 필드
#   `mind`와 같이 빠져 있었다 — proof에 합니다체·가격·제품 홍보가 들어가도 검수를 그냥 통과했다
#   (daily-run.sh가 이 종료코드로 폰 전송을 막으므로 fail-open이었다).
PROSE_KEYS = {
    "headline", "punch", "sub", "title", "text", "said", "after",
    "line", "big", "label", "caption", "promise", "follow", "soft",
    "kicker", "badge", "bad", "good", "badTag", "goodTag",
    "foot", "hint", "sign", "mind", "proof",
}
# 제목류는 2줄, 본문류는 3줄.
TITLE_KEYS = {"headline", "title", "punch", "line", "big"}
BODY_KEYS = {"text", "sub", "label", "caption", "said", "after", "promise", "soft", "foot", "mind", "proof"}

CAPTION_SANCTUARY = [
    ("구분선", "\n—\n"),
    ("정기성 약속", "매일 밤 한 장, 리틀테일."),
    ("런칭 예고", "아이가 직접 만드는 동화책, 곧 나와요."),
]

# 이력 규칙 — RECIPES.md 규칙 1 · DESIGN-STANDARD §1-2.
#   ⚠️ "1장 스타일 번갈기"는 넣지 않는다. 2026-08-06 폐기됐다(1장은 hook 팝업북 고정,
#      RECIPES.md 규칙 2). 폐기된 규칙을 코드로 되살리면 문서와 코드가 싸운다.
HIST_N = 3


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
    entries.sort(key=lambda e: e.get("date", ""))
    return entries


def check_history(meta, log):
    """최근 편들과 겹치는지 본다. 겹치면 실패 문자열 목록을 낸다."""
    fails = []
    recent = log[-HIST_N:]
    prev = log[-1] if log else None

    recipes = [e.get("recipe") for e in recent]
    if log and meta.get("recipe") in recipes:
        fails.append(f"A1 레시피: {meta.get('recipe')} 가 최근 {HIST_N}편 {recipes} 에 이미 있음")

    castings = [e.get("casting") for e in recent]
    if (len(castings) == HIST_N and len(set(castings)) == 1
            and meta.get("casting") == castings[0]):
        fails.append(f"A3 캐스팅: 최근 {HIST_N}편이 전부 {castings[0]} — 이번엔 다른 부모로")

    if prev and meta.get("palette") and meta.get("palette") == prev.get("palette"):
        fails.append(f"A4 팔레트: 직전 편과 같은 {meta.get('palette')} — 연속 중복 금지")

    # A5 는 A1~A4(브랜드가 지루해 보이는 문제)와 결이 다르다. 이건 **내용이 겹치는** 문제다.
    #   실측(2026-08-07): 5편 중 2편이 P1/이야기 만들기로 같은 칸이었고,
    #   서브토픽 31칸 중 4칸만 쓰고 있었다. 흐름을 아무리 바꿔도 소재가 같으면 같아 보인다.
    subtopics = [e.get("subtopic") for e in recent]
    if log and meta.get("subtopic") and meta.get("subtopic") in subtopics:
        fails.append(
            f"A5 서브토픽: {meta.get('subtopic')} 가 최근 {HIST_N}편 {subtopics} 에 이미 있음 — "
            f"빈 칸에서 고를 것: python3 scripts/viz-coverage.py "
            f"--topics docs/TOPICS.md --log data/log.jsonl --list-gaps")

    # A6 — 질감 조합. 폼이 같아도 질감이 다르면 다르게 보인다(스펙 §2 확장 ③).
    #      순서는 의미가 없으므로 집합으로 비교한다.
    tx = meta.get("texture")
    if prev and tx and prev.get("texture") and set(tx) == set(prev["texture"]):
        fails.append(f"A6 질감: 직전 편과 같은 조합 {sorted(tx)} — 5종(rip·grid·tape·hl·arrow) 중 "
                     f"편당 2개를 직전 편과 다르게 고를 것")

    return fails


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
                out += [(i + 1, "items", x, has_img) for x in v]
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

    # 1. 해요체 하나 (절대룰 1) — 한 편에 두 어투가 섞이면 계정 목소리가 무너진다
    for n, k, v, _ in fields:
        hits = hapnida(v)
        if hits:
            fails.append(f"1 해요체: {n}장 {k} — 합니다체 «{', '.join(hits)}» in «{v.splitlines()[0]}»")

    # 2. 제품 언급은 마지막 cta에만 (절대룰 2)
    for n, k, v, _ in fields:
        if re.search(r"(동화책|리틀테일|프로필 링크)", v) and n != len(slides):
            fails.append(f"2 제품위치: {n}장 {k} — 마지막 장이 아닌데 제품을 말함")

    # 3. 가격·할인 (절대룰 5). "무료"는 맥락에 따라 쓸 수 있어 경고로만 둔다
    for n, k, v, _ in fields:
        if re.search(r"\d[\d,]*\s*원|할인|세일|반값|프로모|쿠폰", v):
            fails.append(f"3 가격: {n}장 {k} — «{v}»")
        elif "무료" in v:
            warns.append(f"3 가격(경고): {n}장 {k} — «무료» 표현 확인 필요")

    # 4. 타입 다양성 (DESIGN-STANDARD §1)
    dup = [f"{i+1}장" for i in range(1, len(types)) if types[i] == types[i - 1]]
    if dup:
        fails.append(f"4 타입: 연속 중복 {', '.join(dup)}")
    if len(set(types)) < 5:
        fails.append(f"4 타입: {len(set(types))}종뿐 (최소 5종)")

    # 5. 이력 규칙 — meta.json 이 있어야 판정된다. 없으면 지어내지 말고 사람에게 넘긴다.
    mf = os.path.join(folder, "meta.json")
    if os.path.exists(mf):
        meta = json.load(open(mf, encoding="utf-8"))
        fails += check_history(meta, load_log(log_path))
    else:
        manual.append("5 이력: meta.json 이 없어 레시피·캐스팅·팔레트 중복을 검사하지 못했습니다"
                      " — docs/SWIPE-FILE.md 제작 로그로 직접 확인")

    # 6. 훅 정보량 (문장 규칙 2-1) — 기계 판정이 거칠어 경고로만
    head = (slides[0].get("headline") or slides[0].get("said") or "").replace("\n", " ")
    if not re.search(r"(아이|아빠|엄마|우리|아기)", head):
        warns.append(f"6 훅(경고): 주어가 안 보임 — «{head}»")

    # 7. 길이 상한 (문장 규칙 2)
    for n, k, v, has_img in fields:
        lines = v.count("\n") + 1
        if k in TITLE_KEYS and lines > 2:
            fails.append(f"7 길이: {n}장 {k} {lines}줄 (제목 상한 2줄)")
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

    # 11~12. 캡션
    cf = os.path.join(folder, "caption.txt")
    if not os.path.exists(cf):
        fails.append("11 캡션: caption.txt 가 없습니다 (자동 게시가 실패한다)")
    else:
        cap = open(cf, encoding="utf-8").read()
        body = cap.split("#")[0].strip()
        # 연령·해요체는 캡션에도 똑같이 건다 — 슬라이드만 보면 캡션으로 새어 나간다
        for m in re.finditer(r"(\d)\s*[~\-–]\s*(\d)\s*세", body):
            if (m.group(1), m.group(2)) != ("4", "8"):
                fails.append(f"8 연령: 캡션 — «{m.group(0)}» (정본 4~8세)")
        for h in hapnida(body):
            fails.append(f"1 해요체: 캡션 — 합니다체 «{h}»")
        if len(body) > 400:
            fails.append(f"11 캡션: 본문 {len(body)}자 (상한 400자)")
        for name, needle in CAPTION_SANCTUARY:
            if needle not in cap:
                fails.append(f"12 캡션 성역: {name} 블록이 없습니다")
        tags = cap.count("#")
        if not 12 <= tags <= 15:
            warns.append(f"12 해시태그(경고): {tags}개 (권장 12~15)")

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
        with open(a.log, "a", encoding="utf-8") as f:
            f.write(json.dumps(json.load(open(mf, encoding="utf-8")),
                               ensure_ascii=False) + "\n")
        if not a.quiet:
            print(f"   📝 이력 추가됨: {a.log}")

    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
