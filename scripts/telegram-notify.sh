#!/usr/bin/env bash
# Little Tale 마케팅 — 텔레그램으로 초안 전송 (폰에서 승인 + 폰에서 게시)
#
# 사용법: ./scripts/telegram-notify.sh output/drafts/2026-08-18-그림만보는아이
#         ./scripts/telegram-notify.sh --dry-run output/drafts/...   # 안 보내고 화면에만
#         ./scripts/telegram-notify.sh --text "메시지"               # 초안 없이 상태만 알림
#
# .env 필요: TELEGRAM_BOT_TOKEN, TELEGRAM_CHAT_ID  (발급은 docs/PHONE-APPROVAL.md)
#
# ── 설계 원칙 (2026-08-18 개정 · 사용자 확정) ─────────────────────────────
#
# 🔴 **메시지 하나 = 복사 단위 하나.** 폰에서 게시하는 사람은 각 덩어리를 «길게 눌러
#    통째로» 복사해 인스타의 서로 다른 칸에 넣는다. 두 덩어리를 한 메시지에 묶으면
#    그 순간 손으로 잘라내야 한다. 개정 전에는 «첫 댓글 + 대체 텍스트»가 한 메시지였다.
#
# 🔴 **채팅(맥)이 아니라 텔레그램에 완제품이 다 있어야 한다.** 게시에 필요한 것 중
#    하나라도 맥에만 있으면 폰만으로 게시가 끝나지 않는다. 그래서 캡션·첫 댓글·
#    대체 텍스트·음원을 전부 보낸다.
#
# 🔴 **같은 파일을 두 번 보내지 않는다** (2026-08-18 사용자 확정). 개정 전에는
#    photo(압축·훑어보기)와 document(무압축·업로드용)를 둘 다 보냈다. 실사용에서
#    «화질이 비슷해» 두 벌이 필요 없었다. 남긴 쪽은 **document** 다 — 사진으로 받은
#    건 인스타에 올릴 때 재압축이 한 번 더 얹히지만, 문서로 받은 건 원본 그대로
#    올라간다. 훑어보기는 문서 썸네일로도 된다.
#
# 🔴 **복사할 본문은 코드블록으로 감싼다.** 텔레그램 모바일에서 코드블록은 «탭 한 번»에
#    통째로 복사된다. 그래서 라벨과 본문을 한 메시지에 두고도 복사 단위가 안 섞인다.
#    parse_mode 가 거절당하면 평문으로 자동 재전송한다(아래 send_block).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
[ -f "$ROOT/.env" ] && set -a && . "$ROOT/.env" && set +a

DRY=0
if [ "${1:-}" = "--dry-run" ]; then DRY=1; shift; fi

TOKEN="${TELEGRAM_BOT_TOKEN:-}"; CHAT="${TELEGRAM_CHAT_ID:-}"
if [ "$DRY" = "0" ] && { [ -z "$TOKEN" ] || [ -z "$CHAT" ]; }; then
  echo "❌ 텔레그램 설정 없음 (.env 의 TELEGRAM_BOT_TOKEN · TELEGRAM_CHAT_ID)"
  echo "   발급 절차: docs/PHONE-APPROVAL.md"
  exit 2
fi

API="https://api.telegram.org/bot$TOKEN"

# 🔴 응답의 ok 를 본다. `curl -s` 는 HTTP 400 에도 0 을 돌려주므로 결과를 안 보면
#    텔레그램이 거절해도 「보냈다」가 참이 된다 — 알림 통로가 조용히 끊긴 채로
#    파이프라인은 정상으로 보인다 (2026-08-18 «조용한 멈춤» 사고와 같은 형태).
api_ok () { [ "$(printf '%s' "$1" | jq -r '.ok // false' 2>/dev/null)" = "true" ]; }

send_plain () {  # send_plain <본문>
  if [ "$DRY" = "1" ]; then printf '\n──── 평문 ────\n%s\n' "$1"; return 0; fi
  local res
  res="$(curl -s -X POST "$API/sendMessage" \
    -d "chat_id=$CHAT" --data-urlencode "text=$1")"
  api_ok "$res" || { echo "❌ 전송 실패: $(printf '%s' "$res" | jq -r '.description // .' 2>/dev/null | head -1)"; return 1; }
}

# --text "메시지" — 초안 없이 «파이프라인 상태»만 폰으로 보낸다.
# 🔴 왜 생겼나 (2026-08-18): 맥 화면 알림(osascript)은 몇 초 뒤 사라지고 로그는 아무도
#    안 읽는다. 그래서 daily-run.sh 의 create 가 «생성 건너뜀»으로 7일을 멈춰 있었는데
#    아무도 몰랐다. 파이프라인이 섰다는 걸 알릴 통로가 폰밖에 없다.
if [ "${1:-}" = "--text" ]; then
  send_plain "${2:?--text 에는 보낼 메시지가 필요합니다}"
  exit 0
fi

DIR="${1:?초안 폴더 경로가 필요합니다}"
SLUG="$(basename "$DIR")"

# ── 복사 블록 한 개 = 메시지 한 개 ────────────────────────────────────
# 라벨(설명)과 본문(복사할 것)을 한 메시지에 두되, 본문만 코드블록에 넣어
# 탭 한 번에 그것만 복사되게 한다. 본문이 비면 아예 안 보낸다 — 빈 껍데기
# 메시지가 오면 «뭘 붙여넣어야 하지»에서 멈춘다.
send_block () {  # send_block <라벨> <본문> [꼬리말]
  local label="$1" body="$2" tail="${3:-}" text res
  [ -n "$body" ] || { echo "⚠️  건너뜀(본문 없음): $label"; return 0; }
  # 백틱은 코드블록을 깨뜨린다. 우리 카피엔 없지만, 있으면 조용히 글자가 사라지므로 바꾼다.
  body="$(printf '%s' "$body" | tr '`' "'")"
  text="$label
\`\`\`
$body
\`\`\`"
  [ -n "$tail" ] && text="$text
$tail"
  if [ "$DRY" = "1" ]; then printf '\n──── %s ────\n%s\n' "$label" "$body"; [ -n "$tail" ] && printf '(%s)\n' "$tail"; return 0; fi
  res="$(curl -s -X POST "$API/sendMessage" \
    -d "chat_id=$CHAT" -d "parse_mode=Markdown" --data-urlencode "text=$text")"
  if api_ok "$res"; then return 0; fi
  # 서식이 거절당하면 평문으로 되돌린다 — 안 가는 것보다 낫다.
  echo "⚠️  코드블록 거절됨 → 평문 재전송: $label"
  send_plain "$label
$body${tail:+
$tail}"
}

# ── ⓪ 슬라이드 (무압축 원본, 한 번만) ─────────────────────────────────
FILES=()
while IFS= read -r f; do FILES+=("$f"); done < <(ls "$DIR"/slide-*.png 2>/dev/null | sort -V | head -10)
[ "${#FILES[@]}" -gt 0 ] || { echo "❌ slide-*.png 없음"; exit 1; }

if [ "$DRY" = "1" ]; then
  echo "──── 슬라이드 ────"; printf '  %s\n' "${FILES[@]}"
else
  MEDIA="[" ; ATTACH=() ; I=0
  for f in "${FILES[@]}"; do
    [ $I -gt 0 ] && MEDIA="$MEDIA,"
    if [ $I -eq 0 ]; then
      MEDIA="$MEDIA{\"type\":\"document\",\"media\":\"attach://f$I\",\"caption\":\"📮 $SLUG · ${#FILES[@]}장 (무압축 원본 — 저장해서 그대로 올려요)\"}"
    else
      MEDIA="$MEDIA{\"type\":\"document\",\"media\":\"attach://f$I\"}"
    fi
    ATTACH+=(-F "f$I=@$f"); I=$((I+1))
  done
  MEDIA="$MEDIA]"
  RES="$(curl -s -X POST "$API/sendMediaGroup" -F "chat_id=$CHAT" -F "media=$MEDIA" "${ATTACH[@]}")"
  api_ok "$RES" || { echo "❌ 슬라이드 전송 실패: $(printf '%s' "$RES" | jq -r '.description // .' 2>/dev/null | head -1)"; exit 1; }
fi

# ── ①~④ 복사 블록 넷 ────────────────────────────────────────────────
CAPTION="$(cat "$DIR/caption.txt" 2>/dev/null || true)"

# 첫 댓글의 권위는 comment.txt 다 (make-cardnews Phase 4-6-2 · ADR-0026 — 우리 답 +
# 투표 선택지 + 해시태그가 들어간 «붙여넣기용 완제품»).
# 🔴 개정 전에는 reach.json 의 first_comment 를 보냈는데 그건 **해시태그 줄뿐**이라,
#    우리 답과 투표가 폰에 영영 안 갔다. comment.txt 가 없을 때만 그쪽으로 물러선다.
COMMENT="$(cat "$DIR/comment.txt" 2>/dev/null || true)"
ALT=""; MUSIC=""
[ -f "$DIR/reach.json" ] && {
  ALT="$(jq -r '.alt // ""' "$DIR/reach.json" 2>/dev/null || true)"
  [ -n "$COMMENT" ] || COMMENT="$(jq -r '.first_comment // ""' "$DIR/reach.json" 2>/dev/null || true)"
}

# 음원의 권위는 meta.json 의 music 이다 (make-cardnews Phase 4-7).
# 🔴 개정 전에는 music.txt 를 읽었는데 그 파일을 쓰는 편이 없어서 매번
#    「(음원 추천 없음)」이 갔다. 지금 규격은 meta.json 이고, music.txt 는 있으면 쓴다.
[ -f "$DIR/meta.json" ] && MUSIC="$(jq -r '.music // ""' "$DIR/meta.json" 2>/dev/null || true)"
[ -n "$MUSIC" ] || MUSIC="$(cat "$DIR/music.txt" 2>/dev/null || true)"

send_block "① 캡션 — 인스타 본문에 붙여넣어요" "$CAPTION"
send_block "② 첫 댓글 — 게시하자마자 달아요 (해시태그까지 완제품)" "$COMMENT" \
  "달고 나서 그 댓글에 투표 ①②를 붙여요 (ADR-0026)"
send_block "③ 대체 텍스트 — 고급 설정 > 접근성 > 대체 텍스트" "$ALT"
send_block "④ 음원 — 오디오에서 검색해 붙여요" "$MUSIC" \
  "라이브러리에 안 뜨면 같은 결(무가사·느린 템포·조용한 시작)의 다른 연주곡으로 바꿔요"

# ── ⑤ 승인 버튼 + 순서 ───────────────────────────────────────────────
RECIPE=""; PALETTE=""
[ -f "$DIR/meta.json" ] && {
  RECIPE="$(jq -r '.recipe // ""' "$DIR/meta.json" 2>/dev/null || true)"
  PALETTE="$(jq -r '.palette // ""' "$DIR/meta.json" 2>/dev/null || true)"
}

TEXT="📮 새 카드뉴스 초안
$SLUG · ${#FILES[@]}장${RECIPE:+ · $RECIPE}${PALETTE:+ · $PALETTE}

올리는 순서
1. 위 8장 저장 → 인스타 새 게시물
2. ① 캡션 붙여넣기
3. ④ 음원 검색해서 붙이기
4. ③ 대체 텍스트 (고급 설정)
5. 게시 → 바로 ② 첫 댓글 달기 → 투표 붙이기

게시 24시간 안에
· 댓글에 밀리 말투로 답하기
· 독자 댓글 하나 고정 (우리 CTA 말고)
· likes·sends 를 data/insights 에 적기"

if [ "$DRY" = "1" ]; then
  printf '\n──── 버튼 메시지 ────\n%s\n\n[✅ 승인] [🗑 보류]\n' "$TEXT"
else
  KEYBOARD="{\"inline_keyboard\":[[
    {\"text\":\"✅ 승인\",\"callback_data\":\"approve:$SLUG\"},
    {\"text\":\"🗑 보류\",\"callback_data\":\"hold:$SLUG\"}
  ]]}"
  RES="$(curl -s -X POST "$API/sendMessage" \
    -d "chat_id=$CHAT" --data-urlencode "text=$TEXT" \
    --data-urlencode "reply_markup=$KEYBOARD")"
  api_ok "$RES" || { echo "❌ 버튼 전송 실패: $(printf '%s' "$RES" | jq -r '.description // .' 2>/dev/null | head -1)"; exit 1; }
fi

echo "✅ 텔레그램 전송 완료: $SLUG — 슬라이드 ${#FILES[@]}장 + 복사 블록 4개(캡션·첫 댓글·대체 텍스트·음원) + 승인 버튼"
