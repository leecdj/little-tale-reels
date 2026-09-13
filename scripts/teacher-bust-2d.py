"""선생님 2D 흉상 3장 (다문·반쯤·활짝) — ADR-0064 §만드는 법 ③~⑦ 을 2D 에 적용한다 (PIL 만 쓴다 · 2026-09-13).

    /usr/bin/python3 scripts/teacher-bust-2d.py <작업 폴더> <출력 폴더>

작업 폴더에 ①원본 누끼 `teacher-bred2-cut-cut.png` ②변형본 `teacher-bred2-m1-cut.png`·`-m2-cut.png`
(gen-scene.sh 로 원본을 참조로 「CHANGE ONE THING ONLY — HER MOUTH」 2장)을 두고 돌린다.
생성본을 그대로 쓰지 않는다: 변형본은 입만 떼어 원본 위에 깃털 블렌딩 → 입 밖은 원본과 픽셀이 같다.
🔴 배운 것(같은 날 네 번 틀렸다): 정렬은 안경으로 잡되 «빨간 픽셀의 bbox» 가 아니라 «촘촘한 행»으로 잡는다
(외곽선·입술·소매도 빨갛다) · 세로 배율은 안경이 얇아 잡음이라 균일 배율 + 탐색 · 입 창은 턱·옷깃을 뺀다
(변형본은 거기도 조금 다르게 그린다 — 창이 넓으면 타원이 턱까지 자라고 톤 보정이 옷 색을 얼굴에 바른다).
출력: teacher-cut/frame/bust/-m1/-m2 + `_inset.json`(CSS `.frame.rc.mouthonly .tchr` 의 clip-path 값)."""
import sys, pathlib, json
from PIL import Image, ImageChops, ImageFilter, ImageDraw, ImageStat
T = pathlib.Path(sys.argv[1]); OUT = pathlib.Path(sys.argv[2]); OUT.mkdir(parents=True, exist_ok=True)
base = Image.open(T / "teacher-bred2-cut-cut.png").convert("RGBA"); W, H = base.size
def glasses_bbox(im):
    """안경 = 얼굴 창 안에서 빨간 픽셀이 «촘촘히 많은»(행당 ≥ 12% W) 행들의 상자. 선(적갈색 외곽선)은 성기고 입술·소매는 좁다."""
    r, g, b, a = im.split()
    m = ImageChops.multiply(ImageChops.multiply(r.point(lambda v: 255 if v > 100 else 0), g.point(lambda v: 255 if v < 80 else 0)),
                            ImageChops.multiply(b.point(lambda v: 255 if v < 95 else 0), ImageChops.subtract(r, g).point(lambda v: 255 if v > 45 else 0)))
    m = ImageChops.multiply(m, a.point(lambda v: 255 if v > 200 else 0))
    W_, H_ = im.size
    rows = []
    for y in range(int(H_ * 0.2), int(H_ * 0.55)):
        row = m.crop((int(W_ * 0.25), y, int(W_ * 0.8), y + 1))
        cnt = sum(1 for v in row.getdata() if v)
        bb = row.getbbox()
        if bb and cnt >= 0.12 * W_:
            rows.append((y, bb[0] + int(W_ * 0.25), bb[2] + int(W_ * 0.25)))
    if not rows: sys.exit("안경을 못 찾았다")
    return (min(x0 for _, x0, _ in rows), rows[0][0], max(x1 for _, _, x1 in rows), rows[-1][0])
gb = glasses_bbox(base); print("base glasses", gb)
def _place(var, sc, dx, dy):
    v2 = var.resize((max(1, round(var.width * sc)), max(1, round(var.height * sc))), Image.BILINEAR)
    canvas = Image.new("RGBA", (W, H), (0, 0, 0, 0)); canvas.alpha_composite(v2, (round(dx), round(dy))); return canvas
def _score(al, box):
    d = ImageChops.difference(base.convert("RGB").crop(box), al.convert("RGB").crop(box)).convert("L")
    return ImageStat.Stat(d, base.split()[3].crop(box)).mean[0]
def align(var):
    """안경·눈·코 창(입 위)에서 원본과 가장 닮게 배율·이동을 탐색한다 — 안경 폭이 첫 추정, 그 둘레를 거칠게→촘촘히."""
    vb = glasses_bbox(var)
    sc0 = (gb[2] - gb[0]) / (vb[2] - vb[0])
    cx_b, cy_b = (gb[0] + gb[2]) / 2, (gb[1] + gb[3]) / 2
    box = (gb[0] - 40, gb[1] - 60, gb[2] + 40, gb[1] + int(0.2 * (gb[2] - gb[0])))          # 안경 둘레(입 위)
    best = None
    for sc in [sc0 + k * 0.02 for k in range(-3, 4)]:
        dx0, dy0 = cx_b - (vb[0] + vb[2]) / 2 * sc, cy_b - (vb[1] + vb[3]) / 2 * sc
        for ddx in range(-36, 37, 6):
            for ddy in range(-36, 37, 6):
                v = _score(_place(var, sc, dx0 + ddx, dy0 + ddy), box)
                if best is None or v < best[0]: best = (v, sc, dx0 + ddx, dy0 + ddy)
    v0, sc, dx, dy = best
    for _ in range(2):
        for sc2 in [sc + k * 0.005 for k in range(-3, 4)]:
            for ddx in range(-4, 5, 2):
                for ddy in range(-4, 5, 2):
                    v = _score(_place(var, sc2, dx + ddx, dy + ddy), box)
                    if v < best[0]: best = (v, sc2, dx + ddx, dy + ddy)
        v0, sc, dx, dy = best
    print(f"  align scale {sc:.3f} shift ({dx:.0f},{dy:.0f}) 창 오차 {v0:.1f}")
    return _place(var, sc, dx, dy)
gw, gh = gb[2] - gb[0], gb[3] - gb[1]
face = (gb[0] + int(0.3 * gw), gb[1] + int(0.22 * gw), gb[2] - int(0.3 * gw), gb[1] + int(0.42 * gw))   # 입 창: 안경 위쪽 기준 폭의 0.22~0.42 아래 — 턱·터틀넥은 뺀다(변형본이 거기도 조금 다르게 그린다)
FEATHER = 12; MARGIN = 8; boxes = []
def shift(im, delta):
    bands = []
    for band, d in zip(im.split(), delta):
        c = Image.new("L", im.size, abs(int(round(d))))
        bands.append(ImageChops.add(band, c) if d >= 0 else ImageChops.subtract(band, c))
    return Image.merge("RGB", bands)
def blend(name):
    var = Image.open(T / f"teacher-bred2-{name}-cut.png").convert("RGBA"); al = align(var)
    al.save(OUT / f"_al-{name}.png")
    ImageChops.difference(base.convert('RGB'), al.convert('RGB')).convert('L').point(lambda v: min(255, v * 3)).save(OUT / f"_diff-{name}.png")
    d = ImageChops.difference(base.convert("RGB"), al.convert("RGB")).convert("L").point(lambda v: 255 if v > 45 else 0)
    box = Image.new("L", (W, H), 0); ImageDraw.Draw(box).rectangle(face, fill=255)
    d = ImageChops.multiply(d, box).filter(ImageFilter.MinFilter(5)).filter(ImageFilter.MaxFilter(5))
    bb = d.getbbox()
    if not bb: sys.exit(f"{name}: 입 차이를 못 찾았다")
    cx, cy = (bb[0] + bb[2]) / 2, (bb[1] + bb[3]) / 2; rx, ry = (bb[2] - bb[0]) / 2 + MARGIN, (bb[3] - bb[1]) / 2 + MARGIN
    mask = Image.new("L", (W, H), 0); ImageDraw.Draw(mask).ellipse((cx - rx, cy - ry, cx + rx, cy + ry), fill=255); mask = mask.filter(ImageFilter.GaussianBlur(FEATHER))
    ring = Image.new("L", (W, H), 0); dr = ImageDraw.Draw(ring)
    dr.ellipse((cx - rx - 30, cy - ry - 30, cx + rx + 30, cy + ry + 30), fill=255); dr.ellipse((cx - rx - 8, cy - ry - 8, cx + rx + 8, cy + ry + 8), fill=0)
    mb = ImageStat.Stat(base.convert("RGB"), ring).mean; mv = ImageStat.Stat(al.convert("RGB"), ring).mean
    delta = [b - v for b, v in zip(mb, mv)]
    v_rgb = shift(al.convert("RGB"), delta)
    out_rgb = Image.composite(v_rgb, base.convert("RGB"), mask)
    res = out_rgb.convert("RGBA"); res.putalpha(base.split()[3])
    fb = (int(cx - rx - FEATHER * 2), int(cy - ry - FEATHER * 2), int(cx + rx + FEATHER * 2), int(cy + ry + FEATHER * 2)); boxes.append(fb)
    print(f"  {name}: mouth c=({cx:.0f},{cy:.0f}) r=({rx:.0f},{ry:.0f}) diff bbox={bb} tone Δ={[round(x,1) for x in delta]} box={fb}")
    return res
m1 = blend("m1"); m2 = blend("m2")
bx = base.getbbox(); print("alpha bbox", bx)
cb, c1, c2 = base.crop(bx), m1.crop(bx), m2.crop(bx)
base.save(OUT / "teacher-cut.png"); cb.save(OUT / "teacher-frame.png"); cb.save(OUT / "teacher-bust.png"); c1.save(OUT / "teacher-bust-m1.png"); c2.save(OUT / "teacher-bust-m2.png")
ux0 = min(b[0] for b in boxes) - bx[0]; uy0 = min(b[1] for b in boxes) - bx[1]; ux1 = max(b[2] for b in boxes) - bx[0]; uy1 = max(b[3] for b in boxes) - bx[1]
cw, ch = cb.size
inset = (uy0 / ch * 100, (cw - ux1) / cw * 100, (ch - uy1) / ch * 100, ux0 / cw * 100)
print("bust size", cb.size, "inset(top right bottom left) = " + " ".join(f"{v:.1f}%" for v in inset))
for nm, im in (("m1", c1), ("m2", c2)):
    d = ImageChops.difference(cb.convert("RGB"), im.convert("RGB")).convert("L").point(lambda v: 255 if v > 8 else 0)
    print(f"  {nm} 입 밖 차이 bbox(>8):", d.getbbox())
json.dump({"inset": inset, "bust": cb.size}, open(OUT / "_inset.json", "w"))
W2 = 560; tile = Image.new("RGBA", (W2 * 3 + 40, W2 + 20), (255, 255, 255, 255))
for k, im in enumerate((cb, c1, c2)):
    im2 = im.copy(); im2.thumbnail((W2, W2)); tile.alpha_composite(im2, (10 + k * (W2 + 10), 10))
tile.convert("RGB").save(OUT / "_bust-3up.png"); print("tile ok")
