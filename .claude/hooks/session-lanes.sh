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
exit 0
