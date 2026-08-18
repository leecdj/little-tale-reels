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
# 합성 원이 정확히 중앙(0.20)에 있으면 bbox 도 정확히 0.20 으로 떨어져 JSON 이
# 끝자리 0 을 버리고 "0.2" 로 찍는다(round(0.2,3) → repr "0.2"). 두 자리를 강제하는
# 패턴은 그 정확한 값을 놓친다 — "\b" 로 자리수를 안 따지고 0.15~0.25 대역만 본다.
t "왼쪽 머리의 가로 중심이 0.2 근처" "$out" '"hx": 0\.(1[5-9][0-9]*|2[0-4][0-9]*|25|2)\b'

mkimg "$TMP/right.png" 0.80 0.30
out="$(python3 scripts/measure-hook-art.py "$TMP/right.png" --json)"
t "오른쪽 머리의 가로 중심이 0.8 근처" "$out" '"hx": 0\.(7[5-9][0-9]*|8[0-4][0-9]*|85|8)\b'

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

echo "▸ h5_pos — imgPos 가로값이 입력을 따라간다 (형식만이 아니라 값을 본다)"
# 손계산(900×1200, canvas_h=1350, strip=460): fill_w = 900*1350/1200 = 1012.5
#   right(hx=0.80): pos=(0.80*1012.5-230)/552.5 ≈ 1.05 → clamp → 100% 근처
#   left (hx=0.20): pos=(0.20*1012.5-230)/552.5 ≈ -0.05 → clamp →   0% 근처
# 양끝이 서로 다른 값으로 나와야 「입력과 무관하게 상수를 뱉는」 구현을 잡는다.
out="$(python3 scripts/measure-hook-art.py "$TMP/right.png")"
t "오른쪽(cx=0.80) 은 100% 근처" "$out" 'H5 imgPos: (8[5-9]|9[0-9]|100)%'

out="$(python3 scripts/measure-hook-art.py "$TMP/left.png")"
t "왼쪽(cx=0.20) 은 0% 근처" "$out" 'H5 imgPos: ([0-9]|1[0-5])%'

echo "▸ 머리를 못 찾으면 죽지 않는다"
python3 - "$TMP/blank.png" <<'PY'
import sys
from PIL import Image

path = sys.argv[1]
Image.new("RGB", (900, 1200), (210, 200, 185)).save(path)
PY
out="$(python3 scripts/measure-hook-art.py "$TMP/blank.png" --json 2>&1)"
t "머리 없는 그림은 null 을 낸다" "$out" '"hx": null'
t "그래도 H6 점수는 나온다" "$out" '"H6": 0\.5'

[ "$FAIL" = "0" ] && echo "✅ 전부 통과" || echo "❌ 실패 있음"
exit $FAIL
