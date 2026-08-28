#!/usr/bin/env python3
"""자막이 «실제로» 읽히는지 렌더본에서 잰다 (2026-08-27 신설).

왜 있나: 규격을 CSS 에만 두면 다음 편이 조용히 안 보이게 나온다. 실측 사고가 그거였다 —
  나는바보야(밤) 8.27:1 ↔ 내사람 1.69:1 · 배터리 1.41:1. **셋 다 렌더는 성공**이었고
  픽셀 게이트(check-render.py)도 통과했다. 「안 터지고 조용히 틀리는」 자리다 (CLAUDE.md §9).

무엇을 보나 (전수):
  S1  자막 글자 ↔ 바로 뒤 배경의 명도 대비 ≥ 3.0:1   (큰 글자 기준)
  S2  계획한 자리에 글자가 실제로 있는가 (계획만 하고 렌더가 딴 데 그리면 잡는다)
  S3  한 편에서 같은 자리가 3장 연속인가 (자리가 굳으면 컷 전환이 안 느껴진다)
  S4  .subtitle-plan.json 의 칸 좌표가 CSS 의 at-* 와 같은가 (계약↔렌더 갈림 방지)

쓰는 법:  python3 scripts/check-scene-subtitle.py output/approved/<슬러그>
"""
import json
import os
import re
import sys

import _needs_img  # noqa: F401
import numpy as np
from PIL import Image

MIN_RATIO = 3.0
UI_TOP = 200
# 글자를 찾는 값들 — 전부 템플릿의 계약색에서 나온다. 🔴 **눈대중으로 잡지 않는다.**
#   흰 채움 #fff              L = 1.0000   불투명
#   크림 테두리 rgba(…,.97)   L = 0.9679   **97% 불투명 + 그림자 + 안티에일리어싱**
#   잉크 채움 #2A1F18         L = 0.0154   불투명
#   검정 테두리 #241B15       L = 0.0121   불투명
# 🔴 넷 중 **크림 테두리만 불투명이 아니다.** 그래서 그것만 배경 따라 흔들린다 —
#    실측 공원 0.95 ↔ 따뜻한 거실 0.88. 나머지 셋은 렌더에서 계약색 그대로 나온다.
#    그러니 «크림을 찾는 문턱»만 느슨하게 잡고, 나머지는 조이는 게 맞다.
DARK = 0.05          # 잉크 채움·검정 테두리 (둘 다 불투명 → 믿을 수 있다)
FILL_WHITE = 0.90    # 흰 채움
RING_CREAM = 0.78    # 크림 테두리 — **여기만 느슨하다.** 지면 밝기(≤0.42~0.67)보다는 위다
# 🔴 채움이 «흰»인지 «잉크»인지는 **순백 화소가 있느냐**로 가른다. 계약색 넷 중
#    L≈1.0 인 것은 `#fff` 하나뿐이고 크림은 0.968 에서 멈춘다 — 색이 둘을 갈라 준다.
#    실측 간격이 100배다: 잉크 채움 장 0.000~0.002 ↔ 흰 채움 장 0.251~1.453.
PURE_WHITE = 0.985   # 이 위는 `#fff` 뿐이다 (크림은 여기 못 온다)
WHITE_FILL_RATIO = 0.10   # 순백/잉크 화소 비가 이 위면 «흰 채움»
RING_R, RING_K = 12, 40   # 반대극이 반지름 12px 안에 40화소 이상이면 «테두리가 있다»
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TPL = os.path.join(ROOT, "brand", "templates", "cardnews.html")


def lum(a):
    c = np.asarray(a, dtype=float) / 255.0
    c = np.where(c <= 0.03928, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)
    return 0.2126 * c[..., 0] + 0.7152 * c[..., 1] + 0.0722 * c[..., 2]


def ratio(a, b):
    hi, lo = max(a, b), min(a, b)
    return (hi + 0.05) / (lo + 0.05)


def near(mask, r):
    """각 화소 둘레 (2r+1)^2 안의 True 개수 — 적분영상이라 그림 크기와 무관하게 한 번에 센다."""
    a = mask.astype(np.int32)
    h, w = a.shape
    ii = np.zeros((h + 1, w + 1), np.int32)
    ii[1:, 1:] = a.cumsum(0).cumsum(1)
    y0, y1 = np.clip(np.arange(h) - r, 0, h), np.clip(np.arange(h) + r + 1, 0, h)
    x0, x1 = np.clip(np.arange(w) - r, 0, w), np.clip(np.arange(w) + r + 1, 0, w)
    return (ii[np.ix_(y1, x1)] - ii[np.ix_(y0, x1)]
            - ii[np.ix_(y1, x0)] + ii[np.ix_(y0, x0)])


def css_slots():
    """CSS 에서 v916 at-* 의 top/bottom 을 읽는다 — 숫자를 여기 베껴 적지 않는다."""
    try:
        css = open(TPL, encoding="utf-8").read()
    except OSError:
        return {}
    out = {}
    # 🔴 `.has-foot .at-b` 같은 **변형**은 세지 않는다 — 마지막 것이 이겨서 기본값과
    #    다르다고 오판했다(2026-08-27 첫 판이 그랬다).
    for m in re.finditer(r"body\.v916 \.slide\.scene \.at-(\w+)[ ,\n]*[^{]*\{([^}]*)\}", css):
        body = m.group(2)
        t = re.search(r"top:\s*(\d+)px", body)
        b = re.search(r"bottom:\s*(\d+)px", body)
        if t:
            out.setdefault(m.group(1), {})["top"] = int(t.group(1))
        if b:
            out.setdefault(m.group(1), {})["bottom"] = int(b.group(1))
    return out


def main():
    d = sys.argv[1].rstrip("/")
    planp = os.path.join(d, ".subtitle-plan.json")
    if not os.path.exists(planp):
        sys.exit(f"❌ .subtitle-plan.json 없음 — 먼저 `plan-scene-subtitle.py {d}` 를 돌리세요")
    plan = json.load(open(planp, encoding="utf-8"))
    slug = os.path.basename(d)
    err, warn, seen = [], [], []

    # S4 — 계약의 칸 좌표가 CSS 와 같은가
    css = css_slots()
    for name, sl in plan["slots"].items():
        c = css.get(name)
        if not c:
            continue
        want = c.get("top") if sl["anchor"] == "t" else c.get("bottom")
        if want is not None and abs(want - sl["edge"]) > 1:
            err.append(f"S4 칸 «{name}» 이 CSS({want}px)와 계약({sl['edge']}px)에서 다릅니다 — "
                       f"검사기가 렌더가 안 보는 자리를 재게 됩니다")

    for r in plan["rows"]:
        i = r.get("i")
        if not r.get("at"):
            continue
        png = os.path.join(d, f"slide-{i}.png")
        if not os.path.exists(png):
            err.append(f"S2 {i+1}장 렌더가 없습니다: {png}")
            continue
        im = np.asarray(Image.open(png).convert("RGB")).astype(float)
        L = lum(im)
        H, W = L.shape
        # 🔴 «계획한 상자»를 믿지 않는다 — 각주·커버 밴드·has-foot 이 자리를 밀어서
        #    계산한 상자와 실제 그린 자리가 어긋난다(첫 판이 그래서 «글자를 못 찾았다»고 했다).
        # 🔴 그렇다고 **획 색**으로도 찾지 않는다 (2026-08-27 · 이 게이트가 헛돌던 이유).
        #    계획된 지면의 한쪽 극단만 뒤지면 «계획은 잉크인데 렌더가 흰 글자»를 통째로 못 본다.
        #    실측: 불합격 표본(내사람 1장 옛 판)은 연한 하늘에 흰 자막인데, 계획이 light 라
        #    어두운 화소만 뒤지다 **640px 떨어진 나무 선화**를 글자로 잡고 5.31:1 을 뱉었다.
        #    양극단을 그냥 둘 다 찾는 길은 앞서 시도됐다 되돌려졌다 — 밤 그림에선 배경이
        #    통째로 «글자»가 된다(실측: 어두운 화소 1,447,456개).
        #    → 찾는 것은 색이 아니라 **테두리 있는 획**이다. 템플릿은 어느 쪽이든 한 벌이다:
        #      `.say.ink` = 흰 심 + 9px 검정 테두리 · `.on-light` = 잉크 심 + 9px 크림 테두리.
        #      그래서 «반대극에 둘러싸인 극단 화소»만 글자다 — 지면이 뭐든 규칙이 하나다.
        #      (같은 밤 그림에서 1,447,456 → 20,379 로 걸러진다.)
        dark = L < DARK
        core_b = (L > FILL_WHITE) & (near(dark, RING_R) >= RING_K)      # 흰 심 + 검정 테두리
        core_d = dark & (near(L > RING_CREAM, RING_R) >= RING_K)        # 잉크 심 + 크림 테두리
        ink = core_b | core_d
        ink[:UI_TOP] = False
        ink[H - 260:] = False                    # 연구 각주·CTA 는 자막이 아니다
        rowsum = ink.sum(axis=1)
        hot = np.where(rowsum > 25)[0]
        if hot.size < 20:
            err.append(f"S2 {i+1}장: 자막 글자를 못 찾았습니다 (지면 {r['ground']}) — "
                       f"자막이 안 그려졌거나 테두리가 규격 밖입니다")
            continue
        # 가장 큰 «연속 행 덩어리» 를 자막으로 본다
        segs, st = [], hot[0]
        for a, b in zip(hot, hot[1:]):
            if b - a > 40:
                segs.append((st, a)); st = b
        segs.append((st, hot[-1]))
        y0, y1 = max(segs, key=lambda t: t[1] - t[0])
        cols = np.where(ink[y0:y1 + 1].sum(axis=0) > 2)[0]
        x0, x1 = int(cols.min()), int(cols.max()) + 1
        # 어느 극단이 «채움»인가 — **색이 가른다.** 계약색 넷 중 L≈1.0 인 것은 `#fff`
        # 하나뿐이고, 크림 테두리는 0.968 에서 멈춘다. 그래서 덩어리 안에 순백 화소가
        # 무더기로 있으면 «흰 채움 + 검정 테두리» 판이고, 없으면 «잉크 채움 + 크림 테두리» 판이다.
        # 🔴 모양(감싸임·면적·침식)으로 가르려던 앞 판은 **실렌더에서 깨졌다** (ADR-0105 후속
        #    실측): 획이 두꺼우면(86·92px) 획 «속»이 테두리에서 멀어져 거리 문턱을 못 넘고,
        #    그 문턱을 글자 크기에 비례시키는 건 결국 **표본에 값을 맞추는 짓**이다.
        #    색은 계약이 정한 값이라 글자 크기·배경과 무관하다 — 실측 간격이 100배다.
        # 🔴 계획의 ground 로 정하지 않는다. 계획과 렌더가 갈린 것을 잡는 게 이 검사기다.
        blk_l = L[y0:y1 + 1, x0:x1]
        n_pure = int((blk_l > PURE_WHITE).sum())
        n_dark = int((blk_l < DARK).sum())
        if n_pure + n_dark < 40:
            err.append(f"S2 {i+1}장: 자막 채움을 못 찾았습니다 — 테두리만 있고 심이 없습니다")
            continue
        white_fill = n_pure >= WHITE_FILL_RATIO * max(n_dark, 1)
        drew = "흰" if white_fill else "잉크"
        # S5 — 계획한 지면과 렌더가 실제로 그린 글자색이 갈렸는가.
        #      이게 갈리면 대비는 거의 항상 무너진다(내사람 1장 옛 판이 바로 이 경우다).
        want = "흰" if r["ground"] != "light" else "잉크"
        if drew != want:
            err.append(f"S5 {i+1}장: 계획은 지면 «{r['ground']}» → «{want} 글자» 인데 "
                       f"렌더는 «{drew} 글자» 를 그렸습니다 — 계획과 렌더가 갈렸습니다")
        # 채움이 정해졌으면 마스크는 그냥 그쪽 극단이다 — 반대극은 테두리라 안 섞인다.
        blk = (blk_l > FILL_WHITE) if white_fill else (blk_l < DARK)
        fg = float(blk_l[blk].mean())
        # 배경 = 글자 덩어리를 **감싸는 띠**에서 획·테두리를 뺀 것
        py0, py1 = max(0, y0 - 46), min(H, y1 + 46)
        px0, px1 = max(0, x0 - 60), min(W, x1 + 60)
        ring = L[py0:py1, px0:px1].copy()
        keep = np.ones(ring.shape, bool)
        keep[y0 - py0:y1 + 1 - py0, x0 - px0:x1 + 1 - px0] = False
        band = ring[keep]
        # 테두리(반대 극단)는 배경이 아니다 — 상·하위 12% 를 잘라낸다
        lo, hi = np.percentile(band, 12), np.percentile(band, 88)
        bg = float(band[(band >= lo) & (band <= hi)].mean())
        got = ratio(fg, bg)
        mark = "" if got >= MIN_RATIO else "  ❌"
        if got < MIN_RATIO:
            err.append(f"S1 {i+1}장 자막 대비 {got:.2f}:1 — 최소 {MIN_RATIO}:1 입니다 "
                       f"(지면 {r['ground']} · 칸 {r['at']} · {r['px']}px)")
        gh = y1 - y0 + 1
        print(f"  {i+1}장 {r['at']:2s} {r['px']:>2}px · 지면 {r['ground']:5s} · "
              f"{drew} 글자 y{y0}~{y1}({gh}px) · 실측 대비 {got:5.2f}:1{mark}")
        seen.append(r["at"])

    # S3 — 같은 자리가 3장 연속
    for k in range(len(seen) - 2):
        if seen[k] == seen[k + 1] == seen[k + 2]:
            warn.append(f"S3 «{seen[k]}» 자리가 {k+1}~{k+3}장 연속입니다 — "
                        f"자리가 굳으면 컷이 넘어간 게 안 느껴집니다")
            break

    for w in warn:
        print(f"   ⚠️  {w}")
    if err:
        print(f"❌ 자막 검사 실패 — {slug} ({len(err)}건)")
        for e in err:
            print(f"   · {e}")
        sys.exit(1)
    print(f"✅ 자막 검사 통과 — {slug} ({len(seen)}장 · 전부 {MIN_RATIO}:1 이상)")


if __name__ == "__main__":
    main()
