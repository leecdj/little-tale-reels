#!/usr/bin/env bash
# 스토리보드 렌더 — 영상 생성 **전에** 눈으로 승인하는 게이트.
#
# 왜 필요한가: 지금까지 삽질의 원인이 "만들고 나서 판단"이었다.
#   여기서 승인된 것만 영상으로 만든다. 이 단계 비용은 0원.
#
# 사용법: ./scripts/make-storyboard.sh output/drafts/{슬러그}
# 필요:   {폴더}/storyboard.json
set -euo pipefail
DIR="${1:?폴더 경로가 필요합니다}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; cd "$ROOT"
SRC="$DIR/storyboard.json"
[ -f "$SRC" ] || { echo "❌ storyboard.json 없음: $SRC"; exit 1; }

CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
PORT=4599

# 에셋이 실제로 있는지 먼저 본다 — 없는 카드로 렌더하면 빈 칸이 조용히 나온다
python3 - "$SRC" <<'PY'
import json, os, sys
d = json.load(open(sys.argv[1], encoding="utf-8"))
cards = os.path.join(os.path.dirname(os.path.abspath(sys.argv[0] if False else ".")), "brand", "assets", "cards")
need = [d["meta"]["teacher"]] + [c["card"] for c in d["cuts"] if c.get("card")]
if d.get("cta", {}).get("card"):
    need.append(d["cta"]["card"])
missing = [n for n in need if not os.path.exists(os.path.join("brand", "assets", "cards", n))]
if missing:
    print("❌ 없는 에셋:"); [print("   -", m) for m in missing]; sys.exit(1)
secs = sum(c["sec"] for c in d["cuts"]) + d.get("cta", {}).get("sec", 0)
vids = sum(1 for c in d["cuts"] if c["kind"] == "situation")
print(f"✓ 에셋 {len(need)}개 확인 · {secs}초 · 영상 생성 {vids}컷")
if not (34 <= secs <= 42):
    print(f"⚠️ 길이 {secs}초 — REEL-PSYCHOLOGY 권장 34~42초를 벗어남")
PY

cp brand/templates/storyboard.html brand/_sbview.html
cp "$SRC" brand/_sb.json
# 생성한 장면 이미지는 output/ 아래에 있는데 서버 루트는 brand/ 다 → 렌더 동안만 복사한다
rm -rf brand/_sbscenes
[ -d "$DIR/scenes" ] && cp -R "$DIR/scenes" brand/_sbscenes || mkdir -p brand/_sbscenes
pgrep -f "http.server $PORT" >/dev/null || ( cd brand && python3 -m http.server $PORT >/tmp/lt-srv.log 2>&1 & )
for t in 1 2 3 4 5; do curl -s -o /dev/null "http://localhost:$PORT/tokens.css" && break; sleep 1; done

rm -rf /tmp/lt-sb
# Chrome은 스크린샷 후 종료하지 않는다 → alarm + `|| true` (142가 set -e를 죽인다)
perl -e 'alarm 60; exec @ARGV' "$CHROME" --headless=new --no-sandbox --disable-gpu \
  --no-first-run --no-default-browser-check --hide-scrollbars --disable-extensions \
  --force-device-scale-factor=1 --window-size=1560,1700 --user-data-dir=/tmp/lt-sb \
  --virtual-time-budget=10000 --screenshot="$DIR/storyboard.png" \
  "http://localhost:$PORT/_sbview.html" >/dev/null 2>&1 || true

rm -f brand/_sbview.html brand/_sb.json; rm -rf brand/_sbscenes /tmp/lt-sb
[ -f "$DIR/storyboard.png" ] || { echo "❌ 렌더 실패"; exit 1; }
echo "✅ $DIR/storyboard.png ($(du -h "$DIR/storyboard.png" | cut -f1))"
echo "   승인 후에만 영상 생성으로 넘어갑니다."
