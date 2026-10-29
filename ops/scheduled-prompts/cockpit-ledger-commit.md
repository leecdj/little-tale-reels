---
name: cockpit-ledger-commit
description: 러너 워크트리에 쌓인 원장(data/insights · data/judgments · data/episodes.json · data/hook-material · data/script-feedback)을 새 워크트리에 복사해 branch-finish 로 main 에 보낸다. 바뀐 게 없으면 끝.
---

리틀테일 «원장 주간 커밋» 작업이다. 러너 워크트리 CM=~/dev/little-tale-marketing/.claude/worktrees/cockpit-main 에 쌓인 원장 다섯 갈래(data/insights · data/judgments · data/episodes.json · data/hook-material · data/script-feedback)를 main 으로 보낸다. ArtifactData·Artifact 도구는 쓰지 않는다(ADR-0753) — 알림은 `python3 "$CM/scripts/supabase-mirror.py" --strip <json>` 으로 Supabase 띠(mkt_strip)에 쓴다.

1) CM 이 없으면 「러너 폴더가 없어요」 한 줄로 끝낸다. 있으면 `git -C "$CM" fetch -q origin && git -C "$CM" merge --ff-only origin/main` 으로 먼저 맞춘다(실패하면 「동기화 실패 — <첫 줄>」로 끝).
2) `$CM/.claude/skills/cockpit-ledger-commit/SKILL.md` 를 Read 하고 그 절차(§0~§7)를 번호 그대로 따른다. 핵심: cockpit-main 에서는 읽기와 위 ff-only, 그리고 머지 뒤 §6 이 정한 포인터 맞추기만 한다 · `branch-start.sh chore/ledger-<날짜> --worktree` 로 새 워크트리를 따서 원장 파일을 복사·커밋하고 `branch-finish.sh` 로 머지한다 · 바뀐 게 없으면 아무것도 만들지 않는다.
3) 게이트가 막으면 PR 을 열어 둔 채 띠에 warn 한 줄을 쓰고 끝낸다. 끝에 한 줄 요약(insights N · judgments M · 재료 K · 교정 J줄 · PR #N 머지 여부) 외에는 말하지 않는다.