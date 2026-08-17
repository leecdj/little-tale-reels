#!/usr/bin/env bash
# Little Tale 마케팅 — 유튜브 쇼츠 트렌드 수집 (릴스 리서치용)
#
# 왜 별도인가: 카드뉴스는 "주제"만 있으면 되지만 릴스는 **형식**(훅·리듬·자막)도 배워야 한다.
#   60초 이하 짧은 영상만 걸러 조회수순으로 뽑는다.
#   ⚠️ 제목·설명으로는 형식을 알 수 없다 → 상위 몇 개는 사람이 직접 보고 피드백해야 한다.
#      (유튜브 영상 다운로드는 ToS 위반이라 자동 분석은 하지 않는다)
#
# 사용법:
#   ./scripts/collect-shorts.sh                  # 기본 키워드
#   ./scripts/collect-shorts.sh "아이 훈육"       # 특정 키워드
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; cd "$ROOT"
OUTDIR="data/shorts"; mkdir -p "$OUTDIR"

KEY="${YOUTUBE_API_KEY:-}"
if [ -z "$KEY" ] && [ -f .env ]; then
  # grep 이 못 찾으면 종료코드 1 → set -e + pipefail 아래에서 스크립트가 조용히 죽는다.
  # || true 로 받아야 아래 안내 메시지까지 도달한다 (2026-08-06 실측: 출력 0줄·종료코드 1).
  KEY="$(grep -E '^YOUTUBE_API_KEY=' .env | head -1 | cut -d= -f2- | tr -d '"'"'"' \r' || true)"
fi
[ -n "$KEY" ] || { echo "❌ YOUTUBE_API_KEY 없음 (docs/AUTOMATION.md)"; exit 1; }

# 🔴 광의어를 넣지 않는다. "엄마 공감"이 그 실패였다 (2026-08-07): 검색 상위가
#    성인 자녀의 부모 그리움 영상으로 채워져 4~8세 육아와 무관한 댓글 N건이
#    쌓였다. 부모가 **고민을 적게 만드는** 구체적 상황어로 고른다.
DEFAULT=( "육아 꿀팁" "아이 훈육" "그림책 추천" "유아 발달"
          "말 안 듣는 아이" "아이 거짓말" "유치원 적응" )
if [ $# -gt 0 ]; then QUERIES=("$@"); else QUERIES=("${DEFAULT[@]}"); fi

DATE="$(date +%F)"
AFTER="$(date -u -v-60d +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || date -u -d '60 days ago' +%Y-%m-%dT%H:%M:%SZ)"

for Q in "${QUERIES[@]}"; do
  SLUG="$(echo "$Q" | tr ' ' '-')"
  OUT="$OUTDIR/$DATE-$SLUG.json"
  echo "▶ 쇼츠 수집: $Q"

  # videoDuration=short → 4분 미만. 실제 60초 이하는 아래에서 다시 거른다.
  S="$(curl -sG "https://www.googleapis.com/youtube/v3/search" \
    --data-urlencode "key=$KEY" --data-urlencode "q=$Q" \
    --data-urlencode "part=snippet" --data-urlencode "type=video" \
    --data-urlencode "videoDuration=short" --data-urlencode "order=viewCount" \
    --data-urlencode "publishedAfter=$AFTER" \
    --data-urlencode "relevanceLanguage=ko" --data-urlencode "regionCode=KR" \
    --data-urlencode "maxResults=25")"

  if echo "$S" | grep -q '"error"'; then
    echo "  ⚠️  $(echo "$S" | jq -r '.error.message' | head -1)"; continue
  fi
  IDS="$(echo "$S" | jq -r '[.items[].id.videoId] | join(",")')"
  [ -z "$IDS" ] && { echo "  결과 없음"; continue; }

  ST="$(curl -sG "https://www.googleapis.com/youtube/v3/videos" \
    --data-urlencode "key=$KEY" --data-urlencode "id=$IDS" \
    --data-urlencode "part=snippet,statistics,contentDetails")"

  # ISO8601 duration → 초. 60초 이하만 남긴다(진짜 쇼츠).
  echo "$ST" | jq --arg q "$Q" --arg d "$DATE" '
    def secs: (capture("PT((?<h>\\d+)H)?((?<m>\\d+)M)?((?<s>\\d+)S)?")
      | ((.h//"0"|tonumber)*3600) + ((.m//"0"|tonumber)*60) + (.s//"0"|tonumber));
    { query:$q, collected:$d,
      shorts: [ .items[]
        | { title: .snippet.title, channel: .snippet.channelTitle,
            url: ("https://youtube.com/shorts/" + .id),
            seconds: (.contentDetails.duration | secs),
            views: (.statistics.viewCount // "0" | tonumber),
            comments: (.statistics.commentCount // "0" | tonumber) }
        | select(.seconds <= 60) ]
        | sort_by(-.views) }' > "$OUT"

  N="$(jq '.shorts | length' "$OUT")"
  if [ "$N" -gt 0 ]; then
    echo "  ✅ ${N}개 → $OUT"
    jq -r '.shorts[0] | "     최고: \(.views)회 · \(.seconds)초 · \(.title[0:38])"' "$OUT"
  else
    echo "  60초 이하 결과 없음"
  fi
done

cat <<'EOF'

완료. 다음 단계:
  1) "쇼츠 분석해줘" → 조회수·길이 패턴을 정리해 SWIPE-FILE에 축적
  2) 상위 몇 개는 직접 보시고 **훅 구조·컷 리듬·자막 스타일**을 알려주세요
     (제목만으론 형식을 알 수 없습니다. 본 것을 말해주시면 규칙으로 굳힙니다)
EOF
