#!/usr/bin/env bash
# 무대 판 배선 검증 — 굽지 않고 **실제 본문**을 떼어내 돌린다 (ADR-0514).
#
# 🔴 왜 생겼나: 무대 판은 «참조 한 장»이라 배선이 틀려도 **아무것도 안 터진다.**
#    방이 안 붙은 채로 그림이 다 나오고, 사람이 완성본을 봐야 배경이 갈린 걸 안다 —
#    사장님이 「영상 클립별로 배경이 잘 연결이 안 돼」라고 말해서야 알았던 그 자리다.
# 🔴 사본을 시험하지 않는다 — `gen-scene.sh` 의 파이썬 본문을 그대로 떼어 돌린다
#    (`gen-scenes.test.sh` 의 `sheet_of` 와 같은 방식). 복사해 두면 원본이 바뀌어도 초록이다.
set -uo pipefail
cd "$(dirname "$0")/.."
. scripts/_resolve-py.sh    # → $PY (PIL 있는 인터프리터)
FAIL=0
t()   { if [ "$2" = "$3" ]; then echo "  ✓ $1"; else echo "  ✗ $1 — 기대 '$3' 받음 '$2'"; FAIL=1; fi; }
has() { if grep -qF "$2" "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 없다: '$2'"; FAIL=1; fi; }
no()  { if grep -qF "$2" "$3"; then echo "  ✗ $1 — 있으면 안 된다: '$2'"; FAIL=1; else echo "  ✓ $1"; fi; }

echo "▶ 안내문이 «맨 뒤가 방»이라고 말하나"
has "방이라고 못박는다"          "THE LAST ATTACHED REFERENCE IS NOT A PERSON" scripts/gen-scene.sh
has "무엇을 베끼는지 말한다"      "take the ROOM ONLY"                          scripts/gen-scene.sh
has "사람은 여기서 안 온다"       "never from the room image"                   scripts/gen-scene.sh
has "구도는 안 베낀다"           "not its camera angle"                        scripts/gen-scene.sh
has "REFNOTE 와의 충돌을 푼다"    "applies to the CHARACTER"                    scripts/gen-scene.sh
echo "▶ 원래 있던 지시도 살아 있나 (덮어쓰기 사고 방지)"
has "시트 배경은 여전히 금지"     "Do NOT copy its pose, background or composition" scripts/gen-scene.sh

# gen-scene.sh 의 «참조 → 요청 본문» 본문을 그대로 떼어 돌린다
probe() {  # probe <사람참조 수> <무대판 있나 0|1> → "이미지수 텍스트파일"
  NREF="$1" WANT_PLACE="$2" "$PY" - <<'PY'
import base64, io, json, os, re, sys, tempfile
from PIL import Image
src = io.open("scripts/gen-scene.sh", encoding="utf-8").read()
i = src.index('prompt, ref, note = os.environ["PROMPT"]')
j = src.index('parts.append({"text": prompt})', i) + len('parts.append({"text": prompt})')
block = src[i:j]

d = tempfile.mkdtemp()
def png(path, size):
    Image.new("RGB", size, (200, 100, 50)).save(path); return path
refs = [png(os.path.join(d, "c%d.png" % k), (40, 40)) for k in range(int(os.environ["NREF"]))]
place = png(os.path.join(d, "stage.png"), (64, 32)) if os.environ["WANT_PLACE"] == "1" else ""

# 안내문은 «원본이 쓰는 그 값»을 써야 한다 — 시험용 문구를 지어내면 짝이 갈린다
def shell_var(name):
    m = re.search(r'^%s="((?:[^"\\]|\\.)*)"' % name, src, re.M | re.S)
    return m.group(1)

os.environ.update({"PROMPT": "SCENE_TEXT_HERE", "REF": ",".join(refs),
                   "REFNOTE": shell_var("REFNOTE"), "PLACE": place,
                   "PLACENOTE": shell_var("PLACENOTE")})
ns = {"base64": base64, "io": io, "json": json, "os": os, "Image": Image}
exec(block, ns)
parts = ns["parts"]
imgs = [p for p in parts if "inline_data" in p]
out = os.path.join(d, "text.txt")
io.open(out, "w", encoding="utf-8").write(parts[-1]["text"])
# 맨 뒤 이미지의 크기 — 무대 판이 진짜 맨 뒤에 붙었나
last = Image.open(io.BytesIO(base64.b64decode(imgs[-1]["inline_data"]["data"]))).size if imgs else (0, 0)
print("%d %dx%d %s" % (len(imgs), last[0], last[1], out))
PY
}

echo "▶ 무대 판이 없으면 — 전과 한 글자도 안 바뀐다"
R="$(probe 2 0)"; set -- $R
t   "사람 참조 2장만 붙는다"      "$1"            "2"
t   "맨 뒤는 사람 참조(40x40)"     "$2"            "40x40"
has "머릿수 문장은 옛 그대로"      "There are 2 reference images, one per character." "$3"
no  "방 얘기가 안 샌다"           "THE LAST ATTACHED REFERENCE"                      "$3"

echo "▶ 무대 판이 붙으면 — 맨 뒤 · 사람 머릿수는 그대로 2"
R="$(probe 2 1)"; set -- $R
t   "이미지가 셋이다"             "$1"            "3"
t   "🔴 맨 뒤가 무대 판(64x32)"    "$2"            "64x32"
has "앞의 둘만 사람이라고 센다"    "The first 2 reference images are one per character." "$3"
no  "🔴 방을 사람으로 세지 않는다" "There are 2 reference images"                       "$3"
has "방 안내문이 들어갔다"         "THE LAST ATTACHED REFERENCE IS NOT A PERSON"        "$3"

echo "▶ 사람 참조가 하나면 머릿수 문장 자체가 없다 (옛 동작 유지)"
R="$(probe 1 1)"; set -- $R
t   "이미지가 둘이다"             "$1"            "2"
t   "맨 뒤가 무대 판"             "$2"            "64x32"
no  "머릿수 문장 없음"            "reference images are one per character"  "$3"
has "방 안내문은 있다"            "IT IS THE ROOM"                         "$3"

echo "▶ 🔴 사람 참조가 0이어도 방 안내문은 붙는다 (옛 코드는 통째로 건너뛰었다)"
R="$(probe 0 1)"; set -- $R
t   "이미지가 하나다"             "$1"            "1"
has "방 안내문이 붙는다"          "IT IS THE ROOM"                         "$3"
no  "사람 안내문은 안 붙는다"      "MODEL SHEET"                            "$3"

echo "▶ gen-scenes 배선 — 끝 그림에만 붙고, 무대 없는 편엔 안 붙는다"
has "판을 굽고 나서 컷을 굽는다"   './scripts/gen-stage.sh "$DIR"'                       scripts/gen-scenes.sh
has "판이 없으면 빈 문자열"        '[ -s "$STAGE_PLATE" ] || STAGE_PLATE=""'             scripts/gen-scenes.sh
has "호출에 넘긴다"               'SCENE_PLACE_REF="$PLACE" ./scripts/gen-scene.sh'     scripts/gen-scenes.sh
has "시작 그림엔 안 붙인다"        'PLACE=""'                                            scripts/gen-scenes.sh
has "무대 글이 바뀌면 판도 바뀐다" 'shasum'                                              scripts/gen-stage.sh
has "판엔 사람이 없다"            "NO PEOPLE"                                           scripts/gen-stage.sh
has "무대 없는 편은 0 으로 끝난다" "판을 굽지 않습니다"                                    scripts/gen-stage.sh

[ $FAIL -eq 0 ] && echo "✅ 전부 통과" || { echo "❌ 실패 있음"; exit 1; }
