#!/usr/bin/env bash
# 캡처 PNG 한 장 → 폰 목업 PNG (카드뉴스 4:5 · 릴스 9:16)
#
# 사용:  make-phone-shot.sh <capture.png> <out.png> [W] [H] [BG토큰]
# 예:    make-phone-shot.sh brand/assets/product/chat.png brand/assets/intro/chat-45.png 1080 1350 bg-cream
#
# 🔴 임시 경로는 $$ 로 가른다 — 두 세션이 동시에 돌면 고정 이름이 서로를 지운다
#    (CLAUDE.md 커밋 위생 4).
set -euo pipefail

SHOT="${1:?캡처 PNG 경로가 필요해요}"
OUT="${2:?출력 PNG 경로가 필요해요}"
W="${3:-1080}"; H="${4:-1350}"; BG="${5:-bg-cream}"

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TPL="$ROOT/brand/templates/phone.html"
CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"

[ -f "$SHOT" ]   || { echo "❌ 캡처가 없어요: $SHOT"; exit 1; }
[ -f "$TPL" ]    || { echo "❌ 템플릿이 없어요: $TPL"; exit 1; }
[ -x "$CHROME" ] || { echo "❌ Chrome 이 없어요: $CHROME"; exit 1; }

WORK="/tmp/lt-phone-$$"
cleanup() { rm -rf "$WORK"; }
trap cleanup EXIT
mkdir -p "$WORK"

# 캡처의 가로세로비를 읽어 프레임 비율로 넘긴다 — 프레임이 캡처를 따라가야 안 잘린다.
read -r CW CH < <(python3 -c "
import struct,sys
d=open(sys.argv[1],'rb').read(33)
w,h=struct.unpack('>II', d[16:24])
print(w,h)
" "$SHOT")
AR="$(python3 -c "print(f'{$CW}/{$CH}')")"

# 템플릿을 치환한다. 캡처는 file:// 절대경로로 건다(상대경로는 --headless 에서 자주 빈다).
SHOT_ABS="$(cd "$(dirname "$SHOT")" && pwd)/$(basename "$SHOT")"
sed -e "s|__W__|$W|g" -e "s|__H__|$H|g" -e "s|__BG__|$BG|g" \
    -e "s|__AR__|$AR|g" -e "s|__SHOT__|file://$SHOT_ABS|g" \
    "$TPL" > "$WORK/phone.html"
# tokens.css 는 템플릿이 ../tokens.css 로 찾는다 — 작업 디렉터리에 같은 구조를 만든다.
mkdir -p "$WORK/templates" && mv "$WORK/phone.html" "$WORK/templates/phone.html"
cp "$ROOT/brand/tokens.css" "$WORK/tokens.css"

mkdir -p "$(dirname "$OUT")"
# macOS 엔 timeout 이 없다. Chrome 이 캡처 후 안 죽는 경우가 있어 perl alarm 으로 감싼다.
perl -e 'alarm 40; exec @ARGV' "$CHROME" --headless=new --no-sandbox --disable-gpu \
  --hide-scrollbars --force-device-scale-factor=1 \
  --window-size="$W,$H" --user-data-dir="$WORK/profile" \
  --allow-file-access-from-files \
  --screenshot="$OUT" "file://$WORK/templates/phone.html" >/dev/null 2>&1 || true

[ -s "$OUT" ] || { echo "❌ 렌더 실패: $OUT 이 비었어요"; exit 1; }
echo "✅ $OUT (${W}x${H}, 캡처 ${CW}x${CH})"
