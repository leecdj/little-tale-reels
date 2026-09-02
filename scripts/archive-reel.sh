#!/usr/bin/env bash
# 릴스 마스터를 데스크탑 보관함으로 복사한다.
#
# 사용자 지시 (2026-09-01): 「buffer에 영상을 넣은 후에는 항상 그 영상을
#   ~/Desktop/little tale 의 marketing영상 폴더에 넣도록」.
#
# 왜 별도 스크립트인가: `publish-buffer.sh` 안에 두면 **시험이 닿지 않는다** —
# 그 스크립트의 짝 시험은 전부 `--dry-run` 경로를 타고, dry-run 은 createPost 앞에서
# 끝난다. 보관은 그 뒤에 일어나므로 «한 번도 안 돌려본 코드»가 된다.
# 떼어 놓으면 시험이 걸리고, 지난 편을 손으로 보관할 때도 같은 길을 쓴다.
#
# 사용법:
#   ./scripts/archive-reel.sh output/drafts/2026-08-28-안가면안돼
#   LT_VIDEO_ARCHIVE=/tmp/보관 ./scripts/archive-reel.sh <폴더>     # 시험·다른 자리
#
# 이름 규칙은 그 폴더의 실측 관례다 — `<편이름>-<길이>초.mp4` (날짜 접두사는 뗀다).
#   실측: 또읽어줘-33.7초.mp4 · 안가면안돼-38.9초.mp4 · 배터리-18.9초.mp4
#
# 종료 코드: 0 = 복사함 · 1 = 입력 오류(폴더·mp4 없음) · 2 = 보관함이 없어서 건너뜀
# 🔴 부르는 쪽(publish-buffer.sh)은 **실패해도 예약을 되돌리지 않는다.** 큐에는 이미
#    들어갔고 그건 못 무른다 — 그래서 조용히 넘어가지 않고 소리내어 알리기만 한다.
set -euo pipefail

DIR="${1:-}"
[ -n "$DIR" ] || { echo "사용법: $0 <편폴더>" >&2; exit 1; }
[ -d "$DIR" ] || { echo "❌ 폴더가 없습니다: $DIR" >&2; exit 1; }
[ -f "$DIR/reel.mp4" ] || { echo "❌ reel.mp4 가 없습니다: $DIR" >&2; exit 1; }

ARCHIVE_DIR="${LT_VIDEO_ARCHIVE:-$HOME/Desktop/little tale/marketing영상}"
if [ ! -d "$ARCHIVE_DIR" ]; then
  echo "⚠️  보관 폴더가 없습니다 — 건너뜁니다: $ARCHIVE_DIR" >&2
  exit 2
fi

SLUG="$(basename "$DIR")"
# 날짜 접두사(2026-08-28-) 를 뗀다 — 보관함은 편 이름으로 찾는 곳이다
EP_NAME="$(printf '%s' "$SLUG" | sed -E 's/^[0-9]{4}-[0-9]{2}-[0-9]{2}-//')"

# 길이는 «잰 값»이다. 못 재면 이름에서 뺀다 — 틀린 수를 파일명에 박는 것보다 없는 게 낫다
DUR="$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$DIR/reel.mp4" 2>/dev/null \
       | awk 'NF{printf "%.1f", $1}')"
if [ -n "$DUR" ]; then
  NAME="$EP_NAME-$DUR초.mp4"
else
  echo "⚠️  길이를 못 쟀습니다 — 이름에 길이를 안 넣습니다" >&2
  NAME="$EP_NAME.mp4"
fi

cp "$DIR/reel.mp4" "$ARCHIVE_DIR/$NAME"
echo "✅ 보관함에 복사 · $NAME"
