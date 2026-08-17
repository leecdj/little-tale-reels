#!/usr/bin/env bash
# Little Tale 마케팅 — 텔레그램으로 초안 전송 (폰에서 승인)
#
# 사용법: ./scripts/telegram-notify.sh output/drafts/2026-08-03-지어낸이야기
#
# .env 필요: TELEGRAM_BOT_TOKEN, TELEGRAM_CHAT_ID  (발급은 docs/PHONE-APPROVAL.md)
#         ./scripts/telegram-notify.sh --text "메시지"   # 초안 없이 상태만 알림
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
[ -f "$ROOT/.env" ] && set -a && . "$ROOT/.env" && set +a

TOKEN="${TELEGRAM_BOT_TOKEN:-}"; CHAT="${TELEGRAM_CHAT_ID:-}"
if [ -z "$TOKEN" ] || [ -z "$CHAT" ]; then
  echo "❌ 텔레그램 설정 없음 (.env 의 TELEGRAM_BOT_TOKEN · TELEGRAM_CHAT_ID)"
  echo "   발급 절차: docs/PHONE-APPROVAL.md"
  exit 2
fi

API="https://api.telegram.org/bot$TOKEN"

# --text "메시지" — 초안 없이 «파이프라인 상태»만 폰으로 보낸다.
# 🔴 왜 생겼나 (2026-08-18): 맥 화면 알림(osascript)은 몇 초 뒤 사라지고 로그는 아무도
#    안 읽는다. 그래서 daily-run.sh 의 create 가 «생성 건너뜀»으로 7일을 멈춰 있었는데
#    아무도 몰랐다. 파이프라인이 섰다는 걸 알릴 통로가 폰밖에 없다.
if [ "${1:-}" = "--text" ]; then
  # 🔴 응답의 ok 를 본다. `curl -s` 는 HTTP 400 에도 0 을 돌려주므로 결과를 안 보면
  #    텔레그램이 거절해도 「보냈다」가 참이 된다 — 알림 통로가 조용히 끊긴 채로
  #    파이프라인은 정상으로 보인다. 오늘 고친 사고(조용한 멈춤)와 정확히 같은 형태다.
  RES="$(curl -s -X POST "$API/sendMessage" \
    --data-urlencode "chat_id=$CHAT" \
    --data-urlencode "text=${2:?--text 에는 보낼 메시지가 필요합니다}")"
  if [ "$(printf '%s' "$RES" | jq -r '.ok // false' 2>/dev/null)" != "true" ]; then
    echo "❌ 텔레그램 전송 실패: $(printf '%s' "$RES" | jq -r '.description // .' 2>/dev/null | head -1)"
    exit 1
  fi
  exit 0
fi

DIR="${1:?초안 폴더 경로가 필요합니다}"
SLUG="$(basename "$DIR")"

# 슬라이드 8장을 앨범으로 전송 (bash 3.2 호환)
FILES=()
while IFS= read -r f; do FILES+=("$f"); done < <(ls "$DIR"/slide-*.png 2>/dev/null | sort -V | head -10)
[ "${#FILES[@]}" -gt 0 ] || { echo "❌ slide-*.png 없음"; exit 1; }

# sendMediaGroup을 두 번 보낸다 — 목적이 다르다.
#   ① photo  : 텔레그램이 재압축한다. 폰에서 8장을 훑어보고 판단하는 용도.
#   ② document: 무압축 원본. 폰에 저장해서 그대로 인스타에 올리는 용도.
# 카드뉴스는 글자가 많아 압축 손상이 눈에 띈다. 미리보기용과 업로드용을 나눈 이유다.
send_group () {   # $1 = photo | document
  local kind="$1" media="[" i=0
  local attach=()
  for f in "${FILES[@]}"; do
    [ $i -gt 0 ] && media="$media,"
    media="$media{\"type\":\"$kind\",\"media\":\"attach://f$i\"}"
    attach+=(-F "f$i=@$f")
    i=$((i+1))
  done
  media="$media]"
  curl -s -X POST "$API/sendMediaGroup" \
    -F "chat_id=$CHAT" -F "media=$media" "${attach[@]}" >/dev/null
}

send_group photo
send_group document

# 텍스트는 **두 개**를 따로 보낸다 — 폰에서 각각 길게 눌러 통째로 복사해야 한다.
#   ① caption.txt : 인스타 캡션 (그대로 붙여넣는다)
#   ② music.txt   : 캐러셀 음원 추천 (2026-08-07 신설 — 소리도 브랜드다, ACCOUNTS.md)
# parse_mode 없이 평문으로 보낸다(_ * ` 같은 문자가 서식으로 먹히면 글자가 사라진다).
send_text () {  # send_text <파일> <없을 때 문구>
  local body
  body="$(cat "$1" 2>/dev/null || true)"
  [ -n "$body" ] || body="$2"
  curl -s -X POST "$API/sendMessage" \
    -d "chat_id=$CHAT" --data-urlencode "text=$body" >/dev/null
}
send_text "$DIR/caption.txt" '(캡션 없음)'
send_text "$DIR/music.txt"   '(음원 추천 없음 — make-cardnews Phase 4-7)'

# reach.json(도달 패키지, make-cardnews Phase 4-6) 의 첫 댓글·대체 텍스트도 보낸다 —
# 게시는 사람이 폰에서 하므로, 게시 직후 첫 댓글로 달 해시태그와 접근성 대체 텍스트를
# 그 자리에서 복붙할 수 있어야 한다. jq 가 없거나 파일이 없으면 조용히 건너뛴다.
REACH_FILE="$DIR/reach.json"
if [ -f "$REACH_FILE" ]; then
  FIRST_COMMENT="$(jq -r '.first_comment // ""' "$REACH_FILE" 2>/dev/null)"
  ALT_TEXT="$(jq -r '.alt // ""' "$REACH_FILE" 2>/dev/null)"
  if [ -n "$FIRST_COMMENT" ] || [ -n "$ALT_TEXT" ]; then
    REACH_TEXT="📌 게시 직후 첫 댓글로 달기
$FIRST_COMMENT

🖼 대체 텍스트(고급 설정 > 접근성 라벨)
$ALT_TEXT"
    curl -s -X POST "$API/sendMessage" \
      -d "chat_id=$CHAT" --data-urlencode "text=$REACH_TEXT" >/dev/null
  fi
else
  echo "⚠️  reach.json 없음 — 첫 댓글·대체 텍스트 안내 생략 (make-cardnews Phase 4-6)"
fi

# 승인 버튼
TEXT="📮 *새 카드뉴스 초안*
\`$SLUG\` · ${#FILES[@]}장
↑ 위 파일 8장이 무압축 원본, 그 위 캡션은 길게 눌러 복사하세요."

KEYBOARD="{\"inline_keyboard\":[[
  {\"text\":\"✅ 승인\",\"callback_data\":\"approve:$SLUG\"},
  {\"text\":\"🗑 보류\",\"callback_data\":\"hold:$SLUG\"}
]]}"

curl -s -X POST "$API/sendMessage" \
  -d "chat_id=$CHAT" \
  --data-urlencode "text=$TEXT" \
  -d "parse_mode=Markdown" \
  --data-urlencode "reply_markup=$KEYBOARD" >/dev/null

echo "✅ 텔레그램 전송 완료: $SLUG (미리보기 + 원본 + 캡션 + 버튼)"
