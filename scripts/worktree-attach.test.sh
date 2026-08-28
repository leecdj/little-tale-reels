#!/usr/bin/env bash
# worktree-attach.test.sh — **이미 있는 브랜치를 여는 길이 진짜 도는가.**
#
# 🔴 왜 생겼나 (2026-08-26):
#   `guard-worktree-add.py` 가 생짜 `git worktree add` 를 막으면서 사람을 여기로
#   보낸다. **가리키는 도구가 고장 나 있으면 가드가 길을 막기만 한 셈**이고, 그러면
#   사람은 가드를 끄고 생짜 명령으로 돌아간다.
#   그리고 이 길은 `branch-start.sh` 가 못 하는 자리를 맡는다 — 그쪽은 이미 있는
#   브랜치를 일부러 거부한다(머지된 브랜치를 되살려 쓰는 게 2026-08-25 사고의 시작).
#   실측으로 `pr-wt`·`urlrev` 두 워크트리가 이 길이 없어서 scratchpad 에 파여 있었다.
#
# 망을 안 쓴다: 로컬 bare 레포를 origin 으로 세운다.
set -uo pipefail
cd "$(dirname "$0")/.."
ROOT="$PWD"
FAIL=0
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
t() { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi; }

git init -q --bare "$TMP/origin.git"
git -c init.defaultBranch=main init -q "$TMP/main"
cd "$TMP/main"
git config user.email t@example.invalid; git config user.name 테스트
git config commit.gpgsign false
mkdir -p scripts
cp "$ROOT/scripts/worktree-attach.sh" "$ROOT/scripts/_link-env.sh" "$ROOT/scripts/_link-worktree.sh" scripts/
cp "$ROOT/.gitignore" .
git add .gitignore scripts/worktree-attach.sh scripts/_link-env.sh scripts/_link-worktree.sh
git commit -qm init
git remote add origin "$TMP/origin.git"
git push -q origin HEAD:main
git fetch -q origin

# «남이 만들어 origin 에 올려 둔 브랜치» — 로컬엔 없는 상태가 흔한 모양이다
git switch -qc feat/남의것 && echo 남의작업 > 남의파일.txt \
  && git add 남의파일.txt && git commit -qm "남의 커밋" \
  && git push -q origin feat/남의것
git switch -q main
git branch -qD feat/남의것
git fetch -q origin

echo "GEMINI_API_KEY=sk-테스트-키" > .env

echo "▶ origin 에만 있는 브랜치를 연다"
./scripts/worktree-attach.sh feat/남의것 >"$TMP/o1.txt" 2>&1; RC=$?
WT=".claude/worktrees/남의것"

t "성공한다"                  "$RC"                                              "^0$"
t "레포 «안»에 판다"           "$([ -d "$WT" ] && echo 있음)"                     "^있음$"
t "그 브랜치가 체크아웃된다"    "$(git -C "$WT" rev-parse --abbrev-ref HEAD)"      "^feat/남의것$"
t "그 브랜치 파일이 딸려온다"   "$([ -f "$WT/남의파일.txt" ] && echo 있음)"        "^있음$"
t ".env 가 링크로 생긴다"      "$([ -L "$WT/.env" ] && echo 링크)"                "^링크$"
t "본 체크아웃 키를 읽는다"     "$(grep -c 'sk-테스트-키' "$WT/.env")"             "^1$"
t "gitignore 가 여전히 잡는다"  "$(git -C "$WT" check-ignore -q .env && echo 무시됨)" "^무시됨$"

echo "▶ 안 되는 입력"
./scripts/worktree-attach.sh feat/없는브랜치 >"$TMP/o2.txt" 2>&1; RC2=$?
t "없는 브랜치는 거부한다"     "$RC2"                                  "^[1-9]"
t "새 브랜치 길을 알려준다"    "$(grep -c 'branch-start.sh' "$TMP/o2.txt")" "^[1-9]"

./scripts/worktree-attach.sh >"$TMP/o3.txt" 2>&1; RC3=$?
t "인자가 없으면 거부한다"     "$RC3"                                  "^[1-9]"

./scripts/worktree-attach.sh feat/남의것 >"$TMP/o4.txt" 2>&1; RC4=$?
t "이미 있으면 안 덮는다"      "$RC4"                                  "^[1-9]"

[ $FAIL -eq 0 ] && echo "✅ 전부 통과" || { echo "❌ 실패 있음"; exit 1; }
