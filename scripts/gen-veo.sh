#!/usr/bin/env bash
# Little Tale 마케팅 — Veo 3.1 image-to-video (핵심 컷 애니메이션)
#
# ⚠️ 유료(초당 과금)다. **전체 컷이 아니라 핵심 컷에만** 쓴다(훅·인터럽트·CTA).
#    전체를 Veo로 만들면 1건에 수십 달러가 나온다(VIDEO.md).
#
# 사용법: ./scripts/gen-veo.sh <입력이미지> <출력mp4> "<모션 설명(영문)>"
set -euo pipefail
IN="${1:?입력 이미지}"; OUT="${2:?출력 mp4}"; PROMPT="${3:?모션 설명}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PRODUCT_ENV="~/dev/wonder-words-ai/.env"
[ -f "$ROOT/.env" ] && set -a && . "$ROOT/.env" && set +a
KEY="${GEMINI_API_KEY:-$(grep -E '^GEMINI_API_KEY=' "$PRODUCT_ENV" 2>/dev/null | head -1 | cut -d= -f2- | tr -d '"'"'"' \r')}"
[ -n "$KEY" ] || { echo "❌ GEMINI_API_KEY 없음"; exit 1; }
API="https://generativelanguage.googleapis.com/v1beta"
MODEL="veo-3.1-generate-preview"

[ -f "$OUT" ] && { echo "  · $(basename "$OUT") 이미 있음(재사용)"; exit 0; }

base64 -i "$IN" | tr -d '\n' > /tmp/veo-in.b64
python3 - "$PROMPT" <<'PY'
import json,sys
json.dump({
 'instances':[{
   'prompt': sys.argv[1] + ' Hand-drawn crayon storybook animation style, soft and gentle. No text, no letters, no watermark.',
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
