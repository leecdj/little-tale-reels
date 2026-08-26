#!/usr/bin/env python3
"""카드뉴스에서 구운 릴스를 검사한다 — 첫 컷 그리드 안전대 + 진행 바 (2026-08-26 신설).

왜 있나 (실측 2026-08-26):
  Buffer 에 올린 4편 중 2편이 「첫 장면부터 후킹해 보이지 않는다」는 피드백을 받았다.
  까 보니 그 2편이 정확히 **그리드에서 잘리는 2편**이었다:

    · 「내일이면」  1장 `at: "t"`      → CSS `.at-t  { top: 108px }` → 1:1 크롭선(135) 위 → 첫 줄 반 잘림
    · 「내사람」    1장 `top: "56px"`  → 명시 오버라이드                → 첫 줄 통째로 소실

  두 편 다 **렌더는 성공**이었고 픽셀 게이트도 통과했다. CLAUDE.md §9 가 말하는
  «안 터지고 조용히 틀리는» 자리다 — 앱에서만, 그것도 타일에서만 틀린다.

무엇을 보나
  G1  1장 글자의 **세로**가 1:1 그리드 밴드 안인가   (돋보기 정사각 타일)
  G2  1장 글자의 **가로**가 3:4 그리드 밴드 안인가   (프로필 그리드 · PR #31 «가로도 본다»의 같은 계열)
  G3  `.reel-plan.json` 장 수 == `slides.json` 장 수
  G4  진행 바가 컷마다 (i+1)칸 점등인가 — **전수**. mp4 에서 실제 프레임을 뽑아 본다

🔴 G1·G2 는 픽셀이 아니라 **계약**으로 잰다. 그림에도 흰 점(별·반딧불)과 어두운 덩어리
   (머리카락·바지)가 있어 «밝은 픽셀 = 글자» 가 성립하지 않는다. 대신 자리 값을
   **CSS 원본에서 읽어** 계산한다 — 상수를 여기 베껴 적으면 CSS 가 바뀔 때 조용히 어긋난다.

쓰는 법:  python3 scripts/check-cardnews-reel.py output/approved/{슬러그}
"""
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TPL = os.path.join(ROOT, "brand", "templates", "cardnews.html")

CANVAS_W, CANVAS_H = 1080, 1350
# 4:5 원본을 정사각(돋보기 타일)으로 자르면 위아래 각 (1350-1080)/2 = 135 가 없어진다.
GRID_1x1 = (135, CANVAS_H - 135)          # y 135 ~ 1215
# 3:4 프로필 그리드: 1350×3/4 = 1012.5 → 좌우 각 (1080-1012.5)/2 ≈ 34 (tokens.css --safe-x)
GRID_3x4_X = (34, CANVAS_W - 34)          # x 34 ~ 1046


def css(pattern, default=None, cast=float):
    """CSS 원본에서 값을 읽는다 — 상수를 이 파일에 베끼지 않는다."""
    src = open(TPL, encoding="utf-8").read()
    m = re.search(pattern, src)
    if not m:
        return default
    return cast(m.group(1))


def at_offsets():
    """`.slide.scene .at-XX { top: Npx }` / `{ bottom: Npx }` 를 CSS 에서 긁는다."""
    src = open(TPL, encoding="utf-8").read()
    out = {}
    for m in re.finditer(r"\.slide\.scene \.at-(\w+)\s*\{([^}]*)\}", src):
        key, body = m.group(1), m.group(2)
        top = re.search(r"top:\s*([\d.]+)px", body)
        toppc = re.search(r"top:\s*([\d.]+)%", body)
        bot = re.search(r"bottom:\s*([\d.]+)px", body)
        left = re.search(r"left:\s*([\d.]+)px", body)
        right = re.search(r"right:\s*([\d.]+)px", body)
        mw = re.search(r"max-width:\s*([\d.]+)px", body)
        out[key] = {
            "top": float(top.group(1)) if top else
                   (float(toppc.group(1)) / 100 * CANVAS_H if toppc else None),
            "bottom": float(bot.group(1)) if bot else None,
            "left": float(left.group(1)) if left else None,
            "right": float(right.group(1)) if right else None,
            "maxWidth": float(mw.group(1)) if mw else None,
        }
    return out


def px(v, default=None):
    if v is None:
        return default
    m = re.match(r"\s*([\d.]+)\s*px\s*$", str(v))
    return float(m.group(1)) if m else default


def hook_text_box(slide):
    """1장 자막 덩어리의 (x0, y0, x1, y1) 을 CSS + slides.json 으로 계산한다."""
    ats = at_offsets()
    # 글자 크기·행간도 CSS 에서 읽는다
    fs_say = css(r"\.slide\.scene \.say \{[^}]*font-size:\s*([\d.]+)px", 47.0)
    lh_say = css(r"\.slide\.scene \.say \{[^}]*line-height:\s*([\d.]+)", 1.42)
    fs_lead = css(r"\.slide\.scene \.say\.lead \{[^}]*font-size:\s*([\d.]+)px", 74.0)
    lh_lead = css(r"\.slide\.scene \.say\.lead \{[^}]*line-height:\s*([\d.]+)", 1.34)
    fs_kid = css(r"\.slide\.scene \.say\.kid \{[^}]*font-size:\s*([\d.]+)px", 42.0)

    boxes = []
    for ln in slide.get("lines", []):
        at = ln.get("at") if re.match(r"^(t|tl|tr|ml|mr|bl|br|b)$", str(ln.get("at", ""))) else "b"
        base = ats.get(at, {})
        who = ln.get("who")
        fs = px(ln.get("fontSize"), fs_lead if who == "lead" else (fs_kid if who == "kid" else fs_say))
        lh = lh_lead if who == "lead" else lh_say
        n = len(str(ln.get("text", "")).split("\n"))
        h = n * fs * lh

        top = px(ln.get("top"), base.get("top"))
        bottom = px(ln.get("bottom"), base.get("bottom"))
        if top is not None:
            y0, y1 = top, top + h
        elif bottom is not None:
            y1, y0 = CANVAS_H - bottom, CANVAS_H - bottom - h
        else:
            continue

        mw = px(ln.get("maxWidth"), base.get("maxWidth")) or (CANVAS_W - 2 * (base.get("left") or 88))
        left = px(ln.get("left"), base.get("left"))
        right = px(ln.get("right"), base.get("right"))
        if left is not None:
            x0, x1 = left, left + mw
        elif right is not None:
            x1, x0 = CANVAS_W - right, CANVAS_W - right - mw
        else:
            x0, x1 = (CANVAS_W - mw) / 2, (CANVAS_W + mw) / 2
        boxes.append((x0, y0, x1, y1))
    return boxes


def bar_faults(folder, plan):
    """G4 — mp4 에서 컷마다 프레임을 뽑아 점등 칸 수를 센다 (전수)."""
    bar = plan.get("bar", {})
    if not bar.get("on"):
        return ["G4 진행 바가 꺼진 채 구워졌습니다 — `--no-bar` 없이 다시 구우세요"]
    video = os.path.join(folder, "reel.mp4")
    if not os.path.exists(video):
        return [f"G4 영상이 없습니다: {video}"]

    try:
        import numpy as np
        from PIL import Image
    except ImportError:
        return ["G4 numpy/Pillow 가 없는 파이썬입니다 — `. scripts/_resolve-py.sh` 로 부르세요"]

    n = bar["n"]
    seg = (CANVAS_W - 2 * bar["mx"] - bar["gap"] * (n - 1)) / n
    y = bar["y"] + bar["h"] // 2

    def rgb(s):
        v = int(str(s).replace("0x", ""), 16)
        return np.array([(v >> 16) & 255, (v >> 8) & 255, v & 255], dtype=float)

    # 🔴 «코랄에서 얼마나 가까운가»라는 절대 기준을 쓰지 않는다 — 반투명 트랙을 쓰던
    #    시절 「내일이면」의 노을 배경이 코랄과 거리 40 으로 섞여 **빈 칸이 꽉 찬 칸으로
    #    읽혔다**(2026-08-26 실측). 지금은 두 색 다 불투명이므로 **둘 중 어느 쪽에
    #    가까운가**로 가른다 — 임계값이 없어야 배경이 무엇이든 같은 답이 나온다.
    lit_c = rgb(bar["color"])
    trk_c = rgb(bar.get("track", "0x3B322B"))

    fails = []
    tmp = tempfile.mkdtemp(prefix="lt-barchk-")
    try:
        for i, r in enumerate(plan["rows"]):
            t = r["start"] + r["sec"] / 2          # 컷 한가운데 — 경계 프레임을 피한다
            f = os.path.join(tmp, f"{i:02d}.png")
            subprocess.run(["ffmpeg", "-y", "-v", "error", "-ss", f"{t:.3f}",
                            "-i", video, "-frames:v", "1", f], check=False)
            # 🔴 영상 끝을 넘어선 자리를 찍으면 ffmpeg 은 **조용히 아무것도 안 쓴다.**
            #    여기서 크래시하면 「검사가 안 돈 것」과 「실패」가 구분이 안 된다 — 실패로 말한다.
            if not os.path.exists(f):
                fails.append(f"G4 {i+1}번 컷 프레임을 못 뽑았습니다 (t={t:.2f}s) — "
                             f"계획이 영상보다 깁니다. .reel-plan.json 과 reel.mp4 가 다른 판입니다")
                continue
            a = np.asarray(Image.open(f).convert("RGB"), dtype=float)
            lit, stray = 0, []
            for k in range(n):
                x = int(bar["mx"] + k * (seg + bar["gap"]) + seg / 2)
                # 칸 가운데 몇 픽셀의 중앙값 — H.264 크로마 서브샘플링을 견디게
                px = np.median(a[y - 1:y + 2, x - 2:x + 3].reshape(-1, 3), axis=0)
                d_lit, d_trk = np.linalg.norm(px - lit_c), np.linalg.norm(px - trk_c)
                if min(d_lit, d_trk) > 60:
                    # 두 색 어느 쪽도 아니다 = 바가 그 자리에 아예 안 그려졌다
                    stray.append(f"{k+1}칸 rgb{tuple(int(v) for v in px)}")
                elif d_lit < d_trk:
                    lit += 1
            if stray:
                fails.append(f"G4 {i+1}번 컷에 바가 아닌 픽셀이 있습니다 ({', '.join(stray)}) — "
                             f"진행 바가 그 자리에 안 얹혔습니다")
                continue
            if lit != i + 1:
                fails.append(
                    f"G4 {i+1}번 컷의 진행 바가 {lit}칸 점등 (기대 {i+1}칸) — "
                    f"t={t:.2f}s. 바가 안 얹혔거나 컷 경계가 어긋났습니다")
    finally:
        shutil.rmtree(tmp, ignore_errors=True)
    return fails


def main():
    if len(sys.argv) < 2:
        print("사용법: check-cardnews-reel.py output/approved/{슬러그}")
        return 2
    folder = sys.argv[1].rstrip("/")
    fails, warns = [], []

    sp = os.path.join(folder, "slides.json")
    if not os.path.exists(sp):
        print(f"❌ slides.json 없음: {folder}")
        return 2
    slides = json.load(open(sp, encoding="utf-8"))

    # ── G1 · G2 — 1장 자막이 두 그리드 크롭 안인가 ────────────────────
    for (x0, y0, x1, y1) in hook_text_box(slides[0]):
        if y0 < GRID_1x1[0] or y1 > GRID_1x1[1]:
            fails.append(
                f"G1 1장 글자가 정사각 타일 밖: y{y0:.0f}~{y1:.0f} — 돋보기 타일은 "
                f"가운데 1:1(y{GRID_1x1[0]}~{GRID_1x1[1]})로 자릅니다. "
                f"밖으로 나가면 **첫 줄이 잘린 채** 사람들 앞에 놓입니다 "
                f"(2026-08-26 실측: 내일이면·내사람 두 편)")
        if x0 < GRID_3x4_X[0] or x1 > GRID_3x4_X[1]:
            fails.append(
                f"G2 1장 글자가 프로필 그리드 밖: x{x0:.0f}~{x1:.0f} — "
                f"3:4 크롭은 x{GRID_3x4_X[0]}~{GRID_3x4_X[1]} 만 남깁니다")

    # ── G3 · G4 — 계약 파일과 진행 바 ───────────────────────────────
    pp = os.path.join(folder, ".reel-plan.json")
    bar_checked = False
    if not os.path.exists(pp):
        warns.append(".reel-plan.json 이 없어 진행 바 검사를 건너뜁니다 — "
                     "`scripts/cardnews-to-reel.sh` 로 다시 구우세요")
    else:
        bar_checked = True
        plan = json.load(open(pp, encoding="utf-8"))
        if len(plan.get("rows", [])) != len(slides):
            fails.append(f"G3 계약 불일치: .reel-plan.json 은 {len(plan.get('rows', []))}장인데 "
                         f"slides.json 은 {len(slides)}장 — 슬라이드를 고치고 안 구웠습니다")
        else:
            fails.extend(bar_faults(folder, plan))

    name = os.path.basename(folder)
    for w in warns:
        print(f"🔺 {w}")
    if fails:
        print(f"❌ {name} — {len(fails)}건")
        for f in fails:
            print(f"   · {f}")
        return 1
    # 🔴 «안 본 것»을 «통과»라고 말하지 않는다 — 안전한 척만 하는 가드는 없는 가드보다
    #    나쁘다 (CLAUDE.md §8). 바를 못 봤으면 문장에서 그 대목을 뺀다.
    bar_note = f" · 진행 바 {len(slides)}컷 전수" if bar_checked else " · 진행 바 **미검사**"
    print(f"✅ {name} — 첫 컷 그리드 안전대{bar_note} 통과")
    return 0


if __name__ == "__main__":
    sys.exit(main())
