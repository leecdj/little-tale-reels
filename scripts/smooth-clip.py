#!/usr/bin/env python3
"""컷이 쓰는 구간을 «움직이는 프레임»만으로 채운다 — 칸을 오려 붙이지 않는다.

🔴 왜 이 방식인가 (2026-08-27 · 사용자 두 번의 지적으로 고쳐진 것).
   ① 「그냥 입만 움직이는 모션을 넣으면안되나」 → 얼굴칸을 오려 얹었다. 이음선은 0.00
      이었지만 ② 「스프레이랑 접착제 팔들이 이상하게 움직이잖아」 로 반려됐다.
      원인: 파생한 얼굴칸(화면 가운데 42%)이 **손을 물었다.** 손이 칸 안에 들어오면
      손만 다른 시각으로 튀고, 몸은 원래 시각이라 **관절이 어긋난다.**
      테두리 단차 검사는 이걸 못 잡는다 — 튀는 것이 칸 «안»이라서다.
   ③ 그리고 손대지 않아도 되는 클립까지 손댔다. 사용자: 「원래 접착제는 완성본이엿는데」.

👉 그래서 **칸을 쓰지 않는다.** 멈춘 구간을 «부분 교체»하는 대신, 컷이 쓰는 창을
   **살아 있는 구간의 왕복(ping-pong)**으로 통째로 채운다:
     · 칸이 없으니 손·몸·배경이 **한 시각에서 같이** 온다 — 어긋날 자리가 구조적으로 없다
     · 왕복이라 이어붙인 자리에 **불연속이 없다**(끝 프레임에서 방향만 바뀐다)
     · 물건은 제자리에 있고(POSE LOCK) 말하는 동작은 대칭이라 되감아도 «말하는» 것으로 보인다

사용법:
    python3 scripts/smooth-clip.py output/drafts/{슬러그} --dry        # 재기만
    python3 scripts/smooth-clip.py output/drafts/{슬러그} --cut 2      # 한 컷
    python3 scripts/smooth-clip.py output/drafts/{슬러그}              # 필요한 컷만

🔴 «필요한 컷»은 `check-clip-motion.py` 와 같은 문턱으로 고른다 — 통과하는 컷은
   손대지 않는다. 원본은 `v-N.raw.mp4` 로 남고 되돌리는 건 0원이다.
"""
import argparse
import glob
import json
import os
import shutil
import subprocess
import sys
import tempfile

MFPS = 10
FPS = 24
DEAD = 1.2        # 얼굴칸 움직임이 이 아래면 «멈춤»
MIN_RUN = 0.30
FACE_W = 0.42     # 얼굴칸 «찾기»용 — 여기서는 오려내지 않고 창을 고르는 데만 쓴다
MAX_RUN_OK = 0.40 # 이보다 짧은 정지만 남으면 손대지 않는다
HEAD_OK = 0.20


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
import numpy as np                              # noqa: E402
from PIL import Image                           # noqa: E402


def dump(clip, fps, scale=None):
    t = tempfile.mkdtemp(prefix="lt-sc-")
    vf = f"fps={fps}" + (f",scale={scale}:-1" if scale else "")
    subprocess.run(["ffmpeg", "-v", "error", "-i", clip, "-vf", vf,
                    os.path.join(t, "%04d.png")], check=True, capture_output=True)
    return t, sorted(glob.glob(os.path.join(t, "*.png")))


def face_curve(clip):
    """얼굴칸 안의 프레임 간 차이 — «입이 움직이나»를 본다(화면 전체는 배경에 희석된다)."""
    t, fs = dump(clip, MFPS)
    try:
        a = [np.asarray(Image.open(f).convert("L")).astype(float) for f in fs]
        H, W = a[0].shape
        heat = sum(np.abs(a[i + 1] - a[i]) for i in range(len(a) - 1)) / max(1, len(a) - 1)
        cx0, cx1 = int(W * (0.5 - FACE_W / 2)), int(W * (0.5 + FACE_W / 2))
        rows = heat[:, cx0:cx1].mean(axis=1)
        th = rows.max() * 0.30
        c = int(np.argmax(rows))
        y0 = c
        while y0 > 0 and rows[y0 - 1] >= th:
            y0 -= 1
        y1 = c
        while y1 < H - 1 and rows[y1 + 1] >= th:
            y1 += 1
        pad = int((y1 - y0) * 0.25)
        y0, y1 = max(0, y0 - pad), min(H, y1 + pad + 1)
        return [(i / MFPS, float(np.abs(a[i + 1][y0:y1, cx0:cx1] -
                                       a[i][y0:y1, cx0:cx1]).mean()))
                for i in range(len(a) - 1)], (y0, y1, cx0, cx1)
    finally:
        shutil.rmtree(t, ignore_errors=True)


def alive_runs(curve):
    end = curve[-1][0] + 1 / MFPS if curve else 0.0
    out, cur = [], None
    for t, v in curve + [(end, -1.0)]:
        if v >= DEAD and cur is None:
            cur = t
        elif v < DEAD and cur is not None:
            if t - cur >= MIN_RUN:
                out.append((cur, t))
            cur = None
    return out


def worst_stop(curve, start, length):
    pts = [(t, v) for t, v in curve if start - 1e-6 <= t < start + length]
    run = best = 0
    for _, v in pts:
        run = run + 1 if v < DEAD else 0
        best = max(best, run)
    return best / MFPS


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("folder")
    ap.add_argument("--cut", type=int)
    ap.add_argument("--dry", action="store_true")
    a = ap.parse_args()
    folder = a.folder.rstrip("/")
    d = json.load(open(os.path.join(folder, "storyboard.json"), encoding="utf-8"))
    cuts = [c for c in (d.get("cuts") or [])
            if c.get("kind") == "scene" and not c.get("rcard") and not c.get("excise")]
    # 🔴 **한 클립을 두 컷이 나눠 쓴다** (F3 항목 = [호명]+[해석] 이 같은 그림 · 2026-08-27).
    #    v-2 는 컷2·3 이, v-4 는 컷4·5 가 같이 쓴다. 클립을 다시 만들면 다른 컷의
    #    `clipFrom` 창이 **없던 내용을 가리킨다** — 첫 판이 그랬다.
    #    👉 클립 단위로 묶어서, 그 클립을 쓰는 **모든 컷의 자리를 합한 길이**로 만들고
    #       컷마다 이어지는 창을 준다(앞 컷 0 → 뒷 컷 앞 컷 길이). 그러면 두 컷이
    #       왕복의 서로 다른 구간을 써서 «같은 동작 두 번»으로도 안 보인다.
    groups = {}
    for c in cuts:
        groups.setdefault(c.get("clipN") or c.get("n"), []).append(c)
    # clipN 이 없는 재고는 컷 번호 = 클립 번호다. 실재하는 파일로 다시 묶는다
    by_clip = {}
    for c in cuts:
        n = c.get("n")
        # 🔴 클립 이름이 **두 가지**다 — `v-{n}.mp4`(정본 파이프라인)와 `cut{n}.mp4`
        #    (`compose-reel-v2.sh`·`stills-to-clips.sh` 계열). 한 쪽만 찾으면 다른 편에서
        #    **조용히 0건**으로 끝난다(2026-08-27 실측: 아직글을못읽어요 에 `--dry` 를
        #    돌렸더니 아무 말 없이 exit 0 이었다). 같은 병을 이 레포가 이미 한 번 겪었다 —
        #    합성기가 클립을 못 찾고 «검은 화면»을 냈던 그 자리다(LESSONS).
        #    👉 둘 다 본다. 이름이 갈린 것을 고치는 건 별건이고, 그때까지 도구가 죽지 않는다.
        def _clip(i):
            for pat in (f"v-{i}.mp4", f"cut{i}.mp4"):
                q = os.path.join(folder, "clips", pat)
                if os.path.exists(q):
                    return q
            return None
        cand = _clip(n)
        if cand:
            by_clip.setdefault(cand, []).append(c)
        else:
            # 앞선 컷의 클립을 물려 쓰는 경우 — 가장 가까운 앞 번호를 찾는다
            for m in range(n - 1, -1, -1):
                pv = _clip(m)
                if pv:
                    by_clip.setdefault(pv, []).append(c)
                    break

    changed = {}
    for clip, members in sorted(by_clip.items()):
        members = sorted(members, key=lambda x: x.get("n"))
        if a.cut is not None and all(m.get("n") != a.cut for m in members):
            continue
        c = members[0]
        n, sec = c.get("n"), float(c.get("sec") or 0)
        share = len(members) > 1
        need_total = sum(float(m.get("sec") or 0) for m in members)
        raw = clip.replace(".mp4", ".raw.mp4")
        src = raw if os.path.exists(raw) else clip
        curve, box = face_curve(src)
        runs = alive_runs(curve)
        best = max(runs, key=lambda r: r[1] - r[0]) if runs else None
        bad = False
        for m in members:
            mn, ms = m.get("n"), float(m.get("sec") or 0)
            mcf = float(m.get("clipFrom") or 0)
            st = worst_stop(curve, mcf, ms)
            hd = worst_stop(curve, mcf, min(HEAD_OK * 3, ms))
            t2 = "✅" if (st < MAX_RUN_OK and hd < HEAD_OK) else "🔴"
            if t2 == "🔴":
                bad = True
            print(f"  {t2} 컷{mn:<2} 자리 {ms:.2f}초 · 지금 창 {mcf:.2f} → 정지 {st:.1f}초"
                  f"{f' (머리 {hd:.1f})' if hd >= HEAD_OK else ''}"
                  f"{f' · {os.path.basename(clip)} 공유' if share else ''}")
        if not bad:
            print(f"      · {os.path.basename(clip)} — 손대지 않습니다")
            continue
        print(f"      살아 있는 최장 창 "
              f"{f'{best[0]:.1f}~{best[1]:.1f} = {best[1]-best[0]:.1f}초' if best else '없음'}"
              f" · 채울 길이 {need_total:.2f}초 ({len(members)}컷)")
        if best is None:
            print("      🔴 살아 있는 구간이 없습니다 — 다시 굽는 수밖에 없습니다")
            continue
        if a.dry:
            continue
        if not os.path.exists(raw):
            shutil.copy2(clip, raw)
        t, fs = dump(src, FPS)
        try:
            i0, i1 = int(best[0] * FPS), min(len(fs), int(best[1] * FPS))
            win = fs[i0:i1]
            if len(win) < 4:
                print("      🔴 창이 너무 짧습니다"); continue
            # 왕복: A B C … C B A … — 끝에서 방향만 바뀌므로 불연속이 없다
            pp = win + win[-2:0:-1]
            need = int(round(need_total * FPS)) + 4
            seq = [pp[i % len(pp)] for i in range(need)]
            out = tempfile.mkdtemp(prefix="lt-sc-out-")
            for k, f in enumerate(seq):
                os.link(f, os.path.join(out, f"{k + 1:04d}.png"))
            subprocess.run(["ffmpeg", "-y", "-v", "error", "-framerate", str(FPS),
                            "-i", os.path.join(out, "%04d.png"), "-c:v", "libx264",
                            "-crf", "17", "-preset", "medium", "-pix_fmt", "yuv420p",
                            "-an", "-movflags", "+faststart", clip], check=True)
            shutil.rmtree(out, ignore_errors=True)
            off = 0.0
            for m in members:
                changed[m.get("n")] = round(off, 2)
                off += float(m.get("sec") or 0)
            print(f"      ✅ 살아 있는 {len(win)}프레임을 왕복시켜 {need/FPS:.2f}초를 채웠습니다 "
                  f"— 칸을 오려내지 않아 손·몸·배경이 한 시각에서 같이 옵니다 "
                  f"(원본 {os.path.basename(raw)})")
        finally:
            shutil.rmtree(t, ignore_errors=True)

    if changed and not a.dry:
        p = os.path.join(folder, "storyboard.json")
        dd = json.load(open(p, encoding="utf-8"))
        for cc in dd["cuts"]:
            if cc.get("n") in changed:
                cc["clipFrom"] = changed[cc["n"]]
                cc["clipFromNote"] = ("`smooth-clip.py` 가 클립을 «살아 있는 구간의 왕복»으로 "
                                      "다시 만들었으므로 처음부터 쓴다 (2026-08-27).")
        json.dump(dd, open(p, "w", encoding="utf-8"), ensure_ascii=False, indent=2)
        print(f"  · clipFrom 갱신: {changed} (클립이 통째로 새것이다)")


if __name__ == "__main__":
    main()
