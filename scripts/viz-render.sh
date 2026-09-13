#!/bin/bash
# viz-render.sh — SVG → PNG (기존 headless Chrome 렌더 경로 재사용, perl alarm 타임아웃)
# 사용: bash viz-render.sh out/duration.svg [out/duration.png]
set -euo pipefail

SVG="${1:?사용법: viz-render.sh <svg> [png]}"
PNG="${2:-${SVG%.svg}.png}"
CHROME="${CHROME:-$("$(dirname "$0")/_resolve-chrome.sh")}"   # 원격 세션(리눅스)은 _resolve-chrome.sh 가 /opt/pw-browsers/chromium 을 찾는다 (2026-09-13)

# SVG의 width/height 속성에서 창 크기 추출 (2x 렌더)
read -r W H < <(python3 - "$SVG" <<'PY'
import re, sys
head = open(sys.argv[1], encoding="utf-8").read(500)
w = re.search(r'width="(\d+)"', head); h = re.search(r'height="(\d+)"', head)
print(w.group(1) if w else 1000, h.group(1) if h else 640)
PY
)

TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
cp "$SVG" "$TMP/chart.svg"
cat > "$TMP/wrap.html" <<HTML
<!doctype html><meta charset="utf-8">
<style>html,body{margin:0;padding:0}</style>
<img src="chart.svg" width="$W" height="$H">
HTML

# Chrome이 안 죽는 경우가 있어 perl alarm으로 감싼다 (기존 파이프라인과 동일 패턴)
perl -e 'alarm 60; exec @ARGV' -- \
  "$CHROME" --headless=new --disable-gpu --hide-scrollbars --force-device-scale-factor=2 \
  --window-size="$W,$H" --screenshot="$PWD/$PNG" \
  "file://$TMP/wrap.html" 2>/dev/null

echo "저장: $PNG (${W}x${H} @2x)"
