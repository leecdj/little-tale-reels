#!/usr/bin/env bash
# threads-image.sh — 릴스 장면 그림 한 장을 스레드 피드용 4:5 로 만든다
#
# 왜 있나 (2026-09-03 · ADR-0262):
#   릴스 장면은 9:16(실측 768×1376)이고 스레드 피드에서 세로 공간을 제일 많이
#   차지하는 건 4:5 다. Meta 공식 스펙에는 **이미지 권장 비율이 없고**(종횡비 한계
#   10:1 · 폭 320~1440 · JPEG/PNG · 8MB · sRGB) 「9:16 권장」은 **영상 줄**이다 —
#   2026-09-03 에 그 둘을 섞어 읽고 사용자에게 틀린 규격을 말했다. 그래서 4:5 는
#   «규정»이 아니라 **피드 점유 전술**이고, 사용자가 그 전술을 택했다.
#
#   🔴 자르는 자리를 손으로 정하면 편마다 흔들린다. 그래서 한 규칙으로 고정한다:
#      **남는 세로의 35% 를 위에서 뗀다.** 근거는 실측 3안 비교(같은 날):
#        · 14%(A) → 머리 위가 휑하고 얼굴이 작다
#        · 50%(B) → 아래에서 **발가락이 걸려** 어정쩡하게 잘린다
#        · 35%(C) → 머리 위 여백이 적당하고 아래는 정강이에서 깔끔하게 끊긴다  ← 채택
#      편의 구도가 달라 어색하면 `--top` 으로 픽셀을 직접 준다. 그때도 **무엇을 잘랐는지
#      찍는다** — 사람이 눈으로 봐야 하는 자리라 조용히 지나가면 안 된다.
#
# 사용법: ./scripts/threads-image.sh <편폴더> <컷번호> [--top <px>] [--ratio 4:5|1:1]
#   예:   ./scripts/threads-image.sh output/drafts/2026-09-02-미워 0
#   산출: output/threads/<편이름>/image.png  (1080×1350)
#
# 🔴 자막이 박힌 그림은 쓰지 않는다 — `cover.png` 도, `frames/` 도, `reel.mp4` 프레임도.
#    제목 글자가 스레드 원글 첫 줄과 중복되고, 「인스타 복붙」으로 읽힌다.
#    입력은 **`scenes/cutN.png`(자막 없음)** 하나뿐이다.
set -euo pipefail

D="${1:?편 폴더 경로가 필요합니다 (예: output/drafts/2026-09-02-미워)}"
N="${2:?컷 번호가 필요합니다 (예: 0)}"
shift 2

TOP_FRAC="0.35"     # 남는 세로에서 위로 떼는 비율 (위 주석의 실측 근거)
TOP_PX=""           # --top 이 오면 이게 이긴다
RATIO="4:5"

while [ $# -gt 0 ]; do
  case "$1" in
    --top)   TOP_PX="${2:?--top 에는 픽셀 값이 필요합니다}"; shift 2 ;;
    --ratio) RATIO="${2:?--ratio 에는 4:5 또는 1:1 이 필요합니다}"; shift 2 ;;
    *) echo "❌ 모르는 인자: $1" >&2; exit 2 ;;
  esac
done

case "$RATIO" in
  4:5) MUL="1.25"; OUT_W=1080; OUT_H=1350 ;;
  1:1) MUL="1.0";  OUT_W=1080; OUT_H=1080 ;;
  *) echo "❌ --ratio 는 4:5 또는 1:1 만 됩니다 (받은 값: $RATIO)" >&2; exit 2 ;;
esac

SRC="$D/scenes/cut${N}.png"
[ -f "$SRC" ] || { echo "❌ 그림이 없습니다: $SRC"; echo "   → 이 편은 워크트리에서 태어나 장면을 잃었을 수 있습니다 (ADR-0236)."; echo "     ./scripts/return-artifacts.sh 로 되찾거나, 그림이 남은 편을 고르세요."; exit 1; }

# 🔴 자막 박힌 입력을 막는다 — 사람이 실수로 cover.png 를 scenes/ 에 넣어 두는 자리다.
case "$(basename "$SRC")" in cover*|f-cover*) echo "❌ 커버는 못 씁니다 — 제목 글자가 원글 첫 줄과 겹칩니다."; exit 1 ;; esac

read -r W H <<EOF
$(sips -g pixelWidth -g pixelHeight "$SRC" | awk '/pixelWidth/{w=$2} /pixelHeight/{h=$2} END{print w, h}')
EOF
[ -n "${W:-}" ] && [ -n "${H:-}" ] || { echo "❌ 크기를 못 읽었습니다: $SRC"; exit 1; }

CH="$(awk -v w="$W" -v m="$MUL" 'BEGIN{printf "%d", w*m}')"

if [ "$CH" -gt "$H" ]; then
  # 원본이 목표보다 납작하다 — 세로가 모자라니 가로를 줄인다(가운데 기준).
  CW="$(awk -v h="$H" -v m="$MUL" 'BEGIN{printf "%d", h/m}')"
  LEFT=$(( (W - CW) / 2 ))
  CROP="crop=${CW}:${H}:${LEFT}:0"
  echo "ℹ️  원본이 ${RATIO} 보다 납작해서 **가로**를 잘랐습니다 (좌우 각 $(( (W-CW)/2 ))px)"
else
  SLACK=$(( H - CH ))
  if [ -n "$TOP_PX" ]; then
    TOP="$TOP_PX"
  else
    TOP="$(awk -v s="$SLACK" -v f="$TOP_FRAC" 'BEGIN{printf "%d", s*f}')"
  fi
  [ "$TOP" -lt 0 ] && TOP=0
  [ "$TOP" -gt "$SLACK" ] && TOP="$SLACK"
  CROP="crop=${W}:${CH}:0:${TOP}"
  echo "ℹ️  세로 ${H} → ${CH} (위 ${TOP}px · 아래 $(( SLACK - TOP ))px 를 뗐습니다)"
fi

OUT_DIR="output/threads/$(basename "$D")"
mkdir -p "$OUT_DIR"
OUT="$OUT_DIR/image.png"

ffmpeg -loglevel error -y -i "$SRC" \
  -vf "${CROP},scale=${OUT_W}:${OUT_H}:flags=lanczos" "$OUT" </dev/null

# 공식 스펙 확인 — 넘으면 스레드가 거절한다(8MB) 또는 줄인다(폭 1440).
BYTES="$(wc -c < "$OUT" | tr -d ' ')"
if [ "$BYTES" -gt 8388608 ]; then
  echo "❌ 8MB 를 넘었습니다 ($(( BYTES / 1048576 ))MB) — 스레드가 거절합니다." >&2
  exit 1
fi

echo "✅ $OUT  (${OUT_W}×${OUT_H} · $(( BYTES / 1024 ))KB)"
if [ "$W" -lt "$OUT_W" ]; then
  echo "⚠️  원본 폭이 ${W}px 라 ${OUT_W} 로 키웠습니다 — 플랫 카툰이라 견디지만,"
  echo "    다음 편부터 장면을 1080 폭으로 구우면 이 업스케일이 사라집니다."
fi
echo "👀 **눈으로 보고 넘기세요** — 발끝이 걸렸거나 머리가 잘렸으면 --top 으로 다시 뽑습니다."
