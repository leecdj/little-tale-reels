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
  # ⚠️ 참조 이미지에 배경이 있으면 모델이 그걸 따라간다(엄마·아빠 실측 2026-08-02).
  #    그래서 지시를 강하게, 그리고 프롬프트 **맨 끝**에 둔다.
  BG='=== BACKGROUND — THIS OVERRIDES THE REFERENCE IMAGE ===
The entire background MUST be one completely FLAT SOLID MAGENTA (#FF00FF) field.
NO sky. NO clouds. NO grass. NO hill. NO ground. NO horizon. NO floor.
NO shadow on the background. NO gradient. NO border. NO vignette. NO scenery of any kind.
Even though the reference image has a landscape background, IGNORE it completely —
copy ONLY the character from the reference, and place that character on pure magenta.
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

# 배경 지시는 맨 끝 — 최신 지시가 참조 이미지의 배경을 이긴다
PROMPT="$SCENE

$STYLE
$COMP

$BG"

mkdir -p "$(dirname "$OUT")"
TMP="$(mktemp)"

# ⚠️ jq --arg 로 base64를 넘기면 참조가 PNG일 때 "Argument list too long"이 난다(실측).
#    파이썬으로 파일을 직접 읽어 JSON을 만든다. 참조는 512px로 줄인다 — 화풍 참조엔 충분하다.
REFNOTE="Use the attached reference image ONLY for the character's appearance — face, hair colour and shape,
clothing, outline weight and overall art style. Do NOT copy its pose, background or composition."

if [ -n "$REF" ] && [ -f "$REF" ]; then
  echo "▶ 생성(참조: $(basename "$REF")) · $RATIO · $BGMODE"
else
  REF=""
  echo "▶ 생성(참조 없음) · $RATIO · $BGMODE"
fi

PROMPT="$PROMPT" REF="$REF" REFNOTE="$REFNOTE" RATIO="$RATIO" TMP="$TMP" python3 - <<'PY'
import base64, io, json, os
from PIL import Image

prompt, ref, note = os.environ["PROMPT"], os.environ["REF"], os.environ["REFNOTE"]
parts = []
if ref:
    im = Image.open(ref).convert("RGB")          # 알파는 참조에 불필요
    im.thumbnail((512, 512))
    buf = io.BytesIO(); im.save(buf, "JPEG", quality=88)
    parts.append({"inline_data": {"mime_type": "image/jpeg",
                                  "data": base64.b64encode(buf.getvalue()).decode()}})
    prompt = prompt + "\n\n" + note
parts.append({"text": prompt})

json.dump({"contents": [{"parts": parts}],
           "generationConfig": {"imageConfig": {"aspectRatio": os.environ["RATIO"]}}},
          open(os.environ["TMP"], "w"))
PY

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
  # 배경색을 #FF00FF로 **고정 가정하지 않는다** — 모델이 자주색 등 근사값을 낼 때가 있다(아빠 실측).
  # 모서리 4곳을 샘플링해 실제 배경색을 알아내고 그걸 뺀다.
  # ⚠️ ffmpeg despill 금지 — 초록을 빼면 살구색이 분홍, 카키가 장미색으로 틀어진다(실측).
  python3 - "$OUT" "$CUT" <<'PY'
import sys
from PIL import Image

src, dst = sys.argv[1], sys.argv[2]
im = Image.open(src).convert("RGBA")
w, h = im.size
px = im.load()

# 모서리 4곳 — 가장 많이 겹치는 색을 배경으로 본다
corners = [px[6, 6], px[w - 7, 6], px[6, h - 7], px[w - 7, h - 7]]
from collections import Counter
key = Counter([c[:3] for c in corners]).most_common(1)[0][0]

HARD, SOFT = 60, 110          # 이 거리 안이면 완전 투명, 사이면 부분 투명
kr, kg, kb = key
out = Image.new("RGBA", (w, h))
op = out.load()
for y in range(h):
    for x in range(w):
        r, g, b, a = px[x, y]
        d = ((r - kr) ** 2 + (g - kg) ** 2 + (b - kb) ** 2) ** 0.5
        if d <= HARD:
            op[x, y] = (r, g, b, 0)
        elif d <= SOFT:
            op[x, y] = (r, g, b, int(a * (d - HARD) / (SOFT - HARD)))
        else:
            op[x, y] = (r, g, b, a)
out.save(dst)
print(f"     배경색 감지 #{kr:02X}{kg:02X}{kb:02X}")
PY
  echo "  ✓ $OUT  →  누끼 $CUT"
else
  echo "  ✓ $OUT ($(wc -c < "$OUT" | tr -d ' ') bytes)"
fi
