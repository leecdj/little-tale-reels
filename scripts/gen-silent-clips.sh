#!/usr/bin/env bash
# 무자막 릴스 클립 생성 — cuts.json 의 motion 으로 Kling 클립을 굽는다.
#
# 🔴 크레딧이 나간다. 컷 1개 = 7.5크레딧 $X (2026-08-23 실측 · `generate cost` 는
#    8.75 를 부르지만 실청구는 7.5 다 — 14% 높게 나온다. docs/COST.md).
# 🔴 **한 컷 먼저 굽고 눈으로 본다.** --cut N 으로. 9컷을 한 번에 태우면 방향이 뒤집혔을 때
#    되돌릴 수가 없다 (make-reel 삽질방지 ④).
# 🔴 `--sound off` 를 빼면 AI 사운드가 구워진다 (기본값이 on).
# 🔴 `--mode pro` 다 — std 는 716×1284 로 절반 해상도다.
#
# 쓰는 법:
#   ./scripts/gen-silent-clips.sh <폴더>                # 아직 없는 컷 전부
#   ./scripts/gen-silent-clips.sh <폴더> --cut 6        # 컷 6 만
#   ./scripts/gen-silent-clips.sh <폴더> --cost         # 태우지 않고 견적만
#   ./scripts/gen-silent-clips.sh <폴더> --cut 6 --force # 이미 있어도 다시
#
# 출력: <폴더>/clips/cut<N>.raw.mp4   (자르기 전 원본 — 🔴 지우지 않는다)
set -euo pipefail

DIR="${1:?편 폴더가 필요합니다}"; shift || true
ONLY=""; COST=0; FORCE=0
while [ $# -gt 0 ]; do
  case "$1" in
    --cut)   ONLY="${2:?--cut 뒤에 번호}"; shift 2 ;;
    --cost)  COST=1; shift ;;
    --force) FORCE=1; shift ;;
    *) echo "❌ 모르는 옵션: $1" >&2; exit 1 ;;
  esac
done

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DIR="$(cd "$DIR" && pwd)"          # 🔴 절대경로 — 한글 폴더에서 상대경로는 조용히 어긋난다
CUTS="$DIR/cuts.json"
HF="$("$ROOT/scripts/_resolve-higgsfield.sh" 2>/dev/null || true)"
[ -f "$CUTS" ] || { echo "❌ cuts.json 없음: $CUTS" >&2; exit 1; }
[ -x "$HF" ]   || { echo "❌ higgsfield CLI 없음 — npm i -g @higgsfield/cli (docs/USER-TASKS.md P3)" >&2; exit 1; }
mkdir -p "$DIR/clips"

. "$ROOT/scripts/_resolve-py.sh"   # → $PY

# 정지 신호 — 조용히 틀린 산출물이 나갈 상태면 여기서 멈춘다 (CLAUDE.md §10)
"$ROOT/scripts/halt.sh" check clips 2>/dev/null || exit 3

echo "▶ 잔액: $("$HF" account status 2>&1 | tail -1)"

NS=$("$PY" -c "import json,sys;d=json.load(open(sys.argv[1]));print(' '.join(str(c['n']) for c in d['cuts']))" "$CUTS")
for n in $NS; do
  [ -z "$ONLY" ] || [ "$ONLY" = "$n" ] || continue
  OUT="$DIR/clips/cut$n.raw.mp4"
  if [ -f "$OUT" ] && [ "$FORCE" = 0 ]; then echo "  ⏭  컷$n (있음)"; continue; fi

  A="$DIR/scenes/cut$n-a.png"; B="$DIR/scenes/cut$n.png"
  [ -f "$A" ] || { echo "❌ 시작 그림 없음: $A" >&2; exit 1; }
  [ -f "$B" ] || { echo "❌ 끝 그림 없음: $B" >&2; exit 1; }
  P=$("$PY" -c "import json,sys
d=json.load(open(sys.argv[1]))
print(next(c['motion'] for c in d['cuts'] if c['n']==int(sys.argv[2])))" "$CUTS" "$n")

  if [ "$COST" = 1 ]; then
    printf "  컷%-2s 견적: " "$n"
    "$HF" generate cost kling3_0 --prompt "$P" --start-image "$A" --end-image "$B" \
        --aspect-ratio 9:16 --duration 5 --mode pro --sound off 2>&1 | tail -1
    continue
  fi

  echo "▶ 컷$n 굽는 중 (7.5크레딧)"
  RES=$("$HF" generate create kling3_0 --prompt "$P" --start-image "$A" --end-image "$B" \
        --aspect-ratio 9:16 --duration 5 --mode pro --sound off \
        --wait --wait-timeout 20m --wait-interval 5s --json 2>&1) || {
    echo "❌ 컷$n 생성 실패"; echo "$RES" | tail -20; exit 1; }

  URL=$(printf %s "$RES" | "$PY" "$ROOT/scripts/_hf-result-url.py")
  [ -n "$URL" ] || { echo "❌ 컷$n 결과 URL 을 못 찾았습니다"; echo "$RES" | tail -30; exit 1; }
  curl -fsSL --max-time 300 -o "$OUT" "$URL" || { echo "❌ 컷$n 내려받기 실패: $URL"; exit 1; }

  # 🔴 받은 것이 진짜 영상인지 **재서** 확인한다 — 0바이트·HTML 오류 페이지가 조용히 받아진다
  D=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$OUT" 2>/dev/null || echo 0)
  AUD=$(ffprobe -v error -select_streams a -show_entries stream=codec_type -of csv=p=0 "$OUT" 2>/dev/null | head -1)
  WH=$(ffprobe -v error -select_streams v:0 -show_entries stream=width,height -of csv=p=0:s=x "$OUT" 2>/dev/null)
  printf "  ✓ 컷%-2s %.2fs · %s · 오디오 %s\n" "$n" "$D" "$WH" "${AUD:-없음 ✓}"
  awk -v d="$D" 'BEGIN{exit (d>1)?0:1}' || { echo "❌ 컷$n 이 영상이 아닙니다"; exit 1; }
  [ -z "$AUD" ] || echo "  ⚠️  컷$n 에 오디오가 있습니다 — --sound off 가 안 먹었습니다"
done
echo "✅ 완료 · 잔액: $("$HF" account status 2>&1 | tail -1)"
