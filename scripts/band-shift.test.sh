#!/usr/bin/env bash
# band-shift.py 짝 시험 — 제목 띠가 머리를 깎을 때 얼마나 내리나 (2026-09-05 · ADR-0305)
#
# 🔴 회귀로 못박는 것 (사용자 「제목 규격을 유지해야 하는데 그러다 보니 우리가 뽑은
#    사진이나 영상이 상단에서 얼굴이 잘리는 경우가 많아」): 재고 15편 중 11편이 띠에
#    머리가 깎인 채 나갔다. 손잡이(`cuts[].shiftY`)는 2026-08-25 부터 있었는데
#    **사람이 적는 숫자**라 그 뒤 한 편도 안 적혔다.
#
# 🔴 문턱은 `R11-13` 과 **같은 부등호**여야 한다(정수리 < 띠 아랫변). 여유(MARGIN)는
#    «걸린 뒤 얼마나 미나»에만 쓴다 — 문턱에 쓰면 멀쩡한 컷이 1px 씩 밀리고,
#    무엇보다 게이트와 합성이 다른 자를 쓰게 된다(ADR-0153 이 경고한 드리프트).
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/lt-bs-XXXX")"
trap 'rm -rf "$TMP"' EXIT
FAIL=0

t() { # t <이름> <실제> <기대정규식>
  if printf '%s' "$2" | grep -qE "$3"; then echo "  ✓ $1"
  else echo "  ✗ $1"; echo "     기대: $3"; echo "     실제: $2"; FAIL=1; fi
}

# 🔴 PIL 을 가진 파이썬으로 픽스처를 그린다 — 기본 python3 에는 없다(CLAUDE.md §9 의 그 자리)
PY_IMG=""
for c in "$HOME"/opt/*conda*/bin/python3 "$HOME"/*conda*/bin/python3 \
         /opt/homebrew/bin/python3 /usr/local/bin/python3 python3; do
  [ -x "$c" ] || continue
  "$c" -c 'import numpy, PIL' >/dev/null 2>&1 && { PY_IMG="$c"; break; }
done
[ -n "$PY_IMG" ] || { echo "⏭ numpy/PIL 파이썬이 없어 건너뜁니다"; exit 0; }
command -v ffmpeg >/dev/null || { echo "⏭ ffmpeg 이 없어 건너뜁니다"; exit 0; }

mk() { # mk <이름> <정수리y|none> [잡티y] — 클립 한 개짜리 편을 만든다
  local d="$TMP/$1"; mkdir -p "$d/clips"
  "$PY_IMG" - <<PY
from PIL import Image, ImageDraw
im = Image.new("RGB", (1080, 1920), (150, 150, 150))
d = ImageDraw.Draw(im)
top = "$2"
if top != "none":
    # 머리색은 check-render.py 의 HAIR 대역 안 (r>200 · 80<g<150 · b<100)
    d.ellipse([390, int(top), 690, int(top) + 300], fill=(220, 120, 70))
# 🔴 «잡티» — 같은 색인데 머리가 아닌 작은 것 (냉장고 자석 글자·벽 모서리)
speck = "${3:-none}"
if speck != "none":
    d.rectangle([300, int(speck), 316, int(speck) + 14], fill=(230, 120, 80))
im.save("$d/head.png")
PY
  ffmpeg -v error -y -loop 1 -t 1 -i "$d/head.png" -r 30 \
         -c:v libx264 -pix_fmt yuv420p "$d/clips/cut0.mp4" </dev/null
  printf '{"meta":{"format":"F1"},"cuts":[{"n":0,"kind":"scene","sec":1.0,"img":"cut0.png"}]}' \
    > "$d/storyboard.json"
  echo "$d"
}
run() { python3 "$ROOT/scripts/band-shift.py" "$1" --cut 0 --ss 0 --sec 1.0 2>/dev/null; }

echo "▶ band-shift — 띠가 머리를 깎으면 얼마나 내리나"

# 띠 아랫변 481 · 여유 30 → 481+30−156 = 355
t "깎이는 컷은 내릴 값을 낸다"   "$(run "$(mk bs_hi 156)")"  "^355$"
# 481+30−400 = 111
t "조금 깎여도 정확히 잰다"      "$(run "$(mk bs_mid 400)")" "^111$"

# 🔴 대조군 셋 — 없으면 「늘 민다」와 구분이 안 된다
t "띠 밑이면 안 민다"            "$(run "$(mk bs_lo 600)")"  "^0$"
# 🔴 문턱 바로 밑 — 여유(30)로 재면 여기서 «1px 내려라»가 나온다. 그게 옛 판의 결함이다
t "여유가 모자라도 안 민다"      "$(run "$(mk bs_edge 510)")" "^0$"
t "머리를 못 찾으면 안 민다"     "$(run "$(mk bs_none none)")" "^0$"

# 🔴 **«맨 위 주황 화소»는 정수리가 아니다** (2026-09-05 정정 · 실측 회귀).
#    2026-09-02-옆에서지켜볼때는 냉장고에 주황 한글 자석 글자가 붙어 있다. 그 테두리
#    화소 **네 개**를 정수리로 읽고, 깎이지도 않은 컷을 241px 밀었다(컷8 은 벽 잡티
#    2화소로 314px). 나간 판에 깎임이 0건인 편을 «고치다가» 아래를 그만큼 잘라냈다.
t "띠 위 잡티는 정수리가 아니다"  "$(run "$(mk bs_speck 600 200)")" "^0$"
# 대조군 — 같은 자리에 **진짜 머리**가 있으면 민다(잡티 필터가 머리까지 삼키면 안 된다)
t "같은 자리의 진짜 머리는 민다"  "$(run "$(mk bs_realhead 200)")"  "^3[0-9][0-9]$"

# 🔴 «자동으로 내리고 **기록한다**» — 기록 쪽이 빠지면 다음 사람이 그림과 화면이 왜
#    다른지 못 찾는다 (2026-09-05 사용자 확정)
D="$(mk bs_rec 156)"; run "$D" >/dev/null
t "내린 값을 원장에 남긴다"      "$(cat "$D/clips/.band-shift.json" 2>/dev/null)" '"shiftY": 355'
t "근거(정수리·띠)도 같이 남긴다" "$(cat "$D/clips/.band-shift.json" 2>/dev/null)" '"crown": 156'

# 🔴 편이 띠를 키우면 문턱도 같이 내려간다 — 값은 `check-render.ttl_band_bottom()` 한 곳에서
#    온다(ADR-0153 계약 당사자 표). 여기서 481 을 다시 적으면 그 표가 깨진다.
D="$(mk bs_band 500)"
python3 - "$D" <<'PY'
import json, sys
p = sys.argv[1] + "/storyboard.json"
d = json.load(open(p, encoding="utf-8")); d["meta"]["ttlBand"] = 32.0
json.dump(d, open(p, "w", encoding="utf-8"), ensure_ascii=False)
PY
# 32.0 × 10.8 + 225 = 570.6 → 반올림 571 (`ttl_band_bottom` 이 int(round(…)) 다)
# 571 + 30 − 500 = 101. 기본 481 을 썼으면 0 이 나온다 — 그래서 이 줄이 «표를 따라가나»를 잰다
t "meta.ttlBand 를 따라간다"      "$(run "$D")" "^101$"

[ $FAIL -eq 0 ] && echo "✅ 전부 통과" || { echo "❌ 실패 있음"; exit 1; }
