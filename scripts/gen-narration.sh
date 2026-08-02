#!/usr/bin/env bash
# Little Tale 마케팅 — 릴스 나레이션 생성 (엄마 목소리)
#
# slides.json 의 각 슬라이드 `vo` 필드를 읽어 mp3로 만든다.
#   1순위: Typecast "엄마" 페르소나 — 제품(`../wonder-words-ai`)과 동일 목소리
#   2순위: OpenAI TTS (키가 있으면) — Typecast 키 없을 때 임시
#
# 사용법: ./scripts/gen-narration.sh output/drafts/{슬러그}
# 결과:   {폴더}/audio/vo-0.mp3 … vo-N.mp3
set -euo pipefail
DIR="${1:?폴더 경로가 필요합니다}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; cd "$ROOT"
# 릴스 대본(reel.json)이 있으면 그것을 쓴다 — 컷의 text가 곧 나레이션이라 **말과 화면이 항상 맞는다**.
# 없으면 카드뉴스(slides.json)의 vo 필드로 폴백.
if [ -f "$DIR/reel.json" ]; then SRC="$DIR/reel.json"; MODE="reel"
elif [ -f "$DIR/slides.json" ]; then SRC="$DIR/slides.json"; MODE="slides"
else echo "❌ reel.json / slides.json 둘 다 없음"; exit 1; fi
ADIR="$DIR/audio"; mkdir -p "$ADIR"; rm -f "$ADIR"/vo-*.mp3

[ -f .env ] && set -a && . .env && set +a
PRODUCT_ENV="~/dev/wonder-words-ai/.env"

# ── 제품과 동일한 "엄마" 보이스 (personas.ts에서 상속) ──
MOM_ACTOR="tc_68ddea1e462b169ddd20b74d"
MOM_EMOTION="happy"; MOM_TEMPO=0.9; MOM_PITCH=0; MOM_VOLUME=100

TYPECAST_KEY="${TYPECAST_API_KEY:-}"
GEMINI_KEY="${GEMINI_API_KEY:-$(grep -E '^GEMINI_API_KEY=' "$PRODUCT_ENV" 2>/dev/null | head -1 | cut -d= -f2- | tr -d '"'"'"' \r')}"
OPENAI_KEY="${OPENAI_API_KEY:-$(grep -E '^OPENAI_API_KEY=' "$PRODUCT_ENV" 2>/dev/null | head -1 | cut -d= -f2- | tr -d '"'"'"' \r')}"

# 보이스 선택 (사용자 확정 2026-08-02): Gemini "Aoede" — 한국어 자연스러움이 가장 좋았다.
GEMINI_VOICE="${GEMINI_VOICE:-Aoede}"
VOICE_STYLE="따뜻하고 다정한 엄마 목소리로, 아이 재우기 전 이야기하듯 천천히. 과장 없이 담담하게 읽어줘:"

if [ -n "$TYPECAST_KEY" ]; then ENGINE="typecast"        # 제품과 완전히 같은 엄마 목소리
elif [ -n "$GEMINI_KEY" ]; then ENGINE="gemini"          # 한국어 품질 우수 (현재 기본)
elif [ -n "$OPENAI_KEY" ]; then ENGINE="openai"          # 최후 폴백 (한국어 발음 약함)
else echo "❌ TTS 키가 없습니다 (TYPECAST_API_KEY / GEMINI_API_KEY)"; exit 2; fi
echo "▶ 나레이션 생성 · 엔진=$ENGINE${ENGINE:+ }$([ "$ENGINE" = "gemini" ] && echo "· 보이스=$GEMINI_VOICE")"

N="$(python3 -c "
import json
d=json.load(open('$SRC'))
print(len(d['cuts'] if isinstance(d,dict) else d))")"
for i in $(seq 0 $((N-1))); do
  VO="$(python3 -c "
import json,re
_d=json.load(open('$SRC'))
s=(_d['cuts'] if isinstance(_d,dict) else _d)[$i]
if '$MODE'=='reel':
    # 컷의 화면 문장이 곧 나레이션. 마크업·줄바꿈·따옴표를 읽기용으로 정리한다.
    t=(s.get('vo') or s.get('text') or '')
    if s.get('type')=='cta' and s.get('promise'): t=t+' '+s['promise']
else:
    t=(s.get('vo') or '')
t=re.sub(r'==(.+?)==', r'\1', t)
t=re.sub(r'\[\[(.+?)\]\]', r'\1', t)
t=re.sub(r'\*\*(.+?)\*\*', r'\1', t)
t=re.sub(r'\{\{(.+?)\}\}', r'\1', t)
t=t.replace('//', ' ')   # 자막 단계 구분자는 읽지 않는다
t=t.replace('\n', ' ').replace('\"','').strip()
print(t)
")"
  OUT="$ADIR/vo-$i.mp3"
  if [ -z "$VO" ]; then
    # 나레이션이 없는 장은 1.2초 무음으로 채운다(타이밍 유지)
    ffmpeg -y -f lavfi -t 1.2 -i anullsrc=r=44100:cl=mono -q:a 9 "$OUT" >/dev/null 2>&1
    echo "  · vo-$i (무음)"; continue
  fi

  if [ "$ENGINE" = "typecast" ]; then
    BODY="$(python3 -c "
import json,sys
print(json.dumps({
  'voice_id': '$MOM_ACTOR', 'text': sys.argv[1], 'model': 'ssfm-v30', 'language': 'kor',
  'output': {'audio_format':'mp3','audio_tempo':$MOM_TEMPO,'audio_pitch':$MOM_PITCH,'volume':$MOM_VOLUME},
  'prompt': {'emotion_preset': '$MOM_EMOTION'}
}, ensure_ascii=False))" "$VO")"
    curl -s -X POST "https://api.typecast.ai/v1/text-to-speech" \
      -H "X-API-KEY: $TYPECAST_KEY" -H "Content-Type: application/json" \
      -d "$BODY" -o "$OUT"
  elif [ "$ENGINE" = "gemini" ]; then
    BODY="$(python3 -c "
import json,sys
print(json.dumps({
 'contents':[{'parts':[{'text': '$VOICE_STYLE ' + sys.argv[1]}]}],
 'generationConfig':{'responseModalities':['AUDIO'],
   'speechConfig':{'voiceConfig':{'prebuiltVoiceConfig':{'voiceName':'$GEMINI_VOICE'}}}}
}, ensure_ascii=False))" "$VO")"
    RESP="$(curl -s -X POST "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash-preview-tts:generateContent?key=$GEMINI_KEY" \
      -H 'Content-Type: application/json' -d "$BODY")"
    B64="$(printf '%s' "$RESP" | jq -r '[.candidates[]?.content.parts[]?|(.inlineData.data // .inline_data.data)|select(.!=null)]|first // empty')"
    if [ -z "$B64" ]; then
      echo "  ✗ vo-$i 실패: $(printf '%s' "$RESP" | jq -r '.error.message // "?"' | head -c 120)"; exit 1
    fi
    # Gemini는 raw PCM(24kHz mono s16le)을 준다 → mp3로 변환
    printf '%s' "$B64" | base64 --decode > "$OUT.pcm"
    ffmpeg -y -f s16le -ar 24000 -ac 1 -i "$OUT.pcm" -q:a 4 "$OUT" >/dev/null 2>&1
    rm -f "$OUT.pcm"
  else
    BODY="$(python3 -c "
import json,sys
print(json.dumps({
  'model':'gpt-4o-mini-tts','voice':'nova','input':sys.argv[1],
  'instructions':'$VOICE_STYLE'
}, ensure_ascii=False))" "$VO")"
    curl -s -X POST "https://api.openai.com/v1/audio/speech" \
      -H "Authorization: Bearer $OPENAI_KEY" -H "Content-Type: application/json" \
      -d "$BODY" -o "$OUT"
  fi

  # mp3가 아니라 에러 JSON이 왔는지 확인
  if ! ffprobe -v error -show_entries format=duration -of csv=p=0 "$OUT" >/dev/null 2>&1; then
    echo "  ✗ vo-$i 실패:"; head -c 200 "$OUT"; echo; exit 1
  fi
  D="$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$OUT")"
  printf "  ✓ vo-%s (%.1f초) %s\n" "$i" "$D" "$(echo "$VO" | cut -c1-28)"
done
echo "✅ 나레이션 ${N}개 완료 → $ADIR"
