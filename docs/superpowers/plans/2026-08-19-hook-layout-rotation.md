# 훅 레이아웃 5안 로테이션 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 카드뉴스 1장(훅)의 구성 방식을 5종으로 나누고 편마다 돌려, 프로필 9그리드에서 편들이 서로 달라 보이게 한다.

**Architecture:** 훅 슬라이드에 `hook_layout` 필드를 추가하고 템플릿이 그 값으로 분기한다. 선택은 두 단계다 — `check-slides.py` 규칙 A9 가 최근 3편에 쓴 안을 배제해 후보를 좁히고, 신설 `measure-hook-art.py` 가 그림 속 밀리 위치를 재서 후보 중 최고점을 고른다. 2~8장과 카피 계약(12자×2줄)은 안 건드린다.

**Tech Stack:** HTML/CSS (브라우저 렌더 → Chrome headless 스크린샷) · Python 3 (Pillow, numpy) · Bash 실행 기반 테스트 (이 저장소엔 테스트 프레임워크가 없다)

**Spec:** [`docs/superpowers/specs/2026-08-19-hook-layout-rotation-design.md`](../specs/2026-08-19-hook-layout-rotation-design.md)

## Global Constraints

- **캔버스 1080×1350.** 프로필 그리드는 3:4 로 잘라 **좌우 34px 이 사라진다** — 글자는 그 안에 두지 않는다.
- **폰트 2종 고정:** Jua(배지) · Gowun Dodum(제목). 3종째 추가 금지.
- **배지는 5안 전부 동일:** 문구 「4~8세 부모님께」 · 코랄 알약 · Jua 40px · `padding 12px 32px` · `border-radius 999px` · `box-shadow 0 5px 14px rgba(58,42,34,.20)`.
- **액센트는 코랄 `var(--accent)` 하나. 형광은 노랑 `#FFE68A` 하나.** 초록은 `.cmp.bad`/`.cmp.good` 짝에만 허용(이번 작업 범위 밖).
- **1장에는 브랜드마크를 넣지 않는다.** 첫 장에 로고가 보이면 광고 신호로 읽혀 그 자리에서 넘어간다.
- **1장에는 반드시 시각 요소가 있어야 한다** (`DESIGN-STANDARD` §6). 그림 0%(순수 색면) 안은 금지.
- **카피 계약은 안 바뀐다:** 훅 `headline` 은 각 줄 ≤12자 · 2줄. `check-slides.py` 규칙 15·20 을 **고치지 않는다.**
- **`clip-path` 에는 `box-shadow` 가 안 먹는다.** 들림은 별도 레이어(`lift`)나 `filter: drop-shadow()` 로 만든다.
- **커밋 위생:** 이 저장소는 여러 세션이 동시에 작업한다. `git add -A` · `git add .` · `git commit -a` **금지**(settings.json deny). 자기가 만진 파일만 `git add`.
- **고정 이름 금지:** 새 스크립트가 잡는 포트·임시파일·브라우저 프로파일은 `$$` 로 가르고 `trap` 으로 치운다.

---

### Task 1: `measure-hook-art.py` — 밀리 위치 측정 + 안별 적합도 점수

훅 그림에서 밀리(아이)의 주황 곱슬머리를 색으로 잡아 위치를 재고, 5안 각각의 적합도 점수를 낸다. Task 3(선택 규칙)과 Task 6(재고 재렌더)이 이걸 쓴다. 순수 Python 이라 렌더 없이 테스트된다.

**Files:**
- Create: `scripts/measure-hook-art.py`
- Create: `scripts/measure-hook-art.test.sh`

**Interfaces:**
- Consumes: 없음 (첫 태스크)
- Produces:
  - `milli_bbox(path: str) -> tuple[float,float,float,float] | None` — 밀리 머리의 **정규화** bbox `(x0, y0, x1, y1)`, 각 0.0~1.0. 못 찾으면 `None`
  - `fit_scores(path: str) -> dict[str, float]` — `{"H1":.., "H2":.., "H4":.., "H5":.., "H6":..}` 각 0.0~1.0. 높을수록 그 안에서 그림이 잘 산다
  - `h5_pos(path: str) -> str` — H5 의 `imgPos` 가로값, `"37%"` 꼴. 밀리를 스트립 한가운데로 오게 하는 값
  - CLI: `python3 scripts/measure-hook-art.py <이미지…> [--json]`

- [ ] **Step 1: 실패하는 테스트를 쓴다**

`scripts/measure-hook-art.test.sh` 를 만든다. 브랜드 자산에 기대지 않는다 — 자산은 편이 바뀌면 움직인다. 대신 **밀리 머리색과 같은 주황 덩어리**를 알려진 위치에 그린 합성 PNG 를 만들어 잰다.

```bash
#!/usr/bin/env bash
# measure-hook-art.py 동작 검증 (이 저장소엔 테스트 프레임워크가 없다 — 실행 기반 검증)
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

t() { # t <설명> <실제> <기대패턴>
  if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi
}

# 밀리 머리색(#D2691E 계열)의 덩어리를 지정 위치에 그린 합성 이미지를 만든다.
mkimg() { # mkimg <파일> <머리중심가로 0~1> <머리중심세로 0~1>
  python3 - "$1" "$2" "$3" <<'PY'
import sys
from PIL import Image, ImageDraw
path, cx, cy = sys.argv[1], float(sys.argv[2]), float(sys.argv[3])
W, H = 900, 1200
im = Image.new("RGB", (W, H), (210, 200, 185))      # 중성 배경 — 마스크에 안 걸린다
d = ImageDraw.Draw(im)
r = 90
d.ellipse([cx*W-r, cy*H-r, cx*W+r, cy*H+r], fill=(220, 120, 55))   # 주황 머리
im.save(path)
PY
}

echo "▸ milli_bbox — 머리 위치를 찾는다"
mkimg "$TMP/left.png" 0.20 0.30
out="$(python3 scripts/measure-hook-art.py "$TMP/left.png" --json)"
t "왼쪽 머리의 가로 중심이 0.2 근처" "$out" '"hx": 0\.(1[5-9]|2[0-5])'

mkimg "$TMP/right.png" 0.80 0.30
out="$(python3 scripts/measure-hook-art.py "$TMP/right.png" --json)"
t "오른쪽 머리의 가로 중심이 0.8 근처" "$out" '"hx": 0\.(7[5-9]|8[0-5])'

echo "▸ fit_scores — H4 와 H5 는 서로 반대다"
mkimg "$TMP/center.png" 0.50 0.30
out="$(python3 scripts/measure-hook-art.py "$TMP/center.png" --json)"
t "가운데 머리면 H5 점수가 바닥" "$out" '"H5": 0\.0'
t "가운데 머리면 H4 점수가 만점" "$out" '"H4": 1\.0'

mkimg "$TMP/edge.png" 0.85 0.30
out="$(python3 scripts/measure-hook-art.py "$TMP/edge.png" --json)"
t "가장자리 머리면 H5 점수가 만점" "$out" '"H5": 1\.0'

echo "▸ fit_scores — H1 과 H2 는 서로 반대다"
mkimg "$TMP/high.png" 0.50 0.15
out="$(python3 scripts/measure-hook-art.py "$TMP/high.png" --json)"
t "머리가 위에 있으면 H1 이 H2 보다 높다" \
  "$(python3 -c "import json,sys;d=json.loads(sys.argv[1]);print('OK' if d['H1']>d['H2'] else 'NO')" "$out")" '^OK$'

mkimg "$TMP/low.png" 0.50 0.60
out="$(python3 scripts/measure-hook-art.py "$TMP/low.png" --json)"
t "머리가 아래에 있으면 H2 가 H1 보다 높다" \
  "$(python3 -c "import json,sys;d=json.loads(sys.argv[1]);print('OK' if d['H2']>d['H1'] else 'NO')" "$out")" '^OK$'

echo "▸ H6 은 상수다 — 흐려지므로 구도를 안 탄다"
t "H6 은 어디서나 0.5" "$out" '"H6": 0\.5'

echo "▸ h5_pos — imgPos 가로값 형식"
out="$(python3 scripts/measure-hook-art.py "$TMP/right.png")"
t "«NN%» 꼴로 낸다" "$out" 'H5 imgPos: [0-9]{1,3}%'

echo "▸ 머리를 못 찾으면 죽지 않는다"
python3 - "$TMP/blank.png" <<'PY'
from PIL import Image
Image.new("RGB", (900, 1200), (210, 200, 185)).save("/dev/stdin".replace("/dev/stdin", __import__("sys").argv[1]))
PY
out="$(python3 scripts/measure-hook-art.py "$TMP/blank.png" --json 2>&1)"
t "머리 없는 그림은 null 을 낸다" "$out" '"hx": null'
t "그래도 H6 점수는 나온다" "$out" '"H6": 0\.5'

[ "$FAIL" = "0" ] && echo "✅ 전부 통과" || echo "❌ 실패 있음"
exit $FAIL
```

- [ ] **Step 2: 테스트를 돌려 실패를 확인한다**

```bash
chmod +x scripts/measure-hook-art.test.sh && ./scripts/measure-hook-art.test.sh
```

Expected: FAIL — `can't open file 'scripts/measure-hook-art.py'`

- [ ] **Step 3: 최소 구현을 쓴다**

`scripts/measure-hook-art.py`:

```python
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

import numpy as np
from PIL import Image

# 밀리의 주황 곱슬머리. 나무·놀이기구의 갈색을 빼려고 채도를 좁힌 값이다(2026-08-18 실측).
HAIR = dict(r_lo=195, r_hi=250, g_lo=95, g_hi=155, b_hi=95, rg_min=85, gb_min=25)
HEAD_ROWS = 0.72     # 머리는 위쪽에 있다 — 아래 28% 는 본다고 득이 없고 바닥 갈색만 걸린다
MIN_RUN = 8          # 세로로 이만큼은 이어져야 «덩어리». 얇은 선(문틀·의자)을 뺀다
COL_GAP = 25         # 이보다 벌어지면 다른 덩어리로 본다

LAYOUTS = ("H1", "H2", "H4", "H5", "H6")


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


def fit_scores(path):
    """5안의 적합도 점수. 높을수록 그 안에서 그림이 잘 산다.

    🔴 H4 와 H5 는 일부러 서로 반대다 — 가운데 인물은 정사각 액자에 들어오고,
       한쪽에 몰린 인물은 세로 스트립에 들어온다. 둘이 같이 이기는 일이 없다.
    🔴 H1 과 H2 도 서로 반대다 — 종이가 아래를 덮느냐 위를 덮느냐가 반대이므로.
    """
    bb = milli_bbox(path)
    if bb is None:
        # 밀리를 못 찾았다고 막지 않는다. H6 만 상수로 남기고 나머지는 바닥.
        # (밀리가 안 나오는 편이 있다 — 부모 손·뒷모습만 있는 장면)
        return {"H1": 0.0, "H2": 0.0, "H4": 0.0, "H5": 0.0, "H6": 0.5}
    hx = (bb[0] + bb[2]) / 2
    vy = (bb[1] + bb[3]) / 2
    off = abs(hx - 0.5)          # 가로 중앙에서 얼마나 벗어났나
    return {
        # H1 — 종이가 캔버스 아래 33.6% 를 덮는다. 머리가 위에 있을수록 안 가린다.
        "H1": round(_clamp01(1 - vy / 0.55), 3),
        # H2 — 종이가 위 31.9% 를 덮는다. 머리가 아래에 있을수록 안 가린다.
        "H2": round(_clamp01((vy - 0.20) / 0.35), 3),
        # H4 — 정사각 중앙 크롭. 가운데 있을수록 온전히 들어온다.
        "H4": round(_clamp01(1 - off / 0.35), 3),
        # H5 — 세로 스트립. 한쪽에 몰릴수록 스트립에 들어온다.
        "H5": round(_clamp01(off / 0.28), 3),
        # H6 — 흐려지므로 구도를 안 탄다. 사실상 바닥선이다.
        "H6": 0.5,
    }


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
            "scores": fit_scores(p),
            "h5_imgPos": h5_pos(p),
        }
        out.append(rec)
        if not as_json:
            s = rec["scores"]
            best = max(LAYOUTS, key=lambda k: s[k])
            print(f"{p}")
            print(f"  밀리 가로 {rec['hx']} · 세로 {rec['vy']}")
            print("  " + " · ".join(f"{k} {s[k]}" for k in LAYOUTS) + f"  → 최고 {best}")
            print(f"  H5 imgPos: {rec['h5_imgPos']}")
    if as_json:
        # 한 장이면 객체, 여러 장이면 배열 — 테스트와 스킬 양쪽이 쓰기 쉽다
        flat = out[0] if len(out) == 1 else out
        if len(out) == 1:
            flat = {**out[0], **out[0]["scores"]}
        print(json.dumps(flat, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
```

- [ ] **Step 4: 테스트를 돌려 통과를 확인한다**

```bash
./scripts/measure-hook-art.test.sh
```

Expected: `✅ 전부 통과`

- [ ] **Step 5: 실제 자산 6편으로 눈으로 확인한다**

```bash
python3 scripts/measure-hook-art.py brand/assets/{sorry,picsonly,repeat,babyagain,friend,guilt}-01-hook.png
```

Expected: `h5_imgPos` 가 각각 91% · 35% · 39% · 100% · 37% · 22% 근처. 2026-08-19 목업에서 잰 값과 맞아야 한다. 크게 어긋나면 `HAIR` 마스크가 배경을 물고 있는 것이므로 채도 범위를 좁힌다.

- [ ] **Step 6: 커밋**

```bash
git add scripts/measure-hook-art.py scripts/measure-hook-art.test.sh
git commit -m "feat(cardnews): 어느 훅 안을 쓸지는 그림이 정한다 — 밀리 위치 측정 도구

H5(좌우 분할)는 밀리가 한쪽에 몰려야 스트립에 들어오고, H4(폴라로이드)는
반대로 가운데 있어야 정사각 크롭에 들어온다. 사람이 매번 눈으로 재면
편마다 흔들려서 기계로 잰다.

점수는 통과/실패가 아니다 — A9가 남긴 후보가 둘뿐이라 문턱을 두면
막힌 편이 생긴다. 항상 최고점이 뽑히므로 막히지 않는다."
```

---

### Task 2: 템플릿 — 5안 CSS + `hook_layout` 분기 + `imgPos` 가로축

`brand/templates/cardnews.html` 의 훅 블록을 5안으로 나눈다. 수치는 2026-08-19 목업에서 실측 확정한 값이라 **추측이 없다.**

**Files:**
- Modify: `brand/templates/cardnews.html` — 훅 CSS 블록(현재 `.slide.hook` 계열, 99~135행 부근) · `slideHTML()` 의 `if (s.type === "hook")` 분기(677행 부근) · SLIDES 스키마 주석(574행 부근)
- Modify: `docs/DESIGN-STANDARD.md` — §1-2 「절대 고정 — 1장」 · §6 「1장 = 그림 + 찢어 붙인 종이」

**Interfaces:**
- Consumes: 없음 (템플릿은 독립)
- Produces:
  - `slides.json` 1장의 `hook_layout` 필드 — 값은 `"H1"|"H2"|"H4"|"H5"|"H6"`. 없거나 모르는 값이면 **`H1` 로 떨어진다**(재고 18편이 필드 없이 존재한다)
  - `imgPos` 확장 문법 — `"46%"`(세로만, 현행) 또는 `"37% 44%"`(가로 세로)

- [ ] **Step 1: 스키마 주석과 폴백을 먼저 적는다**

`cardnews.html` 574행 부근의 훅 스키마 주석을 이렇게 바꾼다:

```
 *   hook     : {img, kicker?, headline, hook_layout?, imgPos?, punch?, sub?}
 *              hook_layout = "H1"|"H2"|"H4"|"H5"|"H6" (없으면 H1). 5안 규격은
 *                docs/superpowers/specs/2026-08-19-hook-layout-rotation-design.md §4
 *              🔴 H3(가운데 띠)·H7(대각 분할)은 폐기됐고 번호는 재사용하지 않는다 —
 *                 로그의 옛 줄이 다른 뜻으로 읽히면 A9 판정이 조용히 틀어진다.
 *              imgPos = "46%"(세로만) 또는 "37% 44%"(가로 세로). H5 는 가로가 필수다.
 *              punch·sub 는 데이터만 보존(렌더 안 함, 2026-08-15)
```

- [ ] **Step 2: `imgPos` 정규식을 넓힌다**

677행 부근의 현행:

```js
const pos = /^\d{1,3}%$/.test(String(s.imgPos || "")) ? s.imgPos : null;
```

를 이렇게 바꾼다. **숫자 형식 검사는 유지한다** — `esc()` 가 따옴표를 안 막아서 style 속성에 그대로 넣으면 안 된다.

```js
/* imgPos = 그 편만의 크롭 위치. "46%"(세로만) 또는 "37% 44%"(가로 세로).
 * 🔴 H5(좌우 분할)는 가로가 필수다 — 밀리가 어디 서 있는지가 편마다 다르다
 *   (실측 2026-08-19: 91% · 35% · 39% · 100% · 37% · 22%).
 * 🔴 숫자 형식 검사를 유지하는 이유: esc() 가 따옴표를 안 막아서 style 속성에
 *   그대로 넣으면 안 된다. */
const rawPos = String(s.imgPos || "").trim();
const pos = /^\d{1,3}%( \d{1,3}%)?$/.test(rawPos)
  ? (rawPos.includes(" ") ? rawPos : `center ${rawPos}`)
  : null;
```

- [ ] **Step 3: 5안 CSS 를 넣는다**

현행 `.slide.hook` 블록(99~135행 부근)을 아래로 **교체**한다. 공통 규약(배지·제목·형광)은 `.slide.hook` 에 남기고, 안별 차이만 `.slide.hook.hL-*` 에 둔다.

```css
  /* ── 1장 훅 — 레이아웃 5안 로테이션 (2026-08-19) ───────────────────
     왜 5안인가: 재고 훅 9편을 실제 프로필 그리드(3열·칸당 360px·3:4)로 재현하니
     현행 판 6칸의 매스가 픽셀 단위로 같았다. 360px 칸에서 먼저 읽히는 건
     매스와 색조지 종이 결이 아니다 — 질감만 바꿔도 그리드는 안 바뀐다.
     그래서 축을 «매스 배치»로 잡고 질감을 2차 층으로 깔았다.
     규격 원본: docs/superpowers/specs/2026-08-19-hook-layout-rotation-design.md §4 */
  .slide.hook { padding: 0; background: var(--bg-cream); }
  .slide.hook .art { position: absolute; overflow: hidden; }
  .slide.hook .art img { width: 100%; height: 100%; object-fit: cover; }
  .slide.hook .badge { display: inline-block;
                       font-family: var(--font-display); font-size: 40px; color: #fff;
                       background: var(--accent); padding: 12px 32px; border-radius: 999px;
                       box-shadow: 0 5px 14px rgba(58,42,34,.20); white-space: nowrap; }
  .slide.hook .hl { font-weight: 800; line-height: 1.34; letter-spacing: -.025em;
                    color: var(--ink-900); word-break: keep-all; }
  /* 손으로 그은 형광 — 사각 블록이 아니라 불규칙 모서리 + 미세 회전 */
  .slide.hook .hl mark { background: none; color: inherit; position: relative;
                         display: inline-block; }
  .slide.hook .hl mark::after { content: ""; position: absolute; left: -6px; right: -6px;
    bottom: 1px; height: 18px; background: #FFE68A; z-index: -1;
    border-radius: 12px 20px 14px 18px / 10px 12px 8px 14px; transform: rotate(-.6deg); }

  /* ── H1 · 하단 종이 (현행) — 수평 2분할, 아래 34% 밝음 · 찢김 ──
     🔴 실측 3계명: ①clip-path 는 자식까지 자르므로 배지를 찢긴 경계(최대 40px) 아래에 둔다
     ②그림이 종이 밑으로 63px 들어가야 한다 — 딱 맞추면 틈으로 배경색이 비쳐 직선으로 보인다
     ③진폭 36px 미만은 1080px 폭에서 직선으로 보인다 */
  .hook.hL-H1 .art { inset: 0 0 auto 0; height: 960px; }
  .hook.hL-H1 .art img { object-position: center 46%; }
  .hook.hL-H1 .lift { position: absolute; left: 0; right: 0; bottom: 0; height: 453px;
                      box-shadow: 0 -10px 30px rgba(58,42,34,.16); z-index: 1; }
  .hook.hL-H1 .paper { position: absolute; left: 0; right: 0; bottom: 0; height: 453px;
    background: #FBF8F1; z-index: 2; padding: 84px 84px 0;
    clip-path: polygon(0 40px, 12% 10px, 23% 34px, 34% 6px, 46% 30px, 57% 4px,
                       68% 32px, 79% 8px, 89% 30px, 100% 12px, 100% 100%, 0 100%); }
  .hook.hL-H1 .badge { margin-bottom: 30px; }
  .hook.hL-H1 .hl { font-size: 72px; }

  /* ── H2 · 상단 종이 — H1 의 상하 반전. 제목이 먼저 읽히는 유일한 안 · 테이프 ── */
  .hook.hL-H2 .art { inset: auto 0 0 0; height: 990px; }
  .hook.hL-H2 .art img { object-position: center 56%; }
  .hook.hL-H2 .lift { position: absolute; left: 0; right: 0; top: 0; height: 430px;
                      box-shadow: 0 12px 30px rgba(58,42,34,.18); z-index: 1; }
  .hook.hL-H2 .paper { position: absolute; left: 0; right: 0; top: 0; height: 430px;
    background: #FDF6DC; z-index: 2; padding: 76px 84px 0;
    clip-path: polygon(0 0, 100% 0, 100% calc(100% - 12px), 89% calc(100% - 32px),
                       79% calc(100% - 6px), 68% calc(100% - 34px), 57% calc(100% - 4px),
                       46% calc(100% - 30px), 34% calc(100% - 6px), 23% calc(100% - 36px),
                       12% calc(100% - 10px), 0 calc(100% - 40px)); }
  .hook.hL-H2 .badge { margin-bottom: 26px; }
  .hook.hL-H2 .hl { font-size: 72px; }
  /* 마스킹테이프 — 종이를 사진에 붙였다. 좌우 56px 은 그리드 크롭(34px) 안쪽이다 */
  .hook.hL-H2 .tape { position: absolute; z-index: 3; width: 236px; height: 66px;
              background: rgba(222,208,180,.90);
              border-top: 1px solid rgba(255,255,255,.55);
              border-bottom: 1px solid rgba(58,42,34,.16);
              box-shadow: 0 4px 14px rgba(58,42,34,.26); }
  .hook.hL-H2 .tape::before, .hook.hL-H2 .tape::after { content: ""; position: absolute;
    top: 0; bottom: 0; width: 12px; background: inherit;
    clip-path: polygon(0 0, 100% 6%, 20% 20%, 100% 36%, 10% 52%, 100% 68%, 25% 84%, 100% 100%, 0 100%); }
  .hook.hL-H2 .tape::before { left: -11px; transform: scaleX(-1); }
  .hook.hL-H2 .tape::after  { right: -11px; }
  .hook.hL-H2 .tape.l { left: 56px;  top: 386px; transform: rotate(-6.5deg); }
  .hook.hL-H2 .tape.r { right: 56px; top: 400px; transform: rotate(5.5deg); }

  /* ── H4 · 폴라로이드 — 전면 색면 + 정사각 액자. 배경색까지 바뀌어 그리드 대비 최대 ── */
  .hook.hL-H4 { background: var(--bg-sky); }
  .hook.hL-H4 .frame { position: absolute; top: 84px; left: 190px; width: 700px;
    background: #fff; padding: 24px 24px 58px; border-radius: 6px;
    box-shadow: 0 22px 48px rgba(58,42,34,.22); transform: rotate(-1.8deg); z-index: 2; }
  .hook.hL-H4 .frame .art { position: relative; width: 652px; height: 652px; border-radius: 2px; }
  .hook.hL-H4 .frame .art img { object-position: center 44%; }
  .hook.hL-H4 .txt { position: absolute; left: 84px; right: 84px; top: 906px; z-index: 3; }
  .hook.hL-H4 .badge { margin-bottom: 26px; }
  .hook.hL-H4 .hl { font-size: 76px; }

  /* ── H5 · 좌우 분할 — 그리드에서 유일한 세로 2분할 · 오려붙임 ──
     🔴 .art 를 «보이는 폭»으로 좁혀야 한다. 캔버스 전체로 두면 가로 넘침이 0 이라
        object-position 의 가로값이 아무 일도 안 한다(2026-08-18 이 버그를 실제로 밟았다). */
  .hook.hL-H5 .art { inset: 0 0 0 620px; }
  .hook.hL-H5 .art img { object-position: 84% 44%; }
  .hook.hL-H5 .paper { position: absolute; left: 0; top: 0; bottom: 0; width: 620px; z-index: 2;
    background: #FCF7EE; padding: 0 48px 0 80px;
    display: flex; flex-direction: column; justify-content: center;
    box-shadow: 14px 0 34px rgba(58,42,34,.18);
    /* 가위로 자른 세로 경계 — 직선이되 미세하게 흔들린다 */
    clip-path: polygon(0 0, calc(100% - 14px) 0, 100% 9%, calc(100% - 10px) 21%,
                       100% 34%, calc(100% - 16px) 47%, 100% 60%, calc(100% - 8px) 72%,
                       100% 85%, calc(100% - 13px) 100%, 0 100%); }
  .hook.hL-H5 .badge { align-self: flex-start; margin-bottom: 28px; }
  .hook.hL-H5 .hl { font-size: 56px; }

  /* ── H6 · 벨럼 — 전면 균일 + 중앙 큰 글자. 글자가 주인공이 되는 유일한 안 ── */
  .hook.hL-H6 .art { inset: 0; }
  .hook.hL-H6 .art img { object-position: center 44%;
                         filter: blur(5px) saturate(.62); transform: scale(1.06); }
  .hook.hL-H6 .vellum { position: absolute; inset: 0; z-index: 2;
                        background: rgba(251,248,241,.80); }
  .hook.hL-H6 .txt { position: absolute; left: 56px; right: 56px; top: 50%;
                     transform: translateY(-50%); z-index: 3; text-align: center; }
  .hook.hL-H6 .badge { margin-bottom: 38px; }
  .hook.hL-H6 .hl { font-size: 86px; }
```

- [ ] **Step 4: 렌더 분기를 넣는다**

677행 부근의 `if (s.type === "hook") { ... }` 블록을 아래로 교체한다.

```js
  if (s.type === "hook") {
    /* 브랜드마크는 여전히 없다 — 첫 장에 로고가 보이면 광고 신호로 읽혀 그 자리에서 넘긴다.
     * punch·sub 는 렌더하지 않는다. 데이터는 안 지운다(P7). */
    const HOOK_LAYOUTS = ["H1", "H2", "H4", "H5", "H6"];
    /* 🔴 모르는 값·빈 값은 H1 로 떨어진다 — 재고 18편이 이 필드 없이 존재한다.
     *    폐기된 H3·H7 이 로그에 남아 있어도 여기서 H1 로 읽힌다. */
    const L = HOOK_LAYOUTS.includes(s.hook_layout) ? s.hook_layout : "H1";
    cls += ` hL-${L}`;

    const rawPos = String(s.imgPos || "").trim();
    const pos = /^\d{1,3}%( \d{1,3}%)?$/.test(rawPos)
      ? (rawPos.includes(" ") ? rawPos : `center ${rawPos}`)
      : null;
    const IMG = `<img src="${esc(s.img)}" alt=""${pos ? ` style="object-position: ${pos}"` : ""}>`;
    const HEAD = `${s.kicker ? `<div class="badge">${esc(s.kicker)}</div>` : ""}
        <div class="hl">${fmt(s.headline)}</div>`;

    if (L === "H4") {
      inner = `<div class="frame"><div class="art">${IMG}</div></div>
        <div class="txt">${HEAD}</div>`;
    } else if (L === "H6") {
      inner = `<div class="art">${IMG}</div>
        <div class="vellum"></div>
        <div class="txt">${HEAD}</div>`;
    } else if (L === "H5") {
      /* 🔴 H5 만 소스 줄바꿈을 버리고 흘린다. 강제 개행 뒤에 자동 접힘이 겹치면
       *    「아이」 같은 한 낱말이 혼자 떨어진다(2026-08-18 실측). 흘리면 균형 있게 앉는다.
       *    그래서 cardnews-writer 는 아무것도 안 바꾼다 — 계약은 12자×2줄 그대로다. */
      inner = `<div class="art">${IMG}</div>
        <div class="paper">${s.kicker ? `<div class="badge">${esc(s.kicker)}</div>` : ""}
          <div class="hl">${fmt(String(s.headline || "").replace(/\n/g, " "))}</div></div>`;
    } else {
      /* H1 · H2 — 찢어 붙인 종이. lift 는 clip-path 에 box-shadow 가 안 먹어서 따로 깐다 */
      inner = `<div class="art">${IMG}</div>
        <div class="lift"></div>
        <div class="paper">${HEAD}</div>
        ${L === "H2" ? `<div class="tape l"></div><div class="tape r"></div>` : ""}`;
    }
  } else if (s.type === "quote") {
```

🔴 `cls` 는 이 블록보다 위(668행 부근)에서 `let cls = ...` 로 선언돼 있다. `const` 로 바뀌어 있으면 `let` 으로 되돌린다 — 안 그러면 `cls +=` 가 조용히 죽는다.

- [ ] **Step 5: 5안을 실제로 렌더해 눈으로 본다**

임시 폴더에 5장짜리 시험 편을 만들어 굽는다. **고정 이름을 안 쓴다** — 다른 세션이 동시에 렌더 중일 수 있다.

```bash
D="$(mktemp -d)/hooktest" && mkdir -p "$D"
python3 - "$D" <<'PY'
import json, sys
d = sys.argv[1]
base = {"type":"hook","img":"/assets/sorry-01-hook.png","kicker":"4~8세 부모님께",
        "headline":"사과 안 하겠다는 아이\n어떻게 해야 하죠?"}
slides = []
for L in ("H1","H2","H4","H5","H6"):
    s = dict(base, hook_layout=L)
    if L == "H5":
        s["imgPos"] = "91% 44%"
    slides.append(s)
json.dump(slides, open(f"{d}/slides.json","w",encoding="utf-8"), ensure_ascii=False, indent=1)
PY
./scripts/rerender-cardnews.sh "$D" --no-apply
echo "→ $D/slide-0.png ~ slide-4.png"
```

Expected: 5장이 나오고 매스가 서로 다르다 — 아래종이 / 위종이 / 폴라로이드 / 세로분할 / 벨럼.

🔴 `check-slides.py` 가 장수·타입 리듬으로 실패할 것이다. **이 단계에서는 무시한다** — 시험용 5장짜리는 정상 편이 아니다. `rerender-cardnews.sh` 는 텍스트 검사 실패와 무관하게 렌더한다.

- [ ] **Step 6: 픽셀 게이트를 통과하는지 본다**

```bash
python3 scripts/check-render.py "$D"
```

Expected: **R6(안전영역) 실패가 없어야 한다.** R3(장수)·R5(배경 중복)는 시험 편이라 뜰 수 있고 무시한다. R6 이 뜨면 글자가 좌우 34px 크롭 밖으로 나간 것이므로 해당 안의 `padding` 을 키운다.

- [ ] **Step 7: `DESIGN-STANDARD.md` 를 갱신한다**

§1-2 「절대 고정」 표의 **1장** 행과 **1장 글자 크기**·**1장 2슬롯 계약** 행을 이렇게 바꾼다:

```markdown
| **1장** | 🔴 **5안 로테이션** (2026-08-19) — H1 하단 종이 · H2 상단 종이 · H4 폴라로이드 · H5 좌우 분할 · H6 벨럼. 규격은 [훅 레이아웃 스펙](superpowers/specs/2026-08-19-hook-layout-rotation-design.md) §4 가 권위. ~~그림 960px + 찢어 붙인 종이 453px 고정~~은 9그리드에서 6칸이 픽셀 단위로 같아 폐기 |
| **1장 타겟 배지** | 「4~8세 부모님께」 — Jua 40px 흰 글씨 + 코랄 알약. **5안 전부 동일**(브랜드 앵커) |
| **1장 글자 크기** | 안별로 다르다 — H1·H2 72px · H4 76px · H5 56px · H6 86px. **카피 계약은 안 바뀐다**(각 줄 ≤12자·2줄) |
```

§6 의 「🔴 1장 = 그림 + 찢어 붙인 종이」 절 제목 아래에 한 줄을 더한다:

```markdown
> 🔴 **2026-08-19 — 이 절은 이제 H1 한 안의 규격이다.** 나머지 넷은
> [훅 레이아웃 스펙](superpowers/specs/2026-08-19-hook-layout-rotation-design.md) §4.
> 아래 실측 3계명은 H1·H2 에 그대로 유효하다(H2 는 상하 반전).
```

- [ ] **Step 8: 커밋**

```bash
git add brand/templates/cardnews.html docs/DESIGN-STANDARD.md
git commit -m "feat(cardnews): 훅 1장을 5안으로 나눈다 — 매스가 바뀌어야 그리드가 바뀐다

hook_layout 으로 분기한다. 없거나 모르는 값은 H1으로 떨어진다 —
재고 18편이 이 필드 없이 존재한다.

H5는 .art 를 보이는 폭(460px)으로 좁혔다. 캔버스 전체로 두면 가로
넘침이 0이라 object-position 의 가로값이 아무 일도 안 한다.
imgPos 도 가로축을 받게 넓혔다.

H5만 소스 줄바꿈을 버리고 흘린다 — 강제 개행 뒤에 자동 접힘이 겹치면
한 낱말이 혼자 떨어진다."
```

---

### Task 3: `check-slides.py` — 규칙 A9 + 로그 기록

최근 3편에 쓴 `hook_layout` 을 배제한다. A7·A8 과 **같은 기계**를 쓴다.

**Files:**
- Modify: `scripts/check-slides.py` — `hook_signature()`(123행 부근) · `check_history()` 의 A7·A8 블록 뒤(250행 부근) · `check()` 의 호출부(437행 부근) · `main()` 의 `--append-log` 기록부
- Modify: `scripts/check-slides.test.sh` — A9 케이스 추가

**Interfaces:**
- Consumes: Task 2 의 `hook_layout` 필드
- Produces:
  - `hook_signature(slides) -> (hook_type, hook_ending, hook_layout)` — 🔴 **반환값이 2개에서 3개로 는다.** 호출부 두 곳(`check()` 437행 · `main()` append 블록)을 같이 고쳐야 한다
  - `data/log.jsonl` 각 줄에 `hook_layout` 필드

- [ ] **Step 1: 실패하는 테스트를 쓴다**

`scripts/check-slides.test.sh` 의 마지막 테스트 블록 뒤, `[ "$FAIL" = "0" ]` 줄 **앞에** 넣는다.

```bash
echo "▸ A9 훅 레이아웃 — 최근 3편에 쓴 안은 못 쓴다"
mk a9
python3 - "$TMP/a9" <<'PY'
import json, sys
d = sys.argv[1]
sl = json.load(open(f"{d}/slides.json", encoding="utf-8"))
sl[0]["hook_layout"] = "H4"
json.dump(sl, open(f"{d}/slides.json", "w", encoding="utf-8"), ensure_ascii=False)
PY
# 최근 3편이 H4·H2·H5 인 로그를 만든다 — H4 가 창 안에 있다
cat > "$TMP/a9log.jsonl" <<'LOG'
{"date":"2026-08-01","recipe":"R1","palette":"P1","casting":"엄마","hook_layout":"H4"}
{"date":"2026-08-02","recipe":"R2","palette":"P2","casting":"아빠","hook_layout":"H2"}
{"date":"2026-08-03","recipe":"R3","palette":"P3","casting":"엄마","hook_layout":"H5"}
LOG
out="$(python3 scripts/check-slides.py "$TMP/a9" --log "$TMP/a9log.jsonl" 2>&1)"
t "최근 3편에 있는 안이면 실패" "$out" 'A9 훅 레이아웃'

# 창 밖으로 밀어내면 통과해야 한다
cat > "$TMP/a9log2.jsonl" <<'LOG'
{"date":"2026-08-01","recipe":"R1","palette":"P1","casting":"엄마","hook_layout":"H4"}
{"date":"2026-08-02","recipe":"R2","palette":"P2","casting":"아빠","hook_layout":"H2"}
{"date":"2026-08-03","recipe":"R3","palette":"P3","casting":"엄마","hook_layout":"H5"}
{"date":"2026-08-04","recipe":"R4","palette":"P4","casting":"아빠","hook_layout":"H6"}
LOG
out="$(python3 scripts/check-slides.py "$TMP/a9" --log "$TMP/a9log2.jsonl" 2>&1)"
t "창(3편) 밖으로 나가면 통과" "$out" '^((?!A9 훅 레이아웃).)*$|검수'

echo "▸ A9 — 로그에 hook_layout 이 없으면 건너뛴다 (재고 18편 대응)"
cat > "$TMP/a9log3.jsonl" <<'LOG'
{"date":"2026-08-01","recipe":"R1","palette":"P1","casting":"엄마"}
{"date":"2026-08-02","recipe":"R2","palette":"P2","casting":"아빠"}
LOG
out="$(python3 scripts/check-slides.py "$TMP/a9" --log "$TMP/a9log3.jsonl" 2>&1)"
t "옛 줄만 있으면 A9 를 안 건다" \
  "$(echo "$out" | grep -c 'A9 훅 레이아웃')" '^0$'

echo "▸ A9 — 폐기 번호는 유효값이 아니다"
python3 - "$TMP/a9" <<'PY'
import json, sys
d = sys.argv[1]
sl = json.load(open(f"{d}/slides.json", encoding="utf-8"))
sl[0]["hook_layout"] = "H3"
json.dump(sl, open(f"{d}/slides.json", "w", encoding="utf-8"), ensure_ascii=False)
PY
out="$(python3 scripts/check-slides.py "$TMP/a9" --log "$TMP/a9log3.jsonl" 2>&1)"
t "폐기된 H3 를 쓰면 실패" "$out" 'A9 훅 레이아웃.*(폐기|유효)'
```

- [ ] **Step 2: 테스트를 돌려 실패를 확인한다**

```bash
./scripts/check-slides.test.sh
```

Expected: `✗ 최근 3편에 있는 안이면 실패` 를 포함해 A9 케이스들이 실패

- [ ] **Step 3: `hook_signature()` 가 레이아웃도 내게 한다**

`scripts/check-slides.py` 123행 부근. 반환값을 3개로 늘리고 docstring 을 고친다.

```python
def hook_signature(slides):
    """훅의 (유형, 마지막 줄 끝 2글자, 레이아웃)을 뽑는다 — 규칙 A7·A8·A9 와 로그 기록용.

    끝 2글자는 **종결 어미의 근사치**다. 형태소 분석기가 없어서 쓰는 대용이고,
    실측(2026-08-16)에서 잡으려던 것 — 재고 11편이 전부 `…셨죠` 로 끝난 것 — 은 이걸로 잡힌다.
    완벽하진 않다는 사실은 `docs/HOOKS.md` §5 에 적어뒀다.

    레이아웃(2026-08-19 추가)은 **워딩 유형과 다른 축이다.** 묶지 않는다 —
    묶으면 SCORECARD T2(거울형 vs 선언형) 판정이 오염된다(스펙 §7).
    """
    if not slides:
        return None, None, None
    h = slides[0]
    if h.get("type") not in ("hook", "cover"):
        return None, None, None
    ht = str(h.get("hook_type", "")).strip() or None
    hl = str(h.get("hook_layout", "")).strip() or None
    raw = str(h.get("headline") or h.get("title") or "")
    lines = [l.strip() for l in raw.split("\n") if l.strip()]
    if not lines:
        return ht, None, hl
    tail = re.sub(r'[^\w가-힣]+$', "", lines[-1])
    return ht, (tail[-2:] if len(tail) >= 2 else None), hl
```

- [ ] **Step 4: 상수와 A9 규칙을 넣는다**

`HOOK_N = 2` 바로 아래(파일 상단 상수 구역이 아니라 `check_history()` 안, A7 블록에 붙여)에 상수를 두고, A8 블록 **뒤**에 A9 를 넣는다.

```python
        # ── A9 훅 레이아웃 (2026-08-19 신설 — 훅 레이아웃 스펙 §5-1) ──
        #   실측: 재고 훅 9편을 실제 프로필 그리드(3열·칸당 360px·3:4)로 재현하니
        #   현행 판 6칸의 매스가 픽셀 단위로 같았다. 종이색도 하나로 고정이라 색조까지 같다.
        #   🔴 창을 3편으로 잡는다 — 5안이므로 3편을 빼도 후보가 2개 남는다.
        #      A7(훅 유형)이 2편인 건 3극뿐이라 3편 창이면 남는 게 0이 되기 때문이고,
        #      여기는 안이 5개라 그 문제가 없다.
        #   🔴 순수 난수를 쓰지 않는다 — 난수는 연속 중복을 낸다.
        LAYOUT_N = 3
        LAYOUTS_OK = ("H1", "H2", "H4", "H5", "H6")     # H3·H7 폐기. 번호는 재사용하지 않는다
        if hook_layout:
            if hook_layout not in LAYOUTS_OK:
                fails.append(
                    f"A9 훅 레이아웃: «{hook_layout}» 은 유효한 안이 아닙니다 "
                    f"(H3·H7 은 폐기됐고 번호는 재사용하지 않습니다). "
                    f"쓸 수 있는 값: {', '.join(LAYOUTS_OK)}")
            else:
                prev_layouts = [e.get("hook_layout") for e in log[-LAYOUT_N:]
                                if e.get("hook_layout")]
                if hook_layout in prev_layouts:
                    left = [x for x in LAYOUTS_OK if x not in prev_layouts]
                    fails.append(
                        f"A9 훅 레이아웃: «{hook_layout}» 이 최근 {LAYOUT_N}편 {prev_layouts} 에 "
                        f"이미 있음 — 남은 후보 {left} 중에서 고를 것. "
                        f"어느 쪽이 그림에 맞는지는 "
                        f"`python3 scripts/measure-hook-art.py <훅 그림>` 이 점수로 알려줍니다")
```

🔴 `check_history()` 의 시그니처에 `hook_layout=None` 을 더한다:

```python
def check_history(meta, log, hook_type=None, hook_end=None, kind="", hook_layout=None):
```

- [ ] **Step 5: 호출부 두 곳을 고친다**

`check()` 안(437행 부근):

```python
        _ht, _he, _hl = hook_signature(slides)
        _hist_f, _hist_w = check_history(meta_obj, load_log(log_path), _ht, _he, kind, _hl)
```

`main()` 의 `--append-log` 블록:

```python
            try:
                _sl = json.load(open(os.path.join(a.folder, "slides.json"), encoding="utf-8"))
                _ht, _he, _hl = hook_signature(_sl)
                if _ht:
                    record["hook_type"] = _ht
                if _he:
                    record["hook_ending"] = _he
                if _hl:
                    record["hook_layout"] = _hl
            except (OSError, ValueError):
                pass
```

- [ ] **Step 6: 테스트를 돌려 통과를 확인한다**

```bash
./scripts/check-slides.test.sh
```

Expected: `✅ 전부 통과`. 🔴 **A9 케이스만 보지 말고 전체가 통과하는지 본다** — `hook_signature()` 의 반환값을 2개에서 3개로 늘렸으므로 기존 A7·A8 테스트가 같이 깨질 수 있다.

- [ ] **Step 7: 실제 재고 한 편으로 회귀를 확인한다**

```bash
python3 scripts/check-slides.py output/approved/2026-08-18-사과안하겠다는아이
```

Expected: A9 가 **안 뜬다**(그 편에 `hook_layout` 이 없으므로). 다른 규칙의 판정은 이 작업 전과 같아야 한다.

- [ ] **Step 8: 커밋**

```bash
git add scripts/check-slides.py scripts/check-slides.test.sh
git commit -m "feat(cardnews): 규칙 A9 — 최근 3편에 쓴 훅 레이아웃은 다시 안 쓴다

A7·A8과 같은 기계(data/log.jsonl + check_history)를 쓴다.
창을 3편으로 잡은 이유: 5안이라 3편을 빼도 후보가 2개 남는다.
A7이 2편인 건 3극뿐이라 3편이면 남는 게 0이 되기 때문이고 여기는 그 문제가 없다.

hook_signature() 반환값이 2개에서 3개로 늘어 호출부 두 곳을 같이 고쳤다.
로그에 hook_layout이 없는 옛 줄(재고 18편)에서는 A9를 건너뛴다."
```

---

### Task 4: 스킬·에이전트 — 레이아웃 선택 단계를 심는다

레이아웃은 **그림 생성 후**에 고른다. 카피 계약이 안 바뀌는 게 확인돼서 「레이아웃이 카피보다 앞」 제약이 사라졌다(스펙 §9).

**Files:**
- Modify: `.claude/skills/make-cardnews/SKILL.md` — 장면 그림 생성 단계 뒤에 선택 단계 삽입
- Modify: `.claude/agents/cardnews-designer.md` — 훅 렌더 절차

**Interfaces:**
- Consumes: Task 1 의 `measure-hook-art.py`, Task 3 의 A9
- Produces: 없음 (문서)

- [ ] **Step 1: 현행 단계 구성을 읽는다**

```bash
grep -n "Phase\|단계" .claude/skills/make-cardnews/SKILL.md | head -30
grep -n "hook\|1장\|훅" .claude/agents/cardnews-designer.md | head -20
```

읽고 **훅 그림이 생성되는 단계 번호**를 확인한다. 아래 Step 2 는 그 바로 뒤에 넣는다.

- [ ] **Step 2: 선택 단계를 넣는다**

`.claude/skills/make-cardnews/SKILL.md` 의 훅 그림 생성 단계 **바로 뒤**에:

```markdown
### 훅 레이아웃 고르기 (2026-08-19 신설)

훅 그림이 나온 **뒤에** 고른다. 어느 안이 맞는지가 그림에 달렸기 때문이다 —
H5(좌우 분할)는 밀리가 한쪽에 몰려야 스트립에 들어오고, H4(폴라로이드)는 반대로
가운데 있어야 정사각 크롭에 들어온다.

1. **후보를 좁힌다** — `data/log.jsonl` 의 최근 3편에 쓴 안을 뺀다(규칙 A9). 5안 중 2개가 남는다.
2. **점수를 잰다**:
   ```bash
   python3 scripts/measure-hook-art.py brand/assets/<슬러그>-01-hook.png
   ```
3. **남은 후보 중 최고점**을 `slides.json` 1장의 `hook_layout` 에 적는다.
4. **H5 를 고르면 `imgPos` 도 같이 적는다** — 출력의 `H5 imgPos:` 값을
   `"91% 44%"` 꼴로(가로는 측정값, 세로는 44%).

🔴 **점수는 «어느 안이 덜 나쁜가»만 말한다.** 렌더한 뒤 1장을 눈으로 보고,
아니다 싶으면 다른 후보로 바꾼다 — A9 만 안 어기면 된다.

🔴 **`hook_type`(거울형·선언형·거울-선언 복합형)과 묶지 않는다.** 다른 축이다.
묶으면 `docs/SCORECARD.md` T2 판정이 오염된다.
```

`.claude/agents/cardnews-designer.md` 의 훅 렌더 항목에 한 줄:

```markdown
- **1장은 `hook_layout` 으로 갈린다** (H1·H2·H4·H5·H6). 값이 없으면 H1 으로 렌더된다.
  규격은 [훅 레이아웃 스펙](../../docs/superpowers/specs/2026-08-19-hook-layout-rotation-design.md) §4.
  H5 는 `imgPos` 에 **가로값이 필수**다 — 없으면 밀리가 종이에 가린다.
```

- [ ] **Step 3: 문서가 실제 값과 맞는지 대조한다**

```bash
grep -n "H1\|H2\|H4\|H5\|H6" .claude/skills/make-cardnews/SKILL.md .claude/agents/cardnews-designer.md
python3 scripts/measure-hook-art.py brand/assets/sorry-01-hook.png
```

Expected: 스킬이 시키는 명령이 실제로 돌고, 안 이름이 Task 2 의 `HOOK_LAYOUTS` 와 정확히 같다(H3·H7 이 없어야 한다).

- [ ] **Step 4: 커밋**

```bash
git add .claude/skills/make-cardnews/SKILL.md .claude/agents/cardnews-designer.md
git commit -m "docs(cardnews): 훅 레이아웃은 그림을 보고 고른다 — 선택 단계 신설

그림 생성 뒤에 고른다. 카피 계약이 5안 전부를 통과하는 게 확인돼서
«레이아웃이 카피보다 앞»이라는 제약이 없어졌다.

A9로 후보를 좁히고 measure-hook-art.py 점수로 최고점을 고른다.
hook_type과는 묶지 않는다 — SCORECARD T2가 오염된다."
```

---

### Task 5: `check-render.py` — 로그와 렌더가 맞는지

🔴 **이 태스크 전에 옆 세션에 알린다.** 릴스 세션이 같은 파일에서 R11-11 을 작업 중이다(2026-08-18 확인). 그쪽은 R11-* 블록 안에서만 작업하고 상단 상수 블록은 안 건드리기로 했다.

**Files:**
- Modify: `scripts/check-render.py` — 카드뉴스 규칙 구역(R1~R6 뒤)

**Interfaces:**
- Consumes: Task 2 의 `hook_layout`, Task 3 의 로그 기록
- Produces: 규칙 **R7** — `slides.json` 의 `hook_layout` 과 로그 마지막 줄이 어긋나면 실패

- [ ] **Step 1: 옆 세션에 알린다**

```
ListAgents → 릴스 세션에 SendMessage:
「check-render.py 카드뉴스 구역에 R7(훅 레이아웃 일치)을 넣습니다.
 R11-* 블록과 상단 상수는 안 건드립니다. 지금 그 파일 잡고 계시면 알려주세요.」
```

응답을 받고 나서 Step 2 로 간다. **응답 없이 진행하지 않는다.**

- [ ] **Step 2: 실패하는 테스트를 쓴다**

`scripts/check-render.test.sh` 가 있으면 거기에, 없으면 수동 검증으로 대체한다:

```bash
ls scripts/check-render.test.sh 2>/dev/null || echo "테스트 파일 없음 — 수동 검증으로 간다"
```

- [ ] **Step 3: R7 을 넣는다**

`check-render.py` 의 카드뉴스 규칙 함수 안, R6 뒤에:

```python
    # 7. 훅 레이아웃 일치 (2026-08-19 신설 — 훅 레이아웃 스펙 §8)
    #   왜 있나: slides.json 을 고쳤는데 재렌더를 안 하면 로그와 그림이 어긋난다.
    #   A9(check-slides.py)는 «다음 편이 다른 안을 쓰는가»를 보고, 여기는
    #   «이 편의 로그와 실제 렌더가 같은 안인가»를 본다 — 축이 다르다.
    #   🔴 픽셀로 안을 알아내지는 않는다. 그건 매스 서명이 필요해 과투자다.
    #      여기서는 «필드가 있는데 렌더가 없다/오래됐다»만 잡는다.
    hook = slides[0] if slides else {}
    hl = str(hook.get("hook_layout", "")).strip()
    if hl:
        if hl not in ("H1", "H2", "H4", "H5", "H6"):
            fails.append(f"R7 훅 레이아웃: «{hl}» 은 유효한 안이 아니다 (H3·H7 폐기)")
        else:
            p0 = os.path.join(folder, "slides-0.png")
            p0 = p0 if os.path.exists(p0) else os.path.join(folder, "slide-0.png")
            sj = os.path.join(folder, "slides.json")
            if os.path.exists(p0) and os.path.exists(sj) \
                    and os.path.getmtime(p0) < os.path.getmtime(sj):
                fails.append(
                    f"R7 훅 레이아웃: slides.json 이 slide-0.png 보다 새롭다 — "
                    f"«{hl}» 로 바꾸고 재렌더를 안 했을 수 있다. "
                    f"`./scripts/rerender-cardnews.sh {folder} --only=0`")
        # H5 는 가로 crop 이 없으면 밀리가 종이에 가린다
        if hl == "H5" and " " not in str(hook.get("imgPos", "")):
            fails.append(
                "R7 훅 레이아웃: H5 인데 imgPos 에 가로값이 없다 — 밀리가 종이에 가린다. "
                "`python3 scripts/measure-hook-art.py <훅 그림>` 의 H5 imgPos 값을 쓸 것")
```

- [ ] **Step 4: 실제 편으로 확인한다**

Task 2 Step 5 에서 만든 시험 편으로:

```bash
python3 scripts/check-render.py "$D"
touch "$D/slides.json" && python3 scripts/check-render.py "$D"
```

Expected: 첫 번째는 R7 이 안 뜨고, `touch` 뒤에는 **R7(slides.json 이 더 새롭다)이 뜬다.**

- [ ] **Step 5: 커밋**

```bash
git add scripts/check-render.py
git commit -m "feat(cardnews): 규칙 R7 — 훅 레이아웃을 바꾸고 재렌더를 안 하면 잡는다

A9는 «다음 편이 다른 안을 쓰는가»를 보고, R7은 «이 편의 선언과 실제
렌더가 같은가»를 본다. 축이 다르다.

픽셀로 안을 알아내지는 않는다 — 매스 서명이 필요해 과투자다.
slides.json이 slide-0.png보다 새로우면 재렌더 누락으로 본다.
H5인데 imgPos에 가로값이 없는 것도 여기서 잡는다."
```

---

### Task 6: 재고 18편 재렌더 → 텔레그램 전송

사용자 지시(2026-08-19): 「이미 만든 편들은 다시 만들어서 텔레그램으로 사진만 보내라」.

**Files:**
- Modify: 각 편의 `output/**/slides.json` — 1장에 `hook_layout`(+ H5 면 `imgPos`)
- 실행: `scripts/rerender-cardnews.sh` · `scripts/send-telegram.sh`

**Interfaces:**
- Consumes: Task 1~5 전부
- Produces: 재고 편들의 새 `slide-0.png`

- [ ] **Step 1: 대상 편을 센다**

```bash
for d in output/approved/*/ output/drafts/*/ output/held/*/ output/_archive/*/; do
  [ -f "$d/slides.json" ] || continue
  t=$(python3 -c "import json,sys;s=json.load(open(sys.argv[1]+'/slides.json',encoding='utf-8'));print(s[0].get('type'))" "$d" 2>/dev/null)
  [ "$t" = "hook" ] && echo "$d"
done | tee /tmp/hook-editions-$$.txt | wc -l
```

Expected: 18 근처. `type` 이 `cover` 인 옛 편은 빠진다 — **cover 는 이번 5안 대상이 아니다.**

- [ ] **Step 2: 편마다 안을 배정한다**

🔴 **A9(최근 3편 배제)를 지키면서** 배정한다. 순서는 파일의 `date` 순이다.

```bash
python3 - < /tmp/hook-editions-$$.txt <<'PY'
import json, subprocess, sys, os
LAYOUTS = ["H1", "H2", "H4", "H5", "H6"]
recent = []          # 최근 3편에 쓴 안
for line in sys.stdin:
    d = line.strip().rstrip("/")
    if not d:
        continue
    sj = f"{d}/slides.json"
    sl = json.load(open(sj, encoding="utf-8"))
    img = sl[0].get("img", "")
    local = os.path.join("brand", img.lstrip("/")) if img.startswith("/") else img
    cand = [L for L in LAYOUTS if L not in recent[-3:]]
    if os.path.exists(local):
        out = subprocess.run(["python3", "scripts/measure-hook-art.py", local, "--json"],
                             capture_output=True, text=True)
        rec = json.loads(out.stdout)
        pick = max(cand, key=lambda L: rec["scores"][L])
        if pick == "H5":
            sl[0]["imgPos"] = f"{rec['h5_imgPos']} 44%"
    else:
        pick = cand[0]
        print(f"  ⚠️  그림 없음 {local} — {pick} 로 둔다")
    sl[0]["hook_layout"] = pick
    json.dump(sl, open(sj, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    recent.append(pick)
    print(f"{os.path.basename(d):<40} {pick}")
PY
```

Expected: 18줄이 찍히고 **같은 안이 3편 연속으로 안 나온다.**

- [ ] **Step 3: 1장만 재렌더한다**

전장을 굽지 않는다 — 2~8장은 안 바뀌었다. `--only=0` 이 그것만 굽는다.

```bash
while read -r d; do
  [ -n "$d" ] || continue
  echo "▸ $d"
  ./scripts/rerender-cardnews.sh "$d" --no-apply --only=0
done < /tmp/hook-editions-$$.txt
```

🔴 **동시에 여러 개 돌리지 않는다.** `rerender-cardnews.sh` 는 `$$` 로 작업본·포트·프로파일을 가르지만, 18개를 한꺼번에 띄우면 Chrome 이 메모리로 죽는다. 한 편씩 순서대로 돈다(편당 ≈30초, 총 ≈10분).

- [ ] **Step 4: 전수로 눈으로 본다**

```bash
python3 - < /tmp/hook-editions-$$.txt <<'PY'
from PIL import Image
import sys, os
paths = [l.strip().rstrip("/") + "/slide-0.png" for l in sys.stdin if l.strip()]
paths = [p for p in paths if os.path.exists(p)]
CW, CH, GAP = 360, 450, 6
cols = 5
rows = (len(paths) + cols - 1) // cols
sheet = Image.new("RGB", (CW*cols + GAP*(cols-1), CH*rows + GAP*(rows-1)), (245, 243, 240))
for i, p in enumerate(paths):
    im = Image.open(p).convert("RGB").resize((CW, CH), Image.LANCZOS)
    sheet.paste(im, ((i % cols)*(CW+GAP), (i // cols)*(CH+GAP)))
sheet.save("/tmp/hook-contact-sheet.png")
print(f"{len(paths)}장 → /tmp/hook-contact-sheet.png")
PY
```

**사람이 이걸 본다.** 확인할 것: ①밀리 얼굴이 종이에 안 가렸나 ②글자가 잘리지 않았나 ③같은 안이 연달아 나오지 않았나. 어긋난 편은 `hook_layout` 을 손으로 바꾸고 Step 3 을 그 편만 다시 돈다.

- [ ] **Step 5: 픽셀 게이트를 돌린다**

```bash
while read -r d; do
  [ -n "$d" ] || continue
  python3 scripts/check-render.py "$d" 2>&1 | grep -E "R[0-9]" && echo "  ↑ $d"
done < /tmp/hook-editions-$$.txt
```

Expected: **R6(안전영역)·R7(레이아웃) 실패가 0건.** 다른 규칙은 이 작업 전과 같아야 한다.

- [ ] **Step 6: 커밋**

```bash
git add output/approved/*/slides.json output/drafts/*/slides.json \
        output/held/*/slides.json output/_archive/*/slides.json \
        output/approved/*/slide-0.png output/drafts/*/slide-0.png \
        output/held/*/slide-0.png output/_archive/*/slide-0.png
git commit -m "feat(cardnews): 재고 훅 전편을 5안으로 다시 굽는다

1장만 다시 굽는다 — 2~8장은 안 바뀌었다.
안 배정은 A9(최근 3편 배제)를 지키면서 measure-hook-art.py 점수로 골랐다.
H5가 걸린 편은 imgPos에 가로값을 같이 넣었다."
```

🔴 **`git add -A` 를 쓰지 않는다.** 다른 세션의 미커밋 변경이 섞인다.

- [ ] **Step 7: 텔레그램으로 사진만 보낸다**

사용자 지시는 **「사진만」** 이다. 캡션·승인 패키지를 같이 보내지 않는다.

```bash
head -3 scripts/send-telegram.sh          # 인자 규약을 먼저 읽는다
```

읽은 규약대로 `slide-0.png` 18장을 보낸다. 🔴 **보내기 전에 사용자에게 «몇 장을 어느 방으로 보낼지» 한 줄로 확인받는다** — 텔레그램 전송은 되돌릴 수 없다.

- [ ] **Step 8: 마무리**

`docs/superpowers/specs/2026-08-19-hook-layout-rotation-design.md` §9 「미결」의 재고 재렌더 줄을 **완료**로 바꾸고 커밋한다.

---

## 자체 점검 결과

**스펙 커버리지** — §1(왜)→Task 2 주석 · §2(판정 화면)→Task 6 Step 4 · §3(고정/변형)→Global Constraints · §4(5안 규격)→Task 2 Step 3 · §4(카피 계약)→Task 2 Step 4 의 H5 흘림 · §5-1(A9)→Task 3 · §5-2(적합도)→Task 1 · §6-1(`hook_layout`)→Task 2·3 · §6-2(`imgPos` 가로)→Task 2 Step 2 · §6-3(로그)→Task 3 Step 5 · §7(안 하는 것)→Task 3 의 `LAYOUTS_OK` 와 Task 2 의 폴백 · §8(게이트)→Task 3·5 · §9(재고)→Task 6 · §10(순서)→태스크 순서. **빈 곳 없음.**

**타입 일관성** — `hook_signature()` 는 Task 3 에서 3-튜플로 바뀌고 호출부 두 곳을 같이 고친다(Step 5). `fit_scores()` 의 키(H1·H2·H4·H5·H6)가 Task 2 의 `HOOK_LAYOUTS`, Task 3 의 `LAYOUTS_OK`, Task 5 의 유효값 목록과 **모두 같다.** `h5_pos()` 는 `"37%"` 를 내고 Task 6 Step 2 가 `"37% 44%"` 로 조립한다.

**미리 알려진 함정** — Task 2 Step 4 의 `cls` 가 `let` 이어야 한다(`const` 면 `+=` 가 죽는다). Task 3 Step 6 은 A9 만 보지 말고 전체 통과를 봐야 한다(반환값이 늘어 기존 테스트가 깨질 수 있다). Task 6 Step 3 은 순차 실행이다(동시 렌더는 Chrome 이 죽는다).
