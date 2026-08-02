#!/usr/bin/env bash
# Little Tale 릴스 — 장면 이미지 생성 (Gemini · 참조 이미지 지원)
#
# gen-illustration.sh 와 다른 점:
#   · 화풍이 **크레용 파스텔이 아니라 플랫 카툰**이다 (제품 마스코트 밀리 화풍)
#   · **참조 이미지**를 넣어 캐릭터 외형을 고정한다 — 카드는 "장면"이 아니라 "캐릭터 참조"다
#   · 기본 비율 9:16
#
# 사용법:
#   ./scripts/gen-scene.sh <출력.png> "<장면(영문)>" [참조이미지] [비율] [배경모드]
#   배경모드: scene(기본) | cutout(마젠타 배경 — 누끼용)
set -euo pipefail

OUT="${1:?출력 파일 경로가 필요합니다}"
SCENE="${2:?장면 설명이 필요합니다}"
REF="${3:-}"
RATIO="${4:-9:16}"
BGMODE="${5:-scene}"

ENV_FILE="${GEMINI_ENV_FILE:-~/dev/wonder-words-ai/.env}"
KEY="${GEMINI_API_KEY:-$(grep -E '^GEMINI_API_KEY=' "$ENV_FILE" 2>/dev/null | head -1 | cut -d= -f2- | tr -d '"'"'"' \r')}"
[ -z "$KEY" ] && { echo "❌ GEMINI_API_KEY 없음 (docs/USER-TASKS.md U13)"; exit 1; }
MODEL="${GEMINI_IMAGE_MODEL:-gemini-3.1-flash-image}"

# 밀리·선생님이 속한 제품 화풍. 크레용 질감이 아니라 굵은 아웃라인 플랫 카툰이다.
STYLE='ART STYLE (must match exactly):
Flat 2D cartoon illustration for a young children'"'"'s app.
Thick, even-weight dark brown outlines. Clean vector-like rounded shapes, no sketchy texture.
Soft pastel palette, rosy round cheeks, large simple expressive eyes, tiny simple mouth.
Gentle cel shading only — no realistic lighting, no gradients on skin, no 3D rendering.
Absolutely NO text, NO letters, NO numbers, NO watermark anywhere in the image.'

if [ "$BGMODE" = "cutout" ]; then
  BG='BACKGROUND: a completely FLAT SOLID MAGENTA (#FF00FF) field. Nothing else.
No scenery, no floor, no shadow cast on the background, no border, no vignette.
The character must be fully inside the frame with a small margin on every side.'
else
  BG='BACKGROUND: simple and uncluttered, only what the scene needs. Soft pastel tones.
Keep the background quiet so subtitles stay readable at the bottom of the frame.'
fi

if [ "$RATIO" = "9:16" ]; then
  COMP='COMPOSITION: tall vertical 9:16. Subject centered and large, occupying the middle band of the frame.
Leave the bottom fifth calm for subtitles.'
else
  COMP='COMPOSITION: balanced, subject clearly readable.'
fi

PROMPT="$SCENE

$STYLE
$BG
$COMP"

mkdir -p "$(dirname "$OUT")"
TMP="$(mktemp)"

if [ -n "$REF" ] && [ -f "$REF" ]; then
  # 참조 이미지로 캐릭터 외형을 고정한다. 장면·포즈는 프롬프트가 정한다.
  case "$REF" in *.webp) MIME=image/webp ;; *.jpg|*.jpeg) MIME=image/jpeg ;; *) MIME=image/png ;; esac
  B64REF="$(base64 -i "$REF" | tr -d '\n')"
  jq -n --arg p "$PROMPT

Use the attached reference image ONLY for the character's appearance — face, hair colour and shape,
clothing, outline weight and overall art style. Do NOT copy its pose, background or composition." \
    --arg m "$MIME" --arg d "$B64REF" --arg r "$RATIO" \
    '{contents:[{parts:[{inline_data:{mime_type:$m,data:$d}},{text:$p}]}],
      generationConfig:{imageConfig:{aspectRatio:$r}}}' > "$TMP"
  echo "▶ 생성(참조: $(basename "$REF")) · $RATIO · $BGMODE"
else
  jq -n --arg p "$PROMPT" --arg r "$RATIO" \
    '{contents:[{parts:[{text:$p}]}], generationConfig:{imageConfig:{aspectRatio:$r}}}' > "$TMP"
  echo "▶ 생성(참조 없음) · $RATIO · $BGMODE"
fi

RESP="$(curl -s -X POST \
  "https://generativelanguage.googleapis.com/v1beta/models/${MODEL}:generateContent?key=${KEY}" \
  -H 'Content-Type: application/json' --data @"$TMP")"
rm -f "$TMP"

B64="$(printf '%s' "$RESP" | jq -r '
  [ .candidates[]?.content.parts[]? | (.inlineData.data // .inline_data.data) | select(. != null) ]
  | first // empty')"
if [ -z "$B64" ] || [ "$B64" = "null" ]; then
  echo "❌ 생성 실패. 응답 일부:"; printf '%s' "$RESP" | head -c 600; echo; exit 1
fi
printf '%s' "$B64" | base64 --decode > "$OUT"

# cutout이면 마젠타를 투명으로 뺀다. 눈·분필에 마젠타가 없어서 안전한 키 색이다.
if [ "$BGMODE" = "cutout" ]; then
  CUT="${OUT%.png}-cut.png"
  # ⚠️ despill 금지 — 초록을 빼면 살구색이 분홍으로, 카키가 장미색으로 틀어진다(2026-08-02 실측).
  #    마젠타는 캐릭터 색과 안 겹쳐서 colorkey 하나로 충분하다. similarity는 0.20이 안전선.
  ffmpeg -y -i "$OUT" -vf "colorkey=0xFF00FF:0.20:0.06" -pix_fmt rgba "$CUT" >/dev/null 2>&1
  echo "  ✓ $OUT  →  누끼 $CUT"
else
  echo "  ✓ $OUT ($(wc -c < "$OUT" | tr -d ' ') bytes)"
fi
