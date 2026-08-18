#!/usr/bin/env bash
# 텔레그램 인계 — 카드뉴스·릴스 **하나의 규격** (ADR-0029 · 설계 스펙 §7)
#
# 무엇을 대신하나 (넷을 하나로):
#   telegram-notify.sh · telegram-poll.sh · send-cardnews.sh · send-reel.sh
#
# 🔴 왜 합쳤나 (2026-08-18 사용자 지시 — 「뭐가 옳고 뭘 승인해야 되는지 헷갈린다」):
#   스크립트가 넷이라 **같은 번호가 다른 걸 가리켰다.** 3️⃣ 이 한쪽에선 대체 텍스트,
#   다른 쪽에선 해시태그였다. 4️⃣ 도 음원과 대체 텍스트로 갈렸다. 해시태그의 권위는
#   셋(comment.txt · reach.json · make-caption.py 상수)이었다.
#   스크립트를 안 합치면 규격을 문서로 맞춰도 같은 병이 재발한다.
#
# 🔴 **승인/보류 버튼이 없다.** 승인은 이제 챗에서 끝난다 (ADR-0029). 폰에 오는 것은
#   전부 «이미 확정된 것»이고, 여기서 할 일은 판단이 아니라 **집행**이다.
#
# 🔴 **번호는 고정이다.** 릴스에 3️⃣·4️⃣ 가 없어도 번호를 당기지 않는다 —
#   「1번은 언제나 캡션」이 몸에 붙는 것이 목적이다.
#
#   0️⃣ 산출물   1️⃣ 캡션(해시태그 포함)   2️⃣ 첫 댓글   N️⃣ 대체 텍스트   4️⃣ 음원
#   카드뉴스 = 0~4 전부 · 릴스 = 0·1·2 (3·4 는 건너뛴다)
#
# 사용법:
#   ./scripts/send-telegram.sh <폴더> --stage queued  [--at <dueAt>]   # 적재 직후 «예약됨»
#   ./scripts/send-telegram.sh <폴더> --stage publish                  # 발행 시각 «지금»
#   ./scripts/send-telegram.sh <폴더> --stage queued --dry-run         # 안 보내고 화면에만
#   ./scripts/send-telegram.sh --text "메시지"                         # 파이프라인 상태만
#
# .env 필요: TELEGRAM_BOT_TOKEN · TELEGRAM_CHAT_ID (발급은 docs/PHONE-APPROVAL.md)
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; cd "$ROOT"
[ -f .env ] && set -a && . ./.env && set +a

TOKEN="${TELEGRAM_BOT_TOKEN:-}"; CHAT="${TELEGRAM_CHAT_ID:-}"
API="https://api.telegram.org/bot$TOKEN"

DIR=""; STAGE=""; AT=""; DRY=0; TEXTONLY=""
while [ $# -gt 0 ]; do
  case "$1" in
    --stage)   STAGE="${2:?--stage 에는 queued 또는 publish 가 필요합니다}"; shift 2 ;;
    --at)      AT="${2:?--at 에는 dueAt 이 필요합니다}"; shift 2 ;;
    --dry-run) DRY=1; shift ;;
    --text)    TEXTONLY="${2:?--text 에는 보낼 메시지가 필요합니다}"; shift 2 ;;
    -*)        echo "❌ 모르는 옵션: $1"; exit 1 ;;
    *)         DIR="$1"; shift ;;
  esac
done

if [ "$DRY" = "0" ] && { [ -z "$TOKEN" ] || [ -z "$CHAT" ]; }; then
  echo "❌ 텔레그램 설정 없음 (.env 의 TELEGRAM_BOT_TOKEN · TELEGRAM_CHAT_ID)"
  echo "   발급 절차: docs/PHONE-APPROVAL.md"
  exit 2
fi

# 🔴 응답의 ok 를 본다. `curl -s` 는 HTTP 400 에도 종료코드 0 을 준다 — 결과를 안 보면
#    텔레그램이 거절해도 「보냈다」가 참이 되고, 알림 통로가 조용히 끊긴 채 파이프라인은
#    정상으로 보인다 (2026-08-18 «조용한 멈춤» 사고와 같은 형태).
api_ok () { [ "$(printf '%s' "$1" | jq -r '.ok // false' 2>/dev/null)" = "true" ]; }

send_plain () {  # send_plain <본문>
  if [ "$DRY" = "1" ]; then printf '\n──── 평문 ────\n%s\n' "$1"; return 0; fi
  local res
  res="$(curl -s -X POST "$API/sendMessage" -d "chat_id=$CHAT" --data-urlencode "text=$1")"
  api_ok "$res" || { echo "❌ 전송 실패: $(printf '%s' "$res" | jq -r '.description // .' 2>/dev/null | head -1)"; return 1; }
}

# 라벨과 본문을 한 메시지에 두되 **본문만 코드블록**에 넣는다 — 텔레그램 모바일에서
# 코드블록은 탭 한 번에 통째로 복사된다. 그래서 라벨까지 딸려오지 않는다.
send_block () {  # send_block <라벨> <본문> [꼬리말]
  local label="$1" body="$2" tail="${3:-}" text res
  [ -n "$body" ] || { echo "⚠️  건너뜀(본문 없음): $label"; return 0; }
  body="$(printf '%s' "$body" | tr '`' "'")"   # 백틱은 코드블록을 깨뜨린다
  text="$label
\`\`\`
$body
\`\`\`"
  [ -n "$tail" ] && text="$text
$tail"
  if [ "$DRY" = "1" ]; then
    printf '\n──── %s ────\n%s\n' "$label" "$body"; [ -n "$tail" ] && printf '(%s)\n' "$tail"; return 0
  fi
  res="$(curl -s -X POST "$API/sendMessage" \
    -d "chat_id=$CHAT" -d "parse_mode=Markdown" --data-urlencode "text=$text")"
  api_ok "$res" && return 0
  echo "⚠️  코드블록 거절됨 → 평문 재전송: $label"
  send_plain "$label
$body${tail:+
$tail}"
}

# --text — 초안 없이 파이프라인 상태만 폰으로 (daily-run.sh 가 쓴다)
[ -n "$TEXTONLY" ] && { send_plain "$TEXTONLY"; exit $?; }

[ -n "$DIR" ] || { echo "❌ 폴더 경로가 필요합니다"; exit 1; }
[ -d "$DIR" ] || { echo "❌ 폴더 없음: $DIR"; exit 2; }
case "$STAGE" in
  queued|publish) ;;
  *) echo "❌ --stage 는 queued 또는 publish 입니다 (받음: '${STAGE:-없음}')"; exit 1 ;;
esac
SLUG="$(basename "${DIR%/}")"

# ── 종류 판정 — 폴더 내용이 정한다 ─────────────────────────────────────────
# 🔴 여기가 «스크립트가 둘»이던 자리다. 이제 하나가 보고 갈린다.
if [ -f "$DIR/reel.mp4" ]; then KIND="reel"; KLABEL="릴스"
elif ls "$DIR"/slide-*.png >/dev/null 2>&1; then KIND="cardnews"; KLABEL="카드뉴스"
else echo "❌ reel.mp4 도 slide-*.png 도 없습니다: $DIR"; exit 1; fi

jf () { python3 -c "
import json,sys
try: d=json.load(open(sys.argv[1],encoding='utf-8'))
except Exception: print(''); raise SystemExit
v=d
for k in sys.argv[2].split('.'):
    v=(v or {}).get(k) if isinstance(v,dict) else None
print(v if isinstance(v,str) else ('\n'.join(v) if isinstance(v,list) else ''))
" "$1" "$2" 2>/dev/null; }

CAPTION="$(cat "$DIR/caption.txt" 2>/dev/null || true)"
COMMENT="$(cat "$DIR/comment.txt" 2>/dev/null || true)"
ALT="$(jf "$DIR/reach.json" alt)"
MUSIC="$(jf "$DIR/meta.json" music)"

echo "▶ 텔레그램 인계 · $SLUG · $KLABEL · 단계=$STAGE${DRY:+ (dry-run)}"

# 🔺 해시태그는 이제 **캡션**에 있어야 한다 (ADR-0014 supersede). 캡션에 없으면
#    폰에서 붙일 데가 없다 — 조용히 빠지느니 여기서 말한다.
if [ -n "$CAPTION" ] && ! printf '%s' "$CAPTION" | grep -q '#'; then
  echo "🔺 캡션에 해시태그가 없습니다 — make-caption.py 개정 전 편일 수 있어요 (ADR-0014)"
fi

# ══ 통1 「📅 예약됨」 — 확인용. 지금 할 일은 없다 ═══════════════════════════
if [ "$STAGE" = "queued" ]; then
  WHEN="(시각 미지정)"
  [ -n "$AT" ] && WHEN="$(python3 -c "
import datetime,sys
d=datetime.datetime.fromisoformat(sys.argv[1].replace('Z','+00:00')).astimezone(
    datetime.timezone(datetime.timedelta(hours=9)))
print(f\"{d:%-m/%-d}({'월화수목금토일'[d.weekday()]}) {d:%H:%M}\")" "$AT" 2>/dev/null || echo "$AT")"

  if [ "$KIND" = "reel" ]; then
    TODO="· 나간 직후 **첫 댓글**을 답니다 (그때 문안을 다시 보냅니다)"
  else
    TODO="· Buffer 알림이 뜨면 인스타 앱에서 마무리합니다
  음원 고르기 → 대체 텍스트 → 게시 → 첫 댓글"
  fi

  send_plain "📅 예약됨 · $SLUG
$KLABEL · $WHEN

그날 할 일
$TODO

지금은 확인만 하면 돼요."

  # 0️⃣ 산출물
  if [ "$DRY" = "1" ]; then
    echo "──── 0️⃣ 산출물 ────"
    [ "$KIND" = "reel" ] && echo "  $DIR/reel.mp4" || ls "$DIR"/slide-*.png | sort -V
  elif [ "$KIND" = "reel" ]; then
    LEN="$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$DIR/reel.mp4" 2>/dev/null | cut -d. -f1)"
    RES="$(curl -s -F chat_id="$CHAT" -F video=@"$DIR/reel.mp4" -F supports_streaming=true \
         -F caption="0️⃣ $SLUG · ${LEN}초" "$API/sendVideo")"
    api_ok "$RES" || echo "❌ 영상 전송 실패: $(printf '%s' "$RES" | jq -r '.description // .' | head -1)"
    [ -f "$DIR/cover.png" ] && curl -s -F chat_id="$CHAT" -F photo=@"$DIR/cover.png" \
         -F caption="커버 — 영상 0초에 이미 박혀 있어요" "$API/sendPhoto" -o /dev/null
  else
    # 🔴 document 로 보낸다 — 사진으로 받으면 인스타에 올릴 때 재압축이 한 번 더 얹힌다.
    #    sendMediaGroup 은 10개까지. 캐러셀 상한도 10이라 맞는다.
    MEDIA="["; ATTACH=(); I=0
    while IFS= read -r f; do
      [ $I -gt 0 ] && MEDIA="$MEDIA,"
      CAP=""; [ $I -eq 0 ] && CAP=",\"caption\":\"0️⃣ $SLUG · 무압축 원본\""
      MEDIA="$MEDIA{\"type\":\"document\",\"media\":\"attach://f$I\"$CAP}"
      ATTACH+=(-F "f$I=@$f"); I=$((I+1))
    done < <(ls "$DIR"/slide-*.png | sort -V | head -10)
    MEDIA="$MEDIA]"
    RES="$(curl -s -X POST "$API/sendMediaGroup" -F "chat_id=$CHAT" -F "media=$MEDIA" "${ATTACH[@]}")"
    api_ok "$RES" || echo "❌ 슬라이드 전송 실패: $(printf '%s' "$RES" | jq -r '.description // .' | head -1)"
  fi

  # 1️⃣ 캡션 — 적재 단계에서는 «확인용»이다. Buffer 가 이미 들고 있다.
  send_block "1️⃣ 캡션 — Buffer 에 이미 들어갔어요 (확인용)" "$CAPTION"

  echo; echo "✅ 「예약됨」 인계 완료"
  exit 0
fi

# ══ 통2 「🔔 지금」 — 작업 지시. 복사할 것만 온다 ═══════════════════════════
send_plain "🔔 지금 나갑니다 · $SLUG
$KLABEL

아래를 위에서부터 그대로 하시면 돼요."

# 2️⃣ 첫 댓글 — 카드뉴스·릴스 공통. 우리 말 + 글자 투표 두 줄 (ADR-0026 개정)
# 🔴 해시태그 줄은 여기 없다 — 캡션으로 갔다 (ADR-0014 supersede).
send_block "2️⃣ 첫 댓글 — 게시 직후 본인이 답니다" "$COMMENT" \
  "투표 선택지는 **글자**예요. 인스타 투표 UI 는 아직 우리 계정에 안 열렸습니다 (ADR-0026)"

if [ "$KIND" = "cardnews" ]; then
  # 3️⃣ 대체 텍스트 — 게시 화면 «고급 설정 › 접근성»
  send_block "3️⃣ 대체 텍스트 — 고급 설정 › 접근성" "$ALT"

  # 4️⃣ 음원 — 🔴 릴스와 정반대다. 캐러셀은 앱에서 고른다 (Buffer 가 음원을 못 붙인다).
  if [ -n "$MUSIC" ]; then
    send_block "4️⃣ 음원 — 인스타 앱 오디오에서 검색해 붙이세요" "$MUSIC" \
      "계정 유형에 따라 이 곡이 안 뜰 수 있어요. 안 뜨면 같은 결로 — 무가사 · 60~80 BPM · 시작 3초가 조용한 곡"
    [ "$(printf '%s' "$MUSIC" | grep -c .)" -lt 2 ] && \
      echo "🔺 음원 후보가 1개입니다 — 3개 + 이유가 규격이에요 (설계 스펙 §7)"
  else
    echo "⚠️  건너뜀(본문 없음): 4️⃣ 음원 — meta.json 의 music 이 비었습니다"
  fi

  send_plain "✅ 순서 — 위에서부터 그대로

1. Buffer 알림에서 열기 (슬라이드·캡션은 이미 들어가 있어요)
2. 4️⃣ 음원 고르기
3. 3️⃣ 대체 텍스트 넣기 (고급 설정)
4. 게시
5. 게시 직후 2️⃣ 첫 댓글 달기
6. 24시간 안에 달린 댓글에 밀리 말투로 답하기
7. 좋은 독자 댓글 하나 고정 (우리 CTA 말고)
8. 24시간 뒤 likes·sends 를 data/insights 에 적기"
else
  send_plain "✅ 순서 — 위에서부터 그대로

1. 영상은 **이미 나갔어요** (Buffer 자동 발행)
2. 🎵 오디오 추가하지 않기 — 음원은 영상에 입혀져 있어요 (추가하면 대사가 묻힙니다)
3. 게시물 열어서 2️⃣ 첫 댓글 달기
4. 24시간 안에 달린 댓글에 밀리 말투로 답하기
5. 좋은 독자 댓글 하나 고정 (우리 CTA 말고)
6. 24시간 뒤 likes·sends 를 data/insights 에 적기"
fi

echo; echo "✅ 「지금」 인계 완료"
