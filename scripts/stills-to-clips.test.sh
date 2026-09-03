#!/usr/bin/env bash
# stills-to-clips.sh 짝 시험 — **산 클립을 안 덮는다**를 회귀로 못박는다 (ADR-0250).
#
# 🔴 왜 생겼나 (2026-09-03 실측): 이 스크립트가 Kling 클립 4개를 켄번즈로 덮었다.
#    가드는 이미 있었지만 «`still` 이 하나라도 있는 편»에서만 걸렸고, **`still` 이 하나도
#    없는 편**(전부 Kling)은 「전 컷을 굽는다」 갈래로 빠졌다. 합성도 픽셀 게이트도 전부
#    초록이었고 사용자가 영상을 보고 잡았다 — 클립의 «출처»는 어느 검사도 안 본다.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; cd "$ROOT"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
PASS=0; FAIL=0
t() { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; PASS=$((PASS+1));
      else echo "  ✗ $1 — 기대 '/$3/' · 받음: $(echo "$2" | tr '\n' ' ' | cut -c1-160)"; FAIL=$((FAIL+1)); fi; }
tn() { if echo "$2" | grep -qE "$3"; then echo "  ✗ $1 — 안 뜨기를 기대했는데 떴다"; FAIL=$((FAIL+1));
       else echo "  ✓ $1"; PASS=$((PASS+1)); fi; }

# 1×1 PNG — 여기서 보는 건 «분기»지 그림이 아니다
mkpng() { python3 -c "
import base64,sys
open(sys.argv[1],'wb').write(base64.b64decode(
 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg=='))" "$1"; }

# 편 하나 만든다. $1 = 컷0 에 still 을 붙일까 · $2 = 컷0 에 raw(산 클립)를 둘까
mkep() {
  local d="$TMP/ep$RANDOM"; mkdir -p "$d/scenes" "$d/clips"
  python3 - "$d" "$1" <<'PY'
import json, sys
d, still = sys.argv[1], sys.argv[2] == "1"
cuts = []
for n in (0, 1):
    c = {"n": n, "kind": "scene", "sec": 2.0, "img": f"cut{n}.png",
         "vo": ["줄"], "voSec": [1.0]}
    if still and n == 1:
        c["still"] = True          # «섞인 편» 을 만들 때만
    cuts.append(c)
json.dump({"meta": {"voiced": True, "speaker": "child"}, "cuts": cuts},
          open(d + "/storyboard.json", "w"), ensure_ascii=False)
PY
  mkpng "$d/scenes/cut0.png"; mkpng "$d/scenes/cut1.png"
  if [ "$2" = "1" ]; then
    # «산 클립» 을 흉내낸다 — raw 가 있으면 크레딧을 치른 컷이다
    ffmpeg -v error -y -f lavfi -i color=c=red:s=64x114:d=1 -c:v libx264 -pix_fmt yuv420p \
        "$d/clips/cut0.raw.mp4" >/dev/null 2>&1
    cp "$d/clips/cut0.raw.mp4" "$d/clips/cut0.mp4"
  fi
  echo "$d"
}

echo "── ① 전부 Kling 인 편 (still 0개) — 2026-09-03 사고 그대로"
D=$(mkep 0 1); B=$(md5 -q "$D/clips/cut0.mp4")
O=$(./scripts/stills-to-clips.sh "$D" 2>&1)
t  "산 클립이 있는 컷은 건너뛴다"        "$O" '⏭  컷0 건너뜀'
t  "왜 건너뛰는지 말한다 (크레딧)"       "$O" '크레딧'
t  "산 클립은 그대로다"                 "$(md5 -q "$D/clips/cut0.mp4")" "^$B$"
# 🔴 반대 방향 — 안 산 컷은 여전히 구워야 한다. 가드가 스크립트를 통째로 죽이면 안 된다
t  "산 적 없는 컷은 굽는다"             "$([ -f "$D/clips/cut1.mp4" ] && echo yes)" '^yes$'

echo "── ② --force 는 덮는다 (일부러 정지로 내릴 때)"
D=$(mkep 0 1); B=$(md5 -q "$D/clips/cut0.mp4")
./scripts/stills-to-clips.sh "$D" --force >/dev/null 2>&1
tn "--force 면 산 클립도 덮인다"        "$(md5 -q "$D/clips/cut0.mp4")" "^$B$"

echo "── ③ --cut 으로 직접 불러도 못 덮는다 (사람이 손으로 부르는 길)"
D=$(mkep 0 1); B=$(md5 -q "$D/clips/cut0.mp4")
O=$(./scripts/stills-to-clips.sh "$D" --cut 0 2>&1)
t  "--cut 0 도 건너뛴다"                "$O" '⏭  컷0 건너뜀'
t  "그래도 산 클립은 그대로다"           "$(md5 -q "$D/clips/cut0.mp4")" "^$B$"

echo "── ④ 산 클립이 없는 편은 종전대로 (재고 불변)"
D=$(mkep 0 0)
./scripts/stills-to-clips.sh "$D" >/dev/null 2>&1
t  "raw 가 없으면 전 컷을 굽는다"        "$([ -f "$D/clips/cut0.mp4" ] && [ -f "$D/clips/cut1.mp4" ] && echo yes)" '^yes$'

echo
echo "통과 $PASS · 실패 $FAIL"
[ "$FAIL" = 0 ]
