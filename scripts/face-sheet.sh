#!/usr/bin/env bash
# 표정 대조표 — 컷마다 클립에서 얼굴 4단계를 뽑아 가로로 붙인다.
#
# 🔴 왜 생겼나 (2026-08-18 · 내가 두 컷을 거꾸로 판정했다):
# 층 2 검수에 「표정」 칼럼을 만들고 **정지 끝 그림(scenes/cutN.png)을 보고** 채웠다.
# 결과가 둘 다 틀렸다:
#   · cut6「억지 미소」→ 🔺「진짜 웃음으로 읽힌다」로 반려했다. **클립을 보니 맞는 컷이었다** —
#     0~3.3초는 입이 일자, 4.8초에 **눈썹은 처진 채 입만** 올라간다. 그게 억지 미소다.
#   · cut3「안 무서운 척」→ 표정 지시가 프롬프트에 있었으니 됐다고 봤다. **클립 마지막이 웃는다.**
#     겁이 남은 얼굴로 끝나야 하는 컷이 미소로 끝났다 — 정지 그림에는 안 보였다.
#
# 원인은 판정 실력이 아니라 **판정 대상**이다:
#
#   🔴 **「억지 미소」·「안 무서운 척」 같은 섞인 감정은 정지 한 장에 존재하지 않는다.**
#      두 표정의 «차이»가 감정이므로, 볼 것은 그림이 아니라 **전환**이다.
#
# 그래서 이 스크립트가 컷마다 4단 대조표를 굽고, `check-layer2.py` 가 **이 파일이 없으면
# 표정 판정을 받아주지 않는다.** 정지 그림으로 판정하는 길을 아예 막는다.
#
# 얼굴만 크게 잘라낸다 — 전신을 400px 로 줄이면 입꼬리·눈썹이 몇 픽셀이 되어 안 보인다
# (실측: 그래서 처음에 정지 그림으로 판정했다).
#
# 사용법: ./scripts/face-sheet.sh output/drafts/{슬러그}
# 결과:   {폴더}/faces/cutN.png  (4단 가로) · 없는 클립은 건너뛴다
set -euo pipefail
. "$(cd "$(dirname "$0")" && pwd)/_resolve-py.sh"   # → $PY (PIL 있는 인터프리터 · 2026-08-19 다섯 번째 같은 병)
DIR="${1:?폴더 경로가 필요합니다}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; cd "$ROOT"
# 🔴 클립이 없으면 **정지 두 장(시작·끝)으로 2단 대조표**를 굽는다 (2026-08-18 신설).
#    왜: 4단 대조표는 클립에서 뽑는데, 클립 관문(gate-clips)이 그 표를 요구했다 —
#    «표정을 보려면 클립을 태워야 하고, 클립을 태우려면 표정을 봐야 하는» 순환이었다.
#    그래서 표정 문제를 **크레딧을 태운 뒤에야** 발견했고 그때마다 그림·클립을 다시 만들었다
#    (사용자 지적: "표정이랑 이런거 다 다시 생성하잖아 — 그래서 스토리보드 단계가 중요한 거야").
#    2단으로는 «섞인 감정»을 못 보지만 «시작이 이미 도착해 있다»·«둘이 똑같다»·«방향이 반대다»는 잡힌다.
# 🔴 클립 목록은 `_clip_path.py` 가 준다 — 여기서 glob 을 박으면 또 갈린다 (2026-08-28).
#    전에는 `clips/v-*.mp4` 만 봤는데 2026-08-27(`d7ebcb8`)부터 굽는 쪽은 `cut{n}.mp4` 다.
#    그래서 새 편은 클립이 있는데도 **늘 «없다»** 로 읽혀 4단 대조표를 영영 못 굽고
#    2단으로만 떨어졌다 — `check-layer2.py` 가 요구하는 그 표를 만들 길이 없었다.
CLIPS="$(python3 "$ROOT/scripts/_clip_path.py" "$DIR" 2>/dev/null || true)"
if [ ! -d "$DIR/clips" ] || [ -z "$CLIPS" ]; then
  echo "⚠️ 클립이 아직 없습니다 — **정지 2단**(시작→끝)으로 굽습니다. 클립이 나오면 다시 돌려 4단으로 덮으세요."
  DIR="$DIR" CROP_H="${CROP_H:-720}" "$PY" - <<'PY2'
import os, glob, re
from PIL import Image
import numpy as np

D = os.environ["DIR"]; CH = int(os.environ["CROP_H"])
out = os.path.join(D, "faces"); os.makedirs(out, exist_ok=True)
n = 0
for end in sorted(glob.glob(os.path.join(D, "scenes", "cut*.png"))):
    b = os.path.basename(end)
    if not re.fullmatch(r"cut\d+\.png", b):
        continue
    cid = b[3:-4]
    start = os.path.join(D, "scenes", f"cut{cid}-a.png")
    if not os.path.exists(start):
        continue
    ims = []
    for p in (start, end):
        im = Image.open(p).convert("RGB")
        a = np.asarray(im)
        r, g, bl = a[:, :, 0].astype(int), a[:, :, 1].astype(int), a[:, :, 2].astype(int)
        hair = (r > 200) & (g > 80) & (g < 150) & (bl < 100)   # check-render.py 와 같은 머리색
        rows = np.where(hair.sum(axis=1) > 8)[0]
        top = max(0, int(rows[0]) - 40) if len(rows) else 60
        top = min(top, max(0, im.height - CH))
        crop = im.crop((0, top, im.width, min(im.height, top + CH)))
        h = 400
        ims.append(crop.resize((int(crop.width * h / crop.height), h)))
    sheet = Image.new("RGB", (sum(i.width + 6 for i in ims), 400), (255, 255, 255))
    x = 0
    for i in ims:
        sheet.paste(i, (x, 0)); x += i.width + 6
    sheet.save(os.path.join(out, f"cut{cid}.png"))
    print(f"  ✓ cut{cid}  정지 2단 (시작 → 끝)")
    n += 1
print(f"✅ {out}/ · {n}컷 — 🔴 2단은 «도착점»만 봅니다. 섞인 감정은 클립 4단에서 다시 보세요")
PY2
  exit $?
fi

OUT="$DIR/faces"; mkdir -p "$OUT"
STEPS="${STEPS:-4}"          # 몇 단계로 볼까 — 4단이면 전환의 앞·중·뒤가 잡힌다
CROP_H="${CROP_H:-720}"      # 잘라낼 높이 — 얼굴이 화면을 채울 만큼
# 🔴 자르는 **위치는 컷마다 찾는다.** 처음엔 「얼굴은 상단 1/3」이라 보고 y=60 에 박았는데
#    cut0(훅 컷)은 인물이 아래쪽에 있어 **정수리도 안 잡혔다** — 빈 벽 4장이 나왔다.
#    LIST LAYOUT 컷만 얼굴이 35% 위에 있다는 보장이 있고, 훅·착지 컷엔 그 규칙이 안 걸린다.
#    그래서 `check-render.py` 의 머리색 판정을 그대로 빌려 **주황 머리 윗변**을 찾는다.
# 🔴 **루프 안의 `ffmpeg` 은 `-nostdin` 이 필수다** (2026-09-02 실측).
#    이 루프는 `done <<< "$CLIPS"` 로 컷 목록을 **stdin** 에서 읽는데, ffmpeg 은 기본으로
#    stdin 을 읽는다. 그래서 컷 하나를 처리할 때마다 ffmpeg 이 **다음 줄을 삼켰고**,
#    11컷 중 짝수 6컷(0·2·4·6·8·10)만 대조표가 나왔다.
#    🔴 그런데 스크립트는 «✅ 6컷» 으로 **성공하며** 끝난다 — 빠진 줄이 어디로 갔는지
#    아무 데도 안 적힌다. ship-check 의 「표정 대조표가 6/18」이 아니었으면 못 봤다.
#    (CLAUDE.md §9 — 안 터지고 조용히 틀리는 자리)
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
N=0

while IFS=$'\t' read -r ID CLIP; do
  [ -n "${CLIP:-}" ] && [ -f "$CLIP" ] || continue
  # 🔴 클립 길이를 **읽어서** 나눈다. 5초로 가정하면 안 된다 — Kling 은 5.04초를 준다.
  D="$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$CLIP" | tr -d '\n')"
  [ -n "$D" ] || { echo "  ⚠️ cut$ID: 길이를 못 읽었다 — 건너뛴다"; continue; }

  # 머리 위치를 먼저 찾는다 — 중간 프레임 한 장을 통째로 뽑아 주황 머리 윗변을 잰다
  ffmpeg -nostdin -v error -y -ss "$(python3 -c "print(round($D/2,2))")" -i "$CLIP" -frames:v 1 \
    "$TMP/$ID-probe.png" 2>/dev/null || true
  CROP_Y="$(P="$TMP/$ID-probe.png" H="$CROP_H" "$PY" - <<'PY'
import os, sys
sys.path.insert(0, "scripts")
try:
    from PIL import Image
    import numpy as np
    im = Image.open(os.environ["P"]).convert("RGB")
    a = np.asarray(im)
    r, g, b = a[:, :, 0].astype(int), a[:, :, 1].astype(int), a[:, :, 2].astype(int)
    # check-render.py 와 **같은 머리색 판정**을 쓴다 (HAIR_R/HAIR_G/HAIR_B)
    hair = (r > 200) & (g > 80) & (g < 150) & (b < 100)
    rows = np.where(hair.sum(axis=1) > 8)[0]
    if len(rows) == 0:
        raise ValueError("머리를 못 찾았다")
    # 정수리보다 살짝 위에서 시작해 얼굴을 창 안에 담는다
    top = max(0, int(rows[0]) - 40)
    print(min(top, max(0, a.shape[0] - int(os.environ["H"]))))
except Exception:
    print(60)   # 못 찾으면 옛 기본값 — 그래도 그림은 나온다
PY
)"
  SH=""
  for i in $(seq 1 "$STEPS"); do
    # 앞뒤 끝을 살짝 피한다 — 첫/끝 프레임은 인코딩 경계라 흐릴 때가 있다
    T="$(python3 -c "print(round(0.15 + ($i-1)*(($D-0.35)/($STEPS-1)), 2))")"
    # 🔴 crop 을 숫자로 박지 않는다. Kling 은 1076×1924 를 주므로 1080 을 요구하면 죽는다
    #    (2026-08-18 실측: "Invalid too big or non positive size for width '1080'").
    ffmpeg -nostdin -v error -y -ss "$T" -i "$CLIP" -frames:v 1 \
      -vf "crop=iw:min($CROP_H\,ih):0:$CROP_Y,scale=400:-1" "$TMP/$ID-$i.png" 2>/dev/null || continue
    SH="$SH -i $TMP/$ID-$i.png"
  done
  rm -f "$TMP/$ID-probe.png"
  GOT="$(ls "$TMP/$ID-"*.png 2>/dev/null | wc -l | tr -d ' ')"
  [ "$GOT" = "$STEPS" ] || { echo "  ⚠️ cut$ID: 프레임 $GOT/$STEPS — 건너뛴다"; continue; }
  # shellcheck disable=SC2086
  ffmpeg -nostdin -v error -y $SH -filter_complex "hstack=inputs=$STEPS" "$OUT/cut$ID.png"
  echo "  ✓ cut$ID  ${D%.*}초를 ${STEPS}단 (얼굴 확대)"
  N=$((N+1))
# 🔴 `<<<` 로 먹인다 — 파이프로 넘기면 루프가 서브셸에서 돌아 `N` 이 밖에서 늘 0 이고,
#    아래 「하나도 못 만들었습니다」가 **성공했는데도** 뜬다.
done <<< "$CLIPS"

[ "$N" -gt 0 ] || { echo "❌ 대조표를 하나도 못 만들었습니다"; exit 1; }
echo "✅ $OUT/ · ${N}컷"
echo "   👤 이걸 보고 layer2.md 의 «표정» 칼럼을 적으세요 — 정지 그림으로 적으면 거꾸로 판정합니다"
