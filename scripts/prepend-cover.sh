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

# 커버 0.4초 세그먼트.
# 🔴 **오디오를 무음으로 두지 않는다** (2026-08-27 · 사용자 「앞에서 좀 버벅거리는거같아서
#    소리가」). 실측: 마스터 0.0~0.5초가 −33.9dB 인데 0.5초부터 −15.9dB —
#    **18dB 계단**이다. 영상이 시작하고 0.4초 소리가 없다가 «툭» 들어오니 앱에서
#    자동재생될 때 끊긴 것처럼 들린다. 그런데 오디오 스트림은 있으니(무음도 스트림이다)
#    ①-3 오디오 베드 검사도, 길이·정지 검사도 아무것도 안 걸렸다.
# 👉 커버 밑에 **BGM 을 같은 레벨로 깐다.** 본편이 쓰는 시작점(`meta.bgmFrom`)의 0.4초
#    앞부터 떠서 음악이 커버→본편으로 **이어진다**. 레벨은 compose-reel 의 `LT_BGM_VOL`
#    기본값과 같은 상수를 쓴다 — 여기서 다른 값을 쓰면 경계에 또 계단이 생긴다.
#    BGM 이 없는 편은 예전처럼 무음이다(계단이 나지만 그 편은 애초에 베드가 없다).
BGV="${LT_BGM_VOL:-0.25}"
BGMF=$(python3 -c "import json,sys;print(float((json.load(open(sys.argv[1]+'/storyboard.json',encoding='utf-8')).get('meta') or {}).get('bgmFrom') or 0))" "$D")
if [ -f "$D/bgm.mp3" ]; then
  # 0.4초 앞에서 뜨되 음원 앞으로는 못 간다 — 그 경우 시작점 그 자리에서 뜬다
  BSS=$(python3 -c "print(f'{max(0.0, $BGMF - 0.4):.2f}')")
  ffmpeg -y -v error -loop 1 -t 0.4 -i "$COVER" \
    -ss "$BSS" -t 0.4 -i "$D/bgm.mp3" \
    -vf "scale=1080:1920,setsar=1,fps=${FPS}" \
    -af "volume=${BGV},aresample=${SR}" -ac "$CH" \
    -c:v libx264 -pix_fmt yuv420p -preset medium -crf 20 -c:a aac -b:a 160k \
    -shortest "$TMP/cover-seg.mp4"
  echo "   · 커버 밑에 BGM ${BSS}초부터 0.4초 (레벨 ${BGV}) — 무음 계단을 없앤다"
else
  ffmpeg -y -v error -loop 1 -t 0.4 -i "$COVER" \
    -f lavfi -t 0.4 -i "anullsrc=r=${SR}:cl=$([ "$CH" = "1" ] && echo mono || echo stereo)" \
    -vf "scale=1080:1920,setsar=1,fps=${FPS}" \
    -c:v libx264 -pix_fmt yuv420p -preset medium -crf 20 -c:a aac -b:a 160k \
    "$TMP/cover-seg.mp4"
  echo "   🔺 bgm.mp3 가 없어 커버가 무음입니다 — 0.4초 뒤에 소리 계단이 납니다"
fi

# concat + 전체 재인코딩 — 파라미터가 같아도 copy-concat 은 경계 프레임이 깨질 수 있다
cp "$V" "$D/.reel.pre-cover.mp4"
printf "file '%s'\nfile '%s'\n" "$TMP/cover-seg.mp4" "$(cd "$(dirname "$V")" && pwd)/$(basename "$V")" > "$TMP/list.txt"
ffmpeg -y -v error -f concat -safe 0 -i "$TMP/list.txt" \
  -c:v libx264 -pix_fmt yuv420p -preset medium -crf 20 -c:a aac -b:a 160k \
  -movflags +faststart "$TMP/out.mp4"
mv "$TMP/out.mp4" "$V"
ffprobe -v error -select_streams v:0 -show_entries format=duration -of csv=p=0 "$V" \
  | awk -v s="$D" '{printf "✅ %s/reel.mp4 · %.2f초 (커버 0.4초 포함 · 원본은 .reel.pre-cover.mp4)\n", s, $1}'
