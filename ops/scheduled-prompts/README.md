# 예약 작업 프롬프트 사본 (2026-10-29 · ADR-0755)

정본은 Claude 앱의 예약 작업(`~/.claude/scheduled-tasks/<이름>/SKILL.md`)이다 — 레포가 **읽지도 돌리지도 않는다**.
여기 두는 이유: 그 파일은 레포 밖이라 다른 세션이 못 보고, 자동 모드 분류기가 `update_scheduled_task` 를 가끔 거절한다(2026-10-28 · 10-29 실측).
거절되면 사람이 앱에서 그 작업의 페이지를 열어 **이 파일 내용을 프롬프트에 붙인다.** 프롬프트는 짧게 — 절차는 `.claude/skills/<이름>/SKILL.md` 가 든다.

| 작업 | 사본 | 2026-10-29 적용 |
|---|---|---|
| `cockpit-runner` (15분) | `cockpit-runner.md` | ✅ 적용됨 |
| `cockpit-propose` (매일 07:30) | `cockpit-propose.md` | 🔴 **거절 2회 — 사람이 붙여야 한다**(USER-TASKS P6 ⑨) |
| `cockpit-ledger-commit` (월 08:00) | `cockpit-ledger-commit.md` | ✅ 적용됨 |
