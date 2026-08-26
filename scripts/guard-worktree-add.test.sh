#!/usr/bin/env bash
# guard-worktree-add.py 검증 — **생짜 `git worktree add` 를 잡고, 정식 길은 안 막는가.**
#
# 🔴 왜 생겼나 (2026-08-26):
#   CLAUDE.md §「세션이 여럿이다」 8 은 «워크트리는 레포 안에 판다»를 2026-08-25 에
#   적었는데 **규칙에 기계가 한 줄도 없었다.** 실측으로 워크트리 10개 중 2개가
#   `scratchpad` 에 파여 이 레포의 훅이 하나도 안 걸리는 상태였다.
#   §6 이 「규칙이 틀린 게 아니라 규칙에 기계가 없었다」로 이미 한 번 적은 모양이다.
#
# 🔴 이 테스트의 절반은 **«정식 길이 안 막히는가»** 다. 가드가 `branch-start.sh` 까지
#   막으면 사람은 가드를 끄고 생짜 명령으로 돌아간다 — 그게 제일 나쁜 결과다.
#
# 🔴 뒤쪽 §스테이징 가드: 2026-08-26 에 두 가드가 파서를 공유하게 바꿨다
#   (`_git_cmd.py`). 원래 가드가 그대로 도는지 같이 본다 — 「안전한 척만 하는 가드는
#   없는 가드보다 나쁘다」(§8).
set -uo pipefail
cd "$(dirname "$0")/.."
ROOT="$PWD"
FAIL=0
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
t()  { if echo "$2" | grep -qE  "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi; }
# 부정 판정 — `grep -E` 는 lookahead 를 모르므로 «없어야 한다»는 따로 본다
tn() { if echo "$2" | grep -qE  "$3"; then echo "  ✗ $1 — 있으면 안 되는데 있음: '$2'"; FAIL=1; else echo "  ✓ $1"; fi; }

# 판정이 이 기계의 폴더 배치에 안 기대도록 샌드박스 레포에서 돌린다
REPO="$TMP/repo"
git -c init.defaultBranch=main init -q "$REPO"

# run <훅파일> <명령> [cwd] → "deny|사유" 또는 빈 줄(=통과)
run() {
  local h="$1" cmd="$2" cwd="${3:-$REPO}"
  python3 -c 'import json,sys; print(json.dumps({"tool_input":{"command":sys.argv[1]},"cwd":sys.argv[2]}))' \
    "$cmd" "$cwd" \
  | python3 "$ROOT/.claude/hooks/$h" \
  | python3 -c '
import json, sys
raw = sys.stdin.read().strip()
if not raw:
    print("")
else:
    d = json.loads(raw)["hookSpecificOutput"]
    print(d["permissionDecision"] + "|" + d["permissionDecisionReason"].replace("\n", " "))'
}
G=guard-worktree-add.py

echo "▶ 레포 밖에 파려 할 때 (§8 이 이름을 대고 금지한 것)"
t "절대경로를 막는다"        "$(run $G 'git worktree add /tmp/wt -b feat/x')"       'deny\|.*레포 밖'
t "상대경로로 빠져나가도 막는다" "$(run $G 'git worktree add ../../밖 -b feat/x')"  'deny\|.*레포 밖'
# 🔴 §8 실측 함정: `-C` 만 보는 가드는 `cd <어디> && git ...` 를 놓친다
t "cd 를 따라간다"           "$(run $G "cd $REPO && git worktree add /tmp/wt2 -b feat/x")" 'deny\|.*레포 밖'

echo "▶ 위치가 맞아도 생짜 명령이면"
t "정식 길로 돌려보낸다"     "$(run $G 'git worktree add .claude/worktrees/x -b feat/x')" 'deny\|.*branch-start\.sh'
t "키 없음을 이유로 든다"    "$(run $G 'git worktree add .claude/worktrees/x -b feat/x')" 'deny\|.*\.env'
# 🔴 `-b <이름>` 을 안 건너뛰면 브랜치 이름을 **경로로 읽고** 「레포 밖」이라고 오판한다
t  "-b 형태도 막는다"        "$(run $G 'git worktree add -b feat/x .claude/worktrees/x')" 'deny\|'
tn "-b 값을 경로로 안 읽는다" "$(run $G 'git worktree add -b feat/x .claude/worktrees/x')" '레포 밖'

echo "▶ 안 막아야 하는 것 — 여기가 막히면 사람은 가드를 끈다"
t "정식 길 ①branch-start"    "$(run $G './scripts/branch-start.sh feat/x --worktree')"  '^$'
t "정식 길 ②worktree-attach" "$(run $G './scripts/worktree-attach.sh feat/x')"          '^$'
t "worktree list 는 통과"    "$(run $G 'git worktree list --porcelain')"                '^$'
t "worktree remove 는 통과"  "$(run $G 'git worktree remove .claude/worktrees/x')"      '^$'
t "worktree prune 은 통과"   "$(run $G 'git worktree prune')"                           '^$'
t "관계없는 명령은 통과"      "$(run $G 'git status --porcelain')"                       '^$'
# 판정 불가는 통과시킨다 — 위생 가드지 보안 경계가 아니다(세션을 벽돌로 만드는 게 더 나쁘다)
t "못 읽는 명령은 통과"      "$(run $G 'git worktree add "안 닫힌 따옴표')"             '^$'

echo "▶ 스테이징 가드 — 파서를 공유하게 바꾼 뒤에도 그대로 도는가"
S=guard-git-staging.py
t "디렉터리 add 를 막는다"   "$(run $S 'git add scripts' "$ROOT")"            'deny\|.*디렉터리'
t "파일 add 는 통과"         "$(run $S 'git add scripts/branch-start.sh' "$ROOT")" '^$'
t "경로 있는 commit 은 통과"  "$(run $S 'git commit -m x -- a.txt')"            '^$'
t "cd 뒤의 디렉터리 add 도 막는다" "$(run $S "cd $ROOT && git add scripts")"    'deny\|.*디렉터리'

[ $FAIL -eq 0 ] && echo "✅ 전부 통과" || { echo "❌ 실패 있음"; exit 1; }
