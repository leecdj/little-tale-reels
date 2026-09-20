#!/usr/bin/env bash
# 🔴 **연구 카드 내용이 판을 넘쳤나** (2026-09-02 신설 · K84 · CLAUDE.md §9 그 자리다).
#
# 왜 생겼나 — 실측:
#   미워 편 연구 카드를 3칸 → 5칸으로 늘렸다. `fitCards()`(brand/reel-frame.js)는 내용이
#   상자를 넘으면 20번까지 2%씩 줄이는데, **하한(k=0.60)까지 가고도 못 넣었다.**
#   그런데 그 실패를 **아무한테도 말하지 않았다** — 출처 각주(REF)가 흰 판 밖으로 나가
#   자막에 덮인 채, 렌더는 «성공»으로 끝나고 픽셀 게이트(check-render.py --reel)도 통과했다.
#   픽셀로는 못 본다: 흰 판 밖으로 새어 나간 회색 글자를 재는 자가 하나도 없다.
#   👉 그래서 **DOM 을 읽는다.** fitCards 가 못 맞추면 `data-fit-fail` 을 남기고, 여기서 죽는다.
#
# 🔴 왜 렌더러 안에 안 박고 따로 뒀나 — 처음엔 render-reel-frames.sh 안에 인라인으로
#    넣었는데 **아무 말도 안 하고 exit 142** 로 끝났고, 렌더가 5분짜리라 원인을 못 좁혔다.
#    혼자 돌릴 수 있는 파일이면 90초에 시험된다. (그리고 gate-clips 도 부를 수 있다.)
#
# 사용법: check-card-fit.sh output/drafts/{슬러그}
# 종료: 0 = 들어간다 · 1 = 넘쳤다 · 2 = 검사를 못 돌렸다(환경 문제 — 눈으로 보라)
set -uo pipefail
DIR="${1:?폴더 경로가 필요합니다}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
SRC="$DIR/storyboard.json"
[ -f "$SRC" ] || { echo "❌ $SRC 가 없습니다"; exit 2; }

# 연구 카드가 없는 편은 볼 것이 없다
grep -q '"rcard"' "$SRC" || { echo "   · 연구 카드 없음 — 넘침 검사 건너뜀"; exit 0; }

CHROME="${CHROME:-$("$(dirname "$0")/_resolve-chrome.sh")}"   # 원격 세션(리눅스)은 _resolve-chrome.sh 가 /opt/pw-browsers/chromium 을 찾는다 (2026-09-13)
[ -x "$CHROME" ] || { echo "   🔺 Chrome 이 없어 넘침 검사를 못 돌렸다"; exit 2; }

# 🔴 고정 이름은 전부 세션 충돌 지점이다 (CLAUDE.md §커밋위생 4). 포트·방·프로파일을 $$ 로 가른다.
RUN="_fit-$$"; UDD="/tmp/lt-fit-$$"; PORT="${LT_FIT_PORT:-0}"
if [ "$PORT" = "0" ]; then PORT="$(python3 -c "
import socket;s=socket.socket();s.bind(('127.0.0.1',0));print(s.getsockname()[1]);s.close()")"; fi
SRVPID=""
cleanup() { [ -n "$SRVPID" ] && kill "$SRVPID" 2>/dev/null; rm -rf "brand/$RUN" "$UDD"; }
trap cleanup EXIT

mkdir -p "brand/$RUN"
cp brand/templates/reel-frame.html "brand/$RUN/_fitview.html"
cat >> "brand/$RUN/_fitview.html" <<'FITEOF'
<script>setTimeout(function () {
  var all = document.querySelectorAll(".rcard");
  var bad = document.querySelectorAll(".rcard[data-fit-fail]");
  document.title = (bad.length ? "FITFAIL" : "FITOK") + " " + bad.length + "/" + all.length;
}, 2500);</script>
FITEOF
cp "$SRC" "brand/$RUN/_sb.json"
if [ -d "$DIR/scenes" ]; then cp -R "$DIR/scenes" "brand/$RUN/_sbscenes"; else mkdir -p "brand/$RUN/_sbscenes"; fi
# 엔드카드 인사 그림 — 왜는 render-reel-frames.sh 의 같은 자리(ADR-0442). 넘침 검사도 실물과 같은 그림을 봐야 한다.
cp brand/assets/character/milli-wave.png "brand/$RUN/_sbscenes/_cta-wave.png" 2>/dev/null || true

( cd brand && exec python3 -m http.server "$PORT" >/dev/null 2>&1 ) &
SRVPID=$!
for _t in 1 2 3 4 5 6 7 8; do curl -s -o /dev/null "http://localhost:$PORT/tokens.css" && break; sleep 1; done

N="$(python3 -c "
import json;print(len(json.load(open('$SRC',encoding='utf-8'))['cuts']) + 4)")"

# 🔴 Chrome 은 --dump-dom 뒤에도 안 죽는다(헤드리스 미종료 행) — alarm 으로 끊고 `|| true`.
#    그래서 «출력이 있었나»로 성공을 판정한다. 종료 코드로 판정하면 항상 실패로 읽힌다.
OUT="$(perl -e 'alarm 45; exec @ARGV' "$CHROME" --headless=new --no-sandbox --disable-gpu \
  --no-first-run --no-default-browser-check --hide-scrollbars --disable-extensions \
  --force-device-scale-factor=1 --window-size=1080,1920 --user-data-dir="$UDD" \
  --virtual-time-budget=12000 --dump-dom \
  "http://localhost:$PORT/$RUN/_fitview.html?from=0&count=$N" 2>/dev/null || true)"
TITLE="$(printf '%s' "$OUT" | grep -o '<title>[^<]*' | head -1 | sed 's/^<title>//')"

case "$TITLE" in
  FITOK*)
    echo "   ✓ 연구 카드가 판 안에 들어간다 — $TITLE"; exit 0 ;;
  FITFAIL*)
    echo "❌ 연구 카드 내용이 판을 넘쳤다 — $TITLE"
    echo "   fitCards 가 하한(k=0.60)까지 줄여도 못 넣었습니다. 출처(REF)가 카드 밖으로 나갑니다."
    echo "   → 판을 조이세요: brand/reel-frame.css 의 밀도 규칙(:has(.st:nth-of-type(5)))"
    echo "   → 또는 내용을 줄이세요: meta.research 의 steps·tiles·q"
    echo "   → 눈으로 볼 곳: $DIR/frames/f-<연구컷>-*.png 의 REF 줄이 흰 판 안에 있는가"
    exit 1 ;;
  *)
    echo "   🔺 넘침 검사를 못 돌렸다 (title=«$TITLE») — 연구 카드를 눈으로 보세요"; exit 2 ;;
esac
