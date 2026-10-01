#!/usr/bin/env bash
# Little Tale 마케팅 — cron 등록/해제
#   ./scripts/setup-cron.sh install   # 매일 자동 실행 등록
#   ./scripts/setup-cron.sh remove    # 해제
#   ./scripts/setup-cron.sh status    # 현재 등록 확인
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TAG="# little-tale-marketing"

read -r -d '' JOBS <<EOF || true
0 7 * * 1 cd $ROOT && ./scripts/daily-run.sh weekly $TAG
0 9 * * * cd $ROOT && ./scripts/daily-run.sh create $TAG
# 🔴 5분 폴러(approve-poll)를 뺐다 — 승인이 챗으로 옮겨져 누를 버튼이 없다 (ADR-0029).
#    대신 **매일 19:00** 에 «지금 나갑니다» 한 통을 보낸다. 릴스 발행 시각과 같은 시각이다
#    (2026-10-02 사장님 확정 · ADR-0604 — 옛 값은 월~금 20:00 이었다. 시각이 갈리면서
#    이 알림도 같이 옮겼다. 안 옮기면 «발행 시각과 같은 시각»이라는 이 줄이 거짓이 된다).
0 19 * * * cd $ROOT && ./scripts/daily-run.sh remind $TAG
0 21 * * * cd $ROOT && ./scripts/daily-run.sh publish $TAG
EOF

case "${1:-status}" in
install)
  ( crontab -l 2>/dev/null | grep -v "$TAG" || true; echo "$JOBS" ) | crontab -
  echo "✅ 등록 완료:"
  echo "   월 07:00  주간 배치 — 유튜브 트렌드 갱신 + 카드뉴스 5편"
  echo "   매일 09:00  카드뉴스 생성 → 폰(텔레그램)으로 전송"
  echo "   5분마다    텔레그램 승인 버튼 처리"
  echo "   매일 21:00  승인본 인스타 게시"
  echo
  echo "⚠️ 맥이 켜져 있어야 실행됩니다(절전 중엔 건너뜀)."
  echo "   터미널에 '전체 디스크 접근' 권한이 필요할 수 있습니다: 시스템 설정 → 개인정보 보호 및 보안."
  ;;
remove)
  crontab -l 2>/dev/null | grep -v "$TAG" | crontab - || true
  echo "🗑  해제 완료"
  ;;
status)
  echo "현재 등록된 작업:"; crontab -l 2>/dev/null | grep "$TAG" || echo "  (없음)"
  ;;
*) echo "사용법: $0 {install|remove|status}"; exit 1;;
esac
