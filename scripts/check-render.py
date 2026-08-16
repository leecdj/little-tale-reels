#!/usr/bin/env python3
"""렌더된 PNG 검수 — check-slides.py가 못 보는 것을 픽셀에서 본다.

왜 필요한가: `check-slides.py`는 slides.json 텍스트만 본다. 그래서 렌더가 통째로 실패해도
(2026-08-06: 로컬 서버가 죽어 Chrome 에러 페이지가 slide-7.png로 저장됨) 아무도 몰랐다.
사람이 PNG를 열어보는 게 유일한 검출기였다.

🔴 이 스크립트가 **못 하는 것** (실측으로 기각된 것들 — 사람 체크리스트에 남겨둔다):
  · **글자 잘림·저대비로 사라진 글자** — 정상 슬라이드도 "저대비 잉크"가 89~94%다.
    흰 카드(saidcard·listbox)가 크림 배경 위에 있기 때문이라 배지 사고와 구분이 안 된다.
    → 근본 대응은 픽셀이 아니라 소스다(`check-slides.py`의 badge 1~2자 규칙).
  · **안전 여백 침범(가장자리 띠가 균일할 때 한정)** — R6이 검사한다(2026-08-07). 기준은
    캔버스 전체 최빈색이 아니라 가장자리 34px 띠 **자체**의 최빈색·균일도다 — 캔버스 전체를
    기준으로 쓰면 일러스트 평면색이 20%를 넘는 순간 균일한 크림 테두리 전체가 잉크로 잡혀
    정상 편이 fail-closed된다(2026-08-07 실측). 띠 균일도가 60% 미만이면 판정을 믿을 수 없어
    실패 대신 경고만 낸다 — 글자·얼굴이 안전영역 밖인지는 여전히 사람이 봐야 한다.
  · **배우 외형 드리프트** — 머리 길이는 색 분포로 구분되지 않는다. 사람이 본다
    (`cardnews-design` 자가 검수).

사용법:
  check-render.py output/drafts/2026-08-06-슬러그

종료 코드: 0 = 통과 · 1 = 실패 · 2 = 입력 오류
"""
import argparse
import json
import os
import sys

try:
    import numpy as np
    from PIL import Image
except ImportError:
    sys.exit("❌ Pillow/numpy 가 필요합니다: pip install pillow numpy")

CANVAS_W = 1080
CANVAS_H = 1350   # 4:5 — 인스타 피드·그리드 규격 (2026-08-07 전환)
# 프로필 그리드는 3:4로 자른다. 1350×3/4 = 1012.5 → 좌우 각 (1080-1012.5)/2 ≈ 34px 이 잘린다.
SAFE_X = 34
# 브랜드 팔레트 5종 실측값(2026-08-06): cream(250,248,245) note(253,251,243)
# peach(253,234,227) butter(249,239,200) sky(226,239,249). mint(226,243,236)은 2026-08-16 폐기.
# 어느 것도 순백이 아니다 — 그래서 "순백이 지배적"이면 렌더 실패로 단정할 수 있다.
WHITE_MIN = 252


def bg_of(path):
    """(배경색, 점유율)을 낸다. 배경 = 최빈색."""
    a = np.array(Image.open(path).convert("RGB"))
    flat = a.reshape(-1, 3)
    cols, cnt = np.unique(flat, axis=0, return_counts=True)
    i = cnt.argmax()
    return tuple(int(x) for x in cols[i]), cnt[i] / len(flat), a.shape


def check(folder):
    fails, warns = [], []
    sj = os.path.join(folder, "slides.json")
    if not os.path.exists(sj):
        sys.exit(f"❌ slides.json 이 없습니다: {sj}")
    slides = json.load(open(sj, encoding="utf-8"))

    # R4. slides.json이 가리키는 이미지가 실제로 있는가 (렌더 시 404 → 빈 자리)
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    for i, s in enumerate(slides):
        for key in ("img", "art"):
            ref = s.get(key)
            if not ref:
                continue
            local = os.path.join(root, "brand", ref.lstrip("/"))
            if not os.path.exists(local):
                fails.append(f"R4 이미지 없음: {i+1}장 {key} — {ref} (→ {local})")

    # R3. 장수 일치
    pngs = sorted(
        (p for p in os.listdir(folder) if p.startswith("slide-") and p.endswith(".png")),
        key=lambda x: int(x[6:-4]),
    )
    if len(pngs) != len(slides):
        fails.append(f"R3 장수: PNG {len(pngs)}장 ≠ slides.json {len(slides)}장")

    bgs = []
    for p in pngs:
        n = int(p[6:-4]) + 1
        bg, share, shape = bg_of(os.path.join(folder, p))
        bgs.append((n, bg, share))

        # R1. 치수
        if shape[1] != CANVAS_W or shape[0] != CANVAS_H:
            fails.append(f"R1 치수: {n}장 {shape[1]}x{shape[0]} (규격 {CANVAS_W}x{CANVAS_H})")

        # R6 — 프로필 그리드(3:4) 크롭 밖으로 잉크가 나가면 잘린다.
        #      기준색을 캔버스 전체 최빈색으로 잡으면 풀블리드에서 뒤집힌다(2026-08-07 실측:
        #      일러스트 평면색이 20%를 넘는 순간 크림 테두리 전체가 잉크로 잡혀 정상 편이 fail-closed).
        #      띠 자체의 최빈색을 기준으로 쓰면 타입을 몰라도 된다 — 띠가 균일하면 그게 여백이고,
        #      균일하지 않으면 애초에 판정할 배경이 없다는 뜻이라 경고로 낮춘다.
        if shape[1] == CANVAS_W:
            a = np.array(Image.open(os.path.join(folder, p)).convert("RGB"), dtype=np.int16)
            edges = np.concatenate([a[:, :SAFE_X], a[:, -SAFE_X:]], axis=1)
            flat = edges.reshape(-1, 3)
            cols, cnt = np.unique(flat, axis=0, return_counts=True)
            i = cnt.argmax()
            edge_bg, edge_share = cols[i], cnt[i] / len(flat)
            dist = np.abs(edges - edge_bg.astype(np.int16)).sum(axis=2)
            # dist 는 RGB 3채널 절대차의 합(0~765). 90이면 채널당 평균 30 — 안티에일리어싱·
            # 종이 질감은 넘기고 글자·테두리는 잡는 선 (2026-08-07 실측으로 정함).
            ink = int((dist > 90).sum())
            if ink > 400:                      # 안티에일리어싱 여유 400px
                msg = f"{n}장 좌우 {SAFE_X}px 안에 잉크 {ink}px — 프로필 그리드에서 잘린다"
                if edge_share < 0.60:
                    warns.append(f"R6 안전영역(경고): {msg}. 가장자리 균일도 {edge_share:.1%}로 낮아 "
                                 f"판정을 믿을 수 없다 — 풀블리드 장이면 정상이다. "
                                 f"글자·얼굴이 안전영역 밖인지 사람이 확인할 것")
                else:
                    fails.append(f"R6 안전영역: {msg}")

        # R2. 렌더 실패 — 순백이 지배적이면 Chrome 에러 페이지이거나 빈 화면이다
        if all(c >= WHITE_MIN for c in bg) and share > 0.35:
            fails.append(
                f"R2 렌더 실패 의심: {n}장 배경이 순백 {bg} {share:.0%} "
                f"— 브랜드 팔레트엔 순백이 없다(서버 죽음/로드 실패 확인)")

        # R2-2 — 렌더가 통째로 비었는데 배경이 순백이 아니면 위 R2가 못 잡는다.
        #        2026-08-07 실측: 재렌더 중 로컬 서버 요청이 씹혀 body 배경(#d9d5cf, 크래프트
        #        회색)만 찍힌 PNG 5장이 나왔다 — 순백이 아니라서 R2를 그냥 통과했다. 우연히
        #        R5(인접 배경 중복)에 걸려서 드러났을 뿐, R5가 없었으면 빈 슬라이드가 게이트를
        #        통과했다. 정상 슬라이드는 고유색이 최소 수만(실측 42,133/88,804/145,377),
        #        빈 화면은 1이다 — 색 값이 아니라 다양성으로 판정하면 팔레트가 바뀌어도 안전하다.
        uniq = len(np.unique(
            np.array(Image.open(os.path.join(folder, p)).convert("RGB")).reshape(-1, 3), axis=0))
        if uniq < 5:
            fails.append(f"R2 빈 렌더: {n}장 고유색 {uniq}개 — 슬라이드가 안 그려졌다 "
                         f"(로컬 서버·템플릿 오류 의심)")

    # R5. 인접 두 장의 배경색이 같으면 안 된다 (DESIGN-STANDARD §1-2).
    #     체크리스트엔 있었지만 아무도 기계로 재지 않았다.
    #     사진형(hook)은 최빈색이 배경이 아니므로(점유율 5% 미만) 비교에서 뺀다.
    solid = [(n, bg) for n, bg, share in bgs if share >= 0.20]
    for (n1, b1), (n2, b2) in zip(solid, solid[1:]):
        if n2 == n1 + 1 and b1 == b2:
            fails.append(f"R5 배경 중복: {n1}장과 {n2}장이 같은 배경색 {b1}")

    return fails, warns, bgs


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("folder")
    ap.add_argument("--quiet", action="store_true")
    a = ap.parse_args()
    if not os.path.isdir(a.folder):
        sys.exit(2)

    fails, warns, bgs = check(a.folder)
    name = os.path.basename(a.folder.rstrip("/"))

    if fails:
        print(f"❌ 렌더 검수 실패 — {name} ({len(fails)}건)")
        for f in fails:
            print(f"   {f}")
    elif not a.quiet:
        print(f"✅ 렌더 검수 통과 — {name} ({len(bgs)}장)")

    if not a.quiet:
        for w in warns:
            print(f"   ⚠️  {w}")
        print("   👤 픽셀로 못 보는 것 — 글자 잘림 · 배우 외형(머리·복장)은 눈으로 확인")

    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
