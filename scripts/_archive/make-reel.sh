#!/usr/bin/env bash
# Little Tale 마케팅 — 릴스 (동화책 페이지 넘김 · 1080×1920)
#
# 형식 확정 2026-08-02:
#   · 릴스 = **한 권의 짧은 동화책**. 표지 → 본문 페이지 → 뒷표지(CTA)
#   · **나레이션 없음, 자막만.** BGM은 인스타 앱에서 얹는다
#   · 전환은 페이지 넘김(slideleft) — 페이드가 아니다
#
# 사용법: ./scripts/make-reel.sh output/drafts/{슬러그}
# 필요:   {폴더}/reel.json
set -euo pipefail
DIR="${1:?폴더 경로가 필요합니다}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; cd "$ROOT"
SLUG="$(basename "$DIR")"
SRC="$DIR/reel.json"
[ -f "$SRC" ] || { echo "❌ reel.json 없음: $SRC"; exit 1; }

CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
VDIR="$DIR/vertical"; mkdir -p "$VDIR"
PORT=4599

N="$(python3 -c "
import json
d=json.load(open('$SRC'))
print(len(d['cuts'] if isinstance(d,dict) else d))")"
echo "▶ $SLUG · ${N}페이지 동화책 릴스"

# ── 1) 페이지 렌더 ───────────────────────────────────────────
cp brand/templates/reel.html brand/_reelview.html
cp "$SRC" brand/_reel.json
pgrep -f "http.server $PORT" >/dev/null || ( cd brand && python3 -m http.server $PORT >/tmp/lt-reel-srv.log 2>&1 & )
for t in 1 2 3 4 5; do curl -s -o /dev/null "http://localhost:$PORT/tokens.css" && break; done

pkill -f "lt-reel-p" 2>/dev/null || true
CHUNK=2; idx=0
while [ $idx -lt "$N" ]; do
  rest=$((N - idx)); take=$CHUNK; [ $rest -lt $CHUNK ] && take=$rest
  H=$((1920*take)); PROFILE="/tmp/lt-reel-p$idx"; rm -rf "$PROFILE"
  CPNG="$VDIR/_chunk-$idx.png"
  # headless Chrome은 스크린샷 후에도 종료하지 않는다 → alarm으로 끊고 `|| true`(set -e 보호)
  perl -e 'alarm 30; exec @ARGV' "$CHROME" --headless=new --no-sandbox --disable-gpu \
    --no-first-run --no-default-browser-check --disable-extensions --hide-scrollbars \
    --disable-component-update --disable-background-networking \
    --force-device-scale-factor=1 --window-size=1080,$H --user-data-dir="$PROFILE" \
    --virtual-time-budget=6000 --screenshot="$CPNG" \
    "http://localhost:$PORT/_reelview.html?from=$idx&take=$take" >/dev/null 2>&1 || true
  [ -f "$CPNG" ] || { echo "  ✗ 청크 $idx 렌더 실패"; exit 1; }
  for k in $(seq 0 $((take-1))); do
    ffmpeg -y -i "$CPNG" -vf "crop=1080:1920:0:$((1920*k))" "$VDIR/v-$((idx+k))-0.png" >/dev/null 2>&1
  done
  rm -f "$CPNG"; rm -rf "$PROFILE"
  echo "  ✓ $((idx+take))/${N}페이지"
  idx=$((idx+take))
done
rm -f brand/_reelview.html brand/_reel.json

# ── 2) 합성 (페이지 넘김) ────────────────────────────────────
echo "▶ 영상 합성 (페이지 넘김)"
ARGS=()
while IFS= read -r -d '' a; do ARGS+=("$a"); done < <(python3 scripts/_compose_reel.py "$DIR")
ffmpeg -y "${ARGS[@]}" >/tmp/lt-ffmpeg.log 2>&1 \
  || { echo "❌ ffmpeg 실패"; tail -8 /tmp/lt-ffmpeg.log; exit 1; }

LEN="$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$DIR/reel.mp4" | cut -d. -f1)"
echo "✅ 완성 · $DIR/reel.mp4 (${LEN}초 · $(du -h "$DIR/reel.mp4" | cut -f1))"
echo "   ⚠️ BGM은 인스타 앱에서 얹으세요 (인앱 음원이 도달에 유리)"
