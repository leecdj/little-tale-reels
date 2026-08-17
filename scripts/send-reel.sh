#!/usr/bin/env bash
# 릴스 인계 — 텔레그램으로 **복붙 단위로 쪼개** 보낸다 (2026-08-18 신설).
#
# 왜 생겼나 (사용자 지시):
#   `telegram-notify.sh` 는 카드뉴스 전용이다(`slide-*.png` 이 없으면 죽는다). 릴스는 매번
#   손으로 curl 을 쳤고, 캡션·첫 댓글·음원을 한 덩어리로 보내서 **폰에서 복붙이 불편**했다.
#   🔴 «내가 바로 복붙 가능하도록 편하게 구분해서» — 그래서 **한 메시지 = 한 복붙 단위**다.
#   라벨과 내용을 다른 메시지로 보낸다. 라벨이 붙어 있으면 그것까지 복사된다.
#
# 보내는 것:
#   ① reel.mp4 (영상)          ② cover.png (썸네일 · 영상 초입에도 들어간다)
#   ③ caption.txt              ④ comment.txt (첫 댓글 — 질문 + 해시태그)
#   ⑤ 음원 후보 5줄            ⑥ 음원 한정 조건 (절대룰 7 — 트렌드는 확인 못 한다)
#
# 사용법: ./scripts/send-reel.sh output/drafts/{슬러그}
# 필요:   .env 의 TELEGRAM_BOT_TOKEN · TELEGRAM_CHAT_ID
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; cd "$ROOT"
[ -f .env ] && set -a && . ./.env && set +a
DIR="${1:?폴더 경로가 필요합니다}"
TOKEN="${TELEGRAM_BOT_TOKEN:-}"; CHAT="${TELEGRAM_CHAT_ID:-}"
[ -n "$TOKEN" ] && [ -n "$CHAT" ] || { echo "❌ 텔레그램 설정 없음 (.env · docs/PHONE-APPROVAL.md)"; exit 1; }
API="https://api.telegram.org/bot$TOKEN"

[ -f "$DIR/reel.mp4" ] || { echo "❌ reel.mp4 없음: $DIR — 합성을 먼저 돌려라"; exit 1; }

say() { curl -s -F chat_id="$CHAT" --form-string text="$1" "$API/sendMessage" -o /dev/null -w "%{http_code} "; }
LEN="$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$DIR/reel.mp4" | cut -d. -f1)"

echo "▶ 텔레그램 인계 · $(basename "$DIR") · ${LEN}초"
curl -s -F chat_id="$CHAT" -F video=@"$DIR/reel.mp4" -F supports_streaming=true \
     -F caption="🎬 $(basename "$DIR") · ${LEN}초" "$API/sendVideo" -o /dev/null -w "%{http_code} "
[ -f "$DIR/cover.png" ] && curl -s -F chat_id="$CHAT" -F photo=@"$DIR/cover.png" \
     -F caption="썸네일 — 영상 초입에도 들어갑니다" "$API/sendPhoto" -o /dev/null -w "%{http_code} "

# 🔴 라벨과 내용을 **다른 메시지**로. 붙어 있으면 라벨까지 복사된다.
[ -f "$DIR/caption.txt" ] && { say "1️⃣ 캡션 — 아래 메시지를 그대로 복사"; say "$(cat "$DIR/caption.txt")"; }
[ -f "$DIR/comment.txt" ] && { say "2️⃣ 첫 댓글 — 게시 직후 본인이 단다"; say "$(cat "$DIR/comment.txt")"; }
say "3️⃣ 음원 후보 (CapCut 오디오 검색어)"
say "$(printf 'warm lo-fi piano\ngentle ukulele storytime\nsoft indie folk fingerpicking\nmusic box lullaby\nambient warm pad')"
# 🔴 절대룰 7 — 트렌드 음원 순위는 우리가 확인할 수 없다(인스타 열람 차단 · K10).
say "⚠️ 음원은 «편의 무드에 맞는 검색어»입니다. 지금 뭐가 뜨는지는 확인 못 했습니다 — CapCut 인기순으로 훑어 고르세요."
say "👤 남은 것: CapCut 손질 + 음원 → 인스타 게시 → data/log.jsonl 에 edited: as-is | capcut"
echo; echo "✅ 인계 완료 — 폰에서 메시지 단위로 복붙하면 됩니다"
