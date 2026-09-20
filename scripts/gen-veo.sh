#!/usr/bin/env bash
# Little Tale 마케팅 — Veo 3.1 image-to-video (핵심 컷 애니메이션)
#
# ⚠️ 유료(초당 과금)다. **전체 컷이 아니라 핵심 컷에만** 쓴다(훅·인터럽트·CTA).
#    전체를 Veo로 만들면 1건에 수십 달러가 나온다(VIDEO.md).
#
# 사용법: ./scripts/gen-veo.sh <입력이미지> <출력mp4> "<모션 설명(영문)>"
set -euo pipefail
# 🔴 **기본 차단 — 클립은 Kling 하나다** (2026-09-20 사장님 확정
#    「veo 는 폰으로 할 때도 비싸니까 안 쓰고 항상 폰에서도 kling 을 쓰도록」).
#    단가가 근거다: Veo 3.1 **$X/초** · Kling 8초 $X — **여섯 배가 넘는다.**
#    🔴 **지우지 않는 이유**: 지우면 «왜 안 쓰는지»가 같이 사라지고, 다음 세션이
#    「Veo 를 써 볼까」를 다시 생각한다. 막는 자리에 이유를 둔다.
[ "${LT_ALLOW_VEO:-0}" = "1" ] || {
  echo "❌ Veo 는 쓰지 않는다 — 클립은 **Kling** 하나다 (2026-09-20 사장님 확정)." >&2
  echo "   단가: Veo 3.1 \$X/초 (8초 \$X) · Kling 8초 ≈\$X — 여섯 배가 넘는다." >&2
  echo "   편 클립은 ./scripts/gen-clips.sh (원래부터 Kling 전용)." >&2
  echo "   Kling 이 안 돌면 로그인을 먼저 풀어라 — HIGGSFIELD_CREDENTIALS_JSON (docs/USER-TASKS.md P3)." >&2
  echo "   사장님이 명시하면: LT_ALLOW_VEO=1 ./scripts/gen-veo.sh …" >&2
  exit 3; }
IN="${1:?입력 이미지}"; OUT="${2:?출력 mp4}"; PROMPT="${3:?모션 설명}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
[ -f "$ROOT/.env" ] && set -a && . "$ROOT/.env" && set +a
# 🔴 제품 키 폴백 제거 (USER-TASKS U13) — gen-scene.sh와 같은 이유.
KEY="${GEMINI_API_KEY:-}"
[ -n "$KEY" ] || { echo "❌ 마케팅 GEMINI_API_KEY 없음 → $ROOT/.env (docs/USER-TASKS.md U13)"; exit 1; }
API="https://generativelanguage.googleapis.com/v1beta"
# 🔴 화풍 문구를 스크립트에서 걷었다 (2026-09-16). 여기 박혀 있던
#    «Hand-drawn crayon storybook animation style» 은 2026-08-02 에 폐기된 화풍이다
#    (그날 플랫 카툰으로, 이후 3d 로 갔다 · CLAUDE.md 변경 이력). 프롬프트가 화풍을
#    들고 오는데 스크립트가 뒤에 옛 화풍을 덧붙이면 **클립만 화풍이 갈린다.**
#    화풍은 `clip-prompt.py` 가 대본의 meta.cast 에서 만들어 준다 — 여기서 안 정한다.
# 🔴 모델을 밖에서 고를 수 있게 뒀다 — fast 판이 훨씬 싸다(초당 과금).
MODEL="${VEO_MODEL:-veo-3.1-generate-preview}"

[ -f "$OUT" ] && { echo "  · $(basename "$OUT") 이미 있음(재사용)"; exit 0; }

base64 -i "$IN" | tr -d '\n' > /tmp/veo-in.b64
python3 - "$PROMPT" <<'PY'
import json,sys
json.dump({
 'instances':[{
   'prompt': sys.argv[1] + ' No text, no letters, no subtitles, no watermark anywhere in the frame.',
   'image':{'bytesBase64Encoded':open('/tmp/veo-in.b64').read().strip(),'mimeType':'image/png'}
 }],
 'parameters':{'aspectRatio':'9:16'}
}, open('/tmp/veo-req.json','w'))
PY

OP=$(curl -s -X POST "$API/models/$MODEL:predictLongRunning?key=$KEY" \
  -H 'Content-Type: application/json' --data @/tmp/veo-req.json | jq -r '.name // empty')
[ -n "$OP" ] || { echo "❌ 작업 접수 실패"; exit 1; }
echo "  ▶ 생성 중: $(basename "$OUT")"

for i in $(seq 1 40); do
  R=$(curl -s "$API/$OP?key=$KEY")
  if [ "$(printf '%s' "$R" | jq -r '.done // false')" = "true" ]; then
    ERR=$(printf '%s' "$R" | jq -r '.error.message // empty')
    [ -n "$ERR" ] && { echo "  ❌ $ERR"; exit 1; }
    URI=$(printf '%s' "$R" | jq -r '.response.generateVideoResponse.generatedSamples[0].video.uri // empty')
    [ -n "$URI" ] || { echo "  ❌ 영상 URI 없음"; exit 1; }
    curl -sL "$URI&key=$KEY" -o "$OUT"
    D=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$OUT" 2>/dev/null || echo "?")
    echo "  ✓ $(basename "$OUT") (${D}초)"
    exit 0
  fi
  perl -e 'select(undef,undef,undef,10)'
done
echo "  ❌ 시간 초과(400초)"; exit 1
