#!/usr/bin/env bash
# _clip_path.py 검증 — **클립 이름이 갈려도 읽는 쪽이 눈을 감지 않는가.**
#
# 🔴 왜 생겼나 (2026-08-28 실측):
#   2026-08-27 커밋 `d7ebcb8` 이 굽는 쪽을 `v-{n}.mp4` → `cut{n}.mp4` 로 옮겼는데
#   읽는 쪽 여섯이 안 따라왔다. 그리고 **셋이 «실패»가 아니라 조용히 통과했다**:
#     · `check-clip-motion.py` 가 한 컷도 안 열고 «✅ 모든 컷이 살아 있는 창을 쓴다»
#     · `check-layer2.py` 가 «클립이 아직 없다»로 새서 표정 대조표 강제를 통째로 면제
#     · `check-storyboard.py` S38 이 상수 5.04 로 떨어짐 (다른 브랜치가 고쳤다)
#   재고가 안 터진 건 사람이 `cut*.mp4` 를 `v-*.mp4` 로 손으로 복사해 뒀기 때문이다.
#
# 🔴 이 테스트의 핵심은 «찾는가»가 아니라 **«못 찾았을 때 조용한가»** 다.
#   ①~③ 은 이름 해석, ④~⑦ 은 침묵 금지다. ⑦ 이 제일 중요하다 —
#   `v-` 를 다시 손으로 조립하는 코드가 들어오면 거기서 잡는다 (CLAUDE.md §9).
set -uo pipefail
cd "$(dirname "$0")/.."
ROOT="$PWD"
FAIL=0
TMP="$(mktemp -d "${TMPDIR:-/tmp}/lt-clippath-$$-XXXX")"; trap 'rm -rf "$TMP"' EXIT

command -v ffmpeg >/dev/null || { echo "❌ ffmpeg 이 없다 — 테스트를 돌릴 수 없습니다"; exit 1; }

t()  { if printf '%s' "$2" | grep -qE "$3"; then echo "  ✓ $1"
       else echo "  ✗ $1 — 기대 /$3/ · 받음:"; printf '%s\n' "$2" | sed 's/^/      /'; FAIL=1; fi; }
tn() { if printf '%s' "$2" | grep -qE "$3"; then echo "  ✗ $1 — 있으면 안 되는데 있음:"
            printf '%s\n' "$2" | sed 's/^/      /'; FAIL=1
       else echo "  ✓ $1"; fi; }

# 편 하나 굽기 — 컷 3개 · 클립 이름은 인자로 받는다
# make <폴더> <이름틀…>   예: make "$TMP/a" 'cut%s.mp4' 'v-%s.mp4'
make() {
  local d="$1"; shift
  rm -rf "$d"; mkdir -p "$d/clips" "$d/scenes" "$d/faces"
  python3 - "$d" <<'PY'
import json, os, sys
d = sys.argv[1]
cuts = [{"n": i, "kind": "scene", "sec": 2.0, "clipFrom": 0} for i in range(3)]
json.dump({"meta": {"title": "이름 시험"}, "cuts": cuts},
          open(os.path.join(d, "storyboard.json"), "w", encoding="utf-8"), ensure_ascii=False)
PY
  local n pat
  for n in 0 1 2; do
    ffmpeg -v error -y -f lavfi -i "color=c=navy:s=240x426:d=1" -frames:v 1 \
      "$d/scenes/cut$n.png" 2>/dev/null
    for pat in "$@"; do
      ffmpeg -v error -y -f lavfi -i "color=c=black:s=240x426:d=3:r=30" \
        -vf "drawbox=x='20+40*t':y=100:w=60:h=60:color=white:t=fill" \
        -an -c:v libx264 -pix_fmt yuv420p "$d/clips/$(printf "$pat" "$n")" 2>/dev/null
    done
  done
}

# layer2.md 를 «전부 ✅ · 근거 있음»으로 채운다 (대조표 강제만 남기려는 것)
fill_layer2() {
  python3 "$ROOT/scripts/check-layer2.py" "$1" --init >/dev/null 2>&1
  python3 - "$1/layer2.md" <<'PY'
import re, sys
p = sys.argv[1]; t = open(p, encoding="utf-8").read()
t = re.sub(r"\| (cut\d+) \|(?: \? \|){6}  \|",
           lambda m: f"| {m.group(1)} | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ | 눈썹이 내려가고 입이 벌어진다 |", t)
open(p, "w", encoding="utf-8").write(t)
PY
}

echo "① 이름 해석 순서 — cut{n}.mp4 → cut{n}.raw.mp4 → v-{n}.mp4"
make "$TMP/a" 'cut%s.mp4' 'cut%s.raw.mp4' 'v-%s.mp4'
OUT="$(python3 scripts/_clip_path.py "$TMP/a" --cut 1)"
t "셋 다 있으면 cut{n}.mp4" "$OUT" 'clips/cut1\.mp4$'
make "$TMP/b" 'cut%s.raw.mp4' 'v-%s.mp4'
OUT="$(python3 scripts/_clip_path.py "$TMP/b" --cut 1)"
t "cut{n}.mp4 가 없으면 cut{n}.raw.mp4" "$OUT" 'clips/cut1\.raw\.mp4$'
make "$TMP/c" 'v-%s.mp4'
OUT="$(python3 scripts/_clip_path.py "$TMP/c" --cut 1)"
t "재고 편(v- 뿐)도 읽는다" "$OUT" 'clips/v-1\.mp4$'

echo "② «없음»은 조용하지 않다"
make "$TMP/d"                    # 클립 0개
OUT="$(python3 scripts/_clip_path.py "$TMP/d" --cut 1 2>&1)"; RC=$?
t "없으면 exit≠0" "$RC" '^[1-9]'
t "찾은 이름을 말한다" "$OUT" 'cut1\.mp4.*cut1\.raw\.mp4.*v-1\.mp4'

echo "③ cut{n}.cut.mp4(무음 트랙 산출물)를 컷 n 으로 오인하지 않는다"
make "$TMP/e" 'cut%s.cut.mp4'
OUT="$(python3 scripts/_clip_path.py "$TMP/e" 2>&1)"; RC=$?
t "목록이 비고 exit≠0" "$RC" '^[1-9]'
tn "cut0 으로 안 잡힌다" "$OUT" '^0\s'

echo "④ check-clip-motion — cut{n}.mp4 만 있어도 **실제로 잰다**"
make "$TMP/f" 'cut%s.mp4'
OUT="$(python3 scripts/check-clip-motion.py "$TMP/f" 2>&1)"
t "컷마다 창을 재서 찍는다" "$OUT" '컷0.*창 .*초'
tn "«전부 통과» 를 그냥 안 찍는다" "$OUT" '모든 컷이 살아 있는 창'

echo "⑤ check-clip-motion — 한 컷도 못 재면 **실패**다 (거짓 초록 금지)"
make "$TMP/g"                    # 클립 0개
OUT="$(python3 scripts/check-clip-motion.py "$TMP/g" 2>&1)"; RC=$?
t "exit≠0" "$RC" '^[1-9]'
t "«한 컷도 못 돌렸다» 로 말한다" "$OUT" '한 컷도 못 돌렸다'
tn "✅ 를 안 찍는다" "$OUT" '✅ 클립 정지 검사 통과'

echo "⑥ check-layer2 — 클립이 있으면 표정 대조표를 **요구한다**"
make "$TMP/h" 'cut%s.mp4'; fill_layer2 "$TMP/h"
OUT="$(python3 scripts/check-layer2.py "$TMP/h" 2>&1)"; RC=$?
t "대조표 없으면 exit≠0" "$RC" '^[1-9]'
t "대조표를 요구한다" "$OUT" '표정 대조표가 없습니다'
tn "«클립이 아직 없다» 로 새지 않는다" "$OUT" '클립이 아직 없어'
#   그리고 face-sheet.sh 가 그 표를 **실제로 구울 수 있어야** 한다 — 못 구우면
#   위 요구는 사람이 통과할 수 없는 관문이 된다(2026-08-21 이 열어둔 그 순환).
./scripts/face-sheet.sh "$TMP/h" >/dev/null 2>&1
GOT="$(ls "$TMP/h"/faces/cut*.png 2>/dev/null | wc -l | tr -d ' ')"
t "face-sheet.sh 가 cut{n}.mp4 에서 대조표를 굽는다" "$GOT" '^3$'
OUT="$(python3 scripts/check-layer2.py "$TMP/h" 2>&1)"
t "대조표가 생기면 통과한다" "$OUT" '층 2 검수 완료'

echo "⑦ 🔴 클립 이름을 **직접 조립하는 코드가 없다** (갈리면 또 조용히 0건이다)"
# `_clip_path.py` 는 정의하는 자리이므로 뺀다. 나머지 스크립트에서 `clips/v-` 를
# 손으로 조립하면 그 스크립트만 재고에 갇힌다 — 그게 이 파일이 생긴 이유다.
#
# 🔴 **비대칭으로 본다.** 새 자리가 늘면 실패(그게 이 병의 재발이다), 알려진 자리가
#    없어지면 «지워라» 알림만 한다 — 줄어드는 건 좋은 소식인데 그걸로 남의 머지를
#    막으면 사람이 이 테스트를 끄게 된다.
# 아직 남은 자리 — **다른 브랜치 소관**이라 여기서 고치지 않는다 (CLAUDE.md §커밋 위생 3):
#   fit-to-voice.py      `feat/clip-duration-from-dialogue` Task 8 이 고치는 중
#   check-storyboard.py  같은 브랜치가 S38 을 이미 고쳤다 — 머지되면 이 목록에서 빠진다
#   smooth-clip.py       🔴 **일부러 안 옮겼다** — 고른 파일을 제자리에서 덮는 코드라
#                        `.raw` 를 받으면 원본을 뭉갠다 (_clip_path.py 머리말 참고)
KNOWN="scripts/fit-to-voice.py scripts/check-storyboard.py scripts/smooth-clip.py"
HITS="$(grep -rn 'clips/v-\|clips", *f"v-\|f"v-{[a-z]*}\.mp4"' scripts/*.py scripts/*.sh 2>/dev/null \
        | grep -v '^scripts/_clip_path' \
        | grep -vE '^[^:]+:[0-9]+: *#' || true)"
NEWHITS=""; while IFS= read -r line; do
  [ -n "$line" ] || continue
  f="${line%%:*}"
  case " $KNOWN " in *" $f "*) ;; *) NEWHITS="$NEWHITS$line
" ;; esac
done <<< "$HITS"
tn "새로 조립하는 곳이 없다" "$NEWHITS" '.'
for f in $KNOWN; do
  if ! printf '%s' "$HITS" | grep -q "^$f:"; then
    echo "  🔺 $f 는 이제 clips/v- 를 안 쓴다 — 위 KNOWN 에서 지워라"
  fi
done

[ "$FAIL" = 0 ] && echo "✅ _clip_path 검증 통과" || echo "❌ _clip_path 검증 실패"
exit "$FAIL"
