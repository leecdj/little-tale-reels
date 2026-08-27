#!/usr/bin/env python3
"""장면 그림 속 «글자»를 생성이 아니라 **합성**으로 넣는다.

🔴 왜 생겼나 (2026-08-26 · 사용자 반려 세 번):
「글 읽는 장면을 진짜 책처럼」을 하려고 프롬프트에 한국어 한 줄을 넣었다. 결과:
  · 1차 — 페이지 글자는 나왔는데 배경 책등·가방에 **깨진 한글·엉뚱한 영문**이 샜다
  · 2차 — 페이지 글자가 **180도 뒤집혀** 인쇄됐다 (카메라 위치를 못 박아도 그대로)
  · 3차 — 학습지의 «가나다라»가 가나다라가 아니었다 (사용자: 「이거 진짜 실사처럼 해야 돼」)

세 번 다 같은 벽이다 — **이미지 모델은 한글 자소를 정확히 못 쓴다.** 프롬프트를 더
세게 쓰는 건 도박이고, 도박은 매번 돈이다(삽질 방지 규칙 ②).

🔴 그런데 이 레포는 **이미 답을 알고 있었다.** 자막·리스트 판·연구 카드·CTA 는 전부
   «글자는 HTML/폰트가 굽고 그림은 모델이 굽는다»로 갈라져 있다. 장면 **안**의 글자만
   그 원칙에서 빠져 모델에게 맡겨져 있었다. 그 예외를 없앤다.

## 어떻게 도나

1. `scene-prompt.py` 가 글자 자리를 **평평한 마젠타(#FF00FF) 판**으로 그리라고 시킨다.
   마젠타는 이 레포가 이미 키 색으로 쓰는 색이다(`gen-scene.sh` cutout — 「눈·분필에
   마젠타가 없어서 안전」). 모델은 «색 면»은 잘 그린다 — 못 하는 건 자소다.
2. 이 스크립트가 그 마젠타 면을 찾아 **네 모서리**를 잡고,
3. 진짜 한글 폰트로 글자를 그린 뒤 **원근 변환**으로 그 사각형에 정확히 얹는다.

그래서 글자는 **항상 옳고, 항상 정방향**이다. 페이지가 기울어 있어도 네 모서리를
따라가므로 «책 위에 인쇄된» 것으로 보인다.

## 대본 필드

    "overlay": {"kind": "line",  "text": "곰이 숲으로 걸어갔어요"}   # 그림책 한 줄
    "overlay": {"kind": "grid",  "text": "가 나 다 라 마 바 사 아"}  # 한글 학습지 자모 표

`kind` 가 결정하는 건 **글자를 어떻게 배치하나**뿐이다 — 찾는 법·얹는 법은 같다.

사용법 (🔴 numpy·PIL 이 있는 인터프리터로 — `. scripts/_resolve-py.sh` 의 $PY):
    bash -c '. scripts/_resolve-py.sh; "$PY" scripts/overlay-page-text.py output/drafts/{슬러그}'
    옵션: --cut N

원본은 `cutN.pre-overlay.png` 로 남긴다 — 잘못 얹으면 되돌리기가 0원이어야 한다.
종료 코드: 0 = 성공(얹을 게 없어도 0) · 1 = 마젠타를 못 찾음 · 2 = 입력 오류
"""
import argparse
import glob
import json
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

# 🔴 폰트는 **시스템 한글 폰트**를 쓴다. 브랜드 폰트(Jua·Gowun Dodum)는 웹폰트라
#    로컬에 TTF 가 없다 — 그건 HTML 렌더(자막·판)가 쓰는 경로고 여기는 PIL 이다.
#    장면 «안»의 인쇄물은 브랜드 서체가 아니라 «책에 인쇄된 글씨»여야 하므로
#    본문용 고딕이 오히려 맞다.
FONT_CANDIDATES = [
    ("/System/Library/Fonts/AppleSDGothicNeo.ttc", 2),   # Regular
    ("/System/Library/Fonts/Supplemental/AppleGothic.ttf", 0),
]
INK = (58, 48, 40)          # 책 인쇄 잉크 — 순검정은 그림 위에서 튄다
KEY = (255, 0, 255)         # 마젠타 키
TOL = 70                    # 키 색 허용 오차 (그림자·블러가 섞인다)


def _font(size):
    for path, idx in FONT_CANDIDATES:
        if os.path.exists(path):
            try:
                return ImageFont.truetype(path, size, index=idx)
            except OSError:
                continue
    sys.exit("❌ 한글 폰트를 못 찾았습니다 — FONT_CANDIDATES 를 고치세요")


def _hull(pts):
    """볼록 껍질 (monotone chain) — cv2 없이."""
    pts = sorted(set(map(tuple, pts)))
    if len(pts) <= 2:
        return pts

    def half(ps):
        out = []
        for p in ps:
            while len(out) >= 2:
                (x1, y1), (x2, y2) = out[-2], out[-1]
                if (x2 - x1) * (p[1] - y1) - (y2 - y1) * (p[0] - x1) <= 0:
                    out.pop()
                else:
                    break
            out.append(p)
        return out
    return half(pts)[:-1] + half(pts[::-1])[:-1]


def find_key_quad(im):
    """마젠타 면의 네 모서리를 (좌상, 우상, 우하, 좌하) 순으로 돌려준다.

    🔴 **극점 네 개로 잡으면 안 된다** (2026-08-26 실측). 처음엔 x+y·x−y 의 극점을 썼는데,
    조금 기울어진 판에서 «우상»과 «우하»가 **같은 픽셀**로 잡혀 행렬이 특이해졌다
    (cut1: (593,576) 이 두 번). 볼록 껍질에서 **최소 넓이 회전 사각형**을 찾는다 —
    회전 각도를 껍질 변마다 대 보는 표준 방법이고, 결과가 절대 퇴화하지 않는다.
    """
    a = np.asarray(im.convert("RGB")).astype(int)
    d = ((np.abs(a[:, :, 0] - KEY[0]) < TOL) & (a[:, :, 1] < TOL)
         & (np.abs(a[:, :, 2] - KEY[2]) < TOL))
    ys, xs = np.nonzero(d)
    if len(xs) < 400:                      # 자잘한 얼룩은 키가 아니다
        return None, len(xs)
    hull = _hull(list(zip(xs.tolist(), ys.tolist())))
    if len(hull) < 3:
        return None, len(xs)
    H = np.array(hull, dtype=float)
    best = None
    for k in range(len(hull)):
        p0, p1 = H[k], H[(k + 1) % len(hull)]
        e = p1 - p0
        L = float(np.hypot(*e))
        if L < 1e-6:
            continue
        u = e / L
        v = np.array([-u[1], u[0]])
        pu, pv = H @ u, H @ v
        area = (pu.max() - pu.min()) * (pv.max() - pv.min())
        if best is None or area < best[0]:
            best = (area, u, v, pu.min(), pu.max(), pv.min(), pv.max())
    _, u, v, u0, u1, v0, v1 = best
    # 🔴 **모서리 순서를 각도로 정렬하면 안 된다** (2026-08-26 2차 실측 — 글자가 또 뒤집혔다).
    #    판의 «위»는 «화면 위»가 아니다 — 기울어진 사각형에선 각도 정렬이 한 칸 밀린다.
    #    글줄은 **긴 변**을 따라 흐르고, 그 긴 변 중 **y 가 작은 쪽**이 위다. 그렇게 못 박는다.
    # 🔴 «긴 변을 따라 쓴다»도 틀렸다 (3차 실측 — 세로로 긴 학습지 판에서 글자가 90도 누웠다).
    #    판이 세로로 길면 긴 변은 «아래»지 «오른쪽»이 아니다. 판의 모양이 아니라
    #    **화면의 방향**을 따른다: 글줄 방향은 화면 오른쪽에, 줄 내림 방향은 화면 아래에
    #    제일 가까운 축을 고른다. 네 조합(축 2 × 부호 2)을 다 재서 제일 잘 맞는 것을 쓴다.
    best_o = None
    for swap in (False, True):
        aa, bb = (v, u) if swap else (u, v)
        a_lo, a_hi = (v0, v1) if swap else (u0, u1)
        b_lo, b_hi = (u0, u1) if swap else (v0, v1)
        for sa in (1, -1):
            for sb in (1, -1):
                A, B = aa * sa, bb * sb
                score = float(A[0]) + float(B[1])      # →오른쪽 + ↓아래 에 가까울수록 크다
                if best_o is None or score > best_o[0]:
                    ax0, ax1 = (a_lo, a_hi) if sa > 0 else (-a_hi, -a_lo)
                    bx0, bx1 = (b_lo, b_hi) if sb > 0 else (-b_hi, -b_lo)
                    best_o = (score, A, B, ax0, ax1, bx0, bx1)
    _, a_vec, b_vec, a0, a1, b0, b1 = best_o
    c = np.array([a0 * a_vec + b0 * b_vec,            # 좌상
                  a1 * a_vec + b0 * b_vec,            # 우상
                  a1 * a_vec + b1 * b_vec,            # 우하
                  a0 * a_vec + b1 * b_vec])           # 좌하
    return [(int(round(x)), int(round(y))) for x, y in c], len(xs)


def _coeffs(dst, src):
    """PIL PERSPECTIVE 계수 — dst(출력) 네 점이 src(입력) 네 점에서 오도록."""
    m = []
    for (x, y), (u, v) in zip(dst, src):
        m.append([x, y, 1, 0, 0, 0, -u * x, -u * y])
        m.append([0, 0, 0, x, y, 1, -v * x, -v * y])
    # 8식 8미지수 — 정확해가 있다. `np.matrix` 를 쓰면 (1,8)/(8,1) 이 헷갈려 터진다.
    A = np.array(m, dtype=float)
    B = np.array(src, dtype=float).reshape(8)
    return np.linalg.solve(A, B)


def render_text(kind, text, w, h):
    """평평한 직사각형(w×h)에 글자를 그려 RGBA 로 돌려준다."""
    card = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    dr = ImageDraw.Draw(card)
    if kind == "grid":
        # 자모 표 — 칸을 나눠 한 글자씩. 학습지가 «진짜 학습지»로 보이려면 격자가 있어야 한다.
        cells = [t for t in text.split() if t]
        # 🔴 **칸 수를 판의 가로세로비에서 뽑는다** (2026-08-26 실측 — 세로로 긴 판에서
        #    8열로 깔았더니 글자가 **세로로 흐르는 표**가 됐다). 칸이 정사각형에 가깝도록 고른다.
        n = max(1, len(cells))
        best = None
        for k in range(1, n + 1):
            r = (n + k - 1) // k
            ratio = (w / k) / (h / r)
            score = abs(math.log(ratio)) + 0.05 * abs(k - r)
            if best is None or score < best[0]:
                best = (score, k, r)
        cols, rows = best[1], best[2]
        cw, ch = w / cols, h / rows
        size = int(min(cw, ch) * 0.62)
        f = _font(size)
        for i, ch_ in enumerate(cells):
            cx = (i % cols) * cw + cw / 2
            cy = (i // cols) * ch + ch / 2
            dr.text((cx, cy), ch_, font=f, fill=INK + (255,), anchor="mm")
        for c in range(1, cols):
            dr.line([(c * cw, 0), (c * cw, h)], fill=(150, 140, 130, 90), width=max(1, h // 90))
        for r in range(1, rows):
            dr.line([(0, r * ch), (w, r * ch)], fill=(150, 140, 130, 90), width=max(1, h // 90))
    else:
        # 한 줄 — 폭에 맞춰 크기를 낮춰가며 채운다
        size = int(h * 0.72)
        while size > 8:
            f = _font(size)
            if dr.textlength(text, font=f) <= w * 0.94:
                break
            size -= 2
        f = _font(size)
        dr.text((w / 2, h / 2), text, font=f, fill=INK + (255,), anchor="mm")
    return card


def apply(path, kind, text):
    """🔴 **몇 번을 돌려도 같은 결과여야 한다** (2026-08-26 실측 — 안 그래서 새로 구운 두 장을 날렸다).

    처음엔 «백업이 없을 때만 만든다»로 짰다. 그래서 ①다시 구운 그림의 원본은 백업이 안 되고
    ②사람이 백업에서 되살리면 **새로 구운 것을 옛것으로 덮는다.** 실제로 그렇게 두 장을 잃었다.

    판정은 «지금 파일에 마젠타가 있나»로 한다:
      · 있다 → **새로 구운 그림**이다. 백업을 이걸로 새로 쓰고 여기서 합성한다.
      · 없다 + 백업이 있다 → 이미 합성한 그림이다. **백업에서 다시** 합성한다(멱등).
    """
    # 🔴 **백업은 `scenes/` 밖에 둔다** (2026-08-27 실측). 처음엔 `cutN.pre-overlay.png` 로
    #    나란히 뒀는데, `check-layer2.py --init` 이 `scenes/*.png` 를 글로브해서
    #    **백업을 컷으로 세었다** — 층2 표에 없는 컷 여섯 줄이 생기고 진짜 컷 넷이 빠졌다.
    #    내가 만든 중간 산출물을 원장에 안 적어서 난 일이다(CLAUDE.md §9).
    #    숨은 하위 폴더로 내리면 다른 스크립트의 «컷 목록»에 안 섞인다.
    _bd = os.path.join(os.path.dirname(path), ".pre-overlay")
    os.makedirs(_bd, exist_ok=True)
    bak = os.path.join(_bd, os.path.basename(path))
    im = Image.open(path).convert("RGB")
    quad, n = find_key_quad(im)
    if not quad and os.path.exists(bak):
        im = Image.open(bak).convert("RGB")
        quad, n = find_key_quad(im)
    elif quad:
        im.save(bak)                       # 새 굽기 — 백업을 갈아 쓴다
    if not quad:
        return False, f"마젠타 면을 못 찾음 (픽셀 {n}개)"
    xs = [p[0] for p in quad]
    ys = [p[1] for p in quad]
    w = max(8, int(max(xs) - min(xs)))
    h = max(8, int(max(ys) - min(ys)))
    card = render_text(kind, text, w, h)
    # 카드의 네 모서리 → 그림 속 네 모서리
    src = [(0, 0), (w, 0), (w, h), (0, h)]
    # 🔴 **너무 기울면 글자가 «이탤릭»으로 읽힌다** (2026-08-27 사용자 「저거 italics 로
    #    하지 마」). 진짜 이탤릭이 아니라 원근 워프의 전단(shear)이다 — 바닥에 평평히
    #    놓인 책을 비스듬히 내려다본 컷에서 심하다(그 컷은 결국 «글자 없는 그림책»으로
    #    다시 뽑았다). 막지는 않는다 — 기울기 자체는 종이에 얹힌 글자의 조건이다.
    #    대신 **재서 알린다**: 위·아래 변의 기울기 차가 크면 사람이 보고 판단하게 한다.
    (x0, y0), (x1, y1), (x2, y2), (x3, y3) = quad
    _sh = abs((x1 - x0) and (y1 - y0) / (x1 - x0) or 0.0)
    if _sh > 0.45:
        print(f"  ⚠️ {os.path.basename(path)} 판이 많이 기울었다 (윗변 기울기 {_sh:.2f}) — 글자가 «이탤릭»처럼 "
              f"보일 수 있다. 실물을 보고 아니다 싶으면 그 컷은 글자 없이 다시 뽑아라")
    warped = card.transform(im.size, Image.PERSPECTIVE, _coeffs(quad, src), Image.BICUBIC)
    # 🔴 마젠타를 먼저 «종이색»으로 덮는다. 안 덮으면 글자 사이로 형광 분홍이 비친다.
    #    두 가지를 실측으로 고쳤다 (2026-08-26 · 1차 합성본에서 눈으로 보고):
    #    ① **테두리에 분홍이 남았다** — 판 경계는 안티에일리어싱이라 순수 마젠타가 아니다.
    #       느슨한 문턱으로 한 번 더 잡고 마스크를 **팽창**시켜 경계까지 먹는다.
    #    ② **하얀 직사각형이 떠 보였다** — 고정 크림색으로 칠했더니 주변 종이보다 밝았다.
    #       판 **둘레의 실제 색**을 중앙값으로 떠서 그 색으로 채운다.
    a = np.asarray(im).astype(int)
    loose = ((a[:, :, 0] - a[:, :, 1] > 40) & (a[:, :, 2] - a[:, :, 1] > 40))
    mask = Image.fromarray((loose * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(5))
    d = np.asarray(mask) > 0
    ring = np.asarray(Image.fromarray((d * 255).astype(np.uint8))
                      .filter(ImageFilter.MaxFilter(15))) > 0
    ring &= ~d
    base = np.asarray(im).copy()
    #    🔴 링 전체의 중앙값을 쓰면 **회갈색**이 나온다 — 링에 삽화·손·책 그림자가 섞이기
    #       때문이다(1차 실측: 판이 회색 스티커처럼 떴다). 종이는 그 주변에서 **밝은 쪽**이라
    #       링 픽셀 중 밝기 상위 40%만 골라 중앙값을 뜬다.
    #    🔴 «밝은 쪽»만으로도 부족했다 (2차 실측: 판이 회색 스티커로 남았다) — 링에 곰 삽화와
    #       어두운 담요가 섞여 있었다. 종이는 밝고 **채도가 낮다**(R≈G≈B). 둘을 같이 건다.
    if ring.any():
        rp = base[ring].astype(float)
        lum = rp @ np.array([0.299, 0.587, 0.114])
        sat = rp.max(axis=1) - rp.min(axis=1)
        sel = (sat < 45) & (lum >= np.percentile(lum, 55))
        keep = rp[sel] if sel.sum() >= 30 else rp[lum >= np.percentile(lum, 75)]
        fill = np.median(keep, axis=0).astype(np.uint8)
    else:
        fill = np.array([250, 245, 235], dtype=np.uint8)
    #    🔴 **가장자리를 부드럽게 문다** — 딱 잘라 칠하면 종이 위에 «스티커»가 붙은 것처럼
    #       직사각형 경계가 보인다. 마스크를 흐려서 몇 px 에 걸쳐 섞는다.
    soft = np.asarray(Image.fromarray((d * 255).astype(np.uint8))
                      .filter(ImageFilter.GaussianBlur(2.5))).astype(float) / 255.0
    soft = soft[:, :, None]
    base = (base.astype(float) * (1 - soft) + fill.astype(float) * soft).astype(np.uint8)
    out = Image.fromarray(base)
    out.paste(warped, (0, 0), warped)
    out.save(path)
    return True, f"마젠타 {n}px → {kind} · 네 모서리 {quad}"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("folder")
    ap.add_argument("--cut", type=int)
    a = ap.parse_args()
    src = os.path.join(a.folder, "storyboard.json")
    if not os.path.exists(src):
        sys.exit(f"❌ storyboard.json 없음: {src}")
    d = json.load(open(src, encoding="utf-8"))
    todo = [c for c in d.get("cuts", [])
            if (c.get("overlay") or {}).get("text")
            and (a.cut is None or c.get("n") == a.cut)]
    if not todo:
        print("   얹을 글자가 없습니다 (cuts[].overlay 미지정)")
        return 0
    bad = 0
    for c in todo:
        ov = c["overlay"]
        for suffix in ("", "-a"):
            p = os.path.join(a.folder, "scenes", f"cut{c['n']}{suffix}.png")
            if not os.path.exists(p):
                continue
            ok, msg = apply(p, ov.get("kind", "line"), ov["text"])
            print(f"  {'✓' if ok else '❌'} cut{c['n']}{suffix}  {msg}")
            bad += 0 if ok else 1
    print(f"✅ {a.folder}/scenes/ · 원본은 *.pre-overlay.png")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
