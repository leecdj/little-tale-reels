#!/usr/bin/env bash
# 🔴 **이미 낸 작업을 0원에 받아 온다** (2026-09-22 신설).
#
# 왜 필요한가: `gen-clips.sh` 가 «실패»로 끝나도 그건 **우리가 기다리다 포기한 것**일 뿐,
#   Kling 쪽 작업은 살아서 돈다. 크레딧은 이미 나갔다. 다시 굽는 건 **같은 돈을 두 번**
#   내는 것이다 — 기다렸다 받아 오면 0원이다.
#
# 사용법:  ./scripts/fetch-clip.sh <편 폴더> <컷라벨> <job_id> [대기]
#   예)    ./scripts/fetch-clip.sh output/drafts/2026-10-04-물줘 컷1 b9d92f20-... 40m
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DIR="${1:?편 폴더}"; LBL="${2:?컷 라벨 (예: 컷1)}"; JOB="${3:?job id}"; WAIT="${4:-40m}"
HF="$(command -v higgsfield || echo /opt/homebrew/bin/higgsfield)"
N="${LBL#컷}"; OUT="$DIR/clips/cut${N}.raw.mp4"
mkdir -p "$DIR/clips"

echo "▶ $LBL 받아 오는 중 (job $JOB · 최대 $WAIT)"
# 🔴 `generate wait` 의 플래그는 `--timeout`/`--interval` 이다 — `generate create` 쪽
#    (`--wait-timeout`/`--wait-interval`)과 **이름이 다르다.** 2026-09-22 에 여기서 한 번 틀렸다.
RES="$("$HF" generate wait "$JOB" --timeout "$WAIT" --interval 10s --json 2>&1)" || {
  echo "❌ 아직 안 끝났거나 실패했습니다 — 상태를 보세요: higgsfield generate list"; exit 1; }
URL="$(printf %s "$RES" | python3 "$ROOT/scripts/_hf-result-url.py")"
[ -n "$URL" ] || { echo "❌ 결과 URL 을 못 찾았습니다"; printf '%s\n' "$RES" | tail -20; exit 1; }
curl -fsSL --max-time 300 -o "$OUT" "$URL" || { echo "❌ 내려받기 실패: $URL"; exit 1; }
D="$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$OUT" 2>/dev/null || echo 0)"
printf "✅ %s · %.2fs · %s\n" "$OUT" "$D" \
  "$(ffprobe -v error -select_streams v:0 -show_entries stream=width,height -of csv=p=0:s=x "$OUT")"
echo "   💰 0원 — 이미 낸 작업입니다"
