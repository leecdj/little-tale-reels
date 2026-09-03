#!/usr/bin/env bash
# 완성본의 «머리 커버»만 새 커버 PNG 로 덮는다 — 파이프라인을 다시 돌리지 않는다.
#
# 왜 생겼나 (2026-09-03 · ADR-0210 예약분 교체):
#   커버 규격이 바뀌었는데(제목 55.4%→63% · veil .52→.34) Buffer 에 이미 예약된 편들은
#   옛 커버를 진 채였다. 편 전체를 다시 구우면 **컷 길이·음성·전환이 전부 다시 계산된다** —
#   그건 사용자가 승인한 완성본이 아니다(원칙: `edit-master-not-pipeline`).
#   바뀌는 건 머리 몇 프레임뿐이므로 **그 구간만 덮는다.**
#
# 🔴 `swap-reel-cover.sh` 와 무엇이 다른가: 저건 **카드뉴스→릴스** 편의 머리를 전제한다 —
#    커버 정지 19프레임 + 커버→1장 **크로스페이드 12프레임** = 31프레임(ADR-0099 §3).
#    우리 릴스 파이프라인(`prepend-cover.sh`)의 머리는 **크로스페이드가 없는 하드컷 정지
#    구간**이라 구조가 다르다. 저걸 여기 쓰면 없는 크로스페이드를 만들어 붙인다.
#
# 🔴 **오디오를 안 건드린다** (`-c:a copy`). 커버 밑에는 전환음(또는 BGM)이 깔려 있고
#    (`prepend-cover.sh` 의 «무음 계단» 문단), 다시 인코딩하면 그 자리에 세대 손실이 는다.
#    영상만 한 번 다시 굽는다.
#
# 🔴 **사람이 손본 완성본에도 쓸 수 있다** — 실측 2026-09-03: 부부싸움 편은 사용자가
#    CapCut 에서 손질해 직접 Buffer 에 올린 판이었다. 머리 13프레임이 우리 커버 정지화면
#    그대로였고, 그 구간만 덮으니 손질은 한 프레임도 안 없어졌다(프레임 13 이후 픽셀
#    평균차 0.1~0.2 = 재인코딩 잡음). **커버를 갈려고 남의 편집을 다시 굽지 않는다.**
#
# 덮을 프레임 수를 모르면 `--measure` 로 잰다 — 커버는 정지화면이라 «첫 큰 변화»가 경계다.
#
# 사용법:
#   ./scripts/swap-head-cover.sh <원본.mp4> <새커버.png> <덮을프레임수> <출력.mp4>
#   ./scripts/swap-head-cover.sh --measure <원본.mp4>      # 머리 정지 구간이 몇 프레임인가
set -euo pipefail

if [ "${1:-}" = "--measure" ]; then
  SRC="${2:?원본 mp4}"
  WORK="$(mktemp -d "${TMPDIR:-/tmp}/lt-headmeas-$$-XXXX")"
  trap 'rm -rf "$WORK"' EXIT
  ffmpeg -y -v error -i "$SRC" -frames:v 90 -vsync 0 "$WORK/%03d.png"
  # 🔴 PIL·numpy 는 이 기계의 기본 python3 에 없다 — 가진 인터프리터를 찾아 쓴다.
  . "$(cd "$(dirname "$0")" && pwd)/_resolve-py.sh"
  "$PY" - "$WORK" <<'MEASPY'
import glob, sys
from PIL import Image
import numpy as np
fs = sorted(glob.glob(sys.argv[1] + "/*.png"))
if not fs:
    sys.exit("❌ 프레임을 못 뽑았습니다")
a = np.asarray(Image.open(fs[0]).convert("L"), dtype=np.int16)
for i, f in enumerate(fs):
    b = np.asarray(Image.open(f).convert("L"), dtype=np.int16)
    # 정지 구간 안의 차이는 코덱 잡음(실측 0.03~0.3)이고 경계는 20 을 훌쩍 넘는다.
    if float(abs(a - b).mean()) > 2.0:
        print(f"머리 정지 구간 = {i} 프레임 ({i/30:.4f}초 @30fps)")
        break
else:
    print("🔺 90프레임 안에서 큰 변화를 못 찾았습니다 — 머리가 정지 구간이 아닐 수 있습니다")
MEASPY
  exit 0
fi

SRC="${1:?원본 mp4}"; COVER="${2:?새 커버 png}"; N="${3:?덮을 프레임 수}"; OUT="${4:?출력 mp4}"
[ -f "$SRC" ] || { echo "❌ 원본이 없습니다: $SRC"; exit 1; }
[ -f "$COVER" ] || { echo "❌ 커버가 없습니다: $COVER"; exit 1; }
case "$N" in ''|*[!0-9]*) echo "❌ 덮을 프레임 수는 정수입니다: $N"; exit 1 ;; esac

FPS=$(ffprobe -v error -select_streams v:0 -show_entries stream=r_frame_rate -of csv=p=0 "$SRC" | awk -F/ '{printf "%.6f", $1/$2}')
FRAMES_BEFORE=$(ffprobe -v error -select_streams v:0 -count_frames -show_entries stream=nb_read_frames -of csv=p=0 "$SRC")
DUR_BEFORE=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$SRC")

# 🔴 경계는 **프레임 번호(`n`)** 로 잡는다 — 시각(`t`)으로 잡으면 한 프레임 어긋난다.
#    실측 2026-09-03: `enable='lt(t,(N-0.5)/fps)'` 로 45프레임을 덮으라 했더니 **44프레임**만
#    덮였다. 프레임 44 는 t=1.4667 로 경계 1.4833 안인데도 옛 커버가 남았다 — overlay 의
#    `t` 는 우리가 센 프레임 시각과 한 칸 어긋난다. `n` 은 주 입력의 프레임 번호라
#    어긋날 자리가 없다. **이 사고는 안 터진다** — 옛 커버 한 프레임이 조용히 남을 뿐이라
#    길이·프레임 수 검사는 둘 다 통과한다(CLAUDE.md §9 의 그 자리).
ffmpeg -y -v error -i "$SRC" -loop 1 -framerate "$FPS" -t 2 -i "$COVER" \
  -filter_complex "[1:v]scale=1080:1920,setsar=1,format=yuv420p[cov];[0:v][cov]overlay=0:0:enable='lt(n,${N})'[v]" \
  -map "[v]" -map 0:a? -c:a copy \
  -c:v libx264 -preset slow -crf 18 -pix_fmt yuv420p -movflags +faststart "$OUT"

FRAMES_AFTER=$(ffprobe -v error -select_streams v:0 -count_frames -show_entries stream=nb_read_frames -of csv=p=0 "$OUT")
DUR_AFTER=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$OUT")
printf '  프레임 %s → %s · 길이 %.4f → %.4f초 · 덮은 구간 0~%s프레임\n' \
  "$FRAMES_BEFORE" "$FRAMES_AFTER" "$DUR_BEFORE" "$DUR_AFTER" "$N"
[ "$FRAMES_BEFORE" = "$FRAMES_AFTER" ] || { echo "❌ 프레임 수가 달라졌다"; exit 1; }
python3 -c "
import sys
sys.exit(0 if abs(float('$DUR_BEFORE') - float('$DUR_AFTER')) < 1.0/$FPS else 1)" \
  || { echo "❌ 길이가 한 프레임 넘게 달라졌다"; exit 1; }
echo "✅ $OUT"
