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

# 렌더 전 계약 검사 — 규칙 본문은 `scripts/check-storyboard.py` 에 있다.
# 왜 뺐나: 셸 히어독 안 파이썬은 **테스트를 붙일 수 없었고**, 그래서 규칙이 낡아도 아무도
# 몰랐다 — 길이 34~42초는 K15로 기각된 뒤에도 게이트로 살아 있었다(2026-08-16 발견).
# 왜 렌더 **전**인가: 렌더된 뒤에 틀린 걸 알면 영상 생성까지 되돌려야 한다.
# 이 단계 비용은 0원이고, 여기서 걸리는 것은 전부 파일 한 줄 고치면 끝난다.
python3 scripts/check-storyboard.py "$DIR"

cp brand/templates/storyboard.html brand/_sbview.html
cp "$SRC" brand/_sb.json
# 생성한 장면 이미지는 output/ 아래에 있는데 서버 루트는 brand/ 다 → 렌더 동안만 복사한다
rm -rf brand/_sbscenes
[ -d "$DIR/scenes" ] && cp -R "$DIR/scenes" brand/_sbscenes || mkdir -p brand/_sbscenes
pgrep -f "http.server $PORT" >/dev/null || ( cd brand && python3 -m http.server $PORT >/tmp/lt-srv.log 2>&1 & )
for t in 1 2 3 4 5; do curl -s -o /dev/null "http://localhost:$PORT/tokens.css" && break; sleep 1; done

rm -rf /tmp/lt-sb
# 창 높이는 컷 수로 계산한다. 고정값(1860)이면 2행째 스펙란이 화면 밖으로 잘려
# 승인자가 못 본다(2026-08-07 실측). Chrome --screenshot 은 뷰포트만 찍는다.
ROWS="$(python3 -c "
import json,math
d=json.load(open('$SRC',encoding='utf-8'))
print(math.ceil((len(d['cuts'])+(1 if d.get('cta') else 0))/4))")"
WH=$(( 300 + ROWS * 1230 ))

# Chrome은 스크린샷 후 종료하지 않는다 → alarm + `|| true` (142가 set -e를 죽인다)
perl -e 'alarm 60; exec @ARGV' "$CHROME" --headless=new --no-sandbox --disable-gpu \
  --no-first-run --no-default-browser-check --hide-scrollbars --disable-extensions \
  --force-device-scale-factor=1 --window-size=1560,$WH --user-data-dir=/tmp/lt-sb \
  --virtual-time-budget=10000 --screenshot="$DIR/storyboard.png" \
  "http://localhost:$PORT/_sbview.html" >/dev/null 2>&1 || true

rm -f brand/_sbview.html brand/_sb.json; rm -rf brand/_sbscenes /tmp/lt-sb
[ -f "$DIR/storyboard.png" ] || { echo "❌ 렌더 실패"; exit 1; }
# 잘림 감지 — 맨 아래 24px가 균일한 배경이어야 전부 찍힌 것이다.
# 카드가 화면 밖에서 끊기면 그 띠에 글자·그림이 걸려 편차가 커진다.
DIM="$(ffprobe -v error -show_entries stream=width,height -of csv=p=0 "$DIR/storyboard.png")"
SPREAD="$(ffprobe -v error -f lavfi \
  -i "movie=$DIR/storyboard.png,crop=iw:24:0:ih-24,signalstats" \
  -show_entries frame_tags=lavfi.signalstats.YMIN,lavfi.signalstats.YMAX \
  -of csv=p=0 2>/dev/null | awk -F, '{print $2-$1}')"
if [ -n "$SPREAD" ] && [ "$SPREAD" -gt 12 ] 2>/dev/null; then
  echo "⚠️ 아래쪽이 잘렸을 수 있다 (하단 24px 밝기 편차 $SPREAD) — 창 높이를 키우세요"
fi
echo "   $DIM"
echo "✅ $DIR/storyboard.png ($(du -h "$DIR/storyboard.png" | cut -f1))"
echo "   승인 후에만 영상 생성으로 넘어갑니다."
