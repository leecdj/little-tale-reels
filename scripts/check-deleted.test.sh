#!/usr/bin/env bash
# check-deleted.py 동작 검증 (이 저장소엔 테스트 프레임워크가 없다 — 실행 기반 검증)
#
# 🔴 픽스처를 **ffmpeg 로만** 만든다. 옆 테스트(check-render.test.sh)는 numpy·PIL 을
#    찾아 헤매다 「파이썬이 없어 40개가 무더기 실패」를 겪었다 — 이 검사는 어차피
#    ffmpeg 가 있어야 돌아가므로 픽스처도 같은 도구로 굽는다. 의존성이 하나면 «못 돌린
#    것»과 «실패»가 안 갈린다.
#
# 여기서 못 박는 것:
#   ① 폐기 오버레이가 마스터에 있으면 **잡는다** (프레임 번호까지)   ② 없으면 **통과한다**
#   ③ 도려낸 컷이 살아 있으면 잡는다                                 ⑤ 과삭제를 잡는다
#   ⑥ 마스터가 없으면 «실패»가 아니라 «건너뜀»으로 가른다
#   🔴 ④ **공유 제목띠에 속지 않는다** — 판들이 이고 있는 같은 띠로 대조하면 도려낸 컷이
#      1016프레임 중 928프레임에 «있다»고 나왔다(거짓 실패 · 2026-08-27 실측)
#   🔴 ⑦ **판이 이 마스터의 것이 아니면 «없음»을 통과로 읽지 않는다** — 그 상태에서
#      covov 가 «없음 ✓» 으로 나왔다(거짓 통과). 삭제 게이트의 최악의 답이다.
#   ④·⑦ 이 이 파일의 핵심이다 — 둘 다 만들면서 실제로 밟은 거짓 판정이다.
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

command -v ffmpeg >/dev/null || { echo "❌ ffmpeg 이 없다 — 테스트를 돌릴 수 없습니다"; exit 1; }

W=540; H=960; N=30

t() { # t <이름> <출력> <기대 정규식>
  if printf '%s' "$2" | grep -qE "$3"; then echo "  ✓ $1"
  else echo "  ✗ $1 — 기대 '/$3/' · 받음:"; printf '%s\n' "$2" | sed 's/^/      /'; FAIL=1; fi
}

# 판 하나 굽기: 위쪽 «공유 띠»(모든 판이 똑같다) + 아래쪽 «고유 표시»(판마다 다르다).
# 둘 다 α=1 로 채우고 안에 검은 줄을 넣어 굴곡을 준다 — 평평하면 창 후보로 안 뽑힌다.
plate() { # plate <경로> <고유표시 x오프셋>
  # 🔴 `drawbox` 는 **알파를 안 건드린다** (2026-08-27 실측: 투명 캔버스에 흰 상자를
  #    그렸더니 알파가 518400px 전부 0 이었다 — 판이 통째로 «대조 불가»가 됐다).
  #    그래서 그림층과 알파층을 따로 그려 `alphamerge` 로 붙인다.
  local out="$1" ux="$2"
  ffmpeg -y -v error \
    -f lavfi -i "color=c=black:s=${W}x${H}:d=1" \
    -f lavfi -i "color=c=black:s=${W}x${H}:d=1" \
    -filter_complex "\
[0:v]drawbox=x=60:y=60:w=360:h=160:color=white:t=fill,\
drawbox=x=90:y=90:w=40:h=100:color=black:t=fill,\
drawbox=x=200:y=90:w=40:h=100:color=black:t=fill,\
drawbox=x=310:y=90:w=40:h=100:color=black:t=fill,\
drawbox=x=60:y=560:w=360:h=160:color=white:t=fill,\
drawbox=x=${ux}:y=590:w=60:h=100:color=black:t=fill,\
drawbox=x=$((ux + 120)):y=590:w=60:h=100:color=black:t=fill[rgb];\
[1:v]drawbox=x=60:y=60:w=360:h=160:color=white:t=fill,\
drawbox=x=60:y=560:w=360:h=160:color=white:t=fill,format=gray[a];\
[rgb][a]alphamerge[o]" -map "[o]" -frames:v 1 "$out"
}

# 마스터 굽기: 움직이는 배경 위에 판을 지정 프레임 구간에만 얹는다.
master() { # master <경로> [판 <시작프레임> <끝프레임>]...
  local out="$1"; shift
  local ins=() fc="[0:v]format=rgba[b0]" i=1 lbl="b0"
  while [ $# -gt 0 ]; do
    ins+=(-i "$1")
    fc="$fc;[$lbl][${i}:v]overlay=0:0:enable='between(n,$2,$3)'[b$i]"
    lbl="b$i"; i=$((i + 1)); shift 3
  done
  ffmpeg -y -v error -f lavfi -i "testsrc2=s=${W}x${H}:r=30:d=1" ${ins[@]+"${ins[@]}"} \
    -filter_complex "$fc;[$lbl]format=yuv420p[v]" -map "[v]" \
    -frames:v "$N" -c:v libx264 -crf 18 -preset ultrafast "$out"
}

sb() { # sb <폴더> <json>
  printf '%s' "$2" > "$1/storyboard.json"
}

mk() { mkdir -p "$TMP/$1/frames"; echo "$TMP/$1"; }

# ── ① 폐기 오버레이가 남아 있으면 잡는다 ──────────────────────────────
D="$(mk retired)"; plate "$D/frames/f-covov.png" 90
master "$D/reel.mp4" "$D/frames/f-covov.png" 7 7
sb "$D" '{"cuts":[]}'
OUT="$(python3 scripts/check-deleted.py "$D" 2>&1)"; RC=$?
t "① 폐기 오버레이를 잡는다"        "$OUT" '❌.*삭제가 실물에 반영되지'
t "① 프레임 번호를 짚는다"          "$OUT" '프레임 7\('
t "① 종료코드 1"                    "$RC"  '^1$'

# ── ② 없으면 통과한다 ────────────────────────────────────────────────
D="$(mk clean)"; plate "$D/frames/f-covov.png" 90
master "$D/reel.mp4"
sb "$D" '{"cuts":[]}'
OUT="$(python3 scripts/check-deleted.py "$D" 2>&1)"; RC=$?
t "② 없으면 통과"                   "$OUT" '✓ 지우라고 한 것이 마스터에 없음'
t "② 종료코드 0"                    "$RC"  '^0$'

# ── ③ 도려낸 컷이 남아 있으면 잡는다 ─────────────────────────────────
D="$(mk excised)"; plate "$D/frames/f-0-0.png" 90
master "$D/reel.mp4" "$D/frames/f-0-0.png" 5 15
sb "$D" '{"cuts":[{"n":0,"kind":"scene","excise":true,"vo":["지운 줄"]}]}'
OUT="$(python3 scripts/check-deleted.py "$D" 2>&1)"; RC=$?
t "③ 도려낸 컷이 살아 있으면 잡는다" "$OUT" '도려낸 컷0 자막0.*아직 얹혀'
t "③ 종료코드 1"                    "$RC"  '^1$'

# ── ④ 🔴 공유 제목띠에 속지 않는다 (회귀 · 2026-08-27) ────────────────
#    두 판이 위쪽 띠를 똑같이 이고 있다. 도려낸 컷0(표시 x=90)은 마스터에 없고,
#    살린 컷1(표시 x=250)만 전 프레임에 있다. 창을 띠에서 잡으면 컷0 도 «있다»고
#    나온다 — 그게 이 검사가 처음에 낸 거짓 실패였다.
#    🔴 살린 컷은 **영상의 일부 구간**에만 얹는다 — 전 구간에 깔면 «최선의 창도 절반
#    넘게 맞는다»는 물러남 조건(GIVE_UP)에 걸려 대조 불가가 된다. 실제 편에서 자막판은
#    자기 컷에만 있어(실측 1016프레임 중 31~55) 그 조건에 안 걸린다.
D="$(mk shared)"; plate "$D/frames/f-0-0.png" 90; plate "$D/frames/f-1-0.png" 250
master "$D/reel.mp4" "$D/frames/f-1-0.png" 0 9
sb "$D" '{"cuts":[{"n":0,"kind":"scene","excise":true,"vo":["지운 줄"]},
                  {"n":1,"kind":"scene","vo":["남긴 줄"]}]}'
OUT="$(python3 scripts/check-deleted.py "$D" --verbose 2>&1)"; RC=$?
t "④ 공유 띠로 거짓 실패하지 않는다" "$OUT" '도려낸 컷0 자막0: 없음'
t "④ 살린 컷은 있다고 본다"          "$OUT" '살린 컷1: [0-9]+프레임'
t "④ 종료코드 0"                    "$RC"  '^0$'

# ── ⑤ 과삭제 — 살린 컷이 마스터에 없으면 잡는다 ──────────────────────
D="$(mk overcut)"; plate "$D/frames/f-1-0.png" 250
master "$D/reel.mp4"
sb "$D" '{"cuts":[{"n":1,"kind":"scene","vo":["남긴 줄"]}]}'
OUT="$(python3 scripts/check-deleted.py "$D" 2>&1)"; RC=$?
t "⑤ 과삭제를 잡는다"               "$OUT" '살린 컷1.*어느 프레임에도 없습니다'
t "⑤ 종료코드 1"                    "$RC"  '^1$'

# ── ⑦ 🔴 판이 이 마스터의 것이 아니면 «없음»을 통과로 읽지 않는다 (회귀 · 2026-08-27) ──
#    실측(친구가안놀아준대): frames/ 와 reel.mp4 가 서로 다른 판이라 살린 컷 9개가 전부
#    마스터에 없었다(최소 MAD 68~107). 그런데 그 상태에서 **covov 도 «없음 ✓»** 이 나왔다.
#    삭제 게이트가 「안 지웠는데 지웠다」고 말하는 것 — 이 검사가 낼 수 있는 제일 나쁜 답이다.
#    여기서는 마스터에 어느 판도 안 들어 있게 만들어 그 상황을 그대로 재현한다.
#    🔴 살린 컷을 **둘** 둔다 — 하나뿐이면 «과삭제»와 구분이 안 돼 그쪽으로 판정한다(⑤).
D="$(mk incoherent)"; plate "$D/frames/f-covov.png" 90; plate "$D/frames/f-1-0.png" 250
plate "$D/frames/f-2-0.png" 150
master "$D/reel.mp4"
sb "$D" '{"cuts":[{"n":1,"kind":"scene","vo":["남긴 줄"]},
                  {"n":2,"kind":"scene","vo":["또 남긴 줄"]}]}'
OUT="$(python3 scripts/check-deleted.py "$D" 2>&1)"; RC=$?
t "⑦ 서로 다른 판임을 말한다"        "$OUT" 'frames/ 와 reel.mp4 가 서로 다른 판입니다'
t "⑦ 삭제 판정을 무효로 돌린다"      "$OUT" '무효로 돌렸습니다'
t "⑦ «없음»을 통과로 안 읽는다"      "$(printf '%s' "$OUT" | grep -c '지우라고 한 것이 마스터에 없음')" '^0$'
t "⑦ 종료코드 1"                    "$RC"  '^1$'

# ── ⑥ 마스터가 없으면 조용히 건너뛴다 (게이트가 못 도는 것과 실패를 가른다) ──
D="$(mk nomaster)"; sb "$D" '{"cuts":[]}'
OUT="$(python3 scripts/check-deleted.py "$D" 2>&1)"; RC=$?
t "⑥ 마스터 없으면 건너뛴다"         "$OUT" '건너뜁니다'
t "⑥ 종료코드 0"                    "$RC"  '^0$'

echo
[ "$FAIL" = 0 ] && echo "✅ check-deleted.py 검증 통과" || echo "❌ check-deleted.py 검증 실패"
exit "$FAIL"
