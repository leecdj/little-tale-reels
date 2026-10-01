#!/usr/bin/env bash
# check-prompts.py 테스트 — **이 편에서 실제로 난 다섯 결함**을 픽스처로 되살린다.
#
# 🔴 왜 이 형태냐: 이 레포는 「검사기가 실패가 아니라 헛돌았다」를 이미 겪었다
#    (CLAUDE.md §9 ③). 그래서 각 케이스가 **의도한 규칙 번호**를 잡는지까지 본다 —
#    다른 규칙이 먼저 걸려서 «통과처럼 실패»하는 것을 막는다.
#    픽스처는 2026-08-27 위험한물건 편에서 실측된 그림 결함 그대로다.
set -uo pipefail
cd "$(dirname "$0")/.."
ROOT="$PWD"
PASS=0; FAIL=0
# 🔴 고정 이름을 쓰지 않는다 — 세션이 여럿이다 (CLAUDE.md §5)
WORK="$(mktemp -d "${TMPDIR:-/tmp}/lt-cp-test-$$-XXXX")"
trap 'rm -rf "$WORK"' EXIT

# 픽스처를 만든다: storyboard.json + scenes/cutN.prompt.txt
# 인자: <이름> <storyboard json> <컷0 프롬프트 내용>
mk() {
  local d="$WORK/$1"; mkdir -p "$d/scenes"
  printf '%s' "$2" > "$d/storyboard.json"
  printf '%s' "$3" > "$d/scenes/cut0.prompt.txt"
  # 프롬프트를 대본보다 새롭게 — P5(신선도)가 먼저 걸리지 않게
  touch "$d/scenes/cut0.prompt.txt"
  echo "$d"
}

# 기대한 규칙이 걸리는지 본다. want="" 면 통과를 기대한다.
run() {
  local name="$1" dir="$2" want="$3"
  local out rc
  out="$(python3 scripts/check-prompts.py "$dir" 2>&1)"; rc=$?
  if [ -z "$want" ]; then
    if [ "$rc" = "0" ]; then echo "  ✓ $name"; PASS=$((PASS+1))
    else echo "  ✗ $name — 통과를 기대했는데 실패: $(echo "$out" | head -2 | tr '\n' ' ')"; FAIL=$((FAIL+1)); fi
  else
    if [ "$rc" != "0" ] && echo "$out" | grep -q "$want"; then echo "  ✓ $name ($want)"; PASS=$((PASS+1))
    else echo "  ✗ $name — $want 를 기대했는데: $(echo "$out" | head -3 | tr '\n' ' ')"; FAIL=$((FAIL+1)); fi
  fi
}

# ── 공통 뼈대 ────────────────────────────────────────────────────────────
# 사람 배우가 한 컷만 나오면 P3(연속성)가 안 걸린다 — 규칙을 하나씩 떼어 보려면 그래야 한다
base_meta='"meta":{"format":"F3","propCast":["스프레이"]}'

echo "▶ P1 «사람 없음» 장면에 사람 지시 — 위험한물건 컷2 (7장을 살린 자리)"
d=$(mk p1 "{$base_meta,\"cuts\":[{\"n\":0,\"kind\":\"scene\",\"scene\":\"거실. 스프레이 캔 하나가 서 있다. 사람은 화면에 없다.\",\"face\":{\"스프레이\":\"눈이 크게 열린다\"}}]}" \
  "SCENE: ...
· 🔴 MILLI is the subject of this shot and is never cut at a side edge.
CAST (fixed actors — draw them EXACTLY like this):
· Milli, a 6-year-old girl")
run "사람 없는 장면에 MILLI is the subject 가 있으면 잡는다" "$d" "P1"

d=$(mk p1ok "{$base_meta,\"cuts\":[{\"n\":0,\"kind\":\"scene\",\"scene\":\"거실. 스프레이 캔 하나가 서 있다. 사람은 화면에 없다.\",\"face\":{\"스프레이\":\"눈이 크게 열린다\"}}]}" \
  "SCENE: ...
🔴 THE SUBJECT OF THIS SHOT IS AN OBJECT, NOT A PERSON.")
run "물건 프롬프트면 통과한다" "$d" ""

echo "▶ 우비는 서명이다 — 실내에도 통과한다 (ADR-0273 · 옛 P2 의 반대)"
d=$(mk coat_indoor "{$base_meta,\"cuts\":[{\"n\":0,\"kind\":\"scene\",\"scene\":\"저녁 거실. 밀리가 노란 우비를 입고 빨간 장화를 신은 채 서 있다.\",\"face\":{\"밀리\":\"눈이 크게 열린다\"}}]}" \
  "SCENE: ...")
run "실내에 우비·장화가 있어도 통과한다" "$d" ""

echo "▶ P3 편을 관통하는 연속성 미고정 — 위험한물건 컷1·10 (2장을 버린 자리)"
# 🔴 **표본을 밀리에서 토리로 바꿨다** (2026-10-01).
#    P3 가 이제 `brand/cast.json` 을 먼저 본다 — 거기 적힌 배우(밀리·엄마·아빠·호두)는
#    묘사가 한 곳에 모여 있으므로 「편에 안 적혔다」로 안 잡는다. 안 바꾸면 이 시험은
#    **고친 규칙을 옛 규칙으로 재는** 꼴이고, 실제로 그래서 빨개졌다.
#    👉 P3 가 지키는 것은 그대로다: **원장에도 없고 편에도 안 적힌 배우**는 잡는다.
d=$(mk p3 "{$base_meta,\"cuts\":[
  {\"n\":0,\"kind\":\"scene\",\"scene\":\"거실.\",\"face\":{\"토리\":\"눈이 크게 열린다\"}},
  {\"n\":1,\"kind\":\"scene\",\"scene\":\"주방.\",\"face\":{\"토리\":\"입이 벌어진다\"}}]}" \
  "SCENE: ...")
printf 'SCENE: ...' > "$d/scenes/cut1.prompt.txt"
run "원장에도 편에도 없는 배우가 2컷 이상이면 잡는다" "$d" "P3"

# 🔴 **거울상** — 원장(cast.json)에 있는 배우는 안 잡는다. 이게 2026-10-01 변경의 전부다.
#    이 짝이 없으면 「P3 를 더 느슨하게」 해도 위 시험은 초록이라 아무도 못 본다.
d=$(mk p3cast "{$base_meta,\"cuts\":[
  {\"n\":0,\"kind\":\"scene\",\"scene\":\"거실.\",\"face\":{\"밀리\":\"눈이 크게 열린다\"}},
  {\"n\":1,\"kind\":\"scene\",\"scene\":\"주방.\",\"face\":{\"밀리\":\"입이 벌어진다\"}}]}" \
  "SCENE: ...")
printf 'SCENE: ...' > "$d/scenes/cut1.prompt.txt"
run "🔴 cast.json 에 있는 배우는 안 잡는다 (묘사가 한 곳에 모였다)" "$d" ""

d=$(mk p3ok "{\"meta\":{\"format\":\"F3\",\"propCast\":[\"스프레이\"],\"props\":\"밀리는 이 편 내내 크림색 긴팔 티셔츠와 하늘색 바지다.\"},\"cuts\":[
  {\"n\":0,\"kind\":\"scene\",\"scene\":\"거실.\",\"face\":{\"밀리\":\"눈이 크게 열린다\"}},
  {\"n\":1,\"kind\":\"scene\",\"scene\":\"주방.\",\"face\":{\"밀리\":\"입이 벌어진다\"}}]}" \
  "SCENE: ...")
printf 'SCENE: ...' > "$d/scenes/cut1.prompt.txt"
run "meta.props 에 박혀 있으면 통과한다" "$d" ""

echo "▶ P4 상품이 여럿 모인 컷 — 위험한물건 컷10 (「hesive」 글자가 박혔다)"
d=$(mk p4 "{$base_meta,\"cuts\":[{\"n\":0,\"kind\":\"scene\",\"scene\":\"거실. 상자 안에 스프레이와 튜브, 세제 캡슐이 담겨 있다.\",\"face\":{\"밀리\":\"눈이 크게 열린다\"}}]}" \
  "SCENE: ...")
out="$(python3 scripts/check-prompts.py "$d" 2>&1)"
if echo "$out" | grep -q "🔺 P4"; then echo "  ✓ 상품 셋이면 경고한다 (실패는 아니다)"; PASS=$((PASS+1))
else echo "  ✗ P4 경고를 기대했는데: $(echo "$out" | head -2 | tr '\n' ' ')"; FAIL=$((FAIL+1)); fi

d=$(mk p4ok "{$base_meta,\"cuts\":[{\"n\":0,\"kind\":\"scene\",\"scene\":\"거실. 상자 안에 라벨이 없는 민무늬 스프레이와 튜브, 세제 캡슐이 담겨 있다.\",\"face\":{\"밀리\":\"눈이 크게 열린다\"}}]}" \
  "SCENE: ...")
out="$(python3 scripts/check-prompts.py "$d" 2>&1)"
if echo "$out" | grep -q "🔺 P4"; then echo "  ✗ 민무늬를 적었는데도 경고했다"; FAIL=$((FAIL+1))
else echo "  ✓ 민무늬를 적으면 경고하지 않는다"; PASS=$((PASS+1)); fi

echo "▶ P5 프롬프트가 대본보다 낡았다 — CLAUDE.md §9 «파생이 옛것»"
d=$(mk p5 "{$base_meta,\"cuts\":[{\"n\":0,\"kind\":\"scene\",\"scene\":\"거실.\",\"face\":{\"스프레이\":\"눈이 크게 열린다\"}}]}" \
  "SCENE: ...")
touch -t 202001010000 "$d/scenes/cut0.prompt.txt"     # 프롬프트를 대본보다 낡게
run "낡은 프롬프트로 굽는 것을 막는다" "$d" "P5"

d=$(mk p5b "{$base_meta,\"cuts\":[{\"n\":0,\"kind\":\"scene\",\"scene\":\"거실.\",\"face\":{\"스프레이\":\"눈이 크게 열린다\"}}]}" \
  "SCENE: ...")
rm -f "$d/scenes/cut0.prompt.txt"
run "프롬프트가 아예 없으면 막는다" "$d" "P5"

echo "▶ P6 표정이 감정 이름으로 쓰였다 — 삽질방지 ⑩"
d=$(mk p6 "{$base_meta,\"cuts\":[{\"n\":0,\"kind\":\"scene\",\"scene\":\"거실.\",\"face\":{\"스프레이\":\"용감한 척하는 표정\"}}]}" \
  "SCENE: ...")
out="$(python3 scripts/check-prompts.py "$d" 2>&1)"
if echo "$out" | grep -q "🔺 P6"; then echo "  ✓ 부위가 없으면 경고한다"; PASS=$((PASS+1))
else echo "  ✗ P6 경고를 기대했는데: $(echo "$out" | head -2 | tr '\n' ' ')"; FAIL=$((FAIL+1)); fi

# ── 시작 프롬프트 (2026-08-31 · ADR-0145) ────────────────────────────────
# 🔴 왜 늘었나: `gen-scenes.sh` 는 컷마다 **두 장**을 굽는다(끝 cutN.png · 시작 cutN-a.png).
#    그런데 이 관문은 끝 파일만 읽어서 **굽는 것의 절반이 무검사로 지나갔다.**
#    부부싸움 편에서 시작 그림 7장 중 6장이 결함이었는데 관문은 통과였다.
mk2() {   # mk 와 같되 **시작 프롬프트까지** 만든다: <이름> <storyboard> <끝> <시작>
  local d="$WORK/$1"; mkdir -p "$d/scenes"
  printf '%s' "$2" > "$d/storyboard.json"
  printf '%s' "$3" > "$d/scenes/cut0.prompt.txt"
  printf '%s' "$4" > "$d/scenes/cut0-a.prompt.txt"
  touch "$d/scenes/cut0.prompt.txt" "$d/scenes/cut0-a.prompt.txt"
  echo "$d"
}
solo='"scene":"밤 아이 방. 밀리가 혼자 문 앞에 앉아 있다.","motion":"밀리가 귀를 문에 댄다.","face":{"밀리":"눈이 크게 열린다"}'
good_end='SCENE: 밤 아이 방. 밀리가 혼자 문 앞에 앉아 있다.
CAST (fixed actors — draw them EXACTLY like this):
· Milli, a 6-year-old girl'
good_start="$good_end"

echo "▶ P8-① 시작 프롬프트에 장면이 없다 — 부부싸움 편 7/7 (이 결함의 본체)"
d=$(mk2 p8a "{$base_meta,\"cuts\":[{\"n\":0,\"kind\":\"scene\",$solo}]}" "$good_end" \
  "🔴 MATCH THE RENDERING STYLE OF THE ATTACHED REFERENCE IMAGE EXACTLY.
THE ONLY DIFFERENCE: NO face has arrived yet.
CAST (fixed actors — draw them EXACTLY like this):
· Milli, a 6-year-old girl")
run "시작 프롬프트에 SCENE 이 없으면 잡는다" "$d" "P8"

echo "▶ P8-② 장면에 없는 배우를 프롬프트가 부른다 — 유령 어른 5/7"
d=$(mk2 p8b "{$base_meta,\"cuts\":[{\"n\":0,\"kind\":\"scene\",$solo}]}" "$good_end" \
  "SCENE: 밤 아이 방. 밀리가 혼자 문 앞에 앉아 있다.
🔴 FACES — draw EVERY face on this list:
· Milli: 눈이 크게 열린다
· the MOTHER: 눈이 상대 쪽으로 옮겨간다")
run "장면에 없는 엄마를 부르면 잡는다" "$d" "P8"

echo "▶ P8-③ 어른이 없는 장면에 «어른은 앞쪽 조각으로» 허가"
d=$(mk2 p8c "{$base_meta,\"cuts\":[{\"n\":0,\"kind\":\"scene\",$solo}]}" "$good_end" \
  "SCENE: 밤 아이 방. 밀리가 혼자 문 앞에 앉아 있다.
· 🔴 An adult in this scene appears as a FOREGROUND FRAGMENT — a shoulder, an upper arm.")
run "어른 없는 장면의 어른 허가를 잡는다" "$d" "P8"

# 🔴 **어른 목록은 정본에서 온다** (2026-09-23). 옛 판은 이 파일 안에 넷을 손으로
#    박아 둬서, 새 어른(외할머니)이 선 컷을 «어른 없는 장면»으로 읽고 반려했다.
#    🔴 P8 ② 가 보는 것은 **대본의 scene·motion** 이다(프롬프트가 아니다) — 그래서
#    픽스처의 장면 글을 바꾼다. 아래 둘이 양쪽을 다 못 박는다.
gma='"scene":"1990년대 방. 외할머니가 부채를 부친다.","motion":"외할머니가 부채질을 한다.","face":{"외할머니":"고개가 꾸벅 떨어진다"}'
d=$(mk2 p8c_new "{$base_meta,\"cuts\":[{\"n\":0,\"kind\":\"scene\",$gma}]}" "$good_end" \
  "SCENE: 1990년대 방. 외할머니가 부채를 부친다.
· 🔴 An adult in this scene appears as a FOREGROUND FRAGMENT — a shoulder, an upper arm.")
run "정본에 새로 오른 어른이 장면에 있으면 통과한다" "$d" ""
teen='"scene":"밤 아이 방. 큰밀리가 혼자 문 앞에 앉아 있다.","motion":"큰밀리가 귀를 문에 댄다.","face":{"큰밀리":"눈이 크게 열린다"}'
d=$(mk2 p8c_kid "{$base_meta,\"cuts\":[{\"n\":0,\"kind\":\"scene\",$teen}]}" "$good_end" \
  "SCENE: 밤 아이 방. 큰밀리가 혼자 문 앞에 앉아 있다.
· 🔴 An adult in this scene appears as a FOREGROUND FRAGMENT — a shoulder, an upper arm.")
run "아이·청소년만 있으면 그대로 잡는다 (어른 목록에 아이를 넣지 않는다)" "$d" "P8"

echo "▶ P8-⑤ 제대로 된 한 쌍은 통과한다"
d=$(mk2 p8ok "{$base_meta,\"cuts\":[{\"n\":0,\"kind\":\"scene\",$solo}]}" "$good_end" "$good_start")
run "장면을 든 시작 프롬프트는 통과한다" "$d" ""

echo "▶ P8-⑥ 장면에 적힌 배우는 통과한다 (지우기가 아니라 «장면대로»)"
d=$(mk2 p8ok2 "{$base_meta,\"cuts\":[{\"n\":0,\"kind\":\"scene\",\"scene\":\"밤 복도. 엄마가 문 손잡이를 잡고 서 있다.\",\"face\":{\"밀리\":\"눈이 크게 열린다\"}}]}" \
  "SCENE: 밤 복도. 엄마가 문 손잡이를 잡고 서 있다." \
  "SCENE: 밤 복도. 엄마가 문 손잡이를 잡고 서 있다.
· the MOTHER: 눈이 상대 쪽으로 옮겨간다")
run "장면에 엄마가 적혔으면 통과한다" "$d" ""

echo "▶ P1 이 시작 프롬프트도 읽나 — 끝만 읽던 자리 (한 줄 구멍)"
d=$(mk2 p1a "{$base_meta,\"cuts\":[{\"n\":0,\"kind\":\"scene\",\"scene\":\"거실. 스프레이 캔 하나가 서 있다. 사람은 화면에 없다.\",\"face\":{\"스프레이\":\"눈이 크게 열린다\"}}]}" \
  "SCENE: ...
🔴 THE SUBJECT OF THIS SHOT IS AN OBJECT, NOT A PERSON." \
  "SCENE: ...
CAST (fixed actors — draw them EXACTLY like this):
· Milli, a 6-year-old girl")
run "끝은 깨끗해도 시작이 사람을 요구하면 잡는다" "$d" "P1"

# ── P9 프레임 밖 얼굴 (2026-08-31 · ADR-0149) ────────────────────────────
# 🔴 P8 ① 의 거울상이다. 저기는 「장면에 **없는** 배우를 부른다」, 여기는 「장면이 **얼굴을
#    프레임 밖에 둔** 배우의 표정을 주문한다」 — 사람은 화면에 있으니(다리·그림자·어깨)
#    P8 이 안 운다. 부부싸움 컷4 에서 그 틈으로 2롤이 나갔다.
#    명단(ROSTER)은 생성기의 `cast_here` 결과라 P9 가 거기서 배우를 읽는다.
frag_scene='밤 아이 방. 화면 오른쪽 앞쪽에 엄마의 팔과 손만 걸쳐 들어와 있고 엄마의 얼굴과 머리는 프레임 밖이다. 밀리가 바닥에 앉아 문을 본다.'
frag_cut="\"scene\":\"$frag_scene\",\"motion\":\"밀리가 고개를 든다.\",\"face\":{\"밀리\":\"눈이 크게 열린다\"}"
roster='🔴 THE PEOPLE IN THIS PICTURE ARE EXACTLY: Milli, the MOTHER — and NOBODY ELSE.'

echo "▶ P9 얼굴이 프레임 밖인 배우의 표정을 주문한다 — 부부싸움 컷4 (2롤을 버린 자리)"
d=$(mk2 p9 "{$base_meta,\"cuts\":[{\"n\":0,\"kind\":\"scene\",$frag_cut}]}" \
  "SCENE: $frag_scene
$roster
· Milli: 눈이 크게 열린다
· the MOTHER: 눈이 상대 쪽으로 옮겨간다" \
  "SCENE: $frag_scene
$roster
· Milli: 아직 모르는 무표정")
run "프레임 밖 얼굴을 주문하면 잡는다" "$d" "P9"

echo "▶ P9 대조군 ① — 사람은 명단에 남고 얼굴 줄만 없으면 통과한다"
d=$(mk2 p9ok "{$base_meta,\"cuts\":[{\"n\":0,\"kind\":\"scene\",$frag_cut}]}" \
  "SCENE: $frag_scene
$roster
· Milli: 눈이 크게 열린다
· 🔴 the MOTHER: THE FACE IS OUT OF FRAME in this shot." \
  "SCENE: $frag_scene
$roster
· Milli: 아직 모르는 무표정")
run "명단에 남아 있어도 얼굴 줄이 없으면 통과한다" "$d" ""

echo "▶ P9 대조군 ② — 얼굴이 보이는 어른의 표정은 주문해야 한다 (지우기가 아니다)"
seen_scene='밤 복도. 엄마가 문 손잡이를 잡고 서 있고 밀리가 앞쪽에 앉아 있다.'
d=$(mk2 p9ok2 "{$base_meta,\"cuts\":[{\"n\":0,\"kind\":\"scene\",\"scene\":\"$seen_scene\",\"face\":{\"밀리\":\"눈이 크게 열린다\"}}]}" \
  "SCENE: $seen_scene
$roster
· Milli: 눈이 크게 열린다
· the MOTHER: 눈이 상대 쪽으로 옮겨간다" \
  "SCENE: $seen_scene
$roster
· the MOTHER: 굳어 있는 얼굴")
run "얼굴이 보이는 엄마의 표정은 통과한다" "$d" ""

echo "▶ P11 화자가 화면 밖인 컷 — 엄마 편 (2026-09-23)"
# 🔴 이 규칙은 「대사는 입」(ADR-0335)에서 왔고 전제가 «화자가 화면에 있다»다.
#    엄마 편은 엄마가 **얼굴 없이**(뒷모습·손만) 말하고, 문 뒤에서 나는 목소리도 있다.
#    이유를 적으면 건너뛰되, **화자가 화면에 서는 컷은 그대로 걸려야 한다.**
p11_scene='밤 거실. 엄마가 소파에 뒷모습으로 앉아 있고 밀리가 복도에 서 있다.'
d=$(mk p11bad "{$base_meta,\"cuts\":[{\"n\":0,\"kind\":\"scene\",\"scene\":\"$p11_scene\",\"vo\":[\"\\\"오늘은 혼자 자 볼까?\\\"\"],\"voWho\":[\"parent\"]}]}" \
  "SCENE: $p11_scene")
run "화자 얼굴 크기가 없으면 잡는다" "$d" "P11"
d=$(mk p11off "{$base_meta,\"cuts\":[{\"n\":0,\"kind\":\"scene\",\"scene\":\"$p11_scene\",\"vo\":[\"\\\"오늘은 혼자 자 볼까?\\\"\"],\"voWho\":[\"parent\"],\"voOffScreen\":\"엄마 편은 엄마 얼굴이 어느 컷에도 안 나온다 — 뒷모습으로 말한다\"}]}" \
  "SCENE: $p11_scene")
run "이유를 적으면 건너뛴다" "$d" ""
d=$(mk p11empty "{$base_meta,\"cuts\":[{\"n\":0,\"kind\":\"scene\",\"scene\":\"$p11_scene\",\"vo\":[\"\\\"오늘은 혼자 자 볼까?\\\"\"],\"voWho\":[\"parent\"],\"voOffScreen\":true}]}" \
  "SCENE: $p11_scene")
run "true 로는 안 열린다 (이유가 있어야 한다)" "$d" "P11"

echo "▶ 굽는 명령에 묶여 있나 — 관문을 건너뛸 수 없어야 한다"
if grep -q "check-prompts.py" scripts/gen-scenes.sh; then
  echo "  ✓ gen-scenes.sh 가 관문을 부른다"; PASS=$((PASS+1))
else
  echo "  ✗ gen-scenes.sh 가 관문을 안 부른다 — 지시로만 남으면 건너뛴다"; FAIL=$((FAIL+1))
fi

echo
echo "합계: 통과 $PASS · 실패 $FAIL"

# ── P13. 얼굴이 화면 밖인 사람을 머릿수에 센다 ── (2026-10-01 · ADR-0583)
#
# 🔴 왜 — EP.27 컷5 는 「밀리 클로즈업 55% · 엄마는 손과 팔만 · 얼굴은 화면 밖」인데
#    **전신 투샷 + 엄마 머리**가 나왔다. `motion` 에 「엄마의 손」이라고 이름이 적혀
#    파생이 그를 화면에 세웠고, ROSTER 가 «that is 2 people» 로 세자 모델이 통째로
#    그렸다. `cuts[].who` 로 1명을 못 박으니 조각으로 돌아왔다.
# 🔴 이 파일은 `t()` 가 없다 — 제 꼴(inline if)로 쓴다.
echo "▶ P13 머릿수 ↔ 화면 밖 얼굴"
_p13() {  # <이름> <기대개수> <grep 패턴>
  if [ "$(grep -c "$3" scripts/check-prompts.py)" = "$2" ]; then
    echo "  ✓ $1"; PASS=$((PASS+1))
  else
    echo "  ✗ $1 — 받음 $(grep -c "$3" scripts/check-prompts.py)"; FAIL=$((FAIL+1))
  fi
}
_p13 "검사기에 P13 자리가 있다"                        1 'P13 컷{n}'
_p13 "🔴 who 가 있으면 건너뛴다 (사람이 이미 못 박았다)" 1 'not c.get("who")'
_p13 "«얼굴은 화면 밖» 표기를 본다"                     1 'r"얼굴'

[ "$FAIL" = "0" ] || { echo "❌ 실패 있음"; exit 1; }
echo "✅ 전부 통과"
