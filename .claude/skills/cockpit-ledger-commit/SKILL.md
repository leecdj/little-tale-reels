---
name: cockpit-ledger-commit
description: 러너 워크트리(cockpit-main)에 쌓인 원장(data/insights · data/judgments · data/episodes.json)을 주 1회 main 으로 보내는 전용 작업. 예약 작업 `cockpit-ledger-commit`(월 08:00)이 이 파일을 Read 하고 따른다. 「원장 커밋해」「주간 원장 올려」도 이 스킬. 이 작업만 git 을 쓴다 — 새 워크트리에 복사해 branch-finish. cockpit-main 의 git 상태는 절대 안 만진다.
---

# cockpit-ledger-commit — 원장 주간 커밋 (설계서 §3-9 D7 · ADR-0718 D5 · P3 Task 7)

**왜:** 시계 셋과 러너는 `cockpit-main` 에서 돌며 원장(`data/insights/*.json` · `data/judgments/*.json` · `data/episodes.json`)을 **커밋 없이** 고친다(ADR-0718 D5).
그 원장이 main 에 안 가면 다른 세션의 체크아웃은 낡은 숫자를 읽고, `rank-performance.py`·`performance-planner` 도 거기서 갈린다. 그래서 **주 1회** 이 작업이 보낸다.
**규칙:** 🔴 `cockpit-main` 에서 `git add`·`commit`·`checkout`·`stash` 를 **절대** 하지 않는다 — 러너의 ff-only 가 깨진다. 복사해서 **새 워크트리**에서 커밋한다.

## 절차

0. `CM=~/dev/little-tale-marketing/.claude/worktrees/cockpit-main` · `NOW=$(date '+%Y-%m-%dT%H:%M:%S+09:00')` · `DAY=$(date '+%Y-%m-%d')`.
   `CM` 이 없으면 끝(「러너 폴더가 없어요」 · 러너가 다음 실행에 만든다).
1. **바뀐 게 있나**: `git -C "$CM" status --porcelain -- data/insights data/judgments data/episodes.json` 이 비면 끝 — 「바뀐 원장 없음」 한 줄.
2. **새 워크트리**: `cd ~/dev/little-tale-marketing/.claude/worktrees/cockpit-main && ./scripts/branch-start.sh chore/ledger-$DAY --worktree` → 워크트리 `W=.claude/worktrees/ledger-$DAY`(출력의 경로를 그대로 쓴다). 🔴 `branch-start.sh` 는 origin/main 에서 딴다 — cockpit-main 의 브랜치가 아니다.
3. **복사**(cockpit-main → W · `cp -p`): `data/insights/*.json` · `data/judgments/*.json` · `data/episodes.json`. 🔴 `data/.cache/` 는 **안** 가져간다(파생물 · gitignore).
4. **커밋**(W 에서): 파일을 **이름으로** 추가한다 — 디렉터리 `git add` 는 훅이 막는다. 한글 경로라 셸 루프 대신:
   `git -C "$W" status --porcelain -z -- data/insights data/judgments data/episodes.json | python3 -c 'import sys;[print(l[3:]) for l in sys.stdin.read().split("\\0") if l]' | tr '\\n' '\\0' | xargs -0 git -C "$W" add --`
   메시지: 「원장 주간 커밋 — $DAY (cockpit-main → main · insights N · judgments M)」 + `Co-Authored-By: Claude …` 줄. 커밋할 게 0이면 워크트리를 `./scripts/worktree-gc.sh --apply` 가 아니라 **그대로 두고** 끝(사람이 본다).
5. **끝**: `cd "$W" && ./scripts/branch-finish.sh` → push → PR → 게이트 → **머지**. 게이트가 막으면(원장 C12 등) PR 은 열린 채 두고 `today/strip` 에 warn 「원장 주간 커밋 PR #N 이 게이트에 막혔어요 — 사람이 봐야 해요」 (ArtifactData · url `https://claude.ai/artifact/UarPsBvP2as3DbH6FugYY4` · if_version).
6. 머지되면 **cockpit-main 은 손대지 않는다** — 다음 러너 실행의 `merge --ff-only origin/main` 이 같은 내용을 받으므로 그대로 통과한다. 내용이 갈렸으면 러너가 🔴 를 띄우고 사람이 `git -C "$CM" checkout -- data/` 로 푼다.
7. `events/$DAY` 에 「원장 주간 커밋 PR #N · 머지 <sha>」 한 줄 · 요약 한 줄 「원장 커밋 $DAY · insights N · judgments M · PR #N 머지」.

## 함정
- 🔴 **cockpit-main 에서 git 쓰기 금지** — 복사본에서만. 러너와 같은 폴더를 만지면 둘 다 멈춘다.
- 🔴 `data/.cache/` · `output/` 은 안 가져간다 — 편 폴더 커밋은 사람 세션(러너 §3-c 「커밋 필요」)의 일이다.
- 게이트가 원장 파일로 막는 일은 드물지만(C12 · score-rules) 막히면 **고치지 말고** PR 을 열어 둔 채 알린다.
