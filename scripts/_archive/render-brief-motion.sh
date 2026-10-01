#!/usr/bin/env bash
# 브리프 안내자 모션 — slides.json 한 장 → motion/<장번호>.mp4 (Chrome + ffmpeg · 크레딧 0원).
#
# 왜 있나 (2026-09-03 · 사용자 지적 「모션이 꼭 힉스필드로 해야 하는가」):
#   레퍼런스 ③④ 의 «움직이는 첫 장»을 이식하려고 처음엔 Kling(힉스필드)으로 만들었다
#   (7.5크레딧 $X). 그런데 이 레포엔 이미 같은 문제를 크레딧 0원으로 푸는 장치가
#   있었다 — `render-motion-card.sh`(TOP5 판 전용, Chrome이 CSS 애니메이션 상태를
#   프레임별로 찍고 ffmpeg 로 붙인다). 여기는 그 원리를 브리프 안내자(오리가미
#   마스코트)의 부드러운 idle 애니메이션에 맞게 다시 짠 것이다 — «몇 번째 행이
#   찼는가»(이산 상태)가 아니라 **CSS 애니메이션의 몇 ms 지점인가**(연속 시점)를
#   Web Animations API 로 고정해 스크린샷 한다.
#
#   🔴 AI 를 한 번도 안 부른다. 실측 비용 0원이라 몇 번이든 다시 돌린다.
#
# 사용법:
#   ./scripts/render-brief-motion.sh output/drafts/{슬러그} [장번호=0] [초=2.2] [fps=24]
#
# 산출:
#   {폴더}/motion/slide-{N}.mp4   — 1080×(캔버스 높이) · h264 · 무음
set -uo pipefail
cd "$(dirname "$0")/.."
ROOT="$(pwd)"
. "$ROOT/scripts/_resolve-py.sh"   # → $PY

DIR="${1:-}"
[ -z "$DIR" ] && { echo "사용법: $0 output/drafts/{슬러그} [장번호] [초] [fps]"; exit 2; }
DIR="${DIR%/}"
# 🔴 기본은 **CTA 장**이다 (2026-09-04). 예전 기본값은 `0`(표지)이었는데, 서 있는
#    결정은 「모든 카드뉴스의 CTA 장에 모션을 넣는다」(사용자 확정)라서 부르는 쪽이
#    매번 장번호를 기억해야 했다. 파일럿은 표지가 사진 판이라 안내자가 없어서 «틀리면
#    바로 터졌는데», 이 편은 표지에도 밀리가 서면서 **조용히 표지 모션이 나왔다** —
#    안 터지고 틀린 자리다(CLAUDE.md §9). 기본값이 규칙을 알아야 한다.
SLIDE="${2:-}"
SEC="${3:-2.2}"        # 🔴 CSS @keyframes guideBounce 의 duration 과 같아야 매끄럽게 루프된다
FPS="${4:-24}"
[ -f "$DIR/slides.json" ] || { echo "❌ slides.json 없음: $DIR — 먼저 build-brief.py 를 돌린다"; exit 2; }
# 🔴 slides.json 이 있는 걸 **확인한 뒤에** 고른다 — 없는 파일을 읽으면 친절한 안내
#    대신 파이썬 역추적이 뜬다.
if [ -z "$SLIDE" ]; then
  SLIDE="$("$PY" -c "
import json
sl = json.load(open('$DIR/slides.json', encoding='utf-8'))
ix = [i for i, s in enumerate(sl) if s.get('type') == 'brief-cta']
print(ix[-1] if ix else -1)
")"
  [ "$SLIDE" = "-1" ] && { echo "❌ CTA 장(brief-cta)이 없다 — 장번호를 직접 주세요: $0 $DIR <장번호>"; exit 2; }
fi
CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
[ -x "$CHROME" ] || { echo "❌ Chrome 없음: $CHROME"; exit 1; }
command -v ffmpeg >/dev/null || { echo "❌ ffmpeg 없음"; exit 1; }

# 🔴 이 장이 실제로 안내자를 그리는지 먼저 본다 — 아니면 애니메이션이 «아무것도 없는
#    자리»를 찍어 결과가 조용히 빈 영상이 된다.
GUIDE_OK="$("$PY" -c "
import json
s = json.load(open('$DIR/slides.json', encoding='utf-8'))[$SLIDE]
# 🔴 이 목록은 **렌더러가 안내자를 그리는 타입 전부**여야 한다 (2026-09-04 실측 사고).
#    처음엔 brief-cover·bridge·today 셋만 적었는데, 그 뒤 alarm·brief-cta 에도 안내자가
#    생겼다. 목록이 렌더러보다 낡으면 «있는데 없다»고 반려한다 — 실제로 CTA 모션을
#    만들려다 여기서 막혔다. cardnews.html 에서 «brief-guide"><img» 를 grep 하면 다섯이다.
print('1' if s.get('type') in ('brief-cover','alarm','bridge','today','brief-cta')
      and s.get('guide') is not False else '0')
")"
[ "$GUIDE_OK" = "1" ] || { echo "❌ ${SLIDE}장은 안내자가 없다(brief-cover·bridge·today 만 있다)"; exit 1; }

# 🔴 세션 간 오염 경로 넷(작업방·포트·프로파일·임시파일)을 전부 \$\$ 로 가른다
#    (CLAUDE.md 커밋 위생 4 — 다른 세션이 같은 이름을 쓰다 렌더가 섞인 실측 사고).
WORK_NAME="_briefmo-$$"
WORK="$ROOT/brand/_r/$WORK_NAME"
UDD="/tmp/lt-briefmo-$$"
PORT="$("$PY" -c "import socket;s=socket.socket();s.bind(('',0));print(s.getsockname()[1]);s.close()")"
FRAMES_DIR="$DIR/motion/.frames-$$"
SRVPID=""
cleanup() {
  [ -n "$SRVPID" ] && kill "$SRVPID" 2>/dev/null || true
  pkill -f "user-data-dir=$UDD" 2>/dev/null || true
  rm -rf "$WORK" "$UDD" "$FRAMES_DIR"
}
trap cleanup EXIT

echo "① 작업본"
mkdir -p "$WORK" "$FRAMES_DIR" "$DIR/motion"
"$PY" - "$ROOT" "$DIR" "$WORK" <<'PY' || exit 1
import json, re, sys
root, folder, work = sys.argv[1], sys.argv[2], sys.argv[3]
tpl = open(f"{root}/brand/templates/cardnews.html", encoding="utf-8").read()
slides = json.load(open(f"{folder}/slides.json", encoding="utf-8"))
body = "const SLIDES = " + json.dumps(slides, ensure_ascii=False, indent=2) + ";"
out, n = re.subn(r"const SLIDES = \[.*?\n\];", lambda m: body, tpl, count=1, flags=re.S)
out, m = re.subn(r'href="\.\./tokens\.css"', 'href="/tokens.css"', out, count=1)
if n != 1 or m != 1: sys.exit("❌ 템플릿 치환 실패")
open(f"{work}/render.html", "w", encoding="utf-8").write(out)
PY

CANVAS_H="$("$PY" -c "
import json
n = len(json.load(open('$DIR/slides.json', encoding='utf-8')))
print(1350)")"

echo "② 서버 (:$PORT)"
( cd "$ROOT/brand" && python3 -m http.server "$PORT" >/dev/null 2>&1 ) &
SRVPID=$!
for _ in $(seq 1 30); do
  curl -sf -m 1 "http://localhost:$PORT/_r/$WORK_NAME/render.html" >/dev/null 2>&1 && break
  sleep 0.2
done

N="$("$PY" -c "print(max(2, round($SEC * $FPS)))")"
echo "③ 프레임 $N 장 ($SEC 초 · ${FPS}fps)"
i=0
while [ "$i" -lt "$N" ]; do
  MT="$("$PY" -c "print(round($i / $FPS * 1000, 1))")"
  # 🔴 Chrome 151 은 스크린샷을 쓰고도 프로세스가 안 끝난다(레포 실측 — 파일은 2초 안에
  #    써지는데 alarm 이 30초 그대로면 매 프레임이 그만큼 걸린다). 성공 판정은 mtime 로
  #    하고(④ 빈 프레임 검사), alarm 은 «쓰기 끝날 시간 + 여유»만 준다.
  perl -e 'alarm 6; exec @ARGV' "$CHROME" --headless=new --no-sandbox --disable-gpu \
    --no-first-run --no-default-browser-check --disable-extensions --hide-scrollbars \
    --force-device-scale-factor=1 --window-size=1080,"$CANVAS_H" --user-data-dir="$UDD" \
    --virtual-time-budget=2000 \
    --screenshot="$FRAMES_DIR/f-$(printf '%04d' "$i").png" \
    "http://localhost:$PORT/_r/$WORK_NAME/render.html?only=$SLIDE&guidemotion=1&mt=$MT" \
    >/dev/null 2>&1
  i=$((i + 1))
done

N_GOT="$(ls "$FRAMES_DIR"/f-*.png 2>/dev/null | wc -l | tr -d ' ')"
[ "$N_GOT" -eq "$N" ] || { echo "❌ 프레임이 $N_GOT/$N 장만 나왔다 — 서버·작업본이 어긋났을 수 있다"; exit 1; }

# 🔴 빈 프레임 검사 — render-motion-card.sh ④ 와 같은 이유(서버가 못 준 자리는 순백/단색).
"$PY" - "$FRAMES_DIR" "$N" <<'PY' || exit 1
import sys
from PIL import Image
d, n = sys.argv[1], int(sys.argv[2])
bad = []
for k in range(n):
    im = Image.open(f"{d}/f-{k:04d}.png").convert("RGB").resize((108, 135))
    if len(set(im.getdata())) < 12:
        bad.append(k)
if bad:
    sys.exit(f"❌ 빈 프레임: {bad[:6]}{'…' if len(bad) > 6 else ''}")
print("④ 빈 프레임 없음")
PY

OUT="$DIR/motion/slide-$SLIDE.mp4"
echo "⑤ 합성 → $OUT"
ffmpeg -y -framerate "$FPS" -i "$FRAMES_DIR/f-%04d.png" \
  -vf "format=yuv420p,setsar=1" -c:v libx264 -preset medium -crf 20 \
  -movflags +faststart -an "$OUT" >/dev/null 2>&1 || { echo "❌ ffmpeg 실패"; exit 1; }

SIZE="$(du -h "$OUT" | cut -f1)"
echo "✅ $OUT ($SIZE · 무음 · ${SEC}초 루프)"
echo "   👤 Buffer 실제 게시는 아직 미검증이다 (P0) — 파일만 만든다, 자동 업로드 없음"
