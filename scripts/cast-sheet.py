#!/usr/bin/env python3
"""배우 대조 몽타주 — 시트와 모든 컷을 **한 장에 나란히** 굽는다.

왜 (2026-08-19): 시트콤 1화에서 밀리 머리가 토리 옆에서만 진갈색으로 어두워졌는데
층 2 를 **컷별로** 보느라 놓쳤고, 사용자가 완성본에서 잡았다. 드리프트는 컷 하나에선
안 보이고 **나란히 놓으면 즉시** 보인다 — 그래서 판정 파일을 손에 쥐여준다
(board.png·faces/ 와 같은 처방: 「확인하라」는 지시로는 안 지켜진다).

사용법: python3 scripts/cast-sheet.py <편 폴더>   → {폴더}/cast-check.png
"""
import glob
import os
import sys

import _needs_img  # noqa: F401
from PIL import Image, ImageDraw

def main():
    D = sys.argv[1].rstrip("/")
    w = 240
    tiles = []
    for ref in ("milli-cut.png", "hodu-cut.png", "mom-cut.png"):
        p = os.path.join("brand/assets/character", ref)
        if os.path.exists(p):
            tiles.append(("SHEET", Image.open(p).convert("RGB")))
    for p in sorted(glob.glob(os.path.join(D, "scenes", "cut[0-9].png"))):
        tiles.append((os.path.basename(p)[:-4], Image.open(p).convert("RGB")))
    if not tiles:
        sys.exit("❌ 그림이 없다")
    ims = []
    for label, im in tiles:
        im = im.resize((w, int(w * im.height / im.width)))
        ims.append((label, im))
    h = max(im.height for _, im in ims) + 26
    out = Image.new("RGB", (w * len(ims), h), "white")
    d = ImageDraw.Draw(out)
    for k, (label, im) in enumerate(ims):
        out.paste(im, (k * w, 26))
        d.text((k * w + 6, 5), label, fill=(20, 20, 20))
    outp = os.path.join(D, "cast-check.png")
    out.save(outp)
    print(f"✅ {outp} — 👤 시트(왼쪽 3장)와 컷들의 **머리색·선 굵기**를 나란히 보라")


if __name__ == "__main__":
    main()
