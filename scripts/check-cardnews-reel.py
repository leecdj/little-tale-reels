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

CANVAS_W = 1080
# 🔴 판 높이는 **읽는다.** 1350(4:5)과 1920(9:16)은 크롭이 걸리는 **방향이 다르다** —
#    4:5 는 3:4 그리드에서 좌우가 잘리고, 9:16 은 위아래가 잘린다. 한쪽 숫자를 두
#    판에 쓰면 반대 방향을 아예 안 보게 된다(2026-08-26 9:16 전환 때 걸린 자리).
DEFAULT_CANVAS_H = 1350

# 인스타 릴스 UI 가 덮는 띠 — 9:16 은 화면을 꽉 채우므로 여기에 걸린다.
# 4:5 는 레터박스라 프레임 전체가 UI 아래에 와서 해당 없음 (EXTERNAL-FACTS 릴스 안전선).
REEL_UI_TOP, REEL_UI_BOTTOM = 200, 320


def crop_band(w, h, ratio):
    """가운데를 `ratio`(가로/세로)로 자를 때 남는 (x0, y0, x1, y1)."""
    if w / h > ratio:                      # 원본이 더 넓다 → 좌우가 잘린다
        nw = h * ratio
        return ((w - nw) / 2, 0.0, (w + nw) / 2, float(h))
    nh = w / ratio                         # 원본이 더 좁다 → 위아래가 잘린다
    return (0.0, (h - nh) / 2, float(w), (h + nh) / 2)


def css(pattern, default=None, cast=float):
    """CSS 원본에서 값을 읽는다 — 상수를 이 파일에 베끼지 않는다."""
    src = open(TPL, encoding="utf-8").read()
    m = re.search(pattern, src)
    if not m:
        return default
    return cast(m.group(1))


def at_offsets(canvas_h=DEFAULT_CANVAS_H, split=None):
    """`.slide.scene .at-XX { top: Npx }` / `{ bottom: Npx }` 를 CSS 에서 긁는다.

    🔴 9:16 이면 `body.v916 .slide.scene .at-XX` 가 뒤에 와서 **이긴다.** 검사기가
       기본값만 읽으면 렌더는 240 에 그리는데 검사는 108 로 재는 «헛도는» 상태가
       된다 (CLAUDE.md §9 ③ 과 같은 병). 그래서 같은 순서로 덮어쓴다.
    """
    src = open(TPL, encoding="utf-8").read()
    out = {}
    pats = [r"(?<!v916 )\.slide\.scene \.at-(\w+)\s*\{([^}]*)\}"]
    if canvas_h == 1920:
        # 한 규칙이 여러 선택자를 묶을 수 있다: `body.v916 … .at-tl,\n body.v916 … .at-tr { … }`
        pats.append(r"body\.v916 \.slide\.scene \.at-(\w+)(?:,\s*body\.v916 \.slide\.scene \.at-(\w+))?\s*\{([^}]*)\}")
    if canvas_h == 1920 and split:
        # 🔴 분할 장은 더 구체적인 선택자가 이긴다 — 검사기도 같은 순서로 덮어써야
        #    렌더는 787 에 그리는데 검사는 368 로 재는 «헛도는» 상태를 피한다.
        pats.append(rf"body\.v916 \.slide\.scene\.split-{split} \.at-(\w+)\s*\{{([^}}]*)\}}")
    for pi, pat in enumerate(pats):
        for m in re.finditer(pat, src):
            if pi == 0 or len(m.groups()) == 2:
                keys, body = [m.group(1)], m.group(2)
            else:
                keys, body = [g for g in (m.group(1), m.group(2)) if g], m.group(3)
            for key in keys:
                _absorb(out, key, body, canvas_h)
    return out


def _absorb(out, key, body, canvas_h):
    """CSS 캐스케이드처럼 **적힌 속성만** 덮는다.

    🔴 통째로 갈아끼우면 안 된다 — v916 규칙은 `top` 만 적는데, 그걸로 dict 를
       바꿔치면 기본 규칙의 `left`·`max-width` 가 사라져 가로 판정이 통째로 헛돈다.
    """
    slot = out.setdefault(key, {})
    top = re.search(r"top:\s*([\d.]+)px", body)
    toppc = re.search(r"top:\s*([\d.]+)%", body)
    if top or toppc:
        slot["top"] = float(top.group(1)) if top else float(toppc.group(1)) / 100 * canvas_h
        slot["bottom"] = None                 # top 이 오면 bottom 은 무효가 된다
    bot = re.search(r"bottom:\s*([\d.]+)px", body)
    if bot:
        slot["bottom"] = float(bot.group(1))
        slot["top"] = None
    for name, key2 in (("left", "left"), ("right", "right"), ("max-width", "maxWidth")):
        m = re.search(rf"{name}:\s*([\d.]+)px", body)
        if m:
            slot[key2] = float(m.group(1))
    for k in ("top", "bottom", "left", "right", "maxWidth"):
        slot.setdefault(k, None)
    return out


def px(v, default=None, canvas_h=None):
    """`"448px"` · `"37.5%"` 를 픽셀로. 🔴 `%` 를 못 읽으면 조용히 기본값으로 떨어져
    렌더는 720 에 그리는데 검사는 240 으로 재게 된다 (2026-08-26 실측으로 걸린 자리)."""
    if v is None:
        return default
    m = re.match(r"\s*([\d.]+)\s*px\s*$", str(v))
    if m:
        return float(m.group(1))
    m = re.match(r"\s*([\d.]+)\s*%\s*$", str(v))
    if m and canvas_h:
        return float(m.group(1)) / 100 * canvas_h
    return default


def hook_text_box(slide, canvas_h=DEFAULT_CANVAS_H):
    """1장 자막 덩어리의 (x0, y0, x1, y1) 을 CSS + slides.json 으로 계산한다."""
    split = None
    if slide.get("imgs"):
        split = "lr" if slide.get("split") == "lr" else "tb"
    ats = at_offsets(canvas_h, split)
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

        top = px(ln.get("top"), base.get("top"), canvas_h)
        bottom = px(ln.get("bottom"), base.get("bottom"), canvas_h)
        if top is not None:
            y0, y1 = top, top + h
        elif bottom is not None:
            y1, y0 = canvas_h - bottom, canvas_h - bottom - h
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
        # 🔴 2026-08-26 저녁부터 **바 없음이 정상**이다(사용자 반려). 없는 걸 실패로
        #    부르면 게이트가 매번 빨개져서 아무도 안 보게 된다 — 검사 안 함으로 돌린다.
        return None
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

    # ── 판 높이를 **실물에서 읽는다** — 4:5(1350)냐 9:16(1920)이냐로 규칙이 갈린다 ──
    canvas_h = DEFAULT_CANVAS_H
    s0 = os.path.join(folder, "slide-0.png")
    if os.path.exists(s0):
        try:
            out = subprocess.run(["ffprobe", "-v", "error", "-select_streams", "v:0",
                                  "-show_entries", "stream=height", "-of", "csv=p=0", s0],
                                 capture_output=True, text=True, check=True).stdout.strip()
            canvas_h = int(out)
        except Exception:
            warns.append(f"slide-0.png 높이를 못 읽어 {DEFAULT_CANVAS_H} 로 가정합니다")
    else:
        warns.append(f"slide-0.png 이 없어 판 높이를 {DEFAULT_CANVAS_H} 로 가정합니다 — 먼저 렌더하세요")

    # 돋보기 정사각 타일(1:1) · 프로필 그리드(3:4). 어느 방향이 잘리는지는 판이 정한다.
    tile_1x1 = crop_band(CANVAS_W, canvas_h, 1.0)
    grid_3x4 = crop_band(CANVAS_W, canvas_h, 0.75)

    # ── G1 · G2 — 1장 자막이 두 크롭 안인가 · G5 — 릴스 UI 안쪽인가 ──────
    for (x0, y0, x1, y1) in hook_text_box(slides[0], canvas_h):
        if y0 < tile_1x1[1] or y1 > tile_1x1[3] or x0 < tile_1x1[0] or x1 > tile_1x1[2]:
            fails.append(
                f"G1 1장 글자가 정사각 타일 밖: x{x0:.0f}~{x1:.0f} y{y0:.0f}~{y1:.0f} — "
                f"돋보기 타일은 가운데 1:1(x{tile_1x1[0]:.0f}~{tile_1x1[2]:.0f} "
                f"y{tile_1x1[1]:.0f}~{tile_1x1[3]:.0f})로 자릅니다. 밖으로 나가면 "
                f"**첫 줄이 잘린 채** 사람들 앞에 놓입니다 (2026-08-26 실측: 내일이면·내사람)")
        if y0 < grid_3x4[1] or y1 > grid_3x4[3] or x0 < grid_3x4[0] or x1 > grid_3x4[2]:
            fails.append(
                f"G2 1장 글자가 프로필 그리드 밖: x{x0:.0f}~{x1:.0f} y{y0:.0f}~{y1:.0f} — "
                f"3:4 크롭은 x{grid_3x4[0]:.0f}~{grid_3x4[2]:.0f} "
                f"y{grid_3x4[1]:.0f}~{grid_3x4[3]:.0f} 만 남깁니다")

    # 🔴 9:16 은 화면을 꽉 채우므로 인스타 UI 가 프레임을 **직접** 덮는다.
    #    4:5 는 레터박스라 프레임 전체가 UI 아래에 와서 이 검사가 해당 없다.
    if canvas_h == 1920:
        for i, sl in enumerate(slides):
            if sl.get("type") != "scene":
                continue
            for (x0, y0, x1, y1) in hook_text_box(sl, canvas_h):
                if y0 < REEL_UI_TOP:
                    fails.append(f"G5 {i+1}장 글자가 릴스 상단 UI 아래: y{y0:.0f} < {REEL_UI_TOP} — "
                                 f"9:16 은 화면을 꽉 채워 위 {REEL_UI_TOP}px 를 인스타가 덮습니다")
                if y1 > canvas_h - REEL_UI_BOTTOM:
                    fails.append(f"G5 {i+1}장 글자가 릴스 하단 UI 아래: y{y1:.0f} > "
                                 f"{canvas_h - REEL_UI_BOTTOM} — 아래 {REEL_UI_BOTTOM}px 는 "
                                 f"캡션·버튼이 덮습니다")

    # ── G6 — 9:16 자막은 전부 «ink» 여야 한다 ────────────────────────
    # 🔴 2026-08-26 실측: 내사람 6·7장만 `who` 가 없어서 새 자막 규격
    #    (62px 흰 글자 + 검정 테두리)이 안 걸리고 옛 `.say`(47px 그림자)로 떨어졌다.
    #    **렌더는 성공했고 게이트도 통과했다** — 사람이 「마지막 두 장 폰트가 다르다」고
    #    잡아 줘서 알았다. CLAUDE.md §9 의 «안 터지고 조용히 틀리는» 자리다.
    #    한 편 안에서 자막이 두 벌이면 그건 디자인이 아니라 사고다.
    if canvas_h == 1920:
        for i, sl in enumerate(slides):
            if sl.get("type") != "scene":
                continue
            for l in sl.get("lines", []):
                if l.get("who") != "ink":
                    fails.append(
                        f"G6 {i+1}장 자막에 who:\"ink\" 가 없습니다 (지금 who={l.get('who')!r}) — "
                        f"9:16 자막 규격(62px 흰 글자 + 검정 테두리)은 `.say.ink` 에만 걸립니다. "
                        f"빠지면 그 장만 옛 47px 그림자 자막으로 조용히 떨어집니다")

    # ── G3 · G4 — 계약 파일과 진행 바 ───────────────────────────────
    pp = os.path.join(folder, ".reel-plan.json")
    bar_checked = False
    if not os.path.exists(pp):
        warns.append(".reel-plan.json 이 없어 진행 바 검사를 건너뜁니다 — "
                     "`scripts/cardnews-to-reel.sh` 로 다시 구우세요")
    else:
        bar_checked = True
        plan = json.load(open(pp, encoding="utf-8"))
        # 🔴 커버 칸은 slides.json 에 없다 (2026-08-27 신설). 영상 머리에 0.6초 얹는
        #    훅 썸네일은 **릴스 프레임 규격**(reel-frame.css `.frame.ov`)으로 따로 굽는다 —
        #    카드뉴스 템플릿이 못 그리는 물건이라 slides.json 에 넣을 수가 없다.
        #    그래서 계약에는 `cover: true` 로 남기고 장 수 대조에서는 뺀다.
        #    ⚠️ 이걸 안 빼면 커버 있는 편이 **전부** G3 로 떨어진다(실측: 배터리·내사람).
        n_rows = len([r for r in plan.get("rows", []) if not r.get("cover")])
        n_cover = len(plan.get("rows", [])) - n_rows
        if n_rows != len(slides):
            fails.append(f"G3 계약 불일치: .reel-plan.json 은 {n_rows}장"
                         + (f"(+커버 {n_cover})" if n_cover else "")
                         + f"인데 slides.json 은 {len(slides)}장 — 슬라이드를 고치고 안 구웠습니다")
        else:
            bf = bar_faults(folder, plan)
            if bf is None:
                bar_checked = False          # 바가 꺼진 편 — 볼 것이 없다
            else:
                fails.extend(bf)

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
    bar_note = (f" · 진행 바 {len(slides)}컷 전수" if bar_checked else "")
    print(f"✅ {name} — 첫 컷 그리드 안전대{bar_note} 통과")
    return 0


if __name__ == "__main__":
    sys.exit(main())
