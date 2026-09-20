#!/usr/bin/env bash
# ⛔ **폐기 — Veo 로는 클립을 굽지 않는다.** (2026-09-20 사장님 지시 · ADR-0008 복원)
#
#    「veo 는 폰으로 할 때도 비싸니까 안 쓰고 항상 폰에서도 kling 을 쓰도록
#      이번에 모든 규칙을 수정하라」
#
#    클립의 유일한 길은 **Kling(higgsfield)** 이다 — 맥이든 폰이든 원격이든 같다:
#        ./scripts/gen-clips.sh output/drafts/{슬러그}
#
#    원격에서 higgsfield 가 안 열리면 **여기로 새지 말고** 토큰을 받아 온다
#    (`docs/USER-TASKS.md` P3 · `HIGGSFIELD_CREDENTIALS_JSON`). 그게 안 되면
#    클립을 굽지 못하는 것이고, 그 사실을 사장님께 말하는 것이 답이다.
#
#    왜 막나 — Veo 3.1 은 **초당 과금**이라 편당 값이 Kling 의 몇 배다
#    (ADR-0008: Veo 편당 $X vs Kling 편당 $X). 2026-09-16~20 에 원격에서
#    higgsfield 가 막혔다는 이유로 이 길을 열었고, 그 사흘에 값과 사고가 같이 왔다
#    (따옴표 대사 거절·화면에 구워진 한글 · `docs/LESSONS.md` §2).
#
#    본문은 **지우지 않고 남긴다** — 되살릴 일이 생기면 ADR 로 뒤집고 아래를 쓴다.
#    (옛 사용법: ./scripts/gen-veo.sh <입력이미지> <출력mp4> "<모션 설명(영문)>")

cat >&2 <<'MSG'
⛔ gen-veo.sh 는 폐기됐습니다 — 클립은 **항상 Kling** 입니다 (2026-09-20 사장님 지시).

   ./scripts/gen-clips.sh output/drafts/{슬러그}

   원격(폰·웹)에서 higgsfield 가 안 열리면 Veo 로 새지 말고 토큰을 받아 오세요:
   docs/USER-TASKS.md P3 (HIGGSFIELD_CREDENTIALS_JSON).
MSG
exit 1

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
# 🔴 **Veo 는 안 쓴다 — 클립 엔진은 Kling(higgsfield) 하나다** (2026-09-20 사장님 확정 ·
#    CLAUDE.md 「폰이든 맥이든 Kling」). 값이 근거다: 4초 클립 하나가 Kling $X ·
#    Veo fast $X 이다. 그리고 Veo 는 대사를 따옴표로 주면 ①거절하거나 ②화면에 자막을
#    구워 버린다(실측 「멁히후에?」 · docs/LESSONS.md §2).
#    🔴 **지우지 않고 잠근다** — 재고 편과 문서가 이 스크립트를 가리키고, 되살릴 날이 오면
#    배운 것(프롬프트 모양·초 고르기)이 여기 있어야 한다. 열려면 이유를 손으로 적어야 한다.
if [ "${ALLOW_VEO:-0}" != "1" ]; then
  echo "❌ Veo 는 쓰지 않습니다 — 클립은 Kling(higgsfield) 으로 굽습니다 (2026-09-20 사장님 확정)." >&2
  echo "   · 맥:   ./scripts/gen-clips.sh <편폴더>" >&2
  echo "   · 원격: 맥의 ~/.higgsfield-cli/credentials.json 을 HIGGSFIELD_CREDENTIALS_JSON 으로 (docs/USER-TASKS.md P3)" >&2
  echo "   그래도 돌려야 할 이유가 있으면 ALLOW_VEO=1 을 붙이고, 왜 열었는지 커밋 메시지에 적으세요." >&2
  exit 3
fi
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

TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
base64 -i "$IN" | tr -d '\n' > "$TMP/in.b64"
python3 - "$PROMPT" "$TMP" "${VEO_DURATION:-}" <<'PY'
import json,sys
tmp = sys.argv[2]
# 🔴 초를 밖에서 고를 수 있게 뒀다 (2026-09-20). Veo 는 **초당 과금**이라 8초 기본값으로
#    3초짜리 컷을 구우면 값이 두 배 넘게 나간다. VEO_DURATION 은 4·6·8 중 하나다.
#    안 주면 옛 동작 그대로다(API 기본).
# 🔴 `generateAudio` 는 **못 준다** — veo-3.1-fast 가 400 으로 거절한다
#    (「`generateAudio` isn't supported by this model」 · 2026-09-20 실측).
#    그래서 AI 소리가 딸려 온다. 합성기가 클립 오디오를 버리므로 화면에는 영향이 없다.
params = {'aspectRatio': '9:16'}
if sys.argv[3]:
    params['durationSeconds'] = int(sys.argv[3])
json.dump({
 'instances':[{
   'prompt': sys.argv[1] + ' No text, no letters, no subtitles, no watermark anywhere in the frame.',
   'image':{'bytesBase64Encoded':open(tmp + '/in.b64').read().strip(),'mimeType':'image/png'}
 }],
 'parameters': params
}, open(tmp + '/req.json','w'))
PY

OP=$(curl -s -X POST "$API/models/$MODEL:predictLongRunning?key=$KEY" \
  -H 'Content-Type: application/json' --data @"$TMP/req.json" | jq -r '.name // empty')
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
