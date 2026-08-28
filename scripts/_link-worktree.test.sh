#!/usr/bin/env bash
# _link-worktree.sh 검증 — **워크트리에 원장의 «짝»이 따라오는가.**
#
# 🔴 왜 생겼나 (2026-08-28 실측):
#   새 워크트리에서 `scripts/speech-rate.py --measure` 가 「잰 행이 0개」로 죽었다.
#   원장(`voice/.lines.json`)은 추적되는데 그 짝인 `voice/*.mp3` 는 `.gitignore` 의
#   `*.mp3` 에 걸려 `git worktree add` 가 안 가져왔기 때문이다. 사람이 손으로 293개를
#   이어서 넘어갔다. CLAUDE.md §「세션이 여럿이다」 8 의 `.env` 사례와 **같은 병**이고,
#   그때 심은 기계가 `.env` 한 자리에만 있어서 그대로 재발했다.
#
# 이 테스트가 지키는 것 넷:
#   ① 두 길(`branch-start.sh --worktree` · `worktree-attach.sh`)이 **둘 다** 잇는다
#      — 한쪽만 고치면 다른 길로 같은 사고가 난다.
#   ② 가져온 산출물이 `git status` 를 **안 더럽힌다** (더럽히면 `branch-finish.sh` 가 막힌다)
#   ③ 링크가 아니라 **복제**다 — 워크트리에서 덮어써도 본 체크아웃의 마스터가 안 뚫린다.
#      (링크였다면 `gen-voice-onetake.py` 의 ffmpeg 한 줄이 본 체크아웃을 고친다)
#   ④ 대본이 갈린 편은 **안 가져오고 말한다** — 「낡은 그림 위에 새 대본」은 안 터진다.
#
# 망을 안 쓴다: 로컬 bare 레포를 origin 으로 세우고 **이 레포의 `.gitignore` 를 그대로** 얹는다.
set -uo pipefail
cd "$(dirname "$0")/.."
ROOT="$PWD"
FAIL=0
TMP="$(mktemp -d "${TMPDIR:-/tmp}/lt-linkwt.$$.XXXXXX")"; trap 'rm -rf "$TMP"' EXIT
t() { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi; }

# ── 샌드박스 레포 ───────────────────────────────────────────────────────
git init -q --bare "$TMP/origin.git"
git -c init.defaultBranch=main init -q "$TMP/main"
cd "$TMP/main"
MAIN="$PWD"
git config user.email t@example.invalid; git config user.name 테스트
git config commit.gpgsign false
mkdir -p scripts
cp "$ROOT/scripts/branch-start.sh" "$ROOT/scripts/worktree-attach.sh" \
   "$ROOT/scripts/_link-env.sh" "$ROOT/scripts/_link-worktree.sh" scripts/
cp "$ROOT/.gitignore" .            # 🔴 진짜 .gitignore 로 본다 — 검증 대상이다

# ── 편 폴더 셋 — 이 레포처럼 **한글 이름**으로 만든다 (§9 ② 한글 경로 함정) ──
#  · 한글편   : 추적 원장 + 안 추적 짝  → 가져와야 한다
#  · 갈린편   : 브랜치가 원장을 고친 편 → 안 가져와야 한다
#  · 미추적편 : 본 체크아웃에만 있는 편 → 폴더를 **만들지도** 말아야 한다
mkdir -p output/drafts/한글편/voice output/drafts/한글편/scenes output/drafts/한글편/frames
mkdir -p output/drafts/갈린편/voice
echo '{"lines":[{"id":"0-0"}]}' > output/drafts/한글편/voice/.lines.json
echo '아이가 문 앞에 선다'        > output/drafts/한글편/scenes/cut0.prompt.txt
echo '{"assets":"deadbeef"}'      > output/drafts/한글편/frames/.manifest.json
echo '캡션 한 줄'                  > output/drafts/한글편/caption.txt
echo '{"lines":[{"id":"0-0"}]}' > output/drafts/갈린편/voice/.lines.json
git add .gitignore scripts/branch-start.sh scripts/worktree-attach.sh \
        scripts/_link-env.sh scripts/_link-worktree.sh \
        output/drafts/한글편/voice/.lines.json \
        output/drafts/한글편/scenes/cut0.prompt.txt \
        output/drafts/한글편/frames/.manifest.json \
        output/drafts/한글편/caption.txt \
        output/drafts/갈린편/voice/.lines.json
git commit -qm init
git remote add origin "$TMP/origin.git"
git push -q origin HEAD:main
git fetch -q origin

# ── 본 체크아웃의 **안 추적되는 산출물** ────────────────────────────────
echo "GEMINI_API_KEY=sk-테스트-키" > .env
echo 음성0 > output/drafts/한글편/voice/v-0-0.mp3
echo 음성1 > output/drafts/한글편/voice/v-1-0.mp3
echo 그림0 > output/drafts/한글편/scenes/cut0.png
echo 프레임 > output/drafts/한글편/frames/f-0.png     # 🔴 일부러 안 가져오는 것
echo 음성갈림 > output/drafts/갈린편/voice/v-0-0.mp3
mkdir -p output/drafts/미추적편/scenes
echo 그림 > output/drafts/미추적편/scenes/cut0.png     # 폴더째 안 추적 — 부활 금지

t "샌드박스가 깨끗하다" "$(git status --porcelain | wc -l | tr -d ' ')" "^0$"

# ══ ① branch-start.sh --worktree ═══════════════════════════════════════
echo "▶ branch-start.sh --worktree 로 딴다"
./scripts/branch-start.sh feat/짝가져오기 --worktree >"$TMP/o1.txt" 2>&1; RC=$?
WT="$MAIN/.claude/worktrees/짝가져오기"

t "성공한다"                 "$RC"                                              "^0$"
t "음성 짝이 온다"            "$([ -f "$WT/output/drafts/한글편/voice/v-0-0.mp3" ] && echo 있음)" "^있음$"
t "음성 짝이 전부 온다"        "$(ls "$WT/output/drafts/한글편/voice/"*.mp3 2>/dev/null | wc -l | tr -d ' ')" "^2$"
t "장면 그림도 온다"           "$([ -f "$WT/output/drafts/한글편/scenes/cut0.png" ] && echo 있음)" "^있음$"
t "내용이 본 체크아웃 것이다"   "$(cat "$WT/output/drafts/한글편/voice/v-0-0.mp3" 2>/dev/null)"    "^음성0$"
t ".env 는 여전히 온다"        "$([ -L "$WT/.env" ] && echo 링크)"                "^링크$"
t "몇 개 가져왔는지 말한다"     "$(grep -c '본 체크아웃에서 가져왔습니다' "$TMP/o1.txt")" "^1$"

# 🔴 프레임은 **게이트의 입력**이다. 미리 깔아 두면 내 렌더가 조용히 실패해도 통과한다
t "frames 는 안 가져온다"      "$([ -e "$WT/output/drafts/한글편/frames/f-0.png" ] && echo 있음 || echo 없음)" "^없음$"
# 🔴 채우는 것이지 되살리는 게 아니다 — 그 브랜치에 없는 편을 만들면 안 된다
t "없는 편은 안 만든다"        "$([ -e "$WT/output/drafts/미추적편" ] && echo 있음 || echo 없음)" "^없음$"

# ── ② git status 를 안 더럽히는가 ───────────────────────────────────────
t "워크트리가 깨끗하다"        "$(git -C "$WT" status --porcelain | wc -l | tr -d ' ')" "^0$"
t "gitignore 가 mp3 를 잡는다"  "$(git -C "$WT" check-ignore -q output/drafts/한글편/voice/v-0-0.mp3 && echo 무시됨)" "^무시됨$"
t "gitignore 가 png 를 잡는다"  "$(git -C "$WT" check-ignore -q output/drafts/한글편/scenes/cut0.png && echo 무시됨)" "^무시됨$"
t "본 체크아웃도 깨끗하다"      "$(git -C "$MAIN" status --porcelain | wc -l | tr -d ' ')" "^0$"

# ── ③ 링크가 아니라 복제인가 — 덮어써도 본 체크아웃이 안 뚫리는가 ──────────
V0="$WT/output/drafts/한글편/voice/v-0-0.mp3"
t "심볼릭 링크가 아니다"       "$([ -L "$V0" ] && echo 링크 || { [ -f "$V0" ] && echo 복제; })" "^복제$"
echo 워크트리가덮어씀 > "$WT/output/drafts/한글편/voice/v-0-0.mp3"
t "본 체크아웃 마스터가 안 바뀐다" "$(cat "$MAIN/output/drafts/한글편/voice/v-0-0.mp3")" "^음성0$"

# ══ ④ 다시 불러도 남의 파일을 안 덮는다 ═══════════════════════════════════
echo "▶ 같은 워크트리에 다시 잇는다"
echo 음성2 > "$MAIN/output/drafts/한글편/voice/v-2-0.mp3"
. "$MAIN/scripts/_link-worktree.sh"
lt_link_worktree "$WT" >"$TMP/o2.txt" 2>&1

t "이미 있는 건 안 덮는다"     "$(cat "$WT/output/drafts/한글편/voice/v-0-0.mp3")"  "^워크트리가덮어씀$"
t "새로 생긴 건 가져온다"      "$(cat "$WT/output/drafts/한글편/voice/v-2-0.mp3" 2>/dev/null)" "^음성2$"
t ".env 는 두 번 안 잇는다"    "$(grep -c '이미 있습니다' "$TMP/o2.txt")"           "^1$"

# ══ ⑤ worktree-attach.sh 도 같은 걸 한다 + 갈린 편은 건너뛴다 ═════════════
echo "▶ 원장이 갈린 브랜치를 worktree-attach 로 연다"
cd "$MAIN"
git switch -qc feat/갈림
echo '{"lines":[{"id":"0-0"},{"id":"0-1"}]}' > output/drafts/갈린편/voice/.lines.json
git add output/drafts/갈린편/voice/.lines.json
git commit -qm "갈린편 원장을 고친다"
git push -q origin feat/갈림
git switch -q main
git branch -qD feat/갈림
git fetch -q origin

./scripts/worktree-attach.sh feat/갈림 >"$TMP/o3.txt" 2>&1; RC3=$?
WT2="$MAIN/.claude/worktrees/갈림"

t "attach 가 성공한다"        "$RC3"                                            "^0$"
t "attach 도 짝을 가져온다"    "$([ -f "$WT2/output/drafts/한글편/voice/v-0-0.mp3" ] && echo 있음)" "^있음$"
t "attach 도 .env 를 잇는다"   "$([ -L "$WT2/.env" ] && echo 링크)"               "^링크$"
t "갈린 편은 안 가져온다"      "$([ -e "$WT2/output/drafts/갈린편/voice/v-0-0.mp3" ] && echo 있음 || echo 없음)" "^없음$"
t "갈린 편을 말한다"           "$(grep -c '추적 원본이 달라 안 가져왔습니다' "$TMP/o3.txt")" "^1$"
t "attach 워크트리도 깨끗하다"  "$(git -C "$WT2" status --porcelain | wc -l | tr -d ' ')" "^0$"

# ══ ⑥ 판정 단위는 «편»이 아니라 **산출물이 든 폴더**다 ═════════════════════
# 🔴 편 단위로 보면 같은 편의 `caption.txt` 한 줄이 갈렸다는 이유로 멀쩡한 음성을
#    통째로 버린다 (실측: 이 레포 12편 중 6편이 그렇게 걸렸다). 짝이 되는 원본은
#    `voice/.lines.json` 이지 `caption.txt` 가 아니다.
echo "▶ 편 루트만 갈렸을 때 (음성은 와야 한다)"
cd "$MAIN"
echo '캡션을 고쳤다' > output/drafts/한글편/caption.txt          # 안 커밋 · 편 루트
./scripts/branch-start.sh feat/루트만갈림 --worktree >"$TMP/o4.txt" 2>&1
WT3="$MAIN/.claude/worktrees/루트만갈림"

t "옆 폴더 변경은 안 막는다"   "$([ -f "$WT3/output/drafts/한글편/voice/v-0-0.mp3" ] && echo 있음 || echo 없음)" "^있음$"

# ══ ⑦ 같은 폴더의 원본이 갈리면 건너뛴다 ═════════════════════════════════
echo "▶ 원장 자체가 안 커밋된 채로 갈렸을 때"
cd "$MAIN"
echo '{"lines":[{"id":"0-0"},{"id":"9-9"}]}' > output/drafts/한글편/voice/.lines.json   # 안 커밋
./scripts/branch-start.sh feat/원장갈림 --worktree >"$TMP/o5.txt" 2>&1
WT4="$MAIN/.claude/worktrees/원장갈림"

t "안 커밋된 원장은 막는다"    "$([ -e "$WT4/output/drafts/한글편/voice/v-0-0.mp3" ] && echo 있음 || echo 없음)" "^없음$"
t "그것도 말한다"              "$(grep -c '추적 원본이 달라 안 가져왔습니다' "$TMP/o5.txt")" "^1$"
t "그래도 그림은 온다"         "$([ -f "$WT4/output/drafts/한글편/scenes/cut0.png" ] && echo 있음 || echo 없음)" "^있음$"

[ $FAIL -eq 0 ] && echo "✅ 전부 통과" || { echo "❌ 실패 있음"; exit 1; }
