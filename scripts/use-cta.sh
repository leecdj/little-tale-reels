#!/usr/bin/env bash
# CTA 그림을 **은행에서 꺼내 쓴다** — 편마다 새로 만들지 않는다 (2026-08-18 비용 최적화).
#
# 왜: CTA 는 변형 R1~R4 로 **문구가 고정**인데(ADR-0009) 그림만 편마다 새로 뽑고 있었다.
#     편당 1~4장($X)이 매번 나갔고, 화풍도 편마다 미묘하게 갈렸다.
#     한 번 만들어 재사용하면 **비용 0 + 브랜드 일관성**이 같이 온다.
#
# 사용법: ./scripts/use-cta.sh output/drafts/{슬러그}      # storyboard 의 cta.variant 를 본다
#         ./scripts/use-cta.sh {슬러그} R3                 # 변형을 직접 지정
# 은행에 없으면 «만들어서 등록하라»고 알린다 — 그때 한 번만 태운다.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; cd "$ROOT"
DIR="${1:?폴더 경로가 필요합니다}"
V="${2:-$(python3 -c "import json,sys;print((json.load(open(sys.argv[1]+'/storyboard.json',encoding='utf-8')).get('cta') or {}).get('variant') or '')" "$DIR")}"
[ -n "$V" ] || { echo "❌ cta.variant 가 없다 — 대본을 먼저 채워라"; exit 1; }
# 🔴 **은행은 화풍으로도 갈린다** (2026-08-27 · 사용자 「cta에서 우리가 3d로 만들었으니까
#    그 화풍으로 그려야지. 항상 3d면 그 화풍에 알맞게 만들어야 해」 / 「3d사진으로 해야지
#    동일한 화풍으로」 — 두 세션이 같은 날 같은 지적을 받았다).
#    실측 사고: `meta.cast:"3d"` 편인데 CTA 만 은행의 **평면 2D** 가 나갔다. 본문 열 컷이
#    3D 인데 마지막 2.5초만 그림책 삽화라 «다른 계정»으로 읽힌다. **아무 게이트도 안
#    잡았다** — 은행이 변형(R1~R5)으로만 갈려 있고 화풍 축이 없었다.
# 👉 파일 이름에 화풍을 **전부 명시**한다: `R{n}-3d.png` · `R{n}-paint.png` · `R{n}-2d.png`.
#    🔴 접미사 없는 `R{n}.png` 는 **2d 옛 이름**으로만 받는다 — 새 화풍이 생길 때마다
#    «기본이 뭐였지»를 다시 묻지 않으려면 이름이 스스로 말해야 한다(세션 합의 2026-08-27).
#    없으면 **조용히 딴 화풍으로 떨어지지 않고 멈춘다** — 조용한 폴백이 이 사고의 형태였다.
CAST="$(python3 -c "import json,sys
try: print((json.load(open(sys.argv[1]+'/storyboard.json',encoding='utf-8')).get('meta') or {}).get('cast') or '3d')
except Exception: print('3d')" "$DIR")"
SRC="brand/assets/cta/$V-$CAST.png"
# 2d 는 접미사 없는 옛 이름도 받는다 (재고 은행 파일)
[ -f "$SRC" ] || { [ "$CAST" = "2d" ] && SRC="brand/assets/cta/$V.png"; }
if [ ! -f "$SRC" ]; then
  echo "❌ 은행에 $V 의 $CAST 그림이 없다: $SRC"
  echo "   → 이번 한 번만 만들고 은행에 등록해라 (참조는 화풍에 맞는 시트로):"
  if [ "$CAST" = "2d" ]; then
    echo "     ./scripts/gen-scene.sh $DIR/scenes/cta.png \"<장면>\" brand/assets/character/milli-cut.png,brand/assets/character/mom-cut.png 9:16"
  else
    echo "     ./scripts/gen-scene.sh $DIR/scenes/cta.png \"<장면>\" brand/assets/character/3d/milli.png,brand/assets/character/3d/mom.png 9:16"
  fi
  echo "     cp $DIR/scenes/cta.png $SRC"
  echo "     cp <프롬프트> ${SRC%.png}.prompt.txt      # 다음 사람이 같은 화풍으로 다시 만들 수 있게"
  exit 1
fi
mkdir -p "$DIR/scenes"; cp "$SRC" "$DIR/scenes/cta.png"
# 🔴 «어느 화풍을 꺼냈나»를 파일로 남긴다 — 읽는 쪽은 ship-check ①-4 다 (CLAUDE.md §9 파일 계약)
printf '%s\t%s\n' "$CAST" "$SRC" > "$DIR/scenes/.cta-src"
echo "✅ CTA $V($CAST 화풍) 을 은행에서 꺼내 썼다 (생성 0장 · \$0) → $SRC"
