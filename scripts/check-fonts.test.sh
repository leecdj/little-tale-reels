#!/usr/bin/env bash
# check-fonts.py 동작 검증 (이 저장소엔 테스트 프레임워크가 없다 — 실행 기반 검증)
#
# 🔴 왜 생겼나 (2026-08-27). F2 가 **오탐 기계**였다 — 재고 8편 중 6편을 반려하면서
#    정작 사고가 났던 편은 통과시켰다. 게이트를 심을 때 **양성 대조도 음성 대조도**
#    안 돌려 봤기 때문이다. 그래서 여기서 둘 다 돌린다:
#      · 음성 — 서체가 하나면 통과해야 한다 (판이 껴도 · 작은 글씨가 껴도)
#      · 양성 — 몇 장만 다른 서체면 **그 장들이 이름으로** 나와야 한다
#
# 🔴 왜 다시 손봤나 (2026-08-29). 이 테스트가 **7건 실패**하고 있었는데, 증상이
#    「반려」가 아니라 **헛도는 것**이었다. ADR-0129(0628760)가 자막을 두 종류로 가르며
#    기본 경로(연기)를 «흰 화소»에서 **«어두운 화소»**로 뒤집었는데, 픽스처는
#    2026-08-27 판 그대로 **흰 글자**를 구웠다. 그래서 12장 전부 `txt.any()` 가 거짓 →
#    `per` 가 0 → 「자막 프레임 0장 — 비교할 표본이 아닙니다」로 빠지고 **✅ 통과**가 찍혔다.
#    검사기는 한 장도 안 재고 있었다 (CLAUDE.md §9 «안 터지고 조용히 틀리는» 자리).
#    → 픽스처를 **지금 렌더가 굽는 그대로** 다시 만든다. 문턱을 낮추는 방향은 안 된다.
#
# 🔴 픽스처 서체는 시스템 폰트 두 굵기다 — Apple SD 고딕 Bold(획 8.01) vs Light(4.52),
#    비율 **0.564**. 실제 사고(Jua 9.54 → Apple SD 고딕 5.11 = 0.536)와 같은 크기라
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

t()  { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi; }
# 🔴 «나오면 안 되는 것»도 본다 — 이게 2026-08-29 의 헛돎을 잡는 자다.
nt() { if echo "$2" | grep -qE "$3"; then echo "  ✗ $1 — 받음: '$2'"; FAIL=1; else echo "  ✓ $1"; fi; }

# mk <이름> <프레임수> <대체서체로구울장수> <판:0|1> <잔글씨:0|1> <종류:act|rc|peek|mix>
#   act  = 연기 자막 (형광펜: 흰 상자 + 네이비 글자 · ADR-0129) — 검사기가 «어두운» 화소를 잰다
#   rc   = 선생님 자막 (흰 글자 + 외곽선, 예전 그대로)          — 검사기가 «흰» 화소를 잰다
#   peek = **예고 컷** — 픽셀은 rc 와 똑같은데 대본엔 `rpeek` 만 있고 `rcard` 가 없다
#          (2026-08-29 신설 · 아래 «예고 컷» 절 참고)
#   mix  = 한 편에 둘이 섞인 실제 편 모양 (홀수 컷이 선생님)
mk() {
  local d="$TMP/$1"; mkdir -p "$d/frames"
  "$PY_IMG" - "$d/frames" "$2" "$3" "$4" "$5" "$6" "$KFONT" <<'PY'
import json, os, sys
from PIL import Image, ImageDraw, ImageFont
out, n, bad, slab, src, kind, kf = (sys.argv[1], int(sys.argv[2]), int(sys.argv[3]),
                                    sys.argv[4] == "1", sys.argv[5] == "1",
                                    sys.argv[6], sys.argv[7])
W, H = 1080, 1920
BOLD, LIGHT = 6, 8          # ttc 안 얼굴 번호 — Bold 획 8.01 · Light 4.52 (비율 .564)
INK = (23, 19, 31, 255)     # --reel-cap-bg #17131F — 형광펜 위 네이비 글자
WHT = (255, 255, 255, 255)  # --reel-cap-ink
BOX = (255, 255, 255, 235)  # 형광펜 상자 rgba(255,255,255,.92)
# 🔴 자리는 **check-render.py 실측 상수 그대로**다 — 거기가 옮기면 여기도 같이 옮긴다.
CAP_BOTTOM, CAP_BOTTOM_RC = 1547, 1611
LINES = ["아이가 거짓말을 하는 순간이에요", "엄마 나 안 그랬어", "그때 뭐라고 하셨죠",
         "잘 크고 있다는 신호예요", "화내지 말고 물어보세요", "오늘 밤에 한번 해보세요",
         "우리 아이만 그런 걸까요", "괜찮아 그럴 수 있어", "먼저 이름을 불러 주세요",
         "아이는 답을 알고 있어요", "한 걸음만 물러서 보세요", "내일 다시 물어봐도 돼요"]

def mid(d, txt, font, top, fill=WHT):
    """가운데 정렬 — `top` 은 **잉크 윗변**이다(글리프 여백에 안 흔들리게)."""
    x0, y0, x1, y1 = d.textbbox((0, 0), txt, font=font)
    d.text(((W - (x1 - x0)) // 2 - x0, top - y0), txt, font=font, fill=fill)

def hl(d, txt, font, bottom):
    """형광펜 한 줄 — 흰 상자 + 네이비 글자. `bottom` 은 **상자 아랫변**."""
    x0, y0, x1, y1 = d.textbbox((0, 0), txt, font=font)
    tw, th = x1 - x0, y1 - y0
    px, py = 24, 4                      # padding .4cqw × 2.2cqw
    bx, by0 = (W - tw) // 2 - px, bottom - (th + 2 * py)
    d.rounded_rectangle([bx, by0, bx + tw + 2 * px, bottom], radius=9, fill=BOX)
    d.text((bx + px - x0, by0 + py - y0), txt, font=font, fill=INK)

rcs = []
for i in range(n):
    is_rc = kind in ("rc", "peek") or (kind == "mix" and i % 2)
    face = LIGHT if i < bad else BOLD    # 앞의 몇 장을 «대체 서체»로 굽는다
    f = ImageFont.truetype(kf, 80, index=face)
    two = bool(i % 3)                    # 두 줄로 앉는 프레임 — 줄 수가 섞이게
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    # 제목 띠 — 자막 구역(0.575·H = y1104) **위**라 F2 가 안 본다
    mid(d, "잘 크는 신호", ImageFont.truetype(kf, 60, index=BOLD), 180)
    mid(d, "이럴 때 칭찬하세요", ImageFont.truetype(kf, 118, index=BOLD), 258)
    if is_rc:
        rcs.append(i)
        # 연구 보드 — 통짜 흰 판(y528~1382 · `.frame.rc .rcard` 자리). **흰 화소 마스크에
        # 그대로 들어온다** — 자리(윗변 < 1104)로 걸러지는지가 여기서 증명된다.
        d.rounded_rectangle([49, 528, 788, 1382], radius=37, fill=WHT)
        if two:
            mid(d, LINES[(i + 5) % len(LINES)], f, CAP_BOTTOM_RC - 182)
        mid(d, LINES[i % len(LINES)], f, CAP_BOTTOM_RC - 75)
        # 선생님 라벨(`.tlab` 2.4cqw ≈ 26px) — 자막 구역에 앉는 **작은 흰 글씨**.
        # 자막 줄로 세면 획 중앙값이 끌려 내려간다.
        if src and not two:
            d.text((790, 1462), "연구 선생님",
                   font=ImageFont.truetype(kf, 26, index=BOLD), fill=WHT)
    else:
        # 통짜 흰 판 — 2026-08-27 오탐의 원인. 옛 밀도 계산에선 이 판이 «글자»로 세어졌다
        if slab and i % 2 == 0:
            d.rectangle([151, 768, 928, 1137], fill=WHT)
        if two:
            hl(d, LINES[(i + 5) % len(LINES)], f, CAP_BOTTOM - 107)
        hl(d, LINES[i % len(LINES)], f, CAP_BOTTOM)
        # 출처 한 줄(26px) — 자막 구역에 앉는 **작은 네이비 글씨**. 자막으로 세면 안 된다
        if src and not two:
            d.text((790, 1150), "출처 KICCE 2024",
                   font=ImageFont.truetype(kf, 26, index=BOLD), fill=INK)
    im.save(f"{out}/f-{i}-0.png")

# 🔴 검사기는 `storyboard.json` 으로 종류를 가른다 — 없으면 전부 «연기»다.
# 🔴 `peek` 는 **`rcard` 없이 `rpeek` 만** 적는다. 템플릿은 그래도 `.frame.s.rc` 를 그리므로
#    (reel-frame.html — `.peek` 는 보드만 흐린다) 픽셀은 위 `rc` 와 한 자도 안 다르다.
#    다른 건 대본 한 칸뿐이고, 검사기가 `rcard` 만 세면 그 한 칸에 12장이 통째로 «연기»로
#    분류돼 표본에서 빠진다 — 이 픽스처가 그걸 잡는다 (`scripts/_reel_cuts.py`).
_key = "rpeek" if kind == "peek" else "rcard"
if rcs:
    with open(os.path.join(os.path.dirname(out), "storyboard.json"), "w",
              encoding="utf-8") as fh:
        json.dump({"cuts": [{"n": i, _key: True} for i in rcs]}, fh)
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

# ── F2 음성 대조 (연기) — 서체가 하나면 통과해야 한다 ──────────────────
OK="$(mk ok 12 0 0 0 act)"
t "연기 자막: 서체 하나면 통과"  "$(run "$OK")"  "연기 자막 12장 서체 일관"
t "통과면 exit 0"                "$(code "$OK")" "^0$"
# 🔴 **이 줄이 2026-08-29 의 헛돎을 잡는 자다.** 「통과」만 보면 한 장도 안 잰 게이트가
#    초록으로 보인다 — 12장을 줬는데 «표본이 아니다»가 나오면 안 재고 있는 것이다.
nt "12장을 줬으면 «표본 부족»으로 빠지지 않는다" "$(run "$OK")" "비교할 표본이 아닙니다"

# 🔴 2026-08-27 오탐 재발 방지 — 흰 판이 낀 프레임과 «자막만» 있는 프레임이 섞여도
#    서체가 같으면 통과한다. 옛 밀도(잉크/전체 bounding box)는 여기서 6배가 갈렸다.
SLAB="$(mk slab 12 0 1 0 act)"
t "흰 판이 껴도 통과 (오탐 재발 방지)" "$(run "$SLAB")" "연기 자막 12장 서체 일관"

# 🔴 작은 글씨(26px)가 자막 구역에 앉아도 «자막 줄»로 안 센다 — 섞이면 획이 −19% 내려간다
SRC="$(mk src 12 0 0 1 act)"
t "작은 출처 줄이 껴도 통과"     "$(run "$SRC")" "연기 자막 12장 서체 일관"

# ── F2 양성 대조 (연기) — 몇 장만 서체가 갈리면 그 장들이 나와야 한다 ──
BAD="$(mk bad 12 4 0 0 act)"
t "대체 서체 4장을 잡는다"      "$(run "$BAD")" "F2 연기 자막 4장이 다른 서체로 보입니다"
t "어느 장인지 이름으로 나온다" "$(run "$BAD")" "f-0-0\.png.*f-1-0\.png.*f-2-0\.png.*f-3-0\.png"
t "반려면 exit 1"               "$(code "$BAD")" "^1$"

# 🔴 판이 낀 편에서도 잡혀야 한다 — 오탐을 없애느라 «못 잡는» 게이트가 되면 그게 더 나쁘다
BS="$(mk badslab 12 4 1 0 act)"
t "판이 껴도 대체 서체를 잡는다" "$(run "$BS")" "F2 연기 자막 4장이 다른 서체로 보입니다"

# ── F2 선생님 자막 (ADR-0129 두 번째 경로) ─────────────────────────────
# 🔴 여기가 2026-08-28 까지 **대조가 0건**이던 자리다. 재는 화소가 반대(흰 글자)라
#    연기 픽스처로는 한 줄도 안 밟힌다 — 그래서 종류마다 양성·음성을 따로 돌린다.
RC="$(mk rc 12 0 0 0 rc)"
t "선생님 자막: 서체 하나면 통과" "$(run "$RC")"  "선생님 자막 12장 서체 일관"
t "연구 보드(통짜 흰 판)를 자막으로 안 센다" "$(run "$RC")" "선생님 자막 12장 서체 일관"
nt "선생님도 «표본 부족»으로 빠지지 않는다"   "$(run "$RC")" "비교할 표본이 아닙니다"
RCS="$(mk rcsrc 12 0 0 1 rc)"
t "선생님 라벨(작은 흰 글씨)이 껴도 통과"     "$(run "$RCS")" "선생님 자막 12장 서체 일관"
RCB="$(mk rcbad 12 4 0 0 rc)"
t "선생님 자막의 대체 서체 4장을 잡는다" "$(run "$RCB")" "F2 선생님 자막 4장이 다른 서체로 보입니다"
t "선생님 반려도 exit 1"                 "$(code "$RCB")" "^1$"

# ── F2 예고 컷 (`rpeek` · 2026-08-29) ──────────────────────────────────
# 🔴 렌더는 `rpeek` 도 `rcard` 도 **같은 `.frame.s.rc`** 를 그린다(예고는 `.peek` 가
#    보드만 흐릴 뿐 자막은 흰 글자 그대로). 그런데 검사기는 `rcard` 만 세고 있었다 —
#    `rpeek` 만 있는 컷은 «연기»로 분류돼 **어두운 화소**를 재고, 흰 글자엔 한 톨도
#    없으니 `txt.any()` 가 거짓이 되어 그 프레임이 **표본에서 조용히 빠진다.**
#    PR #103 이 고친 것과 같은 병이고(반려가 아니라 헛돎), 재고 18편 181컷에선
#    `rpeek` 셋이 전부 `rcard` 를 같이 달고 있어 **잠복**이었다.
#    아래 넷은 옛 산식(`rcard` 만)으로 되돌리면 전부 빨개진다 — 변이로 확인했다.
PEEK="$(mk peek 12 0 0 0 peek)"
t "예고 컷: 선생님 자막으로 분류한다"     "$(run "$PEEK")"  "선생님 자막 12장 서체 일관"
nt "예고 컷이 표본에서 빠지지 않는다"      "$(run "$PEEK")"  "비교할 표본이 아닙니다"
PKB="$(mk peekbad 12 4 0 0 peek)"
t "예고 컷의 대체 서체 4장을 잡는다" "$(run "$PKB")"  "F2 선생님 자막 4장이 다른 서체로 보입니다"
t "예고 컷 반려도 exit 1"            "$(code "$PKB")" "^1$"

# 🔴 한 편에 둘이 섞여도 «종류 안에서만» 비교한다 — 한 통에 넣으면 상자가 획으로 세어져
#    한 글자도 안 바뀐 선생님 자막 6장이 반려됐다(2026-08-28 실측 · ADR-0129).
MIX="$(mk mix 12 0 0 0 mix)"
t "섞인 편: 연기 6장 통과"   "$(run "$MIX")"  "연기 자막 6장 서체 일관"
t "섞인 편: 선생님 6장 통과" "$(run "$MIX")"  "선생님 자막 6장 서체 일관"
t "섞여도 exit 0"            "$(code "$MIX")" "^0$"

# ── 표본 ───────────────────────────────────────────────────────────────
FEW="$(mk few 2 0 0 0 act)"
t "2장은 비교 표본이 아니다"     "$(run "$FEW")" "비교할 표본이 아닙니다"
t "표본 부족은 exit 0"           "$(code "$FEW")" "^0$"

[ $FAIL -eq 0 ] && echo "✅ check-fonts.py 통과" || echo "❌ check-fonts.py 실패"
exit $FAIL
