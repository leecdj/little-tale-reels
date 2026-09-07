#!/usr/bin/env bash
# measure-hook-art.py 동작 검증 (이 저장소엔 테스트 프레임워크가 없다 — 실행 기반 검증)
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# 🔴 **numpy·PIL 을 가진 파이썬을 찾는다** (2026-08-25). 맨 `python3` 를 쓰다가
#    「ModuleNotFoundError: PIL」로 이 스위트 전체가 실패하고 있었다 — 의존성이 없는 게
#    아니라 **다른 파이썬에 있었다**(이 기계는 anaconda3). `check-render.test.sh` 는
#    이미 같은 탐색을 하고 있었는데 여기만 안 했다.
#    🔴 못 찾으면 «통과»가 아니라 **못 돌린 것**이다 — 조용히 넘기지 않고 멈춘다.
PY_IMG=""
for _c in "$(command -v python3)" ~/opt/*conda*/bin/python3 ~/*conda*/bin/python3 \
          /opt/*conda*/bin/python3 /opt/homebrew/bin/python3 /usr/local/bin/python3; do
  [ -x "$_c" ] || continue
  if "$_c" -c "import numpy, PIL" >/dev/null 2>&1; then PY_IMG="$_c"; break; fi
done
[ -n "$PY_IMG" ] || { echo "❌ numpy·PIL 을 가진 파이썬이 없다 — 테스트를 돌릴 수 없습니다"; exit 1; }

t() { # t <설명> <실제> <기대패턴>
  if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi
}

# 밀리 머리색(#D2691E 계열)의 덩어리를 지정 위치에 그린 합성 이미지를 만든다.
mkimg() { # mkimg <파일> <머리중심가로 0~1> <머리중심세로 0~1>
  "$PY_IMG" - "$1" "$2" "$3" <<'PY'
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
out="$("$PY_IMG" scripts/measure-hook-art.py "$TMP/left.png" --json)"
# 합성 원이 정확히 중앙(0.20)에 있으면 bbox 도 정확히 0.20 으로 떨어져 JSON 이
# 끝자리 0 을 버리고 "0.2" 로 찍는다(round(0.2,3) → repr "0.2"). 두 자리를 강제하는
# 패턴은 그 정확한 값을 놓친다 — "\b" 로 자리수를 안 따지고 0.15~0.25 대역만 본다.
t "왼쪽 머리의 가로 중심이 0.2 근처" "$out" '"hx": 0\.(1[5-9][0-9]*|2[0-4][0-9]*|25|2)\b'

mkimg "$TMP/right.png" 0.80 0.30
out="$("$PY_IMG" scripts/measure-hook-art.py "$TMP/right.png" --json)"
t "오른쪽 머리의 가로 중심이 0.8 근처" "$out" '"hx": 0\.(7[5-9][0-9]*|8[0-4][0-9]*|85|8)\b'

echo "▸ h5_pos — imgPos 가로값이 입력을 따라간다 (형식만이 아니라 값을 본다)"
# 손계산(900×1200, canvas_h=1350, strip=460): fill_w = 900*1350/1200 = 1012.5
#   right(hx=0.80): pos=(0.80*1012.5-230)/552.5 ≈ 1.05 → clamp → 100% 근처
#   left (hx=0.20): pos=(0.20*1012.5-230)/552.5 ≈ -0.05 → clamp →   0% 근처
# 양끝이 서로 다른 값으로 나와야 「입력과 무관하게 상수를 뱉는」 구현을 잡는다.
out="$("$PY_IMG" scripts/measure-hook-art.py "$TMP/right.png")"
t "오른쪽(cx=0.80) 은 100% 근처" "$out" 'H5 imgPos: (8[5-9]|9[0-9]|100)%'

out="$("$PY_IMG" scripts/measure-hook-art.py "$TMP/left.png")"
t "왼쪽(cx=0.20) 은 0% 근처" "$out" 'H5 imgPos: ([0-9]|1[0-5])%'

echo "▸ 머리를 못 찾으면 죽지 않는다"
"$PY_IMG" - "$TMP/blank.png" <<'PY'
import sys
from PIL import Image

path = sys.argv[1]
Image.new("RGB", (900, 1200), (210, 200, 185)).save(path)
PY
out="$("$PY_IMG" scripts/measure-hook-art.py "$TMP/blank.png" --json 2>&1)"
t "머리 없는 그림은 null 을 낸다" "$out" '"hx": null'

[ "$FAIL" = "0" ] && echo "✅ 전부 통과" || echo "❌ 실패 있음"
exit $FAIL
