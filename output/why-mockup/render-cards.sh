#!/usr/bin/env bash
# 카드 9장을 «폰트가 붙은 채로» 굽는다.
#
# 🔴 2026-09-21 사고 — 사장님이 「아티팩트랑 폰트가 다른 게 많은데」로 잡으셨다.
#    9장을 «동시에» 구웠더니 폰트 네트워크 요청이 경합했고, CSS 가 display=swap 이라
#    브라우저가 **폴백 폰트로 먼저 그린 뒤** 스크린샷이 찍혔다.
#    실측: 9장 중 4장(1·6·7·9)이 폴백이었다. 픽셀 차이 6~12%.
#
# 🔴 신호는 «파일 크기»였다 — 폴백 폰트는 글자가 단순해 PNG 가 20% 작아진다.
#    A6 91,820 vs 정상 117,820. 나는 이 신호를 두 번 보고 「압축 차이」로 넘겼다.
#
# 그래서 이 스크립트는 둘을 한다:
#   ① --virtual-time-budget 으로 네트워크가 끝날 때까지 가상시간을 돌린다
#   ② 3장씩 나눠 굽는다 (동시 9개면 그래도 경합한다)
#   ③ 굽고 나서 «같은 장을 한 번 더» 구워 픽셀로 대조한다 (--verify)
#
# 사용법:
#   ./render-cards.sh f A            # f1~f9.html → v2/A1~A9.png
#   ./render-cards.sh g B --verify   # 굽고 나서 전수 대조까지
set -euo pipefail

PREFIX="${1:?접두어가 필요합니다 (f | g)}"
OUT="${2:?출력 접두어가 필요합니다 (A | B)}"
VERIFY="${3:-}"

HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
V2="$HERE/v2"
# 🔴 _resolve-chrome.sh 를 source 하면 안 된다 — 안에 exit 가 있어 «부모까지» 끝난다.
#    2026-09-21 에 이 스크립트가 크롬 경로 한 줄만 찍고 조용히 죽었다(exit 0).
CH="$(bash -c ". '$ROOT/scripts/_resolve-chrome.sh' >/dev/null 2>&1; echo \"\${CHROME:-}\"" 2>/dev/null || true)"
[ -z "$CH" ] && CH="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
[ -x "$CH" ] || { echo "🔴 크롬을 못 찾았습니다: $CH"; exit 1; }

# 🔴 크롬은 스크린샷을 «쓰고도 안 죽는다» (헤드리스 미종료 행).
#    alarm 으로만 끊으면 장당 90초를 꼬박 기다린다 — 18장이면 27분이다.
#    그래서 «파일 크기가 두 번 연속 같으면» 쓰기가 끝난 것으로 보고 끊는다.
shoot() {   # shoot <카드번호> <출력경로>
  local n="$1" dest="$2" pid last=0 cur i=0
  rm -f "$dest"
  "$CH" --headless --disable-gpu --hide-scrollbars \
    --window-size=1080,1350 --virtual-time-budget=15000 \
    --screenshot="$dest" --user-data-dir="/tmp/cr-$OUT-$$-$n" \
    "file://$V2/$PREFIX$n.html" >/dev/null 2>&1 &
  pid=$!
  while [ "$i" -lt 180 ]; do                      # 최대 90초
    cur=$(stat -f%z "$dest" 2>/dev/null || echo 0)
    if [ "$cur" -gt 1000 ] && [ "$cur" = "$last" ]; then break; fi
    last="$cur"; sleep 0.5; i=$((i+1))
  done
  kill "$pid" 2>/dev/null || true
  wait "$pid" 2>/dev/null || true
  [ -s "$dest" ]
}

echo "──── ${PREFIX}1~9 → ${OUT}1~9 (폰트 대기) ────"
for grp in "1 2 3" "4 5 6" "7 8 9"; do
  for n in $grp; do shoot "$n" "$V2/$OUT$n.png" & done
  wait
done

missing=0
for n in 1 2 3 4 5 6 7 8 9; do
  if [ -f "$V2/$OUT$n.png" ]; then
    printf '%s%s %s · ' "$OUT" "$n" "$(stat -f%z "$V2/$OUT$n.png")"
  else printf '%s%s 🔴없음 · ' "$OUT" "$n"; missing=1; fi
done
echo
[ "$missing" = 1 ] && { echo "🔴 빠진 장이 있습니다"; exit 1; }

[ "$VERIFY" != "--verify" ] && exit 0

echo "──── 전수 대조 (같은 장을 한 번 더 구워 픽셀 비교) ────"
for grp in "1 2 3" "4 5 6" "7 8 9"; do
  for n in $grp; do shoot "$n" "/tmp/vfy-$OUT$n.png" & done
  wait
done
. "$ROOT/scripts/_resolve-py.sh"
"$PY" - "$V2" "$OUT" <<'PY'
import sys, os
import numpy as np
from PIL import Image
v2, out = sys.argv[1], sys.argv[2]
bad = []
for n in range(1, 10):
    a = np.asarray(Image.open(f"{v2}/{out}{n}.png").convert("RGB"), dtype=np.int16)
    b = np.asarray(Image.open(f"/tmp/vfy-{out}{n}.png").convert("RGB"), dtype=np.int16)
    if a.shape != b.shape:
        print(f"  {n}  🔴 크기가 다릅니다"); bad.append(n); continue
    pct = 100.0 * (np.abs(a - b).max(axis=2) > 12).sum() / (a.shape[0] * a.shape[1])
    mark = "✅" if pct < 0.05 else "🔴"
    if pct >= 0.05: bad.append(n)
    print(f"  {n}  {pct:6.2f}%  {mark}")
print()
if bad:
    print("🔴 두 번 구운 결과가 다릅니다 — 폰트가 아직 안 붙었습니다:", bad)
    sys.exit(1)
print("✅ 전수 일치 — 폰트가 붙은 채로 구워졌습니다")
PY
