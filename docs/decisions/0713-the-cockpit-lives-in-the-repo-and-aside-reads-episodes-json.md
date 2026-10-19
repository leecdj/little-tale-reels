---
adr: 0713
status: accepted
date: 2026-10-16
topic: pipeline
supersedes:
superseded-by:
partially-superseded-by: 0718 (정정 절의 「본 체크아웃이 main 이 아니면 첫 줄에서 멈춘다」 한 줄 · 러너는 자기 워크트리에서 돈다)
builds-on: 0481 (운영실 · D1 공장은 안 고친다 · D6 자율성) · 0712 (Buffer 가 증인) · 0186 (적재 = 승인)
---

# ADR-0713: 조종간은 레포에 산다 — Aside 는 `data/episodes.json` 을 읽는다

## Context

사장님 요구 (2026-10-16 저녁): 「대본까지 이 대시보드에서 제안해 주고, 그 대시보드에서 내가 승인하면 그림과 영상까지 다
진행하고, 그 진행 상황을 내가 보고 싶고, 각 릴스 성과별로 분석해서 릴스 영상과 같이 한눈에」. 같은 날 오후의 설계 v1 은
「관제탑 = 보기 · 새 UI 는 안 짓는다」였다 — **뒤집는다.** 관제탑은 **조종간**이다.

같은 날 Aside(사장님의 다른 AI 조수)에게 열여섯을 물었다. 답(20시): Aside 의 운영 화면은 **정적 HTML + 자기 폴더의 JSON 둘**
이고 Aside 정기 작업이 브라우저로 Buffer·인스타·`/admin` 을 읽어 손으로 채운다 — 시트도 레포 파일도 DB 도 안 읽는다.
그리고 Aside 스스로 **「승인 → 실행 → 진행」은 레포 쪽 화면이 맡는 게 안전하다**고 했다 — 제작을 실제로 돌리는 곳이 레포라서.
원하는 계약은 **JSON 파일 하나**(`data/episodes.json` · 꼴을 적어 줬다).

사장님은 설계서 v2 의 추천값을 그대로 받았다(20:40): 그림 승인 게이트 유지 · 맥 launchd 러너 · 조종간은 아티팩트로 시작해
제품 `/admin` 으로 · 유입을 1급 지표로.

## Decision

### D1. 레포 = 원장 · 실행 · 조종간
편의 상태(어디까지 갔나)를 **계산**하고, 승인을 받아 **공정을 돌리고**, 그 결과를 **쓰는** 곳은 이 레포다. 조종간(제안함 · 진행판 ·
성과판 · 오늘 띠)의 설계도는 2026-10-16 목업이다(설계서 §3-6).

### D2. Aside = 보기 + 캡처 손
Aside 는 편별 상태를 **읽어 보여 주고**, 인스타 앱에서만 나오는 숫자(릴스별 팔로우 · 프로필 방문)를 **적는다**. Aside 는 상태를
다시 계산하지 않는다(Aside 답 9). 공장도 큐도 바꾸지 않는다.

### D3. 계약은 `data/episodes.json` 하나다
```
{"generated_at", "episodes": [{"slug","ep","band","status","planned_at","buffer":{"post_id","status","channel_id"},
                                "posted_at","permalink","cover","metrics":{"views","reach","saves","shares","follows","profile_visits","skip_rate","measured_at"}}]}
```
- **파생물이다** — 원장이 아니다. 세 시계가 매번 다시 쓴다(`scripts/export-episodes.py`). `main` 에 커밋한다(Aside 가 로컬 파일을 읽는다).
  🔺 **2026-10-19**: 시계가 러너 워크트리로 옮겨 가서(ADR-0718 · 설계서 §3-9 D1) Aside 가 읽는 로컬 파일은
  `~/dev/little-tale-marketing/.claude/worktrees/cockpit-main/data/episodes.json` 이다. main 커밋은 주간(월 08:00 · `cockpit-ledger-commit`).
- **모르는 값은 `null`**(절대룰 7). **상태는 다섯 낱말**(계획 · 제작 중 · 예약 · 발행 · 삭제) — 11단계(설계서 §3-1)를 `fold_status()` 한 곳이 접는다.
- **EP 번호는 표시용**이다(겹침 15). 조인 키는 **슬러그 ← Buffer `post_id` ← 인스타 `shortcode`**.
- 조종간(A/B 어느 쪽이든)도 **같은 파일**을 읽는다 — 화면이 둘이어도 숫자는 한 벌이다.

### D4. 사람 자리는 셋 + 적재, 전부 조종간 안에
대본(①) · 그림(①-B) · 완성본(②) 승인과 적재(= 승인 · ADR-0186). **그림 승인은 남긴다**(2026-09-20 사장님 지시 · 그림은 덮어쓰기라
되돌릴 수 없고 틀린 그림이 크레딧을 태운다). 그 밖의 운영 손(슬롯 세기 · 큐 대조 · 수집 · 브리핑 · 캡처 묶기 · 보관)은 0 이다.

### D5. 승인이 곧 시작이다 — 러너는 맥 launchd 로 시작한다
승인함을 5분마다 읽어 **다음 공정 하나**를 돌리는 러너(`ops/runner.sh` · P2)는 맥 launchd 로 시작한다. 공장의 게이트(❌61 ·
ship-check 하드 · A29~33)는 러너 **안에서 그대로** 돈다 — 러너는 치지 않고 부른다. 2주 실측 뒤 밤에 빠지는 날이 많으면
원격(폰) 경로로 옮긴다(그때 `USER-TASKS.md` P3 higgsfield 토큰이 전제).

### D6. 조종간은 아티팩트로 시작해 제품 `/admin` 으로 옮긴다
A(아티팩트 + `db`)는 목업이 있고 이번 주에 선다. 종착지는 B(제품 `/admin` «마케팅» 탭 + Supabase) — 12-31 판정선(첫 결제)을
보려면 결제·유입과 **한 화면**이어야 하고, 맥 러너가 Supabase 를 바로 읽어 Claude 가 사이에 안 선다. B 는 `wonder-words-ai`
레포의 일이라 **ADR 로 넘기고 그쪽 세션이 짓는다**(남의 레인 · CLAUDE.md 커밋 위생 3).

## Consequences

- 「뭐가 나갔고 뭐가 남았는지」를 두 화면이 같은 파일에서 읽는다. Aside 의 손 채우기(하루 세 번 브라우저)가 줄어든다.
- 🔴 `data/episodes.json` 은 아직 `check-harness.py` CONTRACTS 표에 없다 — 표는 레포 안 읽는 쪽을 요구하는데 지금 읽는 쪽은
  Aside(밖)뿐이다. 조종간(P2)이 읽기 시작하면 그때 올린다.
- 🔴 워크트리에서 내보내면 폴더 상태가 «계획»으로 낮게 보인다(그림·클립·완성본은 gitignore). 시계는 본 체크아웃에서 돈다.
- 🔴 본 체크아웃이 `main` 이 아니면(2026-10-16 현재 554 커밋 뒤 · 다른 세션 브랜치) 18:30·19:30 시계가 부르는
  `reconcile-buffer.py` 가 거기 없다 — 이 ADR 이 main 에 가고 본 체크아웃이 main 으로 옮겨져야 시계 셋이 다 산다.

## Alternatives

| 안 | 왜 안 택했나 |
|---|---|
| **Aside 가 실행까지** | 제작을 돌리는 코드·게이트·크레딧이 레포에 있다. 실행 버튼이 코드와 떨어지면 게이트를 우회한다(Aside 도 같은 판단) |
| **구글 시트가 원장**(ADR-0481 D2) | 사람이 적은 칸이 다음 아침에 지워졌다(교훈 2). 시트는 보조로 남긴다 |
| **대본 승인 한 번으로 영상까지** | 그림 승인을 거두는 결정이 먼저다(사장님 지시 2026-09-20). 추천값으로 유지했고 사장님이 받았다 |
| **B 부터 짓는다** | 다른 레포라 이번 주에 안 선다. A 는 목업이 설계도라 하루~이틀이다 |

## 정정 — 2026-10-16 저녁 (D5 러너)

**D5 의 「맥 launchd 로 시작한다」는 틀렸다.** 승인함은 조종간 아티팩트의 `db` 안에 있고, 거기는 Claude(페이지 또는
`ArtifactData`)만 읽고 쓴다 — launchd 가 띄운 셸은 승인을 **볼 수 없다.** 그래서 러너는 **Claude 앱의 예약 작업**이다:

- `cockpit-runner` — `*/15 * * * *` · `.claude/skills/cockpit-runner/SKILL.md` 를 읽고 그 절차를 따른다. 승인(`approvals` pending)
  하나를 `running` 으로 선점하고 공정 하나를 돌린다 — 결정적인 조각(승인 기록 · 그림 굽기 · ship 표식 · 적재)은 `ops/runner.sh`,
  그림→완성본 구간은 `make-reel` Phase 5 ~ 6-9 를 그대로(판단 단계가 있어 셸 체인으로 박으면 공장 규칙을 우회한다).
  승인이 없으면 거울(`export-episodes.py --db-batch`)과 대조(`reconcile-buffer.py --json` → `today/strip`)만 하고 끝난다.
- `cockpit-propose` — `30 7 * * *` · `proposals` pending 이 3 미만이면 `performance-planner` → `reel-writer` → `check-storyboard.py`
  → `proposal-pack.py` 로 3편을 채운다.
- 🔴 **한계 = 앱이 켜져 있을 때만 돈다.** 꺼진 시간의 승인은 켠 뒤 처리된다. 조종간 머리의 「러너 N분 전」이 그 감시다.
- ~~🔴 **본 체크아웃이 `main` 이 아니면 첫 줄에서 멈추고** `today/strip` 에 🔴 를 쓴다~~ → **2026-10-18 갈음**: 러너는 본 체크아웃을 보지 않는다 —
  자기 워크트리(`cockpit-main`)를 ff-only 로 맞추고 HEAD == origin/main 인지만 본다([ADR-0718](0718-the-runner-runs-in-its-own-worktree.md) · 이틀 48번 멈춘 실측).
- **재검토 2026-10-30** — 2주 실측에서 밤에 빠지는 날이 잦으면 원격(폰) 경로나 상시 러너로 옮긴다. 그 판단은 `events/` 원장이 한다.

D5 의 「공장의 게이트는 러너 안에서 그대로 돈다 — 러너는 치지 않고 부른다」는 **그대로 산다.** 이 절이 D5 의 실행 주체만 갈음한다.

