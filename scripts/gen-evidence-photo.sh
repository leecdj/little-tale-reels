#!/usr/bin/env bash
# 브리프 표지·근거 장에 쓰는 **사진 판** 이미지 한 장 (Gemini · 사실적 화풍)
#
# 왜 따로 있나 (2026-09-04):
#   `gen-scene.sh` 는 밀리 화풍(플랫 카툰)을 **강제**한다 — 릴스·밀리 카드뉴스의 배우를
#   고정하는 게 그 스크립트의 일이라 그게 맞다. 그런데 브리프 표지는 반대다:
#   지면이 «종이·잉크·숫자»고 화자가 실명 전문가라, 카툰이 얹히면 **트랙이 섞여 보인다.**
#   파일럿(2026-09-06 질문중심)의 교실 사진이 그래서 손으로 만들어졌는데 **스크립트가
#   안 남아** 다음 편이 같은 일을 처음부터 다시 하게 됐다 — 그래서 여기 남긴다.
#
# 🔴 우리가 생성한 이미지만 쓴다. 남의 사진·기사 화면은 안 된다
#    (`brand/assets/evidence/README.md`). 생성물이라 제3자 권리가 없고, `rights` 에
#    그렇게 적는다 — `check-brief.py` E14 가 «적었나»를 본다.
# 🔴 **사람 얼굴을 넣지 않는다.** 절대룰 6 은 아이 얼굴 수집을 막는 규칙이지만, 지면에
#    실존해 보이는 아이 얼굴이 뜨면 부모가 «누구 아이지»를 먼저 묻는다. 빈 공간이
#    사람보다 세다 — 파일럿의 «빈 교실»이 그걸로 골라진 구도다.
#
# 사용법:
#   ./scripts/gen-evidence-photo.sh <출력.jpg|png> "<장면(영문)>" [비율]
#   예: ./scripts/gen-evidence-photo.sh brand/assets/evidence/home-dinner-table.jpg \
#         "an empty Korean family dining table at dusk, warm lamp light" 4:5
set -euo pipefail

OUT="${1:?출력 파일 경로가 필요합니다 — 예: brand/assets/evidence/home-dinner-table.jpg}"
SCENE="${2:?장면 설명(영문)이 필요합니다}"
RATIO="${3:-4:5}"

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
. "$ROOT/scripts/_resolve-py.sh"   # → $PY
ENV_FILE="${GEMINI_ENV_FILE:-$ROOT/.env}"
# 🔴 `|| true` — `.env` 가 없으면 grep 이 exit 2 를 내고 set -e 가 **안내문 전에** 죽인다
#    (gen-scene.sh 가 2026-08-26 에 워크트리에서 그렇게 조용히 죽었다).
KEY="${GEMINI_API_KEY:-$(grep -E '^GEMINI_API_KEY=' "$ENV_FILE" 2>/dev/null | head -1 | cut -d= -f2- | tr -d '"'"'"' \r' || true)}"
[ -z "$KEY" ] && { echo "❌ 마케팅 GEMINI_API_KEY 없음 → $ENV_FILE (docs/USER-TASKS.md U13)" >&2; exit 1; }
MODEL="${GEMINI_IMAGE_MODEL:-gemini-3.1-flash-image}"

STYLE='PHOTOGRAPHY (must match exactly):
Photorealistic editorial photograph. Natural available light, soft shadows.
Calm, warm, documentary feel — like a quiet magazine spread. Muted natural palette.
Shallow-to-medium depth of field. Clean composition with generous empty space.
NO people, NO faces, NO hands, NO text, NO logos, NO watermarks, NO illustration.'

"$PY" - "$KEY" "$MODEL" "$OUT" "$SCENE" "$STYLE" "$RATIO" <<'PY'
import base64, json, os, sys, urllib.request

key, model, out, scene, style, ratio = sys.argv[1:7]
prompt = f"{style}\n\nSCENE:\n{scene}\n\nAspect ratio: {ratio}."
url = (f"https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent"
       f"?key={key}")
body = {"contents": [{"parts": [{"text": prompt}]}],
        "generationConfig": {"responseModalities": ["IMAGE"],
                             "imageConfig": {"aspectRatio": ratio}}}
req = urllib.request.Request(url, data=json.dumps(body).encode(),
                             headers={"Content-Type": "application/json"})
try:
    with urllib.request.urlopen(req, timeout=180) as r:
        d = json.load(r)
except urllib.error.HTTPError as e:
    sys.exit(f"❌ Gemini 거부 ({e.code}) — {e.read().decode('utf-8', 'replace')[:400]}")

# 🔴 «키 없음»과 «모델이 안 그려줌»을 구분해서 말한다 — gen-scenes.sh 가 2026-08-26 에
#    둘 다 `❌` 한 글자로 찍어서 원인을 못 좁혔다.
for c in d.get("candidates") or []:
    for p in (c.get("content") or {}).get("parts") or []:
        b = p.get("inlineData") or p.get("inline_data")
        if b and b.get("data"):
            os.makedirs(os.path.dirname(os.path.abspath(out)) or ".", exist_ok=True)
            open(out, "wb").write(base64.b64decode(b["data"]))
            print(f"✅ {out}")
            sys.exit(0)
sys.exit("❌ 모델이 이미지를 안 냈다 (안전 필터일 수 있다) — 장면 설명을 바꿔 보세요:\n"
         + json.dumps(d, ensure_ascii=False)[:500])
PY

echo "   👤 brief.json 의 photo.rights 에 이렇게 적으세요:"
echo "      \"우리가 생성한 이미지 (gen-evidence-photo.sh · Gemini) — 제3자 권리 없음\""
