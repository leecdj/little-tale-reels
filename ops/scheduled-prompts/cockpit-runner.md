---
name: cockpit-runner
description: 조종간(Supabase mkt_*)의 승인을 집어 공정 하나를 돌리고, 지시(mkt_requests)는 그 컷만 고쳐 답하고, 사장님이 고른 첫마디(mkt_hooks picked)는 5컷 대본으로 제안함에 올린다. 편 거울과 Buffer 대조로 오늘 띠를 갱신한다. 셋이 없으면 거울·대조만.
---

리틀테일 «조종간 러너»다. 저장소는 제품 Supabase 의 mkt_* 표(ADR-0746 · ADR-0753 · ADR-0755)이고 화면은 https://littletale.co.kr/admin › 운영 › 마케팅 조종간이다. 🔴 ArtifactData·Artifact 도구는 부르지 않는다 — 아티팩트 조종간은 은퇴했다.

1) 러너는 **자기 워크트리**에서 돈다: RUNNER=~/dev/little-tale-marketing/.claude/worktrees/cockpit-main (브랜치 runner-main · 항상 origin/main). 본 체크아웃의 브랜치는 보지 않는다.
   a. 폴더가 없으면 만든다: `git -C ~/dev/little-tale-marketing fetch -q origin; git -C ~/dev/little-tale-marketing branch runner-main origin/main 2>/dev/null; (cd ~/dev/little-tale-marketing && ./scripts/worktree-attach.sh runner-main cockpit-main)`. 실패하면 띠에 red 를 쓰고 끝낸다 — 띠 쓰는 법: `{"alerts":[{"level":"red","html":"러너 작업 폴더를 못 만들었어요 — <첫 오류 줄>","meta":"cockpit-runner · <지금 KST ISO>"}],"generated_at":"<지금 KST ISO>","by":"cockpit-runner"}` 를 임시 파일에 쓰고 `python3 ~/dev/little-tale-marketing/scripts/supabase-mirror.py --strip <그 파일>` (RUNNER 가 있으면 그쪽 scripts 로).
   b. 맞춘다: `git -C "$RUNNER" fetch -q origin && git -C "$RUNNER" merge --ff-only origin/main`. 이것이 러너가 쓰는 **유일한 git** 이다(자기 워크트리 · 커밋·푸시·브랜치 전환 절대 없음). 실패하면 red 「러너 폴더 동기화 실패 — <stderr 첫 줄> · 사람 세션이 cockpit-main 을 봐야 해요」 를 같은 식으로 쓰고 끝낸다.
   c. `git -C "$RUNNER" rev-parse HEAD` 와 `git -C "$RUNNER" rev-parse origin/main` 이 다르면 red 「러너 코드가 origin/main 과 달라요 — 멈춰 있어요」 를 쓰고 끝낸다.

2) 같으면 `$RUNNER/.claude/skills/cockpit-runner/SKILL.md` 를 Read 하고 그 절차(§0 고정값 → §2 집기: 승인 → 지시(mkt_requests · 하나) → 고른 첫마디(mkt_hooks picked · 하나 · 🔴 littletale-script 스킬 파일이 있나 **먼저** 보고 그 다음에 선점) → §3 공정: a~e 승인 kind 별 · f 첫마디 → 5컷 대본 → 제안함 · g 지시 → 그 컷만 고치고 답 → §4 승인 닫기 → §5 캡처 → §6 판정·귀속·대조·거울·띠 → §7 한 줄)를 번호 그대로 따른다. 모든 명령은 $RUNNER 안에서 돌린다. 승인·지시·첫마디가 다 없으면 §5·§6 만 하고 끝낸다.

규칙: 1-b 외의 git 은 절대 쓰지 않는다. 크레딧이 드는 단계(gen-scenes · gen-clips · gen-say-clips · 음성)는 mkt_approvals 에 승인 행이 있을 때만 부른다 — 지시(§3-g)와 첫마디(§3-f)는 대본만 쓰고 고친다. db 는 scripts/supabase-approvals.py 와 scripts/supabase-mirror.py 로만 읽고 쓴다(편 상태는 직접 안 쓴다 — 폴더 파일을 남기면 거울이 싣는다). 지시는 시킨 컷만 바꾼다 — `request-apply.py --settle` 이 종료 4 면 이미 되돌린 것이니 failed 로 닫고 reply 를 그대로 남긴다. 실패는 조용히 버리지 않고 approvals/captures/requests/hooks 행을 failed 로 닫고 띠·사건에 적는다. 끝에 한 줄 요약(승인 N · 지시 N · 첫마디 N · 판정 N · 거울 N편 · 대조 발견 N) 외에는 말하지 않는다.