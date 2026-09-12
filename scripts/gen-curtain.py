#!/usr/bin/env python3
"""극장 커튼 에셋을 굽는다 — `brand/assets/curtain/{halfL,halfR,valance}.png`.

왜 코드로 굽나 (2026-09-11 · ADR-0362):
  커튼은 «그린 그림»이 아니라 **규격**이다 — 폭·주름 수·금색이 브랜드 토큰과 물려 있다.
  PNG 만 커밋하면 색을 바꿀 때 다시 그릴 방법이 없어지고, 그러면 아무도 안 바꾼다.
  `prepend-cover.sh` 가 파일이 없으면 이 스크립트를 부른다.

사용법: python3 scripts/gen-curtain.py
"""
import pathlib
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

W, H = 1080, 1920
VH = 250                      # 밸런스(위 천) 높이
GOLD = (0xF5, 0xC5, 0x42)     # --reel-ttl-lead 와 같은 금색
RED = np.array([0x9B, 0x1C, 0x1C], float)
DARK = np.array([0x3A, 0x07, 0x0A], float)
OUT = pathlib.Path("brand/assets/curtain")


def velvet(w, h, folds, flip=False, vfall=0.80):
    """세로 주름 벨벳 한 폭. `flip` 이면 밝은 쪽이 반대다(좌우 한 쌍을 만들 때)."""
    x = np.arange(w)
    f = 0.5 + 0.5 * np.cos(x / w * np.pi * folds)
    f = f * 0.72 + 0.28 * (0.5 + 0.5 * np.cos(x / w * np.pi * folds * 2.55))
    edge = np.linspace(0.55, 1.0, w) if not flip else np.linspace(1.0, 0.55, w)
    lum = (0.42 + 0.58 * f) * edge
    col = DARK[None, :] + (RED - DARK)[None, :] * lum[:, None]
    a = np.repeat(col[None, :, :], h, axis=0) * np.linspace(1.0, vfall, h)[:, None, None]
    return np.clip(a, 0, 255).astype(np.uint8)


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    # ── 좌우 한 폭씩. 8px 씩 겹치게 넓혀 닫혔을 때 가운데 틈이 안 보인다
    for name, flip in (("halfL", False), ("halfR", True)):
        im = Image.fromarray(velvet(W // 2 + 8, H, 9.0, flip)).filter(ImageFilter.GaussianBlur(0.6))
        d = ImageDraw.Draw(im, "RGBA")
        ex = im.width - 3 if not flip else 0        # 안쪽(무대쪽) 모서리 금색 실선
        d.rectangle([ex, 0, ex + 3, H], fill=GOLD + (190,))
        im.save(OUT / f"{name}.png")
    # ── 밸런스 — 물결 밑단 + 금색 술
    im = Image.fromarray(velvet(W, VH, 17.0, vfall=0.86)).convert("RGBA")
    im = im.filter(ImageFilter.GaussianBlur(0.6))
    r = 54
    mask = Image.new("L", (W, VH), 255)
    dm = ImageDraw.Draw(mask)
    dm.rectangle([0, VH - r, W, VH], fill=0)
    for cx in range(0, W + r, 2 * r):
        dm.pieslice([cx - r, VH - 2 * r, cx + r, VH], 0, 180, fill=255)
    im.putalpha(mask)
    d = ImageDraw.Draw(im, "RGBA")
    for cx in range(0, W + r, 2 * r):
        d.arc([cx - r + 2, VH - 2 * r + 2, cx + r - 2, VH - 2], 0, 180, fill=GOLD + (225,), width=7)
        d.ellipse([cx - 9, VH - 16, cx + 9, VH + 2], fill=GOLD + (235,))
    im.save(OUT / "valance.png")
    print(f"✅ 커튼 에셋 3장 → {OUT}")


if __name__ == "__main__":
    main()
