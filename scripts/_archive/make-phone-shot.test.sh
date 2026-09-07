#!/usr/bin/env bash
# make-phone-shot.sh 회귀 테스트
#
# 세 가지만 본다: ①정확한 크기 ②캡처를 안 자름 ③순백이 아님(렌더 실패 감지).
# ③이 있는 이유 — 이 레포는 템플릿 경로가 어긋나 «순백 7장»이 나간 사고가 있다.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SCRIPT="$ROOT/scripts/make-phone-shot.sh"
PASS=0; FAIL=0
ok()  { PASS=$((PASS+1)); echo "  ✅ $1"; }
bad() { FAIL=$((FAIL+1)); echo "  ❌ $1"; }

WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT

# 알록달록한 가짜 캡처(390x844 비율)를 ffmpeg 로 만든다 — 순백 감지가 의미를 가지려면 색이 있어야 한다.
ffmpeg -nostdin -y -f lavfi -i "testsrc=size=780x1688:rate=1" -frames:v 1 "$WORK/cap.png" >/dev/null 2>&1
ffmpeg -nostdin -y -f lavfi -i "testsrc=size=1600x400:rate=1"  -frames:v 1 "$WORK/wide.png" >/dev/null 2>&1

dims() { python3 -c "
import struct,sys
d=open(sys.argv[1],'rb').read(33)
print(struct.unpack('>II', d[16:24])[0], struct.unpack('>II', d[16:24])[1])
" "$1"; }

# ① 크기
bash "$SCRIPT" "$WORK/cap.png" "$WORK/out45.png" 1080 1350 bg-cream >/dev/null 2>&1
[ "$(dims "$WORK/out45.png")" = "1080 1350" ] && ok "4:5 크기 1080x1350" || bad "4:5 크기: $(dims "$WORK/out45.png" 2>/dev/null)"

bash "$SCRIPT" "$WORK/cap.png" "$WORK/out916.png" 1080 1920 bg-sky >/dev/null 2>&1
[ "$(dims "$WORK/out916.png")" = "1080 1920" ] && ok "9:16 크기 1080x1920" || bad "9:16 크기: $(dims "$WORK/out916.png" 2>/dev/null)"

# ② 크롭 금지 — 극단적으로 넓은 캡처도 통째로 들어가야 하므로 실패 없이 나와야 한다
if bash "$SCRIPT" "$WORK/wide.png" "$WORK/outw.png" 1080 1350 bg-cream >/dev/null 2>&1 \
   && [ "$(dims "$WORK/outw.png")" = "1080 1350" ]; then
  ok "가로로 긴 캡처도 자르지 않고 담는다"
else bad "가로로 긴 캡처에서 깨진다 (크롭하거나 실패)"; fi

# ③ 순백 아님 — 평균 휘도가 250 이상이면 렌더가 안 된 것이다
yavg() { ffmpeg -nostdin -i "$1" -vf "signalstats,metadata=print:key=lavfi.signalstats.YAVG" \
         -f null - 2>&1 | grep -o 'YAVG=[0-9.]*' | head -1 | cut -d= -f2; }
Y="$(yavg "$WORK/out45.png")"
awk -v y="${Y:-255}" 'BEGIN{exit !(y<250 && y>5)}' \
  && ok "렌더됨 (YAVG=$Y)" || bad "순백/순흑 — 렌더 실패 의심 (YAVG=$Y)"

# ④ 없는 캡처는 조용히 통과하면 안 된다
bash "$SCRIPT" "$WORK/nope.png" "$WORK/x.png" >/dev/null 2>&1 \
  && bad "없는 캡처인데 exit 0" || ok "없는 캡처는 exit≠0"

echo "  — 통과 $PASS · 실패 $FAIL"
[ "$FAIL" -eq 0 ]
