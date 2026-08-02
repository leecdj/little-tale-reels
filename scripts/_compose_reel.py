#!/usr/bin/env python3
"""릴스(동화책 페이지 넘김) 합성용 ffmpeg 인자 생성.

형식 확정 2026-08-02:
  · 나레이션 없음 — 자막만. BGM은 인스타 앱에서 얹는다
  · 전환 = **페이지 넘김(slideleft)**. 페이드가 아니다 — "책을 넘기는" 감각이 핵심
  · 컷 길이 = **글자 수 기반 읽기 시간** (나레이션이 없으므로)

출력: ffmpeg 인자를 NUL 구분으로 stdout에 (끝에도 NUL — bash read -d '' 가 마지막을 버린다)
"""
import json, os, re, sys

DIR = sys.argv[1]
VDIR = os.path.join(DIR, "vertical")
WDIR = os.path.join(DIR, "veo")
OUT = os.path.join(DIR, "reel.mp4")

TURN = 0.45        # 페이지 넘김 시간
CPS = 4.2          # 초당 읽는 글자 수 (릴스는 여유 있게)
MIN_D, MAX_D = 2.2, 5.5
LEAD = 0.9         # 글자 인식까지 걸리는 최소 여유

raw = json.load(open(os.path.join(DIR, "reel.json"), encoding="utf-8"))
cuts = raw["cuts"] if isinstance(raw, dict) else raw


def read_time(c):
    """자막 글자 수로 노출 시간을 정한다 (나레이션이 없으므로)."""
    t = c.get("text", "") or ""
    for extra in ("promise",):
        if c.get(extra):
            t += " " + c[extra]
    t = re.sub(r"[=\[\]/*{}]", "", t)
    n = len(re.sub(r"\s", "", t))
    return round(min(max(n / CPS + LEAD, MIN_D), MAX_D), 2)


frames = []
for i, c in enumerate(cuts):
    phase = c.get("phase") or ("cover" if i == 0 else ("back" if i == len(cuts) - 1 else "page"))
    d = float(c.get("dur") or read_time(c))
    # 표지/뒷표지는 조금 더 머문다(훅을 읽을 시간 · CTA를 볼 시간)
    if phase == "cover":
        d = max(d, 3.0)
    if phase == "back":
        d = max(d, 4.5)
    png = os.path.join(VDIR, f"v-{i}-0.png")
    veo = os.path.join(WDIR, f"v-{i}.mp4")
    use_veo = bool((c.get("visual") or {}).get("veo")) and os.path.exists(veo)
    frames.append((("veo" if use_veo else "img"), (veo if use_veo else png), d, phase))

if not frames:
    sys.exit("프레임 없음")

args, filt = [], []
for n, (kind, src, d, phase) in enumerate(frames):
    if kind == "img":
        args += ["-loop", "1", "-framerate", "30", "-t", f"{d}", "-i", src]
        # 종이 위 삽화가 아주 천천히 확대 — 정지 화면이 죽어 보이지 않을 만큼만
        filt.append(f"[{n}:v]scale=1350:2400,zoompan=z='min(zoom+0.00035,1.06)':d=1:"
                    f"x='iw/2-(iw/zoom/2)':y='ih/2-(ih/zoom/2)':s=1080x1920:fps=30,"
                    f"format=yuv420p,setsar=1[v{n}]")
    else:
        args += ["-t", f"{d}", "-i", src]
        filt.append(f"[{n}:v]scale=1080:1920,fps=30,format=yuv420p,setsar=1[v{n}]")

prev, offset = "v0", 0.0
for j in range(1, len(frames)):
    offset = round(offset + frames[j - 1][2] - TURN, 3)
    # slideleft = 다음 페이지가 왼쪽으로 밀고 들어온다 → 책장 넘김
    filt.append(f"[{prev}][v{j}]xfade=transition=slideleft:duration={TURN}:offset={offset}[x{j}]")
    prev = f"x{j}"

args += ["-filter_complex", ";".join(filt), "-map", f"[{prev}]",
         "-c:v", "libx264", "-pix_fmt", "yuv420p", "-r", "30",
         "-preset", "medium", "-crf", "21",
         "-movflags", "+faststart", OUT]

# ⚠️ 끝에도 NUL — bash `read -r -d ''` 는 종결자 없는 마지막 필드를 버린다(실측 확인)
sys.stdout.write("\0".join(args) + "\0")
