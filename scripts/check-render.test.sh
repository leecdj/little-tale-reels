#!/usr/bin/env bash
# check-render.py 동작 검증 (이 저장소엔 테스트 프레임워크가 없다 — 실행 기반 검증)
#
# 픽스처 PNG를 그 자리에서 만든다. 브랜드 팔레트 실측값을 그대로 쓴다.
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

t() { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi; }

mk() { # mk <이름> [옵션...] — 정상 3장짜리 초안을 만든다
  local d="$TMP/$1"; mkdir -p "$d"
  cat > "$d/slides.json" <<'JSON'
[{"type":"note","bg":"cream"},{"type":"stat","bg":"sky"},{"type":"list","bg":"note"}]
JSON
  python3 - "$d" <<'PY'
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

run() { python3 scripts/check-render.py "$1" 2>&1; }
code() { python3 scripts/check-render.py "$1" >/dev/null 2>&1; echo $?; }

echo "▶ check-render.py"

OK="$(mk ok)"
t "정상 초안은 통과"       "$(run "$OK")"  "렌더 검수 통과"
t "정상 초안 exit 0"       "$(code "$OK")" "^0$"

# R2 — 2026-08-06 실제 사고: 로컬 서버가 죽어 Chrome 에러 페이지가 PNG로 저장됐다
D="$(mk white)"; python3 -c "
from PIL import Image; Image.new('RGB',(1080,1080),(255,255,255)).save('$D/slide-1.png')"
t "순백 = 렌더 실패를 잡는다" "$(run "$D")" "R2 렌더 실패"

# R2-2 — 2026-08-07 최종 리뷰 F10: 순백이 아닌 빈 렌더(템플릿 body 배경 #d9d5cf만 찍힘)는
# 위 R2(순백 판정)를 그냥 통과했다. 색이 아니라 고유색 다양성으로 판정한다.
D="$(mk emptynonwhite)"; python3 -c "
from PIL import Image; Image.new('RGB',(1080,1350),(217,213,207)).save('$D/slide-1.png')"
t "순백이 아닌 빈 렌더(단색)도 잡는다"  "$(run "$D")" "R2 빈 렌더"
# 정상 픽스처가 R2 빈 렌더에 안 걸리는 건 맨 위 "정상 초안은 통과"(렌더 검수 통과) 테스트가
# 이미 덮는다 — 고유색이 부족했으면 그 테스트가 "❌ 렌더 검수 실패"로 나왔을 것이다.

D="$(mk size)"; python3 -c "
from PIL import Image; Image.new('RGB',(800,600),(226,239,249)).save('$D/slide-1.png')"
t "치수 이탈을 잡는다"      "$(run "$D")"  "R1 치수"

D="$(mk count)"; rm -f "$D/slide-2.png"
t "장수 불일치를 잡는다"    "$(run "$D")"  "R3 장수"

D="$(mk noimg)"; python3 -c "
import json;p='$D/slides.json';d=json.load(open(p))
d[0]['img']='/assets/없는파일.png';json.dump(d,open(p,'w'))"
t "없는 이미지 참조를 잡는다" "$(run "$D")" "R4 이미지 없음"

# R5 — DESIGN-STANDARD §1-2. 체크리스트엔 있었지만 기계로 잰 적이 없다
D="$(mk dupbg)"; python3 -c "
from PIL import Image; Image.new('RGB',(1080,1080),(250,248,245)).save('$D/slide-1.png')"
t "인접 배경 중복을 잡는다"  "$(run "$D")"  "R5 배경 중복"

t "실패는 exit 1"          "$(code "$D")"  "^1$"
t "없는 폴더는 exit 2"     "$(code "$TMP/없음")" "^2$"

# 사진형 훅은 최빈색 점유율이 낮아 배경 비교에서 빠져야 한다 (오탐 방지)
# 좌우 34px 테두리는 안전영역이라 크림으로 남긴다 — 실제 사진형 훅도 안전여백은 지킨다.
# (테두리까지 노이즈로 채우면 R6이 "진짜 잉크"로 잡는다 — 이 테스트의 취지인 R5 제외와는 별개 사안)
D="$(mk photo)"; python3 -c "
import numpy as np
from PIL import Image
np.random.seed(0)
a = np.random.randint(0,255,(1350,1080,3),dtype='uint8')
a[:, :34] = (250,248,245)
a[:, -34:] = (250,248,245)
Image.fromarray(a).save('$D/slide-0.png')"
t "사진형 훅은 배경 비교 제외" "$(run "$D")" "렌더 검수 통과"

# ══ R7 훅 레이아웃 일치 (2026-08-19 · 훅 레이아웃 스펙 §8) ══════════════════
echo "▶ R7 훅 레이아웃 일치"

mkhook() { # mkhook <이름> <slides.json 배열 리터럴> — 1장짜리 훅 픽스처(slide-0.png 하나)
  local d="$TMP/$1"; mkdir -p "$d"
  printf '%s' "$2" > "$d/slides.json"
  python3 -c "
import numpy as np
from PIL import Image
np.random.seed(7)
a = np.random.randint(0,255,(1350,1080,3),dtype='uint8')
a[:, :34] = (250,248,245)
a[:, -34:] = (250,248,245)
Image.fromarray(a).save('$d/slide-0.png')"
  echo "$d"
}

D="$(mkhook r7ok '[{"type":"hook","hook_layout":"H5","imgPos":"91% 44%"}]')"
t "유효한 H5 + 정상 imgPos, PNG가 더 새로움 → R7 없음" "$(run "$D" | grep -c 'R7')" "^0$"

touch "$D/slides.json"
t "slides.json 을 touch 하면 R7 재렌더 힌트" "$(run "$D")" "R7 훅 레이아웃: slides\.json 이 slide-0\.png 보다 새롭다"

D="$(mkhook r7h3 '[{"type":"hook","hook_layout":"H3","imgPos":"91% 44%"}]')"
t "폐기된 H3 → R7 무효값" "$(run "$D")" "R7 훅 레이아웃: «H3» 은 유효한 안이 아니다"

D="$(mkhook r7nospace '[{"type":"hook","hook_layout":"H5","imgPos":"44%"}]')"
t "H5 인데 imgPos 에 가로값 없음 → R7 잡는다" "$(run "$D")" "R7 훅 레이아웃: H5 인데 imgPos 에 가로값이 없다"

# 🔴 2026-08-19 리뷰 라운드1 지적 — 템플릿(cardnews.html)은 imgPos 를 trim 먼저 하고
# 그 다음에야 공백 유무를 본다. R7 이 trim 없이 원문을 보면 " 44%"(앞에 공백 하나만 있는
# 값)를 "공백 있음"으로 오판해 통과시키는데, 템플릿은 trim 후 "44%"로 읽어 가로값 없음
# (center 44%)으로 렌더한다 — R7 이 존재하는 이유인 바로 그 결함을 조용히 통과시키는
# 구멍이었다. 이 단언은 그 구멍이 막혔는지를 잠근다(고치기 전 코드에서는 이 케이스가
# R7 없음으로 나와 실패했다).
D="$(mkhook r7leadspace '[{"type":"hook","hook_layout":"H5","imgPos":" 44%"}]')"
t "H5 + imgPos 앞공백만 있음(trim하면 가로값 없음) → R7 잡는다" "$(run "$D")" "R7 훅 레이아웃: H5 인데 imgPos 에 가로값이 없다"

D="$(mkhook r7nolayout '[{"type":"hook"}]')"
t "hook_layout 필드 자체가 없음 → R7 없음" "$(run "$D" | grep -c 'R7')" "^0$"

# 🔴 2026-08-19 리뷰 라운드1 지적 — A9(check-slides.py)의 ("hook","cover") 튜플을 그대로
# 베끼면 안 된다. hook_layout 을 소비하는 건 템플릿의 `type === "hook"` 분기 하나뿐이고
# cover 분기(핀 트리오 등)는 hook_layout 도 imgPos 도 안 읽는다. cover 로 전환된 편에
# hook_layout 필드가 남아 있어도(예: intro2 트리오, ADR-0024) 렌더러가 아예 읽지도 않는
# 필드로 그 편이 게이트에 걸리면 안 된다. 이 단언은 그 구멍이 막혔는지를 잠근다(고치기 전
# 코드에서는 이 케이스가 "가로값이 없다"로 잘못 실패했다).
D="$(mkhook r7cover '[{"type":"cover","hook_layout":"H5"}]')"
t "type=cover 면 hook_layout·imgPos 가 있어도 R7 없음" "$(run "$D" | grep -c 'R7')" "^0$"

# ── 4:5 전환 + 안전영역 (2026-08-07) ──
echo "▶ 4:5 규격"

# R1: 1080x1350 이 정상, 1080x1080 은 실패
# (fixture는 slides.json 필요 — 없으면 check()가 R1까지 가지 않고 조기 종료해 단언이 무의미해진다)
D="$(mktemp -d "$TMP/r1XXX")"
echo '[{},{},{}]' > "$D/slides.json"
python3 -c "
from PIL import Image
for i in range(3): Image.new('RGB',(1080,1350),(250,248,245)).save('$D/slide-%d.png'%i)"
t "1080x1350 은 치수 실패를 내지 않는다" "$(python3 scripts/check-render.py "$D" 2>&1 | grep -c 'R1 치수')" "^0$"

D2="$(mktemp -d "$TMP/r1bXXX")"
echo '[{},{},{}]' > "$D2/slides.json"
python3 -c "
from PIL import Image
for i in range(3): Image.new('RGB',(1080,1080),(250,248,245)).save('$D2/slide-%d.png'%i)"
t "옛 1080x1080 은 치수 실패" "$(python3 scripts/check-render.py "$D2" 2>&1)" "R1 치수"

# R6: 좌우 34px 안전영역에 잉크가 닿으면 실패
D3="$(mktemp -d "$TMP/r6XXX")"
echo '[{},{},{}]' > "$D3/slides.json"
python3 -c "
from PIL import Image, ImageDraw
for i in range(3):
    im=Image.new('RGB',(1080,1350),(250,248,245))
    if i==1:
        ImageDraw.Draw(im).rectangle([0,600,20,700], fill=(20,20,20))   # 좌측 20px 지점에 검은 막대
    im.save('$D3/slide-%d.png'%i)"
t "안전영역 침범을 잡는다" "$(python3 scripts/check-render.py "$D3" 2>&1)" "R6 안전영역"
# 이 픽스처는 3장 모두 배경색이 같아 R5(배경 중복)도 "2장"을 언급한다.
# R6 자체가 슬라이드 번호를 정확히 짚는지 보려면 R6 메시지 안에서 "2장"을 찾아야 한다.
# 이 픽스처는 배경 점유율 99.8%(솔리드) — R6의 "엄격(fails)" 경로를 덮는다.
t "침범한 장 번호를 알려준다" "$(python3 scripts/check-render.py "$D3" 2>&1)" "R6 안전영역: 2장"

# R6 — 배경 점유율이 낮은 풀블리드 장은 실패 대신 경고로 낮춘다 (2026-08-07, 리뷰 반영).
# hook 같은 풀블리드 일러스트는 최빈색 점유율이 한 자릿수라 bg_of 기준 자체가 무의미해진다
# (실측: 실제 hook 렌더 점유율 3.66% → 가장자리 100%가 "잉크"로 잡힘). 이 경로는 실패시키면
# 안 되고(정상 풀블리드까지 매일 게이트를 막는다) 경고로 사람에게 넘겨야 한다.
D4="$(mktemp -d "$TMP/r6warnXXX")"
echo '[{}]' > "$D4/slides.json"
python3 -c "
import numpy as np
from PIL import Image
np.random.seed(1)
Image.fromarray(np.random.randint(0,255,(1350,1080,3),dtype='uint8')).save('$D4/slide-0.png')"
OUT="$(python3 scripts/check-render.py "$D4" 2>&1)"
t "저점유율 배경은 안전영역 실패 대신 경고" "$OUT" "R6 안전영역\(경고\)"
t "저점유율 경고는 fails 카운트에 안 들어간다 (렌더 검수 통과)" "$OUT" "렌더 검수 통과"
t "저점유율 경고 exit 0" "$(python3 scripts/check-render.py "$D4" >/dev/null 2>&1; echo $?)" "^0$"

# R6 — 캔버스 전체 최빈색 기준이 뒤집히는 실제 사고 재현 (2026-08-07 최종 리뷰 F2).
# 일러스트 안 평면색이 캔버스의 20%를 넘으면(여기선 44%) 그 색이 캔버스 전체 최빈색이 되고,
# 옛 로직(bg_of 의 캔버스 전체 최빈색과 비교)은 균일한 크림 테두리 전체를 "잉크"로 오판해
# 정상 편을 fail-closed 시켰다(리뷰어가 스크래치 픽스처로 exit=1 재현). 띠 자체의 최빈색을
# 기준으로 쓰면 이 오판이 사라져야 한다 — 테두리가 여전히 완전 균일하니 정상 통과.
D5="$(mktemp -d "$TMP/r6flatXXX")"
echo '[{}]' > "$D5/slides.json"
python3 -c "
import numpy as np
from PIL import Image
np.random.seed(2)
a = np.random.randint(0,255,(1350,1080,3),dtype='uint8')
a[100:900, 200:1000] = (40, 60, 90)   # 800*800=640000 / 1458000 ≈ 43.9% — 20% 훨씬 넘음
cream = (250,248,245)
a[:, :34] = cream; a[:, -34:] = cream   # 안전영역 띠 자체는 완전 균일 — 잘리는 게 없다
Image.fromarray(a).save('$D5/slide-0.png')"
OUT5="$(python3 scripts/check-render.py "$D5" 2>&1)"
t "평면색 20%+ 일러스트도 균일한 테두리는 실패시키지 않는다" "$OUT5" "렌더 검수 통과"
t "평면색 20%+ 일러스트에서 R6 경고조차 안 낸다(테두리가 균일하므로)" "$(echo "$OUT5" | grep -c 'R6')" "^0$"
t "평면색 20%+ 일러스트 exit 0" "$(python3 scripts/check-render.py "$D5" >/dev/null 2>&1; echo $?)" "^0$"

# ══ 릴스 자막 1종 (T11 · REEL-GRAMMAR §5) ═══════════════════════════════
# 픽스처는 Chrome 없이 PIL 로 그린다 — 규격 좌표(2026-08-16 실측)를 그대로 재현한다.
# ══ CSS 문법 — 삼켜진 규칙 (2026-08-17) ═══════════════════════════════════
# 🔴 실제 사고: reel-frame.css 주석을 닫는 표시를 두 번 넣어서 그 뒤 텍스트가 CSS 로
#    파싱됐고, 브라우저 에러 복구가 다음 규칙을 **통째로 삼켰다.** 렌더는 성공하고
#    픽셀 게이트도 통과했다 — 사라진 게 «게이트가 안 보는 요소»였기 때문이다.
echo "▶ CSS 문법 (삼켜진 규칙 방지)"
t "brand/ CSS 주석 짝이 맞는다" "$(python3 scripts/check-css.py 2>&1)" "CSS 주석 짝 통과"
printf 'a{b:c}\n' > "$TMP/bad.css"; printf '*' >> "$TMP/bad.css"; printf '/\nd{e:f}\n' >> "$TMP/bad.css"
t "짝이 안 맞으면 잡는다" "$(python3 scripts/check-css.py "$TMP/bad.css" 2>&1)" "주석 짝이 안 맞습니다"
t "짝이 안 맞으면 exit 1" "$(python3 scripts/check-css.py "$TMP/bad.css" >/dev/null 2>&1; echo $?)" "^1$"

echo "▶ --reel · 자막 1종"

# 규격 도형 — 전부 실측값이다 (자막 2026-08-16 · 제목 2026-08-17).
# 오버레이에 그려지는 건 이 둘뿐이고, 덩어리가 셋이 되면 게이트가 터진다.
TTL='d.rectangle([0,0,1079,180],fill=(23,19,31,255))'         # 제목 띠 y0~180 · 폭 100% · #17131F
CAP='d.rounded_rectangle([86,1346,993,1477],radius=28,fill=(0x17,0x13,0x1F,255))'

mkreel() { # mkreel <이름> — 규격대로 그려진 프레임 2장 + 카드 2장
  local d="$TMP/$1"; mkdir -p "$d/frames"
  python3 - <<PY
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
  echo "$d"
}
reel() { python3 scripts/check-render.py --reel "$1" 2>&1; }
# 픽스처를 깨는 헬퍼: <폴더> <파이썬 본문> — f-1-0.png 을 다시 그린다.
# 🔴 제목은 자동으로 안 그린다. 「무엇을 그렸나」가 곧 테스트 대상이라 호출부가 다 적는다.
break_frame() { python3 - "$1/frames/f-1-0.png" <<PY
from PIL import Image, ImageDraw
im = Image.new("RGBA", (1080, 1920), (0, 0, 0, 0))
d = ImageDraw.Draw(im)
$2
im.save("$1/frames/f-1-0.png")
PY
}

R="$(mkreel reelok)"
t "규격대로 그린 프레임은 통과"  "$(reel "$R")" "릴스 프레임 검수 통과"
t "통과는 exit 0"               "$(python3 scripts/check-render.py --reel "$R" >/dev/null 2>&1; echo $?)" "^0$"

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
break_frame "$R" "d.rectangle([0,0,1079,380],fill=(23,19,31,255))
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
d.rounded_rectangle([75,260,1004,460],radius=72,fill=(255,255,255,255))"
t "말풍선 부활을 잡는다"        "$(reel "$R")" "R11-5 오버레이 덩어리가 3개"
t "말풍선을 「제목」 문제로 오진하지 않는다" "$(reel "$R" | grep -c 'R11-6')" "^0$"

# 🔴 제목에 **닿는** 말풍선은 덩어리가 안 갈린다 — 그때는 R11-6 이 받는다.
#    이 경로가 없으면 y174 짜리 말풍선이 통과한다(2026-08-17 테스트가 잡은 실제 구멍).
R="$(mkreel bubbletouch)"
break_frame "$R" "$TTL
$CAP
d.rounded_rectangle([75,180,1004,460],radius=72,fill=(255,255,255,255))"
t "제목에 닿는 말풍선도 잡는다"  "$(reel "$R")" "제목 띠가 규격보다 두껍다"

# 캐릭터 스티커 부활 — 우하단. ADR-0007 위반이기도 하다
R="$(mkreel sticker)"
break_frame "$R" "$TTL
$CAP
d.ellipse([700,1500,1070,1900],fill=(210,160,120,255))"
t "캐릭터 스티커 부활을 잡는다"  "$(reel "$R")" "R11-5 오버레이 덩어리가 3개"

# 자막에 **붙어 있는** 요소는 덩어리가 안 갈린다 — 그때는 아랫변이 밀린 걸로 잡아야 한다
R="$(mkreel stickerjoined)"
break_frame "$R" "$TTL
$CAP
d.rectangle([700,1477,1000,1700],fill=(210,160,120,255))"
t "자막에 붙은 요소는 아랫변으로 잡는다" "$(reel "$R")" "R11-2 자막 위치"

# 두 줄 자막 — 박스 높이가 132 → 205 로 뛴다
R="$(mkreel twoline)"
break_frame "$R" "$TTL
d.rounded_rectangle([86,1273,993,1477],radius=28,fill=(0x17,0x13,0x1F,255))"
t "두 줄 자막을 잡는다"          "$(reel "$R")" "R11-3 자막 줄바꿈"

# 가로 넘침 — keep-all 은 공백 없는 문자열을 못 자른다. 줄바꿈이 아니라 양옆으로 삐져나간다
R="$(mkreel overflow)"
# 실제 넘침은 **오른쪽으로만** 간다 (실측 2026-08-16: 20자 → x86~1011). 대칭이 아니다.
break_frame "$R" "$TTL
$CAP
d.rectangle([994,1380,1052,1450],fill=(255,255,255,255))"
t "가로 넘침을 잡는다"          "$(reel "$R")" "R11-2 자막 넘침"
t "넘침은 「자막 밖 요소」로 오진하지 않는다" "$(reel "$R" | grep -c '자막 밖 요소')" "^0$"

# 🔴 박스가 글자를 감싸면서 폭이 가변이 됐다 — 그래서 **치우침**을 따로 봐야 한다.
#    옛 게이트(x 범위만 검사)는 이 프레임을 그냥 통과시켰다.
#    넘침(오른쪽으로만)과 치우침(중심 이동)은 다른 증상이라 메시지도 갈라야 한다.
R="$(mkreel offcenter)"
break_frame "$R" "$TTL
d.rounded_rectangle([120,1346,520,1477],radius=28,fill=(0x17,0x13,0x1F,255))"
t "왼쪽으로 치우친 자막을 잡는다" "$(reel "$R")" "R11-2 자막 밖 요소"
# 짧은 자막은 박스가 좁다 — 좁다는 이유로 실패시키면 안 된다(중앙에만 있으면 정상)
R="$(mkreel narrow)"
break_frame "$R" "$TTL
d.rounded_rectangle([400,1346,680,1477],radius=28,fill=(0x17,0x13,0x1F,255))"
t "짧은 자막(좁은 박스)은 통과"   "$(reel "$R")" "릴스 프레임 검수 통과"

# 색 변형 — 편마다 자막 색이 갈리면 그게 「1종」이 아니다
R="$(mkreel color)"
break_frame "$R" "$TTL
d.rounded_rectangle([86,1346,993,1477],radius=28,fill=(255,255,255,255))"
t "자막 색 변형을 잡는다"        "$(reel "$R")" "R11-4 자막 색"

# 빈 프레임 — 렌더가 자막을 통째로 떨어뜨린 경우 (카드뉴스 R2 와 같은 사고 유형)
R="$(mkreel empty)"
python3 -c "
from PIL import Image; Image.new('RGBA',(1080,1920),(0,0,0,0)).save('$R/frames/f-1-0.png')"
t "빈 프레임을 잡는다"          "$(reel "$R")" "R11-2 빈 프레임"

# 치수 — 9:16 을 벗어나면 합성에서 늘어난다
R="$(mkreel size)"
python3 -c "
from PIL import Image; Image.new('RGBA',(1080,1350),(0,0,0,0)).save('$R/frames/f-1-0.png')"
t "릴스 치수 이탈을 잡는다"      "$(reel "$R")" "R11-1 치수"

# CTA 엔드카드는 불투명해야 한다 — 투명하면 클립 없이 검은 화면이 나간다
R="$(mkreel ctatrans)"
python3 -c "
from PIL import Image; Image.new('RGBA',(1080,1920),(0,0,0,0)).save('$R/frames/f-cta.png')"
t "투명 CTA 엔드카드를 잡는다"   "$(reel "$R")" "카드 프레임이 불투명하지 않다"

# 착지 카드도 같은 판이다 — 투명하면 「아이 속마음 → 부모 행동」이 검은 화면으로 나간다
R="$(mkreel landtrans)"
python3 -c "
from PIL import Image; Image.new('RGBA',(1080,1920),(0,0,0,0)).save('$R/frames/f-land.png')"
t "투명 착지 카드를 잡는다"      "$(reel "$R")" "카드 프레임이 불투명하지 않다"

t "frames/ 가 없으면 오류"      "$(python3 scripts/check-render.py --reel "$OK" 2>&1)" "frames/ 가 없습니다"

# ══ F3 리스트 판 (R11-7 · 2026-08-17) ═══════════════════════════════════
# 🔴 형식은 **storyboard.json 에서 읽는다.** 프레임만 보고는 가운데 판이 허용된 리스트인지
#    되살아난 말풍선인지 가를 수 없다 — 같은 픽셀이 F3 면 정상이고 F1 이면 사고다.
echo "▶ --reel · F3 리스트 판"
LST='d.rounded_rectangle([86,768,928,1244],radius=28,fill=(23,19,31,209))'
mkf3() { # mkf3 <이름> <형식> [판 도형] — 판까지 그린 F3 픽스처
  local d="$TMP/$1"; mkdir -p "$d/frames"
  local panel="${3:-$LST}"
  python3 - <<PY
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
R="$(mkf3 f3low F3 'd.rounded_rectangle([86,768,928,1300],radius=28,fill=(23,19,31,209))')"
t "자막까지 내려온 판을 잡는다"    "$(reel "$R")" "R11-7 리스트 판 위치"
# 판이 오른쪽 버튼 열까지 넓어지면
R="$(mkf3 f3wide F3 'd.rounded_rectangle([86,768,1050,1244],radius=28,fill=(23,19,31,209))')"
t "버튼 열까지 넓은 판을 잡는다"   "$(reel "$R")" "R11-7 리스트 판 폭"

[ $FAIL -eq 0 ] && echo "✅ 전부 통과" || { echo "❌ 실패 있음"; exit 1; }
