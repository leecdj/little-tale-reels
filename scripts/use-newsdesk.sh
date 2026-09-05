#!/usr/bin/env bash
# 뉴스데스크 그림을 **은행에서 꺼내 쓴다** — 편마다 새로 만들지 않는다 (2026-09-04 · ADR-0265).
#
# 왜: F4(인용편)는 무대가 **하나**다 — 밀리가 앵커석에 앉아 말한다. 컷이 열 개여도
#     바뀌는 건 표정과 뒤 스크린뿐인데, 편마다 열 장을 새로 구우면 편당 $X 가
#     매번 나가고 화풍도 편마다 미묘하게 갈린다. `use-cta.sh` 가 CTA 에 대해 푼 문제와
#     **같은 문제**다 — 같은 방식으로 푼다.
#
# 사용법: ./scripts/use-newsdesk.sh output/drafts/{슬러그}
#         컷마다 `emotion` 을 보고 그에 맞는 은행 그림을 scenes/cut{n}.png 로 꺼낸다.
#         인용 컷(`quote`)은 남의 영상이라 건너뛴다.
#
# 🔴 은행은 **화풍으로 갈린다** — `desk-{감정}-{화풍}.png`. use-cta.sh 가 겪은 사고와
#    같은 자리다: 3D 편에 평면 2D 그림이 조용히 섞여 나가도 게이트가 안 잡는다.
#    없으면 **딴 화풍으로 떨어지지 않고 멈춘다.**
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; cd "$ROOT"
DIR="${1:?편 폴더 경로가 필요합니다}"
SB="$DIR/storyboard.json"
[ -f "$SB" ] || { echo "❌ 대본이 없다: $SB" >&2; exit 1; }

CAST="$(python3 -c "import json,sys
print((json.load(open(sys.argv[1],encoding='utf-8')).get('meta') or {}).get('cast') or '3d')" "$SB")"

# 🔴 **참조 시트를 이름으로 박지 않는다.** 다른 세션이 3D 턴어라운드 시트를 만들고 있고
#    (2026-09-04 교신), 그게 오면 굽는 쪽은 **그걸** 써야 한다. 여기에 `3d/milli.png` 를
#    문자열로 박아 두면 시트가 바뀐 날 이 안내문만 조용히 낡는다 — 그리고 낡은 안내문은
#    「없는 가드」보다 나쁘다(사람이 그대로 복사해 굽는다).
#    👉 있는 것 중 **가장 구체적인 것**을 고른다. 턴어라운드가 오면 자동으로 그쪽을 가리킨다.
SHEET=""
for CAND in "brand/assets/character/3d/milli-turnaround.png" \
            "brand/assets/character/3d/milli-sheet.png" \
            "brand/assets/character/3d/milli.png"; do
  [ -f "$CAND" ] && { SHEET="$CAND"; break; }
done
[ -n "$SHEET" ] || { echo "❌ 밀리 3D 참조 시트를 못 찾겠다 — brand/assets/character/3d/ 를 확인해라" >&2; exit 1; }

mkdir -p "$DIR/scenes"
MISSING=""; TOOK=0
while IFS=$'\t' read -r N EMO; do
  [ -n "$N" ] || continue
  SRC="brand/assets/newsdesk/desk-$EMO-$CAST.png"
  if [ ! -f "$SRC" ]; then
    MISSING="$MISSING $EMO"
    continue
  fi
  cp "$SRC" "$DIR/scenes/cut$N.png"
  TOOK=$((TOOK + 1))
done < <(python3 -c "
import json,sys
sb=json.load(open(sys.argv[1],encoding='utf-8'))
for c in sb.get('cuts') or []:
    if c.get('quote') or c.get('rcard'): continue
    print('%s\t%s' % (c.get('n'), c.get('emotion') or ''))
" "$SB")

if [ -n "$MISSING" ]; then
  echo "❌ 은행에 없는 감정이 있다 ($CAST):$(echo "$MISSING" | tr ' ' '\n' | sort -u | tr '\n' ' ')"
  echo "   → 그 감정만 **한 번** 만들고 은행에 등록해라:"
  for E in $(echo "$MISSING" | tr ' ' '\n' | sort -u); do
    [ -n "$E" ] || continue
    P="brand/assets/newsdesk/desk-$E-$CAST.prompt.txt"
    echo "     ./scripts/gen-scene.sh brand/assets/newsdesk/desk-$E-$CAST.png \"\$(cat $P)\" $SHEET 9:16"
  done
  echo "   🔴 한 번 등록하면 다음 편부터 이 그림값은 0 이다."
  echo "   ⓘ 참조 시트: $SHEET"
  exit 1
fi

# 🔴 «은행에서 꺼냈다»를 파일로 남긴다 — use-cta.sh 의 `.cta-src` 와 같은 장치다.
#    남기지 않으면 「이 편 그림이 은행 것인가 새로 구운 것인가」를 아무도 못 가른다.
printf 'newsdesk\t%s\t%s\n' "$CAST" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" > "$DIR/scenes/.desk-src"
echo "✅ 은행에서 $TOOK 장 꺼냈다 (화풍 $CAST) — 생성 0장 · \$0"
