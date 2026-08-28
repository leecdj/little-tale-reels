#!/usr/bin/env bash
# 🔴 **이미 있는 브랜치**를 워크트리로 연다 (PR 검토·이어받기).
#
# 왜 생겼나 (2026-08-26):
#   `branch-start.sh` 는 «새 브랜치»만 딴다 — 이미 있는 이름은 일부러 거부한다
#   (머지된 브랜치를 되살려 쓰는 게 2026-08-25 사고의 시작이었다).
#   그래서 PR 을 워크트리로 열어 보려면 길이 `git worktree add` 밖에 없었고,
#   그 길로 판 워크트리는 ①레포 밖에 떨어지고 ②`.env` 가 안 따라왔다.
#   실측: `pr-wt` · `urlrev` 둘 다 `scratchpad` 에 파여 이 레포의 훅이 안 걸린다.
#   👉 막기만 하면 사람은 다시 생짜 명령으로 돌아간다. **길을 같이 낸다.**
#
# 쓰는 법:
#   ./scripts/worktree-attach.sh feat/남의-브랜치           # .claude/worktrees/남의-브랜치
#   ./scripts/worktree-attach.sh feat/남의-브랜치 리뷰용     # 이름을 따로 줄 때
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"
ROOT_DIR="$PWD"

BR="${1:-}"
if [ -z "$BR" ]; then
  echo "❌ 열 브랜치 이름이 필요합니다"
  echo "   ./scripts/worktree-attach.sh <브랜치> [워크트리이름]"
  echo "   🔺 **새** 브랜치를 딸 거면 ./scripts/branch-start.sh <이름> --worktree 입니다"
  exit 1
fi
NAME="${2:-$(basename "$BR")}"

echo "▶ origin 을 당깁니다"
git fetch origin --prune

# 로컬에 없으면 origin 것을 추적하는 브랜치로 만든다 — 그게 «이미 있는 브랜치»의 흔한 모양이다
if git rev-parse --verify --quiet "refs/heads/$BR" >/dev/null; then
  REF="$BR"
elif git rev-parse --verify --quiet "refs/remotes/origin/$BR" >/dev/null; then
  REF="origin/$BR"
else
  echo "❌ 그런 브랜치가 없습니다: $BR (로컬·origin 둘 다)"
  echo "   🔺 새로 딸 거면 ./scripts/branch-start.sh <이름> --worktree 입니다"
  exit 1
fi

# 🔴 레포 **안** `.claude/worktrees/` 에만 판다 — 밖에 파면 이 레포의
#    `.claude/settings.json`·훅이 하나도 안 걸린다 (CLAUDE.md §「세션이 여럿이다」 8).
WT=".claude/worktrees/$NAME"
if [ -e "$WT" ]; then echo "❌ $WT 가 이미 있습니다"; exit 1; fi

if [ "$REF" = "$BR" ]; then
  git worktree add "$WT" "$BR"
else
  git worktree add "$WT" -b "$BR" "$REF"
fi

# `.env` + 본 체크아웃의 gitignore 산출물(`voice/*.mp3`·`scenes/*.png`)을 같이 잇는다.
# 판정은 `_link-worktree.sh` 한 곳에만 있다 (`branch-start.sh` 도 같은 걸 쓴다)
. "$ROOT_DIR/scripts/_link-worktree.sh"
lt_link_worktree "$WT"

echo
echo "✅ 워크트리 $WT · 브랜치 $BR"
echo "   👤 다음: cd $WT"
echo "   🔺 남의 브랜치라면 **거기서 커밋하지 마세요** — 소관은 §「세션이 여럿이다」 2·3 입니다"
