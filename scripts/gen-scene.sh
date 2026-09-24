#!/usr/bin/env bash
# Little Tale 릴스 — 장면 이미지 생성 (Gemini · 참조 이미지 지원)
#
# gen-illustration.sh 와 다른 점:
#   · 화풍이 **크레용 파스텔이 아니라 플랫 카툰**이다 (제품 마스코트 밀리 화풍)
#   · **참조 이미지**를 넣어 캐릭터 외형을 고정한다 — 카드는 "장면"이 아니라 "캐릭터 참조"다
#   · 기본 비율 9:16
#
# 사용법:
#   ./scripts/gen-scene.sh <출력.png> "<장면(영문)>" [참조1[,참조2]] [비율] [배경모드]
#   배경모드: scene(기본) | cutout(마젠타 배경 — 누끼용)
set -euo pipefail

OUT="${1:?출력 파일 경로가 필요합니다}"
SCENE="${2:?장면 설명이 필요합니다}"
REF="${3:-}"
RATIO="${4:-9:16}"
BGMODE="${5:-scene}"

# 🔴 제품(.../wonder-words-ai/.env) 키로 폴백하지 않는다 — USER-TASKS U13.
#    마케팅이 제품 크레딧을 태우면 결제한 고객의 동화 생성이 막힌다(영구 429 사고 이력).
#    키가 없으면 조용히 빌려 쓰지 말고 여기서 멈춘다.
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
. "$ROOT/scripts/_resolve-py.sh"   # → $PY (PIL 있는 인터프리터)
ENV_FILE="${GEMINI_ENV_FILE:-$ROOT/.env}"
# 🔴 `|| true` 이 없으면 **아래 안내문을 못 찍고 죽는다** (2026-08-26 실측).
#    `.env` 가 아예 없으면 `grep` 은 **exit 2**(파일 없음)를 내고, `pipefail` 이 그걸
#    대입문의 종료값으로 올리면 `set -e` 가 여기서 스크립트를 끝낸다.
#    그래서 워크트리(`.env` 가 gitignore 라 안 따라온다)에서 돌렸을 때
#    **아무 말도 안 남기고 exit 2** 로 죽었다 — 부르는 쪽은 모델 거부와 구분할 수 없었다.
#    안내문을 썼으면 그 안내문이 나오는 길도 같이 열어 둔다.
KEY="${GEMINI_API_KEY:-$(grep -E '^GEMINI_API_KEY=' "$ENV_FILE" 2>/dev/null | head -1 | cut -d= -f2- | tr -d '"'"'"' \r' || true)}"
[ -z "$KEY" ] && { echo "❌ 마케팅 GEMINI_API_KEY 없음 → $ENV_FILE (docs/USER-TASKS.md U13)" >&2; exit 1; }
MODEL="${GEMINI_IMAGE_MODEL:-gemini-3.1-flash-image}"

# 밀리·선생님이 속한 제품 화풍. 크레용 질감이 아니라 굵은 아웃라인 플랫 카툰이다.
STYLE='ART STYLE (must match exactly):
Flat 2D cartoon illustration for a young children'"'"'s app.
Thick, even-weight dark brown outlines. Clean vector-like rounded shapes, no sketchy texture.
Soft pastel palette, rosy round cheeks, large simple expressive eyes, tiny simple mouth.
Gentle cel shading only — no realistic lighting, no gradients on skin, no 3D rendering.
Absolutely NO text, NO letters, NO numbers, NO watermark anywhere in the image.

🔴 EXPRESSION IS PART OF THE ACTING (2026-08-18):
The face must play the situation, not sit neutral. Eyebrows, eye shape, mouth line and cheeks
all change with the feeling — a guilty face, a scared face, a proud face and a forced polite
smile must be clearly different from each other. A neutral default face makes the whole scene
read as a label with no feeling. If the scene text names a feeling, the FACE must show it.

ANATOMY (strict — verify before finishing):
Every person has EXACTLY two arms, two hands, and two legs. Never draw a third arm or a spare sleeve.
When two people sit or lean close together, keep their bodies clearly separated by visible outlines —
do NOT merge their limbs, sleeves or clothing into one shape.
The two people MUST wear clearly contrasting clothing colours so their silhouettes never blend.'

# 🔴 화풍 오버라이드 (2026-08-25 신설 · 옵트인).
#    기본은 위 플랫 카툰이다 — 안 넘기면 아무것도 안 바뀐다.
#    벤치마크 편처럼 «편 하나가 통째로 다른 화풍»일 때만 SCENE_STYLE 로 통째 교체한다.
#    부분 수정이 아니라 통째 교체인 이유: 화풍은 조각으로 섞으면 반드시 어긋난다.
STYLE="${SCENE_STYLE:-$STYLE}"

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
  # 🔴 "bottom fifth" 는 틀린 수치였다 (2026-08-16 실측으로 정정).
  #    자막 박스 윗변이 y1345/1920 = **70% 지점**이고, 그 아래 인스타 UI가 하단 18%를 덮는다.
  #    그림자가 주인공인 편에서 자막이 그림자 몸통을 정통으로 가린 걸 보고 발견했다.
  #    → 중요한 것은 **위 70% 안에** 다 들어와야 한다.
  # 🔴 두 번 고쳤다 (2026-08-16 실측).
  #  ① "bottom fifth" 는 틀린 수치였다 — 자막 박스 윗변이 y1345/1920 = **70% 지점**이다.
  #     그림자가 주인공인 편에서 자막이 그림자 몸통을 정통으로 가린 걸 보고 발견했다.
  #  ② 🔴 고치면서 «앱 UI가 하단을 덮는다»고 적었더니 모델이 **그 UI를 그려 넣었다**
  #     (분홍 바 + 화살표·X 버튼). 화면 밖 사정을 프롬프트에 쓰면 모델이 화면 안에 그린다.
  #     → 이유를 설명하지 말고 **"거긴 빈 바닥이다"** 로만 말한다.
  # 🔴 세 번 고쳤다 (2026-08-16~17 실측).
  #  ① "bottom fifth" 는 틀린 수치였다 — 자막 박스 윗변이 y1345/1920 = **70% 지점**이다.
  #  ② 「앱 UI가 하단을 덮는다」고 적었더니 모델이 **그 UI를 그려 넣었다**(버튼·바).
  #     화면 밖 사정을 프롬프트에 쓰면 모델이 화면 안에 그린다.
  #  ③ 🔴 「하단 1/3은 빈 바닥」이라고 적었더니 **진짜로 비워버렸다.** 인물이 위로 몰려
  #     프레임 가장자리에 잘리고(팔만 떠 있는 컷까지 나왔다), 하단 40%가 정보량 0이 됐다.
  #     자막 박스는 70~77% 의 **얇은 띠**이고 폭도 글자만큼이다 — 아래를 비울 이유가 없다.
  #     → **얼굴을 띠 위에 두고, 아래는 몸통·바닥으로 자연스럽게 채운다.**
  COMP='COMPOSITION: tall vertical 9:16.
🔴 FACE PLACEMENT: keep every face in the UPPER HALF of the picture — a caption strip sits
across the 70-77% height line and would cover a face placed lower. Everything else (bodies,
arms, props, floor) may extend below that line; it is fine if the caption strip overlaps a
torso or the floor.
🔴 DO NOT leave the lower part of the picture empty — continue the scene naturally down to
the bottom edge with the character bodies, furniture and floor. An empty lower third looks
like a mistake.
🔴 KEEP FIGURES WHOLE: do not slice a person in half at the left or right edge, and never
show a floating disembodied arm or hand — if an adult appears, show enough of the torso for
the limb to belong to a body. Frame naturally, the way a picture book page is drawn.
Subject centered and large enough to read on a phone.

🔴 ONE of each person, ONCE. Never draw the same character twice in the picture, never
repeat a body, and never draw a headless or bodyless figure — every body has exactly one
head and every head has one body. Count the people before you finish.

🔴 NEVER draw any user interface: no buttons, no arrows, no icons, no bars, no panels,
no frames, no captions, no phone or screen edges. This is a plain illustration only.'

  # 🔴 F3 정보성 리스트 전용 구도 (2026-08-18 **전면 교정**).
  #
  # 초판은 「아이를 오른쪽에 두고 왼쪽 중간을 비운다」였다. **내가 레퍼런스를 잘못 읽었다** —
  # 판이 사람 몸통(흰 셔츠)을 덮는 것을 보고 「판이 인물과 겹치면 안 된다」로 읽었다.
  # 반대였다: 레퍼런스는 **얼굴만 판 위에 두고 몸통은 일부러 덮는다.** 흰 셔츠 위라
  # 판이 오히려 잘 보인다. 그래서 좌우 위치는 **무관**하고 필요한 제약은 하나다 —
  #
  #   🔴 **얼굴이 리스트 판 윗변(화면 40%)보다 위에 있어야 한다.**
  #
  # 판을 58%→78% 로 키우자 오른쪽에 있던 밀리 얼굴이 정통으로 덮였다.
  # 판이 작을 때는 안 겹쳐서 「통과」로 봤다 — **규격을 바꾸면 통과했던 것이 깨진다.**
  # `check-render.py` R11-9 가 머리 아랫변을 픽셀에서 재서 이걸 막는다.
  #
  # 쓰는 법: LAYOUT=list ./scripts/gen-scene.sh …
  if [ "${LAYOUT:-}" = "list" ]; then
    COMP="$COMP

🔴 LIST LAYOUT — the single hard rule: THE FACE MUST BE IN THE TOP THIRD.
Place the child so her HEAD AND FACE sit entirely ABOVE the 35% height line: the top of her
hair near 10-15% and the bottom of her chin ABOVE 35%. A wide information panel will be laid
over the middle of the picture (from 40% to 65% of the height, across most of the width), so
her CHEST AND BODY WILL BE COVERED — that is intended and fine. Nothing important may sit
between 40% and 65% of the height: no face, no hands, no key prop.
Left-right position is free — center or either side, whichever frames the action best.
Draw a complete, furnished room; do not leave areas blank."
  fi
else
  # 카드뉴스 CTA는 16:9 원본을 16:6 띠로 잘라 쓴다 — 세로 1/3이 날아간다.
  # 인물과 소품이 위아래로 퍼지면 책·손처럼 장면을 설명하는 것이 잘린다(2026-08-04 실측).
  COMP='COMPOSITION: balanced, subject clearly readable.
EVERY FACE MUST BE FULLY VISIBLE inside the frame, with clear empty margin above every head —
no head, face or hand may touch or be cut by any edge. When two people are in the scene,
BOTH faces must be complete and unobstructed. Keep the whole group within the middle of the frame.'
fi

# 🔴 훅(1장) 그림만 가로 세이프밴드 지시가 더 필요하다 — 렌더에서 4:5(1080×1350) 원본이
#    1080×960 밴드에 object-position:center 46%로 들어가며 위아래가 잘린다(아빠 얼굴
#    윗부분이 잘린 실측 사례). 비율 인자로는 못 가른다 — 카드뉴스 훅·CTA가 같은 16:9를 쓴다
#    (위 분기 참고). 출력 파일명 규칙({slug}-01-hook.png, cardnews-designer.md:26)으로
#    가른다 — 릴스 장면(scenes/cutN.png 등)엔 "hook"이 안 들어가 영향받지 않는다.
case "$(basename "$OUT")" in
  *hook*)
    COMP="$COMP

Compose for a horizontal safe band: keep every face and full body within the
CENTER 70% of the frame vertically — the top 15% and the bottom 15% will be
cropped off. Do not place important subject matter near the top or bottom edge."
    ;;
esac

# 구도 오버라이드 (같은 근거 · 옵트인). 컷마다 카메라가 다른 편에서 쓴다.
COMP="${SCENE_COMP:-$COMP}"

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
clothing, outline weight and overall art style. Do NOT copy its pose, background or composition.
🔴 A reference may be a MODEL SHEET that shows the same character several times from different
angles, plus a row of expression portraits. That grid is a reference layout, NOT a composition.
Draw ONE single illustration of ONE moment: never reproduce the sheet's grid, never split the
picture into panels or strips, never stack two versions of the scene, and never repeat the same
character within the picture. Take only WHO the character is from the sheet.
The reference is a cut-out sticker with a white border around it. That white border is NOT part of the
character — never draw a white outline, halo, sticker edge or die-cut rim around anyone in the scene.
People must sit directly in the room, with nothing separating them from the background."

# 🔴 **무대 판은 다른 칸이다** (2026-09-24 · ADR-0514). 위 REFNOTE 는 참조를 전부 «사람»으로
#    읽고 「배경은 베끼지 마라」라고 말한다 — 시트에는 옳은 말이다. 그런데 배경이 컷마다
#    갈리는 문제를 풀려면 **베껴야 하는 참조**가 하나 필요하다. 같은 칸에 두 뜻을 넣으면
#    모델이 어느 쪽을 읽을지 우리가 모른다(이 레포가 «자가 둘» 이라고 부르는 그 병이다).
#    👉 무대 판은 `SCENE_PLACE_REF` 로 따로 받고, 안내문도 따로다. 안 넘기면 한 글자도 안 바뀐다.
PLACENOTE="🔴 THE LAST ATTACHED REFERENCE IS NOT A PERSON — IT IS THE ROOM.
This episode stands in one single room, and every cut must be recognisably that same room.
From that last image take the ROOM ONLY: wall colour and what hangs on the walls, the floor,
the furniture and where each piece sits, the window and the light coming through it, and the
overall palette. Keep those the same as in that image.
It is drawn empty on purpose. The people of THIS cut come from the character references and
from the scene text — never from the room image, which has none.
Take nothing else from the room image: not its camera angle, not its framing, not its
composition. The scene text says where the camera stands inside that room.
🔴 The instruction above about ignoring a reference's background applies to the CHARACTER
references only. This last image IS the background you must keep."

# 참조는 쉼표로 여러 개 줄 수 있다 — 장면에 부모와 아이가 같이 나오면 둘 다 고정해야 한다.
# 하나만 주면 나머지 인물은 모델이 지어내고, 그 순간 캐스팅이 깨진다(2026-08-04 실측).
if [ -n "$REF" ]; then
  NAMES=""
  OLDIFS="$IFS"; IFS=','
  for r in $REF; do
    [ -f "$r" ] || { echo "❌ 참조 이미지 없음: $r"; exit 1; }
    NAMES="$NAMES $(basename "$r")"
  done
  IFS="$OLDIFS"
  echo "▶ 생성(참조:$NAMES) · $RATIO · $BGMODE"
else
  echo "▶ 생성(참조 없음) · $RATIO · $BGMODE"
fi

# 무대 판(선택) — 없으면 빈 문자열이라 아래 파이썬이 그냥 건너뛴다
PLACE="${SCENE_PLACE_REF:-}"
if [ -n "$PLACE" ]; then
  [ -f "$PLACE" ] || { echo "❌ 무대 판 없음: $PLACE" >&2; exit 1; }
  echo "  ↳ 무대 판: $(basename "$PLACE")"
fi

PROMPT="$PROMPT" REF="$REF" REFNOTE="$REFNOTE" PLACE="$PLACE" PLACENOTE="$PLACENOTE" RATIO="$RATIO" TMP="$TMP" "$PY" - <<'PY'
import base64, io, json, os
from PIL import Image

prompt, ref, note = os.environ["PROMPT"], os.environ["REF"], os.environ["REFNOTE"]
place, placenote = os.environ.get("PLACE", ""), os.environ.get("PLACENOTE", "")
parts = []

def attach(path):
    im = Image.open(path).convert("RGB")         # 알파는 참조에 불필요
    im.thumbnail((512, 512))
    buf = io.BytesIO(); im.save(buf, "JPEG", quality=88)
    parts.append({"inline_data": {"mime_type": "image/jpeg",
                                  "data": base64.b64encode(buf.getvalue()).decode()}})

refs = [r for r in ref.split(",") if r]
for r in refs:
    attach(r)
# 🔴 무대 판은 **맨 뒤**다 — 안내문이 「THE LAST ATTACHED REFERENCE」라고 가리키기 때문이다.
#    순서와 문구는 한 쌍이라 한쪽만 바꾸면 모델이 엉뚱한 참조를 방으로 읽는다.
if place:
    attach(place)

notes = []
if refs:
    notes.append(note)
    if len(refs) > 1:
        # 🔴 무대 판이 붙으면 «전부»가 아니라 «앞의 N 장»이다 — 아니면 이 문장이 방을
        #    사람으로 세고, 바로 아래 PLACENOTE 와 정면으로 싸운다.
        lead = ("The first %d reference images are one per character."
                if place else "There are %d reference images, one per character.") % len(refs)
        notes.append(lead + " Match EACH person in the scene "
                     "to their own reference — do not blend two references into one person, and do not give "
                     "one character another's hair, clothing or colours.")
if place and placenote:
    notes.append(placenote)
if notes:
    prompt = prompt + "\n\n" + "\n".join(notes)
parts.append({"text": prompt})

json.dump({"contents": [{"parts": parts}],
           "generationConfig": {"imageConfig": {"aspectRatio": os.environ["RATIO"]}}},
          open(os.environ["TMP"], "w"))
PY

# 🔴 **타임아웃을 반드시 건다** (2026-08-27 실측). 이 curl 에 시간 제한이 없어서 한 요청이
#    **15분 넘게 매달렸고**, 그동안 스크립트는 죽지도 끝나지도 않았다 — 로그는 「생성 중」에서
#    멈춰 있고 파일은 안 생기니 «실패»인지 «느린 것»인지 구분이 안 갔다. 매달리는 것은
#    실패보다 나쁘다(CLAUDE.md §9 — 안 터지고 조용히 틀리는 자리).
#    `--retry` 는 연결·5xx 만 다시 걸고, `--retry-all-errors` 없이 두어 400 은 그대로 올린다.
RESP="$(curl -s -X POST --max-time 180 --connect-timeout 20 --retry 2 --retry-delay 5 \
  "https://generativelanguage.googleapis.com/v1beta/models/${MODEL}:generateContent?key=${KEY}" \
  -H 'Content-Type: application/json' --data @"$TMP")" || {
  rm -f "$TMP"; echo "❌ Gemini 응답 없음 (타임아웃 180초) — 다시 도세요"; exit 1; }
rm -f "$TMP"

B64="$(printf '%s' "$RESP" | jq -r '
  [ .candidates[]?.content.parts[]? | (.inlineData.data // .inline_data.data) | select(. != null) ]
  | first // empty')"
if [ -z "$B64" ] || [ "$B64" = "null" ]; then
  echo "❌ 생성 실패. 응답 일부:"; printf '%s' "$RESP" | head -c 600; echo; exit 1
fi
printf '%s' "$B64" | base64 --decode > "$OUT"

# 🔴 Gemini는 **JPEG 바이트**를 준다. 그대로 `.png` 이름으로 저장하면 확장자와 내용이 어긋난다.
# 브라우저·ffmpeg는 내용을 스니핑해 읽으므로 렌더는 멀쩡해 보이고, **업로드받는 쪽만 조용히 실패**한다
# (2026-08-07: Higgsfield Kling의 start_image가 이 파일들로 3연속 failed. 원인 찾는 데 실험 3개 소요).
# 그래서 저장 직후 진짜 PNG로 정규화한다. 이미 PNG면 건드리지 않는다.
if [ "$(head -c 8 "$OUT" | od -An -tx1 | tr -d ' \n')" != "89504e470d0a1a0a" ]; then
  "$PY" - "$OUT" <<'PY'
import sys
from PIL import Image
p = sys.argv[1]
Image.open(p).convert("RGB").save(p, format="PNG")
PY
  echo "  · JPEG → PNG 정규화"
fi

# 🔴 레터박스 제거 — Gemini 는 요청한 비율을 안 지키고 **자기가 편한 비율로 그린 뒤
# 남는 곳을 단색으로 채운다**(2026-08-08 실측: cut1 하단 227px=16.5%, cut5 152px=11%).
# 그 빈 띠는 렌더·영상에서 그대로 늘어나 "사진이 잘렸다"로 보인다.
# 균일한 가장자리 띠를 잘라내고 요청 비율로 센터 크롭한다.
"$PY" - "$OUT" "$RATIO" <<'PY'
import sys
from PIL import Image

path, ratio = sys.argv[1], sys.argv[2]
im = Image.open(path).convert("RGB")
w, h = im.size
px = im.load()

def uniform_row(y):
    c0 = px[w // 2, y]
    return all(sum(abs(a - b) for a, b in zip(px[x, y], c0)) < 12
               for x in range(0, w, max(1, w // 40)))

top = 0
while top < h // 2 and uniform_row(top):
    top += 1
bot = h
while bot > h // 2 and uniform_row(bot - 1):
    bot -= 1

if top or bot != h:
    im = im.crop((0, top, w, bot))
    print(f"  · 레터박스 제거: 상단 {top}px · 하단 {h - bot}px")

# 요청 비율로 센터 크롭 (내용을 늘리지 않는다 — 늘리면 인물이 찌부된다)
try:
    rw, rh = (float(x) for x in ratio.split(":"))
    target = rw / rh
except Exception:
    target = None

if target:
    w2, h2 = im.size
    cur = w2 / h2
    if abs(cur - target) > 0.01:
        if cur > target:                      # 너무 넓다 → 좌우를 자른다
            nw = int(round(h2 * target))
            off = (w2 - nw) // 2
            im = im.crop((off, 0, off + nw, h2))
        else:                                  # 너무 좁다 → 위아래를 자른다
            nh = int(round(w2 / target))
            off = (h2 - nh) // 2
            im = im.crop((0, off, w2, off + nh))
        print(f"  · {ratio} 로 센터 크롭: {w2}x{h2} → {im.size[0]}x{im.size[1]}")

im.save(path, format="PNG")
PY

# cutout이면 마젠타를 투명으로 뺀다. 눈·분필에 마젠타가 없어서 안전한 키 색이다.
if [ "$BGMODE" = "cutout" ]; then
  CUT="${OUT%.png}-cut.png"
  # 배경색을 #FF00FF로 **고정 가정하지 않는다** — 모델이 자주색 등 근사값을 낼 때가 있다(아빠 실측).
  # 모서리 4곳을 샘플링해 실제 배경색을 알아내고 그걸 뺀다.
  # ⚠️ ffmpeg despill 금지 — 초록을 빼면 살구색이 분홍, 카키가 장미색으로 틀어진다(실측).
  "$PY" - "$OUT" "$CUT" <<'PY'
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

# 프롬프트를 그림 옆에 남긴다 — 없으면 "이 그림 어떻게 뽑았지"를 재현할 수 없다.
# (2026-08-04: CTA 그림을 다시 뽑으려는데 프롬프트가 어디에도 없어서 처음부터 다시 썼다.)
printf '%s\n\n--- 참조: %s · 비율: %s · 배경: %s\n' \
  "$SCENE" "${REF:-없음}" "$RATIO" "$BGMODE" > "${OUT%.png}.prompt.txt"
