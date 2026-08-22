#!/usr/bin/env python3
"""훅 그림에서 밀리(아이)의 위치를 재고, 레이아웃 5안의 적합도 점수를 낸다.

왜 있나 (2026-08-19 · 스펙 §5-2):
  훅 레이아웃을 5안으로 돌리기로 하면서, 어느 안을 쓸지가 **그림에 달렸다**는 게 드러났다.
  H5(좌우 분할)는 밀리가 한쪽에 몰려 있어야 스트립에 들어오고, H4(폴라로이드)는 반대로
  가운데 있어야 정사각 크롭에 들어온다. 사람이 매번 눈으로 재면 편마다 흔들린다.

🔴 이 점수는 «어느 안이 덜 나쁜가»만 말한다. 「예쁜가」는 사람이 렌더를 보고 판정한다.
🔴 통과/실패가 아니라 점수다 — A9 가 남긴 후보가 둘뿐이라, 문턱을 두면 막힌 편이 생긴다.
"""
import json
import sys

try:
    import numpy as np
    from PIL import Image
except ImportError:
    sys.exit("❌ Pillow/numpy 가 필요합니다: pip install pillow numpy")

# 밀리의 주황 곱슬머리. 나무·놀이기구의 갈색을 빼려고 채도를 좁힌 값이다(2026-08-18 실측).
HAIR = dict(r_lo=195, r_hi=250, g_lo=95, g_hi=155, b_hi=95, rg_min=85, gb_min=25)
HEAD_ROWS = 0.72     # 머리는 위쪽에 있다 — 아래 28% 는 본다고 득이 없고 바닥 갈색만 걸린다
MIN_RUN = 8          # 세로로 이만큼은 이어져야 «덩어리». 얇은 선(문틀·의자)을 뺀다
COL_GAP = 25         # 이보다 벌어지면 다른 덩어리로 본다



def milli_bbox(path):
    """밀리 머리의 정규화 bbox (x0, y0, x1, y1) — 각 0.0~1.0. 못 찾으면 None."""
    im = Image.open(path).convert("RGB")
    w, h = im.size
    a = np.asarray(im).astype(int)
    R, G, B = a[..., 0], a[..., 1], a[..., 2]
    m = ((R > HAIR["r_lo"]) & (R < HAIR["r_hi"]) &
         (G > HAIR["g_lo"]) & (G < HAIR["g_hi"]) & (B < HAIR["b_hi"]) &
         ((R - G) > HAIR["rg_min"]) & ((G - B) > HAIR["gb_min"]))
    m[int(h * HEAD_ROWS):, :] = False
    cols = np.where(m.sum(axis=0) >= MIN_RUN)[0]
    if len(cols) == 0:
        return None
    # 가장 넓은 연속 덩어리 = 머리
    blob = max(np.split(cols, np.where(np.diff(cols) > COL_GAP)[0] + 1), key=len)
    x0, x1 = blob.min(), blob.max()
    rows = np.where(m[:, x0:x1 + 1].sum(axis=1) > 0)[0]
    if len(rows) == 0:
        return None
    return (x0 / w, rows.min() / h, x1 / w, rows.max() / h)


def _clamp01(v):
    return max(0.0, min(1.0, v))


# 🔴 fit_scores() 는 2026-08-19 삭제됐다 — ADR-0038.
#   「어느 안이 그림에 맞나」를 점수로 매겼는데, 정작 판단이 갈리는 두 편에서 틀렸다:
#     · 떼쓰기 — 누운 아이에게 H5(세로 스트립)를 최고점으로 줬고 팔다리가 잘렸다.
#       점수가 밀리의 «머리 가로 위치»만 보기 때문이다. 자세는 안 본다.
#     · 읽어주는법 — 머리색이 탁한 갈색(168,105,83)이라 마스크가 아예 못 찾았다.
#   16편 중 2편에서 사람 눈이 필요했고, 사람은 그림을 보고 2초면 판단한다.
#   🔴 이 도구가 실제로 값을 하는 건 아래 h5_pos() 하나다 — 손으로 계산하기 성가신 숫자.
#   안은 사람이 그림 보고 고른다.

def h5_pos(path, canvas_h=1350, strip=460):
    """H5 의 imgPos 가로값. 밀리를 스트립 한가운데로 오게 하는 «NN%» 를 낸다.

    object-position 의 가로값은 **넘치는 만큼만** 움직인다. H5 의 그림 상자는
    보이는 폭(460px)이라 원본이 그만큼 넘쳐야 값이 먹는다 — 상자를 캔버스 전체로 두면
    넘침이 0 이라 아무 일도 안 한다(2026-08-18 이 버그를 실제로 밟았다).
    """
    bb = milli_bbox(path)
    if bb is None:
        return "50%"
    w, h = Image.open(path).size
    fill_w = w * canvas_h / h              # cover: 높이를 채우면 폭이 이만큼
    if fill_w <= strip:
        return "50%"
    hx = (bb[0] + bb[2]) / 2
    pos = (hx * fill_w - strip / 2) / (fill_w - strip)
    return f"{round(_clamp01(pos) * 100)}%"


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    as_json = "--json" in sys.argv
    if not args:
        sys.exit("사용법: measure-hook-art.py <이미지…> [--json]")
    out = []
    for p in args:
        bb = milli_bbox(p)
        rec = {
            "file": p,
            "hx": round((bb[0] + bb[2]) / 2, 3) if bb else None,
            "vy": round((bb[1] + bb[3]) / 2, 3) if bb else None,
            "h5_imgPos": h5_pos(p),
        }
        out.append(rec)
        if not as_json:
            print(f"{p}")
            print(f"  밀리 가로 {rec['hx']} · 세로 {rec['vy']}")
            print(f"  H5 imgPos: {rec['h5_imgPos']}")
    if as_json:
        # 한 장이면 객체, 여러 장이면 배열 — 그레핑도 후속 처리도 이쪽이 편하다.
        # (점수를 top-level 로 펼치던 처리는 fit_scores 와 함께 없앴다 — ADR-0038)
        print(json.dumps(out[0] if len(out) == 1 else out, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
