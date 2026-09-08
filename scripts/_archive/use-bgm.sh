#!/usr/bin/env bash
# 브랜드 곡을 **은행에서 꺼내 쓴다** — 편마다 새로 만들지 않는다 (2026-08-18 사용자 주문).
#
# 왜: 편마다 `gen-bgm.py` 로 새로 뽑으면 ①곡이 매번 미묘하게 달라 «같은 계정»으로 안 들리고
#     ②반대로 무드가 겹치면 **같은 곡이 계속** 깔려 피드가 한 편처럼 들린다.
#     CTA 그림과 같은 문제라 같은 해법을 쓴다 — **은행 + 돌려쓰기**.
#
# 은행: brand/audio/{warm,tense,bright,hush,playful}.mp3 (각 45초)
#   warm    안심으로 끝나는 편        tense   갈등이 서는 편
#   bright  발견·기쁨 편              hush    잠자리·밤 편
#   playful 장난·놀이 편
#
# 사용법: ./scripts/use-bgm.sh output/drafts/{슬러그}          # storyboard 의 meta.bgm 을 본다
#         ./scripts/use-bgm.sh output/drafts/{슬러그} hush     # 곡을 직접 지정
#
# 길이는 편에 맞춰 자르고 끝을 1.5초 페이드아웃한다. 편이 45초를 넘으면 곡을 이어 붙인다.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; cd "$ROOT"
DIR="${1:?폴더 경로가 필요합니다}"
SRC_JSON="$DIR/storyboard.json"
[ -f "$SRC_JSON" ] || { echo "❌ storyboard.json 없음: $SRC_JSON"; exit 1; }

M="${2:-$(python3 -c "
import json,sys
d=json.load(open(sys.argv[1],encoding='utf-8'))
print((d.get('meta') or {}).get('bgm') or '')" "$SRC_JSON")}"
[ -n "$M" ] || { echo "❌ meta.bgm 이 없다 — 대본에 곡을 적거나 인자로 넘겨라 (warm|tense|bright|hush|playful)"; exit 1; }

SRC="brand/audio/$M.mp3"
[ -f "$SRC" ] || { echo "❌ 은행에 «$M» 곡이 없다: $SRC"; echo "   → 만들어 등록해라: python3 scripts/gen-bgm.py $SRC --sec 45 --mood $M"; exit 1; }

# 편 길이 — 컷 + 착지 + CTA + 커버. compose-reel 이 쓰는 값과 같은 식이다.
SEC="$(python3 -c "
import json,sys
d=json.load(open(sys.argv[1],encoding='utf-8')); m=d['meta']
s=sum(c.get('sec',0) for c in d['cuts'])+ (d.get('cta') or {}).get('sec',0)
s+= float(m.get('landSec') or 0) + float(m.get('coverSec') or 0)
print(round(s+1.0,2))" "$SRC_JSON")"

ffmpeg -v error -y -stream_loop -1 -i "$SRC" -t "$SEC" \
  -af "afade=t=out:st=$(python3 -c "print(max(0,$SEC-1.5))"):d=1.5" -b:a 192k "$DIR/bgm.mp3"
echo "✅ «$M» 을 은행에서 꺼내 썼다 · ${SEC}초 · 생성 0곡 (\$0)"
echo "   👤 합성: ./scripts/compose-reel-v2.sh $DIR && ./scripts/prepend-cover.sh $DIR"
