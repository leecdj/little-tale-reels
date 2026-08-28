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

echo "▶ P2 비 없는 장면의 우비·장화 — 위험한물건 컷0 (2장을 버린 자리)"
d=$(mk p2 "{$base_meta,\"cuts\":[{\"n\":0,\"kind\":\"scene\",\"scene\":\"저녁 거실. 밀리가 노란 우비를 입고 빨간 장화를 신은 채 서 있다.\",\"face\":{\"밀리\":\"눈이 크게 열린다\"}}]}" \
  "SCENE: ...")
run "실내에 우비·장화가 있으면 잡는다" "$d" "P2"

d=$(mk p2ok "{$base_meta,\"cuts\":[{\"n\":0,\"kind\":\"scene\",\"scene\":\"비 오는 현관. 밀리가 노란 우비를 입고 빨간 장화를 신은 채 서 있다.\",\"face\":{\"밀리\":\"눈이 크게 열린다\"}}]}" \
  "SCENE: ...")
run "비가 오면 우비를 통과시킨다" "$d" ""

echo "▶ P3 편을 관통하는 연속성 미고정 — 위험한물건 컷1·10 (2장을 버린 자리)"
d=$(mk p3 "{$base_meta,\"cuts\":[
  {\"n\":0,\"kind\":\"scene\",\"scene\":\"거실.\",\"face\":{\"밀리\":\"눈이 크게 열린다\"}},
  {\"n\":1,\"kind\":\"scene\",\"scene\":\"주방.\",\"face\":{\"밀리\":\"입이 벌어진다\"}}]}" \
  "SCENE: ...")
printf 'SCENE: ...' > "$d/scenes/cut1.prompt.txt"
run "2컷 이상 나오는 배우가 meta.props 에 없으면 잡는다" "$d" "P3"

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

echo "▶ 굽는 명령에 묶여 있나 — 관문을 건너뛸 수 없어야 한다"
if grep -q "check-prompts.py" scripts/gen-scenes.sh; then
  echo "  ✓ gen-scenes.sh 가 관문을 부른다"; PASS=$((PASS+1))
else
  echo "  ✗ gen-scenes.sh 가 관문을 안 부른다 — 지시로만 남으면 건너뛴다"; FAIL=$((FAIL+1))
fi

echo
echo "합계: 통과 $PASS · 실패 $FAIL"
[ "$FAIL" = "0" ] || { echo "❌ 실패 있음"; exit 1; }
echo "✅ 전부 통과"
