#!/usr/bin/env bash
# 카드뉴스 인계 — 텔레그램으로 **복붙 단위로 쪼개** 보낸다 (2026-08-18 신설).
#
# 왜 생겼나 (사용자 지시 — 릴스와 같은 요구):
#   `telegram-notify.sh` 는 **승인 게이트**다(PNG + 승인/보류 버튼). 승인한 뒤 «실제로
#   게시하는» 단계에서 필요한 건 다르다 — 캡션·첫 댓글·해시태그·대체 텍스트를 폰에서
#   하나씩 복사해야 한다. 한 덩어리로 오면 복붙이 불편하다.
#   🔴 **한 메시지 = 한 복붙 단위.** 라벨과 내용을 다른 메시지로 보낸다 —
#   붙어 있으면 라벨까지 복사된다. (`send-reel.sh` 와 같은 규약)
#
# 릴스와 다른 점 두 가지:
#   · 음원이 **안 입혀져 있다.** 캐러셀은 인스타 앱에서 고른다 — 그리고 계정 유형에 따라
#     그 곡이 안 뜰 수 있어 **사람이 앱에서 확인**한다(ACCOUNTS.md · 절대룰 7).
#   · 해시태그의 권위가 `reach.json` 이다(릴스는 make-caption.py 상수). ADR-0014.
#
# 사용법: ./scripts/send-cardnews.sh output/drafts/{슬러그}
# 필요:   .env 의 TELEGRAM_BOT_TOKEN · TELEGRAM_CHAT_ID
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; cd "$ROOT"
[ -f .env ] && set -a && . ./.env && set +a

DIR="${1:?폴더 경로가 필요합니다}"
[ -d "$DIR" ] || { echo "❌ 폴더 없음: $DIR"; exit 2; }
TOKEN="${TELEGRAM_BOT_TOKEN:-}"; CHAT="${TELEGRAM_CHAT_ID:-}"
[ -z "$TOKEN" ] || [ -z "$CHAT" ] && { echo "❌ TELEGRAM_BOT_TOKEN·TELEGRAM_CHAT_ID 없음 (.env)"; exit 1; }
API="https://api.telegram.org/bot$TOKEN"

say() { curl -s -F chat_id="$CHAT" --form-string text="$1" "$API/sendMessage" -o /dev/null -w "%{http_code} "; }

SLUG="$(basename "${DIR%/}")"
SHOTS=("$DIR"/slide-*.png)
[ -e "${SHOTS[0]}" ] || { echo "❌ slide-*.png 이 없습니다: $DIR"; exit 1; }

# 🔴 게이트를 통과한 것만 인계한다. 여기서 막지 않으면 «검수 실패한 편»이 폰까지 가고,
#    폰에서는 그게 통과본인지 아닌지 안 보인다.
python3 scripts/check-slides.py "$DIR" --quiet || { echo "❌ 텍스트 검수 실패 — 인계 중단"; exit 1; }
python3 scripts/check-render.py "$DIR" >/dev/null 2>&1 || { echo "❌ 픽셀 검수 실패 — 인계 중단"; exit 1; }

# ① 슬라이드 — 앨범 하나로 보낸다. 피드에서 보이는 순서 그대로 넘겨보게.
#    sendMediaGroup 은 한 번에 10장까지다. 카드뉴스는 7~9장이라 한 번에 들어간다.
MEDIA="["; ARGS=(); i=0
for f in "${SHOTS[@]}"; do
  [ $i -gt 0 ] && MEDIA="$MEDIA,"
  CAP=""; [ $i -eq 0 ] && CAP=",\"caption\":\"🗂 $SLUG · ${#SHOTS[@]}장\""
  MEDIA="$MEDIA{\"type\":\"photo\",\"media\":\"attach://p$i\"$CAP}"
  ARGS+=(-F "p$i=@$f"); i=$((i+1))
done
MEDIA="$MEDIA]"
curl -s -F chat_id="$CHAT" -F media="$MEDIA" "${ARGS[@]}" "$API/sendMediaGroup" -o /dev/null -w "%{http_code} "

# ② 캡션 — 라벨과 내용을 다른 메시지로
[ -f "$DIR/caption.txt" ] && { say "1️⃣ 캡션 — 아래 메시지를 그대로 복사"; say "$(cat "$DIR/caption.txt")"; }

# ③ 첫 댓글 — 토론형(R7)은 **우리 답**이 여기 있다 (ADR-0022 조항 4).
#    정보형 편에는 comment.txt 가 없다 — 그때는 해시태그만 첫 댓글로 간다.
if [ -f "$DIR/comment.txt" ]; then
  say "2️⃣ 첫 댓글 — 게시 직후 본인이 답니다 (토론형은 **우리 답**이 여기 있습니다)"
  # 해시태그 줄은 빼고 보낸다 — ④ 로 따로 간다. 섞여 있으면 답만 복사할 때 방해가 된다.
  say "$(grep -v '^[[:space:]]*#' "$DIR/comment.txt" | sed '/^[[:space:]]*$/d')"
fi

# ④ 해시태그 — 권위는 reach.json 하나다 (ADR-0014 · 3~5개, K16 이 10개 믹스를 기각)
if [ -f "$DIR/reach.json" ]; then
  say "3️⃣ 해시태그 — 첫 댓글 맨 아래에 붙이세요"
  say "$(python3 -c "import json;print(json.load(open('$DIR/reach.json',encoding='utf-8')).get('first_comment',''))")"
  # ⑤ 대체 텍스트 — 게시 화면의 «고급 설정 › 대체 텍스트» 칸. 안 넣으면 규칙 18 이 헛돈다.
  say "4️⃣ 대체 텍스트 — 게시 화면 «고급 설정 › 대체 텍스트» 에 넣으세요"
  say "$(python3 -c "import json;print(json.load(open('$DIR/reach.json',encoding='utf-8')).get('alt',''))")"
fi

# ⑥ 음원 — 🔴 릴스와 정반대다. 캐러셀은 **앱에서 고른다.**
if [ -f "$DIR/meta.json" ]; then
  MUSIC="$(python3 -c "import json;print(json.load(open('$DIR/meta.json',encoding='utf-8')).get('music',''))")"
  [ -n "$MUSIC" ] && say "$(printf '5️⃣ 음원 — 인스타 앱에서 직접 고르세요 (캐러셀은 음원이 안 입혀져 있습니다)\n\n후보: %s\n\n🔴 계정 유형에 따라 이 곡이 안 뜰 수 있습니다. 안 뜨면 같은 결의 다른 연주곡으로 — 무가사 · 60~80 BPM · 시작 3초가 조용한 곡' "$MUSIC")"
fi

# ⑦ 게시 순서 — 기계가 못 하는 것만. 근거는 docs/WORKFLOW.md 「게시 체크리스트」
#    (SCORECARD 가 그 절을 층 1 배선으로 인정한다 — 항목을 지우면 규칙이 미배선으로 떨어진다).
say "$(printf '✅ 게시 순서 — 위에서부터 그대로\n\n1. 슬라이드를 **받은 순서 그대로** 캐러셀로 올린다\n2. 캡션 붙여넣기 (1️⃣)\n3. 대체 텍스트 넣기 (4️⃣ · 고급 설정)\n4. 음원 고르기 (5️⃣ · 앱에서)\n5. 게시\n6. 게시 직후 **첫 댓글**: 2️⃣ + 3️⃣ 해시태그\n7. 24시간 안에 달린 댓글에 **밀리 말투로** 답한다 (T10)\n8. 가장 좋은 **독자 댓글 하나를 고정** (우리 CTA 말고 · T10)\n9. 24시간 뒤 likes·sends 를 data/insights/ 에 기록 (T2)')"

echo; echo "✅ 인계 완료 — 폰에서 메시지 단위로 복붙하면 됩니다"
