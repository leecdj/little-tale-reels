#!/usr/bin/env python3
"""네온 배터리 HUD 3종을 **합성한다** — 벤치마크 RefPost0008 이식용.

🔴 왜 그림 생성이 아니라 PIL 합성인가: 이건 «장면»이 아니라 «자막과 같은 층»이다.
   Gemini 로 굽으면 컷마다 모양·글자가 흔들리고(모델은 숫자를 못 그린다 — STYLE 이
   「NO letters, NO numbers」를 강제하는 이유가 그거다), 세 상태의 **동일성**이 깨진다.
   자막을 우리가 얹듯 HUD 도 우리가 얹는다.

   튜브 구조는 원본 실측이다 — **흰색에 가까운 코어 + 색 글로우**(진짜 네온관과 같다).
   코어만 그리면 스티커가 되고, 글로우만 그리면 흐릿한 얼룩이 된다.

만드는 것 (전부 1080x1920 투명 PNG · 그대로 overlay 하면 자리까지 맞는다):
  zero   빨간 네온 · 왼쪽에 작은 빨간 잔량 막대 · 흰 «0%»      (컷 1)
  empty  빨간 네온 · 잔량 막대만 · 글자 없음                    (컷 4 앞)
  full   흰 네온 + 초록 가득 채움 · 흰 «100%»                   (컷 4 뒤)

사용법:
  gen-battery-hud.py <출력폴더> [--cx 0.55] [--cy 0.135] [--w 270]
"""
import argparse
import os
import sys

try:
    from PIL import Image, ImageDraw, ImageFilter, ImageFont
except ImportError:                                     # pragma: no cover
    sys.exit("❌ Pillow 가 없습니다 — scripts/_resolve-py.sh 가 고른 파이썬으로 도세요")

W, H = 1080, 1920
FONT = "/System/Library/Fonts/Supplemental/Arial Rounded Bold.ttf"

# 실측(원본 9.2s 프레임): 튜브 264x115 → 가로세로비 2.3:1
ASPECT = 264 / 115

RED_CORE, RED_GLOW = (255, 232, 234, 255), (255, 42, 60)
GRN_CORE, GRN_GLOW = (255, 255, 255, 255), (80, 226, 60)
FILL_RED = (255, 48, 64, 255)
FILL_GRN = (86, 220, 46, 255)


def _tube(size, box, radius, stroke, nub, colour):
    """튜브 한 겹 — 라운드 사각 외곽선 + 오른쪽 단자."""
    layer = Image.new("RGBA", size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    d.rounded_rectangle(box, radius=radius, outline=colour, width=stroke)
    d.rounded_rectangle(nub, radius=max(4, radius // 3), outline=colour, width=stroke)
    return layer


def build(state, cx, cy, bw):
    """state: zero | empty | full"""
    bh = int(round(bw / ASPECT))
    x0, y0 = int(cx * W - bw / 2), int(cy * H - bh / 2)
    x1, y1 = x0 + bw, y0 + bh
    radius = int(bh * 0.30)
    stroke = max(4, int(bh * 0.085))

    nub_w, nub_h = int(bw * 0.055), int(bh * 0.36)
    nub = (x1, (y0 + y1) // 2 - nub_h // 2, x1 + nub_w, (y0 + y1) // 2 + nub_h // 2)
    body = (x0, y0, x1, y1)

    core_c, glow_c = (GRN_CORE, GRN_GLOW) if state == "full" else (RED_CORE, RED_GLOW)
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))

    # ── 글로우: 같은 형태를 굵게·흐리게 여러 겹. 바깥일수록 옅다.
    for spread, blur, alpha in ((11, 44, 120), (7, 24, 175), (4, 12, 215), (2, 5, 235)):
        g = _tube((W, H), body, radius, stroke + spread * 2, nub,
                  glow_c + (alpha,))
        img = Image.alpha_composite(img, g.filter(ImageFilter.GaussianBlur(blur)))

    # ── 채움: 튜브 «안쪽»에만. 코어를 그리기 전에 깔아야 선이 안 묻힌다.
    pad = stroke + max(3, int(bh * 0.06))
    inner = (x0 + pad, y0 + pad, x1 - pad, y1 - pad)
    fill = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    fd = ImageDraw.Draw(fill)
    if state == "full":
        fd.rounded_rectangle(inner, radius=int(radius * 0.62), fill=FILL_GRN)
    else:
        # 거의 빈 배터리 — 왼쪽에 잔량 한 칸
        bar_w = int((inner[2] - inner[0]) * 0.155)
        fd.rounded_rectangle((inner[0], inner[1], inner[0] + bar_w, inner[3]),
                             radius=int(radius * 0.45), fill=FILL_RED)
    img = Image.alpha_composite(img, fill)

    # ── 코어: 흰색에 가까운 관. 네온의 «뜨거운 속»이다.
    img = Image.alpha_composite(img, _tube((W, H), body, radius, stroke, nub, core_c))

    # ── 글자
    label = {"zero": "0%", "full": "100%"}.get(state)
    if label:
        size = int(bh * 0.60)
        font = ImageFont.truetype(FONT, size)
        td = ImageDraw.Draw(img)
        bb = td.textbbox((0, 0), label, font=font)
        tx = (x0 + x1) // 2 - (bb[2] - bb[0]) // 2 - bb[0]
        ty = (y0 + y1) // 2 - (bb[3] - bb[1]) // 2 - bb[1]
        # 초록판은 채움 위라 흰 글자만으로 읽히고, 빨간판은 어두운 속이라 테두리를 준다
        stroke_w = 0 if state == "full" else max(2, int(size * 0.055))
        td.text((tx, ty), label, font=font, fill=(255, 255, 255, 255),
                stroke_width=stroke_w, stroke_fill=(120, 12, 20, 230))
    return img


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("out")
    ap.add_argument("--cx", type=float, default=0.55, help="배터리 중심 x (화면 폭 비율)")
    ap.add_argument("--cy", type=float, default=0.135, help="배터리 중심 y (화면 높이 비율)")
    ap.add_argument("--w", type=int, default=270, help="튜브 가로 픽셀")
    a = ap.parse_args()

    os.makedirs(a.out, exist_ok=True)
    for state in ("zero", "empty", "full"):
        p = os.path.join(a.out, f"battery-{state}.png")
        build(state, a.cx, a.cy, a.w).save(p)
        print(f"  ✓ {p}")


if __name__ == "__main__":
    main()
