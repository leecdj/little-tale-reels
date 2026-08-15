#!/usr/bin/env bash
# 릴스 프레임 렌더 — 1080×1920 PNG 7장.
#
#   상황(situation) → **투명 오버레이**  (클립 위에 얹는다)
#   해설(explain)   → 불투명 전체 프레임
#   CTA             → 불투명 전체 프레임
#
# 왜 세로로 쌓아 한 번에 찍고 자르는가: Chrome 을 프레임마다 띄우면 프로파일 충돌 +
# 좀비 프로세스가 쌓인다 (docs/VIDEO.md 함정 4).
#
# 사용법: ./scripts/render-reel-frames.sh output/drafts/{슬러그}
# 필요:   {폴더}/storyboard.json · {폴더}/scenes/
set -euo pipefail
DIR="${1:?폴더 경로가 필요합니다}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; cd "$ROOT"
SRC="$DIR/storyboard.json"
[ -f "$SRC" ] || { echo "❌ storyboard.json 없음: $SRC"; exit 1; }

CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
PORT=4599
OUT="$DIR/frames"; rm -rf "$OUT"; mkdir -p "$OUT"

# 프레임 목록 — **대사 한 줄에 프레임 하나**다. 이름이 곧 파일명이 된다: f-{컷}-{줄}.png
# 대사가 여러 줄인데 자막 프레임이 하나면 말이 바뀌어도 글자가 안 바뀐다.
NAMES="$(python3 -c "
import json; d=json.load(open('$SRC',encoding='utf-8'))
n=[]
for c in d['cuts']:
    vo = c.get('vo')
    lines = vo if isinstance(vo, list) else ([vo] if vo else [])
    n += [f\"{c['n']}-{i}\" for i in range(max(1, len(lines)))]
if d.get('cta'): n.append('cta')
print(' '.join(n))")"
N="$(echo "$NAMES" | wc -w | tr -d ' ')"
H=$((1920 * N))
echo "▶ 프레임 렌더 · ${N}장 (1080×${H} 한 번에 찍어 자른다)"

cp brand/templates/reel-frame.html brand/_rfview.html
cp "$SRC" brand/_sb.json
rm -rf brand/_sbscenes
[ -d "$DIR/scenes" ] && cp -R "$DIR/scenes" brand/_sbscenes || mkdir -p brand/_sbscenes
pgrep -f "http.server $PORT" >/dev/null || ( cd brand && python3 -m http.server $PORT >/tmp/lt-srv.log 2>&1 & )
for t in 1 2 3 4 5; do curl -s -o /dev/null "http://localhost:$PORT/tokens.css" && break; sleep 1; done

rm -rf /tmp/lt-rf
# 🔴 --default-background-color=00000000 이 없으면 rgb 로 저장돼 오버레이가 불투명해진다.
# Chrome 은 스크린샷 후 종료하지 않는다 → alarm + `|| true` (142가 set -e 를 죽인다).
perl -e 'alarm 90; exec @ARGV' "$CHROME" --headless=new --no-sandbox --disable-gpu \
  --no-first-run --no-default-browser-check --hide-scrollbars --disable-extensions \
  --default-background-color=00000000 \
  --force-device-scale-factor=1 --window-size=1080,$H --user-data-dir=/tmp/lt-rf \
  --virtual-time-budget=12000 --screenshot=/tmp/lt-frames.png \
  "http://localhost:$PORT/_rfview.html" >/dev/null 2>&1 || true

rm -f brand/_rfview.html brand/_sb.json; rm -rf brand/_sbscenes /tmp/lt-rf
[ -f /tmp/lt-frames.png ] || { echo "❌ 렌더 실패"; exit 1; }

PIX="$(ffprobe -v error -show_entries stream=pix_fmt -of csv=p=0 /tmp/lt-frames.png)"
[ "$PIX" = "rgba" ] || { echo "❌ 투명 실패 (pix_fmt=$PIX) — --default-background-color 확인"; exit 1; }

# 프레임 순서대로 잘라낸다. 이름은 컷 번호를 그대로 쓴다(합성이 이 이름을 찾는다).
i=0
for name in $NAMES; do
  ffmpeg -y -i /tmp/lt-frames.png -vf "crop=1080:1920:0:$(( i * 1920 ))" \
    "$OUT/f-$name.png" >/dev/null 2>&1
  i=$((i+1))
done
rm -f /tmp/lt-frames.png

echo "✅ $OUT/ · $(ls "$OUT" | wc -l | tr -d ' ')장"
ls "$OUT" | sed 's/^/   /'
