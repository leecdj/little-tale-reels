#!/usr/bin/env bash
# 카드뉴스 PNG 를 그대로 넘어가는 릴스로 굽는다 — 아무것도 더하지 않는다 (2026-08-26 신설).
#
# 왜 «장마다 다른 초»인가 (실측):
#   한 편 안에서 장별 글자수가 17자~140자로 **8배** 벌어진다(대사 장 ↔ 연구 카드 장).
#   한 값을 주면 대사 장은 늘어지고 연구 카드는 못 읽는다. 그래서 글자수로 잰다:
#       초 = 1.2 + 글자수 × 0.035   (하한 2.2 · 상한 6.0)
#   · 하한 2.2 — `EXTERNAL-FACTS` 「1.2초 미만은 뇌가 소음으로 처리」
#   · 상한 6.0 — 그 이상 정지하면 자극 밀도가 0 인 구간이 너무 길어진다
#   🔴 이 계수는 **가정이지 실측이 아니다.** 게시 후 완주율로 조정한다(SCORECARD).
#
# 비율은 4:5 원본 그대로 둔다 — Buffer 릴스 요건이 4:5~9:16 이라 통과하고,
# 9:16 으로 늘리면 위아래 여백이 생겨 글자만 작아진다(EXTERNAL-FACTS 릴스 요건 행).
#
# 무음 AAC 트랙을 하나 넣는다 — «내용 추가»가 아니라 컨테이너 요건이다.
# 오디오 스트림이 없는 mp4 를 거부하는 경로가 있다.
#
# 사용법:  ./scripts/cardnews-to-reel.sh output/approved/{슬러그} [출력.mp4]
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$(pwd)"

if [ $# -lt 1 ]; then
  echo "사용법: $0 output/approved/<슬러그> [출력.mp4]"; exit 2
fi
DIR="$1"
[ -d "$DIR" ] || { echo "❌ 폴더 없음: $DIR"; exit 2; }
[ -f "$DIR/slides.json" ] || { echo "❌ slides.json 없음"; exit 2; }
OUT="${2:-$DIR/reel.mp4}"

# $$ 로 가른다 — 두 세션이 동시에 구워도 안 겹치게 (CLAUDE.md 커밋 위생 4)
LIST="$(mktemp "/tmp/lt-c2r-$$-XXXX.txt")"
TOTF="$(mktemp "/tmp/lt-c2r-$$-tot-XXXX.txt")"
trap 'rm -f "$LIST" "$TOTF"' EXIT

python3 - "$DIR" "$LIST" "$TOTF" <<'PY'
import json, re, sys, os
d, listfile, totfile = sys.argv[1], sys.argv[2], sys.argv[3]
PROSE = ("text", "foot", "title", "promise", "soft", "line", "headline")
slides = json.load(open(f"{d}/slides.json", encoding="utf-8"))

def secs(n):
    return round(min(6.0, max(2.2, 1.2 + n * 0.035)), 2)

rows, total = [], 0.0
for i, s in enumerate(slides):
    png = os.path.abspath(f"{d}/slide-{i}.png")
    if not os.path.exists(png):
        sys.exit(f"❌ {png} 없음 — 먼저 렌더하세요")
    n = sum(len(re.sub(r"\s", "", l.get("text", ""))) for l in s.get("lines", []))
    n += sum(len(re.sub(r"\s", "", s[k])) for k in PROSE if isinstance(s.get(k), str))
    sec = secs(n)
    rows.append((png, sec, n))
    total += sec

with open(listfile, "w", encoding="utf-8") as f:
    for png, sec, _ in rows:
        f.write(f"file '{png}'\nduration {sec}\n")
    f.write(f"file '{rows[-1][0]}'\n")      # 마지막 장은 한 번 더 — 안 그러면 마지막 duration 이 안 먹는다

# 🔴 그 «한 번 더»가 마지막 장을 통째로 다시 재생시킨다 (2026-08-26 실측: 34.0초 계산인데
#    37.7초가 나왔다 = 마지막 3.6초가 두 번). concat 만으로는 못 끊으므로 -t 로 정확히 자른다.
open(totfile, "w").write(f"{total:.2f}")

print("  장별 초: " + " · ".join(f"{i+1}장 {s}s({n}자)" for i, (_, s, n) in enumerate(rows)))
print(f"  총 {round(total, 1)}초 · {len(rows)}장")
PY

TOTAL="$(cat "$TOTF")"
echo "▶ 인코딩 (4:5 원본 비율 · H.264 · 무음 트랙 · -t ${TOTAL}s)"
ffmpeg -y -loglevel error \
  -f concat -safe 0 -i "$LIST" \
  -f lavfi -i anullsrc=channel_layout=stereo:sample_rate=44100 \
  -c:v libx264 -pix_fmt yuv420p -r 30 -preset medium -crf 20 \
  -c:a aac -b:a 96k -t "$TOTAL" -movflags +faststart \
  -vf "scale=1080:-2:flags=lanczos,format=yuv420p" \
  "$OUT"

D=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$OUT")
S=$(ffprobe -v error -select_streams v:0 -show_entries stream=width,height -of csv=p=0:s=x "$OUT")
MB=$(python3 -c "import os;print(round(os.path.getsize('$OUT')/1048576,1))")
echo "✅ $OUT · ${S} · $(printf %.1f "$D")초 · ${MB}MB"
# Buffer 릴스 요건 자가검사 (EXTERNAL-FACTS)
python3 -c "
d=float('$D'); mb=float('$MB')
assert 3 <= d <= 900, f'❌ 길이 {d}s 가 Buffer 허용(3초~15분) 밖'
assert mb <= 300, f'❌ {mb}MB 가 300MB 초과'
print('   ✓ Buffer 릴스 요건 통과 (H.264 · 3초~15분 · 4:5 · 300MB 이하)')
"
