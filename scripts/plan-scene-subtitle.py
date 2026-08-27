#!/usr/bin/env python3
"""장면 자막의 «자리 · 색 · 크기»를 그림에서 재서 정한다 (2026-08-27 신설).

왜 생겼나 (실측):
  「나는바보야」는 밤 그림이라 흰 자막이 배경과 **8.27:1** 로 갈렸다. 같은 자막 규격을
  「내사람」(연한 하늘)·「배터리」(크림 벽)에 쓰자 **1.69:1 · 1.41:1** 로 떨어졌다.
  큰 글자 최소 기준이 3:1 이다 — 즉 글자 «속»이 배경에 녹고 얇은 테두리만 남았다.
  그래서 사용자 판정이 「자막이 작고 안 보인다」였다. **작게 그린 게 아니라 대비가 없었다.**

  자리도 같은 병이다. 두 편은 8장·7장이 **전부 at:"t"** 였고, 잘 보이는 편은
  tl → t → b → t 로 바뀐다. 자리를 사람이 매번 적으면 안 적은 편이 한 자리에 몰린다.

무엇을 하나 — 세 가지를 **그림을 재서** 정한다:
  ① 자리   여덟 칸(t·tl·tr·ml·mr·bl·br·b) 중 **제일 조용한** 칸. 게이지·각주·CTA 와
            겹치는 칸은 뺀다. 같은 칸이 3장 연속이면 다음 후보로 민다.
  ② 색     그 칸의 평균 밝기가 정한다 — 어두우면 «흰 글자+검정 테두리»(지금 것),
            밝으면 «잉크 글자+크림 테두리»로 뒤집는다. 중간(어중간해서 둘 다 안 되는)
            구간이면 흰 글자에 그 방향 어둠막을 켠다.
  ③ 크기   칸 폭에 맞춘다. 지금은 훅 컷(「남들 눈엔 / 어른 둘이에요」 7자)도 16자 장과
            **같은 62px** 이라 제일 중요한 첫 컷이 제일 작게 나온다.

🔴 그림에 «여기를 비워라»를 시키지 않는다. 모델이 안 지킨다는 게 이 레포의 실측이다
   (템플릿 §잉크 자막 주석). 그래서 **그린 것을 재서 우리가 피한다.**

계약: 쓰는 쪽이 여기, 읽는 쪽이 `brand/templates/cardnews.html`(slides.json 의
      at·ground·fontSize) 과 `scripts/check-scene-subtitle.py`(.subtitle-plan.json).

사용법:
  python3 scripts/plan-scene-subtitle.py output/approved/<슬러그>
  python3 scripts/plan-scene-subtitle.py <폴더> --dry-run     # 안 쓰고 표만
"""
import argparse
import json
import os
import re
import sys

import _needs_img  # noqa: F401  (PIL/numpy 없으면 가진 인터프리터로 재실행)
import numpy as np
from PIL import Image

W, H = 1080, 1920

# 여덟 칸의 실제 자리 — CSS(body.v916 .slide.scene .at-*)와 **같은 값**이어야 한다.
# 🔴 여기 숫자를 CSS 와 따로 고치면 검사기가 «렌더가 안 보는 칸»을 재게 된다 (CLAUDE.md §9 ③).
#    그래서 아래 SLOTS 는 check-scene-subtitle.py 가 CSS 에서 읽어 대조한다.
#    anchor: "t" = 위에서 자라 내려온다 · "b" = 아래에서 자라 올라간다.
SLOTS = {
    "t":  {"x0": 88,  "x1": 992, "edge": 240,       "anchor": "t"},
    "tl": {"x0": 88,  "x1": 848, "edge": 280,       "anchor": "t"},
    "tr": {"x0": 232, "x1": 992, "edge": 280,       "anchor": "t"},
    "ml": {"x0": 88,  "x1": 648, "edge": int(H * .38), "anchor": "t"},
    "mr": {"x0": 440, "x1": 992, "edge": int(H * .38), "anchor": "t"},
    "bl": {"x0": 88,  "x1": 648, "edge": 470,       "anchor": "b"},
    "br": {"x0": 162, "x1": 992, "edge": 356,       "anchor": "b"},
    "b":  {"x0": 88,  "x1": 992, "edge": 368,       "anchor": "b"},
}


def slot_box(name, height):
    """자막 덩어리의 «실제» 자리 — 높이는 글자 크기·줄 수가 정한다.
    🔴 고정 높이(300px)로 재면 92px 3줄(=370px)이 게이지·각주를 덮는 걸 못 본다."""
    sl = SLOTS[name]
    if sl["anchor"] == "t":
        return (sl["x0"], sl["edge"], sl["x1"], sl["edge"] + height)
    return (sl["x0"], H - sl["edge"] - height, sl["x1"], H - sl["edge"])
# 인스타 UI 가 덮는 띠 — 자막은 절대 여기 두지 않는다 (템플릿 주석 · EXTERNAL-FACTS)
UI_TOP, UI_BOTTOM = 200, H - 320
# 🔴 **1장은 더 좁다** — 프로필 그리드·돋보기 타일이 가운데만 잘라 쓴다. 자막이 이 밴드를
#    벗어나면 «재생 중엔 보이는데 썸네일에서 잘리는» 상태가 된다(check-cardnews-reel G1·G2).
#    작가가 손으로 `top: 420px` 를 박아 두던 자리를 여기서 규칙으로 만든다.
COVER_BAND = (420, 1500)
# 각주가 앉는 자리 (body.v916 .scenefoot { bottom: 200px }) — 2줄이면 위로 126px 정도
FOOT_BOX = (96, H - 200 - 160, 984, H - 200 + 20)

MIN_PX, MAX_PX = 62, 92        # 자막 크기 하한·상한
FACE_MAX = 0.02                # 자막 덩어리 안 살색 비율 상한 — 넘으면 그 칸은 후보가 아니다
GROUND_DARK, GROUND_LIGHT = 0.22, 0.42   # 평균 밝기로 지면을 가르는 두 선


def srgb_lum(a):
    """0~255 배열 → 상대 휘도(WCAG)."""
    c = a / 255.0
    c = np.where(c <= 0.03928, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)
    return 0.2126 * c[..., 0] + 0.7152 * c[..., 1] + 0.0722 * c[..., 2]


def contrast(l1, l2):
    hi, lo = max(l1, l2), min(l1, l2)
    return (hi + 0.05) / (lo + 0.05)


def cover(img, pos):
    """CSS object-fit:cover + object-position 을 그대로 재현해 1080x1920 을 만든다."""
    iw, ih = img.size
    scale = max(W / iw, H / ih)
    nw, nh = int(round(iw * scale)), int(round(ih * scale))
    im = img.resize((nw, nh), Image.LANCZOS)
    px, py = 0.5, 0.5
    if pos:
        parts = str(pos).split()
        vals = [p for p in parts if p.endswith("%")]
        if len(vals) == 1:
            py = float(vals[0][:-1]) / 100          # `center N%`
        elif len(vals) >= 2:
            px, py = float(vals[0][:-1]) / 100, float(vals[1][:-1]) / 100
    x = int(round((nw - W) * px))
    y = int(round((nh - H) * py))
    return im.crop((x, y, x + W, y + H))


def overlaps(a, b):
    return not (a[2] <= b[0] or b[2] <= a[0] or a[3] <= b[1] or b[3] <= a[1])


def gauge_boxes(slide):
    """게이지가 먹는 자리 — CSS 는 가운데 기준(translate -50%,-50%)이고 통이 크다."""
    out = []
    for g in slide.get("gauges") or []:
        try:
            cx = float(str(g.get("x", "50%")).rstrip("%")) / 100 * W
            cy = float(str(g.get("y", "50%")).rstrip("%")) / 100 * H
        except ValueError:
            continue
        # 🔴 실제 크기에서 나온 값이다 — 숫자 72px + 사이 12 + 통 160 = 244 → ±122,
        #    가로는 «100%» 190px·통 86px → ±110. 여백을 조금 얹어 ±120/±145 로 둔다.
        #    전에 ±130/±190 으로 넉넉히 잡았더니 위 칸이 통째로 막혀 자막이 인물 위로 갔다.
        out.append((int(cx - 118), int(cy - 132), int(cx + 118), int(cy + 132)))
    return out


def text_width(line, px):
    """한글 폭 ≈ 1.0em · 공백 ≈ 0.33em · 영숫자 ≈ 0.56em, 자간 -1.2px."""
    w = 0.0
    for ch in line:
        if ch == " ":
            w += 0.33
        elif re.match(r"[A-Za-z0-9%().,·…!?\"'“”‘’]", ch):
            w += 0.56
        else:
            w += 1.0
    return w * px - 1.2 * max(0, len(line) - 1)


def fit_size(text, box_w, lo=MIN_PX, hi=MAX_PX):
    lines = [l for l in text.split("\n") if l.strip()]
    if not lines:
        return lo
    best = lo
    for px in range(hi, lo - 1, -2):
        if all(text_width(l, px) <= box_w - 12 for l in lines):
            best = px
            break
    return best


def skin_mask(rgb):
    """플랫 카툰 살색 — 배우가 고정이라 색이 좁다. 얼굴 위에 글자를 얹지 않으려고 쓴다.
    🔴 «소란도»만으로는 못 잡는다: 꽃밭·상품 진열대는 시끄럽지만 덮어도 되고,
       매끈한 인물 얼굴은 조용한데 **덮으면 안 된다.** 둘은 다른 축이다.
    🔴 첫 판은 «따뜻한 살구색» 범위로 잡았다가 **크림 벽을 전부 살색으로 읽었다** —
       배터리 부엌 벽(220,192,159)이 그 범위 안이라 위 칸이 통째로 후보에서 빠졌고,
       자막이 도로 인물 위(살색 27.8%)로 갔다. 실측으로 가른 축은 **r−g** 다:
           엄마 얼굴 45.9 · 아빠 얼굴 56.4  ↔  크림 벽 28.5~31.9
       나무(63.4)도 r−g 가 큰데 그건 **어두워서**(b=73) 갈린다."""
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    return ((r >= 190) & (r - g >= 38) & (b >= 100) & ((r - g) - (g - b) >= 6))


def measure(bg_lum, box, skin=None):
    x0, y0, x1, y1 = [max(0, v) for v in box]
    x1, y1 = min(W, x1), min(H, y1)
    reg = bg_lum[y0:y1, x0:x1]
    if reg.size == 0:
        return 0.5, 1.0
    mean = float(reg.mean())
    # 소란도 = 국소 대비. 8x8 블록 표준편차 — 평균과 상위 10% 를 반씩 본다.
    # 🔴 평균만 보면 «대부분 조용한데 한구석에 인물이 있는» 띠가 이긴다 (2026-08-27 실측:
    #    배터리 6장 자막이 부부 얼굴 위에 앉았다). 상위값을 섞어 그런 띠를 떨어뜨린다.
    bh, bw = reg.shape[0] // 8 * 8, reg.shape[1] // 8 * 8
    if bh and bw:
        st = reg[:bh, :bw].reshape(bh // 8, 8, bw // 8, 8).std(axis=(1, 3))
        busy = 0.5 * float(st.mean()) + 0.5 * float(np.percentile(st, 90))
    else:
        busy = float(reg.std())
    return mean, busy


def plan_slide(slide, folder, prev_slots, is_cover=False):
    img = slide.get("img")
    if not img:
        return None
    path = os.path.join(folder, "..", "..", "..", "brand", img.lstrip("/"))
    path = os.path.normpath(os.path.join(ROOT, "brand", img.lstrip("/")))
    if not os.path.exists(path):
        return {"error": f"그림 없음: {path}"}
    bg = cover(Image.open(path).convert("RGB"), slide.get("imgPos"))
    arr = np.asarray(bg).astype(float)
    lum = srgb_lum(arr)
    skin = skin_mask(arr)

    blocked = gauge_boxes(slide)
    if slide.get("foot"):
        blocked.append(FOOT_BOX)
    if slide.get("follow"):
        blocked.append((88, H - 96 - 520, 992, H - 96))     # ctablock

    texts = [l.get("text", "") for l in slide["lines"]]
    # 🔴 빈 줄도 센다 — CSS 는 «\n\n» 을 실제 한 줄로 그린다. 빈 줄을 빼고 재자
    #    배터리 6장 덩어리가 실제보다 99px 짧게 계산돼 게이지 «100%» 를 물었다(실측).
    nlines = sum(max(1, len(t.split("\n"))) for t in texts)

    cand = []
    for name in SLOTS:
        boxw = SLOTS[name]["x1"] - SLOTS[name]["x0"]
        top = min(fit_size(t, boxw) for t in texts)
        # 🔴 폭만 맞추고 끝내면 «세로로 안 들어가는» 칸이 통째로 탈락한다 — 4줄 88px 덩어리가
        #    게이지를 물어서 하늘이 텅 빈 장인데도 자막이 인물 위로 갔다(2026-08-27 실측).
        #    한 칸 안에서 **글자를 줄여 가며** 들어갈 자리를 찾는다. 그래도 안 되면 그때 뺀다.
        px, box = None, None
        for try_px in range(top, MIN_PX - 1, -2):
            h = int(nlines * try_px * 1.34) + 16
            bx = slot_box(name, h)
            if is_cover:
                # 커버(1장)는 그리드 밴드 안으로 **내려서** 쓴다 — 위 칸이면 밴드 위끝에 붙인다
                if SLOTS[name]["anchor"] == "t" and bx[1] < COVER_BAND[0]:
                    bx = (bx[0], COVER_BAND[0], bx[2], COVER_BAND[0] + h)
                if bx[1] < COVER_BAND[0] or bx[3] > COVER_BAND[1]:
                    continue
            if bx[1] < UI_TOP or bx[3] > UI_BOTTOM:
                continue                                    # 인스타 UI 밑은 후보가 아니다
            if any(overlaps(bx, b) for b in blocked):
                continue
            px, box = try_px, bx
            break
        if px is None:
            continue
        mean, busy = measure(lum, box, skin)
        cand.append({"at": name, "mean": mean, "busy": busy, "box": box, "px": px,
                     "face": round(float(skin[max(0,box[1]):min(H,box[3]),
                                              max(0,box[0]):min(W,box[2])].mean()), 4)})
    if not cand:
        return {"error": "빈 칸이 없다 — 게이지·각주가 여덟 칸을 다 먹었다"}

    # 🔴 얼굴은 «가점»이 아니라 **거르는 조건**이다 (2026-08-27 두 번 고쳤다).
    #    처음엔 살색을 소란도에 더했는데, 그러면 «다른 칸이 더 시끄러우면» 얼굴 위가
    #    이긴다 — 실측에서 배터리 훅 자막이 살색 27.8% 칸으로 갔다. 얼굴을 가리는 건
    #    교환할 수 있는 손해가 아니므로 **먼저 떨어뜨리고** 나머지를 소란도로 고른다.
    clean = [c for c in cand if c["face"] <= FACE_MAX]
    if not clean:                       # 전부 얼굴이면 «제일 덜 가리는» 칸으로 간다
        lo = min(c["face"] for c in cand)
        clean = [c for c in cand if c["face"] <= lo + 0.02]
    cand = clean
    # 🔴 «조용한 칸»만 보면 좁은 칸(560px)이 이겨서 글자가 도로 작아진다 — 첫 판이 그랬다
    #    (배터리 훅이 bl·60px 로 갔다). 그래서 **글자가 커지는 칸에 가점**을 준다.
    #    0.0022/px ≈ «20px 더 크면 소란도 0.044 를 봐준다» 정도의 교환비다.
#    🔴 하한은 62px — **옛 규격과 같은 크기**다. 어떤 칸을 골라도 전보다 작아지지 않는다.
    # 같은 칸이 3장 연속이면 그 칸에 벌점을 줘 다음 후보로 민다
    #    변화 자체에도 값을 매긴다 — 눈이 같은 자리에 계속 앉으면 컷이 넘어간 걸 못 느낀다
    #    (사용자 지시: 「자막이 항상 같은 공간에 있을 필요는 없어」). 다만 **가점이지 강제가
    #    아니다** — 확실히 더 조용한 칸이 있으면 그쪽이 이긴다.
    penalty = {}
    if prev_slots:
        penalty[prev_slots[-1]] = 0.022
    if len(prev_slots) >= 2 and prev_slots[-1] == prev_slots[-2]:
        penalty[prev_slots[-1]] = 0.075
    cand.sort(key=lambda c: c["busy"] - 0.0022 * c["px"] + penalty.get(c["at"], 0))
    pick = cand[0]

    # 지면 밝기 → 글자 색. 가운데 구간은 흰 글자 + 그 방향 어둠막
    m = pick["mean"]
    if m >= GROUND_LIGHT:
        ground, veil = "light", None
    elif m <= GROUND_DARK:
        ground, veil = "dark", None
    else:
        ground = "dark"
        veil = "t" if pick["box"][1] < H / 2 else "b"

    # 예상 대비 — 흰(1.0) 또는 잉크(#2A1F18 ≈ 0.014) 기준
    fg = 0.014 if ground == "light" else 1.0
    ratio = contrast(fg, m if veil is None else m * 0.42)

    box_w = SLOTS[pick["at"]]["x1"] - SLOTS[pick["at"]]["x0"]
    return {"at": pick["at"], "ground": ground, "veil": veil,
            "mean": round(m, 4), "busy": round(pick["busy"], 4),
            # 🔴 크기는 **고른 칸이 정한 값**을 그대로 쓴다. 여기서 폭만 다시 재면
            #    세로 맞춤(게이지 피하기)이 통째로 날아간다 — 실측: 배터리 6장이
            #    62px 로 골라 놓고 74px 로 쓰여 자막이 «100%» 를 물었다.
            "px": pick["px"], "top": pick["box"][1] if is_cover else None,
            "contrast": round(ratio, 2), "boxW": box_w, "face": pick["face"],
            "considered": [{"at": c["at"], "busy": round(c["busy"], 4),
                            "mean": round(c["mean"], 4), "px": c["px"],
                            "face": c["face"]} for c in cand]}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("folder")
    ap.add_argument("--dry-run", action="store_true")
    a = ap.parse_args()
    d = a.folder.rstrip("/")
    sp = os.path.join(d, "slides.json")
    if not os.path.exists(sp):
        sys.exit(f"❌ slides.json 없음: {sp}")
    slides = json.load(open(sp, encoding="utf-8"))

    rows, prev = [], []
    for i, s in enumerate(slides):
        if s.get("type") != "scene" or not s.get("lines"):
            rows.append({"i": i, "skip": s.get("type")})
            continue
        # 🔴 사람이 못 박은 자리는 존중한다 — atPin 이 있으면 자리만 그대로 두고 색·크기는 잰다
        r = plan_slide(s, d, prev, is_cover=(i == 0))
        if r is None or "error" in r:
            rows.append({"i": i, **(r or {"error": "img 없음"})})
            continue
        if s.get("atPin"):
            r["at"] = s["atPin"]
            r["pinned"] = True
        prev.append(r["at"])
        for l in s["lines"]:
            # 🔴 옛 손조정 값을 **지운다.** 남겨 두면 인라인 style 이 새 칸을 이긴다 —
            #    실측: 내사람 1장의 `top: 420px` 가 살아 있어 계획은 at-t(240) 인데 렌더는
            #    445 에 그렸고, 검사기가 «글자를 못 찾았다»고 했다. 계획과 렌더가 갈린 것이다.
            for k in ("top", "bottom", "left", "right", "maxWidth"):
                l.pop(k, None)
            l["at"] = r["at"]
            l["ground"] = r["ground"]
            l["fontSize"] = "%dpx" % r["px"]
            if r.get("top") is not None and SLOTS[r["at"]]["anchor"] == "t":
                l["top"] = "%dpx" % r["top"]
        if r["veil"]:
            s["veilFix"] = r["veil"]
        else:
            s.pop("veilFix", None)
        r["fontSizes"] = [l["fontSize"] for l in s["lines"]]
        rows.append({"i": i, **r})

    for r in rows:
        if r.get("skip"):
            print(f"  {r['i']}장 — {r['skip']} (장면 아님, 건너뜀)")
        elif r.get("error"):
            print(f"  {r['i']}장 ❌ {r['error']}")
        else:
            v = f" · 어둠막 {r['veil']}" if r.get("veil") else ""
            p = " (고정)" if r.get("pinned") else ""
            print(f"  {r['i']}장 at={r['at']}{p} · 지면 {r['ground']}(밝기 {r['mean']:.3f})"
                  f" · 예상 대비 {r['contrast']}:1 · 살색 {r['face']*100:.1f}%"
                  f" · {','.join(r['fontSizes'])}{v}")

    if a.dry_run:
        print("  (--dry-run — 아무것도 안 썼습니다)")
        return
    json.dump(slides, open(sp, "w", encoding="utf-8"), ensure_ascii=False, indent=2)
    # 🔴 경로를 변수에 담고 나서 쓴다 — 읽는 쪽(check-scene-subtitle.py)과 같은 꼴이고,
    #    `check-harness.py` 의 «쓰는 쪽» 증거 찾기가 이 꼴을 본다. 안쪽 괄호가 있는
    #    `open(os.path.join(...), "w")` 는 그 검사가 못 읽어서 계약이 표에 못 올라간다.
    planp = os.path.join(d, ".subtitle-plan.json")
    json.dump({"slots": SLOTS, "rows": rows,
               "thresholds": {"dark": GROUND_DARK, "light": GROUND_LIGHT,
                              "minPx": MIN_PX, "maxPx": MAX_PX}},
              open(planp, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    print(f"✅ slides.json · .subtitle-plan.json 갱신 — {sum(1 for r in rows if r.get('at'))}장")


ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

if __name__ == "__main__":
    main()
