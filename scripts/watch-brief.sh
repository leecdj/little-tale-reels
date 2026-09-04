#!/usr/bin/env bash
# 워딩 시트를 저장할 때마다 다시 굽는다 — «고치면 바로 반영».
#
# 왜 있나 (2026-09-03 · 사용자 요청):
#   「내가 직접 워딩 수정하면 바로 반영되는 협업 방식」. 카드뉴스 재렌더는 0원이라
#   (브라우저 스크린샷 · 클립도 TTS 도 없다) 저장할 때마다 돌려도 값이 안 든다.
#
# 🔴 파일을 **고치지 않는다.** 시트를 읽고 굽기만 한다 — 사람이 쓴 워딩이 규격이다.
# 🔴 계약을 통과 못 하면 **굽지 않고 이유를 찍는다.** 시트는 그대로 두므로 고치면 된다.
#
# 쓰는 법:
#   ./scripts/watch-brief.sh output/drafts/{슬러그}
#   (멈추려면 Ctrl-C)
set -uo pipefail
cd "$(dirname "$0")/.."
FOLDER="${1:-}"
[ -z "$FOLDER" ] && { echo "사용법: $0 output/drafts/{슬러그}"; exit 2; }
FOLDER="${FOLDER%/}"
[ -f "$FOLDER/brief.json" ] || { echo "❌ brief.json 이 없습니다: $FOLDER"; exit 2; }
SHEET="$FOLDER/texts.edit.txt"
[ -f "$SHEET" ] || { echo "▶ 시트가 없어 먼저 뽑습니다"; python3 scripts/edit-brief.py --export "$FOLDER" || exit 1; }

stamp() { stat -f %m "$SHEET" 2>/dev/null || stat -c %Y "$SHEET" 2>/dev/null; }
LAST="$(stamp)"
echo "👀 보는 중: $SHEET"
echo "   저장하면 되박고 → 컴파일 → 재렌더까지 갑니다. 멈추려면 Ctrl-C."
echo "   (지금 PNG 는 그대로입니다 — 첫 저장 때부터 굽습니다)"
while true; do
  sleep 1
  NOW="$(stamp)"
  [ "$NOW" = "$LAST" ] && continue
  LAST="$NOW"
  echo; echo "── 바뀜 $(date '+%H:%M:%S') ────────────────────────────────"
  # 무엇이 달라지는지 먼저 보여준다 — 되박기 전에 사람이 확인할 수 있게
  python3 scripts/edit-brief.py --diff "$FOLDER"
  if ./scripts/rerender-cardnews.sh "$FOLDER" 2>&1 | grep -vE "Alarm clock|perl -e|Terminated" ; then
    echo "✅ 반영됨 — PNG 를 다시 열어 보세요"
  else
    echo "🔺 못 구웠습니다. 위 이유를 보고 시트를 고치면 다시 돕니다"
  fi
done
