#!/usr/bin/env bash
# ref-subtitles.sh — 화면에 박힌 자막을 «읽을 수 있는 그림»으로 편다
#
# 왜: 대사·글 톤을 이식하려면 상대가 뭐라고 썼는지 읽어야 한다. 이 환경엔 음성인식이
#     설치돼 있지 않고(2026-08-23 실측), 인스타는 자막 트랙을 안 준다. 남는 길은
#     화면에 박힌 자막뿐이다. analyze-reel.sh 의 cuts.png 는 컷당 한 장이라
#     149초 릴스에서 4줄만 나온다 — 대본을 뽑기엔 모자라서 이 스크립트가 따로 있다.
#
# 경계: 읽으려고 펴는 것이지 옮기려고 펴는 게 아니다. 원본 문장을 산출물에 그대로
#      쓰지 않는다 (ADR-0012 §2). 이식하는 건 문형 뼈대·톤·기획 각도다.
#
# 사용법:
#   ./scripts/ref-subtitles.sh <입력.mp4> [출력디렉터리]
#
# 산출:
#   subs-01.png …  1.2초 간격 프레임을 6열×4행(24칸)씩 타일. 좌상 → 우하 순서.
set -euo pipefail

INTERVAL="${INTERVAL:-1.2}"     # 초 — 자막 한 줄이 보통 1.5~3초 머문다
COLS="${COLS:-4}"
ROWS="${ROWS:-3}"
# 🔴 480 은 실측으로 정한 값이다 (2026-08-23). 270 으로 6×4 를 만들어 실제 릴스를 열어 보니
#    큰 제목만 읽히고 **대사가 안 읽혔다** — 1080 폭을 4배 줄이면 자막이 10px 남짓이 된다.
#    480(2.25배 축소)에서 «여보 나도 / 밥하고 설거지하고 / 맨날 누워있는 줄 알겠지?» 가 전부 읽혔다.
#    타일을 키운 만큼 한 장에 든 칸은 24 → 12 로 줄었다. 읽히지 않는 타일은 0장과 같다.
TILE_W="${TILE_W:-480}"
MAX_PAGES="${MAX_PAGES:-12}"    # 12칸 × 12장 = 144칸 ≈ 173초

die() { echo "❌ $*" >&2; exit 1; }

[ $# -ge 1 ] || die "사용법: $0 <입력.mp4> [출력디렉터리]"
IN="$1"
[ -f "$IN" ] || die "입력 파일이 없다: $IN"

command -v ffmpeg  >/dev/null 2>&1 || die "ffmpeg 가 없다 (brew install ffmpeg)"
command -v ffprobe >/dev/null 2>&1 || die "ffprobe 가 없다 (brew install ffmpeg)"

BASE="$(basename "${IN%.*}")"
OUT="${2:-data/inbox/ref/$BASE}"
mkdir -p "$OUT"

DUR="$(ffprobe -v error -show_entries format=duration -of default=nw=1:nk=1 "$IN")"

# 🔴 고정 이름을 쓰지 않는다 — 두 세션이 동시에 돌면 서로의 프레임을 덮는다 (CLAUDE.md §5).
WORK="$(mktemp -d "${TMPDIR:-/tmp}/lt-subs-$$-XXXXXX")"
trap 'rm -rf "$WORK"' EXIT

PER_PAGE=$(( COLS * ROWS ))

ffmpeg -hide_banner -loglevel error -i "$IN" \
       -vf "fps=1/$INTERVAL,scale=$TILE_W:-1" "$WORK/f%04d.png" -y

TOTAL="$(ls "$WORK"/f*.png 2>/dev/null | wc -l | tr -d ' ')"
[ "$TOTAL" -gt 0 ] || die "프레임을 하나도 못 뽑았다 — mp4 가 맞나: $IN"

PAGES=$(( (TOTAL + PER_PAGE - 1) / PER_PAGE ))
TRUNCATED=0
if [ "$PAGES" -gt "$MAX_PAGES" ]; then
  PAGES="$MAX_PAGES"
  TRUNCATED=1
fi

i=1
while [ "$i" -le "$PAGES" ]; do
  START=$(( (i - 1) * PER_PAGE + 1 ))
  ffmpeg -hide_banner -loglevel error \
         -start_number "$START" -i "$WORK/f%04d.png" \
         -frames:v 1 -vf "tile=${COLS}x${ROWS}" \
         "$OUT/subs-$(printf '%02d' "$i").png" -y
  i=$(( i + 1 ))
done

COVERED="$(python3 -c "print(round(min($TOTAL, $PAGES * $PER_PAGE) * $INTERVAL, 1))")"

echo "✅ $OUT/  ($PAGES page 씩 ${COLS}×${ROWS}, ${INTERVAL}초 간격, 좌상 → 우하)"
# 🔴 잘렸으면 조용히 넘어가지 않는다 — 조용한 절단은 «다 봤다»로 읽힌다.
[ "$TRUNCATED" = 1 ] && echo "⚠️  ${MAX_PAGES}페이지 상한에 걸려 뒷부분이 잘렸다. MAX_PAGES 를 올려라."
echo "covered ${COVERED}s of ${DUR%.*}s in $PAGES page(s)"
