#!/usr/bin/env python3
"""편 폴더의 그림을 «캐릭터 시트와 나란히» 붙여 한 장으로 낸다 — 사람이 보라고.

🔴 2026-09-21 사장님이 3화 1·2장을 보고 잡으셨다: 「이미지가 우리 밀리랑 우리 엄마
   쓰지 않는데」. 시트는 멀쩡했고 프롬프트에도 참조로 걸려 있었다. 문제는 **결과가
   시트를 안 따랐는데 아무도 나란히 놓고 보지 않은 것**이었다.
   실제로 어긋난 자리는 «색»이 아니라 «세부»였다 —
     · 밀리: 레인코트의 흰 단추 3개가 사라지고, 밑단 물방울이 옷 전체로 번지고,
             맨다리여야 할 자리에 반바지·레깅스가 생기고, 곱슬이 어깨 아래로 길어졌다
     · 엄마: 어깨까지 오는 웨이브가 짧은 볼륨 단발이 됐다
   프롬프트의 COSTUME LOCK 이 «노란 레인코트·빨간 장화» 처럼 **색만** 잠갔기 때문이다.

이 스크립트는 판정하지 않는다. 판정은 눈이 한다 —
기계가 하는 일은 «나란히 놓는 자리»를 만드는 것뿐이다.

사용법:
  python3 check-cast.py ep3              # ep3/img/*.png 전부
  python3 check-cast.py ep3 cover desk   # 그 그림만
  → <편>/_cast-check.png
"""
import pathlib, sys
from PIL import Image, ImageDraw

BASE = pathlib.Path(__file__).parent
SHEET = BASE.parents[1] / "brand" / "assets" / "character"
# 시트에서 인물만 잘라내는 자리 (마젠타 여백 제외 · 2026-09-21 실측)
SHEETS = [("SHEET Milli", "milli-cut.png", (170, 150, 600, 1110)),
          ("SHEET Mom",   "mom-cut.png",   (195, 240, 580, 1150))]
H, PAD, LBL = 620, 12, 28


def tile(path, box=None):
    im = Image.open(path).convert("RGB")
    if box:
        im = im.crop(box)
    return im.resize((int(im.width * H / im.height), H), Image.LANCZOS)


def main() -> None:
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    ep = BASE / sys.argv[1]
    img = ep / "img"
    if not img.is_dir():
        sys.exit(f"🔴 {img} 가 없습니다")

    want = sys.argv[2:]
    shots = sorted(p for p in img.glob("*.png")
                   if not want or p.stem in want)
    if not shots:
        sys.exit(f"🔴 {img} 에 맞는 그림이 없습니다")

    tiles = []
    for name, f, box in SHEETS:
        p = SHEET / f
        if not p.exists():
            sys.exit(f"🔴 캐릭터 시트가 없습니다: {p}")
        tiles.append((name, tile(p, box)))
    tiles += [(p.stem, tile(p)) for p in shots]

    cw = max(t[1].width for t in tiles) + PAD * 2
    ch = H + LBL + PAD * 2
    sheet = Image.new("RGB", (cw * len(tiles), ch), "white")
    d = ImageDraw.Draw(sheet)
    for i, (name, im) in enumerate(tiles):
        x = i * cw
        sheet.paste(im, (x + PAD + (cw - PAD * 2 - im.width) // 2, PAD + LBL))
        d.text((x + PAD + 4, PAD + 8), name, fill="black")
        d.rectangle([x + 2, 2, x + cw - 4, ch - 4], outline=(190, 190, 190))

    out = ep / "_cast-check.png"
    sheet.save(out)
    print(f"{out} · 시트 2 + 그림 {len(shots)}장")
    print("👀 눈으로 잰다 — 밀리: 곱슬이 어깨 위인가 · 앞 단추 3개인가 · 물방울이 "
          "«소매와 밑단에만» 있는가 · 다리가 맨다리인가 · 빨간 장화인가")
    print("   엄마: 웨이브가 «어깨까지»인가 · 노란 카디건 + 민트 무릎길이 원피스인가")


if __name__ == "__main__":
    main()
