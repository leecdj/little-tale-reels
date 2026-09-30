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
# 🔴 **부르는 쪽이 source 하는 것까지 다 옮긴다** (2026-09-03 · 이 시험이 썩어 있었다).
#    `branch-start.sh` 가 ADR 번호 예약(ADR-0174)을 붙이며 `_adr_number.sh` 를 source 하게
#    됐는데 여기 목록은 안 늘었다. 그래서 샌드박스의 `branch-start.sh --worktree` 가
#    **첫 줄에서 죽었고**, 그 뒤 단언 8개가 「받음: ''」로 줄줄이 실패했다 —
#    시험이 **대상을 안 돌린 채 빨간불**이었다. 의존을 늘리면 여기도 늘린다.
cp "$ROOT/scripts/branch-start.sh" "$ROOT/scripts/worktree-attach.sh" \
   "$ROOT/scripts/_link-env.sh" "$ROOT/scripts/_link-worktree.sh" \
   "$ROOT/scripts/_adr_number.sh" "$ROOT/scripts/return-artifacts.sh" scripts/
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
# 🔴 `storyboard.json` 이 있어야 «편»이다 — 돌아오는 쪽(lt_return_artifacts)이 그걸 표식으로 쓴다
echo '{"meta":{"title":"한글//편"}}'  > output/drafts/한글편/storyboard.json
echo '{"lines":[{"id":"0-0"}]}' > output/drafts/갈린편/voice/.lines.json
git add .gitignore scripts/branch-start.sh scripts/worktree-attach.sh \
        scripts/_link-env.sh scripts/_link-worktree.sh \
        scripts/_adr_number.sh scripts/return-artifacts.sh \
        output/drafts/한글편/voice/.lines.json \
        output/drafts/한글편/scenes/cut0.prompt.txt \
        output/drafts/한글편/frames/.manifest.json \
        output/drafts/한글편/caption.txt \
        output/drafts/한글편/storyboard.json \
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

# ══ ⑧ 돌아오는 쪽 — 워크트리에서 «태어난» 편이 집에 오는가 (ADR-0236) ═══════
# 🔴 왜 (2026-09-03 실측): 이 파일은 **한 방향만** 이었다. 편이 워크트리에서 만들어지면
#    이진 산출물이 본 체크아웃에 한 번도 안 오고, 워크트리를 지우면 같이 죽는다.
#    예약된 릴스 세 편이 그렇게 됐고 되살릴 데가 없었다.
echo "▶ 워크트리에서 편이 태어난다"
cd "$MAIN"
git switch -q main
./scripts/branch-start.sh feat/태어난편 --worktree >"$TMP/o6.txt" 2>&1
WT5="$MAIN/.claude/worktrees/태어난편"

# 워크트리에서만 만든 편 — 추적되는 대본 + 안 추적되는 산출물 셋
mkdir -p "$WT5/output/drafts/새편/scenes" "$WT5/output/drafts/새편/voice" \
         "$WT5/output/drafts/새편/clips" "$WT5/output/drafts/새편/frames"
echo '{"meta":{"title":"새//편"}}' > "$WT5/output/drafts/새편/storyboard.json"
echo 새그림  > "$WT5/output/drafts/새편/scenes/cut0.png"
echo 새음성  > "$WT5/output/drafts/새편/voice/v-0-0.mp3"
echo 새클립  > "$WT5/output/drafts/새편/clips/cut0.mp4"
echo 새프레임 > "$WT5/output/drafts/새편/frames/f-0.png"
echo 새완성본 > "$WT5/output/drafts/새편/reel.mp4"
# 🔴 폴더만 있고 storyboard.json 이 없는 자리 — «편»이 아니므로 안 보내야 한다
mkdir -p "$WT5/output/drafts/편아님/scenes"
echo 잡그림 > "$WT5/output/drafts/편아님/scenes/cut0.png"
# 🔴 «다 구운 것»으로 만든다 — 회수는 60초 안에 쓰인 파일을 «굽는 중»으로 보고 건너뛴다.
#    시험이 방금 만든 파일은 전부 그 갈래에 걸리므로 시각을 뒤로 민다.
find "$WT5/output/drafts/새편" -type f -exec touch -t 202609010000 {} +

. "$MAIN/scripts/_link-worktree.sh"
lt_return_artifacts "$WT5" >"$TMP/o7.txt" 2>&1

t "태어난 편의 그림이 집에 온다"  "$(cat "$MAIN/output/drafts/새편/scenes/cut0.png" 2>/dev/null)" "^새그림$"
t "음성도 온다"                  "$(cat "$MAIN/output/drafts/새편/voice/v-0-0.mp3" 2>/dev/null)"  "^새음성$"
t "클립도 온다"                  "$(cat "$MAIN/output/drafts/새편/clips/cut0.mp4" 2>/dev/null)"   "^새클립$"
t "frames 는 안 온다"            "$([ -e "$MAIN/output/drafts/새편/frames/f-0.png" ] && echo 있음 || echo 없음)" "^없음$"
t "storyboard 없는 폴더는 안 온다" "$([ -e "$MAIN/output/drafts/편아님/scenes/cut0.png" ] && echo 있음 || echo 없음)" "^없음$"
t "여기서 태어났다고 말한다"      "$(grep -c '하나도 없던' "$TMP/o7.txt")"                         "^1$"
# 🔴 앞 단계(⑥·⑦)가 일부러 main 을 더럽혀 둔 상태다 — 「전부 깨끗한가」가 아니라
#    **보낸 것이 status 에 안 뜨는가**를 본다. 뜨면 다음 세션의 branch-finish 가 막힌다.
t "보낸 것이 status 에 안 뜬다"   "$(git -C "$MAIN" status --porcelain -- output/drafts/새편 | wc -l | tr -d ' ')" "^0$"
t "심볼릭 링크가 아니다"          "$([ -L "$MAIN/output/drafts/새편/scenes/cut0.png" ] && echo 링크 || echo 복제)" "^복제$"

# 🔴 완성본(`reel.mp4`)은 편 폴더 **루트**에 있다 — 제일 비싼데 초판에서 빠져 있었다
t "완성본이 집에 온다"           "$(cat "$MAIN/output/drafts/새편/reel.mp4" 2>/dev/null)"        "^새완성본$"

# ── ⑧-b 굽는 중일 수 있는 파일은 안 가져간다 (반쯤 쓰인 유일본이 앉으면 못 고친다) ──
echo 굽는중 > "$WT5/output/drafts/새편/scenes/cut9.png"      # 방금 쓴 것 = 60초 안
lt_return_artifacts "$WT5" >"$TMP/o7b.txt" 2>&1
t "막 쓰인 파일은 안 간다"        "$([ -e "$MAIN/output/drafts/새편/scenes/cut9.png" ] && echo 있음 || echo 없음)" "^없음$"
t "건너뛴 이유를 말한다"          "$(grep -c '굽는 중일 수 있습니다' "$TMP/o7b.txt")"               "^1$"
touch -t 202609010000 "$WT5/output/drafts/새편/scenes/cut9.png"
lt_return_artifacts "$WT5" >/dev/null 2>&1
t "다 구워지면 다음 번에 온다"     "$(cat "$MAIN/output/drafts/새편/scenes/cut9.png" 2>/dev/null)"  "^굽는중$"

# ── ⑨ 이미 있는 마스터는 안 덮는다 ─────────────────────────────────────
echo "▶ 본 체크아웃에 이미 있는 파일"
echo 워크트리판 > "$WT5/output/drafts/한글편/voice/v-0-0.mp3"
lt_return_artifacts "$WT5" >"$TMP/o8.txt" 2>&1
t "본 체크아웃 마스터가 안 바뀐다" "$(cat "$MAIN/output/drafts/한글편/voice/v-0-0.mp3")"          "^음성0$"

# ── ⑩ 비어 있지 않은데 원본이 갈렸으면 안 섞는다 ────────────────────────
# 🔴 반쯤 이 판, 반쯤 저 판인 폴더가 제일 나쁘다. 비어 있으면(위 ⑧) 갈렸어도 보낸다 —
#    0개는 «다시 못 굽는다»이고, 불일치는 검사기가 잡는다.
echo "▶ 원장이 갈린 편에 새 파일이 하나 더 있을 때"
cd "$MAIN"
echo '{"lines":[{"id":"바뀜"}]}' > output/drafts/한글편/voice/.lines.json    # 안 커밋 = 갈림
echo 섞이면안됨 > "$WT5/output/drafts/한글편/voice/v-9-9.mp3"
lt_return_artifacts "$WT5" >"$TMP/o9.txt" 2>&1
t "갈린 폴더엔 안 섞는다"        "$([ -e "$MAIN/output/drafts/한글편/voice/v-9-9.mp3" ] && echo 있음 || echo 없음)" "^없음$"
t "갈렸다고 말한다"              "$(grep -c '안 섞었습니다' "$TMP/o9.txt")"                        "^1$"
git -C "$MAIN" checkout -- output/drafts/한글편/voice/.lines.json

# ── ⑩-b 편 **루트**가 갈리면 완성본도 안 섞는다 ─────────────────────────
# 🔴 루트는 판정 단위가 «편» 그 자체다. `$ep/.` 로 대조하면 드리프트 목록에 없는 문자열이라
#    **판정을 아예 안 타고 조용히 통과한다** — 초판이 그랬다.
echo "▶ 편 루트가 갈렸을 때 (완성본이 이미 있는 편)"
cd "$MAIN"
echo '{"lines":[{"id":"0-0"}]}' > output/drafts/한글편/voice/.lines.json    # ⑩ 을 되돌린다
echo 본체크아웃완성본 > "$MAIN/output/drafts/한글편/reel.mp4"
echo '{"meta":{"title":"바뀐//제목"}}' > output/drafts/한글편/storyboard.json   # 안 커밋 = 루트 갈림
echo 워크트리완성본 > "$WT5/output/drafts/한글편/reel.mp4"
lt_return_artifacts "$WT5" >"$TMP/o9b.txt" 2>&1
t "갈린 루트의 완성본은 안 덮는다" "$(cat "$MAIN/output/drafts/한글편/reel.mp4")"                 "^본체크아웃완성본$"
t "루트도 갈렸다고 말한다"        "$(grep -c '안 섞었습니다' "$TMP/o9b.txt")"                      "^1$"
git -C "$MAIN" checkout -- output/drafts/한글편/storyboard.json

# ── ⑩-c 🔴 보낼 게 0개인 자리는 «세지도» 않는다 (2026-10-01) ───────────────
# 🔴 왜: 이 셈(`drift_n`·`born_n`)이 `$have`(본 체크아웃 쪽)만 보고 갈려서, 워크트리에 옮길
#    파일이 **한 개도 없는** 자리까지 「손으로 고르세요」로 올렸다. 고를 게 없는데 사람을 부른다.
#    실측: 세 세션이 각각 46·46·32 를 받았고 셋 다 고를 게 없었다. 🔴 두 세션의 워크트리가
#    **정반대**(`*.png` 0개 · 153개)인데 **같은 46** 이었다 — 이 수가 워크트리를 안 본다는 증거다.
# 🔴 **증분으로 잰다** — 앞 단계들이 이미 진짜 드리프트를 남겨 둔 상태라 절대값은 0 이 아니다.
# 🔴 판정 자리는 **편 루트**다. 하위폴더로 하면 안 잡힌다 — 본 체크아웃에 통째로 새 편이면
#    `git status` 가 폴더 하나(`output/drafts/격리편/`)로 **접어서** 내므로 드리프트 키가
#    루트까지만 생긴다(awk NF=4). 초판 시험이 여기서 헛돌았다.
# 🔴 문구를 세지 않고 **수를 읽는다** — 구현 문자열을 세는 시험은 구현이 바뀌면 거짓 반려한다.
driftn() { lt_return_artifacts "$1" 2>&1 | sed -n 's/.*🔺 \([0-9][0-9]*\) 곳은.*안 섞었습니다.*/\1/p' | head -1; }
echo "▶ 워크트리에 보낼 게 0개인데 본 체크아웃은 갈렸을 때"
D0="$(driftn "$WT5")"; D0="${D0:-0}"
mkdir -p "$WT5/output/drafts/격리편" "$MAIN/output/drafts/격리편"
echo '{"meta":{"title":"격리//편"}}' > "$WT5/output/drafts/격리편/storyboard.json"  # «편»의 표식
echo 집완성본  > "$MAIN/output/drafts/격리편/reel.mp4"    # 본 체크아웃엔 있다 (have=1)
echo 드리프트  > "$MAIN/output/drafts/격리편/drift.txt"   # 이 편을 «갈린» 것으로 만든다
# 워크트리엔 reel.mp4 가 없다 (mine=0) — 보낼 게 없으니 셀 자리가 아니다
D1="$(driftn "$WT5")"; D1="${D1:-0}"
t "0개인 자리는 안 센다"            "$((D1 - D0))"                                                "^0$"

# 대조군 — 같은 갈림인데 워크트리에 보낼 게 «있으면» 정확히 하나 는다 (막는 자리는 안 건드렸다)
echo 섞이면안됨 > "$WT5/output/drafts/격리편/reel.mp4"
touch -t 202609010000 "$WT5/output/drafts/격리편/reel.mp4"
D2="$(driftn "$WT5")"; D2="${D2:-0}"
t "있으면 그때는 하나 는다"          "$((D2 - D1))"                                                "^1$"
t "가드는 그대로 — 마스터를 안 덮는다" "$(cat "$MAIN/output/drafts/격리편/reel.mp4")"               "^집완성본$"

# ── ⑪ return-artifacts.sh 도 같은 걸 한다 (부르는 길이 둘이다) ──────────
echo "▶ return-artifacts.sh 로도 부른다"
echo 두번째그림 > "$WT5/output/drafts/새편/scenes/cut1.png"
touch -t 202609010000 "$WT5/output/drafts/새편/scenes/cut1.png"
( cd "$WT5" && ./scripts/return-artifacts.sh ) >"$TMP/o10.txt" 2>&1; RC10=$?
t "스크립트가 성공한다"          "$RC10"                                                          "^0$"
t "스크립트로도 온다"            "$(cat "$MAIN/output/drafts/새편/scenes/cut1.png" 2>/dev/null)"  "^두번째그림$"

# ── ⑪-b 🔴 카드뉴스 편도 «편»이다 (2026-09-04) ──────────────────────────
# 이 갈래가 없어서 워크트리에서 태어난 카드뉴스 지면이 **한 번도 집에 안 왔다.**
# 표식이 트랙마다 다르다 — 릴스는 `storyboard.json`, 카드뉴스·브리프는 `slides.json`.
# 장이 통째로 빠져도 안 터진다(릴스 편이 옆에서 잘 오니까) — 그래서 기계가 본다.
echo "▶ 카드뉴스 편(슬라이드+모션)도 집에 온다"
mkdir -p "$WT5/output/drafts/카드편/motion"
echo '[{"type":"brief-cover"}]' > "$WT5/output/drafts/카드편/slides.json"
echo 지면 > "$WT5/output/drafts/카드편/slide-0.png"
echo 모션 > "$WT5/output/drafts/카드편/motion/slide-7.mp4"
# 🔴 60초 안에 쓰인 파일은 «굽는 중»으로 보고 일부러 건너뛴다 — 시각을 옛날로 돌린다
touch -t 202609010000 "$WT5/output/drafts/카드편/slide-0.png" \
                      "$WT5/output/drafts/카드편/motion/slide-7.mp4"
lt_return_artifacts "$WT5" >"$TMP/o11.txt" 2>&1
t "슬라이드가 온다" "$(cat "$MAIN/output/drafts/카드편/slide-0.png" 2>/dev/null)"        "^지면$"
t "모션도 온다"     "$(cat "$MAIN/output/drafts/카드편/motion/slide-7.mp4" 2>/dev/null)" "^모션$"
# 🔴 storyboard.json 도 slides.json 도 없으면 «편»이 아니다 — 아무 폴더나 살리지 않는다
mkdir -p "$WT5/output/drafts/편아님"
echo 남의것 > "$WT5/output/drafts/편아님/slide-0.png"
touch -t 202609010000 "$WT5/output/drafts/편아님/slide-0.png"
lt_return_artifacts "$WT5" >/dev/null 2>&1
t "표식 없는 폴더는 안 가져온다" "$([ -e "$MAIN/output/drafts/편아님/slide-0.png" ] && echo yes || echo no)" "^no$"

# ── ⑫ 🔴 두 목록이 같은가 — worktree-gc ④ 와 LT_WT_RETURN ────────────────
# 한쪽만 늘리면 ⓐ gc 만 늘면 영영 못 지우는 워크트리가 생기고 ⓑ 여기만 늘면 안 보낸 채
# 지운다. 겉으로는 둘 다 «통과»라 안 터진다 — 그래서 기계가 본다.
# 🔴 루트(`*/reel.mp4`)도 센다 — 하위 폴더가 아니라 편 폴더 바로 밑이라 형태가 다르다.
GCPAT="$( { grep -oE "'\*/(scenes|clips|voice|motion)/\*\.[a-z0-9]+'" "$ROOT/scripts/worktree-gc.sh" \
             | tr -d "'" | sed -E 's|^\*/||; s|/|:|'
           # 편 폴더 **바로 밑**에 사는 것들 — 하위 폴더가 아니라 형태가 다르다
           grep -oE "'\*/(reel\.mp4|slide-\*\.png)'" "$ROOT/scripts/worktree-gc.sh" \
             | tr -d "'" | sed -E 's|^\*/|.:|'
         } | sort -u)"
RETPAT="$(printf '%s\n' "$LT_WT_RETURN" | awk -F: 'NF>=2 && $1!="" {print $1":"$2}' | sort -u)"
t "gc ④ 와 LT_WT_RETURN 이 같다" "$([ "$GCPAT" = "$RETPAT" ] && echo 같음 || printf 'gc=[%s] ret=[%s]' "$GCPAT" "$RETPAT")" "^같음$"

[ $FAIL -eq 0 ] && echo "✅ 전부 통과" || { echo "❌ 실패 있음"; exit 1; }
