#!/usr/bin/env python3
"""클립의 «얼굴이 멈춘 구간»에 살아 있는 프레임의 얼굴을 얹는다 — 재굽기 0원.

🔴 왜 있나 (2026-08-27 · 사용자 「그냥 입만 움직이는 모션을 넣으면안되나」).
   Kling 은 5초 안에 움직임을 자기 마음대로 배치해서 클립마다 «입이 멈추는» 구간이 생긴다.
   실측(v-2 스프레이 · 얼굴칸 프레임 간 차이):

       0.0~1.0초  2~15   말한다
       1.1~2.7초  0.19~0.74   ← **입이 멈춘다 (1.6초)**
       2.8~4.3초  3~19   다시 말한다

   컷 자리가 3.07초인데 살아 있는 창이 1.5초뿐이라 **잘라 쓰기로는 못 채운다.**
   남은 선택은 재굽기(7.5크레딧)였는데, 사용자가 셋째 길을 짚었다.

🔴 왜 되나 — **몸이 안 움직인다.** 클립 프롬프트의 POSE LOCK 이 「첫 프레임의 자세를
   5초 동안 유지」를 강제하므로 물건은 제자리에 있다. 그래서 «얼굴칸»만 다른 시각에서
   떠다 얹으면 나머지는 그대로 이어진다. 실측: 얼굴칸 테두리에 **더해진 단차 +0.00**
   (깃털 26px). 원본 화소로 확대해도 이음선이 안 보인다.

   ⚠️ 이 전제가 깨지면(카메라가 움직이거나 물건이 이동하면) 쓰면 안 된다 —
   그래서 아래 `--check` 가 테두리 단차를 재고, 문턱을 넘으면 **거절한다.**

사용법:
    python3 scripts/fill-dead-motion.py output/drafts/{슬러그}            # 전 컷
    python3 scripts/fill-dead-motion.py output/drafts/{슬러그} --cut 2    # 한 컷
    python3 scripts/fill-dead-motion.py output/drafts/{슬러그} --dry      # 재기만
"""
import argparse
import glob
import json
import os
import shutil
import subprocess
import sys
import tempfile

FPS = 24            # 얹을 때 쓰는 프레임률 (클립 원본과 같게 두면 재인코딩 손실만 남는다)
MFPS = 10           # 잴 때 쓰는 눈금
DEAD = 1.2          # 얼굴칸 움직임이 이 아래면 «멈춤» (실측: 멈춘 구간 0.19~0.74 · 말할 때 3~19)
MIN_RUN = 0.35      # 이만큼 이어져야 손을 댄다
FEATHER = 26        # 가장자리 녹임 폭 (px · 실측으로 단차 +0.00)
SEAM_MAX = 0.8      # 테두리에 «더해진» 단차 상한 — 넘으면 거절한다
FACE_W = 0.42       # 얼굴칸 가로 = 화면 가운데 이 비율 (손은 바깥에 있다)


def _reexec():
    try:
        import numpy  # noqa: F401
        from PIL import Image  # noqa: F401
        return
    except ImportError:
        pass
    if os.environ.get("_LT_REEXEC") == "1":
        sys.exit("❌ numpy/PIL 을 가진 파이썬을 못 찾았습니다")
    for py in [q for pat in ("~/*conda*/bin/python3", "~/opt/*conda*/bin/python3",
                             "/opt/*conda*/bin/python3")
               for q in sorted(glob.glob(os.path.expanduser(pat)))] + \
              ["/opt/homebrew/bin/python3", "/usr/local/bin/python3"]:
        if not os.path.exists(py) or os.path.realpath(py) == os.path.realpath(sys.executable):
            continue
        if subprocess.run([py, "-c", "import numpy, PIL"], capture_output=True).returncode:
            continue
        sys.exit(subprocess.run([py] + sys.argv,
                                env=dict(os.environ, _LT_REEXEC="1")).returncode)
    sys.exit("❌ numpy/PIL 을 가진 파이썬을 못 찾았습니다")


_reexec()
import numpy as np                                  # noqa: E402
from PIL import Image                               # noqa: E402


def frames(clip, fps, scale=None):
    t = tempfile.mkdtemp(prefix="lt-fdm-")
    vf = f"fps={fps}" + (f",scale={scale}:-1" if scale else "")
    subprocess.run(["ffmpeg", "-v", "error", "-i", clip, "-vf", vf,
                    os.path.join(t, "%04d.png")], check=True, capture_output=True)
    return t, sorted(glob.glob(os.path.join(t, "*.png")))


def face_box(clip):
    """얼굴칸을 **클립에서 파생**한다 — 손은 가장자리에 있으므로 가운데 띠만 본다."""
    t, fs = frames(clip, MFPS)
    try:
        a = [np.asarray(Image.open(f).convert("L")).astype(float) for f in fs]
        H, W = a[0].shape
        heat = np.zeros((H, W))
        for i in range(len(a) - 1):
            heat += np.abs(a[i + 1] - a[i])
        heat /= max(1, len(a) - 1)
        cx0 = int(W * (0.5 - FACE_W / 2))
        cx1 = int(W * (0.5 + FACE_W / 2))
        band = heat[:, cx0:cx1]
        rows = band.mean(axis=1)
        th = rows.max() * 0.30
        ys = np.where(rows >= th)[0]
        if not len(ys):
            return None
        # 가장 뜨거운 행을 중심으로 이어진 구간만
        c = int(np.argmax(rows))
        y0 = c
        while y0 > 0 and rows[y0 - 1] >= th:
            y0 -= 1
        y1 = c
        while y1 < H - 1 and rows[y1 + 1] >= th:
            y1 += 1
        pad = int((y1 - y0) * 0.25)
        return (max(0, y0 - pad), min(H, y1 + pad + 1), cx0, cx1)
    finally:
        shutil.rmtree(t, ignore_errors=True)


def face_curve(clip, box):
    t, fs = frames(clip, MFPS)
    try:
        y0, y1, x0, x1 = box
        a = [np.asarray(Image.open(f).convert("L")).astype(float)[y0:y1, x0:x1] for f in fs]
        return [(i / MFPS, float(np.abs(a[i + 1] - a[i]).mean())) for i in range(len(a) - 1)]
    finally:
        shutil.rmtree(t, ignore_errors=True)


def runs(curve, alive):
    """이어진 구간 목록. 🔴 끝 감시값을 클립 길이로 둔다 — 1e9 를 쓰면 «4.5~1000000000.0»
    처럼 새어 나가고, 그 값이 그대로 프레임 선택에 들어가면 마지막까지 전부 손을 댄다."""
    end = curve[-1][0] + 1 / MFPS if curve else 0.0
    out, cur = [], None
    for t, v in curve + [(end, -1 if alive else 1e9)]:
        ok = (v >= DEAD) if alive else (v < DEAD)
        if ok and cur is None:
            cur = t
        elif not ok and cur is not None:
            if t - cur >= MIN_RUN:
                out.append((cur, t))
            cur = None
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("folder")
    ap.add_argument("--cut", type=int)
    ap.add_argument("--dry", action="store_true")
    a = ap.parse_args()
    folder = a.folder.rstrip("/")
    d = json.load(open(os.path.join(folder, "storyboard.json"), encoding="utf-8"))
    cuts = [c for c in (d.get("cuts") or []) if c.get("kind") == "scene" and not c.get("rcard")]
    done = set()
    for c in cuts:
        n = c.get("n")
        if a.cut is not None and n != a.cut:
            continue
        clip = os.path.join(folder, "clips", f"v-{n}.mp4")
        if not os.path.exists(clip) or clip in done:
            continue
        done.add(clip)
        box = face_box(clip)
        if box is None:
            print(f"  🔺 컷{n}: 얼굴칸을 못 찾았습니다 — 건너뜁니다")
            continue
        curve = face_curve(clip, box)
        dead = runs(curve, alive=False)
        live = runs(curve, alive=True)
        y0, y1, x0, x1 = box
        print(f"  컷{n} 얼굴칸 y{y0}~{y1} x{x0}~{x1} · "
              f"멈춘 구간 {[f'{s:.1f}~{e:.1f}' for s, e in dead] or '없음'} · "
              f"살아 있는 구간 {[f'{s:.1f}~{e:.1f}' for s, e in live] or '없음'}")
        if not dead:
            continue
        if not live:
            print(f"     🔴 살아 있는 구간이 없습니다 — 얹을 원본이 없어 다시 굽는 수밖에 없습니다")
            continue
        if a.dry:
            continue
        raw = clip.replace(".mp4", ".raw.mp4")
        if not os.path.exists(raw):
            shutil.copy2(clip, raw)
        t, fs = frames(clip, FPS)
        try:
            h, w = y1 - y0, x1 - x0
            yy = np.minimum(np.arange(h), h - 1 - np.arange(h))[:, None]
            xx = np.minimum(np.arange(w), w - 1 - np.arange(w))[None, :]
            mask = np.clip(np.minimum(yy, xx) / FEATHER, 0, 1)[:, :, None]
            src_idx = [i for i in range(len(fs))
                       if any(s <= i / FPS < e for s, e in live)]
            out = tempfile.mkdtemp(prefix="lt-fdm-out-")
            k, seams = 0, []
            for i, f in enumerate(fs):
                im = np.asarray(Image.open(f).convert("RGB")).astype(float)
                tt = i / FPS
                if any(s <= tt < e for s, e in dead):
                    src = np.asarray(Image.open(fs[src_idx[k % len(src_idx)]])
                                     .convert("RGB")).astype(float)
                    k += 1
                    before = im.copy()
                    im[y0:y1, x0:x1] = im[y0:y1, x0:x1] * (1 - mask) + src[y0:y1, x0:x1] * mask
                    g, b = im.mean(axis=2), before.mean(axis=2)
                    seams.append(float(np.mean([
                        np.abs(g[y0] - g[y0 - 1])[x0:x1].mean() - np.abs(b[y0] - b[y0 - 1])[x0:x1].mean(),
                        np.abs(g[y1 - 1] - g[y1])[x0:x1].mean() - np.abs(b[y1 - 1] - b[y1])[x0:x1].mean(),
                    ])))
                Image.fromarray(im.astype(np.uint8)).save(os.path.join(out, f"{i + 1:04d}.png"))
            seam = max(seams) if seams else 0.0
            if seam > SEAM_MAX:
                shutil.rmtree(out, ignore_errors=True)
                print(f"     🔴 거절 — 테두리에 더해진 단차 {seam:.2f} > {SEAM_MAX} "
                      f"(물건이 움직이는 클립이라 얹으면 이음선이 보입니다). 다시 굽는 수밖에 없습니다")
                continue
            subprocess.run(["ffmpeg", "-y", "-v", "error", "-framerate", str(FPS),
                            "-i", os.path.join(out, "%04d.png"), "-c:v", "libx264",
                            "-crf", "17", "-preset", "medium", "-pix_fmt", "yuv420p",
                            "-an", "-movflags", "+faststart", clip], check=True)
            shutil.rmtree(out, ignore_errors=True)
            print(f"     ✅ {k}프레임에 얼굴을 얹었습니다 · 테두리 더해진 단차 {seam:+.2f} "
                  f"(원본은 {os.path.basename(raw)})")
        finally:
            shutil.rmtree(t, ignore_errors=True)


if __name__ == "__main__":
    main()
