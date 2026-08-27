#!/usr/bin/env bash
# 완성본의 «머리 커버»만 갈아끼운다 — 파이프라인을 다시 돌리지 않는다.
#
# 왜 이렇게 하나: 두 편은 카드뉴스 PNG 를 구운 릴스(cardnews-to-reel)라
# 다시 구우면 컷 길이·BGM·전환이 전부 다시 계산된다. 바뀌는 건 커버 한 장뿐이므로
# **마스터에서 앞 31프레임만 도려내고 새 커버로 다시 만든다.**
#
# 원본 머리 구조(두 편 동일 · 실측):
#   프레임 0~18 (0.000~0.600초)  커버 정지
#   프레임 19~30 (0.633~1.000초) 커버 → 1장 크로스페이드 0.4초
#   프레임 31~   (1.033초~)      1장부터 원본 그대로
# 새 머리도 같은 모양으로 만들어 **총 길이·이후 타임라인이 1프레임도 안 움직인다.**
#
# 사용법: ./swap-cover.sh <원본.mp4> <새커버.png> <출력.mp4>
set -euo pipefail
SRC="${1:?원본 mp4}"; COVER="${2:?새 커버 png}"; OUT="${3:?출력 mp4}"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/lt-swapcov-$$-XXXX")"
trap 'rm -rf "$WORK"' EXIT

HEAD_N=31          # 새로 만드는 프레임 수 (0~30)
XF_OFF=0.6333333   # 크로스페이드 시작 (19프레임)
XF_DUR=0.4         # 크로스페이드 길이 (12프레임)

FRAMES_BEFORE=$(ffprobe -v error -select_streams v:0 -count_frames -show_entries stream=nb_read_frames -of csv=p=0 "$SRC")
DUR_BEFORE=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$SRC")

# 1장의 «깨끗한» 첫 프레임 = 크로스페이드가 끝난 자리(프레임 31)
ffmpeg -y -v error -i "$SRC" -vf "select=eq(n\,${HEAD_N})" -vsync 0 -frames:v 1 "$WORK/slide0.png"

# 한 번만 인코딩한다 — 머리와 꼬리를 따로 굽고 붙이면 세대 손실이 두 번 쌓인다
ffmpeg -y -v error -i "$SRC" \
  -loop 1 -framerate 30 -t 2 -i "$COVER" \
  -loop 1 -framerate 30 -t 2 -i "$WORK/slide0.png" \
  -filter_complex "\
[0:v]trim=start_frame=${HEAD_N},setpts=PTS-STARTPTS[tail];\
[1:v]scale=1080:1920,setsar=1,fps=30,trim=start_frame=0:end_frame=${HEAD_N},setpts=PTS-STARTPTS[cov];\
[2:v]scale=1080:1920,setsar=1,fps=30,trim=start_frame=0:end_frame=12,setpts=PTS-STARTPTS[s0];\
[cov][s0]xfade=transition=fade:duration=${XF_DUR}:offset=${XF_OFF}[head];\
[head][tail]concat=n=2:v=1:a=0[v]" \
  -map "[v]" -map 0:a -c:a copy \
  -c:v libx264 -preset slow -crf 18 -pix_fmt yuv420p -movflags +faststart "$OUT"

FRAMES_AFTER=$(ffprobe -v error -select_streams v:0 -count_frames -show_entries stream=nb_read_frames -of csv=p=0 "$OUT")
DUR_AFTER=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$OUT")
printf '  프레임 %s → %s · 길이 %.4f → %.4f초\n' "$FRAMES_BEFORE" "$FRAMES_AFTER" "$DUR_BEFORE" "$DUR_AFTER"
[ "$FRAMES_BEFORE" = "$FRAMES_AFTER" ] || { echo "❌ 프레임 수가 달라졌다"; exit 1; }
echo "✅ $OUT"
