#!/usr/bin/env bash
# check-scene-sync.py (P7) 시험 — **부부싸움 컷5 를 회귀로 못박는다.**
#
# 🔴 왜 이 형태냐: 이 검사는 «그림 파일 시각 × 대본 커밋 시각» 두 축으로 판정한다.
#    그래서 픽스처가 **진짜 git 저장소**여야 하고 **시각을 손으로 박아야** 한다
#    (`GIT_COMMITTER_DATE` + `touch -t`). 흉내로는 유예 30분이 맞는지 못 잰다.
#
# 🔴 이 레포는 「검사기가 실패가 아니라 헛돌았다」를 이미 겪었다(CLAUDE.md §9 ③).
#    그래서 ①잡아야 할 것을 잡는지 ②안 잡아야 할 것을 안 잡는지 ③**관문이 실제로
#    부르는지**(배선)까지 본다 — 안 불리는 검사기는 없는 검사기다.
set -uo pipefail
cd "$(dirname "$0")/.."
ROOT="$PWD"
PASS=0; FAIL=0
# 🔴 고정 이름을 쓰지 않는다 — 세션이 여럿이다 (CLAUDE.md §5)
WORK="$(mktemp -d "${TMPDIR:-/tmp}/lt-css-test-$$-XXXX")"
trap 'rm -rf "$WORK"' EXIT

# ── 부부싸움 컷5 실측값 (2026-08-29) ──────────────────────────────────────
VO_OLD='아빠가 물 따르는 소리가 났어'
VO_NEW='미안하다는 말만 들렸어'
SCENE='회색 실내화 코가 보이는 어른 발 하나가 왼쪽에서 오른쪽으로 지나가 부엌 쪽으로 멀어지고'
MOTION='어른 발이 프레임 왼쪽에서 오른쪽으로 두 걸음 지나간다'

# sb <vo> <scene> → storyboard.json 한 편 (컷5 하나)
sb() {
  python3 - "$1" "$2" "$3" <<'PY'
import json, sys
vo, scene, motion = sys.argv[1], sys.argv[2], sys.argv[3]
print(json.dumps({"meta": {"format": "F1"},
                  "cuts": [{"n": 5, "kind": "scene", "vo": [vo],
                            "scene": scene, "motion": motion}]},
                 ensure_ascii=False))
PY
}

# repo <이름> → 저장소를 만들고 ep/ 에 v1 을 커밋한다. 편 폴더 경로를 낸다.
repo() {
  local d="$WORK/$1"; mkdir -p "$d/ep/scenes"
  git -C "$d" init -q 2>/dev/null
  git -C "$d" config user.email t@t; git -C "$d" config user.name t
  sb "$VO_OLD" "$SCENE" "$MOTION" > "$d/ep/storyboard.json"
  git -C "$d" add ep/storyboard.json
  GIT_AUTHOR_DATE='2026-01-01T00:00:00' GIT_COMMITTER_DATE='2026-01-01T00:00:00' \
    git -C "$d" commit -qm v1
  # 그림을 굽는다 — 커밋 1시간 뒤
  : > "$d/ep/scenes/cut5.png"; touch -t 202601010100 "$d/ep/scenes/cut5.png"
  echo "$d/ep"
}

# run <이름> <편폴더> <기대 grep|""> — 종료 코드는 **항상 0** 이어야 한다(경고 전용)
run() {
  local name="$1" dir="$2" want="$3" out rc
  out="$(python3 "$ROOT/scripts/check-scene-sync.py" "$dir" 2>&1)"; rc=$?
  if [ "$rc" != "0" ]; then
    echo "  ✗ $name — 경고 전용인데 종료 코드가 $rc 다"; FAIL=$((FAIL+1)); return
  fi
  if [ -z "$want" ]; then
    if echo "$out" | grep -q "P7 컷"; then
      echo "  ✗ $name — 안 뜨기를 기대했는데: $(echo "$out" | grep 'P7 컷' | head -1)"; FAIL=$((FAIL+1))
    else echo "  ✓ $name"; PASS=$((PASS+1)); fi
  else
    if echo "$out" | grep -q "$want"; then echo "  ✓ $name"; PASS=$((PASS+1))
    else echo "  ✗ $name — '$want' 를 기대했는데: $(echo "$out" | tr '\n' ' ' | cut -c1-160)"; FAIL=$((FAIL+1))
    fi
  fi
}

echo "▶ 회귀 — 부부싸움 컷5 (2026-08-29 · 사람이 읽어서 잡은 자리)"
d=$(repo case1)
sb "$VO_NEW" "$SCENE" "$MOTION" > "$d/storyboard.json"      # 자막만 고친다(안 커밋)
run "자막만 바뀌면 잡는다" "$d" "P7 컷5"
run "옛 자막을 같이 보여준다" "$d" "$VO_OLD"
run "새 자막을 같이 보여준다" "$d" "$VO_NEW"
run "그대로인 그림 지시를 같이 보여준다" "$d" "부엌 쪽으로"

echo "▶ 안 잡아야 할 것 — 오탐이 사람을 지치게 한다"
d=$(repo case2)
sb "$VO_NEW" "${SCENE/부엌 쪽으로 멀어지고/제자리에 멈춰 서고}" "$MOTION" > "$d/storyboard.json"
run "그림 지시도 같이 고쳤으면 안 뜬다" "$d" ""

d=$(repo case3)
sb "$VO_OLD" "$SCENE" "${MOTION/두 걸음/한 걸음}" > "$d/storyboard.json"
run "motion 만 고쳐도 안 뜬다 (그림 쪽을 손댔다)" "$d" ""

d=$(repo case4)
run "아무것도 안 고쳤으면 안 뜬다" "$d" ""

d=$(repo case5)
sb "  아빠가  물 따르는 소리가 났어!! " "$SCENE" "$MOTION" > "$d/storyboard.json"
run "띄어쓰기·문장부호만 바뀌면 안 뜬다" "$d" ""

d=$(repo case5b)
sb "«아빠가» 물 따르는 소리가 났어" "$SCENE" "$MOTION" > "$d/storyboard.json"
run "따옴표 표기만 바뀌면 안 뜬다 (2026-08-18 «» 벗기기 같은 일괄 변경)" "$d" ""

echo "▶ 볼 수 없는 상태를 ✓ 로 찍지 않는다 (§9 «조용히 통과»)"
# 🔴 **이 케이스는 2026-09-03 에 뜻이 뒤집혔다** (ADR-0208). 옛 계약은 「안 구운 편은
#    «볼 것 없음»이라고 말한다」였다 — 침묵은 아니지만 **아무것도 안 보는 것**이었고,
#    게이트 ①-A 에서 대본이 통째로 바뀌는 자리가 정확히 그 상태였다.
#    이제 그 자리는 굽기 «전» 검사(P7-pre)를 돈다. 지키는 것은 같다: **조용히 지나가지 않는다.**
d=$(repo case6); rm "$d/scenes/cut5.png"
sb "$VO_NEW" "$SCENE" "$MOTION" > "$d/storyboard.json"
run "안 구운 편은 이제 굽기 전 검사를 돈다 (침묵하지 않는다)" "$d" "P7-pre"

d="$WORK/case7/ep"; mkdir -p "$d/scenes"
sb "$VO_NEW" "$SCENE" "$MOTION" > "$d/storyboard.json"
: > "$d/scenes/cut5.png"
run "저장소 밖이면 «git 이력을 못 읽었다»라고 말한다" "$d" "git 이력을 못 읽었다"

d="$WORK/case8"; mkdir -p "$d/ep/scenes"; git -C "$d" init -q
git -C "$d" config user.email t@t; git -C "$d" config user.name t
sb "$VO_NEW" "$SCENE" "$MOTION" > "$d/ep/storyboard.json"; : > "$d/ep/scenes/cut5.png"
run "한 번도 커밋 안 된 대본은 그렇게 말한다" "$d/ep" "한 번도 커밋되지 않았다"

echo "▶ 유예 30분 — 실측으로 잡은 값이다 (미워 편: 02:16 굽고 02:34 커밋)"
d=$(repo case9)
sb "$VO_NEW" "$SCENE" "$MOTION" > "$d/storyboard.json"
git -C "$(dirname "$d")" add ep/storyboard.json
GIT_AUTHOR_DATE='2026-01-01T01:05:00' GIT_COMMITTER_DATE='2026-01-01T01:05:00' \
  git -C "$(dirname "$d")" commit -qm v2
run "굽고 5분 뒤 커밋된 수정은 같은 세션으로 보고 넘어간다" "$d" ""

d=$(repo case10)
sb "$VO_NEW" "$SCENE" "$MOTION" > "$d/storyboard.json"
git -C "$(dirname "$d")" add ep/storyboard.json
GIT_AUTHOR_DATE='2026-01-01T03:00:00' GIT_COMMITTER_DATE='2026-01-01T03:00:00' \
  git -C "$(dirname "$d")" commit -qm v2
run "굽고 2시간 뒤 커밋된 수정은 잡는다" "$d" "P7 컷5"

echo "▶ 배선 — 관문이 실제로 부르는가 (안 불리는 검사기는 없는 검사기다)"
d=$(repo case11)
sb "$VO_NEW" "$SCENE" "$MOTION" > "$d/storyboard.json"
# P5(프롬프트 신선도)가 먼저 하드 실패하지 않게 프롬프트를 대본보다 새로 둔다
printf 'SCENE: ...' > "$d/scenes/cut5.prompt.txt"
out="$(python3 "$ROOT/scripts/check-prompts.py" "$d" 2>&1)"; rc=$?
if [ "$rc" = "0" ] && echo "$out" | grep -q "P7 컷5"; then
  echo "  ✓ check-prompts.py 가 P7 을 띄우고, 그래도 굽기를 막지 않는다"; PASS=$((PASS+1))
else
  echo "  ✗ 배선 — rc=$rc / $(echo "$out" | tr '\n' ' ' | cut -c1-200)"; FAIL=$((FAIL+1))
fi

# 🔴 **부르는 쪽까지 잰다** (2026-09-03 크래시 수정). `audit()` 의 계약은
#    «(경고 목록, 요약 **한 줄**)» 인데 굽기 전 갈래만 `None` 을 냈고,
#    `check-prompts.py:298` 이 그걸 `"   " + note` 로 붙여 TypeError 로 죽었다.
#    다른 세 갈래는 전부 문자열이라 **구운 편에서는 안 터졌다** — 즉 그림이 없는
#    «모든 새 편»이 첫 장부터 못 굽는 상태였고 시험이 그 자리를 안 봤다.
#    👉 이 시험은 «경고 내용»이 아니라 **요약이 언제나 문자열인가**를 잰다.
echo "▶ audit() 요약은 언제나 문자열이다 (2026-09-03 크래시)"
for _case in "없는폴더:/tmp/no-such-episode-$$" "그림0장:$WORK"; do
  _lbl="${_case%%:*}"; _dir="${_case#*:}"
  out=$(python3 - "$_dir" <<'PYX'
import importlib.util, sys
spec = importlib.util.spec_from_file_location("css", "scripts/check-scene-sync.py")
m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
w, note = m.audit(sys.argv[1])
print(type(note).__name__)
PYX
)
  if [ "$out" = "str" ]; then echo "  ✓ audit() 요약이 문자열이다 ($_lbl)"
  else echo "  ✗ audit() 요약이 $out 이다 ($_lbl) — 부르는 쪽이 «   »+note 로 죽는다"; FAIL=$((FAIL+1)); fi
done

echo "▶ P7-pre — 굽기 «전» (2026-09-03 · ADR-0208)"
# 🔴 왜 필요한가: 게이트 ①-A 에서 대본이 통째로 바뀌는 자리는 **그림이 0장**이다.
#    옛 판은 거기서 「볼 것 없음」으로 지나갔다 — 통과도 실패도 아닌 침묵이었다(§9 의 그 병).
d=$(repo pre1); rm -f "$d/scenes/cut5.png"          # 그림을 안 구운 상태로 되돌린다
sb "$VO_NEW" "$SCENE" "$MOTION" > "$d/storyboard.json"   # 자막만 바꾼다 (커밋 안 함)
out="$(python3 "$ROOT/scripts/check-scene-sync.py" "$d" 2>&1)"; rc=$?
if [ "$rc" = "0" ] && echo "$out" | grep -q "P7-pre 컷5"; then
  echo "  ✓ 그림이 없어도 «자막만 바뀐 컷»을 일감으로 낸다"; PASS=$((PASS+1))
else
  echo "  ✗ P7-pre — rc=$rc / $(echo "$out" | tr '\n' ' ' | cut -c1-200)"; FAIL=$((FAIL+1))
fi
# 🔴 반대 방향 — 그림 지시를 같이 고쳤으면 «사람이 같이 봤다»는 뜻이라 조용해야 한다.
#    이게 안 서면 규칙이 통째로 시끄러워져서 아무도 안 읽는다.
d=$(repo pre2); rm -f "$d/scenes/cut5.png"
sb "$VO_NEW" "${SCENE} 그리고 손이 화면 가운데로 온다." "$MOTION" > "$d/storyboard.json"
out="$(python3 "$ROOT/scripts/check-scene-sync.py" "$d" 2>&1)"; rc=$?
if [ "$rc" = "0" ] && ! echo "$out" | grep -q "P7-pre 컷5"; then
  echo "  ✓ 그림 지시를 같이 고쳤으면 조용하다"; PASS=$((PASS+1))
else
  echo "  ✗ P7-pre 반대방향 — rc=$rc / $(echo "$out" | tr '\n' ' ' | cut -c1-200)"; FAIL=$((FAIL+1))
fi
# 자막도 그대로면 당연히 조용하다
d=$(repo pre3); rm -f "$d/scenes/cut5.png"
out="$(python3 "$ROOT/scripts/check-scene-sync.py" "$d" 2>&1)"; rc=$?
if [ "$rc" = "0" ] && ! echo "$out" | grep -q "P7-pre 컷5"; then
  echo "  ✓ 아무것도 안 바뀌면 조용하다"; PASS=$((PASS+1))
else
  echo "  ✗ P7-pre 무변경 — rc=$rc"; FAIL=$((FAIL+1))
fi

echo
echo "통과 $PASS · 실패 $FAIL"
[ "$FAIL" = "0" ]
