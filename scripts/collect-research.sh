#!/usr/bin/env bash
# Little Tale 마케팅 — 기술/방법론 리서치 수집 (YouTube Data API v3)
#
# collect-youtube.sh(주제 트렌드)·collect-shorts.sh(형식 트렌드)와 다른 목적:
#   "우리가 만들려는 시스템을 이미 만든 사람들"을 찾는다.
#   → 최근 60일이 아니라 **전 기간 조회수 상위**. 길이 제한 없음(튜토리얼은 길다).
#   → 한국어/영어 둘 다. 이 분야는 영어권이 훨씬 앞서 있다.
#
# 사용법:
#   ./scripts/collect-research.sh                       # 기본 세트(AI 영상 자동화)
#   ./scripts/collect-research.sh "n8n faceless video"  # 특정 키워드
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; cd "$ROOT"
OUTDIR="data/research"; mkdir -p "$OUTDIR"

KEY="${YOUTUBE_API_KEY:-}"
[ -z "$KEY" ] && [ -f .env ] && KEY="$(grep -E '^YOUTUBE_API_KEY=' .env | head -1 | cut -d= -f2- | tr -d '"'"'"' \r')"
[ -n "$KEY" ] || { echo "❌ YOUTUBE_API_KEY 없음 (docs/AUTOMATION.md)"; exit 1; }

DEFAULT=(
  "AI faceless video automation"
  "n8n automate youtube shorts"
  "AI video generation workflow"
  "faceless channel automation tutorial"
  "AI 숏폼 자동화"
  "AI 영상 자동 생성"
  "instagram reels automation AI"
  "remotion programmatic video"
)
if [ $# -gt 0 ]; then QUERIES=("$@"); else QUERIES=("${DEFAULT[@]}"); fi
DATE="$(date +%F)"

for Q in "${QUERIES[@]}"; do
  SLUG="$(echo "$Q" | tr ' ' '-' | tr -cd '[:alnum:]가-힣-')"
  OUT="$OUTDIR/$DATE-$SLUG.json"
  echo "▶ 리서치 수집: $Q"

  S="$(curl -sG "https://www.googleapis.com/youtube/v3/search" \
    --data-urlencode "key=$KEY" --data-urlencode "q=$Q" \
    --data-urlencode "part=snippet" --data-urlencode "type=video" \
    --data-urlencode "order=viewCount" --data-urlencode "maxResults=25")"

  if echo "$S" | grep -q '"error"'; then
    echo "  ⚠️  $(echo "$S" | jq -r '.error.message' | head -1)"; continue
  fi
  IDS="$(echo "$S" | jq -r '[.items[].id.videoId] | join(",")')"
  [ -z "$IDS" ] && { echo "  결과 없음"; continue; }

  ST="$(curl -sG "https://www.googleapis.com/youtube/v3/videos" \
    --data-urlencode "key=$KEY" --data-urlencode "id=$IDS" \
    --data-urlencode "part=snippet,statistics,contentDetails")"

  # 설명 앞부분까지 담는다 — 어떤 툴 스택을 쓰는지가 대개 설명란에 적혀 있다
  echo "$ST" | jq --arg q "$Q" --arg d "$DATE" '
    def secs: (capture("PT((?<h>\\d+)H)?((?<m>\\d+)M)?((?<s>\\d+)S)?")
      | ((.h//"0"|tonumber)*3600) + ((.m//"0"|tonumber)*60) + (.s//"0"|tonumber));
    { query:$q, collected:$d,
      videos: [ .items[]
        | { title: .snippet.title, channel: .snippet.channelTitle,
            published: .snippet.publishedAt[0:10],
            url: ("https://youtube.com/watch?v=" + .id),
            seconds: (.contentDetails.duration | secs),
            views: (.statistics.viewCount // "0" | tonumber),
            comments: (.statistics.commentCount // "0" | tonumber),
            desc: (.snippet.description[0:600]) } ]
        | sort_by(-.views) }' > "$OUT"

  N="$(jq '.videos | length' "$OUT")"
  echo "  ✅ ${N}개 → $OUT"
  jq -r '.videos[0] | "     최고: \(.views)회 · \(.seconds/60|floor)분 · \(.title[0:44])"' "$OUT"
done

echo
echo "완료. 다음: \"리서치 분석해줘\" → data/research/*.json 을 읽고 스택·패턴 정리"
