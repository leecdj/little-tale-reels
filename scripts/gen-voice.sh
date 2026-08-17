#!/usr/bin/env bash
# 밀리 목소리 생성 — 자막 한 줄 = 음성 한 개 (Gemini TTS).
#
# 🔴 이건 [ADR-0006](../docs/decisions/0006-reel-no-narration.md) §1「나레이션 없음」의
#    **부분 번복**이다 (2026-08-17 사용자 확정). 당시 기각 사유 셋 중 둘은 무력화된다:
#      ② "무음 시청이 기본이라 나레이션에 의존하면 정보 0"
#         → 자막을 **그대로 두고** 음성을 얹는다. 순수 추가라 무음 시청자는 손해가 없다
#      ③ "나레이션 길이에 컷 길이를 묶으면 제작이 직렬로 붙어 느리다"
#         → 🔴 **컷 길이는 글자수 기반 그대로 둔다.** 이 스크립트는 컷 길이를 바꾸지 않고,
#            음성이 제 자리보다 길면 **경고만** 낸다. 옛 gen-narration.sh 는 반대였다
#      ① "어색하다"  → 이것만 남는다. 당시엔 제품의 «엄마» 보이스(Aoede)였고
#            **아이 목소리는 시험한 적이 없다.** 그래서 이 스크립트가 생겼다
#
# 🔴 절대룰 6(아이 음성 수집 없음)과 충돌하지 않는다 — 합성 음성이고 수집이 아니다.
#
# 사용법:
#   gen-voice.sh <폴더>                       # storyboard 의 자막 전부
#   gen-voice.sh <폴더> --only 1-0            # 특정 줄만 (시험용)
#   gen-voice.sh --say "문장" --out a.mp3     # 폴더 없이 한 문장만 (보이스 비교용)
#   VOICE=Leda gen-voice.sh …                 # 보이스 교체
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; cd "$ROOT"
[ -f .env ] && set -a && . ./.env && set +a
KEY="${GEMINI_API_KEY:?GEMINI_API_KEY 가 필요합니다}"

VOICE="${VOICE:-Leda}"
MODEL="${GEMINI_TTS_MODEL:-gemini-2.5-flash-preview-tts}"
# 🔴 스타일 지시가 보이스 이름보다 결과를 크게 좌우한다(옛 스크립트 실측).
#    밀리는 **일곱 살**이고 자막은 밀리가 혼잣말처럼 상황을 말하는 것이다 — 낭독이 아니다.
STYLE="${VOICE_STYLE:-일곱 살 여자아이가 혼잣말하듯 작고 자연스럽게. 또박또박 읽는 낭독 말고, 방금 겪은 일을 떠올리며 말하듯. 과장하지 말고 담담하게:}"

say() { # say <문장> <출력 mp3>
  local text="$1" out="$2"
  local body
  body="$(python3 -c "
import json,sys
print(json.dumps({
 'contents':[{'parts':[{'text': sys.argv[2] + ' ' + sys.argv[1]}]}],
 'generationConfig':{'responseModalities':['AUDIO'],
   'speechConfig':{'voiceConfig':{'prebuiltVoiceConfig':{'voiceName': sys.argv[3]}}}}
}, ensure_ascii=False))" "$text" "$STYLE" "$VOICE")"
  local resp b64
  resp="$(curl -s -X POST "https://generativelanguage.googleapis.com/v1beta/models/${MODEL}:generateContent?key=${KEY}" \
    -H 'Content-Type: application/json' -d "$body")"
  b64="$(printf '%s' "$resp" | jq -r '[.candidates[]?.content.parts[]?|(.inlineData.data // .inline_data.data)|select(.!=null)]|first // empty')"
  if [ -z "$b64" ]; then
    echo "  ✗ 실패: $(printf '%s' "$resp" | jq -r '.error.message // "응답에 오디오가 없다"' | head -c 160)"
    return 1
  fi
  # Gemini 는 raw PCM(24kHz mono s16le)을 준다 → mp3
  printf '%s' "$b64" | base64 --decode > "$out.pcm"
  ffmpeg -y -f s16le -ar 24000 -ac 1 -i "$out.pcm" -q:a 4 "$out" >/dev/null 2>&1
  rm -f "$out.pcm"
  printf '%s' "$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$out")"
}

# ── 한 문장 모드 (보이스 비교용) ────────────────────────────────
if [ "${1:-}" = "--say" ]; then
  TEXT="${2:?문장이 필요합니다}"; OUT="${4:-voice.mp3}"
  D="$(say "$TEXT" "$OUT")" && echo "✅ $OUT · ${D}초 · 보이스=$VOICE"
  exit 0
fi

DIR="${1:?폴더 경로가 필요합니다}"
ONLY=""; [ "${2:-}" = "--only" ] && ONLY="${3:-}"
SRC="$DIR/storyboard.json"
[ -f "$SRC" ] || { echo "❌ storyboard.json 없음: $SRC"; exit 1; }
mkdir -p "$DIR/voice"

echo "▶ 밀리 목소리 · 보이스=$VOICE · 모델=$MODEL"
# (컷번호-줄번호, 자막, 그 줄에 배정된 초) 목록. 초는 **컷 시간 ÷ 줄 수**로
# compose-reel.sh · make-srt.py 와 같은 규칙이다 — 여기서 새로 계산하지 않는다.
python3 - "$SRC" > /tmp/lt-voice-list.txt <<'PY'
import json, sys
d = json.load(open(sys.argv[1], encoding="utf-8"))
for c in d.get("cuts", []):
    vo = c.get("vo")
    lines = vo if isinstance(vo, list) else ([vo] if vo else [])
    share = float(c.get("sec", 0) or 0) / max(1, len(lines))
    for i, t in enumerate(lines):
        text = t if isinstance(t, str) else (t or {}).get("text", "")
        print(f"{c['n']}-{i}\t{share:.2f}\t{text}")
PY

OVER=0
while IFS=$'\t' read -r id share text; do
  [ -n "$ONLY" ] && [ "$id" != "$ONLY" ] && continue
  OUT="$DIR/voice/v-$id.mp3"
  D="$(say "$text" "$OUT")" || exit 1
  # 🔴 컷 길이를 **바꾸지 않는다.** 음성이 제 자리보다 길면 알리기만 한다 —
  #    ADR-0006 ③ 이 기각한 게 「음성이 컷 길이를 끌고 가는 구조」다.
  FLAG=""
  if awk -v a="$D" -v b="$share" 'BEGIN{exit !(a > b + 0.15)}'; then
    FLAG="  ⚠️ 자리(${share}초)보다 김 — 자막을 줄이거나 컷을 늘려라"; OVER=$((OVER+1))
  fi
  printf '  ✓ %-6s %5.2f초 / %s초  %s%s\n' "$id" "$D" "$share" "$text" "$FLAG"
done < /tmp/lt-voice-list.txt
rm -f /tmp/lt-voice-list.txt

echo "✅ $DIR/voice/"
[ "$OVER" -gt 0 ] && echo "   ⚠️ $OVER 줄이 제 자리보다 깁니다 — 합성하면 다음 자막 위로 넘칩니다"
echo "   👤 들어보고 결정: 어색하면 ADR-0006 §1 을 그대로 두고 voice/ 를 지우면 됩니다"
