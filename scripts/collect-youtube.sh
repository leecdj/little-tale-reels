#!/usr/bin/env bash
# Little Tale 마케팅 — YouTube 트렌드 자동 수집 (공식 Data API v3)
#
# 육아/아동/교육 키워드로 최근 인기 영상을 조회수·좋아요·댓글수와 함께 수집한다.
# 결과: data/youtube/YYYY-MM-DD-{키워드}.json  (trend-scout가 읽는다)
#
# 사용법:
#   ./scripts/collect-youtube.sh                    # 기본 키워드 세트 전부
#   ./scripts/collect-youtube.sh "그림책 읽어주기"    # 특정 키워드
#
# 키: 환경변수 YOUTUBE_API_KEY  또는  .env 의 YOUTUBE_API_KEY
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUTDIR="$ROOT/data/youtube"
mkdir -p "$OUTDIR"

KEY="${YOUTUBE_API_KEY:-}"
if [ -z "$KEY" ] && [ -f "$ROOT/.env" ]; then
  # grep 이 못 찾으면 종료코드 1 → set -e + pipefail 아래에서 스크립트가 조용히 죽는다.
  # || true 로 받아야 아래 안내 메시지까지 도달한다 (2026-08-06 실측: 출력 0줄·종료코드 1).
  KEY="$(grep -E '^YOUTUBE_API_KEY=' "$ROOT/.env" | head -1 | cut -d= -f2- | tr -d '"'"'"' \r' || true)"
fi
if [ -z "$KEY" ]; then
  cat <<'EOF'
❌ YOUTUBE_API_KEY가 없습니다. 발급 방법 (약 3분, 무료):

1. https://console.cloud.google.com/ 접속 → 프로젝트 선택(또는 새로 만들기)
2. "API 및 서비스" → "라이브러리" → "YouTube Data API v3" 검색 → 사용 설정
3. "사용자 인증 정보" → "사용자 인증 정보 만들기" → "API 키" → 복사
4. 이 프로젝트 루트에 .env 파일을 만들고 아래 한 줄 추가:
     YOUTUBE_API_KEY=붙여넣은_키

무료 할당량 하루 10,000 유닛 — 이 스크립트 1회 실행이 약 100~200 유닛.
EOF
  exit 1
fi

# 4~8세 부모 타겟 기본 키워드 (docs/TOPICS.md 기둥과 매칭)
DEFAULT_QUERIES=(
  "그림책 읽어주기"      # P3 읽기
  "아이 상상력 놀이"     # P1 상상
  "유아 떼쓰기 훈육"     # P2 정서
  "5세 6세 발달"         # P4 말·어휘
  "초등 입학 준비"       # P5 학교준비
)
if [ $# -gt 0 ]; then QUERIES=("$@"); else QUERIES=("${DEFAULT_QUERIES[@]}"); fi

DATE="$(date +%F)"
# 최근 90일 내 영상만 (오래된 히트작은 트렌드가 아님)
PUBLISHED_AFTER="$(date -u -v-90d +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || date -u -d '90 days ago' +%Y-%m-%dT%H:%M:%SZ)"

for Q in "${QUERIES[@]}"; do
  SLUG="$(echo "$Q" | tr ' ' '-')"
  OUT="$OUTDIR/$DATE-$SLUG.json"
  echo "▶ 수집: $Q"

  # 1) 조회수 순으로 후보 영상 ID 수집
  SEARCH="$(curl -sG "https://www.googleapis.com/youtube/v3/search" \
    --data-urlencode "key=$KEY" \
    --data-urlencode "q=$Q" \
    --data-urlencode "part=snippet" \
    --data-urlencode "type=video" \
    --data-urlencode "order=viewCount" \
    --data-urlencode "publishedAfter=$PUBLISHED_AFTER" \
    --data-urlencode "relevanceLanguage=ko" \
    --data-urlencode "regionCode=KR" \
    --data-urlencode "maxResults=15")"

  if echo "$SEARCH" | grep -q '"error"'; then
    echo "  ⚠️  API 오류:"; echo "$SEARCH" | jq -r '.error.message' 2>/dev/null | head -2
    continue
  fi

  IDS="$(echo "$SEARCH" | jq -r '[.items[].id.videoId] | join(",")')"
  [ -z "$IDS" ] && { echo "  결과 없음"; continue; }

  # 2) 실제 지표(조회수·좋아요·댓글수) 조회
  STATS="$(curl -sG "https://www.googleapis.com/youtube/v3/videos" \
    --data-urlencode "key=$KEY" \
    --data-urlencode "id=$IDS" \
    --data-urlencode "part=snippet,statistics")"

  echo "$STATS" | jq --arg q "$Q" --arg d "$DATE" '{
    query: $q, collected: $d,
    videos: [ .items[] | {
      title: .snippet.title,
      channel: .snippet.channelTitle,
      published: .snippet.publishedAt,
      url: ("https://youtu.be/" + .id),
      views: (.statistics.viewCount // "0" | tonumber),
      likes: (.statistics.likeCount // "0" | tonumber),
      comments: (.statistics.commentCount // "0" | tonumber),
      description: (.snippet.description | .[0:300])
    } ] | sort_by(-.views)
  }' > "$OUT"

  N="$(jq '.videos | length' "$OUT")"
  TOP="$(jq -r '.videos[0] | "\(.views)회 · \(.title[0:40])"' "$OUT")"
  # ⚠️ ${N}개 — 중괄호 필수. macOS bash 3.2 는 "$N개" 를 변수명 `N개` 로 읽어
  #    set -u 아래에서 unbound variable 로 죽는다 (2026-08-08 실측: 첫 키워드에서 중단).
  echo "  ✅ ${N}개 → $OUT"
  echo "     최고: $TOP"
done

echo
echo "완료. 이제 채팅에 \"유튜브 트렌드 분석해줘\" 라고 하면 trend-scout가 분석합니다."
