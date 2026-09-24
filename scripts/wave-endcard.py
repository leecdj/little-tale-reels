#!/usr/bin/env python3
"""엔드카드의 밀리를 «정지 그림»에서 «손 흔드는 영상»으로 바꾼다 (2026-09-20 사장님 지시).

ADR-0442 D2 가 엔드카드 그림을 `brand/assets/character/milli-wave.png` 로 정했다.
사장님 지시: 「cta에서 밀리 사진이 정지된 게 아니라 영상으로 손 흔드는 걸 원하는 건데」.

🔴 **compose 의 «카드» 갈래를 새로 만들지 않는다.** 그 갈래는 이미 영상 배경을 받는다
   (`rows[].bg` 가 mp4 면 `-stream_loop`, ADR-0343 D5 의 흉상 갈래가 쓰는 길이다):

       [bg 영상 → 1080x1920 채움]  ←  [f-cta.png 를 알파로 얹음]

   그래서 할 일은 둘뿐이다:
     ① 손 흔드는 클립을 **그 판의 아트 박스 자리에 놓은** 1080x1920 영상으로 만든다
     ② `f-cta.png` 의 아트 박스 자리를 **둥근 모서리 그대로 투명하게 뚫는다**
   compose 는 `frames/_cta-wave-bg.mp4` 가 있으면 그것을 cta 줄의 `bg` 로 쓴다.
   파일이 없으면 **옛 동작 그대로**(정지 그림) — 재고 편은 한 프레임도 안 바뀐다.

🔴 **아트 박스는 매번 «잰다»** (make-reel 삽질방지 ⑥ 「규격은 재서 정한다」).
   `brand/reel-frame.css` 의 `.frame.c.series .art` 는 `width:100%`·`aspect-ratio:4/5`
   라 판 너비·여백이 바뀌면 자리가 같이 움직인다. 상수로 박으면 디자인이 바뀌는 날
   **조용히** 어긋난다 — 그래서 렌더된 프레임에서 경계를 찾고 비율(4:5)로 검산한다.

사용법:  python3 scripts/wave-endcard.py <편 폴더> [--raw <클립mp4>] [--ss 초] [--revert]
"""
import argparse, json, os, shutil, subprocess, sys
from pathlib import Path

# 🔴 **numpy/PIL 있는 파이썬으로 스스로 갈아탄다** (2026-09-23 실측). 맥 기본 python3 에는
#    PIL 이 없어서 `python3 scripts/wave-endcard.py` 가 ModuleNotFoundError 로 죽고,
#    짝 시험도 같은 이유로 빨갰다 — «안 터지고 기능만 죽는» 게 아니라 아예 못 부르는 자리다.
#    목록은 `compose-reel-v2.sh` 의 `MPY` 와 같다(둘이 갈리면 한쪽만 도는 날이 온다).
try:
    import numpy, PIL  # noqa: F401
except ModuleNotFoundError:
    if not os.environ.get("_LT_WAVE_REEXEC"):
        for _c in ("~/opt/anaconda3/bin/python3",
                   "/opt/homebrew/bin/python3", "python3"):
            _p = shutil.which(_c) or (_c if os.access(_c, os.X_OK) else None)
            if not _p or os.path.realpath(_p) == os.path.realpath(sys.executable):
                continue
            if subprocess.run([_p, "-c", "import numpy, PIL"],
                              capture_output=True).returncode == 0:
                os.execve(_p, [_p, os.path.abspath(__file__)] + sys.argv[1:],
                          dict(os.environ, _LT_WAVE_REEXEC="1"))
    sys.exit("❌ numpy · PIL 이 있는 python3 을 못 찾았다 — pip3 install pillow numpy")

import numpy as np
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
RAW_DEFAULT = ROOT / "brand/assets/character/milli-wave.raw.mp4"
RATIO_WANT = 0.8          # .frame.c.series .art — aspect-ratio 4/5
RATIO_TOL = 0.02
RADIUS_CQW = 4.2          # border-radius:4.2cqw · 컨테이너 = 프레임 너비


def art_box_marked(png: Path):
    """`?ctabox=1` 로 구운 자리표 장에서 아트 박스를 **읽는다** → (x, y, w, h) 또는 None.

    🔴 **찾는 게 아니라 읽는 것이다** (2026-09-22 · ADR-0496 D5). 아래 `art_box` 는
       명암 가장자리로 «찾고» 있었는데, CTA 규격이 `cta-full` 로 바뀌며 `.art` 비율이
       4/5 → 4/3 이 되자 그대로 죽었다 — 「아트 박스 가로를 못 찾았다 (168px)」.
       그런데 그 레이아웃은 **우리가 쓴 것**이다. 화면에서 되찾을 이유가 없다.
       템플릿이 아트 박스만 마젠타로 칠한 같은 장을 내고, 여기서는 그 색의 사각형을
       읽는다. 다음에 규격이 또 바뀌어도 이 길은 안 깨진다.
    """
    if not png.exists():
        return None
    a = np.array(Image.open(png).convert("RGB"))
    m = (a[:, :, 0] > 200) & (a[:, :, 1] < 60) & (a[:, :, 2] > 200)
    if m.sum() < 5000:                     # 자리표가 안 칠해졌다 — 옛 길로 간다
        return None
    ys, xs = np.where(m)
    x, y = int(xs.min()), int(ys.min())
    return x, y, int(xs.max()) - x + 1, int(ys.max()) - y + 1


def art_box(png: Path):
    """렌더된 CTA 프레임에서 아트 박스 사각형을 잰다 → (x, y, w, h).

    🔴 **옛 길이다** — 자리표 장(`f-ctabox.png`)이 없는 편(재고)에서만 쓴다.
    """
    im = np.array(Image.open(png).convert("RGB")).astype(float)
    H, W, _ = im.shape
    band = im[int(H * 0.15):int(H * 0.55)]
    gx = np.abs(np.diff(band.mean(2), axis=1)).mean(0)
    left = int(np.argmax(gx[: W // 2]))
    right = int(W // 2 + np.argmax(gx[W // 2:]))
    w = right - left
    if w < W * 0.5:
        sys.exit(f"❌ 아트 박스 가로를 못 찾았다 ({w}px) — {png}")
    col = im[:, left + 40: right - 40].mean(2)
    gy = np.abs(np.diff(col, axis=0)).mean(1)
    top = int(np.argmax(gy[int(H * 0.05): int(H * 0.30)]) + H * 0.05)
    # 아래 경계는 «비율로 예상한 자리 ±40px» 안에서 제일 센 기울기를 고른다.
    # 🔴 그냥 제일 센 곳을 고르면 **판 밑의 글자**를 잡는다(첫 시험에서 y=1477 을 잡았다).
    guess = top + int(round(w / RATIO_WANT))
    lo, hi = max(top + 10, guess - 40), min(H - 2, guess + 40)
    bot = int(np.argmax(gy[lo:hi]) + lo)
    h = bot - top
    r = w / h
    if abs(r - RATIO_WANT) > RATIO_TOL:
        sys.exit(f"❌ 잰 아트 박스 비율이 {r:.3f} 다 — {RATIO_WANT} 를 기대한다 "
                 f"(x {left}..{right} · y {top}..{bot}). 판 디자인이 바뀌었으면 "
                 f"RATIO_WANT 를 같이 고쳐라")
    return left, top, w, h


def content_band(raw: Path):
    """Veo 가 4:3 원본을 9:16 에 레터박스로 넣는다 — 내용 띠만 돌려준다."""
    # 🔴 **«n 번째 프레임»으로 고르지 않는다** (2026-09-20 · 짝 시험이 잡았다).
    #    첫 판은 `fps=1,select=eq(n,3)` 이었는데, 3초보다 짧은 클립에서는 고를 프레임이
    #    없어 **빈 출력**이 나오고 PIL 이 「cannot identify image file」로 죽었다.
    #    8초짜리 실물에서만 돌려 보고 넘어갔다면 안 보였을 자리다.
    #    👉 길이를 재서 **한가운데**를 뽑는다 — 어떤 길이에서도 한 장은 나온다.
    #    (`-ss` 를 입력 앞에 두지 않는다 — 키프레임으로 튄다 · CLAUDE.md 「폰에서 굽기」)
    import io
    dur = float(subprocess.run(
        ["ffprobe", "-v", "error", "-show_entries", "format=duration",
         "-of", "default=nw=1:nk=1", str(raw)],
        capture_output=True, text=True, check=True).stdout.strip() or 1.0)
    out = subprocess.run(
        ["ffmpeg", "-v", "error", "-i", str(raw),
         "-vf", f"select='gte(t,{dur / 2:.3f})'", "-fps_mode", "vfr",
         "-frames:v", "1", "-f", "image2pipe", "-vcodec", "png", "-"],
        capture_output=True, check=True).stdout
    if not out:      # 아주 짧은 클립 — 첫 장으로 간다
        out = subprocess.run(
            ["ffmpeg", "-v", "error", "-i", str(raw), "-frames:v", "1",
             "-f", "image2pipe", "-vcodec", "png", "-"],
            capture_output=True, check=True).stdout
    if not out:
        sys.exit(f"❌ 클립에서 프레임을 한 장도 못 뽑았다: {raw}")
    im = np.array(Image.open(io.BytesIO(out)).convert("L")).astype(float)
    rows = im.mean(1)
    lit = [i for i, v in enumerate(rows) if v > 40]
    if not lit:
        sys.exit("❌ 클립이 통째로 어둡다")
    y0, y1 = lit[0], lit[-1]
    return 0, y0, im.shape[1], y1 - y0 + 1


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("folder")
    ap.add_argument("--raw", default=str(RAW_DEFAULT))
    ap.add_argument("--ss", type=float, default=4.0, help="클립에서 쓸 구간 시작(초)")
    ap.add_argument("--revert", action="store_true", help="정지 그림으로 되돌린다")
    a = ap.parse_args()

    d = Path(a.folder)
    cta = d / "frames" / "f-cta.png"
    bg = d / "frames" / "_cta-wave-bg.mp4"
    # 🔴 `.cta-still.png` 이었다 — 그 이름은 `f-*.png` 라 **픽셀 게이트가 프레임으로 스캔**하고
    #    「자막 없음」(R11-2)으로 반려한다(2026-09-20 실측). 점 접두어로 내려 스캔에서 뺀다.
    keep = d / "frames" / ".cta-still.png"
    if not cta.exists():
        sys.exit(f"❌ {cta} 가 없다 — render-reel-frames.sh 를 먼저 돌려라")

    if a.revert:
        if keep.exists():
            keep.replace(cta)
        bg.unlink(missing_ok=True)
        print("↩︎ 엔드카드를 정지 그림으로 되돌렸다")
        return

    raw = Path(a.raw)
    if not raw.exists():
        sys.exit(
            f"❌ 손 흔드는 클립이 없다: {raw}\n"
            f"   🔴 **Kling 으로 굽는다** — Veo 는 2026-09-20 부터 안 쓴다(단가 6배 · docs/COST.md).\n"
            f"   higgsfield 로그인이 있어야 한다: HIGGSFIELD_CREDENTIALS_JSON (docs/USER-TASKS.md P3).\n"
            f"   클립이 없으면 이 스크립트를 안 부르면 된다 — 엔드카드는 정지 그림으로 나간다(옛 동작).")

    sec = float(json.loads((d / "storyboard.json").read_text(encoding="utf-8"))
                .get("cta", {}).get("sec", 2.5))   # 🔴 2.5초 (2026-09-24 사장님이 되돌림)

    # 🔴 «뚫기»는 원본이 아니라 사본에 한다 — 되돌릴 길을 남긴다(삽질방지 ④)
    if not keep.exists():
        keep.write_bytes(cta.read_bytes())
    src = Image.open(keep).convert("RGBA")
    W, H = src.size
    # 🔴 자리표 장이 있으면 **읽고**, 없으면(재고 편) 옛 길로 «찾는다».
    _mk = art_box_marked(cta.parent / "f-ctabox.png")
    if _mk:
        x, y, w, h = _mk
        print(f"   📐 아트 박스를 자리표에서 읽었다 — {w}x{h} @ {x},{y}")
    else:
        x, y, w, h = art_box(keep)
    rad = int(round(RADIUS_CQW / 100 * W))

    # ① 배경 영상 — 클립을 아트 박스 자리에 cover 로 앉힌 1080x1920
    # 🔴 **구멍보다 `BLEED` 만큼 크게 깐다** (2026-09-20 실측). 경계 픽셀을 «잰 자리»에
    #    딱 맞춰 깔면 구멍의 가장자리 한 줄이 영상 밖으로 나가고, 거기에 **판의 정지
    #    그림 한 줄**이 남는다 — 영상은 움직이는데 그 한 줄만 안 움직여서 세로 선으로
    #    보인다(첫 시험에서 오른쪽·아래 가장자리에 그대로 났다). 반대로 구멍을 키우면
    #    영상 밖 검정이 비친다. 그래서 «구멍은 잰 대로, 영상은 조금 크게»가 유일한 답이다.
    BLEED = 3
    bw, bh = w + 2 * BLEED, h + 2 * BLEED
    cx, cy, cw, ch = content_band(raw)
    scale = max(bw / cw, bh / ch)
    sw, sh = int(round(cw * scale)), int(round(ch * scale))
    ox, oy = (sw - bw) // 2, (sh - bh) // 2        # object-position: center
    vf = (f"crop={cw}:{ch}:{cx}:{cy},scale={sw}:{sh},crop={bw}:{bh}:{ox}:{oy},"
          f"pad={W}:{H}:{x - BLEED}:{y - BLEED}:color=black,format=yuv420p")
    # 🔴 임시 파일에 굽고 **제자리에 옮긴다** — ffmpeg 이 중간에 죽으면 반쯤 쓰인 mp4 가
    #    남는데, compose 는 «있으면 쓴다»라서 그걸 그대로 깔고 조용히 이상한 걸 낸다.
    tmp = bg.with_suffix(".part.mp4")
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-ss", str(a.ss), "-t", f"{sec:.3f}",
                    "-i", str(raw), "-vf", vf, "-an", "-c:v", "libx264",
                    "-preset", "veryfast", "-r", "30", str(tmp)], check=True)
    os.replace(tmp, bg)

    # ② 판에 둥근 구멍 — 그 자리만 알파 0
    mask = Image.new("L", (W, H), 255)
    ImageDraw.Draw(mask).rounded_rectangle([x, y, x + w, y + h], radius=rad, fill=0)
    _m = Image.fromarray(np.array(mask))
    def _punch(path):
        """그 장의 아트 박스를 같은 모양으로 뚫는다 — 안 뚫으면 그 장이 얹히는 동안
        **손 흔드는 영상이 가려져 화면이 멈춘다.**"""
        im = Image.open(path).convert("RGBA")
        im.putalpha(Image.fromarray(np.minimum(np.array(im.getchannel("A")), np.array(_m))))
        im.save(path)
    out = src.copy()
    out.putalpha(Image.fromarray(np.minimum(np.array(src.getchannel("A")), np.array(mask))))
    out.save(cta)
    # 🔴 **CTA 위에 겹치는 장들도 같이 뚫는다** (2026-09-22 사장님 「CTA 밀리 영상이
    #    끊긴다」). 탭 물결 6장(`f-ctatap-*.png`)은 `f-cta.png` 와 같은 자리에 얹히는데
    #    구멍이 없어서, 그 장이 떠 있는 0.27초 동안 밀리가 **정지 그림으로 덮였다.**
    #    실측(물줘 CTA 끝 2.5초): 변화량이 42.5 로 튀었다가 **0 이 여덟 프레임** 이어졌다 —
    #    덮이고 · 얼고 · 벗겨지는 그 꼴이 사장님이 보신 «끊김»이다.
    #    🔴 구멍은 «f-cta 하나»가 아니라 **그 자리에 얹히는 전부**의 문제다.
    _extra = sorted((d / "frames").glob("f-ctatap-*.png"))
    for _p in _extra:
        _punch(_p)
    if _extra:
        print(f"   🕳  같이 뚫음 {len(_extra)}장 — 탭 물결이 밀리를 안 가린다")

    print(f"✅ 엔드카드가 «손 흔드는 영상»이 된다")
    print(f"   아트 박스  x{x} y{y} {w}x{h} (비율 {w/h:.3f}) · 모서리 {rad}px")
    print(f"   배경 영상  {bg.relative_to(d)} · {sec:.2f}초 (클립 {a.ss:.1f}초부터)")
    print(f"   되돌리기   python3 scripts/wave-endcard.py {a.folder} --revert")


if __name__ == "__main__":
    main()
