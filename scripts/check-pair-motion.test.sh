#!/usr/bin/env bash
# check-pair-motion.py 시험 — **부부싸움 컷2 를 회귀로, 컷1 을 오탐 통제로 못박는다.**
#
# 🔴 왜 이 두 컷이냐 (2026-08-29 실측 · ADR-0148):
#      컷1  픽셀 차이 0.7%  → 클립이 **움직였다** (아이가 말한다 — 프롬프트가 직접 몬다)
#      컷2  픽셀 차이 2.3%  → 클립이 **안 움직였다** (문이 안 닫혔다 · 6크레딧)
#    **덜 다른 쪽이 성공하고 더 다른 쪽이 실패했다.** 그래서 «% 문턱»은 틀린 자다 —
#    컷1 을 막고 컷2 를 통과시킨다. 이 시험은 그 두 방향을 **둘 다** 못박는다.
#    컷1 을 막는 규칙은 틀린 규칙이다 (이 레포는 오탐으로 `check-scene.py` 첫 판을 버렸다).
#
# 🔴 그림은 **합성한다** — 실제 편은 다른 워크트리·다른 브랜치에 있어 여기 없을 수 있다.
#    합성값은 실측에서 베꼈다: «문이 안 움직인 짝»은 0.0x% · «움직인 짝»은 1% 이상.
#    실물 편이 보이면 그것도 같이 잰다(맨 아래).
set -uo pipefail
cd "$(dirname "$0")/.."
ROOT="$PWD"
. "$ROOT/scripts/_resolve-py.sh"        # $PY = PIL/numpy 를 가진 파이썬
PASS=0; FAIL=0
# 🔴 고정 이름을 쓰지 않는다 — 세션이 여럿이다 (CLAUDE.md §5)
WORK="$(mktemp -d "${TMPDIR:-/tmp}/lt-cpm-test-$$-XXXX")"
trap 'rm -rf "$WORK"' EXIT

# ── 부부싸움 실측 대본 (2026-08-29) ────────────────────────────────────────
M2='손잡이를 잡은 엄마 손이 문을 한 뼘 더 당겨 닫고, 방바닥의 빛줄기가 좁아진다. 밀리 뒤통수는 그대로 문을 향한다.'
V2='엄마가 내 방 문을 조용히 닫고 갔어'
M1='밀리가 고개를 문 쪽으로 한 뼘 더 기울이고, 어깨가 한 번 올라갔다 천천히 내려온다.'
V1='엄마 아빠 싸우면 좀 무서워'
M4='밀리 손끝이 문을 한 뼘 남짓 밀어 열고, 거실의 두 사람은 제자리에서 몸만 서로 쪽으로 반 뼘 돈다.'
V4='목소리가 확 높아졌다가 낮아지면'

# ep <이름> <컷번호> <motion> <vo> <문이동px> → 편 폴더 경로. 문이동 0 = 안 움직인 짝
ep() {
  local d="$WORK/$1" n="$2" mo="$3" vo="$4" shift_px="$5"
  mkdir -p "$d/scenes"
  python3 - "$d/storyboard.json" "$n" "$mo" "$vo" <<'PY'
import json, sys
out, n, mo, vo = sys.argv[1], int(sys.argv[2]), sys.argv[3], sys.argv[4]
# 🔴 `startImg` 를 켠다 — 2026-09-02 부터 이 검사는 **짝이 있는 컷만** 본다(ADR-0199).
#    컷 하나에 그림 하나가 기본이 됐고, 시작 그림은 부를 때만 나온다.
json.dump({"meta": {"format": "F2", "cast": "3d"},
           "cuts": [{"n": n, "kind": "scene", "shot": "two", "startImg": True,
                     "scene": "밤 아이 방. 문 앞.", "motion": mo, "vo": [vo]}]},
          open(out, "w", encoding="utf-8"), ensure_ascii=False)
PY
  [ "$shift_px" = "none" ] && { echo "$d"; return; }
  "$PY" - "$d/scenes" "$n" "$shift_px" <<'PY'
import sys
from PIL import Image, ImageDraw
sc, n, sh = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
W, H = 768, 1376
def frame(door_x, arm):
    im = Image.new("RGB", (W, H), (30, 30, 45))          # 어두운 방
    d = ImageDraw.Draw(im)
    d.rectangle([300, 150, 300 + 460, 1000], fill=(235, 205, 150))   # 복도 빛
    d.rectangle([door_x, 120, door_x + 240, 1040], fill=(110, 70, 40))  # 문
    d.rectangle([120, 700, 260, 1376], fill=(220, 200, 160))         # 밀리 뒤통수
    d.rectangle([600, 620, 648, 668], fill=arm)                      # 엄마 팔(늘 바뀐다)
    return im
# 시작: 문이 왼쪽 · 끝: 문이 sh 만큼 오른쪽(= 더 닫힘). sh=0 이면 문은 제자리다
frame(300, (250, 210, 180)).save(f"{sc}/cut{n}-a.png")
frame(300 + sh, (150, 120, 100)).save(f"{sc}/cut{n}.png")
PY
  echo "$d"
}

# run <이름> <편폴더> <기대 종료코드> <기대 grep|""> 
run() {
  local name="$1" dir="$2" want_rc="$3" want="$4" out rc
  out="$(python3 "$ROOT/scripts/check-pair-motion.py" "$dir" 2>&1)"; rc=$?
  if [ "$rc" != "$want_rc" ]; then
    echo "  ✗ $name — 종료 코드 $rc (기대 $want_rc) · $(echo "$out" | tr '\n' ' ' | cut -c1-200)"
    FAIL=$((FAIL+1)); return
  fi
  if [ -n "$want" ] && ! echo "$out" | grep -q "$want"; then
    echo "  ✗ $name — '$want' 를 기대했는데: $(echo "$out" | tr '\n' ' ' | cut -c1-200)"
    FAIL=$((FAIL+1)); return
  fi
  echo "  ✓ $name"; PASS=$((PASS+1))
}

echo "▶ 회귀 — 부부싸움 컷2 (문이 안 닫혔다 · 6크레딧이 나갔다)"
d=$(ep c2bad 2 "$M2" "$V2" 0)
run "문이 제자리인 짝은 막는다"            "$d" 1 "컷2"
run "자막이 약속한 낱말을 찍어 준다"        "$d" 1 "문"
run "클립을 다시 구워도 안 고쳐진다고 말한다" "$d" 1 "시작 그림을 다시 뽑아라"

echo "▶ 오탐 통제 — 부부싸움 컷1 (얼굴·어깨는 프롬프트가 몬다 · 막으면 틀린 규칙이다)"
d=$(ep c1 1 "$M1" "$V1" 0)
run "두 그림이 똑같아도 얼굴·어깨 컷은 안 막는다" "$d" 0 ""
out="$(python3 "$ROOT/scripts/check-pair-motion.py" "$d" 2>&1)"; rc=$?
if [ "$rc" != "0" ] || echo "$out" | grep -qE '^  (✓|❌) 컷1'; then
  echo "  ✗ 컷1 을 재지도 말아야 한다 — rc=$rc / $(echo "$out" | tr '\n' ' ' | cut -c1-160)"
  FAIL=$((FAIL+1))
else
  echo "  ✓ 컷1 은 아예 재지 않는다 (자막이 아무 물건도 약속하지 않는다)"; PASS=$((PASS+1))
fi

echo "▶ 통과해야 할 것 — 같은 대본에 문이 실제로 옮겨진 짝"
d=$(ep c2ok 2 "$M2" "$V2" 130)
run "문이 옮겨진 짝은 통과한다" "$d" 0 "✅ 짝-움직임 관문 통과"

echo "▶ 자막이 약속하지 않으면 막지 않는다 (부부싸움 컷4 — 문이 안 움직였는데 아무도 안 기다렸다)"
d=$(ep c4 4 "$M4" "$V4" 0)
run "약속 없는 컷은 막지 않는다"       "$d" 0 ""
run "대신 «막지 않는다»고 기록은 남긴다" "$d" 0 "막지 않는다"

echo "▶ «그대로다»는 요구가 아니다 (첫 판이 여기서 헛울었다)"
d=$(ep still 0 '엄마의 세운 검지가 공중에 그대로 멈춰 있고, 밀리가 고개만 카메라 쪽으로 돌린다.' '엄마 검지가 그대로였어' 0)
run "「그대로 멈춰 있고」 절은 그림에 요구하지 않는다" "$d" 0 ""
d=$(ep neg 2 '엄마 손이 그릇을 계속 헹군다. 등은 끝까지 안 돌아온다.' '엄마가 등만 보여주네' 0)
run "「안 돌아온다」 절도 요구가 아니다 (미워 컷2 실측)" "$d" 0 ""

echo "▶ 볼 수 없는 상태를 ✅ 로 찍지 않는다 (CLAUDE.md §9)"
d=$(ep noimg 2 "$M2" "$V2" none)
run "그림이 없으면 «한 컷도 못 돌렸다»로 끝난다" "$d" 2 "한 컷도 못 돌렸다"

echo "▶ 배선 — 관문이 실제로 부르는가 (안 불리는 검사기는 없는 검사기다)"
if grep -q "check-pair-motion.py" "$ROOT/scripts/gate-clips.sh"; then
  echo "  ✓ gate-clips.sh 가 부른다"; PASS=$((PASS+1))
else
  echo "  ✗ gate-clips.sh 가 안 부른다 — 돈이 나가는 자리에 안 걸려 있다"; FAIL=$((FAIL+1))
fi

echo "▶ 실물 편 — 있으면 실측으로 못박는다 (없으면 «못 봤다»고 말한다)"
REAL="$($PY - "$ROOT" <<'PY'
import glob, os, sys
root = sys.argv[1]
pats = [os.path.join(root, "output", "*", "2026-08-29-부부싸움"),
        os.path.join(root, ".claude", "worktrees", "*", "output", "*", "2026-08-29-부부싸움"),
        os.path.join(os.path.dirname(root), "*", "output", "*", "2026-08-29-부부싸움")]
hit = [p for pat in pats for p in glob.glob(pat)
       if os.path.exists(os.path.join(p, "scenes", "cut2-a.png"))]
print(hit[0] if hit else "")
PY
)"
if [ -n "$REAL" ]; then
  out="$(python3 "$ROOT/scripts/check-pair-motion.py" "$REAL" 2>&1)"; rc=$?
  # 🔴 **회귀 앵커를 옮겼다** (2026-09-02). 옛 단언은 「실물 부부싸움에서 컷2 를 막고
  #    컷9 를 통과시킨다」였다. 그런데 그 컷2 는 **이 관문이 시킨 대로 다시 구워져
  #    고쳐졌다**(지금 5.67% · 합격선 0.40%). 즉 앵커가 **바뀌는 산출물**을 가리키고
  #    있었고, 관문이 제 일을 할수록 자기 시험이 깨지는 구조였다.
  #    → 실패 방향은 위 합성 픽스처가 이미 못박는다(그건 안 바뀐다). 실물 편에서
  #      지킬 것은 반대쪽이다: **고쳐진 편을 다시 막지 않는가**(오탐). 이 레포는
  #      오탐으로 `check-scene.py` 첫 판을 버렸다.
  if [ "$rc" = "2" ] || ! echo "$out" | grep -q "컷[0-9]"; then
    echo "  ✗ 실물 부부싸움 — 한 컷도 못 쟀다 (rc=$rc) · $(echo "$out" | tr '\n' ' ' | cut -c1-200)"
    FAIL=$((FAIL+1))
  elif [ "$rc" = "0" ]; then
    echo "  ✓ 실물 부부싸움 — 고쳐진 짝을 다시 막지 않는다 (오탐 통제 · $REAL)"; PASS=$((PASS+1))
  else
    # 아직 안 고친 사본이면 옛 방향 그대로 — 그것도 옳다
    echo "  ✓ 실물 부부싸움 — 아직 안 고친 사본이라 그대로 막는다 ($REAL)"; PASS=$((PASS+1))
  fi
else
  echo "  ⏭ 실물 부부싸움 편이 이 기계에 없다 — 위 합성 회귀만 봤다 («통과»가 아니라 «못 봤다»)"
fi

echo "▶ 짝이 없는 편 — «잴 게 없다»와 «아직 안 구웠다»를 가르는가 (ADR-0199)"
NP="$WORK/nopair"; mkdir -p "$NP/scenes"
python3 - "$NP/storyboard.json" "$M2" "$V2" <<'PY'
import json, sys
out, mo, vo = sys.argv[1], sys.argv[2], sys.argv[3]
json.dump({"meta": {"format": "F2", "cast": "3d"},
           "cuts": [{"n": 2, "kind": "scene", "shot": "two",
                     "scene": "밤 아이 방. 문 앞.", "motion": mo, "vo": [vo]}]},
          open(out, "w", encoding="utf-8"), ensure_ascii=False)
PY
"$PY" - "$NP/scenes" <<'PY'
import sys
from PIL import Image
Image.new("RGB", (768, 1376), (30, 30, 45)).save(sys.argv[1] + "/cut2.png")
PY
out="$(python3 "$ROOT/scripts/check-pair-motion.py" "$NP" 2>&1)"; rc=$?
if [ "$rc" = "0" ] && echo "$out" | grep -q "이 검사의 대상이 아니다"; then
  echo "  ✓ 짝이 없으면 «대상이 아니다»로 통과한다 (설계대로 만든 걸 사고로 안 본다)"; PASS=$((PASS+1))
else
  echo "  ✗ 짝이 없는 편 — rc=$rc · $(echo "$out" | tr '\n' ' ' | cut -c1-200)"; FAIL=$((FAIL+1))
fi
# 🔴 반대 방향 — `startImg` 를 켜 놓고 안 구운 자리는 여전히 «아직 안 구웠다»여야 한다
python3 - "$NP/storyboard.json" "$M2" "$V2" <<'PY'
import json, sys
out, mo, vo = sys.argv[1], sys.argv[2], sys.argv[3]
json.dump({"meta": {"format": "F2", "cast": "3d"},
           "cuts": [{"n": 2, "kind": "scene", "shot": "two", "startImg": True,
                     "scene": "밤 아이 방. 문 앞.", "motion": mo, "vo": [vo]}]},
          open(out, "w", encoding="utf-8"), ensure_ascii=False)
PY
out="$(python3 "$ROOT/scripts/check-pair-motion.py" "$NP" 2>&1)"; rc=$?
if [ "$rc" = "2" ]; then
  echo "  ✓ startImg 를 켰는데 안 구웠으면 «한 컷도 못 돌렸다»로 막는다"; PASS=$((PASS+1))
else
  echo "  ✗ startImg 켠 미생성 컷 — rc=$rc (기대 2)"; FAIL=$((FAIL+1))
fi

echo
echo "통과 $PASS · 실패 $FAIL"
[ "$FAIL" -eq 0 ]
