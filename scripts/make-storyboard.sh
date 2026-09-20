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

CHROME="${CHROME:-$("$(dirname "$0")/_resolve-chrome.sh")}"   # 원격 세션(리눅스)은 _resolve-chrome.sh 가 /opt/pw-browsers/chromium 을 찾는다 (2026-09-13)

# 🔴 **실행마다 고유해야 하는 것들** (2026-08-18 · 실제로 두 편이 섞여 나갔다).
# 공유 자원을 전부 고정 이름으로 잡고 있었고, 서버는 `pgrep` 으로 **이미 떠 있는 것을
# 재사용**했다. 두 세션이 동시에 렌더하면 늦게 들어온 쪽이 **상대의 _sb.json 을 읽는다** —
# 렌더가 성공하고 잘림 게이트도 통과해서 **조용히 섞인다.**
# 피해: 한 편의 착지 카드·CTA 가 다른 편 내용으로 나갔다.
#
# 겹치는 자리가 포트 하나가 아니라 넷이었다 — 하나만 고치면 나머지로 또 샌다:
#   ① 포트 4599                      ② `brand/_sbview.html`·`_sb.json`·`_sbscenes/`
#   ③ `--user-data-dir=/tmp/lt-sb`   ④ `/tmp/lt-srv.log`
# 특히 ②③ 은 실행 앞뒤로 `rm -rf` 를 해서 **남의 렌더를 도중에 날렸다.** 전부 `$$`(PID)로
# 가른다 — `render-reel-frames.sh` 와 같은 방식이다.
#
# 🔴 **순차로 돌리면 이 버그는 절대 안 보인다.** 검증은 `scripts/make-storyboard.test.sh` 가
# 두 편을 진짜로 동시에 구워서 한다.
PORT="${LT_RENDER_PORT:-$(python3 -c "
import random, socket
for _ in range(200):
    p = random.randint(4600, 4899)
    s = socket.socket()
    try:
        s.bind(('127.0.0.1', p)); s.close(); print(p); break
    except OSError:
        s.close()
else:
    raise SystemExit('빈 포트를 못 찾았습니다')")}"
RUN="_sb-$$"                       # brand/ 아래 이 실행만의 방
UDD="/tmp/lt-sb-$$"                # Chrome 프로파일
SRVPID=""
cleanup() {
  [ -n "$SRVPID" ] && kill "$SRVPID" 2>/dev/null || true
  # 내가 띄운 Chrome 만 죽인다 — 예전엔 프로파일 경로가 공유라 남의 것까지 죽였다
  pkill -f "user-data-dir=$UDD" 2>/dev/null || true
  rm -rf "$ROOT/brand/$RUN" "$UDD" "/tmp/lt-srv-$$.log"
}
trap cleanup EXIT

# 렌더 전 계약 검사 — 규칙 본문은 `scripts/check-storyboard.py` 에 있다.
# 왜 뺐나: 셸 히어독 안 파이썬은 **테스트를 붙일 수 없었고**, 그래서 규칙이 낡아도 아무도
# 몰랐다 — 길이 34~42초는 K15로 기각된 뒤에도 게이트로 살아 있었다(2026-08-16 발견).
# 왜 렌더 **전**인가: 렌더된 뒤에 틀린 걸 알면 영상 생성까지 되돌려야 한다.
# 이 단계 비용은 0원이고, 여기서 걸리는 것은 전부 파일 한 줄 고치면 끝난다.
python3 scripts/check-storyboard.py "$DIR"

# 이 실행만의 방을 brand/ 아래에 만든다 — 한 단계 깊어지므로 템플릿의 `../tokens.css` 가
# 서버 루트(brand/)의 tokens.css 로 정확히 걸린다. `./_sb.json`·`./_sbscenes/` 는 이 방 안이다.
rm -rf "brand/$RUN"; mkdir -p "brand/$RUN"
cp brand/templates/storyboard.html "brand/$RUN/_sbview.html"
cp "$SRC" "brand/$RUN/_sb.json"
# 생성한 장면 이미지는 output/ 아래에 있는데 서버 루트는 brand/ 다 → 렌더 동안만 복사한다
[ -d "$DIR/scenes" ] && cp -R "$DIR/scenes" "brand/$RUN/_sbscenes" || mkdir -p "brand/$RUN/_sbscenes"
# 엔드카드 인사 그림 — 왜는 render-reel-frames.sh 의 같은 자리(ADR-0442). 미리보기도 실물과 같아야 한다.
cp brand/assets/character/milli-wave.png "brand/$RUN/_sbscenes/_cta-wave.png" 2>/dev/null || true

# 🔴 서버를 **재사용하지 않고 직접 띄운다.** 재사용이 곧 오염 경로였다.
( cd brand && exec python3 -m http.server "$PORT" >/tmp/lt-srv-$$.log 2>&1 ) &
SRVPID=$!
for t in 1 2 3 4 5 6 7 8; do curl -s -o /dev/null "http://localhost:$PORT/tokens.css" && break; sleep 1; done

# 🔴 **철사줄** — 내가 굽는 대본을 이 서버가 정말 내주는지 확인한다.
# 포트를 고유하게 잡아도 다음에 누가 다시 공유로 되돌리면 조용히 섞인다. 그때 여기서 죽는다.
SERVED="$(curl -s "http://localhost:$PORT/$RUN/_sb.json" | python3 -c "
import json,sys
try: print((json.load(sys.stdin).get('meta') or {}).get('title') or '')
except Exception: print('<읽기 실패>')" 2>/dev/null)"
WANT="$(python3 -c "
import json;print((json.load(open('$SRC',encoding='utf-8')).get('meta') or {}).get('title') or '')")"
[ "$SERVED" = "$WANT" ] || {
  echo "❌ 서버가 다른 대본을 내주고 있다 — 남의 편이 구워질 뻔했다"
  echo "   굽으려는 것: «$WANT»"; echo "   서버가 준 것: «$SERVED»"
  echo "   → 포트($PORT)를 다른 렌더와 공유하고 있다. LT_RENDER_PORT 로 갈라 주세요"; exit 1; }

# 창 높이는 컷 수로 계산한다. 고정값(1860)이면 2행째 스펙란이 화면 밖으로 잘려
# 승인자가 못 본다(2026-08-07 실측). Chrome --screenshot 은 뷰포트만 찍는다.
# 🔴 커버(V) 카드도 한 칸이다 — 컷+CTA만 세면 칸 수가 틀린다. 그리고 행 높이 1230은
#    «평균» 추정이라, 칸이 4의 배수로 꽉 차 마지막 행까지 키 큰 컷 카드로 가득하면
#    (10컷+CTA+커버=12칸 · 2026-08-20 거짓말 재설계) 헤더 노트가 길 때 아래가 잘린다.
#    분자에 +1을 더 둬서 꽉 차는 경우에만 여유 행 하나를 준다 — 남는 흰 띠는 무해하고
#    잘림은 승인자가 컷을 못 보는 사고다.
ROWS="$(python3 -c "
import json,math
d=json.load(open('$SRC',encoding='utf-8'))
print(math.ceil((len(d['cuts'])+(1 if d.get('cta') else 0)+1+1)/4))")"
WH=$(( 300 + ROWS * 1230 ))

# 🔴 지난 렌더를 **먼저 지운다.** 안 지우면 이번 렌더가 실패해도 예전 그림이 그대로 남아
# 아래 `[ -f ]` 가 통과한다 — 승인자는 안 바뀐 그림을 새 것으로 보고 승인하게 된다.
# 🔴 **잘림을 찾으면 스스로 다시 굽는다** (2026-09-03 · ADR-0222).
#    옛 판은 잘림을 감지하고 «창 높이를 키우세요»라고 **말만 하고 잘린 그림을 내보냈다.**
#    2026-09-03 에 실제로 그렇게 나갔다 — 편에 `faceStart` 를 넣어 카드가 길어지자
#    마지막 컷의 「모션」 줄과 `cut8.png` 라벨이 하단에서 잘려 나갔는데, 스크립트는
#    ✅ 로 끝났다. 승인자가 «못 본 컷»을 승인하게 되는 자리다(행 높이 1230 은 위 주석이
#    스스로 «평균 추정»이라고 적어 둔 값이라, 언젠가 모자라는 게 설계상 정상이다).
#    👉 감지기가 이미 있었다. **자기 발견에 따라 행동하지 않았을 뿐이다.**
render_once() {
  rm -f "$DIR/storyboard.png"
  # Chrome은 스크린샷 후 종료하지 않는다 → alarm + `|| true` (142가 set -e를 죽인다)
  perl -e 'alarm 60; exec @ARGV' "$CHROME" --headless=new --no-sandbox --disable-gpu \
    --no-first-run --no-default-browser-check --hide-scrollbars --disable-extensions \
    --force-device-scale-factor=1 --window-size=1560,"$1" --user-data-dir="$UDD" \
    --virtual-time-budget=10000 --screenshot="$DIR/storyboard.png" \
    "http://localhost:$PORT/$RUN/_sbview.html" >/dev/null 2>&1 || true
  [ -f "$DIR/storyboard.png" ]
}
# 잘림 감지 — 맨 아래 24px가 균일한 배경이어야 전부 찍힌 것이다.
# 카드가 화면 밖에서 끊기면 그 띠에 글자·그림이 걸려 편차가 커진다.
bottom_spread() {
  ffprobe -v error -f lavfi \
    -i "movie=$DIR/storyboard.png,crop=iw:24:0:ih-24,signalstats" \
    -show_entries frame_tags=lavfi.signalstats.YMIN,lavfi.signalstats.YMAX \
    -of csv=p=0 2>/dev/null | awk -F, '{print $2-$1}'
}

TRY=0
while : ; do
  render_once "$WH" || { echo "❌ 렌더 실패"; exit 1; }
  SPREAD="$(bottom_spread)"
  { [ -n "$SPREAD" ] && [ "$SPREAD" -gt 12 ] 2>/dev/null; } || break
  TRY=$((TRY + 1))
  if [ "$TRY" -gt 3 ]; then
    # 🔴 네 번 키워도 안 되면 «잘린 채로 성공»이라고 말하지 않는다.
    echo "❌ 아래쪽이 계속 잘린다 (하단 24px 밝기 편차 $SPREAD · 창 높이 $WH)"
    echo "   → 카드 하나가 창보다 클 수 있습니다. brand/templates 의 행 높이를 보세요"
    exit 1
  fi
  WH=$(( WH * 7 / 5 ))          # 40%씩 키운다 — 남는 흰 띠는 무해하고 잘림은 사고다
  echo "   ↻ 아래가 잘려 창을 ${WH}px 로 키워 다시 굽습니다 (편차 $SPREAD · $TRY/3)"
done
# 정리는 trap cleanup 이 한다 (이 실행의 방·프로파일·서버만 지운다)
DIM="$(ffprobe -v error -show_entries stream=width,height -of csv=p=0 "$DIR/storyboard.png")"
echo "   $DIM"
echo "✅ $DIR/storyboard.png ($(du -h "$DIR/storyboard.png" | cut -f1))"
echo "   승인 후에만 영상 생성으로 넘어갑니다."
