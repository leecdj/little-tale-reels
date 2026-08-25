#!/usr/bin/env bash
# prepend-cover.sh — 릴스 머리에 커버 0.4초를 붙인다 (그리드 썸네일용)
#
# 왜 있나 (2026-08-26 사용자 확정 「영상 머리에 커버 0.4초」):
#   프로필 그리드는 9:16 커버의 가운데 3:4 만 보여주는데, Buffer 는 커스텀 커버 이미지를
#   거절한다 — 스키마에 VideoAssetInput.thumbnailUrl 이 있어도 createPost 가
#   「social networks do not accept custom video thumbnail images」로 반려한다(실측
#   2026-08-26 · publish-buffer.sh 주석). 커버는 «영상 속 프레임»만 가능하다.
#   그래서 f-cover(제목 세로 중앙 · R11-8 그리드 1:1 안)를 머리 0.4초로 굽고,
#   publish-buffer 를 BUFFER_THUMBNAIL_MS=200(커버 한가운데)으로 부른다.
#   0.4초인 이유: 1프레임(42ms · 옛 covov)은 인스타 재인코딩이 놓친다 — 오늘 아침
#   «친구가안놀아준대» 그리드 잘림의 원인이 그것이었다. 0.4초면 오프셋 스냅이 못 놓친다.
#
# 사용법: ./scripts/prepend-cover.sh output/drafts/{슬러그} [커버.png]
#   기본 커버 = {폴더}/cover.png. 산출 = {폴더}/reel.mp4 (제자리 교체 · 원본은 .pre-cover 백업)
set -euo pipefail
D="${1:?폴더 경로가 필요합니다}"
COVER="${2:-$D/cover.png}"
V="$D/reel.mp4"
[ -f "$V" ] || { echo "❌ $V 없음"; exit 1; }
[ -f "$COVER" ] || { echo "❌ 커버 없음: $COVER"; exit 1; }

# 소스 규격을 그대로 따른다 — fps·해상도가 갈리면 concat 에서 티가 난다
FPS=$(ffprobe -v error -select_streams v:0 -show_entries stream=r_frame_rate -of csv=p=0 "$V" | awk -F/ '{printf "%d", $1/$2}')
SR=$(ffprobe -v error -select_streams a:0 -show_entries stream=sample_rate -of csv=p=0 "$V")
CH=$(ffprobe -v error -select_streams a:0 -show_entries stream=channels -of csv=p=0 "$V")
TMP="${TMPDIR:-/tmp}/lt-cover-$$"
mkdir -p "$TMP"; trap 'rm -rf "$TMP"' EXIT

# 커버 0.4초 세그먼트 (무음 오디오 — 없으면 concat 에서 음성 트랙이 어긋난다)
ffmpeg -y -v error -loop 1 -t 0.4 -i "$COVER" \
  -f lavfi -t 0.4 -i "anullsrc=r=${SR}:cl=$([ "$CH" = "1" ] && echo mono || echo stereo)" \
  -vf "scale=1080:1920,setsar=1,fps=${FPS}" \
  -c:v libx264 -pix_fmt yuv420p -preset medium -crf 20 -c:a aac -b:a 160k \
  "$TMP/cover-seg.mp4"

# concat + 전체 재인코딩 — 파라미터가 같아도 copy-concat 은 경계 프레임이 깨질 수 있다
cp "$V" "$D/.reel.pre-cover.mp4"
printf "file '%s'\nfile '%s'\n" "$TMP/cover-seg.mp4" "$(cd "$(dirname "$V")" && pwd)/$(basename "$V")" > "$TMP/list.txt"
ffmpeg -y -v error -f concat -safe 0 -i "$TMP/list.txt" \
  -c:v libx264 -pix_fmt yuv420p -preset medium -crf 20 -c:a aac -b:a 160k \
  -movflags +faststart "$TMP/out.mp4"
mv "$TMP/out.mp4" "$V"
ffprobe -v error -select_streams v:0 -show_entries format=duration -of csv=p=0 "$V" \
  | awk -v s="$D" '{printf "✅ %s/reel.mp4 · %.2f초 (커버 0.4초 포함 · 원본은 .reel.pre-cover.mp4)\n", s, $1}'
