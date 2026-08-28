#!/usr/bin/env bash
# guard-git-staging.py 회귀 시험 — 임시 레포를 스스로 만들고 치운다(네트워크 0).
#
# 🔴 왜 생겼나 (2026-08-27): 이 훅은 «남의 작업을 쓸어담는 커밋»을 막으려고 심었는데,
#    **병합 중에는 막을 게 아니라 막을 수가 없는 상태**라는 걸 못 봤다. 병합 커밋은
#    인덱스 전체를 담는 것이 정의라 `git commit -- <경로>` 를 git 이 거부한다
#    (`cannot do a partial commit during a merge`). 그래서 훅이 시키는 대로 하면
#    **두 길이 다 막히고**, 세션은 훅이 안 보는 `git merge --continue` 로 돌아간다.
#    막지도 못하면서 길만 없앤 가드였다. 시험이 없어서 심을 때 안 보였다.
set -uo pipefail
cd "$(dirname "$0")/.."
HOOK="$PWD/.claude/hooks/guard-git-staging.py"
PASS=0; FAIL=0
ok(){ echo "  ✓ $1"; PASS=$((PASS+1)); }
ng(){ echo "  ✗ $1"; FAIL=$((FAIL+1)); }

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# run <ALLOW|DENY> <설명> <cwd> <명령>
run(){
  local want="$1" what="$2" cwd="$3" cmd="$4" out got
  out="$(printf '%s' "$(python3 -c '
import json,sys
print(json.dumps({"tool_input":{"command":sys.argv[1]},"cwd":sys.argv[2]}))
' "$cmd" "$cwd")" | python3 "$HOOK" 2>&1)"
  got=ALLOW; printf '%s' "$out" | grep -q '"permissionDecision": *"deny"' && got=DENY
  if [ "$got" = "$want" ]; then ok "$what → $got"; else
    ng "$what — $want 이어야 하는데 $got"
    printf '%s\n' "$out" | sed 's/^/      /'
  fi
}

R="$TMP/repo"
git init -q "$R"; git -C "$R" config user.email t@t; git -C "$R" config user.name t
printf 'base\n' > "$R/f.txt"; printf 'base\n' > "$R/g.txt"; mkdir -p "$R/d"; printf 'base\n' > "$R/d/h.txt"
git -C "$R" add f.txt g.txt d/h.txt; git -C "$R" commit -qm base

echo "── 원래 막던 것 (그대로 막아야 한다)"
run DENY  "git add <디렉터리>"        "$R" "git add d"
printf 'x\n' >> "$R/f.txt"; git -C "$R" add f.txt          # 인덱스에 뭔가 있어야 판정한다
run DENY  "경로 없는 git commit"       "$R" "git commit -m x"

# 🔴 **지금은 이게 통과한다 — 알고 두는 자리다.** 훅은 «명령이 돌기 전»에 인덱스를 보므로
#    `git add A && git commit` 은 add 가 아직 안 돈 상태(=인덱스가 비었으면)로 판정된다.
#    여기 인덱스는 위에서 이미 채워 놨으므로 DENY 가 맞다. 빈 인덱스에서 시작하는
#    복합 명령은 여전히 빠져나간다 — 넓히려면 시험을 먼저 여기 적는다.
run DENY  "add && commit (인덱스가 이미 참)" "$R" "git add g.txt && git commit -m x"
git -C "$R" reset -q

echo "── 원래 통과시키던 것"
run ALLOW "git add <파일>"             "$R" "git add f.txt"
run ALLOW "git commit -- <경로>"       "$R" "git commit -m x -- f.txt"
run ALLOW "git 아닌 명령"              "$R" "ls -la"

echo "── 🔴 병합 중 (이번에 여는 자리)"
git -C "$R" switch -qc side
printf 'side\n' > "$R/f.txt"; git -C "$R" commit -qam side
git -C "$R" switch -q -; printf 'main\n' > "$R/f.txt"; git -C "$R" commit -qam main
git -C "$R" merge side >/dev/null 2>&1 || true
[ -f "$R/.git/MERGE_HEAD" ] || { echo "  ✗ 표본이 병합 상태가 아니다 — 시험이 헛돈다"; FAIL=$((FAIL+1)); }
printf 'resolved\n' > "$R/f.txt"; git -C "$R" add f.txt
run ALLOW "병합 중 경로 없는 commit"   "$R" "git commit -m merge"
run DENY  "병합 중에도 add <디렉터리>" "$R" "git add d"

echo "── 병합을 끝내면 다시 막는다"
git -C "$R" -c core.editor=true commit -qm merged
printf 'y\n' >> "$R/g.txt"; git -C "$R" add g.txt
run DENY  "병합 뒤 경로 없는 commit"   "$R" "git commit -m x"

echo "── $PASS 통과 · $FAIL 실패"
[ "$FAIL" -eq 0 ] || exit 1
echo "✅ guard-git-staging.py 통과"
