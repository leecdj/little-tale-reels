---
adr: 0718
status: accepted
date: 2026-10-18
topic: pipeline
supersedes: 0713 정정 절의 「본 체크아웃이 main 이 아니면 첫 줄에서 멈춘다」 (그 한 줄만)
superseded-by:
builds-on: 0713 (조종간은 레포에 산다 · 정정 D5 러너 = 앱 예약 작업) · 0205 (깨끗한 워크트리 ≠안 쓰는 워크트리) · 0236 (워크트리에서 태어난 산출물은 집으로)
---

# ADR-0718: 러너는 자기 워크트리에서 돈다 — 본 체크아웃의 브랜치에 기대지 않는다

## Context

2026-10-16 저녁에 조종간 러너(`cockpit-runner` · 앱 예약 작업)가 섰다. 첫 줄 규칙은 「본 체크아웃(`~/dev/little-tale-marketing`)이
`main` 이 아니면 멈추고 띠에 🔴」였다(ADR-0713 정정). 옛 스크립트로 굽거나 없는 스크립트를 부르는 사고를 막으려는 규칙이었고
그 자체는 맞았다.

실측 2026-10-18 19:48: 러너는 이틀간 **48번** 돌았고 **48번 다 첫 줄에서 멈췄다.** 본 체크아웃은 다른 세션의 브랜치
`feat/profile-link-goes-live`(미커밋 91개 · main 보다 590 커밋 뒤)에 그대로 서 있었고, 거기엔 러너가 부르는 스크립트가 아예 없다.
제안자(`cockpit-propose`)도 같은 자리에서 멈췄다. 사장님께 두 번 「그 세션에게 main 으로 돌려 달라고」 넘겼지만 그 세션은 떠
있지 않았고, 미커밋 91개는 남의 것이라 이 세션이 옮길 수 없었다(CLAUDE.md 커밋 위생 2). 결과: **조종간에 데이터가 한 번도 안
흘렀다.** 사장님 질문 「데이터 실시간으로 왜 다 연결 안 돼 있어」가 그 답이다.

병의 뿌리는 러너가 **남이 쓰는 공유 상태**(본 체크아웃의 브랜치)에 기댔다는 것이다. 공유 상태는 다른 세션의 사정에 따라
며칠이고 그대로일 수 있고, 러너는 그걸 바꿀 권한이 없다(바꾸면 안 된다).

## Decision

### D1. 러너·제안자는 전용 워크트리 `.claude/worktrees/cockpit-main` 에서 돈다
브랜치 `runner-main`(origin/main 추적). 레포 **안** `.claude/worktrees/` 에 판다(§세션이 여럿이다 7 · 훅·설정·`.env` 가 따라온다 ·
`worktree-attach.sh`). 없으면 러너가 **직접 만든다** — 자기 것이라서. 본 체크아웃의 브랜치는 보지도 만지지도 않는다.

### D2. 매 실행 첫 줄에서 `fetch` + `merge --ff-only origin/main` 으로 맞춘다 — 러너가 쓰는 유일한 git
커밋·푸시·브랜치 전환은 없다(ADR-0713 정정 「러너는 git 을 안 쓴다」는 이 한 줄만 예외로 넓힌다). ff-only 가 실패하면(추적 파일이
손으로 바뀜 · 갈라짐) 띠에 🔴 를 쓰고 멈춘다 — 사람 세션이 본다.

### D3. 판정은 브랜치 «이름»이 아니라 **HEAD == origin/main** 이다
`ops/runner.sh` 첫 줄도 같다: `main` 이라는 이름이거나, HEAD 의 sha 가 `origin/main` 과 같으면 간다. 아니면 종료 9. 러너 스킬 §1 과
두 겹이다. 시험은 `LT_RUNNER_FAKE_BRANCH · LT_RUNNER_FAKE_HEAD · LT_RUNNER_FAKE_ORIGIN_MAIN` 으로 꾸민다(`ops/runner.test.sh`).

### D4. 러너가 만든 편의 산출물은 전부 그 워크트리에 산다
그림·클립·음성·완성본은 gitignore 라 다른 체크아웃엔 없다. `worktree-gc.sh` 는 유료 산출물이 있는 워크트리를 안 지운다(ADR-0205) ·
옮기려면 `return-artifacts.sh`(ADR-0236). 만들 때 `_link-worktree.sh` 가 본 체크아웃의 산출물을 복제해 오므로(실측 2026-10-18 ·
음성 693 · 그림 335) 기존 편의 폴더 상태도 거울에 바로 보인다.

### D5. 추적 파일 쓰기(`data/insights` · 캡처)는 러너가 커밋하지 않는다
`log-insight.py` 가 원장을 고치면 다음 ff-only 가 막힐 수 있다 → 🔴 → 사람 세션이 커밋한다(`events` 「커밋 필요」 · 편 폴더의
storyboard 와 같은 길). 이게 D2 의 값이다.
🔺 **2026-10-19 정정(P3 리뷰 C1):** 원장을 main 으로 보내는 주간 작업(`cockpit-ledger-commit`)이 머지 **뒤에** `cockpit-main` 의
`data/insights`·`data/episodes.json` 을 `checkout --` 로, `data/judgments` 를 `clean -fq` 로 맞춘다 — ff-only 는 같은 내용이라도 더러운
작업 사본이 있으면 거절한다. 그리고 판정기·귀속·대조는 **내용이 바뀐 블록만** 쓴다(`computed_at` 재도장 금지) — 매 실행 원장을 더럽히면 이 길이 매주 막힌다.

## Consequences

- 본 체크아웃이 어느 브랜치에 있든 러너·제안자는 돈다. 「본 체크아웃을 main 으로」는 더 이상 조종간의 선행 조건이 아니다.
- ~~🔴 **아직 본 체크아웃에 기대는 것**: P1 의 launchd 시계 셋~~ → **2026-10-19 시계도 `cockpit-main` 으로 옮겼다**(설계서 §3-9 D1 ·
  `ops/install-schedule.sh --job all --repo <cockpit-main>`). 원장(`data/insights`)과 `data/episodes.json` 은 거기 산다(커밋 안 된 채) —
  Aside(사용자가 쓰는 다른 AI 개발 환경 · 사람이 아님) 가 읽는 경로도 거기다. main 커밋은 주간 전용 작업 `cockpit-ledger-commit`(월 08:00)이 새 워크트리에 복사해 보낸다(§3-9 D5).
  이제 **본 체크아웃의 브랜치에 기대는 것은 없다.**
- 워크트리가 둘(본 체크아웃 · cockpit-main)에서 같은 편 폴더를 가질 수 있다 — 러너가 만든 편은 cockpit-main 에만 있다. 사람 세션이
  그 편을 이어받을 때는 `cockpit-main` 에서 보거나 `return-artifacts.sh` 로 가져온다.

## Alternatives

| 안 | 왜 안 택했나 |
|---|---|
| **본 체크아웃을 이 세션이 main 으로 돌린다** | 미커밋 91개가 남의 것이다(커밋 위생 2). stash 로 치우는 것도 남의 상태를 바꾸는 일이라 사장님 확인이 먼저고, 그 사이 데이터는 또 안 흐른다 |
| **detached HEAD 로 origin/main 을 체크아웃** | 캡처가 원장을 고치면 다음 체크아웃이 막히고, 브랜치가 없어 사람 세션이 이어받기 어렵다. 추적 브랜치 + ff-only 가 같은 안전을 주면서 상태가 보인다 |
| **러너가 git 을 전혀 안 쓴다(ADR-0713 정정 그대로)** | 그러면 코드를 맞출 길이 없어 또 남의 체크아웃에 기댄다 — 바로 이 사고다. ff-only 한 줄만 연다 |
| **본 체크아웃 안 보고 그냥 돈다** | 옛 스크립트로 굽는 사고를 다시 연다. 판정을 «이름»에서 «HEAD == origin/main»으로 바꾸는 게 답이지 판정을 없애는 게 아니다 |
