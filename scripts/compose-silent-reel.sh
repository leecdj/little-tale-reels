#!/usr/bin/env bash
# 무자막 릴스 합성 — 클립을 컷 자리에 맞춰 자르고 잇는다. **소리는 넣지 않는다.**
#
# 🔴 왜 표준 경로(compose-reel-v2.sh)가 아닌가:
#    무자막 편은 자막 0줄·대사 0줄·CTA 0장이라 storyboard.json → check-storyboard.py →
#    render-reel-frames.sh 가 통째로 성립하지 않는다. 그쪽은 전부 «자막이 있다» 위에 서 있다.
#
# 🔴 왜 편 폴더가 아니라 scripts/ 인가 (2026-08-27):
#    「충전 완료」(2026-08-27) 가 첫 무자막 편이었고 합성을 편 폴더의 compose.sh 로 두면서
#    «두 번째 무자막 편이 생기면 그때 scripts/ 로 올린다» 고 적어 뒀다. 오늘 둘이 더 생겼다
#    (여권사진 · 엄마앞에서). 반복이 드러났으므로 굳힌다 — make-reel Phase 5 의 규율.
#
# 🔴 소리를 안 넣는 이유: 이 편들은 사용자가 CapCut 에서 직접 음원·효과음을 붙인다
#    (ADR-0016 의 역할 분담). 우리는 무음본 + 큐시트 + 폴리 스템을 낸다.
#    소리를 미리 구워 넣으려면 --with-foley 를 준다 (sfx/ 와 cuts.json 의 sfx 자리를 읽는다).
#
# 쓰는 법:
#   ./scripts/compose-silent-reel.sh output/drafts/<슬러그>
#   ./scripts/compose-silent-reel.sh output/drafts/<슬러그> --out reel-foley.mp4 --with-foley
#
# 입력: <폴더>/cuts.json · <폴더>/clips/cut<N>.raw.mp4
# 출력: <폴더>/clips/cut<N>.cut.mp4 · <폴더>/<--out 또는 reel.mp4>
set -euo pipefail

DIR="${1:?편 폴더가 필요합니다 — output/drafts/<슬러그>}"; shift || true
OUTNAME=reel.mp4
WITH_FOLEY=0
while [ $# -gt 0 ]; do
  case "$1" in
    --out) OUTNAME="${2:?--out 뒤에 파일 이름}"; shift 2 ;;
    --with-foley) WITH_FOLEY=1; shift ;;
    *) echo "❌ 모르는 옵션: $1" >&2; exit 1 ;;
  esac
done

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DIR="$(cd "$DIR" && pwd)"          # 🔴 절대경로 — 한글 폴더에서 상대경로는 조용히 어긋난다
CUTS="$DIR/cuts.json"
[ -f "$CUTS" ] || { echo "❌ cuts.json 없음: $CUTS" >&2; exit 1; }

. "$ROOT/scripts/_resolve-py.sh"   # → $PY

W=$("$PY" -c "import json,sys;print(json.load(open(sys.argv[1]))['meta']['w'])" "$CUTS")
H=$("$PY" -c "import json,sys;print(json.load(open(sys.argv[1]))['meta']['h'])" "$CUTS")
FPS=$("$PY" -c "import json,sys;print(json.load(open(sys.argv[1]))['meta']['fps'])" "$CUTS")

# ── ① 컷마다 «쓸 구간»을 잘라 규격화한다 ────────────────────────────
# 🔴 Kling 은 5초에 움직임을 제 마음대로 배분한다. 컷 자리가 5초보다 짧으면 «어느 구간을
#    쓸지»가 연출이다 (LESSONS §2). cuts.json 의 cuts[].clip.ss / .rate 로 지정한다.
#      ss   : 원본 클립의 어디부터 쓸지 (초, 기본 0)
#      rate : 배속 (기본 1 · 0.9 면 느리게 · 1.6 이면 빠르게)
# 🔴 `-t` 는 **출력** 길이다 — 배속을 걸어도 여기에 소스 길이를 넣지 않는다.
#    2026-08-27 「충전 완료」에서 그렇게 썼다가 한 컷이 두 배로 길어졌는데, 최종 mux 의
#    `-shortest` 가 총 길이를 맞춰 줘서 ffprobe 로는 아무 이상이 안 보였다.
echo "▶ 컷 자르기"
"$PY" - "$CUTS" <<'PY' > "$DIR/.plan.sh"
import json, sys
d = json.load(open(sys.argv[1]))
for c in d["cuts"]:
    clip = c.get("clip") or {}
    print("seg %d %s %.3f %s" % (c["n"], clip.get("ss", 0), c["dur"], clip.get("rate", 1)))
PY

seg () { # seg <n> <ss> <출력길이> <배속>
  local n="$1" ss="$2" dur="$3" rate="$4"
  local src="$DIR/clips/cut$n.raw.mp4"
  [ -f "$src" ] || { echo "❌ 클립 없음: $src" >&2; exit 1; }
  local vf="scale=$W:$H:force_original_aspect_ratio=increase,crop=$W:$H,fps=$FPS"
  [ "$rate" != "1" ] && vf="setpts=PTS/$rate,$vf"
  ffmpeg -y -v error -ss "$ss" -i "$src" -t "$dur" \
         -vf "$vf" -an -c:v libx264 -crf 16 -pix_fmt yuv420p "$DIR/clips/cut$n.cut.mp4"
  # 🔴 컷마다 실제 길이를 **재서** 확인한다. 총 길이는 맞는데 컷이 밀리는 사고가 이 검사
  #    없이는 안 보인다 — 보이는 자리는 «컷 하나하나»뿐이다.
  local got ok
  got=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$DIR/clips/cut$n.cut.mp4")
  ok=$(awk -v a="$got" -v b="$dur" 'BEGIN{d=a-b; if(d<0)d=-d; print (d<0.05)?1:0}')
  printf "  컷%-2s %.3fs (목표 %s) %s\n" "$n" "$got" "$dur" \
         "$([ "$ok" = 1 ] && echo ✓ || echo '❌ 어긋남')"
  [ "$ok" = 1 ] || exit 1
}
. "$DIR/.plan.sh"
rm -f "$DIR/.plan.sh"

# ── ② 잇는다 ────────────────────────────────────────────────────
"$PY" - "$CUTS" <<'PY' > "$DIR/clips/concat.txt"
import json, sys
d = json.load(open(sys.argv[1]))
for c in d["cuts"]:
    print("file 'cut%d.cut.mp4'" % c["n"])
PY
ffmpeg -y -v error -f concat -safe 0 -i "$DIR/clips/concat.txt" -c copy "$DIR/clips/_joined.mp4"

# ── ③ 소리 (기본은 안 넣는다 — CapCut 에서 붙인다) ───────────────
if [ "$WITH_FOLEY" = 1 ]; then
  echo "▶ 폴리 믹스"
  [ -f "$DIR/sfx/mix.m4a" ] || { echo "❌ sfx/mix.m4a 없음 — 먼저 make-foley.sh 를 돌리세요" >&2; exit 1; }
  ffmpeg -y -v error -i "$DIR/clips/_joined.mp4" -i "$DIR/sfx/mix.m4a" \
         -map 0:v -map 1:a -c:v copy -c:a aac -b:a 192k -shortest \
         -movflags +faststart "$DIR/$OUTNAME"
else
  # 🔴 무음 트랙조차 넣지 않는다. CapCut 이 빈 오디오 트랙을 만나면 그 위에 얹지 않고
  #    옆에 깐다 — 사용자가 트랙을 하나 더 지우게 된다.
  ffmpeg -y -v error -i "$DIR/clips/_joined.mp4" -an -c:v copy \
         -movflags +faststart "$DIR/$OUTNAME"
fi

# ── ④ 실물을 다시 잰다 (계약 합계가 아니라 mp4 를 · ADR-0032) ────
echo "✅ $DIR/$OUTNAME"
ffprobe -v error -show_entries format=duration -show_entries stream=codec_type,width,height,r_frame_rate \
        -of default=nw=1 "$DIR/$OUTNAME"
WANT=$("$PY" -c "import json,sys;d=json.load(open(sys.argv[1]));print('%.3f'%d['cuts'][-1]['end'])" "$CUTS")
GOT=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$DIR/$OUTNAME")
awk -v a="$GOT" -v b="$WANT" 'BEGIN{d=a-b; if(d<0)d=-d;
  printf "  총 길이 %.3fs (원본 %s) %s\n", a, b, (d<0.15)?"✓":"❌ 어긋남"; exit (d<0.15)?0:1}'
