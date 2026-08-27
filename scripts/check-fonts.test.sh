#!/usr/bin/env bash
# check-fonts.py 동작 검증 (이 저장소엔 테스트 프레임워크가 없다 — 실행 기반 검증)
#
# 🔴 왜 생겼나 (2026-08-27). F2 가 **오탐 기계**였다 — 재고 8편 중 6편을 반려하면서
#    정작 사고가 났던 편은 통과시켰다. 게이트를 심을 때 **양성 대조도 음성 대조도**
#    안 돌려 봤기 때문이다. 그래서 여기서 둘 다 돌린다:
#      · 음성 — 서체가 하나면 통과해야 한다 (흰 판이 껴도 · 작은 출처 줄이 껴도)
#      · 양성 — 몇 장만 다른 서체면 **그 장들이 이름으로** 나와야 한다
#
# 🔴 픽스처 서체는 시스템 폰트 두 굵기다 — Apple SD 고딕 Bold(획 7.60) vs Light(4.22),
#    비율 **0.555**. 실제 사고(Jua 9.54 → Apple SD 고딕 5.11 = 0.536)와 같은 크기라
#    이 테스트가 통과하면 그 사고도 잡힌다. woff2 를 풀 의존성(fontTools·brotli)을
#    테스트에 들이지 않으려고 시스템 폰트로 재현했다.
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# 🔴 픽스처를 구울 파이썬을 먼저 찾는다 — 맨 `python3` 엔 numpy·PIL 이 없다
#    (check-render.test.sh 와 같은 장치). 못 찾으면 «통과»가 아니라 **못 돌린 것**이다.
PY_IMG=""
for _c in "$(command -v python3)" ~/opt/*conda*/bin/python3 ~/*conda*/bin/python3 \
          /opt/*conda*/bin/python3 /opt/homebrew/bin/python3 /usr/local/bin/python3; do
  [ -x "$_c" ] || continue
  if "$_c" -c "import numpy, PIL" >/dev/null 2>&1; then PY_IMG="$_c"; break; fi
done
[ -n "$PY_IMG" ] || { echo "❌ numpy·PIL 을 가진 파이썬이 없다 — 테스트를 돌릴 수 없습니다"; exit 1; }

KFONT="/System/Library/Fonts/AppleSDGothicNeo.ttc"
[ -f "$KFONT" ] || { echo "❌ 한글 시스템 폰트가 없다($KFONT) — 픽스처를 구울 수 없습니다"; exit 1; }

t() { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi; }

# mk <이름> <프레임수> <대체서체로구울장수> <판:0|1> <출처줄:0|1>
mk() {
  local d="$TMP/$1"; mkdir -p "$d/frames"
  "$PY_IMG" - "$d/frames" "$2" "$3" "$4" "$5" "$KFONT" <<'PY'
import sys
from PIL import Image, ImageDraw, ImageFont
out, n, bad, slab, src, kf = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), \
                              sys.argv[4] == "1", sys.argv[5] == "1", sys.argv[6]
W, H = 1080, 1920
BOLD, LIGHT = 6, 8          # ttc 안 얼굴 번호 — Bold 획 7.60 · Light 4.22 (비율 .555)
LINES = ["아이가 거짓말을 하는 순간이에요", "엄마 나 안 그랬어", "그때 뭐라고 하셨죠",
         "잘 크고 있다는 신호예요", "화내지 말고 물어보세요", "오늘 밤에 한번 해보세요",
         "우리 아이만 그런 걸까요", "괜찮아 그럴 수 있어", "먼저 이름을 불러 주세요",
         "아이는 답을 알고 있어요", "한 걸음만 물러서 보세요", "내일 다시 물어봐도 돼요"]

def mid(d, txt, font, y, fill=(255, 255, 255, 255)):
    x0, y0, x1, y1 = d.textbbox((0, 0), txt, font=font)
    d.text(((W - (x1 - x0)) // 2 - x0, y), txt, font=font, fill=fill)

for i in range(n):
    face = LIGHT if i < bad else BOLD          # 앞의 몇 장을 «대체 서체»로 굽는다
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    # 제목 띠 — 자막 구역(0.575·H = y1104) **위**라 F2 가 안 본다
    mid(d, "잘 크는 신호", ImageFont.truetype(kf, 60, index=BOLD), 180)
    mid(d, "이럴 때 칭찬하세요", ImageFont.truetype(kf, 118, index=BOLD), 258)
    # 통짜 흰 판 — 2026-08-27 오탐의 원인. 옛 밀도 계산에선 이 판이 «글자»로 세어졌다
    if slab and i % 2 == 0:
        d.rectangle([151, 768, 928, 1137], fill=(255, 255, 255, 255))
    f = ImageFont.truetype(kf, 80, index=face)
    mid(d, LINES[i % len(LINES)], f, 1176)
    if i % 3:                                   # 두 줄로 앉는 프레임 — 줄 수가 섞이게
        mid(d, LINES[(i + 5) % len(LINES)], f, 1286)
    # 출처 한 줄 — 자막 구역에 앉는 **작은** 글씨(2.4cqw ≈ 26px). 자막으로 세면 안 된다
    if src:
        d.text((880, 1450), "출처 KICCE 2024", font=ImageFont.truetype(kf, 26, index=BOLD),
               fill=(255, 255, 255, 255))
    im.save(f"{out}/f-{i}-0.png")
PY
  echo "$d"
}

run() { "$PY_IMG" scripts/check-fonts.py "$1" 2>&1; }
code() { "$PY_IMG" scripts/check-fonts.py "$1" >/dev/null 2>&1; echo $?; }

echo "▶ check-fonts.py"

# ── F1 (정적) — 원인 쪽 ────────────────────────────────────────────────
t "F1 원격 폰트 참조 0건 · 폰트 파일 실재" "$("$PY_IMG" scripts/check-fonts.py 2>&1)" \
  "원격 폰트 참조 0건"
t "F1 만 돌면 exit 0" "$("$PY_IMG" scripts/check-fonts.py >/dev/null 2>&1; echo $?)" "^0$"

# ── F2 음성 대조 — 서체가 하나면 통과해야 한다 ────────────────────────
OK="$(mk ok 12 0 0 0)"
t "서체 하나면 통과"            "$(run "$OK")"  "자막 12장 서체 일관"
t "통과면 exit 0"               "$(code "$OK")" "^0$"

# 🔴 2026-08-27 오탐 재발 방지 — 흰 판이 낀 프레임과 «자막만» 있는 프레임이 섞여도
#    서체가 같으면 통과한다. 옛 밀도(잉크/전체 bounding box)는 여기서 6배가 갈렸다.
SLAB="$(mk slab 12 0 1 0)"
t "흰 판이 껴도 통과 (오탐 재발 방지)" "$(run "$SLAB")" "자막 12장 서체 일관"

# 🔴 출처 한 줄(26px)이 자막 구역에 앉아도 «자막 줄»로 안 센다 — 섞이면 획이 −19% 내려간다
SRC="$(mk src 12 0 0 1)"
t "작은 출처 줄이 껴도 통과"     "$(run "$SRC")" "자막 12장 서체 일관"

# ── F2 양성 대조 — 몇 장만 서체가 갈리면 그 장들이 나와야 한다 ────────
BAD="$(mk bad 12 4 0 0)"
t "대체 서체 4장을 잡는다"      "$(run "$BAD")" "F2 자막 4장이 다른 서체로 보입니다"
t "어느 장인지 이름으로 나온다" "$(run "$BAD")" "f-0-0\.png.*f-1-0\.png.*f-2-0\.png.*f-3-0\.png"
t "반려면 exit 1"               "$(code "$BAD")" "^1$"

# 🔴 판이 낀 편에서도 잡혀야 한다 — 오탐을 없애느라 «못 잡는» 게이트가 되면 그게 더 나쁘다
BS="$(mk badslab 12 4 1 0)"
t "판이 껴도 대체 서체를 잡는다" "$(run "$BS")" "F2 자막 4장이 다른 서체로 보입니다"

# ── 표본 ───────────────────────────────────────────────────────────────
FEW="$(mk few 2 0 0 0)"
t "2장은 비교 표본이 아니다"     "$(run "$FEW")" "비교할 표본이 아닙니다"
t "표본 부족은 exit 0"           "$(code "$FEW")" "^0$"

[ $FAIL -eq 0 ] && echo "✅ check-fonts.py 통과" || echo "❌ check-fonts.py 실패"
exit $FAIL
