#!/usr/bin/env bash
# Little Tale 마케팅 — 텔레그램으로 초안 전송 (폰에서 승인)
#
# 사용법: ./scripts/telegram-notify.sh output/drafts/2026-08-03-지어낸이야기
#
# .env 필요: TELEGRAM_BOT_TOKEN, TELEGRAM_CHAT_ID  (발급은 docs/PHONE-APPROVAL.md)
set -euo pipefail
DIR="${1:?초안 폴더 경로가 필요합니다}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
[ -f "$ROOT/.env" ] && set -a && . "$ROOT/.env" && set +a

TOKEN="${TELEGRAM_BOT_TOKEN:-}"; CHAT="${TELEGRAM_CHAT_ID:-}"
if [ -z "$TOKEN" ] || [ -z "$CHAT" ]; then
  echo "❌ 텔레그램 설정 없음 (.env 의 TELEGRAM_BOT_TOKEN · TELEGRAM_CHAT_ID)"
  echo "   발급 절차: docs/PHONE-APPROVAL.md"
  exit 2
fi

API="https://api.telegram.org/bot$TOKEN"
SLUG="$(basename "$DIR")"

# 슬라이드 8장을 앨범으로 전송 (bash 3.2 호환)
FILES=()
while IFS= read -r f; do FILES+=("$f"); done < <(ls "$DIR"/slide-*.png 2>/dev/null | sort -V | head -10)
[ "${#FILES[@]}" -gt 0 ] || { echo "❌ slide-*.png 없음"; exit 1; }

# sendMediaGroup: media JSON + 파일 첨부
MEDIA="["; i=0; ATTACH=()
for f in "${FILES[@]}"; do
  [ $i -gt 0 ] && MEDIA="$MEDIA,"
  MEDIA="$MEDIA{\"type\":\"photo\",\"media\":\"attach://p$i\"}"
  ATTACH+=(-F "p$i=@$f")
  i=$((i+1))
done
MEDIA="$MEDIA]"

curl -s -X POST "$API/sendMediaGroup" -F "chat_id=$CHAT" -F "media=$MEDIA" "${ATTACH[@]}" >/dev/null

# 캡션 + 승인 버튼
CAPTION="$(head -c 700 "$DIR/caption.txt" 2>/dev/null || echo '(캡션 없음)')"
TEXT="📮 *새 카드뉴스 초안*
\`$SLUG\` · ${#FILES[@]}장

$CAPTION"

KEYBOARD="{\"inline_keyboard\":[[
  {\"text\":\"✅ 승인\",\"callback_data\":\"approve:$SLUG\"},
  {\"text\":\"🗑 보류\",\"callback_data\":\"hold:$SLUG\"}
]]}"

curl -s -X POST "$API/sendMessage" \
  -d "chat_id=$CHAT" \
  --data-urlencode "text=$TEXT" \
  -d "parse_mode=Markdown" \
  --data-urlencode "reply_markup=$KEYBOARD" >/dev/null

echo "✅ 텔레그램 전송 완료: $SLUG"
