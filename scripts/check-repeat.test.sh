#!/usr/bin/env bash
# check-repeat.py 짝 시험 — **잡는지**를 본다.
#
# 🔴 게이트는 «통과시키는 것»이 아니라 «잡는 것»으로 증명한다. 오늘 두 편이 다 통과했는데,
#    그것만으로는 이 자가 도는지 헛도는지 알 수 없다(CLAUDE.md §9 — 안 터지고 조용히 틀리는
#    자리). 그래서 **일부러 되풀이되는 영상**을 만들어 잡히는지 본다.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; cd "$ROOT"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
PASS=0; FAIL=0
need() { [ -s "$1" ] || { echo "  ✗ fixture 를 못 만들었다: $1"; FAIL=$((FAIL+1)); return 1; }; }
t() { # 이름 · 실제 · 기대패턴
  if printf '%s' "$2" | grep -qE "$3"; then PASS=$((PASS+1)); echo "  ✓ $1"
  else FAIL=$((FAIL+1)); echo "  ✗ $1"; echo "      기대: $3"; echo "      실제: $(printf '%s' "$2" | head -3)"; fi
}

# ── 재료: 서로 다른 두 색 조각 ─────────────────────────────────────────────
# 🔴 **단색은 재료가 못 된다.** 상관계수는 «무늬»를 견주는 자라 단색 화면은 분산이 0 이라
#    정의되지 않는다 — 첫 판이 그것 때문에 «잰 자리 0곳»으로 헛돌았다. 무늬를 준다.
mk() { ffmpeg -v error -y -f lavfi -i "$1=s=96x172:d=$2" -r 30 -frames:v $(( $2 * 30 )) \
         -pix_fmt yuv420p "$TMP/$3" </dev/null; }
mk testsrc2 1 a.mp4
mk smptebars 1 b.mp4
# 정지한 무늬 한 장 — «같은 화면»을 만들 재료
ffmpeg -v error -y -f lavfi -i "testsrc2=s=96x172:d=0.1" -frames:v 1 "$TMP/one.png" </dev/null
same() { ffmpeg -v error -y -loop 1 -i "$TMP/one.png" -t "$1" -r 30 -pix_fmt yuv420p "$TMP/$2" </dev/null; }

echo "▶ ① 줄 경계가 되감기면 잡는다 (LINE)"
# 컷 하나 · 자막 두 줄 · 두 줄이 **같은 화면**을 본다 → 되감김
mkdir -p "$TMP/rep"
same 2.0 rep/reel.mp4
cat > "$TMP/rep/storyboard.json" <<'JSON'
{"meta":{"coverSec":0},
 "cuts":[{"n":0,"vo":["줄하나","줄둘"],"voSec":[1.0,1.0],"sec":2.0}]}
JSON
OUT=""; need "$TMP/rep/reel.mp4" && OUT="$(python3 scripts/check-repeat.py "$TMP/rep" 2>&1)"
t "되감기를 반려한다"        "$OUT" 'LINE 컷0 줄0→줄1 이 같은 화면'
t "처방을 말한다(lineClip)"  "$OUT" 'lineClip.*tail.*지워라|S100'

echo "▶ ② 컷 경계가 같은 화면이면 잡는다 (CUT)"
mkdir -p "$TMP/samecut"
same 2.0 samecut/reel.mp4
cat > "$TMP/samecut/storyboard.json" <<'JSON'
{"meta":{"coverSec":0},
 "cuts":[{"n":0,"vo":["가"],"voSec":[1.0],"sec":1.0},
         {"n":1,"vo":["나"],"voSec":[1.0],"sec":1.0}]}
JSON
OUT=""; need "$TMP/samecut/reel.mp4" && OUT="$(python3 scripts/check-repeat.py "$TMP/samecut" 2>&1)"
t "같은 화면인 이웃 컷을 반려한다" "$OUT" 'CUT 컷0→컷1 화면이 거의 같다'
t "처방을 말한다(bustBg)"        "$OUT" 'bustBg|구도를 갈라라'

echo "▶ ③ 화면이 실제로 바뀌면 통과시킨다 (거짓 반려 안 한다)"
mkdir -p "$TMP/ok"
ffmpeg -v error -y -i "$TMP/a.mp4" -i "$TMP/b.mp4" \
  -filter_complex "[0:v][1:v]concat=n=2:v=1[v]" -map "[v]" -r 30 "$TMP/ok/reel.mp4" </dev/null
cat > "$TMP/ok/storyboard.json" <<'JSON'
{"meta":{"coverSec":0},
 "cuts":[{"n":0,"vo":["가"],"voSec":[1.0],"sec":1.0},
         {"n":1,"vo":["나"],"voSec":[1.0],"sec":1.0}]}
JSON
OUT=""; need "$TMP/ok/reel.mp4" && OUT="$(python3 scripts/check-repeat.py "$TMP/ok" 2>&1)"
t "다른 화면은 통과시킨다" "$OUT" '반복 재생 검사 통과'

echo "▶ ④ 정지 컷(still)은 재지 않는다 — 안 움직이는 게 형식이다"
mkdir -p "$TMP/still"
# 🔴 정지 컷 **하나뿐인** 편은 잴 자리가 0 이라 «헛돌았다»로 반려된다(그게 옳다).
#    실제 편처럼 정지 컷 + 장면 컷을 같이 둔다 — 정지 컷의 줄 경계만 안 재는지 본다.
same 2.0 still-a.mp4                      # 정지 구간 2초 (같은 무늬 한 장)
mk smptebars 1 still-b.mp4                # 장면 구간 1초 (다른 무늬)
ffmpeg -v error -y -i "$TMP/still-a.mp4" -i "$TMP/still-b.mp4" \
  -filter_complex "[0:v][1:v]concat=n=2:v=1[v]" -map "[v]" -r 30 -pix_fmt yuv420p \
  "$TMP/still/reel.mp4" </dev/null
cat > "$TMP/still/storyboard.json" <<'JSON'
{"meta":{"coverSec":0},
 "cuts":[{"n":0,"still":true,"vo":["줄하나","줄둘"],"voSec":[1.0,1.0],"sec":2.0},
         {"n":1,"vo":["다"],"voSec":[1.0],"sec":1.0}]}
JSON
OUT=""; need "$TMP/still/reel.mp4" && OUT="$(python3 scripts/check-repeat.py "$TMP/still" 2>&1)"
t "정지 컷의 줄 경계는 안 잰다" "$OUT" '반복 재생 검사 통과'
t "정지 컷 LINE 행이 아예 없다" "$(printf '%s' "$OUT" | grep -c 'LINE 컷0')" '^0$'

echo
echo "합계: 통과 $PASS · 실패 $FAIL"
[ "$FAIL" -eq 0 ] && echo "✅ 전부 통과" || { echo "❌ 실패 있음"; exit 1; }
