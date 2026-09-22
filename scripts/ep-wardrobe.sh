#!/usr/bin/env bash
# 🔴 **편별 의상 시트** — 그 편의 엄마(아빠)를 «그 편 옷»으로 한 장 굽는다.
#
# 왜 필요한가 (2026-09-22 실측 · 사장님 「2번째 이미지에서 엄마 옷이 달라졌다」):
#   캐스팅 시트는 엄마를 **노란 가디건 + 민트 원피스**로 그려 놓았다. 편이 「이 편에서
#   짙은 남색 파자마」라고 글로 말해도, 엄마를 **크게** 그리는 컷에서는 시트 그림이
#   글을 이긴다 — 이 도구의 성질이다(`The anchor IMAGE outranks any written style
#   description`). 한 편 안에서 컷1·3 은 파자마인데 컷2 만 가디건으로 나왔다.
#   무시할 옷을 이름으로 짚어도 안 됐다. **그림은 그림으로만 이긴다.**
#
#   👉 그래서 편마다 «그 편 옷을 입은 엄마» 한 장을 굽고, 그 편의 엄마 컷에는
#      캐스팅 시트 대신 그 장을 붙인다. 얼굴·머리는 시트에서 오고(그 장을 시트로
#      만들었으니) 옷은 편의 것이 된다. 편당 1장 · $X.
#
# 사용법:  ./scripts/ep-wardrobe.sh <편 폴더> [엄마|아빠]
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DIR="${1:?편 폴더를 주세요}"; WHO="${2:-엄마}"
[ -d "$DIR" ] || { echo "❌ 폴더가 없습니다: $DIR"; exit 2; }

OUT="$DIR/scenes/.wardrobe-$WHO.png"
mkdir -p "$DIR/scenes"

# 편이 정한 옷을 props 에서 뽑는다
OUTFIT="$(WHO="$WHO" python3 - "$DIR" <<'PY'
import json, os, re, sys
m = (json.load(open(os.path.join(sys.argv[1], "storyboard.json"), encoding="utf-8")).get("meta") or {})
who = os.environ["WHO"]
t = str(m.get("props") or "")
# 「엄마(…)는 이 편에서 <옷> 를 입고」
mm = re.search(who + r"\([^)]*\)는 이 편에서 (.+?) 를 입고", t)
print(mm.group(1).strip() if mm else "")
PY
)"
[ -n "$OUTFIT" ] || { echo "ⓘ $WHO 의 편별 의상이 meta.props 에 없습니다 — 건너뜁니다"; exit 0; }

SHEET="$ROOT/brand/assets/character/sheets/3d/$([ "$WHO" = "아빠" ] && echo dad || echo mom).png"
[ -f "$SHEET" ] || { echo "❌ 3D 시트가 없습니다: $SHEET"; exit 2; }

EN="$([ "$WHO" = "아빠" ] && echo "the FATHER" || echo "the MOTHER")"
SCENE="A character turnaround sheet of ${EN} standing against a plain pale grey studio backdrop, \
full body, front view, arms relaxed at her sides, neutral calm expression, looking at the camera. \
🔴 TAKE HER FACE, HAIR AND BODY EXACTLY FROM THE ATTACHED SHEET — same face shape, same eyes, \
same shoulder-length wavy brown hair. 🔴 BUT SHE IS WEARING DIFFERENT CLOTHES: ${OUTFIT}. \
She is NOT wearing the yellow cardigan, the mint dress or the pale yellow shoes from the attached \
sheet — those garments do not exist in this picture. Draw the new outfit clearly and completely, \
head to feet. Same Pixar-quality 3D render, soft even studio light, gentle contact shadow on the \
floor. No text, no numbers, no labels anywhere."

echo "▶ $WHO 의상 시트 · $(basename "$DIR")"
echo "   옷: $OUTFIT"
"$ROOT/scripts/gen-scene.sh" "$OUT" "$SCENE" "$SHEET" "3:4" >/dev/null 2>&1 \
  && echo "   ✅ $OUT" \
  || { echo "   ❌ 의상 시트 생성 실패"; exit 1; }
