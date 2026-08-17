#!/usr/bin/env bash
# Little Tale 마케팅 — 텔레그램 버튼 응답 처리 (승인/보류)
#
# 폰에서 [✅ 승인] 누르면 drafts → approved 로 이동한다.
# cron이 5분마다 실행한다 (setup-cron.sh install).
#
# .env 필요: TELEGRAM_BOT_TOKEN, TELEGRAM_CHAT_ID
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
[ -f .env ] && set -a && . .env && set +a

TOKEN="${TELEGRAM_BOT_TOKEN:-}"; CHAT="${TELEGRAM_CHAT_ID:-}"
[ -n "$TOKEN" ] || exit 0          # 미설정이면 조용히 종료(cron 소음 방지)
API="https://api.telegram.org/bot$TOKEN"
OFFSET_FILE=".telegram-offset"
OFFSET="$(cat "$OFFSET_FILE" 2>/dev/null || echo 0)"

RES="$(curl -s "$API/getUpdates?offset=$OFFSET&timeout=5")"
COUNT="$(printf '%s' "$RES" | jq '.result | length')"
[ "$COUNT" -gt 0 ] || exit 0

# 각 업데이트 처리
for i in $(seq 0 $((COUNT-1))); do
  UPD="$(printf '%s' "$RES" | jq ".result[$i]")"
  # ⚠️ 변수명을 UID로 쓰면 안 된다 — 셸의 읽기 전용 변수라 set -e 에서 즉시 죽는다
  UPD_ID="$(printf '%s' "$UPD" | jq -r '.update_id')"
  echo $((UPD_ID+1)) > "$OFFSET_FILE"

  DATA="$(printf '%s' "$UPD" | jq -r '.callback_query.data // empty')"
  [ -n "$DATA" ] || continue
  CBID="$(printf '%s' "$UPD" | jq -r '.callback_query.id')"
  FROM="$(printf '%s' "$UPD" | jq -r '.callback_query.message.chat.id')"
  # 본인 채팅에서 온 것만 처리 (타인 조작 차단)
  [ "$FROM" = "$CHAT" ] || { curl -s -X POST "$API/answerCallbackQuery" -d "callback_query_id=$CBID" -d "text=권한 없음" >/dev/null; continue; }

  ACTION="${DATA%%:*}"; SLUG="${DATA#*:}"
  SRC="output/drafts/$SLUG"

  case "$ACTION" in
    approve)
      if [ -d "$SRC" ]; then
        mv "$SRC" "output/approved/$SLUG"
        MSG="✅ 승인됨 · $SLUG — 오늘 21시에 게시 예약"
      else
        MSG="⚠️ 이미 처리된 초안이에요 · $SLUG"
      fi
      ;;
    hold)
      if [ -d "$SRC" ]; then
        mkdir -p output/held && mv "$SRC" "output/held/$SLUG"
        MSG="🗑 보류됨 · $SLUG"
      else
        MSG="⚠️ 이미 처리된 초안이에요 · $SLUG"
      fi
      ;;
    *) MSG="알 수 없는 동작";;
  esac

  curl -s -X POST "$API/answerCallbackQuery" -d "callback_query_id=$CBID" --data-urlencode "text=$MSG" >/dev/null
  curl -s -X POST "$API/sendMessage" -d "chat_id=$CHAT" --data-urlencode "text=$MSG" >/dev/null
  echo "$MSG"
done
