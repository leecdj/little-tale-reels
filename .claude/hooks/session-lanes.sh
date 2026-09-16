#!/usr/bin/env bash
# SessionStart — 세션이 시작하자마자 «누가 무엇을 잡고 있나»를 알려준다.
#
# 🔴 왜 (2026-08-25): 그날 세션들은 서로에게 30통 넘게 물어봤다. 「그 파일 누구 거예요」
#    「이 병합 주인이 누구예요」 「지금 멈춰야 하나요」 — 전부 **시작할 때 알았으면
#    안 물어도 될 것**이었다. 물어보는 구조는 상대를 알아야 하고, 이름이 바뀌면 끊긴다
#    (그날 실제로 한 번 끊겼다).
set -uo pipefail
cd "$(git rev-parse --show-toplevel 2>/dev/null)" || exit 0
[ -x scripts/lane.sh ] || exit 0
echo "=== 레인 ==="
./scripts/lane.sh status 2>/dev/null | head -14
[ -x scripts/halt.sh ] && { s="$(./scripts/halt.sh status 2>/dev/null)"; \
  [ "$s" != "정지된 것 없음" ] && { echo "=== 정지 ==="; echo "$s"; }; }
[ -x scripts/merge-guard.sh ] && ./scripts/merge-guard.sh status 2>/dev/null | grep -v '^진행 중인 병합 없음' || true

# 🔴 보관함이 R2 보다 뒤처졌나 (2026-09-16 신설 · 사장님 「맥으로 당기는 명령 만들어줘」).
#    편을 원격(폰·웹)에서 구우면 마스터가 **R2 에만** 남는다 — 원격은 맥 데스크탑에 못 쓴다.
#    그러면 데스크탑 보관함이 조용히 비어 간다. 사람이 그걸 알 길이 없어서 여기서 본다.
#    🔴 **보관함이 있는 기계(맥)에서만** 돈다 — 원격엔 그 폴더가 없으니 한 줄도 안 뜬다.
#    🔴 **말만 한다. 자동으로 안 받는다** — 받는 건 사람이 「당겨줘」 할 때다(수백 MB 일 수 있다).
if [ -d "${LT_VIDEO_ARCHIVE:-$HOME/Desktop/little tale/marketing영상}" ] && [ -x scripts/archive-reel.sh ]; then
  g="$(timeout 15 ./scripts/archive-reel.sh --pull --dry-run 2>/dev/null | grep -o '받을 것 [0-9]*개' || true)"
  case "$g" in
    ""|"받을 것 0개") ;;
    *) echo "=== 보관함 ==="
       echo "🔺 R2 에 있고 데스크탑 보관함엔 없는 것: ${g#받을 것 } — ./scripts/archive-reel.sh --pull" ;;
  esac
fi
exit 0
