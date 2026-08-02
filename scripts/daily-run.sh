#!/usr/bin/env bash
# Little Tale 마케팅 — 매일 자동 실행 (생성 → 알림 → 게시)
#
# 사용법:
#   ./scripts/daily-run.sh create     # 카드뉴스 1건 생성 → drafts + 알림
#   ./scripts/daily-run.sh publish    # approved 중 미게시분을 인스타 게시
#   ./scripts/daily-run.sh trends     # 유튜브 트렌드 갱신 (주 1회)
#
# cron 등록은 ./scripts/setup-cron.sh
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
mkdir -p logs output/drafts output/approved
LOG="logs/$(date +%F).log"
say(){ printf '[%s] %s\n' "$(date +%T)" "$1" | tee -a "$LOG"; }
notify(){ osascript -e "display notification \"$2\" with title \"$1\"" 2>/dev/null || true; }

case "${1:-create}" in

trends)
  say "유튜브 트렌드 수집 시작"
  ./scripts/collect-youtube.sh >>"$LOG" 2>&1 && say "트렌드 수집 완료" \
    || { say "트렌드 수집 실패 (아래 계속 진행)"; }
  ;;

create)
  # 이미 오늘 만든 초안이 있으면 중복 생성하지 않는다
  if ls output/drafts/*/slide-0.png >/dev/null 2>&1; then
    say "승인 대기 초안이 이미 있음 → 생성 건너뜀"
    notify "Little Tale 마케팅" "승인 대기 중인 초안이 있어요"
    exit 0
  fi
  say "카드뉴스 자동 생성 시작 (claude headless)"
  # Claude Code 헤드리스로 make-cardnews 파이프라인 실행
  claude -p "make-cardnews 스킬로 오늘의 카드뉴스 1건을 끝까지 만들어 output/drafts/ 에 넣어줘.
docs/RECIPES.md 규칙대로 최근 3건과 다른 레시피를 고르고, data/trends 의 최신 신호와 docs/TOPICS.md 에서 주제를 정해.
캡션도 caption.txt 로 함께 저장해. 사람 확인 없이 끝까지 진행하고, 마지막에 만든 폴더 경로만 한 줄로 출력해." \
    --permission-mode acceptEdits >>"$LOG" 2>&1 \
    && { say "생성 완료"; notify "Little Tale 마케팅" "새 카드뉴스 초안이 나왔어요 · 승인해주세요"; } \
    || { say "생성 실패 — 로그 확인: $LOG"; notify "Little Tale 마케팅" "카드뉴스 생성 실패"; exit 1; }
  # 폰으로 초안 전송 (텔레그램 미설정이면 조용히 건너뜀)
  for d in output/drafts/*/; do
    [ -f "$d/slide-0.png" ] || continue
    ./scripts/telegram-notify.sh "$d" >>"$LOG" 2>&1 && say "텔레그램 전송: $(basename "$d")" \
      || say "텔레그램 미설정 — 폰 전송 건너뜀 (docs/PHONE-APPROVAL.md)"
    break
  done
  ;;

approve-poll)
  ./scripts/telegram-poll.sh >>"$LOG" 2>&1 || true
  ;;

publish)
  shopt -s nullglob
  POSTED="output/posted.log"; touch "$POSTED"
  FOUND=0
  for d in output/approved/*/; do
    SLUG="$(basename "$d")"
    [ -f "$d/slide-0.png" ] || continue
    grep -q "	$SLUG	" "$POSTED" && continue   # 이미 게시됨
    FOUND=1
    say "게시 시도: $SLUG"
    if ./scripts/publish-instagram.sh "$d" >>"$LOG" 2>&1; then
      say "게시 완료: $SLUG"; notify "Little Tale 마케팅" "게시 완료 · $SLUG"
    else
      code=$?
      if [ $code -eq 2 ]; then
        say "인스타 자격증명 없음 → 게시 보류 (docs/AUTOMATION.md)"
        notify "Little Tale 마케팅" "승인본 준비됨 · 인스타 API 설정 필요"
      else
        say "게시 실패: $SLUG"; notify "Little Tale 마케팅" "게시 실패 · $SLUG"
      fi
      break
    fi
  done
  [ $FOUND -eq 0 ] && say "게시할 승인본 없음"
  ;;

*)
  echo "사용법: $0 {create|publish|trends|approve-poll}"; exit 1;;
esac
