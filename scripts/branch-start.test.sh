#!/usr/bin/env bash
# branch-start.sh 검증 — **워크트리에 `.env` 가 따라오는가.**
#
# 🔴 왜 생겼나 (2026-08-26 실측 · `.claude/worktrees/hangul-reel`):
#   `--worktree` 로 판 워크트리엔 API 키가 **하나도 없었다.** `.env` 는 gitignore 라
#   `git worktree add` 가 안 가져오기 때문이다. 그래서 `gen-scenes.sh` 가 컷마다 `❌` 만
#   찍고 `✅ 0 장` 으로 끝났고, 이유를 찾는 데 추적이 필요했다.
#   CLAUDE.md §「세션이 여럿이다」 8 과 **같은 병**이다 — 격리하면 설정도 같이 격리된다.
#   (8 은 훅이 안 걸리는 것이었고, 이건 키가 안 오는 것이다.)
#
# 망을 안 쓴다: 로컬 bare 레포를 origin 으로 세우고 **이 레포의 `.gitignore` 를 그대로**
# 얹어서 돌린다 — «이어 놓고도 무시되나»가 이 테스트의 절반이다.
set -uo pipefail
cd "$(dirname "$0")/.."
ROOT="$PWD"
FAIL=0
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
t() { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi; }

# ── 샌드박스 레포 ───────────────────────────────────────────────────────
git init -q --bare "$TMP/origin.git"
git -c init.defaultBranch=main init -q "$TMP/main"
cd "$TMP/main"
git config user.email t@example.invalid; git config user.name 테스트
git config commit.gpgsign false
mkdir -p scripts
# 🔴 `_adr_number.sh` 도 같이 옮긴다 — branch-start 가 발급을 거기서 source 한다
#    (2026-09-02 · ADR-0174). 빠뜨리면 샌드박스에서 branch-start 가 통째로 죽는다.
cp "$ROOT/scripts/branch-start.sh" "$ROOT/scripts/_link-env.sh" "$ROOT/scripts/_link-worktree.sh" \
   "$ROOT/scripts/_adr_number.sh" scripts/
cp "$ROOT/.gitignore" .            # 🔴 진짜 .gitignore 로 본다 — 검증 대상이다
git add .gitignore scripts/branch-start.sh scripts/_link-env.sh scripts/_link-worktree.sh scripts/_adr_number.sh
git commit -qm init
git remote add origin "$TMP/origin.git"
git push -q origin HEAD:main
git fetch -q origin

echo "GEMINI_API_KEY=sk-테스트-키" > .env

echo "▶ 본 체크아웃에 .env 가 있을 때"
./scripts/branch-start.sh feat/키있음 --worktree >"$TMP/o1.txt" 2>&1; RC=$?
WT=".claude/worktrees/키있음"

t "워크트리가 생긴다"              "$RC"                                          "^0$"
t ".env 가 링크로 생긴다"          "$([ -L "$WT/.env" ] && echo 링크)"            "^링크$"
t "본 체크아웃 키를 읽는다"        "$(grep -c 'sk-테스트-키' "$WT/.env")"         "^1$"
t "gitignore 가 여전히 잡는다"     "$(git -C "$WT" check-ignore -q .env && echo 무시됨)" "^무시됨$"
t "워크트리 상태에 안 뜬다"        "$(git -C "$WT" status --porcelain | grep -c '\.env')" "^0$"
t "이었다고 말한다"                "$(grep -c '🔑' "$TMP/o1.txt")"                "^1$"

echo "▶ 본 체크아웃에 .env 가 없을 때 (조용히 넘어간다)"
rm -f .env
./scripts/branch-start.sh feat/키없음 --worktree >"$TMP/o2.txt" 2>&1; RC2=$?

t "그래도 워크트리는 생긴다"       "$RC2"                                          "^0$"
t "링크를 만들지 않는다"           "$([ -e ".claude/worktrees/키없음/.env" ] && echo 있음 || echo 없음)" "^없음$"
t "아무 말도 안 한다"              "$(grep -c '🔑' "$TMP/o2.txt")"                 "^0$"

[ $FAIL -eq 0 ] && echo "✅ 전부 통과" || { echo "❌ 실패 있음"; exit 1; }
