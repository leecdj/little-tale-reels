#!/usr/bin/env bash
# Little Tale 마케팅 — 카드뉴스 일러스트 생성 (Gemini)
# 제품(../wonder-words-ai)과 동일한 크레용 파스텔 동화책 화풍을 강제한다.
#
# 사용법: ./scripts/gen-illustration.sh <출력파일.png> "<장면 설명(영문)>"
# 예:     ./scripts/gen-illustration.sh brand/assets/hook.png "a child hugging a favorite picture book at bedtime"
set -euo pipefail

OUT="${1:?출력 파일 경로가 필요합니다}"
SCENE="${2:?장면 설명이 필요합니다}"
# 3번째 인자 = 비율. 릴스(9:16)는 세로로 뽑아야 좌우가 잘리지 않는다.
RATIO="${3:-16:9}"

# 제품 .env에서 키를 읽는다 (마케팅 레포에 키를 복제하지 않는다)
ENV_FILE="${GEMINI_ENV_FILE:-~/dev/wonder-words-ai/.env}"
KEY="${GEMINI_API_KEY:-$(grep -E '^GEMINI_API_KEY=' "$ENV_FILE" | head -1 | cut -d= -f2- | tr -d '"'"'"' \r')}"
[ -z "$KEY" ] && { echo "GEMINI_API_KEY를 찾을 수 없습니다 ($ENV_FILE)"; exit 1; }

MODEL="${GEMINI_IMAGE_MODEL:-gemini-3.1-flash-image}"

# 화풍 = 제품 characterImageStyles.ts 의 크레용 파스텔 변형 + 마케팅용 제약
STYLE='Crayon pastel children'"'"'s book illustration.
Hand-drawn wax crayon texture with visible soft grain strokes.
Bold simplified shapes, thick rounded outlines, warm playful palette.
Soft pastel background, gentle warm lighting, cozy and heartwarming mood.
Absolutely NO text, NO letters, NO words, NO watermark anywhere in the image.'

# 비율별 구도 지시 — 9:16은 인물을 화면 아래쪽에 두고 위를 비운다(자막 자리).
if [ "$RATIO" = "9:16" ]; then
  COMPOSITION='TALL VERTICAL portrait composition (9:16).
Place the subject in the LOWER HALF of the frame, leaving the upper half calm and uncluttered.'
else
  COMPOSITION='Wide horizontal composition with generous empty space.'
fi

mkdir -p "$(dirname "$OUT")"
TMP="$(mktemp)"

jq -n --arg p "$SCENE

STYLE:
$STYLE
$COMPOSITION" --arg r "$RATIO" \
  '{contents:[{parts:[{text:$p}]}], generationConfig:{imageConfig:{aspectRatio:$r}}}' > "$TMP"

RESP="$(curl -s -X POST \
  "https://generativelanguage.googleapis.com/v1beta/models/${MODEL}:generateContent?key=${KEY}" \
  -H 'Content-Type: application/json' --data @"$TMP")"
rm -f "$TMP"

B64="$(printf '%s' "$RESP" | jq -r '
  [ .candidates[]?.content.parts[]?
    | (.inlineData.data // .inline_data.data)
    | select(. != null) ] | first // empty')"
if [ -z "$B64" ] || [ "$B64" = "null" ]; then
  echo "이미지 생성 실패. 응답 일부:"; printf '%s' "$RESP" | head -c 500; echo; exit 1
fi

printf '%s' "$B64" | base64 --decode > "$OUT"
echo "생성됨: $OUT ($(wc -c < "$OUT") bytes)"
