#!/usr/bin/env bash
# 레퍼런스 영상에서 **요소 크기를 재는** 도구 — 눈대중을 금지하기 위한 것.
#
# 🔴 왜 생겼나 (2026-08-18 · 삽질 방지 규칙 ⑥):
# 리스트 판을 「폭 58% 왼쪽」으로 **적당히** 잡았고 「너무 작고 왼쪽에 치우쳐 있다」를 받았다.
# 레퍼런스를 재보니 **폭 85.4% 가운데 정렬**이었다.
#   재는 데 든 시간: 1분.  안 재고 만든 대본을 갈아엎은 횟수: 3번.
# 그때 매번 손으로 파이썬을 썼다 — 그러면 다음에 또 안 잰다. 명령 하나로 만든다.
#
# 🔴 이식할 때 같이 볼 것 (규칙 ⑤): 원본이 **왜** 그 크기인지.
#    레퍼런스 판이 85%인 건 그 녹화가 **피드 보기**(버튼이 영상 아래)라서다.
#    릴스 탭은 오른쪽 ~14%를 버튼 열이 덮으므로 우리 상한은 78%다.
#    **원본이 «자기 화면에서만» 성립하는 수치를 그대로 베끼면 안 된다.**
#
# 🔴 **환산의 함정** (2026-08-18 실측으로 발견 — 이 스크립트를 처음 쓰자마자 나왔다):
# 레퍼런스가 **화면 녹화**면 릴스가 화면을 다 채우지 않는다(위에 앱 헤더, 아래 캡션·탭).
# 화면 % 를 릴스 좌표로 그대로 환산하면 **판 위치가 y952 로 나오는데 실제는 y810** 이다.
#   → 그래서 `--reel y0 y1` 로 **릴스 영역이 화면의 어디인지**를 알려줘야 환산한다.
#   → 안 주면 환산을 **하지 않는다.** 틀린 숫자를 주는 것보다 안 주는 게 낫다.
# 릴스 영역 찾는 법: 세로 9:16 이므로 높이 = 화면폭 × 16/9. 위 여백은 자막 위치로 역산한다.
#
# 🔴 **또 하나의 한계:** 반투명 흰 판이 크림색 벽 위에 있으면 밝기로 못 가른다
# (실측: 판이 85% 인데 벽까지 잡혀 93% 로 나왔다). **불투명 요소**에는 정확하고
# 반투명 요소는 ±8% 를 보라. 우리 자막·제목 띠는 불투명이라 정확하다.
#
# 사용법:
#   measure-ref.sh <영상> <초>                      # 화면 % 만
#   measure-ref.sh <영상> <초> --crop y0 y1          # 세로 구간만 (자막 밴드 등)
#   measure-ref.sh <영상> <초> --reel y0 y1          # 릴스 영역을 알려주고 1080×1920 환산까지
set -euo pipefail
VID="${1:?영상 경로가 필요합니다}"
AT="${2:?초를 주세요 (예: 20)}"
Y0=""; Y1=""; R0=""; R1=""
case "${3:-}" in
  --crop) Y0="${4:?}"; Y1="${5:?}" ;;
  --reel) R0="${4:?}"; R1="${5:?}" ;;
esac

TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
ffmpeg -v error -ss "$AT" -i "$VID" -frames:v 1 "$TMP/f.png" -y
echo "▶ $(basename "$VID") @ ${AT}초"

Y0="$Y0" Y1="$Y1" R0="$R0" R1="$R1" python3 - "$TMP/f.png" <<'PY'
import os, sys
import numpy as np
from PIL import Image

a = np.array(Image.open(sys.argv[1]).convert("RGB")).astype(int)
H, W, _ = a.shape
y0 = int(os.environ.get("Y0") or 0)
y1 = int(os.environ.get("Y1") or H)
# 릴스 영역 — 없으면 환산하지 않는다 (틀린 숫자보다 없는 게 낫다)
r0 = int(os.environ.get("R0") or 0)
r1 = int(os.environ.get("R1") or 0)
reel_h = (r1 - r0) if r1 > r0 else 0
print(f"  화면 {W}×{H}" + (f" · 잘라본 구간 y{y0}~{y1}" if (y0 or y1 != H) else ""))
lum = a[:, :, :3].mean(axis=2)

# 🔴 「밝은 판」과 「어두운 판」을 둘 다 찾는다 — 레퍼런스는 흰 판이고 우리는 검은 판이다.
#    한쪽만 찾으면 「우리 것과 비교」가 안 된다.
for name, mask in (("밝은 덩어리(흰 판·흰 글자)", lum > 190),
                   ("어두운 덩어리(검은 판·검은 글자)", lum < 70)):
    sub = mask[y0:y1]
    rows = np.where(sub.mean(axis=1) > 0.30)[0]      # 그 행의 30% 이상이 해당 색 = 판
    if not len(rows):
        print(f"  {name}: 없음")
        continue
    # 연속 행 구간으로 쪼갠다 (판 여러 개를 갈라 본다)
    bands, s = [], int(rows[0])
    for i in range(1, len(rows)):
        if rows[i] - rows[i - 1] > 10:
            bands.append((s, int(rows[i - 1]))); s = int(rows[i])
    bands.append((s, int(rows[-1])))
    print(f"  {name}: {len(bands)}개")
    for b, e in bands:
        b += y0; e += y0
        cols = np.where(mask[b:e + 1].mean(axis=0) > 0.30)[0]
        if not len(cols):
            continue
        x0, x1 = int(cols.min()), int(cols.max())
        pw = (x1 - x0 + 1) / W * 100
        print(f"    y{b}~{e} ({b/H*100:.1f}~{e/H*100:.1f}%)  "
              f"x{x0}~{x1} (폭 {pw:.1f}% · 좌여백 {x0/W*100:.1f}% · 우여백 {(W-x1-1)/W*100:.1f}%)")
        if reel_h:
            print(f"      → 1080×1920 환산:  y{round((b-r0)/reel_h*1920)}~{round((e-r0)/reel_h*1920)}  "
                  f"x{round(x0/W*1080)}~{round(x1/W*1080)}  폭 {pw:.0f}%")
PY
if [ -z "$R0" ]; then
  echo "   ⚠️  환산을 안 했습니다 — 화면 녹화면 릴스가 화면을 다 채우지 않습니다."
  echo "      릴스 영역을 알려주면 환산합니다:  --reel <위 y> <아래 y>"
fi
echo "   👤 환산값을 그대로 쓰지 말고 «원본이 왜 그 크기인가»를 먼저 보라 (삽질 방지 규칙 ⑤)"
