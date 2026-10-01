#!/usr/bin/env bash
# 무대 판 — 편이 서는 «방»을 **사람 없이 한 장** 굽는다. 그 한 장이 모든 컷의 배경 참조다.
#
# 🔴 왜 생겼나 (2026-09-24 · ADR-0514 · 사장님 「영상 클립별로 배경 등이 잘 연결이 안 돼」).
#   같은 날 `meta.stage` 로 **글**을 한 곳에 모았다(`scene-prompt.stage_block` · PR #409).
#   그런데 배경이 안 이어지는 문제는 절반만 풀렸다 — **그림 쪽에 무대 칸이 없었기 때문이다.**
#
#   참조 배선을 전수로 읽어 보면 이 레포가 그림에 붙이는 참조는 셋인데 **셋 다 사람**이다:
#     ① 캐릭터 시트(`sheet_of`)        — 누가 나오나
#     ② 화풍 정본(style-anchors/*.png) — 어떤 화풍인가
#     ③ 배우 얼굴 띠(.anchor.face.*)   — 그 배우 얼굴이 맞나
#   방을 잡는 참조는 **한 장도 없다.** 그래서 컷마다 모델이 방을 새로 지었다.
#
#   🔴 그리고 반대 방향의 지시가 이미 박혀 있었다 — `gen-scene.sh` 의 REFNOTE 는
#      「Do NOT copy its pose, **background** or composition」이라고 말한다. 옳은 말이다
#      (시트의 배경을 베끼면 안 된다). 다만 그 말이 **참조 채널 전체**에 걸려 있어서,
#      배경을 «베껴야 하는» 참조를 그냥 끼워 넣으면 그 지시와 정면으로 싸운다.
#      👉 그래서 무대 판은 **다른 칸**(`SCENE_PLACE_REF`)으로 들어가고 안내문도 따로다.
#      한 칸에 두 뜻을 넣으면 그게 이 레포가 «자가 둘»이라고 부르는 그 병이다.
#
# 🔴 판에는 **참조를 안 붙인다.** 화풍 정본을 붙이면 화풍은 잡히지만 그 그림에 든 사람이
#   따라 들어올 수 있고, 판의 유일한 규칙이 «사람 0명»이다. 판이 잡는 것은 레이아웃과
#   색이지 화풍이 아니다 — 화풍은 컷을 구울 때 ②③ 이 그대로 잡는다.
#
# 쓰는 법:
#   ./scripts/gen-stage.sh <편 폴더>            # 없거나 무대 글이 바뀌었으면 굽는다
#   ./scripts/gen-stage.sh <편 폴더> --force    # 무조건 다시 굽는다 (판이 마음에 안 들 때)
#
# 🔴 `meta.stage` 가 없는 편은 **아무 일도 안 하고 0 으로 끝난다** — 재고는 한 글자도
#   안 바뀐다(소급 없음). `gen-scenes.sh` 가 굽기 전에 이걸 부른다.
set -euo pipefail

DIR="${1:?편 폴더가 필요합니다 (예: output/drafts/2026-10-04-물줘)}"
FORCE="${2:-}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SB="$DIR/storyboard.json"
[ -f "$SB" ] || { echo "❌ storyboard.json 없음: $SB" >&2; exit 1; }

PLATE="$DIR/scenes/.stage.png"
SRCF="$DIR/scenes/.stage.src"

# 무대 글을 읽는다 — 경로에 한글이 있으므로 환경변수로 넘긴다(인용 사고 방지)
STAGE="$(SB="$SB" python3 -c '
import json, os
d = json.load(open(os.environ["SB"], encoding="utf-8"))
print(str(((d.get("meta") or {}).get("stage") or "")).strip())
')"

if [ -z "$STAGE" ]; then
  echo "· 무대 없음(meta.stage) — 판을 굽지 않습니다: $(basename "$DIR")"
  exit 0
fi

# 🔴 무대 «글»이 바뀌면 판도 따라간다. 안 따라가면 판이 화석이 되고, 그 화석이
#    글을 이긴다 — 앵커가 색 자물쇠를 이겼던 그 사고(ADR-0246)와 같은 자리다.
HASH="$(printf '%s' "$STAGE" | shasum | cut -c1-12)"
if [ "$FORCE" != "--force" ] && [ -s "$PLATE" ] && [ "$(cat "$SRCF" 2>/dev/null || echo)" = "$HASH" ]; then
  echo "· 무대 판 그대로 ($HASH) — $(basename "$PLATE")"
  exit 0
fi

mkdir -p "$DIR/scenes"

# 🔴 **무대 판도 3D 로 굽는다** (2026-10-01 · 사장님 「2편은 배경 때문에 3D 가 아닌데」).
#    `gen-scene.sh` 의 기본 화풍 블록은 「**첨부된 참조**에서 렌더링 기법을 가져와라」인데
#    이 스크립트는 참조 없이(`""`) 부른다 — 그러면 가져올 데가 없어서 **평면 일러스트로
#    떨어진다.** 즉 무대 판은 **구조상 항상 2D** 였고, 그 판이 모든 컷의 배경 참조라
#    환경이 넓은 컷(마트 계산대)에서는 **배우 시트(3D)보다 그 판이 이겼다.**
#    👉 편이 `meta.cast: "3d"` 면 **참조에 기대지 않는** 3D 화풍을 직접 준다.
#    `gen-scene.sh` 가 `SCENE_STYLE` 을 보면 기본 블록 대신 그걸 쓴다(그 파일 60행).
CAST3D="$(python3 - "$DIR" <<'CASTPY'
import json, os, sys
try:
    m = json.load(open(os.path.join(sys.argv[1], "storyboard.json"), encoding="utf-8")).get("meta") or {}
    print("1" if str(m.get("cast") or "") == "3d" else "")
except Exception:
    print("")
CASTPY
)"
if [ -n "$CAST3D" ]; then
  export SCENE_STYLE='ART STYLE — Pixar-quality 3D animation render.
Real volumetric geometry with depth, soft global illumination, materials with visible
thickness and texture (wood grain, fabric weave, brushed metal, tile sheen), cinematic soft
key light with a warm rim, gentle contact shadows where every object meets the floor.
🔴 NO outlines, NO cel-shading, NO flat vector fills — this is a rendered 3D set, never a
flat illustration and never a sticker. Soft pastel palette, shallow depth of field at the back.
Absolutely NO text, NO letters, NO numbers, NO watermark anywhere in the image.'
fi

PROMPT="THE ROOM ONLY — this is a place plate, not a scene. Nothing happens in it.

🔴 NO PEOPLE. Not one person, not a hand, not a face, not a silhouette, no pets.
   The room is empty. A picture with a person in it is a failed plate.
🔴 NO TEXT, NO letters, NO numbers anywhere.

Draw the room below as ONE single illustration at normal standing eye level, far enough back
that the LAYOUT reads: the walls and what hangs on them, the floor, every piece of furniture
and where each piece sits, the window and the light coming through it.
Keep the palette calm and consistent — this one image is the colour and layout reference that
every cut of this episode will be drawn against.

THE ROOM:
$STAGE"

echo "▶ 무대 판 굽기 · $(basename "$DIR") · $HASH"

# 🔴 **제자리에 바로 굽지 않는다** — 굽다 반쯤 죽으면 깨진 판이 그 자리에 남고,
#    부르는 쪽(`gen-scenes.sh`)의 자는 `[ -s ]` 라 **깨진 판을 «있다»로 읽는다.**
#    옛 판이 있던 편이면 더 나쁘다: 멀쩡하던 판을 반쯤 덮고 끝난다.
#    👉 임시로 굽고, 나온 걸 확인한 뒤에 **옮긴다.** 영수증(`.src`)은 그다음이다.
TMPP="$DIR/scenes/.stage.tmp.$$.png"
# 🔴 `gen-scene.sh` 는 그림 옆에 프롬프트 사본(`*.prompt.txt`)도 남긴다 — 임시 이름으로
#    구우면 그 사본도 임시 이름이라 **치우지 않으면 폴더에 쌓인다.** 치우는 건 둘 다다.
TMPT="${TMPP%.png}.prompt.txt"
trap 'rm -f "$TMPP" "$TMPT"' EXIT INT TERM

if ! ./scripts/gen-scene.sh "$TMPP" "$PROMPT" "" 9:16 scene; then
  echo "❌ 무대 판을 못 구웠습니다 — 이 편의 컷을 구우면 배경이 컷마다 갈립니다" >&2
  exit 1
fi
[ -s "$TMPP" ] || { echo "❌ 무대 판이 비었습니다: $TMPP" >&2; exit 1; }

mv "$TMPP" "$PLATE"
# 프롬프트 사본은 판 옆에 남긴다 — 「이 판이 왜 이렇게 나왔나」의 유일한 증거다
[ -f "$TMPT" ] && mv "$TMPT" "$DIR/scenes/.stage.prompt.txt"
printf '%s' "$HASH" > "$SRCF"
echo "✅ 무대 판: $PLATE"
