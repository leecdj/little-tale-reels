#!/usr/bin/env python3
"""제목 띠를 굽는다 — 벤치마크 RefPost0013 의 «픽셀로 잰» 자리 그대로.

왜 스크립트인가: 자리를 눈으로 찍으면 대본을 갈아엎게 된다(make-reel 규칙 ⑥).
아래 네 숫자는 원본 프레임 전수 교집합에서 뽑은 것이고 손으로 고치지 않는다.
  가로 14.7% ~ 84.7% (폭 70% · 가운데)   세로 14.5% ~ 24.0% (높이 9.5%)

🔴 이 띠는 0.0초부터 끝까지 한 글자도 안 바뀐다. 이 편에 대사 자막은 0줄이다.

    python3 make-band.py            # band.png (투명 · 1080x1920)
    python3 make-band.py --preview  # preview.jpg 도 같이 (장면 없이 자리만 보는 용도)
"""
import os, sys, pathlib
from PIL import Image, ImageDraw, ImageFont

W, H = 1080, 1920
HERE = pathlib.Path(__file__).resolve().parent
FONT = HERE.parents[3] / "brand" / "fonts" / "Jua-Regular.ttf"
L1 = '"그만해" 했는데 안 멈출 때'
L2 = '아이가 꺼낸 두 번째 말'
X0, X1 = int(W * 0.147), int(W * 0.847)
Y0, Y1 = int(H * 0.145), int(H * 0.240)


def fit(text, target):
    """긴 줄이 목표 폭을 넘기 직전 크기를 고른다 — «적당히»를 안 쓴다."""
    size = 10
    for s in range(10, 200):
        f = ImageFont.truetype(str(FONT), s)
        b = f.getbbox(text)
        if b[2] - b[0] > target:
            size = s - 1
            break
    return size


def main():
    size = fit(L1, X1 - X0)
    f = ImageFont.truetype(str(FONT), size)
    band = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(band)
    lh = (Y1 - Y0) // 2
    for i, line in enumerate((L1, L2)):
        b = f.getbbox(line)
        x = (X0 + X1) // 2 - (b[2] - b[0]) // 2 - b[0]
        d.text((x, Y0 + i * lh), line, font=f, fill=(255, 255, 255, 255),
               stroke_width=max(3, size // 14), stroke_fill=(40, 34, 30, 235))
    band.save(HERE / "band.png")
    print(f"✅ band.png · 폰트 {size}px · 자리 x{X0}~{X1} y{Y0}~{Y1}")

    if "--preview" in sys.argv:
        # 🔴 장면이 아직 없을 때 «자리»만 보는 용도다. 산출물이 아니다.
        p = Image.new("RGBA", (W, H), (176, 166, 152, 255))
        dp = ImageDraw.Draw(p)
        dp.rectangle([0, int(H * 0.28), W, H], fill=(150, 140, 126, 255))
        dp.text((W // 2 - 260, int(H * 0.55)), "(장면은 아직 안 구웠어요)",
                font=ImageFont.truetype(str(FONT), 44), fill=(255, 255, 255, 190))
        p.alpha_composite(band)
        # 🔴 목업은 레포 밖에 쓴다 (make-capmock.py 와 같은 이유)
        out = pathlib.Path(os.environ.get("TMPDIR", "/tmp")) / "band-preview.jpg"
        p.convert("RGB").save(out, quality=92)
        print(f"✅ {out}")


if __name__ == "__main__":
    main()
