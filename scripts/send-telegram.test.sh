#!/usr/bin/env bash
# send-telegram.sh 동작 검증 (실행 기반 — 이 저장소엔 테스트 프레임워크가 없다)
#
# 🔴 왜 생겼나: 이 스크립트가 고치려는 병이 **번호 어긋남**이다. 넷으로 갈려 있을 때
#    3️⃣ 이 한쪽에선 대체 텍스트, 다른 쪽에선 해시태그였다. 합쳐놓고 번호가 또
#    당겨지면 같은 병이다 — 그래서 「릴스에서 3️⃣·4️⃣ 가 없어도 번호를 안 당긴다」를
#    기계가 본다. 눈으로는 두 편을 나란히 놓고 봐야 보이는데 아무도 안 그런다.
#
# 전부 --dry-run 이라 **아무것도 안 나간다.**
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT

# 🔴 `--` 를 빼먹으면 «--stage ...» 같은 패턴을 grep 이 **옵션으로** 읽고 죽는다.
#    그러면 t 는 실패로, tn 은 «없다»로 통과해버린다 — 음성 단언이 조용히 무의미해진다.
t()  { if echo "$2" | grep -qF -- "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — '$3' 가 없다"; FAIL=1; fi; }
tn() { if echo "$2" | grep -qF -- "$3"; then echo "  ✗ $1 — '$3' 가 있으면 안 된다"; FAIL=1; else echo "  ✓ $1"; fi; }

mk() { # mk <이름> <reel|cardnews> — 최소 폴더를 만든다
  local d="$TMP/$1"; mkdir -p "$d"
  printf '캡션 첫 줄\n둘째 줄\n\n#육아 #6세육아 #리틀테일\n' > "$d/caption.txt"
  printf '저희는 그냥 뒀어요.\n\n투표 ① 돌리기  ② 그냥 두기\n'   > "$d/comment.txt"
  printf '{"alt":"엄마와 아이가 마주 앉아 있는 그림"}\n'          > "$d/reach.json"
  printf '{"music":"Kiss the Rain — Yiruma"}\n'                  > "$d/meta.json"
  if [ "$2" = "reel" ]; then : > "$d/reel.mp4"; else : > "$d/slide-0.png"; : > "$d/slide-1.png"; fi
  echo "$d"
}
run() { ./scripts/send-telegram.sh "$@" --dry-run 2>&1; }

echo "▶ send-telegram.sh"

R="$(mk r reel)"; C="$(mk c cardnews)"

# ── 종류 판정 — 폴더 내용이 정한다 ──────────────────────────────────────────
t "reel.mp4 가 있으면 릴스"        "$(run "$R" --stage queued)"  "· 릴스 ·"
t "slide-*.png 면 카드뉴스"        "$(run "$C" --stage queued)"  "· 카드뉴스 ·"

# ── 🔴 번호 고정 — 릴스는 3·4 를 «건너뛰되 당기지 않는다» ────────────────────
RP="$(run "$R" --stage publish)"; CP="$(run "$C" --stage publish)"
t  "릴스 publish 에 2️⃣ 첫 댓글"        "$RP" "2️⃣ 첫 댓글"
tn "릴스에 3️⃣ 이 없다"                 "$RP" "3️⃣"
tn "릴스에 4️⃣ 가 없다"                 "$RP" "4️⃣"
tn "🔴 릴스가 음원을 3️⃣ 으로 당기지 않는다" "$RP" "3️⃣ 음원"
t  "카드뉴스 3️⃣ = 대체 텍스트"          "$CP" "3️⃣ 대체 텍스트"
t  "카드뉴스 4️⃣ = 음원"                 "$CP" "4️⃣ 음원"

# ── 단계가 다른 것을 보낸다 ─────────────────────────────────────────────────
RQ="$(run "$R" --stage queued)"
t  "queued 는 1️⃣ 캡션을 보낸다"        "$RQ" "1️⃣ 캡션"
tn "queued 는 첫 댓글을 안 보낸다"      "$RQ" "2️⃣ 첫 댓글"
tn "publish 는 산출물을 다시 안 보낸다" "$RP" "0️⃣ 산출물"
t  "publish 는 첫 댓글을 보낸다"        "$RP" "2️⃣ 첫 댓글"

# ── 승인/보류 버튼은 없어졌다 (ADR-0029) ────────────────────────────────────
tn "승인 버튼이 없다" "$RQ$RP$CP" "승인"
tn "보류 버튼이 없다" "$RQ$RP$CP" "보류"

# ── 예약 시각을 KST 로 읽어준다 ─────────────────────────────────────────────
t "dueAt 을 KST 요일로 보여준다" \
  "$(run "$R" --stage queued --at 2026-08-19T11:00:00.000Z)" "8/19(수) 20:00"

# ── 해시태그가 캡션에 없으면 말한다 (ADR-0014 supersede) ────────────────────
NOTAG="$(mk n cardnews)"; printf '해시태그 없는 캡션\n' > "$NOTAG/caption.txt"
t "캡션에 해시태그가 없으면 경고" "$(run "$NOTAG" --stage queued)" "해시태그가 없습니다"
tn "있으면 경고 안 함"            "$CP" "해시태그가 없습니다"

# ── 음원 후보가 1개면 말한다 (규격은 3개 + 이유) ─────────────────────────────
t "음원 후보 1개면 경고" "$CP" "음원 후보가 1개입니다"

# ── 잘못된 입력에서 죽는다 ──────────────────────────────────────────────────
t "--stage 없으면 거절"     "$(run "$R")"                        "--stage 는 queued 또는 publish"
t "모르는 stage 는 거절"    "$(run "$R" --stage 아무거나)"        "--stage 는 queued 또는 publish"
t "빈 폴더는 거절"          "$(mkdir -p "$TMP/empty" && run "$TMP/empty" --stage queued)" "reel.mp4 도 slide-*.png 도 없습니다"
t "없는 폴더는 거절"        "$(run "$TMP/없다" --stage queued)"   "폴더 없음"

# ── 🔴 --text 상태 알림 통로가 살아 있나 (Buffer 세션 요청 · 2026-08-18) ────
# telegram-notify.sh 의 --text 를 여기가 이어받는다. 없으면 «파이프라인이 섰는데
# 아무도 모르는» 구멍이 다시 열린다 — 2026-08-18 에 daily-run 이 7일간 멈춰 있었는데
# 종료코드 0 · 로그엔 성공 문구 · 맥 알림은 몇 초 뒤 사라져서 아무도 몰랐다.
t "--text 로 초안 없이 상태만 보낸다" \
  "$(./scripts/send-telegram.sh --text '승인 대기 3편 쌓여 있어요' --dry-run 2>&1)" \
  "승인 대기 3편"
t "--text 는 폴더를 요구하지 않는다" \
  "$(./scripts/send-telegram.sh --text '파이프라인 멈춤' --dry-run 2>&1)" "파이프라인 멈춤"

# 🔴 dry-run 이 진짜 아무것도 안 보내는지 — 토큰 없이 돌려서 확인한다.
#    (있으면 실수로 실전 전송이 섞여도 테스트가 통과해버린다)
OUT="$(TELEGRAM_BOT_TOKEN= TELEGRAM_CHAT_ID= ./scripts/send-telegram.sh "$R" --stage publish --dry-run 2>&1)"
t "토큰 없이도 dry-run 은 돈다" "$OUT" "2️⃣ 첫 댓글"

echo
[ "$FAIL" = 0 ] && echo "✅ send-telegram.sh 통과" || echo "❌ 실패 있음"
exit "$FAIL"
