#!/bin/bash
# ⏸ 보류 — 인스타 계정 미개설. scripts/ 로 옮기기 전에 아래 3개를 먼저 해결할 것:
#   1) 프로페셔널 계정 + 페이스북 페이지 연결 + Content Publishing 검수 통과
#   2) .env 에 IG_ACCESS_TOKEN / IG_USER_ID
#   3) .claude/settings.json 의 deny "Bash(curl:*//graph.facebook.com*)" 해제 여부 판단
#      (오발행 방지 장치다 — 성과 조회만 허용하는 좁은 allow 를 먼저 검토할 것)
# collect-insights.sh — 자사 인스타 성과 수집 (P1 수집. Instagram Graph API)
#
# 해결하는 것 (SYSTEM-MAP ①-4·§3): 이론 11개가 전부 미검증인 이유 = 자사 성과
# 데이터가 0이라서. 계정 개설 + API 검수 통과 즉시 이 스크립트를 cron에 넣으면
# 게시물별 도달·저장·공유가 매일 쌓인다 → SWIPE-FILE "승격된 규칙" 칸이 비로소 찬다.
#
# ⏳ 상태: 계정 미개설이라 실호출 미검증. 스키마는 Graph API v23 기준으로 작성.
# [확인 필요] metric 이름은 API 버전에 따라 바뀐다(impressions는 v22+에서 폐기).
#   첫 실행에서 오류가 나면 산출 JSON의 error 항목에 담긴 메시지대로
#   상단 METRICS_* 두 줄만 고치면 된다.
#
# 준비: 인스타 프로페셔널 계정 + 페이스북 페이지 연결 + 액세스 토큰
#   export IG_ACCESS_TOKEN=...  IG_USER_ID=...   (Content Publishing 검수와 동일 앱)
#
# 사용:  bash collect-insights.sh            # 최근 25개 게시물 + 계정 스냅샷
# 산출:  data/insights/{오늘}.json
set -euo pipefail

TOKEN="${IG_ACCESS_TOKEN:-}"; USER_ID="${IG_USER_ID:-}"
API="https://graph.facebook.com/v23.0"
OUT_DIR="data/insights"; LIMIT=25

# [확인 필요] 게시물 유형별 metric — 오류 시 이 두 줄만 조정
METRICS_FEED="reach,saved,likes,comments,shares,total_interactions"
METRICS_REELS="reach,saved,likes,comments,shares,total_interactions,ig_reels_avg_watch_time"

[[ -n "$TOKEN" && -n "$USER_ID" ]] || { echo "IG_ACCESS_TOKEN / IG_USER_ID 필요 (계정 개설 후 사용)" >&2; exit 1; }
TODAY="$(date +%Y-%m-%d)"
mkdir -p "$OUT_DIR"
OUT="$OUT_DIR/$TODAY.json"

# 1) 계정 스냅샷 (팔로워 수 시계열의 원천)
account="$(curl -sS --max-time 30 -G "$API/$USER_ID" \
  --data-urlencode "fields=followers_count,media_count" \
  --data-urlencode "access_token=$TOKEN")"

# 2) 최근 게시물 목록
media_list="$(curl -sS --max-time 30 -G "$API/$USER_ID/media" \
  --data-urlencode "fields=id,caption,media_type,media_product_type,timestamp,permalink" \
  --data-urlencode "limit=$LIMIT" \
  --data-urlencode "access_token=$TOKEN")"

# 3) 게시물별 인사이트 (유형별 metric 분기, 실패해도 error를 남기고 계속)
media_rows="[]"
while IFS= read -r m; do
  id="$(jq -r '.id' <<<"$m")"
  ptype="$(jq -r '.media_product_type // "FEED"' <<<"$m")"
  metrics="$METRICS_FEED"; [[ "$ptype" == "REELS" ]] && metrics="$METRICS_REELS"
  ins="$(curl -sS --max-time 30 -G "$API/$id/insights" \
    --data-urlencode "metric=$metrics" \
    --data-urlencode "access_token=$TOKEN")" || ins='{"error":"request failed"}'
  row="$(jq -n --argjson m "$m" --argjson ins "$ins" '
    $m + { insights: (
      if $ins.data then ($ins.data | map({(.name): .values[0].value}) | add)
      else {error: ($ins.error.message // $ins.error // "unknown")} end ) }')"
  media_rows="$(jq --argjson r "$row" '. + [$r]' <<<"$media_rows")"
  sleep 0.3
done < <(jq -c '.data[]?' <<<"$media_list")

jq -n --arg d "$TODAY" --argjson acc "$account" --argjson media "$media_rows" \
  '{snap_date:$d, account:$acc, media:$media}' > "$OUT"

echo "저장: $OUT (게시물 $(jq '.media|length' "$OUT")건)"
echo "다음: trend-scout가 이 JSON을 읽어 SWIPE-FILE 성과 로그를 채운다."
echo "      insights에 error가 있으면 상단 METRICS_* 를 오류 메시지대로 조정."
