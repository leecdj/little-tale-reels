#!/usr/bin/env python3
# 🔴 보관 (2026-09-01 · P1 게이트 감사 §3-②): ADR-0116:46 (포스터 경로 사망) —
#    호출자 grep 0건이라 `_archive/` 로 옮겼다 (ADR-0138 의 compose-reel.sh v1 선례).
#    되살릴 때 주의: 아래 SANCTUM 이 ADR-0074 **이전** 문구(옛 2블록)라 새 규격 캡션을
#    반려한다 — 캡션·첫 댓글 규칙은 자체 구현 대신 check-comment.py/_caption_shape.py
#    위임으로 재작성할 것 (check-comment.py:22-27 의 «한 곳» 원칙).
"""한 장짜리 리스트 포스터(top5) 검사 — 2026-08-23 신설.

왜 따로 있나:
  `check-slides.py` 는 **캐러셀 전용**이다. 7~9장·인접 배경색·훅 로테이션·레시피 로테이션이
  전부 «여러 장»을 전제한다. 한 장짜리를 넣으면 규칙이 헛돌 뿐 아니라 `items` 가
  dict 리스트라 그 자리에서 크래시한다(2026-08-23 실측).

  그렇다고 게이트 없이 두면 «로그에 없는 편은 만들지 않은 편»과 같은 병이 된다 —
  규칙이 있는데 안 걸리는 게 제일 나쁘다. 그래서 **한 장짜리에 실제로 걸리는 것만** 본다.

무엇을 보나 (캐러셀과 겹치는 규칙은 번호를 같이 적었다):
  절대룰 1  해요체 하나 — 합니다체 0건 (인용 부호 안은 아이·부모의 실제 말이라 제외)
  절대룰 2  본문에 제품·가격 0건
  규칙 11   캡션 본문(구분선 앞) ≤80자 · 물음표로 끝 · 물음표 1개 · 해시태그 없음
            🔴 «본문»에 없다는 뜻이지 캡션 전체가 아니다 — 해시태그는 **맨 끝 한 줄**이다
            (ADR-0031 이 ADR-0014 를 뒤집었다. 첫 댓글에서 뺀다)
  규칙 12   캡션 성역 2블록 (ADR-0009 토씨 고정)
  규칙 18·19 reach.json — alt 비지 않음 · 키워드가 캡션 본문에 실재
  규칙 29·30 첫 댓글 — 답 ≥20자 · 투표 두 갈래 · **해시태그 0개**(ADR-0031) · 구걸 문구 없음
  ADR-0031  해시태그는 캡션 맨 끝 3~5개이고 reach.json 과 글자 그대로 같아야 한다
  포스터 고유
     P1  항목 정확히 5개
     P2  1번 자리가 «말»인가 — said 가 전부 따옴표로 시작한다. 제목이 「하는 말 TOP 5」인데
         번호가 분류명에 붙으면 읽는 사람이 번호와 인용을 맞춰봐야 한다 (2026-08-23 반려)
     P3  항목 3층이 다 찼는가 — said(들어본 말) · why(이 말이 하는 일) · alt(대신 할 말).
         alt 가 비면 벤치마크와 같은 «금지 목록»이 돼 값어치가 사라진다.
         why 가 비면 목록이 «방법»이 못 되고 그냥 금지 목록이다
     P4  PNG 가 슬라이드 수만큼 있는가
     P6  CTA 장 — 4덩어리 고정값(버튼 문구 · 제품 두 줄)과 `variant` (CTA-VARIANTS.md).
         고정값을 같이 바꾸면 어느 안이 이겼는지 영영 못 가른다
     P5  아래 잘림 — 마지막 글자가 캔버스 바닥에 닿았는가 (Pillow 있을 때만).
         밀리 겹침 자체는 픽셀로 못 잡는다(덮인 뒤라 외곽선만 보인다). 그래서 겹침은
         템플릿의 `row:nth-last-child(-n+2){padding-right}` 로 **구조에서** 막고,
         여기서는 그 여백 때문에 줄바꿈이 생겨 카드가 넘쳤는지를 본다

쓰는 법:  python3 scripts/check-poster.py output/drafts/{슬러그}
"""
import json, re, sys, pathlib

ROOT = pathlib.Path(__file__).resolve().parent.parent

BEG = ["댓글로 투표", "댓글 남겨", "저장해주", "공유해주", "팔로우해주", "어느 쪽이신지"]
PROD = ["9,900", "N원", "할인", "쿠폰", "이벤트가"]
SANCTUM = ("매일 밤 한 장, 리틀테일.", "프로필 링크에서 먼저 알려드려요.")


def hapnida(text):
    """인용 부호 안은 뺀다 — 아이·부모가 실제로 하는 말이지 우리 어투가 아니다."""
    stripped = re.sub(r"[“\"'‘][^”\"'’]*[”\"'’]", "", text)
    return [m.group(0) for m in re.finditer(r"([가-힣])니다", stripped)]


def check(folder):
    d = pathlib.Path(folder)
    fails = []
    def need(cond, msg):
        if not cond: fails.append(msg)

    for f in ("slides.json", "caption.txt", "comment.txt", "reach.json", "meta.json"):
        if not (d / f).exists():
            return [f"필수 파일 없음: {f}"]

    deck = json.load(open(d / "slides.json", encoding="utf-8"))
    slide = next((x for x in deck if x.get("type") == "top5"), None)
    if slide is None:
        return ["top5 장이 없습니다"]
    cta = next((x for x in deck if x.get("type") == "cta"), None)
    cap = (d / "caption.txt").read_text(encoding="utf-8")
    body = cap.split("\n—\n")[0].strip()
    com = (d / "comment.txt").read_text(encoding="utf-8")
    ans = com.split("\n\n")[0]
    reach = json.load(open(d / "reach.json", encoding="utf-8"))
    items = slide.get("items", [])

    # 절대룰 1·2
    prose = json.dumps({k: v for k, v in slide.items() if k != "items"}, ensure_ascii=False)
    prose += " ".join(i.get("why", "") for i in items)
    hits = hapnida(prose + cap + com)
    need(not hits, f"절대룰 1 합니다체: {hits}")
    need(not any(w in body for w in PROD), "절대룰 2·5 본문에 제품·가격 언급")

    # 규칙 11·12 — 캡션
    need(len(body) <= 80, f"규칙 11 캡션 본문 {len(body)}자 (≤80)")
    need(body.endswith("?"), "규칙 11 캡션이 물음표로 안 끝남")
    need(body.count("?") == 1, f"규칙 11 캡션 물음표 {body.count('?')}개 (1개)")
    need("#" not in body, "규칙 12 캡션에 해시태그")
    for s in SANCTUM:
        need(s in cap, f"규칙 12 성역 누락: {s}")

    # 규칙 18·19 — 도달
    need(bool(reach.get("alt", "").strip()), "규칙 18 alt 비어 있음")
    miss = [k for k in reach.get("keywords", []) if k not in body]
    need(not miss, f"규칙 19 키워드가 캡션 본문에 없음: {miss}")

    # 규칙 29·30 — 첫 댓글
    need(len(ans) >= 20, f"규칙 29 첫 댓글 답 {len(ans)}자 (≥20)")
    need(com.count("①") == 1 and com.count("②") == 1, "규칙 29 투표 두 갈래 아님")
    need("#" not in com,
         "규칙 29 첫 댓글에 해시태그 — ADR-0031 이후 편은 캡션 맨 끝이다")
    tail = cap.strip().split("\n")[-1].strip()
    need(tail == " ".join(reach.get("hashtags", [])),
         f"ADR-0031 캡션 끝줄이 reach.json 해시태그와 다름: {tail!r}")
    need(3 <= len(reach.get("hashtags", [])) <= 5,
         f"ADR-0031 해시태그 {len(reach.get('hashtags', []))}개 — 3~5개다")
    need(not any(b in cap + com for b in BEG), "규칙 30 구걸 문구")

    # 포스터 고유
    need(len(items) == 5, f"P1 항목 {len(items)}개 (5개)")
    odd = [i.get("said") for i in items if not str(i.get("said", "")).lstrip().startswith(("“", '"'))]
    need(not odd, f"P2 1번 자리가 «말»이 아님(따옴표로 시작해야 함): {odd}")
    empty = [n + 1 for n, i in enumerate(items)
             if not (i.get("said") and i.get("why") and i.get("alt"))]
    need(not empty, f"P3 3층이 안 찬 항목: {empty}")
    missing = [f"slide-{i}.png" for i in range(len(deck)) if not (d / f"slide-{i}.png").exists()]
    need(not missing, f"P4 PNG 없음: {missing}")

    # P6 — CTA 고정 4덩어리
    if cta is None:
        fails.append("P6 CTA 장이 없습니다 (절대룰 3 — 팔로우가 1순위)")
    else:
        need(cta.get("follow") == "팔로우하고 받기",
             f"P6 버튼 문구 고정값 아님: {cta.get('follow')!r}")
        for line in ("아이가 직접 만드는 동화책, 곧 나와요.",
                     "[[프로필 링크]]에서 먼저 알려드려요."):
            need(line in (cta.get("soft") or ""), f"P6 제품 줄 누락: {line}")
        need(cta.get("variant") in ("V1", "V2", "V3", "V4"),
             f"P6 variant 없음/미지값: {cta.get('variant')!r}")
        need(bool(cta.get("img")), "P6 CTA 그림 없음")

    # P5 — 아래 잘림. 넘치면 착지 줄·마지막 행이 캔버스 밖으로 밀린다.
    if (d / "slide-0.png").exists():
        try:
            from PIL import Image
            import numpy as np
        except ImportError:
            fails.append("P5 건너뜀 — Pillow/numpy 없는 파이썬입니다 "
                         "(. scripts/_resolve-py.sh 로 $PY 를 잡아 다시 돌리세요)")
        else:
            im = np.asarray(Image.open(d / "slide-0.png").convert("RGB")).astype(int)
            ink = (np.abs(im - im[5, 5]).sum(2) > 60).any(1)
            last = int(np.where(ink)[0].max())
            need(last <= im.shape[0] - 18,
                 f"P5 아래 잘림: 마지막 잉크 y={last} / 캔버스 {im.shape[0]} "
                 "— 글자가 바닥에 닿았습니다(줄바꿈으로 넘쳤을 수 있습니다)")
    return fails


if __name__ == "__main__":
    if len(sys.argv) < 2:
        sys.exit("사용법: check-poster.py output/drafts/{슬러그} [...]")
    bad = 0
    for folder in sys.argv[1:]:
        fails = check(folder)
        name = pathlib.Path(folder).name
        if fails:
            bad += 1
            print(f"❌ {name}")
            for f in fails: print(f"   · {f}")
        else:
            print(f"✅ {name}")
    sys.exit(1 if bad else 0)
