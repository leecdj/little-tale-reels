#!/usr/bin/env bash
# 🔴 브랜치를 딴다 — **여기 말고 다른 방법으로 따지 않는다.**
#
# 왜 생겼나 (2026-08-25 실측):
# CLAUDE.md §「세션이 여럿이다」 6 이 2026-08-19 에 이미 정확하게 적어 뒀다:
#   «브랜치는 main 에서 딴다 … git fetch && git switch -c <이름> origin/main»
# 그런데 규칙에 **기계가 한 줄도 없어서** 일주일 뒤 같은 사고가 났다:
#   · 세션 하나가 **이미 머지된 브랜치**(PR #10)를 되살려 이틀을 더 썼다.
#     base 가 origin/main 보다 3커밋 낡았고, 그 사이 다른 세션이 origin/main 에서 딴
#     브랜치를 **알 방법이 없었다.**
#   · 두 브랜치가 각자 «내 브랜치의 다음 ADR 번호»를 세어 **0047~0050 이 넷 다 겹쳤다.**
#   · 결과: 사용자가 같은 지시를 두 번 했다 (「그게 시스템에 없었니?」).
#
# 🔴 번호는 **전역 이름**인데 지역에서 발급하면 반드시 겹친다.
#    그래서 여기서 `git log --all` 로 «레포 전체가 아는 최대치»를 보고 발급한다.
#
# 쓰는 법:
#   ./scripts/branch-start.sh feat/무엇을-한다            # 워크트리 없이 현재 체크아웃에서
#   ./scripts/branch-start.sh feat/무엇을-한다 --worktree # 격리해서 (권장 · 세션이 여럿일 때)
#
# 🔴 워크트리는 **레포 안** `.claude/worktrees/` 에 판다. 밖에 파면 레포의
#    `.claude/settings.json`·훅이 안 걸린다 — 2026-08-25 에 `git add -A` 금지가 그렇게 뚫렸다.
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

NAME="${1:-}"
MODE="${2:-}"
if [ -z "$NAME" ]; then
  echo "❌ 브랜치 이름이 필요합니다"
  echo "   ./scripts/branch-start.sh feat/무엇을-한다 [--worktree]"
  exit 1
fi
case "$NAME" in
  feat/*|fix/*|docs/*|chore/*) ;;
  *) echo "❌ 이름은 feat/ · fix/ · docs/ · chore/ 로 시작합니다: $NAME"; exit 1 ;;
esac

echo "▶ origin 을 당깁니다"
git fetch origin --prune

BASE="origin/main"
if ! git rev-parse --verify --quiet "$BASE" >/dev/null; then
  echo "❌ $BASE 가 없습니다 — 원격 설정을 확인하세요"; exit 1
fi

if git rev-parse --verify --quiet "$NAME" >/dev/null; then
  echo "❌ 브랜치 $NAME 가 이미 있습니다."
  echo "   🔴 **되살려 쓰지 마세요.** 머지된 브랜치를 이어 쓰는 것이 2026-08-25 사고의 시작이었습니다."
  echo "   이어서 할 일이면 그 브랜치로 switch 하고, 새 일이면 다른 이름을 쓰세요."
  exit 1
fi

# ── 다음 ADR 번호 — **레포 전체**에서 센다 ─────────────────────────────
# 🔴 워킹트리만 보면 «다른 브랜치가 이미 쓴 번호»를 못 본다. 그게 겹침의 직접 원인이다.
#    `git log --all` 은 아직 머지 안 된 브랜치의 파일도 본다.
next_adr() {
  local mx=0 n
  for n in $(git log --all --name-only --pretty=format: -- 'docs/decisions/*.md' 2>/dev/null \
             | sed -n 's#.*/\([0-9]\{4\}\)-.*#\1#p'; \
             ls docs/decisions/ 2>/dev/null | sed -n 's#^\([0-9]\{4\}\)-.*#\1#p'); do
    n=$((10#$n)); [ "$n" -gt "$mx" ] && mx=$n
  done
  printf '%04d' $((mx + 1))
}
ADR="$(next_adr)"

if [ "$MODE" = "--worktree" ]; then
  WT=".claude/worktrees/$(basename "$NAME")"
  if [ -e "$WT" ]; then echo "❌ $WT 가 이미 있습니다"; exit 1; fi
  git worktree add "$WT" -b "$NAME" "$BASE"
  echo
  echo "✅ 워크트리 $WT · 브랜치 $NAME (base = $BASE)"
  echo "   👤 다음: cd $WT"
else
  git switch -c "$NAME" "$BASE"
  echo
  echo "✅ 브랜치 $NAME (base = $BASE)"
fi

echo "   📄 새 ADR 을 쓴다면 **$ADR** 번입니다 — 레포 전체(git log --all)에서 센 다음 번호"
echo "   🔴 끝낼 때는 ./scripts/branch-finish.sh 를 돌리세요. 로컬 커밋은 «끝»이 아닙니다"
