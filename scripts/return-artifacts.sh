#!/usr/bin/env bash
# 워크트리에서 «태어난» 이진 산출물을 본 체크아웃으로 돌려보낸다 (ADR-0236).
#
# 왜 있나 (2026-09-03 실측):
#   `_link-worktree.sh` 는 **본 체크아웃 → 워크트리** 한 방향만 이었다. 그래서 편이
#   워크트리에서 만들어지면 `scenes/*.png`·`clips/*.mp4`·`voice/*.mp3` 가 본 체크아웃에
#   **한 번도 오지 않고**, 그 워크트리를 지우면 같이 죽는다. git 이 든 텍스트만 남는다.
#   예약된 릴스 세 편(깜깜한방·비교당할때·미워)이 그렇게 됐다 — 커버 규격(ADR-0210)을
#   못 입혔고 되살릴 데가 없었다. R2 엔 완성본 mp4 만, git 엔 `*.prompt.txt` 만 있었다.
#
# 🔴 이건 «백업»이 아니라 **소유권 이전**이다. 산출물의 집은 본 체크아웃이고, 워크트리는
#    빌려 쓰는 자리다. 집에 보내 놓으면 `worktree-gc.sh` ④(유일본 산출물)가 붙들고 있던
#    워크트리도 풀린다 — ADR-0205 가 세운 「깨끗하다 ≠ 안 쓴다」의 **출구**가 이것이다.
#
# 사용법:
#   ./scripts/return-artifacts.sh            # 지금 워크트리 것을 보낸다
#   ./scripts/return-artifacts.sh <워크트리>  # 특정 워크트리 것을
#   ./scripts/return-artifacts.sh --all      # 워크트리 전부 (지우기 전 청소)
#
# 🔴 `branch-finish.sh` 가 자동으로 부른다 — 「끝 = main 도착」에 **산출물의 도착**도 넣는다.
#    손으로 부를 일은 ⓐ 워크트리를 지우기 전 ⓑ 브랜치를 안 끝내고 자리를 뜰 때다.
#
# 짝 시험: `scripts/_link-worktree.test.sh` ⑧~⑫ — 판정이 전부 그 파일의
# `lt_return_artifacts` 에 있으므로 시험도 거기 둔다(여기는 부르는 껍데기다).
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
. "$(git rev-parse --show-toplevel)/scripts/_link-worktree.sh"

MAIN="$(lt_main_checkout)" || { echo "❌ 본 체크아웃을 못 찾았습니다"; exit 1; }

if [ "${1:-}" = "--all" ]; then
  echo "▶ 워크트리 전부에서 산출물을 집으로 보냅니다 (본 체크아웃: $MAIN)"
  git worktree list --porcelain | awk '/^worktree /{print $2}' | while IFS= read -r W; do
    [ "$W" = "$MAIN" ] && continue
    [ -d "$W" ] || continue
    echo "  ─ $(basename "$W")"
    lt_return_artifacts "$W"
  done
  exit 0
fi

WT="${1:-$PWD}"
[ -d "$WT" ] || { echo "❌ 그런 워크트리가 없습니다: $WT"; exit 1; }
if [ "$(cd "$WT" && pwd)" = "$MAIN" ]; then
  echo "▶ 여기가 본 체크아웃입니다 — 보낼 곳이 없습니다."
  echo "   다른 워크트리 것을 보내려면: ./scripts/return-artifacts.sh --all"
  exit 0
fi
echo "▶ $(basename "$WT") → 본 체크아웃 ($MAIN)"
lt_return_artifacts "$WT"
