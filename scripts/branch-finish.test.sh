#!/usr/bin/env bash
# branch-finish.test.sh — **«막을 것만 막는가».**
#
# 🔴 못 박는 것 둘 (2026-08-27 추가):
#   ① 남의 untracked 가 널려 있어도 **내 것이 다 커밋됐으면 통과**한다.
#      이 레포는 세션이 여럿이라 워킹 트리가 늘 더럽다. 예전 코드는
#      `git status --porcelain` 전체를 보고 멈췄고, 그 안내(「커밋하고 다시
#      부르세요」)는 §커밋 위생 1 이 금지한 짓이었다 — 그래서 사람이 push·PR 을
#      손으로 밟았다(PR #60). **규칙 8 을 세우려던 가드가 규칙 8 을 막았다.**
#   ② **내 파일이 미커밋이면 막는다.** 좁히다가 원래 의도를 잃으면 안 된다 —
#      막는 이유는 «안 올라간 작업»을 만들지 않으려는 것이다.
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
tn() { if echo "$2" | grep -qF "$3"; then echo "  ✗ $1 — 있으면 안 됨: '$3'"; FAIL=1; else echo "  ✓ $1"; fi; }

# ── 가짜 gh — 상태를 $GH_STATE 로 준다 ──────────────────────────────
mkdir -p "$TMP/bin"
cat > "$TMP/bin/gh" <<'GH'
#!/usr/bin/env bash
# `gh pr list --head <br> --state all --json number|state --jq ...` 만 흉내낸다
# 🔴 **무엇으로 불렸는지 남긴다** — 그래야 «PR 을 새로 열었나»를 잴 수 있다.
#    안 남기던 때 회전 기능이 PR 단계를 건너뛰는 사고를 냈다(2026-09-30).
[ -n "${GH_LOG:-}" ] && echo "$*" >> "$GH_LOG"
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

echo "▶ PR 이 이미 MERGED 인데 커밋이 더 있을 때 — **옮겨 심는다** (2026-09-30 개정)"
# 🔴 **옛 계약은 «거부한다»였다.** 안내는 옳았지만 스크립트가 이미 아는 것을 사람에게
#    시키는 자리였고, 절대룰 8(«끝은 도착») 뒤로는 머지가 PR 을 닫으므로 **한 브랜치에
#    커밋을 두 번 얹을 때마다** 걸린다 — 실측 2026-09-30 하루에 다섯 번.
#    👉 이제 origin/main 에서 `<브랜치>-2` 를 따서 커밋을 얹고 **평소 경로로 이어간다.**
_ORIG_HEAD="$(git rev-parse HEAD)"
GH_STATE=MERGED GH_NUM=37 ./scripts/branch-finish.sh --push-only >"$TMP/o1.txt" 2>&1; RC=$?

t "거부하지 않는다 (옮겨 심고 이어간다)" "$RC"                                  "^0$"
t "PR 번호를 댄다"           "$(grep -c '#37' "$TMP/o1.txt")"                    "^[1-9]"
t "옮겼다고 말한다"          "$(grep -c '옮겼습니다' "$TMP/o1.txt")"             "^[1-9]"
t "«-2» 브랜치로 옮긴다"     "$(git rev-parse --abbrev-ref HEAD)"                "^fix/이미머지됨-2$"
t "origin/main 에서 새로 땄다" "$(git rev-list --count origin/main..HEAD)"       "^1$"
t "커밋 내용이 그대로 온다"   "$(git log -1 --pretty=%s)"                        "머지 뒤에 얹은 커밋"
# 🔴 옛 브랜치는 그대로 둔다 — 되돌릴 자리가 필요하다
t "옛 브랜치를 안 지운다"     "$(git rev-parse fix/이미머지됨)"                   "^$_ORIG_HEAD$"
# 🔴 옛 계약의 핵심은 지킨다 — **닫힌 PR 의 브랜치**에는 여전히 안 민다
t "닫힌 PR 브랜치엔 안 민다"  "$(git ls-remote --heads origin 'refs/heads/fix/이미머지됨' | wc -l | tr -d ' ')" "^0$"

# 🔴 **회전 뒤에 PR 을 «새로» 여는가** (2026-09-30 · 이 회전 기능이 낸 사고)
#    위 시험은 `--push-only` 라 ⑥(PR 단계)을 **한 번도 안 지났다.** 그래서 놓쳤다:
#    회전이 `PR_STATE` 를 안 지워서 ⑥ 의 `MERGED|CLOSED)` 칸이
#    「이 커밋들은 이미 origin/main 에 있습니다」를 찍고 **exit 0** 으로 끝났다.
#    실측: `chore/two-early-sends-are-gone-2` 가 push 까지 되고 «끝»이라고 답했는데
#    커밋은 main 에 없었다 — ⑥ 머리 주석이 경고한 그 거짓 성공(PR #21)의 재발이다.
echo "▶ 회전한 뒤에는 PR 을 새로 연다 (옛 PR 을 잊는다)"
git switch -q main
git switch -qc fix/회전뒤피알
echo 회전뒤 > r.txt
git add r.txt && git commit -qm "회전 뒤에도 PR 은 열려야 한다"
GH_LOG="$TMP/gh1.log" GH_STATE=MERGED GH_NUM=41 ./scripts/branch-finish.sh >"$TMP/o1b.txt" 2>&1 || true
t "«-2» 로 옮겼다"            "$(git rev-parse --abbrev-ref HEAD)"           "^fix/회전뒤피알-2$"
tn "«이미 main 에 있습니다»로 끝내지 않는다" "$(cat "$TMP/o1b.txt")" "이미 origin/main 에 있습니다"
t "PR 을 새로 연다"           "$(grep -c 'pr create' "$TMP/gh1.log")"        "^[1-9]"
t "새로 연다고 사람에게 말한다" "$(grep -c 'PR 은 \*\*새로 엽니다\*\*' "$TMP/o1b.txt")" "^[1-9]"

echo "▶ PR 이 MERGED 이고 올릴 게 이미 main 에 있을 때 (정상 종료)"
git switch -q main
git switch -qc fix/이미반영됨
GH_STATE=MERGED GH_NUM=30 ./scripts/branch-finish.sh >"$TMP/o2.txt" 2>&1; RC2=$?
t "성공으로 끝난다"          "$RC2"                                       "^0$"
t "이미 main 에 있다고 말한다" "$(grep -c '이미 origin/main 에 있습니다' "$TMP/o2.txt")" "^[1-9]"
# 🔴 **화석을 만들지 않는다** (2026-10-01 신설). 옛 코드는 §④ 가 «HEAD 가 조상이 아닐 때만»
#    돌아서 이 경우 그냥 지나갔고, §⑤ 의 `git push -u origin` 이 **조건 없이** 돌아
#    머지 때 지웠던 원격 브랜치를 **되살렸다.** 그러고도 §⑥ 이 exit 0 으로 «성공»이라 했다.
#    그 화석이 §커밋 위생 6 이 경고하는 자리다 — 다른 세션이 「머지됐는데 살아 있는 브랜치」로 본다.
t "화석 원격 브랜치를 안 만든다" "$(git ls-remote --heads origin 'refs/heads/fix/이미반영됨' | wc -l | tr -d ' ')" "^0$"

echo "▶ PR 이 아직 없을 때 (평소 경로 — 밀어야 한다)"
git switch -q main
git switch -qc fix/새작업
echo 새것 > c.txt
git add c.txt && git commit -qm "새 커밋"
GH_STATE= ./scripts/branch-finish.sh --push-only >"$TMP/o3.txt" 2>&1; RC3=$?
t "밀린다"                  "$RC3"                                        "^0$"
t "원격에 도달한다"          "$(git ls-remote --heads origin 'refs/heads/fix/새작업' | wc -l | tr -d ' ')" "^1$"

echo "▶ 🔴 남의 untracked 가 널려 있어도 내 것이 다 커밋됐으면 통과한다"
# 2026-08-27 의 그 모양 — 남의 세션이 흘려 둔 파일들이다(내가 add 하면 §커밋 위생 1 위반)
git switch -q main
git switch -qc fix/남의것이더럽힘
echo 내작업 > d.txt
git add d.txt && git commit -qm "내 커밋"
mkdir -p brand/assets/fonts data/shorts data/youtube
echo woff  > brand/assets/fonts/Jua.woff2
echo '{}'  > data/shorts/abc.json
echo '{}'  > data/youtube/def.json
GH_STATE= ./scripts/branch-finish.sh --push-only >"$TMP/o4.txt" 2>&1; RC4=$?

t "막지 않는다"              "$RC4"                                        "^0$"
t "원격에 도달한다"          "$(git ls-remote --heads origin 'refs/heads/fix/남의것이더럽힘' | wc -l | tr -d ' ')" "^1$"
t "남의 것은 경고로만 알린다" "$(grep -c '다른 세션 것일 수 있어' "$TMP/o4.txt")" "^[1-9]"
t "막는 판정을 안 내린다"     "$(grep -c '이 브랜치가 만진 파일' "$TMP/o4.txt")" "^0$"
t "내 것이 섞였을 때를 알려준다" "$(grep -c '내가 만진 게 있으면' "$TMP/o4.txt")" "^[1-9]"

echo "▶ 🔴 이 브랜치가 만진 파일이 미커밋이면 **막는다** (원래 의도)"
git switch -q main
git switch -qc fix/내것이미커밋
echo 1차 > e.txt
git add e.txt && git commit -qm "e 1차"
echo 2차 >> e.txt                      # 커밋 안 한 «내» 변경 — 밀면 안 올라간다
GH_STATE= ./scripts/branch-finish.sh --push-only >"$TMP/o5.txt" 2>&1; RC5=$?

t "막는다"                   "$RC5"                                        "^[1-9]"
t "내 파일을 지목한다"        "$(grep -c 'e\.txt' "$TMP/o5.txt")"           "^[1-9]"
t "안 올라간다고 말한다"      "$(grep -c '안 올라갑니다' "$TMP/o5.txt")"      "^[1-9]"
t "원격에 밀지 않았다"        "$(git ls-remote --heads origin 'refs/heads/fix/내것이미커밋' | wc -l | tr -d ' ')" "^0$"
git checkout -q -- e.txt               # 다음 케이스로 넘어가려면 되돌려야 한다

echo "▶ staged 인데 커밋 안 한 새 파일은 범위 밖이라도 막는다"
# add 했다는 건 이 세션이 올렸다는 뜻이다(§커밋 위생 1 이 남의 파일 add 를 금지하니까)
git switch -q main
git switch -qc fix/스테이지만하고잊음
echo 새것 > f.txt
git add f.txt && git commit -qm "f 커밋"
echo 잊은것 > g.txt
git add g.txt                          # 🔴 add 만 하고 커밋을 안 했다
GH_STATE= ./scripts/branch-finish.sh --push-only >"$TMP/o6.txt" 2>&1; RC6=$?

t "막는다"                   "$RC6"                                        "^[1-9]"
t "잊은 파일을 지목한다"      "$(grep -c 'g\.txt' "$TMP/o6.txt")"           "^[1-9]"
t "원격에 밀지 않았다"        "$(git ls-remote --heads origin 'refs/heads/fix/스테이지만하고잊음' | wc -l | tr -d ' ')" "^0$"

echo "▶ 🔴 올릴 커밋이 0인데 내 파일이 더러우면 — 밀지 말고 커밋부터 시킨다"
# 🔴 §① 의 «내 범위»는 `git diff origin/main...HEAD` 다. 커밋이 0이면 그게 **빈 배열**이라
#    staged 도 아닌 내 수정은 «남의 것일 수 있음»(경고만)으로 떨어진다 — 가드가 못 잡는다.
#    그 상태로 밀면 셋이 한꺼번에 난다: ⓐ 내 수정이 조용히 안 올라가고 ⓑ 화석이 남고
#    ⓒ 스크립트가 «성공»이라고 말한다. 하필 「더러우니 한 번 돌려 볼까」 싶은 상태다.
git reset -q                           # 🔴 앞 블록이 남긴 staged g.txt 를 턴다 — 안 털면 그걸로 막혀 이 케이스가 안 돈다
rm -f g.txt
git switch -q main
git switch -qc fix/커밋은없고더럽다
echo 안커밋한수정 >> a.txt            # 추적 중인 파일을 고쳤는데 커밋을 안 했다
GH_STATE= ./scripts/branch-finish.sh --push-only >"$TMP/o7.txt" 2>&1; RC7=$?
git checkout -q -- a.txt

t "원격에 밀지 않았다"        "$(git ls-remote --heads origin 'refs/heads/fix/커밋은없고더럽다' | wc -l | tr -d ' ')" "^0$"
t "올릴 게 없다고 말한다"     "$(grep -c '올릴 커밋이 없습니다' "$TMP/o7.txt")"  "^[1-9]"
t "커밋부터 하라고 말한다"    "$(grep -c '커밋하고 다시 부르세요' "$TMP/o7.txt")" "^[1-9]"
t "«성공»이라고 거짓말하지 않는다" "$RC7"                                      "^[1-9]"

[ $FAIL -eq 0 ] && echo "✅ 전부 통과" || { echo "❌ 실패 있음"; exit 1; }
