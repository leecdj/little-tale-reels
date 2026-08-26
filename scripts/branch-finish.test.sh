#!/usr/bin/env bash
# branch-finish.test.sh — **머지된 PR 위에서 밀지 «않는가».**
#
# 🔴 왜 생겼나 (2026-08-26 실측):
#   이 스크립트는 「PR 이 이미 머지됐다」를 정확히 알고 경고했다. **그런데 push 뒤였다.**
#   PR #37 이 머지된 뒤 돌렸더니 push 가 먼저 성공했고, 원격 브랜치에
#   «main 에 못 가는 커밋» 하나가 찌꺼기로 남았다.
#   판정이 틀린 게 아니라 **순서가 틀렸다** — 알려 주기 전에 이미 벌어졌으면
#   그건 경고가 아니라 사후 보고다.
#
# 망도 GitHub 도 안 쓴다: 로컬 bare 레포를 origin 으로 세우고 `gh` 를 가짜로 앞세운다.
set -uo pipefail
cd "$(dirname "$0")/.."
ROOT="$PWD"
FAIL=0
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
t() { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi; }

# ── 가짜 gh — 상태를 $GH_STATE 로 준다 ──────────────────────────────
mkdir -p "$TMP/bin"
cat > "$TMP/bin/gh" <<'GH'
#!/usr/bin/env bash
# `gh pr list --head <br> --state all --json number|state --jq ...` 만 흉내낸다
for a in "$@"; do case "$a" in number) echo "${GH_NUM:-99}"; exit 0 ;; state) echo "${GH_STATE:-}"; exit 0 ;; esac; done
exit 0
GH
chmod +x "$TMP/bin/gh"
export PATH="$TMP/bin:$PATH"

# ── 샌드박스 레포 ───────────────────────────────────────────────────
git init -q --bare "$TMP/origin.git"
git -c init.defaultBranch=main init -q "$TMP/main"
cd "$TMP/main"
git config user.email t@example.invalid; git config user.name 테스트
git config commit.gpgsign false
mkdir -p scripts
cp "$ROOT/scripts/branch-finish.sh" scripts/
echo 시작 > a.txt
git add a.txt scripts/branch-finish.sh
git commit -qm init
git remote add origin "$TMP/origin.git"
git push -q origin HEAD:main
git fetch -q origin

# 머지가 끝난 브랜치 위에 커밋을 하나 더 얹은 상태 — 2026-08-26 의 그 모양이다
git switch -qc fix/이미머지됨
echo 뒤늦은작업 > b.txt
git add b.txt && git commit -qm "머지 뒤에 얹은 커밋"

echo "▶ PR 이 이미 MERGED 인데 커밋이 더 있을 때"
GH_STATE=MERGED GH_NUM=37 ./scripts/branch-finish.sh >"$TMP/o1.txt" 2>&1; RC=$?

t "거부한다"                "$RC"                                        "^[1-9]"
t "«밀지 않았다»고 말한다"   "$(grep -c '밀지 않았습니다' "$TMP/o1.txt")"  "^[1-9]"
t "PR 번호를 댄다"           "$(grep -c '#37' "$TMP/o1.txt")"             "^[1-9]"
t "옮겨 심는 길을 알려준다"  "$(grep -c 'cherry-pick' "$TMP/o1.txt")"     "^[1-9]"
# 🔴 이게 이 테스트의 전부다 — 예전 코드는 여기서 **원격에 브랜치가 생겼다**
t "원격에 밀지 않았다"       "$(git ls-remote --heads origin 'refs/heads/fix/이미머지됨' | wc -l | tr -d ' ')" "^0$"

echo "▶ PR 이 MERGED 이고 올릴 게 이미 main 에 있을 때 (정상 종료)"
git switch -q main
git switch -qc fix/이미반영됨
GH_STATE=MERGED GH_NUM=30 ./scripts/branch-finish.sh >"$TMP/o2.txt" 2>&1; RC2=$?
t "성공으로 끝난다"          "$RC2"                                       "^0$"
t "이미 main 에 있다고 말한다" "$(grep -c '이미 origin/main 에 있습니다' "$TMP/o2.txt")" "^[1-9]"

echo "▶ PR 이 아직 없을 때 (평소 경로 — 밀어야 한다)"
git switch -q main
git switch -qc fix/새작업
echo 새것 > c.txt
git add c.txt && git commit -qm "새 커밋"
GH_STATE= ./scripts/branch-finish.sh --push-only >"$TMP/o3.txt" 2>&1; RC3=$?
t "밀린다"                  "$RC3"                                        "^0$"
t "원격에 도달한다"          "$(git ls-remote --heads origin 'refs/heads/fix/새작업' | wc -l | tr -d ' ')" "^1$"

[ $FAIL -eq 0 ] && echo "✅ 전부 통과" || { echo "❌ 실패 있음"; exit 1; }
