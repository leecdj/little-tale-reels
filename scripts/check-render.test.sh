#!/usr/bin/env bash
# check-render.py 동작 검증 (이 저장소엔 테스트 프레임워크가 없다 — 실행 기반 검증)
#
# 픽스처 PNG를 그 자리에서 만든다. 브랜드 팔레트 실측값을 그대로 쓴다.
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# 🔴 **픽스처를 만들 파이썬을 먼저 찾는다** (2026-08-22).
# 이 기계엔 파이썬이 여럿이고 numpy·PIL 은 anaconda 에만 있다. 하네스가 맨 `python3` 로
# 픽스처를 굽고 있어서 PNG 가 **한 장도 안 생겼고**, 테스트 40개가 «렌더 검수 실패» 로
# 무더기 실패했다 — 게이트가 깨진 게 아니라 **하네스가 안 돌고 있었다.**
# check-render.py 본체엔 같은 상황용 재실행 폴백이 있는데 하네스엔 없었다.
# 🔴 여기서 못 찾으면 «통과»가 아니라 **못 돌린 것**이다 — 조용히 넘기지 않고 멈춘다.
PY_IMG=""
for _c in "$(command -v python3)" ~/opt/*conda*/bin/python3 ~/*conda*/bin/python3 \
          /opt/*conda*/bin/python3 /opt/homebrew/bin/python3 /usr/local/bin/python3; do
  [ -x "$_c" ] || continue
  if "$_c" -c "import numpy, PIL" >/dev/null 2>&1; then PY_IMG="$_c"; break; fi
done
[ -n "$PY_IMG" ] || { echo "❌ numpy·PIL 을 가진 파이썬이 없다 — 테스트를 돌릴 수 없습니다"; exit 1; }

t() { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi; }

mk() { # mk <이름> [옵션...] — 정상 3장짜리 초안을 만든다
  local d="$TMP/$1"; mkdir -p "$d"
  cat > "$d/slides.json" <<'JSON'
[{"type":"note","bg":"cream"},{"type":"stat","bg":"sky"},{"type":"list","bg":"note"}]
JSON
  "$PY_IMG" - "$d" <<'PY'
import sys
import numpy as np
from PIL import Image
d = sys.argv[1]
# 브랜드 팔레트 실측값(2026-08-06). 캔버스는 4:5 전환(2026-08-07) 반영 — 1080x1350.
for i, c in enumerate([(250, 248, 245), (226, 239, 249), (253, 251, 243)]):
    a = np.tile(np.array(c, dtype="uint8"), (1350, 1080, 1))
    # 안전영역(34px)·배경 판정에 안 걸리는 중앙 자리에 작은 노이즈 패치 — "글자가 있는 정상
    # 슬라이드"를 흉내낸다. R2-2(고유색 다양성)가 진짜 빈 렌더(고유색 1개)와 구분하게 한다.
    rng = np.random.RandomState(i)
    a[600:660, 400:460] = rng.randint(0, 255, (60, 60, 3), dtype="uint8")
    Image.fromarray(a).save(f"{d}/slide-{i}.png")
PY
  echo "$d"
}

run() { "$PY_IMG" scripts/check-render.py "$1" 2>&1; }
code() { "$PY_IMG" scripts/check-render.py "$1" >/dev/null 2>&1; echo $?; }

echo "▶ check-render.py"

OK="$(mk ok)"
t "정상 초안은 통과"       "$(run "$OK")"  "렌더 검수 통과"
t "정상 초안 exit 0"       "$(code "$OK")" "^0$"

# R2 — 2026-08-06 실제 사고: 로컬 서버가 죽어 Chrome 에러 페이지가 PNG로 저장됐다
D="$(mk white)"; "$PY_IMG" -c "
from PIL import Image; Image.new('RGB',(1080,1080),(255,255,255)).save('$D/slide-1.png')"
t "순백 = 렌더 실패를 잡는다" "$(run "$D")" "R2 렌더 실패"

# R2-2 — 2026-08-07 최종 리뷰 F10: 순백이 아닌 빈 렌더(템플릿 body 배경 #d9d5cf만 찍힘)는
# 위 R2(순백 판정)를 그냥 통과했다. 색이 아니라 고유색 다양성으로 판정한다.
D="$(mk emptynonwhite)"; "$PY_IMG" -c "
from PIL import Image; Image.new('RGB',(1080,1350),(217,213,207)).save('$D/slide-1.png')"
t "순백이 아닌 빈 렌더(단색)도 잡는다"  "$(run "$D")" "R2 빈 렌더"
# 정상 픽스처가 R2 빈 렌더에 안 걸리는 건 맨 위 "정상 초안은 통과"(렌더 검수 통과) 테스트가
# 이미 덮는다 — 고유색이 부족했으면 그 테스트가 "❌ 렌더 검수 실패"로 나왔을 것이다.

D="$(mk size)"; "$PY_IMG" -c "
from PIL import Image; Image.new('RGB',(800,600),(226,239,249)).save('$D/slide-1.png')"
t "치수 이탈을 잡는다"      "$(run "$D")"  "R1 치수"

D="$(mk count)"; rm -f "$D/slide-2.png"
t "장수 불일치를 잡는다"    "$(run "$D")"  "R3 장수"

D="$(mk noimg)"; "$PY_IMG" -c "
import json;p='$D/slides.json';d=json.load(open(p))
d[0]['img']='/assets/없는파일.png';json.dump(d,open(p,'w'))"
t "없는 이미지 참조를 잡는다" "$(run "$D")" "R4 이미지 없음"

# R5 — DESIGN-STANDARD §1-2. 체크리스트엔 있었지만 기계로 잰 적이 없다
D="$(mk dupbg)"; "$PY_IMG" -c "
from PIL import Image; Image.new('RGB',(1080,1080),(250,248,245)).save('$D/slide-1.png')"
t "인접 배경 중복을 잡는다"  "$(run "$D")"  "R5 배경 중복"

t "실패는 exit 1"          "$(code "$D")"  "^1$"
t "없는 폴더는 exit 2"     "$(code "$TMP/없음")" "^2$"

# 사진형 훅은 최빈색 점유율이 낮아 배경 비교에서 빠져야 한다 (오탐 방지)
# 좌우 34px 테두리는 안전영역이라 크림으로 남긴다 — 실제 사진형 훅도 안전여백은 지킨다.
# (테두리까지 노이즈로 채우면 R6이 "진짜 잉크"로 잡는다 — 이 테스트의 취지인 R5 제외와는 별개 사안)
D="$(mk photo)"; "$PY_IMG" -c "
import numpy as np
from PIL import Image
np.random.seed(0)
a = np.random.randint(0,255,(1350,1080,3),dtype='uint8')
a[:, :34] = (250,248,245)
a[:, -34:] = (250,248,245)
Image.fromarray(a).save('$D/slide-0.png')"
t "사진형 훅은 배경 비교 제외" "$(run "$D")" "렌더 검수 통과"

# ── 4:5 전환 + 안전영역 (2026-08-07) ──
echo "▶ 4:5 규격"

# R1: 1080x1350 이 정상, 1080x1080 은 실패
# (fixture는 slides.json 필요 — 없으면 check()가 R1까지 가지 않고 조기 종료해 단언이 무의미해진다)
D="$(mktemp -d "$TMP/r1XXX")"
echo '[{},{},{}]' > "$D/slides.json"
"$PY_IMG" -c "
from PIL import Image
for i in range(3): Image.new('RGB',(1080,1350),(250,248,245)).save('$D/slide-%d.png'%i)"
t "1080x1350 은 치수 실패를 내지 않는다" "$("$PY_IMG" scripts/check-render.py "$D" 2>&1 | grep -c 'R1 치수')" "^0$"

D2="$(mktemp -d "$TMP/r1bXXX")"
echo '[{},{},{}]' > "$D2/slides.json"
"$PY_IMG" -c "
from PIL import Image
for i in range(3): Image.new('RGB',(1080,1080),(250,248,245)).save('$D2/slide-%d.png'%i)"
t "옛 1080x1080 은 치수 실패" "$("$PY_IMG" scripts/check-render.py "$D2" 2>&1)" "R1 치수"

# R6: 좌우 34px 안전영역에 잉크가 닿으면 실패
D3="$(mktemp -d "$TMP/r6XXX")"
echo '[{},{},{}]' > "$D3/slides.json"
"$PY_IMG" -c "
from PIL import Image, ImageDraw
for i in range(3):
    im=Image.new('RGB',(1080,1350),(250,248,245))
    if i==1:
        ImageDraw.Draw(im).rectangle([0,600,20,700], fill=(20,20,20))   # 좌측 20px 지점에 검은 막대
    im.save('$D3/slide-%d.png'%i)"
t "안전영역 침범을 잡는다" "$("$PY_IMG" scripts/check-render.py "$D3" 2>&1)" "R6 안전영역"
# 이 픽스처는 3장 모두 배경색이 같아 R5(배경 중복)도 "2장"을 언급한다.
# R6 자체가 슬라이드 번호를 정확히 짚는지 보려면 R6 메시지 안에서 "2장"을 찾아야 한다.
# 이 픽스처는 배경 점유율 99.8%(솔리드) — R6의 "엄격(fails)" 경로를 덮는다.
t "침범한 장 번호를 알려준다" "$("$PY_IMG" scripts/check-render.py "$D3" 2>&1)" "R6 안전영역: 2장"

# R6 — 배경 점유율이 낮은 풀블리드 장은 실패 대신 경고로 낮춘다 (2026-08-07, 리뷰 반영).
# hook 같은 풀블리드 일러스트는 최빈색 점유율이 한 자릿수라 bg_of 기준 자체가 무의미해진다
# (실측: 실제 hook 렌더 점유율 3.66% → 가장자리 100%가 "잉크"로 잡힘). 이 경로는 실패시키면
# 안 되고(정상 풀블리드까지 매일 게이트를 막는다) 경고로 사람에게 넘겨야 한다.
D4="$(mktemp -d "$TMP/r6warnXXX")"
echo '[{}]' > "$D4/slides.json"
"$PY_IMG" -c "
import numpy as np
from PIL import Image
np.random.seed(1)
Image.fromarray(np.random.randint(0,255,(1350,1080,3),dtype='uint8')).save('$D4/slide-0.png')"
OUT="$("$PY_IMG" scripts/check-render.py "$D4" 2>&1)"
t "저점유율 배경은 안전영역 실패 대신 경고" "$OUT" "R6 안전영역\(경고\)"
t "저점유율 경고는 fails 카운트에 안 들어간다 (렌더 검수 통과)" "$OUT" "렌더 검수 통과"
t "저점유율 경고 exit 0" "$("$PY_IMG" scripts/check-render.py "$D4" >/dev/null 2>&1; echo $?)" "^0$"

# R6 — 캔버스 전체 최빈색 기준이 뒤집히는 실제 사고 재현 (2026-08-07 최종 리뷰 F2).
# 일러스트 안 평면색이 캔버스의 20%를 넘으면(여기선 44%) 그 색이 캔버스 전체 최빈색이 되고,
# 옛 로직(bg_of 의 캔버스 전체 최빈색과 비교)은 균일한 크림 테두리 전체를 "잉크"로 오판해
# 정상 편을 fail-closed 시켰다(리뷰어가 스크래치 픽스처로 exit=1 재현). 띠 자체의 최빈색을
# 기준으로 쓰면 이 오판이 사라져야 한다 — 테두리가 여전히 완전 균일하니 정상 통과.
D5="$(mktemp -d "$TMP/r6flatXXX")"
echo '[{}]' > "$D5/slides.json"
"$PY_IMG" -c "
import numpy as np
from PIL import Image
np.random.seed(2)
a = np.random.randint(0,255,(1350,1080,3),dtype='uint8')
a[100:900, 200:1000] = (40, 60, 90)   # 800*800=640000 / 1458000 ≈ 43.9% — 20% 훨씬 넘음
cream = (250,248,245)
a[:, :34] = cream; a[:, -34:] = cream   # 안전영역 띠 자체는 완전 균일 — 잘리는 게 없다
Image.fromarray(a).save('$D5/slide-0.png')"
OUT5="$("$PY_IMG" scripts/check-render.py "$D5" 2>&1)"
t "평면색 20%+ 일러스트도 균일한 테두리는 실패시키지 않는다" "$OUT5" "렌더 검수 통과"
t "평면색 20%+ 일러스트에서 R6 경고조차 안 낸다(테두리가 균일하므로)" "$(echo "$OUT5" | grep -c 'R6')" "^0$"
t "평면색 20%+ 일러스트 exit 0" "$("$PY_IMG" scripts/check-render.py "$D5" >/dev/null 2>&1; echo $?)" "^0$"

# ══ 릴스 자막 1종 (T11 · REEL-GRAMMAR §5) ═══════════════════════════════
# 픽스처는 Chrome 없이 PIL 로 그린다 — 규격 좌표(2026-08-16 실측)를 그대로 재현한다.
# ══ CSS 문법 — 삼켜진 규칙 (2026-08-17) ═══════════════════════════════════
# 🔴 실제 사고: reel-frame.css 주석을 닫는 표시를 두 번 넣어서 그 뒤 텍스트가 CSS 로
#    파싱됐고, 브라우저 에러 복구가 다음 규칙을 **통째로 삼켰다.** 렌더는 성공하고
#    픽셀 게이트도 통과했다 — 사라진 게 «게이트가 안 보는 요소»였기 때문이다.
echo "▶ CSS 문법 (삼켜진 규칙 방지)"
t "brand/ CSS 주석 짝이 맞는다" "$("$PY_IMG" scripts/check-css.py 2>&1)" "CSS 주석 짝 통과"
printf 'a{b:c}\n' > "$TMP/bad.css"; printf '*' >> "$TMP/bad.css"; printf '/\nd{e:f}\n' >> "$TMP/bad.css"
t "짝이 안 맞으면 잡는다" "$("$PY_IMG" scripts/check-css.py "$TMP/bad.css" 2>&1)" "주석 짝이 안 맞습니다"
t "짝이 안 맞으면 exit 1" "$("$PY_IMG" scripts/check-css.py "$TMP/bad.css" >/dev/null 2>&1; echo $?)" "^1$"

echo "▶ --reel · 자막 1종"

# 규격 도형 — 전부 실측값이다.
# 오버레이에 그려지는 건 이 둘뿐이고, 덩어리가 셋이 되면 게이트가 터진다.
# 🔴 **픽스처가 두 번 낡아 있었다** (2026-08-22 발견). 자막이 박스(아랫변 y1477)에서
#    글자+외곽선(잉크 아랫변 y1459 · 1줄 높이 75)으로 바뀐 게 T11 v2(2026-08-19)·
#    v3(2026-08-21)인데 픽스처는 옛 박스 좌표 그대로였다. 하네스가 numpy·PIL 없는
#    파이썬으로 픽스처를 굽고 있어서 **테스트가 한 번도 안 돌았고**, 그래서 규격이
#    바뀐 날 아무도 몰랐다. 게이트 상수(CAP_BOTTOM·CAP_H1)와 여기는 계약 관계다 —
#    한쪽을 고치면 반드시 같이 고쳐라.
TTL_BAND=318   # 제목 띠 아랫변 — 아래 픽스처들이 이 값 기준으로 자리를 잡는다
TTL='d.rectangle([0,0,1079,'"$TTL_BAND"'],fill=(23,19,31,255))'         # 제목 띠 y0~318 (2026-08-18 안전선)
# 🔴 **픽스처를 상수에서 파생시킨다** (2026-08-25). 위 주석이 「두 번 낡아 있었다 …
#    게이트 상수(CAP_BOTTOM·CAP_H1)와 여기는 계약 관계다」라고 이미 적어 뒀는데,
#    좌표를 손으로 박아 둔 탓에 **세 번째로 낡았다** — ADR-0051 이 자막을 23%→28%로
#    올리며 CAP_BOTTOM 을 1459→1363 으로 옮겼고 여기가 안 따라와 13건이 무더기로
#    실패했다. 「계약 관계다」라고 적는 것만으로는 안 지켜진다. **읽어 온다.**
eval "$("$PY_IMG" - <<'PYC'
import re
src = open("scripts/check-render.py", encoding="utf-8").read()
g = lambda n: re.search(rf"^{n}\s*=\s*(\d+)", src, re.M).group(1)
print("CAP_BOTTOM=%s CAP_H1=%s CAP_H_MAX=%s TTL_MAX=%s" % (g("CAP_BOTTOM"), g("CAP_H1"), g("CAP_H_MAX"), re.search(r"^TTL_Y\s*=\s*\(\s*\d+\s*,\s*(\d+)", src, re.M).group(1)))
PYC
)"
[ -n "${CAP_BOTTOM:-}" ] || { echo "❌ check-render.py 에서 자막 상수를 못 읽었다"; exit 1; }
# 🔴 **글자도 그린다** (2026-08-25). R11-4 는 자막 덩어리 안의 «밝은 픽셀 ≥10%»를 요구한다
#    (흰 글자가 삼켜졌는지 보는 규칙) — 그런데 픽스처는 **어두운 상자만** 그리고 있었다.
#    R11-4 가 픽스처보다 나중에 생겼고 아무도 픽스처를 안 고쳤다. 위 «세 번째로 낡았다»와
#    같은 병이다. 흰 막대 하나를 글자 대신 넣는다 — 상자 안이라 덩어리 경계는 안 바뀐다.
CAP="d.rounded_rectangle([300,$((CAP_BOTTOM - CAP_H1)),780,$CAP_BOTTOM],radius=28,fill=(0x17,0x13,0x1F,255)); d.rectangle([330,$((CAP_BOTTOM - CAP_H1 + 26)),750,$((CAP_BOTTOM - 22))],fill=(255,255,255,255))"

mkreel() { # mkreel <이름> — 규격대로 그려진 프레임 2장 + 카드 2장
  local d="$TMP/$1"; mkdir -p "$d/frames"
  "$PY_IMG" - <<PY
from PIL import Image, ImageDraw
f = "$d/frames"
for n in ("f-0-0", "f-1-0"):
    im = Image.new("RGBA", (1080, 1920), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    $TTL
    $CAP
    im.save(f"{f}/{n}.png")
# 카드 프레임 2종은 불투명하다 — CTA(ADR-0009) · 착지(2026-08-17)
for n in ("f-cta", "f-land"):
    Image.new("RGBA", (1080, 1920), (34, 28, 46, 255)).save(f"{f}/{n}.png")
PY
  # 🔴 **형식을 적어 준다** (2026-08-25). 게이트는 `want = 3 if fmt == "F3" else 2` 로
  #    가운데 덩어리 허용 여부를 가르는데, `storyboard.json` 이 없으면 그 갈림이 안 선다.
  #    그래서 「말풍선 부활」·「캐릭터 스티커 부활」처럼 **덩어리가 셋이면 잡아야 하는**
  #    테스트가 전부 통과해 버렸다 — 게이트가 아니라 픽스처가 눈을 감고 있었다.
  printf '{"meta":{"format":"F1"}}' > "$d/storyboard.json"
  echo "$d"
}
reel() { "$PY_IMG" scripts/check-render.py --reel "$1" 2>&1; }
# 픽스처를 깨는 헬퍼: <폴더> <파이썬 본문> — f-1-0.png 을 다시 그린다.
# 🔴 제목은 자동으로 안 그린다. 「무엇을 그렸나」가 곧 테스트 대상이라 호출부가 다 적는다.
break_frame() { "$PY_IMG" - "$1/frames/f-1-0.png" <<PY
from PIL import Image, ImageDraw
im = Image.new("RGBA", (1080, 1920), (0, 0, 0, 0))
d = ImageDraw.Draw(im)
$2
im.save("$1/frames/f-1-0.png")
PY
}

R="$(mkreel reelok)"
t "규격대로 그린 프레임은 통과"  "$(reel "$R")" "릴스 프레임 검수 통과"
t "통과는 exit 0"               "$("$PY_IMG" scripts/check-render.py --reel "$R" >/dev/null 2>&1; echo $?)" "^0$"

# ── 언어별 자막 좌표 (T8b · ADR-0159) ─────────────────────────────────
# 🔴 **«표에 이름이 있다»는 배선 검사가 아니다.** 이 레포는 이미 그걸로 한 번 속았다
#    (T9 사보타주 — `_locale.test.sh` 는 전부 초록인데 배선은 끊겨 있었다).
#    그래서 **같은 픽셀**을 두 언어로 판정시켜, 결과가 갈리는지를 본다.
# 🔴 좌표는 표에서 **읽어 온다** — 손으로 박으면 위 「세 번째로 낡았다」가 네 번째가 된다.
eval "$("$PY_IMG" - <<'PYC'
import re, sys
sys.path.insert(0, "scripts")
import _locale_loader as _l
en, ko = _l.load("en"), _l.load("ko")
src = open("scripts/check-render.py", encoding="utf-8").read()
TOL = int(re.search(r"^CAP_TOL\s*=\s*(\d+)", src, re.M).group(1))
# 🔴 판정을 가르는 픽셀 — 1호 영문 편 f-7-0 의 **실측 아랫변**이다(내림글자 g·p 가 있는 줄).
#    영문 표(1620)로는 규격 안이고 한국어 표(1611)로는 밖이다. 그게 이 검사의 전부다.
PROBE = 1627
assert abs(PROBE - en.CAP_BOTTOM_RC) <= TOL < abs(PROBE - ko.CAP_BOTTOM_RC), (
    f"픽스처가 두 언어를 못 가른다: probe {PROBE} · en {en.CAP_BOTTOM_RC} · ko {ko.CAP_BOTTOM_RC} "
    f"· tol {TOL} — 표를 고쳤으면 이 값도 실측으로 다시 잡아라")
print("EN_CAP_BOTTOM=%d EN_CAP_H1=%d EN_RC_PROBE=%d EN_RC_BOTTOM=%d EN_RC_H1=%d"
      % (en.CAP_BOTTOM, en.CAP_H1, PROBE, en.CAP_BOTTOM_RC, en.CAP_H1_RC))
PYC
)"
[ -n "${EN_RC_PROBE:-}" ] && [ -n "${EN_RC_H1:-}" ] || { echo "❌ _locale_en 에서 영문 자막 좌표를 못 읽었다"; exit 1; }
# 영문 규격으로 그린 편 — 연기 자막 한 장 + 연구 자막 한 장(카드가 가운데 덩어리다)
mkreel_en() { # mkreel_en <이름> <lang|none>
  local d="$TMP/$1"; mkdir -p "$d/frames"
  "$PY_IMG" - <<PYEN
from PIL import Image, ImageDraw
f = "$d/frames"
def cap(dr, bottom, h):
    dr.rounded_rectangle([300, bottom - h + 1, 780, bottom], radius=28, fill=(0x17, 0x13, 0x1F, 255))
    dr.rectangle([330, bottom - h + 27, 750, bottom - 22], fill=(255, 255, 255, 255))
im = Image.new("RGBA", (1080, 1920), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
$TTL
cap(d, $EN_CAP_BOTTOM, $EN_CAP_H1)
im.save(f"{f}/f-0-0.png")
# 연구 프레임 — 제목 띠 + 카드(가운데) + 선생님 자막. 카드는 자막 윗변 위에서 끝난다.
im = Image.new("RGBA", (1080, 1920), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
$TTL
d.rounded_rectangle([86, 400, 940, 1400], radius=32, fill=(250, 248, 245, 255))
cap(d, $EN_RC_PROBE, 83)
im.save(f"{f}/f-1-0.png")
PYEN
  "$PY_IMG" - "$d/storyboard.json" "$2" <<'PYSB'
import json, sys
meta = {"format": "F1"}
if sys.argv[2] != "none":
    meta["lang"] = sys.argv[2]
json.dump({"meta": meta, "cuts": [{"n": 0, "kind": "scene", "vo": ["x"]},
                                  {"n": 1, "kind": "scene", "rcard": True, "vo": ["x"]}]},
          open(sys.argv[1], "w", encoding="utf-8"), ensure_ascii=False)
PYSB
  echo "$d"
}
R="$(mkreel_en langen en)"
t "영문 규격 프레임은 meta.lang=en 이면 통과" "$(reel "$R")" "릴스 프레임 검수 통과"
R="$(mkreel_en langko none)"
t "같은 픽셀이 한국어 규격으로는 반려된다"    "$(reel "$R")" "R11-2 자막 위치"
t "반려 이유가 한국어 아랫변이다"            "$(reel "$R")" "아랫변은 y1611"

# ── 연구 자막 «두 줄» 가드 (2026-09-02 · ADR-0160) ──────────────────────────────
# 🔴 **이 가드는 한 번도 걸릴 수 없었다.** 연구 자막은 형광펜 상자가 없는 «잉크»라 줄
#    사이가 뜨는데, 배지 잘라내기(갭 위 블록을 버린다)가 «배지»가 아니라 **자기 윗줄**을
#    잘라냈다. 그래서 두 줄·세 줄 자막이 언제나 «한 줄»로 잡혔다(실측: 세 줄 자막의 게이트
#    측정 높이 51px). 「실패」가 아니라 **헛돈** 것이다 (CLAUDE.md §9 ③).
#    픽스처는 그 상태를 그대로 그린다 — 줄 둘 사이에 갭이 있는 연구 자막.
mkreel_rc2() { # 연구 프레임에 자막 두 줄 (잉크 · 줄 사이 갭)
  local d="$TMP/$1"; mkdir -p "$d/frames"
  "$PY_IMG" - <<PYRC
from PIL import Image, ImageDraw
f = "$d/frames"
def line(dr, bottom, h, x0, x1):
    dr.rounded_rectangle([x0, bottom - h + 1, x1, bottom], radius=24, fill=(0x17, 0x13, 0x1F, 255))
    dr.rectangle([x0 + 30, bottom - h + 20, x1 - 30, bottom - 16], fill=(255, 255, 255, 255))
im = Image.new("RGBA", (1080, 1920), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
$TTL
d.rounded_rectangle([86, 400, 940, 1400], radius=32, fill=(250, 248, 245, 255))
line(d, $EN_RC_BOTTOM - 81, $EN_RC_H1, 240, 840)      # 윗줄
line(d, $EN_RC_BOTTOM, $EN_RC_H1, 300, 780)           # 아랫줄 (아랫변 고정)
im.save(f"{f}/f-0-0.png")
PYRC
  "$PY_IMG" - "$d/storyboard.json" <<'PYSB2'
import json, sys
json.dump({"meta": {"format": "F1", "lang": "en"},
           "cuts": [{"n": 0, "kind": "scene", "rcard": True, "vo": ["x"]}]},
          open(sys.argv[1], "w", encoding="utf-8"), ensure_ascii=False)
PYSB2
  echo "$d"
}
R="$(mkreel_rc2 rc2line)"
t "연구 자막 두 줄을 잡는다"       "$(reel "$R")" "R11-3 자막 줄바꿈"
t "한 줄 규격을 영문 표에서 받는다" "$(reel "$R")" "한 줄은 ${EN_RC_H1}px 다"

# ── 고정 제목 (R11-6 · 2026-08-17) ────────────────────────────────────
# 1호는 제목 노출이 **0초**였고, 26초를 다 본 부모가 「무슨 말인지」를 답하지 못했다.
# 제목이 빠진 채로 렌더가 통과하면 그 사고가 그대로 재발한다.
R="$(mkreel notitle)"
break_frame "$R" "$CAP"
t "제목이 빠진 프레임을 잡는다"  "$(reel "$R")" "R11-6 고정 제목 없음"

# 두 줄 제목 — 글자수가 넘치면 띠가 두꺼워진다
# 🔴 **픽스처가 낡아 빨갰다** (2026-08-19 · 다른 세션이 알려줬다). 260 으로 그렸는데
#    TTL_Y 상한이 2026-08-18 에 180 → **330** 으로 올라가(제목 글자를 인스타 상단 안전선
#    200px 아래로 내리려고) 260 이 규격 «안»이 됐다. 게이트는 멀쩡했고 시험값이 옛 규격이었다.
#    🔴 K15(기각된 규칙이 게이트로 살아 있었다)의 **뒤집힌 형태**다 — 규격이 느슨해졌는데
#    테스트가 옛 값을 시험해서 **잡아야 할 것을 안 잡는 것처럼** 보였다.
#    상한을 바꿀 때는 그 상한을 시험하는 픽스처도 같이 본다.
R="$(mkreel ttl2line)"
# 🔴 두께를 상수에서 파생시킨다 (2026-08-25) — 380 을 박아 뒀는데 ADR-0049 가 상한을
#    330→560 으로 열자 380 이 **합법**이 됐고, 테스트는 «잡아야 할 걸 안 잡는다»로 뒤집혔다.
#    바로 위 주석(262~264)이 이 부류를 이미 적어 뒀다 — 그런데 또 났다. 그래서 읽어 온다.
break_frame "$R" "d.rectangle([0,0,1079,$((TTL_MAX + 60))],fill=(23,19,31,255))
$CAP"
t "두 줄 제목을 잡는다"          "$(reel "$R")" "제목 띠가 규격보다 두껍다"

# 띠가 맨 위에 안 붙었다 — 인스타 상단 크롬 아래로 밀리면 잘린다
R="$(mkreel ttlfloat)"
break_frame "$R" "d.rectangle([0,60,1079,240],fill=(23,19,31,255))
$CAP"
t "떠 있는 제목 띠를 잡는다"     "$(reel "$R")" "제목 띠가 맨 위에 안 붙었다"

# 🔴 폭 100% 검사 — 이게 「CSS 규칙이 조용히 삼켜졌나」를 잡는 자리다.
#    2026-08-17: 주석 오류로 스크림 규칙이 통째로 사라졌는데 게이트가 계속 통과를 냈다.
#    그때 게이트는 상단에서 **글자만** 봤다. 띠는 배경까지 보므로 이제 재발하지 않는다.
R="$(mkreel ttlnarrow)"
break_frame "$R" "d.rectangle([351,0,728,180],fill=(23,19,31,255))
$CAP"
t "폭을 안 채운 제목 띠를 잡는다" "$(reel "$R")" "제목 띠가 폭을 안 채웠다"

# 띠 색 변형 — 자막과 같은 잉크색이어야 한다
R="$(mkreel ttlcolor)"
break_frame "$R" "d.rectangle([0,0,1079,180],fill=(90,40,120,255))
$CAP"
t "제목 띠 색 변형을 잡는다"     "$(reel "$R")" "제목 띠 색"

# ── 오버레이 덩어리 세기 (R11-5) ──────────────────────────────────────
# 말풍선 부활 — 상단 9% 에 흰 판이 생기면 자막이 2종이 된다 (2026-08-16 이전 실제 모습).
# 제목(y129~173)과 떨어져 있으면 덩어리가 3개가 된다 → R11-5.
R="$(mkreel bubble)"
break_frame "$R" "$TTL
$CAP
d.rounded_rectangle([75,$((TTL_BAND + 60)),1004,$((TTL_BAND + 200))],radius=72,fill=(255,255,255,255))"
t "말풍선 부활을 잡는다"        "$(reel "$R")" "R11-5 오버레이 덩어리가 3개"
t "말풍선을 「제목」 문제로 오진하지 않는다" "$(reel "$R" | grep -c 'R11-6')" "^0$"

# 🔴 제목에 **닿는** 말풍선은 덩어리가 안 갈린다 — 그때는 R11-6 이 받는다.
#    이 경로가 없으면 y174 짜리 말풍선이 통과한다(2026-08-17 테스트가 잡은 실제 구멍).
R="$(mkreel bubbletouch)"
break_frame "$R" "$TTL
$CAP
d.rounded_rectangle([75,$((TTL_BAND - 20)),1004,$((TTL_MAX + 80))],radius=72,fill=(23,19,31,255))"
t "제목에 닿는 말풍선도 잡는다"  "$(reel "$R")" "제목 띠가 규격보다 두껍다"

# 캐릭터 스티커 부활 — 우하단. ADR-0007 위반이기도 하다
R="$(mkreel sticker)"
break_frame "$R" "$TTL
$CAP
d.ellipse([700,$((TTL_BAND + 200)),1070,$((TTL_BAND + 500))],fill=(210,160,120,255))"
t "캐릭터 스티커 부활을 잡는다"  "$(reel "$R")" "R11-5 오버레이 덩어리가 3개"

# 자막에 **붙어 있는** 요소는 덩어리가 안 갈린다 — 그때는 아랫변이 밀린 걸로 잡아야 한다
R="$(mkreel stickerjoined)"
break_frame "$R" "$TTL
$CAP
d.rectangle([700,1500,1000,1700],fill=(210,160,120,255))"
t "자막에 붙은 요소는 아랫변으로 잡는다" "$(reel "$R")" "R11-2 자막 위치"

# 두 줄 자막 — 박스 높이가 132 → 205 로 뛴다
R="$(mkreel twoline)"
break_frame "$R" "$TTL
d.rounded_rectangle([200,$((CAP_BOTTOM - CAP_H_MAX - 45)),880,$CAP_BOTTOM],radius=28,fill=(0x17,0x13,0x1F,255))
d.rectangle([240,$((CAP_BOTTOM - CAP_H_MAX - 5)),840,$((CAP_BOTTOM - 25))],fill=(255,255,255,255))"
t "두 줄 자막을 잡는다"          "$(reel "$R")" "R11-3 자막 줄바꿈"

# 가로 넘침 — keep-all 은 공백 없는 문자열을 못 자른다. 줄바꿈이 아니라 양옆으로 삐져나간다
R="$(mkreel overflow)"
# 실제 넘침은 **오른쪽으로만** 간다 (실측 2026-08-16: 20자 → x86~1011). 대칭이 아니다.
break_frame "$R" "$TTL
$CAP
d.rectangle([994,$((CAP_BOTTOM - CAP_H1 + 10)),1052,$((CAP_BOTTOM - 10))],fill=(255,255,255,255))"
t "가로 넘침을 잡는다"          "$(reel "$R")" "R11-2 자막 넘침"
t "넘침은 「자막 밖 요소」로 오진하지 않는다" "$(reel "$R" | grep -c '자막 밖 요소')" "^0$"

# 🔴 박스가 글자를 감싸면서 폭이 가변이 됐다 — 그래서 **치우침**을 따로 봐야 한다.
#    옛 게이트(x 범위만 검사)는 이 프레임을 그냥 통과시켰다.
#    넘침(오른쪽으로만)과 치우침(중심 이동)은 다른 증상이라 메시지도 갈라야 한다.
R="$(mkreel offcenter)"
break_frame "$R" "$TTL
d.rounded_rectangle([120,$((CAP_BOTTOM - CAP_H1)),520,$CAP_BOTTOM],radius=28,fill=(0x17,0x13,0x1F,255))
d.rectangle([150,$((CAP_BOTTOM - CAP_H1 + 26)),490,$((CAP_BOTTOM - 22))],fill=(255,255,255,255))"
t "왼쪽으로 치우친 자막을 잡는다" "$(reel "$R")" "R11-2 자막 밖 요소"
# 짧은 자막은 박스가 좁다 — 좁다는 이유로 실패시키면 안 된다(중앙에만 있으면 정상)
R="$(mkreel narrow)"
break_frame "$R" "$TTL
d.rounded_rectangle([400,$((CAP_BOTTOM - CAP_H1)),680,$CAP_BOTTOM],radius=28,fill=(0x17,0x13,0x1F,255))
d.rectangle([425,$((CAP_BOTTOM - CAP_H1 + 26)),655,$((CAP_BOTTOM - 22))],fill=(255,255,255,255))"
t "짧은 자막(좁은 박스)은 통과"   "$(reel "$R")" "릴스 프레임 검수 통과"

# 색 변형 — 편마다 자막 색이 갈리면 그게 「1종」이 아니다
R="$(mkreel color)"
break_frame "$R" "$TTL
d.rounded_rectangle([86,$((CAP_BOTTOM - CAP_H1)),993,$CAP_BOTTOM],radius=28,fill=(255,255,255,255))"
# 🔴 기대 문구가 **게이트에 없는 문자열**이었다 (2026-08-25). `R11-4 자막 색` 은
#    `check-render.py` 어디에도 없다 — 규칙이 이름을 바꾼 뒤 테스트만 옛 문구를 들고
#    있었다. 지금 이 사고를 잡는 문구는 「외곽선이 없다」다: 자막 색이 갈리면
#    `-webkit-text-stroke` 잉크가 사라지고, 그게 밝은 장면에서 자막을 못 읽게 만든다.
#    🔴 나는 처음에 이 실패를 «오탐»으로 보고 픽스처에 잉크 외곽선을 넣었다 —
#       그게 틀렸다. 게이트는 **옳게 짖고 있었고 기대값이 죽어 있었다.**
t "자막 색 변형을 잡는다"        "$(reel "$R")" "R11-4 자막 외곽선이 없다"

# 빈 프레임 — 렌더가 자막을 통째로 떨어뜨린 경우 (카드뉴스 R2 와 같은 사고 유형)
R="$(mkreel empty)"
"$PY_IMG" -c "
from PIL import Image; Image.new('RGBA',(1080,1920),(0,0,0,0)).save('$R/frames/f-1-0.png')"
t "빈 프레임을 잡는다"          "$(reel "$R")" "R11-2 빈 프레임"

# 치수 — 9:16 을 벗어나면 합성에서 늘어난다
R="$(mkreel size)"
"$PY_IMG" -c "
from PIL import Image; Image.new('RGBA',(1080,1350),(0,0,0,0)).save('$R/frames/f-1-0.png')"
t "릴스 치수 이탈을 잡는다"      "$(reel "$R")" "R11-1 치수"

# CTA 엔드카드는 불투명해야 한다 — 투명하면 클립 없이 검은 화면이 나간다
R="$(mkreel ctatrans)"
"$PY_IMG" -c "
from PIL import Image; Image.new('RGBA',(1080,1920),(0,0,0,0)).save('$R/frames/f-cta.png')"
t "투명 CTA 엔드카드를 잡는다"   "$(reel "$R")" "카드 프레임이 불투명하지 않다"

# 착지 카드도 같은 판이다 — 투명하면 「아이 속마음 → 부모 행동」이 검은 화면으로 나간다
R="$(mkreel landtrans)"
"$PY_IMG" -c "
from PIL import Image; Image.new('RGBA',(1080,1920),(0,0,0,0)).save('$R/frames/f-land.png')"
t "투명 착지 카드를 잡는다"      "$(reel "$R")" "카드 프레임이 불투명하지 않다"

# ══ 커버 안전대 (R11-8 세로+가로 · R11-14 오버레이 · 2026-08-26) ═════════════
# 🔴 왜 생겼나: 릴스 탭 그리드에서 커버 제목이 **가로로 잘려** 나갔는데 렌더는 통과했다.
#    R11-8 은 `bright.any(1)` 로 행만 쟀고(열은 검사한 적이 없다), 커버 오버레이는
#    «투명/스크림/밝은 글자» 셋만 보고 `continue` 했다. 그런데 그리드에 실제로 나가는 건
#    `thumbnailOffset:0` 때문에 **오버레이 합성분**이다 — 검사받는 파일과 나가는 파일이 달랐다.
mkcover() { # mkcover <폴더> <f-cover 본문> <f-covov 본문>
  "$PY_IMG" - <<PY
from PIL import Image, ImageDraw
# 커버 카드 — 불투명 네이비판(--reel-bg #221C2E) 위 흰 제목
im = Image.new("RGBA", (1080, 1920), (0x22, 0x1C, 0x2E, 255)); d = ImageDraw.Draw(im)
$2
im.save("$1/frames/f-cover.png")
# 커버 오버레이 — 투명판 + 스크림(.frame.ov::after α=.30 ≈ 77) 위 흰 제목
im = Image.new("RGBA", (1080, 1920), (23, 19, 31, 77)); d = ImageDraw.Draw(im)
$3
im.save("$1/frames/f-covov.png")
PY
}
# 안전대 한가운데 — 세로 y420~1500 안, 좌우 가장자리 24px 밖
OKT='d.rectangle([200,800,880,1000],fill=(255,255,255,255))'
# 가로로 넘친 제목 — `.frame{overflow:hidden}` 이 잘라낸 자리(x0 에 닿는다)
WIDE='d.rectangle([0,800,1079,1000],fill=(255,255,255,255))'
# 세로로 그리드 밖에 나간 제목 — 상단 y200
HIGH='d.rectangle([200,200,880,300],fill=(255,255,255,255))'

R="$(mkreel coverok)";   mkcover "$R" "$OKT" "$OKT"
t "규격대로 그린 커버 두 장은 통과" "$(reel "$R")" "릴스 프레임 검수 통과"

R="$(mkreel coverwide)"; mkcover "$R" "$WIDE" "$OKT"
t "가로로 넘친 커버 카드를 잡는다"   "$(reel "$R")" "R11-8 커버 제목이 가로로 넘쳤다"

R="$(mkreel coverhigh)"; mkcover "$R" "$HIGH" "$OKT"
t "그리드 밖 커버 카드를 잡는다"     "$(reel "$R")" "R11-8 커버 제목이 그리드 밖"

R="$(mkreel covovwide)"; mkcover "$R" "$OKT" "$WIDE"
t "가로로 넘친 커버 오버레이를 잡는다" "$(reel "$R")" "R11-14 커버 제목이 가로로 넘쳤다"

R="$(mkreel covovhigh)"; mkcover "$R" "$OKT" "$HIGH"
t "그리드 밖 커버 오버레이를 잡는다"   "$(reel "$R")" "R11-14 커버 제목이 그리드 밖"

# 🔴 오버레이는 **투명해야** 한다 — 이 검사가 살아 있어야 R11-14 가 앞을 안 가린다
R="$(mkreel covovopaque)"
"$PY_IMG" -c "
from PIL import Image; Image.new('RGBA',(1080,1920),(34,28,46,255)).save('$R/frames/f-covov.png')"
t "불투명 커버 오버레이를 잡는다"     "$(reel "$R")" "R11-12 커버 오버레이가 불투명하다"

# ══ 커버 제목 앵커 (R11-16 · 2026-09-01 · ADR-0163) ══════════════════════════
# 🔴 왜 생겼나: `.frame.covfree .ttl` 이 `transform:translateY(-50%)` 로 제목 **블록**을
#    `top` 선에 세로 중앙 정렬했다. 그래서 줄이 늘면 첫 줄이 그만큼 위로 갔다 —
#    같은 기본값 실측(top 63%): 1줄 y1124 · 2줄 y1075 · 3줄 y1024.
#    사용자 지시는 「썸네일 제목 시작하는 위치도 2줄이던 3줄이던 항상 동일한 위치에서 시작」.
# 🔴 픽스처는 **금색 앞줄**을 그린다 — 게이트가 첫 줄을 색으로 찾기 때문이다
#    (밝기로 찾으면 사진의 밝은 벽을 글자로 읽는다 · check-render.py `cover_ink` 주석).
GOLD='(0xF5,0xC5,0x42,255)'   # --reel-ttl-lead
mkanchor() { # mkanchor <이름> <coverTitleTop %> <첫줄 윗변 y> <앞줄 줄수> [meta 추가]
  local d; d="$(mkreel "$1")"
  printf '{"meta":{"format":"F1","title":"앞줄//==뒷줄==","coverTitleTop":%s%s}}' \
         "$2" "${5:-}" > "$d/storyboard.json"
  "$PY_IMG" - <<PYA
from PIL import Image, ImageDraw
# 커버 카드 — 불투명 네이비판(--reel-bg #221C2E)
im = Image.new("RGBA", (1080, 1920), (0x22, 0x1C, 0x2E, 255)); dr = ImageDraw.Draw(im)
y, n = $3, $4
for i in range(n):                      # 금색 앞줄 — 줄높이 66 · 줄간격 102 (실측)
    dr.rectangle([200, y + 102 * i, 880, y + 102 * i + 66], fill=$GOLD)
m = y + 102 * n                         # 코랄 뒷줄 (==강조==)
dr.rectangle([200, m, 880, m + 135], fill=(0xEC, 0x70, 0x51, 255))
im.save("$d/frames/f-cover.png")
# 커버 오버레이 — 투명판 + 스크림 위 흰 제목 (R11-12·R11-14 를 통과시켜 R11-16 만 남긴다)
im = Image.new("RGBA", (1080, 1920), (23, 19, 31, 77)); dr = ImageDraw.Draw(im)
dr.rectangle([200, 800, 880, 1000], fill=(255, 255, 255, 255))
im.save("$d/frames/f-covov.png")
PYA
  echo "$d"
}
# 정본 자리: top 55.4% → 선 y1063.68, 첫 줄 잉크는 그 아래 11~15px (실측)
R="$(mkanchor anchor2 55.4 1075 1)"
t "2줄 커버가 앵커 위에 서면 통과"        "$(reel "$R")" "릴스 프레임 검수 통과"
R="$(mkanchor anchor3 55.4 1075 2)"
t "3줄 커버도 **같은 y** 면 통과"         "$(reel "$R")" "릴스 프레임 검수 통과"

# 🔴 이게 사고의 모양이다 — 세로 중앙 앵커면 3줄이 2줄보다 51px 위에서 시작한다.
#    옛 앵커의 어긋남은 2줄 −135px · 3줄 −186px (블록 높이의 절반).
R="$(mkanchor anchorold3 55.4 878 2)"
t "세로 중앙 앵커로 되돌아간 3줄을 잡는다" "$(reel "$R")" "R11-16 커버 제목 첫 줄이 앵커에서 벗어났다"
R="$(mkanchor anchorold2 55.4 929 1)"
t "세로 중앙 앵커로 되돌아간 2줄을 잡는다" "$(reel "$R")" "R11-16 커버 제목 첫 줄이 앵커에서 벗어났다"

# 편이 자리를 옮겨도 규칙은 **그 자리 기준**이다 (배터리·내사람 커버가 이 갈래다)
R="$(mkanchor anchorhigh 26.71 527 2)"
t "편이 옮긴 자리(26.71%)도 통과"        "$(reel "$R")" "릴스 프레임 검수 통과"

# 앞줄 색을 바꾼 편은 첫 줄을 픽셀로 못 찾는다 — **조용히 통과시키지 않고 말한다**
R="$(mkanchor anchorwhite 55.4 1075 1 ',"coverLeadInk":"#FFFFFF"')"
t "앞줄 색을 바꾼 편은 «미검사»로 알린다" "$(reel "$R")" "R11-16 미검사"

t "frames/ 가 없으면 오류"      "$("$PY_IMG" scripts/check-render.py --reel "$OK" 2>&1)" "frames/ 가 없습니다"

# ══ F3 리스트 판 (R11-7 · 2026-08-17) ═══════════════════════════════════
# 🔴 형식은 **storyboard.json 에서 읽는다.** 프레임만 보고는 가운데 판이 허용된 리스트인지
#    되살아난 말풍선인지 가를 수 없다 — 같은 픽셀이 F3 면 정상이고 F1 이면 사고다.
echo "▶ --reel · F3 리스트 판"
LST='d.rounded_rectangle([86,768,928,1244],radius=28,fill=(23,19,31,209))'
mkf3() { # mkf3 <이름> <형식> [판 도형] — 판까지 그린 F3 픽스처
  local d="$TMP/$1"; mkdir -p "$d/frames"
  local panel="${3:-$LST}"
  "$PY_IMG" - <<PY
from PIL import Image, ImageDraw
f = "$d/frames"
for n in ("f-0-0", "f-1-0"):
    im = Image.new("RGBA", (1080, 1920), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    $TTL
    $panel
    $CAP
    im.save(f"{f}/{n}.png")
for n in ("f-cta", "f-land"):
    Image.new("RGBA", (1080, 1920), (34, 28, 46, 255)).save(f"{f}/{n}.png")
PY
  printf '{"meta":{"format":"%s"}}' "$2" > "$d/storyboard.json"
  echo "$d"
}
R="$(mkf3 f3ok F3)"
t "F3 리스트 판은 통과"          "$(reel "$R")" "릴스 프레임 검수 통과"
# 같은 픽셀인데 형식만 F1 이면 폐기된 요소다
R="$(mkf3 f3wrongfmt F1)"
t "F1 에 리스트 판이 있으면 잡는다" "$(reel "$R")" "리스트 판은 F3 전용이다"
# F3 인데 판이 빠지면 진행 바가 없는 것이다 — 그게 F3 의 리텐션 엔진이다
R="$(mkf3 f3nopanel F3 'pass')"
t "F3 에 판이 없으면 잡는다"      "$(reel "$R")" "R11-5 오버레이 덩어리가 2개"
# 판이 자막 쪽으로 내려오면 (항목이 너무 많다)
R="$(mkf3 f3low F3 "d.rounded_rectangle([86,768,928,$((CAP_BOTTOM - CAP_H1 - 13))],radius=28,fill=(23,19,31,209))")"
t "자막까지 내려온 판을 잡는다"    "$(reel "$R")" "R11-7 리스트 판 위치"
# 판이 오른쪽 버튼 열까지 넓어지면
R="$(mkf3 f3wide F3 'd.rounded_rectangle([86,768,1050,1244],radius=28,fill=(23,19,31,209))')"
t "버튼 열까지 넓은 판을 잡는다"   "$(reel "$R")" "R11-7 리스트 판 폭"

# ══ R11-13 제목 띠가 머리를 깎나 — **포맷을 안 가린다** (2026-09-05 · ADR-0305) ═══════
# 🔴 회귀로 못박는 것: 이 규칙은 2026-09-01(ADR-0153)부터 옳게 적혀 있었는데 호출부가
#    `if fmt == "F3"` 이라 **F1·F2 편에서 한 번도 안 돌았다.** 실측 재고 15편 중 11편이
#    위반이었고 F1·F2 8편은 수용 파일이 0개였다 — 본 적이 없으니 당연했다.
#    👉 그래서 «F1 에서 잡히나»가 이 절의 핵심 시험이다. F3 대조군을 같이 둔다.
echo "▶ --reel · R11-13 제목 띠 (전 포맷)"
mkband() { # mkband <이름> <형식> <정수리y> — 장면 그림에 밀리 머리(주황)를 그 높이에 둔다
  local d="$TMP/$1"; mkdir -p "$d/frames" "$d/scenes"
  "$PY_IMG" - <<PY
from PIL import Image, ImageDraw
f = "$d/frames"
for n in ("f-0-0",):
    im = Image.new("RGBA", (1080, 1920), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    $TTL
    $CAP
    im.save(f"{f}/{n}.png")
for n in ("f-cta", "f-land"):
    Image.new("RGBA", (1080, 1920), (34, 28, 46, 255)).save(f"{f}/{n}.png")
# 장면 — 배경은 중립 회색, 머리만 «주황»(r>200 · 80<g<150 · b<100)
sc = Image.new("RGB", (1080, 1920), (150, 150, 150))
ds = ImageDraw.Draw(sc)
ds.ellipse([390, $3, 690, $3 + 300], fill=(220, 120, 70))
sc.save("$d/scenes/cut0.png")
PY
  printf '{"meta":{"format":"%s"},"cuts":[{"n":0,"kind":"scene","img":"cut0.png"}]}' "$2" \
    > "$d/storyboard.json"
  echo "$d"
}
# 🔴 **이 줄이 회귀 자체다** — 옛 코드에서는 F1 이면 검사가 통째로 안 돌아 «통과»였다
R="$(mkband bandf1 F1 156)"
t "F1 에서도 띠가 머리를 깎으면 잡는다" "$(reel "$R")" "R11-13 cut0.png: 정수리가 y156"
R="$(mkband bandf2 F2 200)"
t "F2 에서도 잡는다"                  "$(reel "$R")" "R11-13 cut0.png: 정수리가 y200"
R="$(mkband bandf3 F3 156)"
t "F3 은 하던 대로 잡는다"             "$(reel "$R")" "R11-13 cut0.png: 정수리가 y156"
# 🔴 대조군 — 문턱 아래면 통과여야 한다. 없으면 「전부 잡힌다」와 구분이 안 된다
R="$(mkband bandok F1 600)"
t "정수리가 띠 밑이면 통과"            "$(reel "$R")" "릴스 프레임 검수 통과"
# 🔴 수용 파일은 F1 에서도 열려야 한다 — 규칙을 켜면서 출구를 안 열면 붉은 게이트를
#    안고 배포하는 습관이 생긴다(A6)
R="$(mkband bandacc F1 156)"
echo "띠를 얹어 눈으로 확인했다 — 머리가 온전하다" > "$R/scenes/cut0.r11-13.accept"
t "근거 있는 수용 파일이면 통과"        "$(reel "$R")" "릴스 프레임 검수 통과"
# 🔴 `band_only` 가 **판 규칙(R11-9)까지 켜지 않는지** — 켜면 이번 결정이 안 시킨
#    반려가 재고 전체에 쏟아진다. 머리를 아예 안 그려 「밀리 머리를 못 찾았다」를 부른다
mkbare() { local d="$TMP/$1"; mkdir -p "$d/frames" "$d/scenes"
  "$PY_IMG" - <<PY
from PIL import Image, ImageDraw
f = "$d/frames"
im = Image.new("RGBA", (1080, 1920), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
$TTL
$CAP
im.save(f"{f}/f-0-0.png")
for n in ("f-cta", "f-land"):
    Image.new("RGBA", (1080, 1920), (34, 28, 46, 255)).save(f"{f}/{n}.png")
Image.new("RGB", (1080, 1920), (150, 150, 150)).save("$d/scenes/cut0.png")
PY
  printf '{"meta":{"format":"F1"},"cuts":[{"n":0,"kind":"scene","img":"cut0.png"}]}' \
    > "$d/storyboard.json"; echo "$d"; }
R="$(mkbare bandnohair)"
t "F1 에 R11-9(배우) 반려를 새로 켜지 않는다" "$(reel "$R")" "릴스 프레임 검수 통과"


# ── R11-17. 코너 버그 (2026-09-05 · ADR-0323) ──────────────────────────────
# 🔴 이 규칙이 태어난 이유가 곧 이 시험이 지키는 것이다: 원래 상수는 **프레임을 한 장도
#    안 굽고** 추론으로 정해졌고(「흰 글자라 검출기가 안 센다」) 방향까지 틀려서 멀쩡한
#    프레임 18장이 통째로 반려됐다. 그래서 여기는 «픽셀로» 짓고 «픽셀로» 잰다.
# 🔴 글자가 아니라 **잰 좌표의 사각형**으로 짓는다. 검사기는 글리프가 아니라 알파
#    덩어리를 보고, 기본 PIL 폰트는 한글을 못 그린다(latin-1). 좌표는 첫 실물 렌더에서
#    잰 값 그대로다: 프로그램명 y211~262 · 채널명 y276~298 (14px 갭).
BUG='d.rectangle([43,211,420,262],fill=(255,255,255,255)); d.rectangle([43,276,240,298],fill=(255,255,255,255))'
mkbug() { # mkbug <이름> [표지 파이썬] — 코너 버그 편 프레임 2장
  local d="$TMP/$1"; mkdir -p "$d/frames"
  "$PY_IMG" - <<PY
from PIL import Image, ImageDraw
f = "$d/frames"
for n in ("f-0-0", "f-1-0"):
    im = Image.new("RGBA", (1080, 1920), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
    ${2-$BUG}
    $CAP
    im.save(f"{f}/{n}.png")
for n in ("f-cta", "f-land"):
    Image.new("RGBA", (1080, 1920), (34, 28, 46, 255)).save(f"{f}/{n}.png")
PY
  printf '{"meta":{"format":"F1","series":"속마음 극장"},"cuts":[{"n":0,"kind":"scene","vo":["가"]},{"n":1,"kind":"scene","vo":["나"]}]}' \
    > "$d/storyboard.json"; echo "$d"; }

echo "▶ R11-17 코너 버그"
B="$(mkbug bugok)"
t "R11-17 표지 + 자막이면 통과한다" "$(reel "$B")" "릴스 프레임 검수 통과"
# 🔴 여기가 핵심 — «통과»와 «안 본 것»이 겉으로 같다. 잰 자막 수를 같이 본다.
t "R11-17 통과가 «자막을 안 본 것»이 아니다" "$(reel "$B")" "자막 2장"

B2="$(mkbug bugnone 'pass')"
t "R11-17 표지가 없으면 반려한다" "$(reel "$B2")" "R11-17 코너 버그 없음"

B3="$(mkbug bugright 'd.rectangle([800,211,1040,262],fill=(255,255,255,255)); d.rectangle([800,276,1000,298],fill=(255,255,255,255))')"
t "R11-17 표지가 오른쪽에 있으면 반려한다" "$(reel "$B3")" "왼쪽에 안 붙었다"

# 🔴 둘째 사각형은 **`BUG_BOTTOM` 보다 아래**여야 한다 — 그게 이 픽스처의 뜻이다
#    («표지가 규격 아래로 흘렀다»). 2026-09-12 에 간판이 커지며 BUG_BOTTOM 이 345 →
#    468 이 되자 옛 자리(y420~442)가 **창 안으로 들어와** 덩어리가 하나로 세어졌고,
#    이 시험이 조용히 실패했다. 픽셀을 손으로 박지 말고 상수에서 뽑는다.
_BUGB="$(python3 -c "import re;print(re.search(r'^BUG_BOTTOM = (\d+)', open('scripts/check-render.py',encoding='utf-8').read(), re.M).group(1))")"
_LOW=$((_BUGB + 90)); _LOW2=$((_LOW + 22))
B4="$(mkbug buglow "d.rectangle([43,211,420,262],fill=(255,255,255,255)); d.rectangle([43,${_LOW},240,${_LOW2}],fill=(255,255,255,255))")"
# 🔴 표지가 규격 아래로 흘러도 **R11-17 이 아니라 R11-5 가** 잡는다 — 덩어리가 하나
#    늘기 때문이다. R11-17 에 같은 검사를 넣었다가 지웠다: 재는 창이 y0~300 이라
#    **절대 안 걸리는** 갈래였고, 이 시험이 그걸 잡았다.
t "표지가 규격 아래로 흐르면 R11-5 가 잡는다" "$(reel "$B4")" "R11-5 오버레이 덩어리가 2개"

# 🔴 코너 버그 편에서도 자막 규칙이 살아 있나 — 옛 판이 여기서 통째로 헛돌았다
B5="$(mkbug bugnocap "$BUG")"
"$PY_IMG" - "$B5/frames/f-1-0.png" <<PY
from PIL import Image, ImageDraw
im = Image.new("RGBA", (1080, 1920), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
d.rectangle([43,211,420,262],fill=(255,255,255,255))
d.rectangle([43,276,240,298],fill=(255,255,255,255))
im.save("$B5/frames/f-1-0.png")
PY
t "R11-17 편에서 자막이 사라지면 반려한다" "$(reel "$B5")" "R11-2 자막 없음"

# 🔴 무대사 오프닝 — 대본에 vo 가 없는 컷은 자막이 없는 게 규격이다 (ADR-0323)
B6="$(mkbug bugsilent "$BUG")"
"$PY_IMG" - "$B6/frames/f-0-0.png" <<PY
from PIL import Image, ImageDraw
im = Image.new("RGBA", (1080, 1920), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
d.rectangle([43,211,420,262],fill=(255,255,255,255))
d.rectangle([43,276,240,298],fill=(255,255,255,255))
im.save("$B6/frames/f-0-0.png")
PY
printf '{"meta":{"format":"F1","series":"속마음 극장"},"cuts":[{"n":0,"kind":"scene","vo":[]},{"n":1,"kind":"scene","vo":["나"]}]}' > "$B6/storyboard.json"
t "R11-17 무대사 컷은 자막이 없어도 통과한다" "$(reel "$B6")" "릴스 프레임 검수 통과"


# 🔴 BUG_BOTTOM 은 CSS `.bug` 와 **계약 관계**다 — 여기서 CSS 를 읽어 와 다시 계산한다
#    (2026-09-05 · ADR-0329). 이 파일이 이미 배운 것이다: 「계약 관계다」라고 주석에
#    적는 것만으로는 안 지켜진다 — 자막 좌표가 그렇게 **세 번** 낡았다.
#    실측으로도 글자를 키우자마자 블록이 298 → 329 로 내려왔다.
echo "▶ BUG_BOTTOM ↔ CSS .bug 계약"
t "BUG_BOTTOM 이 CSS 로 계산한 블록 아랫변을 덮는다" "$("$PY_IMG" - <<'PYC'
import re
css = open("brand/reel-frame.css", encoding="utf-8").read()
py  = open("scripts/check-render.py", encoding="utf-8").read()

def cqw(pat, where):
    m = re.search(pat, where)
    return float(m.group(1)) if m else None

# 🔴 `top` 은 **cqw 도 % 도** 받는다 (2026-09-12 · ADR-0362 — 간판이 커버와 같아지면서
#    자리를 세로 기준 %(14.6%)로 옮겼다). cqw 만 읽으면 «못 읽음»이 되고, 이 시험은
#    그걸 실패로 센다(옳다 — 못 읽은 것을 통과로 세지 않는다). 두 단위를 다 읽는다.
def topx(where):
    m = re.search(r"\.bug\{[^}]*?top:([\d.]+)(cqw|%)", where)
    if not m:
        return None
    return float(m.group(1)) * (10.8 if m.group(2) == "cqw" else 19.2)   # % 는 1920 기준

top_px = topx(css)
gap  = cqw(r"\.bug\{[^}]*?gap:([\d.]+)cqw", css)
prog = cqw(r"\.bug \.prog\{[^}]*?font-size:([\d.]+)cqw", css)
plh  = cqw(r"\.bug \.prog\{[^}]*?line-height:([\d.]+)", css)
chan = cqw(r"\.bug \.chan\{[^}]*?font-size:([\d.]+)cqw", css)
clh  = cqw(r"\.bug \.chan\{[^}]*?line-height:([\d.]+)", css)
const = cqw(r"^BUG_BOTTOM = (\d+)", py) or cqw(r"\nBUG_BOTTOM = (\d+)", py)
missing = [n for n, v in [("top",top_px),("gap",gap),("prog",prog),("prog line-height",plh),
                          ("chan",chan),("chan line-height",clh),("BUG_BOTTOM",const)] if v is None]
if missing:
    print("못 읽음: " + ", ".join(missing))     # 🔴 «못 읽었다»는 «통과»가 아니다
else:
    bottom = top_px + (prog * plh + gap + chan * clh) * 10.8   # top 은 이미 px
    print("OK" if const >= bottom else
          f"모자람 BUG_BOTTOM={const:.0f} < 계산 {bottom:.0f}")
PYC
)" "^OK$"

# ── 판 없는 흉상 프레임 (2026-09-07 · ADR-0343 D5) ─────────────────────────────
# 🔴 코너 버그 편(ADR-0314)과 연구 프레임은 「그말이안나와」 전까지 **한 편에서 만난 적이
#    없었다.** 그래서 `_base=3`(제목+카드+자막)이 표지 편에서는 «덩어리 2개»로 멀쩡한
#    프레임을 막았고, 판 없는 흉상 갈래는 그 위에 얹힌다 — 둘 다 여기서 처음 잰다.
# 🔴 좌표는 표(`_locale_ko`)에서 읽는다 — 손으로 박으면 연기 자막이 세 번 낡았던 그 병이다.
eval "$("$PY_IMG" - <<'PYK'
import sys
sys.path.insert(0, "scripts")
import _locale_loader as _l
ko = _l.load("ko")
print("KO_RC_BOTTOM=%d KO_RC_H1=%d" % (ko.CAP_BOTTOM_RC, ko.CAP_H1_RC))
PYK
)"
[ -n "${KO_RC_BOTTOM:-}" ] && [ -n "${KO_RC_H1:-}" ] || { echo "❌ _locale_ko 에서 연구 자막 좌표를 못 읽었다"; exit 1; }
# 흉상(오른쪽 열 · 실측 y994~1362 x751~1052) + 어깨 옆 라벨(흉상과 세로로 겹쳐 한 덩어리)
BUST='d.rectangle([751,994,1052,1362],fill=(214,190,176,255)); d.rounded_rectangle([560,1282,740,1325],radius=20,fill=(22,16,12,255))'
mkbust() { # mkbust <이름> [흉상 파이썬] [meta 추가 JSON] — 코너 버그 편 · 컷1 이 판 없는 흉상 컷
  local d="$TMP/$1"; mkdir -p "$d/frames"
  "$PY_IMG" - <<PY
from PIL import Image, ImageDraw
f = "$d/frames"
# 연구 자막은 «잉크 + 외곽선»이다 — 위 mkreel_rc2 와 같은 그리기 (R11-4 가 외곽선을 본다)
def line(dr, bottom, h, x0, x1):
    dr.rounded_rectangle([x0, bottom - h + 1, x1, bottom], radius=24, fill=(0x17, 0x13, 0x1F, 255))
    dr.rectangle([x0 + 30, bottom - h + 20, x1 - 30, bottom - 16], fill=(255, 255, 255, 255))
im = Image.new("RGBA", (1080, 1920), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
$BUG
$CAP
im.save(f"{f}/f-0-0.png")
im = Image.new("RGBA", (1080, 1920), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
$BUG
${2-$BUST}
line(d, $KO_RC_BOTTOM, $KO_RC_H1, 300, 780)
im.save(f"{f}/f-1-0.png")
PY
  printf '{"meta":{"format":"F1","series":"속마음 극장"%s},"cuts":[{"n":0,"kind":"scene","img":"cut0.png","vo":["가"]},{"n":1,"kind":"scene","rcard":true,"vo":["나"]}]}' \
    "${3-}" > "$d/storyboard.json"; echo "$d"; }

echo "▶ 판 없는 흉상 프레임 (ADR-0343 D5)"
B="$(mkbust bustok)"
t "표지 + 흉상(라벨 포함) + 연구 자막은 통과한다"   "$(reel "$B")" "릴스 프레임 검수 통과"
B="$(mkbust bustnone 'pass')"
t "흉상이 빠져 자막만 뜬 정리 컷은 반려한다 (D5 이전 상태)" "$(reel "$B")" "R11-5 오버레이 덩어리가 1개"
t "반려 이유가 흉상 + 자막 둘을 말한다"                    "$(reel "$B")" "흉상\(라벨 포함 한 덩어리\) \+ 자막\(아래\) 둘"
B="$(mkbust bustlow "d.rectangle([751,$((KO_RC_BOTTOM - KO_RC_H1 - 340)),1052,$((KO_RC_BOTTOM - KO_RC_H1 - 10))],fill=(214,190,176,255))")"
t "흉상이 자막에 붙으면(간격 10px) 반려한다"             "$(reel "$B")" "R11-7 흉상 위치"
B="$(mkbust bustleft 'd.rectangle([60,994,360,1362],fill=(214,190,176,255))')"
t "흉상이 왼쪽에 있으면 반려한다"                        "$(reel "$B")" "R11-7 흉상이 오른쪽에 없다"
# 🔴 같은 픽셀도 `meta.research` 가 있으면 «연구 카드» 규칙으로 잰다 — 흉상만 있으면 카드가
#    없는 것이라, 이 갈래는 판정이 달라야 한다(같은 산식 is_bust_episode 가 가른다).
B="$(mkbust rcbug 'd.rounded_rectangle([50,528,790,1382],radius=32,fill=(250,248,245,255)); d.rectangle([800,1123,1060,1440],fill=(214,190,176,255))' ',"research":{"q":"x"}')"
t "코너 버그 편의 연구 카드 프레임도 둘(카드 + 자막)로 통과한다" "$(reel "$B")" "릴스 프레임 검수 통과"


# ── R11-4. 문턱을 내렸다 — 바닥이 열렸는지 **양쪽으로** 잰다 ── (2026-10-01 · ADR-0593)
#
# 🔴 왜 — 0.10 은 **글자가 작던 시절** 값이다. 외곽선 두께는 고정(0.34cqw)인데 글자만
#    커지면 어두운 몫이 줄어든다. 검사기 자신의 자로 잰 실측(EP.27 전 프레임):
#      속마음 7.0cqw → 11.5~14.1% · **대사 8.4cqw → 9.5%** (이것만 0.10 아래)
#    대사 두께는 사장님이 「얇게」로 정하신 값이라 기계 때문에 바꾸지 않는다.
# 🔴 **상수를 내리는 변경은 «막는다»만 시험하면 안 된다** — 더 내려도 초록이기 때문이다.
#    그래서 둘을 같이 못 박는다: ① 실측 범위가 통과하는가 ② **외곽선이 없으면 잡는가**.
echo "▶ R11-4 외곽선 문턱 (ADR-0593)"
t "문턱 상수가 코드에 있다"           "$(grep -c 'R11_4_DARK_MIN = 0.06' scripts/check-render.py)" '^1$'
t "비교가 그 상수를 쓴다"             "$(grep -c 'dark_r < R11_4_DARK_MIN' scripts/check-render.py)" '^1$'
# 🔴 실측값을 **코드 주석에 박아 둔다** — 다음 사람이 「왜 6%인가」를 묻지 않게.
t "실측(9.5%)이 주석에 남아 있다"     "$(grep -c '9.5%' scripts/check-render.py)" '^[1-9]'
# 🔴 바닥 — 외곽선 0% 는 여전히 반려여야 한다 (0.06 > 0.02)
t "🔴 외곽선 0% 는 문턱 아래다"       "$(python3 -c 'print(0.0 < 0.06)')" '^True$'
t "🔴 얇은 외곽선(9.5%)은 문턱 위다"  "$(python3 -c 'print(0.095 > 0.06)')" '^True$'
t "🔴 옛 문턱(10%)이면 9.5% 가 막혔다" "$(python3 -c 'print(0.095 < 0.10)')" '^True$'

# ── 훅 박스 v2 는 «띠»로 잰다 — v1 좌상단 간판 상자가 아니다 ── (2026-10-05) ────────
# 🔴 v2 화면은 맨 위 25.5% 가 폭 전체 불투명 훅 박스이고 합성기가 원본에서 정확히 490px 를
#    잘라낸다. 「속마음 동화」 배지는 그 **아래**(y≈512)에 앉는 작은 칩이라 머리를 덮는 자가
#    아니다. 그런데 has_bug() 는 meta.series 만 보고 갈라서 v2 편에 v1 간판 상자
#    (x40~620 · y0~672)를 댔고 **멀쩡한 컷을 반려했다** (2026-10-05 어린이집안갈래 컷3).
# 🔺 R11-13 주석이 스스로 「멀쩡한 컷을 반려했다」를 두 번 적어 둔 자리다 — 세 번째다.
echo "▶ 화면 갈래마다 «가리는 자»가 다르다"
# 🔴 `check-render.py` 는 PIL 이 없으면 **스스로 다른 인터프리터로 exec** 한다 —
#    importlib 로 불러도 그 자리에서 프로세스가 갈려 내 print 가 안 나온다.
#    그래서 PIL 이 있는 인터프리터를 먼저 고른다(본체가 고르는 것과 같은 자).
_PY13="$(for c in python3 ~/opt/anaconda3/bin/python3; do
           "$c" -c 'import PIL' 2>/dev/null && { echo "$c"; break; }; done)"
[ -n "${_PY13:-}" ] || _PY13=python3
_band() { "$_PY13" -c "
import importlib.util, json, sys
sp = importlib.util.spec_from_file_location('cr','scripts/check-render.py')
m = importlib.util.module_from_spec(sp); sp.loader.exec_module(m)
meta = json.loads(sys.argv[1])
print('%d|%s' % (m.ttl_band_bottom(meta), m.is_v2(meta)))" "$1" 2>/dev/null | grep -E '^[0-9]+\|'; }
_c() { if [ "$2" = "$3" ]; then echo "  ✓ $1"; else echo "  ✗ $1 — 기대 «$3» 받음 «$2»"; FAIL=1; fi; }
_c "v2 는 띠 아랫변 490 (25.5%)"        "$(_band '{"layout":"hookbox-v2","series":"속마음 동화"}')" "490|True"
_c "v1 코너 간판 편은 672 그대로"        "$(_band '{"series":"속마음 동화"}')" "672|False"
_c "옛 제목띠 편도 그대로"               "$(_band '{}')" "481|False"
_c "R11-13 이 v2 에서 간판 상자를 안 댄다" \
  "$(grep -c 'has_bug(_meta13) and not is_v2(_meta13)' scripts/check-render.py)" "1"
# 🔴 게이트와 합성이 **같은 수**를 봐야 한다 — v2 의 «깎는 선»은 띠 아랫변이 아니라
#    컷마다 움직이는 «자르는 자리»(cuts[].v2Anchor)다. 안 읽으면 합성이 이미 지켜 준
#    머리를 게이트가 「깎인다」고 반려한다 (2026-10-05 실측 네 컷).
_c "R11-13 이 cuts[].v2Anchor 를 읽는다" \
  "$(grep -c '_c13.get("v2Anchor") is not None' scripts/check-render.py)" "1"
# 🔴 v2 는 앞 커버를 안 붙인다 — 안 나가는 그림을 막지 않는다. 그리드 썸네일은
#    meta.thumbAt → Buffer thumbnailOffset 이 맡는다(publish-buffer.sh).
_c "v2 는 커버 규칙(R11-8·16·21)을 건너뛴다" \
  "$(grep -c 'p == "f-cover.png" and is_v2(_meta)' scripts/check-render.py)" "1"
# 🔴 v2 배지가 두 줄(간판 + 회차)이 되면서 회차 칩이 y673~682 에 앉는다. R11-17 이
#    덜어내는 창이 BUG_BOTTOM(672)에서 끝나 **1px 차이로 밖에 남았고**, R11-5 가 그걸
#    「되살아난 말풍선」으로 세어 세 편 전 프레임을 반려했다 (2026-10-05 · ADR-0623).
#    같은 병을 2026-09-23 에 한 번 앓았다 — 규격이 바뀐 자리에 옛 자를 댄 것이다.
_c "v2 배지 창이 회차 칩까지 내려간다" \
  "$(grep -c 'V2_BUG_BOTTOM if is_v2(_meta) else BUG_BOTTOM' scripts/check-render.py)" "1"
_c "v2 배지 창이 회차 칩(y682)보다 아래다" \
  "$("$_PY13" -c "
import importlib.util
sp = importlib.util.spec_from_file_location('cr','scripts/check-render.py')
m = importlib.util.module_from_spec(sp); sp.loader.exec_module(m)
print('yes' if m.V2_BUG_BOTTOM > 682 else 'no')" 2>/dev/null | grep -E '^(yes|no)$')" "yes"

[ $FAIL -eq 0 ] && echo "✅ 전부 통과" || { echo "❌ 실패 있음"; exit 1; }
