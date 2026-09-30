#!/usr/bin/env python3
"""제목 띠 + 연기 자막(흰 형광펜)을 한 화면에 얹어 «자리»만 본다.

🔴 목업은 **레포 밖**에 쓴다 — 산출물이 아니라 검토용이라, 편 폴더에 떨어뜨리면
   돌릴 때마다 워킹 트리가 더러워지고 그게 매번 커밋 압박이 된다(2026-09-19 실측).
   자리는 $TMPDIR(없으면 /tmp). 다른 데 쓰려면 인자로 준다:
       python3 make-capmock.py [출력디렉터리]

🔴 장면 그림이 없는 상태에서 «글자가 어디 서는가»만 판정하는 용도다. 산출물이 아니다.
규격 출처는 brand/reel-frame.css 의 `.frame.s:not(.rc) .cap` —
  흰 형광펜 rgba(255,255,255,.92) · 글씨 #17131F · 하단 19% · max-width 84% · Jua
"""
import os
import pathlib
import sys
from PIL import Image, ImageDraw, ImageFont

W, H = 1080, 1920
HERE = pathlib.Path(__file__).resolve().parent
FONT = HERE.parents[3] / "brand" / "fonts" / "Jua-Regular.ttf"
CAPS = [("컷1 · 대사", '"그만해."'),
        ("컷3", "그런데 또 가져가요"),
        ("컷4 · 대사", '"나 진짜 싫어!"'),
        ("컷5 · 줄 알았죠", "소리 지른 줄 알았죠?"),
        ("컷6 · 사실은", "사실은…"),
        ("컷7 · 회상", "처음엔 조용히 말했거든요"),
        ("컷8 · 착지", "그건 두 번째 말이었어요")]
COLS = 4


def draw_cap(img, text, size=62):
    """하단 19% 에 흰 형광펜 한 줄. 상자가 글자를 꼭 감싼다(box-decoration-break:clone)."""
    f = ImageFont.truetype(str(FONT), size)
    d = ImageDraw.Draw(img)
    b = f.getbbox(text)
    tw, th = b[2] - b[0], b[3] - b[1]
    padx, pady = int(W * 0.022), int(size * 0.30)
    bw, bh = tw + padx * 2, th + pady * 2
    x = (W - bw) // 2
    y = int(H * (1 - 0.19)) - bh          # bottom:19%
    r = int(W * 0.008)                    # border-radius 0.8cqw
    d.rounded_rectangle([x, y, x + bw, y + bh], radius=r, fill=(255, 255, 255, 235))
    d.text((x + padx - b[0], y + pady - b[1]), text, font=f, fill=(23, 19, 31, 255))


def main():
    band = Image.open(HERE / "band.png").convert("RGBA")
    rows = (len(CAPS) + COLS - 1) // COLS
    sheet = Image.new("RGB", (W // 3 * COLS, H // 3 * rows), "black")
    for i, (when, text) in enumerate(CAPS):
        f = Image.new("RGBA", (W, H), (176, 166, 152, 255))
        d = ImageDraw.Draw(f)
        d.rectangle([0, int(H * 0.28), W, H], fill=(150, 140, 126, 255))
        d.text((40, int(H * 0.30)), when, font=ImageFont.truetype(str(FONT), 40),
               fill=(255, 255, 255, 170))
        # 자막 금지 구역 표시 — 아래 26% 에는 인물이 오면 안 된다
        d.rectangle([0, int(H * 0.74), W, H], outline=(255, 120, 120, 200), width=4)
        f.alpha_composite(band)
        draw_cap(f, text)
        sheet.paste(f.convert("RGB").resize((W // 3, H // 3)),
                    ((i % COLS) * (W // 3), (i // COLS) * (H // 3)))
    out = pathlib.Path(sys.argv[1] if len(sys.argv) > 1
                       else os.environ.get("TMPDIR", "/tmp")) / "capmock.jpg"
    out.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(out, quality=92)
    print(f"✅ {out} — 자막 {len(CAPS)}줄 자리")


if __name__ == "__main__":
    main()
