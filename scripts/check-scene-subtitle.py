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
# 글자를 찾는 값들 — «심 + 반대극 테두리» 한 벌을 잡는다 (아래 S2 주석 참고).
BRIGHT, DARK = 0.90, 0.05      # 두 극단. 채움·테두리 색이 둘 다 이 밖으로 안 나간다
RING_R, RING_K = 12, 40        # 반대극이 반지름 12px 안에 40화소 이상이면 «테두리가 있다»
ENC_D = 14                     # 네 방향 모두 이 거리 안에 반대극이 있으면 «감싸였다» = 채움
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


def ringed(other, d):
    """네 방향(상·하·좌·우) **모두** 거리 d 안에 반대극이 있는 화소.
    테두리는 채움을 감싸므로 채움만 이 조건을 만족한다 — 테두리 자신은 안쪽 한 면만 반대극이다."""
    h, w = other.shape
    a = other.astype(np.int32)
    cx = np.zeros((h, w + 1), np.int32); cx[:, 1:] = a.cumsum(1)
    cy = np.zeros((h + 1, w), np.int32); cy[1:, :] = a.cumsum(0)
    xs, ys = np.arange(w), np.arange(h)
    right = cx[:, np.clip(xs + 1 + d, 0, w)] - cx[:, np.clip(xs + 1, 0, w)] > 0
    left = cx[:, np.clip(xs, 0, w)] - cx[:, np.clip(xs - d, 0, w)] > 0
    down = cy[np.clip(ys + 1 + d, 0, h), :] - cy[np.clip(ys + 1, 0, h), :] > 0
    up = cy[np.clip(ys, 0, h), :] - cy[np.clip(ys - d, 0, h), :] > 0
    return right & left & down & up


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
        bright, dark = L > BRIGHT, L < DARK
        core_b = bright & (near(dark, RING_R) >= RING_K)     # 밝은 심 + 어두운 테두리
        core_d = dark & (near(bright, RING_R) >= RING_K)     # 어두운 심 + 밝은 테두리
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
        # 어느 극단이 «채움»인가 — 테두리가 채움을 **감싼다**(`paint-order: stroke fill`).
        # 그래서 네 방향 모두 반대극이 있는 화소가 채움이고, 테두리는 안쪽 한 면만 반대극이다.
        # 🔴 면적·침식으로는 안 갈린다(실측): 밤 그림에서 검정 테두리가 흰 채움보다 넓고
        #    침식에도 더 버틴다 — 배경 밤하늘이 «밝은 이웃을 가진 어두운 화소»로 섞여들기 때문.
        # 🔴 계획의 ground 로 정하지 않는다. 계획과 렌더가 갈린 것을 잡는 게 이 검사기다.
        fill_b = core_b & ringed(dark, ENC_D)
        fill_d = core_d & ringed(bright, ENC_D)
        nb = int(fill_b[y0:y1 + 1, x0:x1].sum())
        nd = int(fill_d[y0:y1 + 1, x0:x1].sum())
        if max(nb, nd) < 40:
            err.append(f"S2 {i+1}장: 자막 채움을 못 찾았습니다 — 테두리만 있고 심이 없습니다")
            continue
        white_fill = nb >= nd
        drew = "흰" if white_fill else "잉크"
        # S5 — 계획한 지면과 렌더가 실제로 그린 글자색이 갈렸는가.
        #      이게 갈리면 대비는 거의 항상 무너진다(내사람 1장 옛 판이 바로 이 경우다).
        want = "흰" if r["ground"] != "light" else "잉크"
        if drew != want:
            err.append(f"S5 {i+1}장: 계획은 지면 «{r['ground']}» → «{want} 글자» 인데 "
                       f"렌더는 «{drew} 글자» 를 그렸습니다 — 계획과 렌더가 갈렸습니다")
        blk = (fill_b if white_fill else fill_d)[y0:y1 + 1, x0:x1]
        fg = float(L[y0:y1 + 1, x0:x1][blk].mean())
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
