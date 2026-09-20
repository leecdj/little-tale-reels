#!/usr/bin/env bash
# check-style-pair.py 시험 — **«판정할 것이 0건»을 «기준이 없다»로 막지 않는가.**
#
# 🔴 왜 생겼나 (2026-09-20 실측 · 2026-10-02-저리가):
#    장면 컷 4개가 전부 `cuts[].startImg` 를 안 켠 편(= 짝이 하나도 없는 편)에서
#    `gate-clips.sh` ⑥ 이 「❌ 편 앵커 없음 — gen-scenes.sh 를 먼저 돌려라」로 막혔다.
#    앵커 검사가 **짝 없는 컷을 걸러내는 필터보다 먼저** 돌아서, 잴 것이 하나도 없는데
#    «기준이 없다»로 죽은 것이다. 헛도는 게이트가 아니라 **막는 게이트**라 더 나쁘다 —
#    사람이 우회로 `cp scenes/cut1.png scenes/.anchor.png` 를 했고, 그 앵커는 이 검사에서
#    **한 번도 판정에 쓰이지 않았다.** 존재만으로 통과시킨 것이라 가드가 무의미해졌다.
#    🔴 `check-pair-motion.py` 가 2026-09-02 에 ADR-0199 로 같은 자리를 이미 옳게 고쳤다
#    (「짝이 없는 컷은 «못 쟀다»가 아니라 **잴 것이 없다**」). 필드가 하나인데 읽는 곳이
#    갈려서 짝인 검사기 둘 중 하나만 고쳐졌다 — `check-clip-motion` ↔ `check-style-pair` 의
#    `still` 이 겪은 그 병(check-style-pair.py:114)의 재발이다.
#
# 🔴 **두 방향을 다 못박는다.** 「짝이 0건이면 통과」만 박으면 앵커 가드가 통째로 죽는다 —
#    이 레포는 «안전한 척만 하는 가드»를 한 번 겪었다(CLAUDE.md §8). 그래서 반대쪽도 박는다:
#    **짝이 하나라도 남으면 앵커 없이 통과시키지 않는다.**
#
# 🔴 **Gemini 를 부르지 않는다.** 여기서 보는 자리는 전부 호출 앞에서 갈린다. 그래도
#    혹시 새면 실키로 새지 않게 가짜 키를 덮어쓴다 (`.env` 에 진짜 키가 있다).
set -uo pipefail
cd "$(dirname "$0")/.."
ROOT="$PWD"
export GEMINI_API_KEY="lt-test-bogus-key-do-not-call"
PASS=0; FAIL=0
# 🔴 고정 이름을 쓰지 않는다 — 세션이 여럿이다 (CLAUDE.md §5)
WORK="$(mktemp -d "${TMPDIR:-/tmp}/lt-csp-test-$$-XXXX")"
trap 'rm -rf "$WORK"' EXIT

# 1×1 PNG — 이 시험이 보는 자리는 전부 그림을 읽기 «전»이라 내용은 상관없다.
# 그래도 빈 파일이 아니라 **진짜 PNG** 를 놓는다(나중에 이 픽스처를 늘릴 사람을 위해).
png() { printf '%s' 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==' | base64 -d > "$1"; }

# ep <이름> <컷 JSON 배열> [<scenes 에 놓을 파일…>] → 편 폴더 경로
ep() {
  local d="$WORK/$1" cuts="$2"; shift 2
  mkdir -p "$d/scenes"
  python3 - "$d/storyboard.json" "$cuts" <<'PY'
import json, sys
json.dump({"meta": {"format": "F2", "cast": "3d"}, "cuts": json.loads(sys.argv[2])},
          open(sys.argv[1], "w", encoding="utf-8"), ensure_ascii=False)
PY
  local f; for f in "$@"; do png "$d/scenes/$f"; done
  echo "$d"
}

# run <이름> <편폴더> <기대 종료코드> <기대 grep|""> [추가 인자…]
run() {
  local name="$1" dir="$2" want_rc="$3" want="$4"; shift 4
  local out rc
  out="$(python3 "$ROOT/scripts/check-style-pair.py" "$dir" "$@" 2>&1)"; rc=$?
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

SCENE4='[{"n":0,"kind":"scene","shot":"two","scene":"방"},
         {"n":1,"kind":"scene","shot":"two","scene":"방"},
         {"n":2,"kind":"scene","shot":"two","scene":"방"},
         {"n":3,"kind":"scene","shot":"two","scene":"방"}]'

echo "▶ 회귀 — 저리가 편 (장면 컷 4개 · startImg 0개 · 앵커 없음)"
d=$(ep nopair "$SCENE4" cut0.png cut1.png cut2.png cut3.png)
run "짝이 하나도 없으면 앵커를 요구하지 않는다" "$d" 0 ""
run "«판정할 짝이 없다»로 끝난다"               "$d" 0 "판정할 짝이 없다"
out="$(python3 "$ROOT/scripts/check-style-pair.py" "$d" 2>&1)"
if echo "$out" | grep -q "앵커"; then
  echo "  ✗ 잴 것이 0건인데 앵커를 입에 올린다 — $(echo "$out" | tr '\n' ' ' | cut -c1-160)"
  FAIL=$((FAIL+1))
else
  echo "  ✓ 앵커 얘기를 꺼내지도 않는다 (사람이 가짜 앵커를 만들 이유가 없어진다)"; PASS=$((PASS+1))
fi

echo "▶ 반대 방향 — 짝이 남으면 앵커 가드는 그대로 하드다 (죽이면 안 된다)"
d=$(ep paired '[{"n":0,"kind":"scene","shot":"two","scene":"방","startImg":true},
                {"n":1,"kind":"scene","shot":"two","scene":"방"}]' cut0.png cut0-a.png cut1.png)
run "startImg 를 켠 컷이 하나라도 있으면 앵커 없이는 막는다" "$d" 1 "편 앵커 없음"

echo "▶ 재고 편 — «startImg» 가 없던 시절의 짝(파일 존재)도 여전히 대상이다"
d=$(ep legacy '[{"n":0,"kind":"scene","shot":"two","scene":"방"}]' cut0.png cut0-a.png)
run "cut0-a.png 가 있으면 플래그가 없어도 앵커를 요구한다" "$d" 1 "편 앵커 없음"

echo "▶ 정지 컷만 있는 편 — «cuts[].still» 도 앵커 앞에서 걸러진다"
d=$(ep still '[{"n":0,"kind":"scene","shot":"two","scene":"방","still":true,"startImg":true},
               {"n":1,"kind":"scene","shot":"two","scene":"방","still":true,"startImg":true}]' \
     cut0.png cut0-a.png cut1.png cut1-a.png)
run "정지 컷뿐이면 앵커 없이도 통과한다" "$d" 0 "판정할 짝이 없다"

echo "▶ --cut 으로 짝 없는 컷 하나만 골라도 같다"
d=$(ep onecut '[{"n":0,"kind":"scene","shot":"two","scene":"방","startImg":true},
                {"n":1,"kind":"scene","shot":"two","scene":"방"}]' cut0.png cut0-a.png cut1.png)
run "--cut 1 (짝 없는 컷) 은 앵커를 요구하지 않는다" "$d" 0 "판정할 짝이 없다" --cut 1
run "--cut 0 (짝 있는 컷) 은 그대로 앵커를 요구한다" "$d" 1 "편 앵커 없음"        --cut 0

echo "▶ 통제 — 앵커가 있고 짝이 없는 편은 예전처럼 통과한다"
d=$(ep anchored "$SCENE4" cut0.png cut1.png cut2.png cut3.png .anchor.png)
run "앵커가 있어도 잴 것이 없으면 조용히 통과한다" "$d" 0 ""

echo "▶ rcard 컷은 애초에 대상이 아니다"
d=$(ep rcard '[{"n":0,"kind":"scene","shot":"two","scene":"방","rcard":true,"startImg":true}]' \
     cut0.png cut0-a.png)
run "rcard 컷만 있으면 앵커 없이 통과한다" "$d" 0 "판정할 짝이 없다"

echo "▶ 배선 — 관문이 실제로 부르는가 (안 불리는 검사기는 없는 검사기다)"
if grep -q "check-style-pair.py" "$ROOT/scripts/gate-clips.sh"; then
  echo "  ✓ gate-clips.sh 가 부른다"; PASS=$((PASS+1))
else
  echo "  ✗ gate-clips.sh 가 안 부른다 — 돈이 나가는 자리에 안 걸려 있다"; FAIL=$((FAIL+1))
fi

echo
echo "통과 $PASS · 실패 $FAIL"
[ "$FAIL" -eq 0 ]
