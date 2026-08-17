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
SRC="brand/assets/cta/$V.png"
if [ ! -f "$SRC" ]; then
  echo "❌ 은행에 $V 그림이 없다: $SRC"
  echo "   → 이번 한 번만 만들고 은행에 등록해라:"
  echo "     ./scripts/gen-scene.sh $DIR/scenes/cta.png \"<장면>\" brand/assets/character/milli-cut.png 9:16"
  echo "     cp $DIR/scenes/cta.png $SRC"
  exit 1
fi
mkdir -p "$DIR/scenes"; cp "$SRC" "$DIR/scenes/cta.png"
echo "✅ CTA $V 을 은행에서 꺼내 썼다 (생성 0장 · \$0)"
