# P3 보드 — 표·차트 · 시계 이사 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 조종간 성과판에 전체 편 표와 차트 셋을 붙이고, 멈춘 수집 시계를 러너 워크트리로 옮겨 매일 숫자가 다시 흐르게 한다.

**Architecture:** 시계 셋은 `cockpit-main`(ADR-0718)에서 돌고 원장을 거기 쓴다 · 러너 거울이 그 원장을 db 로 옮긴다(`account/snapshots` 문서 추가) · 페이지는 db 만 읽어 표·차트를 그린다(Chart.js 4.4.1 UMD · cdnjs) · 원장의 main 커밋은 주간 전용 작업이 `branch-start --worktree` + `branch-finish` 로 한다.

**Tech Stack:** bash 3.2 · python3 · launchd(`ops/install-schedule.sh --repo`) · claude.ai 아티팩트(db·assets·user) · Chart.js 4.4.1 · Claude 예약 작업.

**Spec:** `docs/superpowers/specs/2026-10-16-reel-ops-performance-os-design.md` §3-9 (2026-10-19 추가) · ADR-0713 · ADR-0718.

## Global Constraints

- **빈칸은 `null`**(절대룰 7) · 차트는 null 을 **그리지 않는다**(0 으로 그리지 않는다).
- **외부 스크립트는 cdnjs 고정 버전만**: `https://cdnjs.cloudflare.com/ajax/libs/Chart.js/4.4.1/chart.umd.min.js` (HTTP 200 실측 2026-10-19).
- **화면·알림 문장은 해요체.** 스크립트 로그는 기존 관례.
- **러너 워크트리 밖에서 시계를 걸지 않는다** — plist 의 `WorkingDirectory`·`ProgramArguments` 가 `cockpit-main` 을 가리켜야 한다(`--repo`).
- **러너·시계는 git 을 쓰지 않는다**(ADR-0718 의 ff-only 한 줄만 예외). 원장 커밋은 전용 주간 작업만.
- **커밋은 자기 파일만** · bash 3.2 · 파이썬은 임시 파일로 · 고정 이름 임시 파일 금지(`$$`).
- **ADR 번호는 받는다**(`adr-claim.sh`). 이 계획은 새 ADR 없이 ADR-0718 「Consequences」와 ADR-0713 D3 의 경로 한 줄만 고친다.

## Review Focus

1. **시계가 `cockpit-main` 의 추적 파일(`data/insights`)을 고친 뒤 main 이 같은 파일을 바꾸면** 러너의 ff-only 가 막힌다 — 띠에 🔴 가 서고 사람이 `git -C cockpit-main checkout -- data/insights` 뒤 다시 수집한다. → Task 1 문서(ADR-0718 Consequences) · Task 4 주간 커밋이 그 창을 좁힌다
2. **`account/snapshots` 문서가 이미 있는데 versions 지도에 없으면** 배치 전체가 거절된다(리뷰 #1 과 같은 병). → Task 2 `db_batches` 가 `account/snapshots` 키를 읽는 시험 · 러너 스킬 §6 이 `account` 컬렉션도 list 한다
3. **83편 표가 폰에서 가로로 터진다** → Task 3 `overflow-x:auto` 컨테이너 + `min-width:0` · 짝 시험이 문자열로 본다
4. **지표가 null 인 편이 차트에 0 으로 찍힌다**(절대룰 7) → Task 3 `chartData()` 가 null 을 건너뛰는 시험(node 로 함수만 돌린다)
5. **주간 커밋 작업이 러너와 같은 워크트리를 만진다** → Task 4 는 `branch-start --worktree` 로 **새** 워크트리에 복사해 커밋한다 · cockpit-main 은 읽기만

---

### Task 1: 시계 이사 — launchd 셋을 `cockpit-main` 에 건다

**Files:**
- Modify: `ops/install-schedule.sh`(필요하면 `--repo` 검증 한 줄) · `ops/install-schedule.test.sh`
- Modify: `docs/decisions/0718-the-runner-runs-in-its-own-worktree.md`(Consequences: 시계도 거기서) · `docs/decisions/0713-…json.md`(D3: Aside 경로 `cockpit-main/data/episodes.json`) · `docs/USER-TASKS.md`(P6 ① 삭제 · Aside 에게 경로 한 줄)

**Interfaces:**
- Consumes: `ops/install-schedule.sh --job all --repo <path>` (이미 있음 · plist 의 `WorkingDirectory`·`ProgramArguments` 에 `<path>` 가 박힌다)
- Produces: `~/Library/LaunchAgents/com.littletale.opsroom.{morning,preflight,postflight}.plist` 가 `cockpit-main` 을 가리킨다 · `cockpit-main/data/episodes.json` 이 매일 07:00 다시 써진다

- [ ] **Step 1: 시험** — `ops/install-schedule.test.sh` 에 단언: `--print-plist --job morning --repo /tmp/x` 출력에 `<string>/tmp/x/ops/room.py</string>` 와 `<key>WorkingDirectory</key><string>/tmp/x</string>` 가 있다(이미 있으면 그대로 · 없으면 추가).
- [ ] **Step 2: 실패 확인 / 통과 확인** — Run: `bash ops/install-schedule.test.sh` · Expected: PASS.
- [ ] **Step 3: 설치** — `cd <cockpit-main> && ./ops/install-schedule.sh --job all --repo "$PWD"` · Expected: 셋 다 「✅ 걸려 있음」 · `grep -c cockpit-main ~/Library/LaunchAgents/com.littletale.opsroom.*.plist` → 3개 파일 모두 ≥ 2.
- [ ] **Step 4: 한 바퀴** — `cd <cockpit-main> && python3 ops/room.py morning --dry-run` · Expected: 수집·대조·export 단계가 실패 없이 돈다(토큰 없음은 ⓘ 로 건너뜀).
- [ ] **Step 5: 문서** — ADR-0718 Consequences 의 「아직 본 체크아웃에 기대는 것」 줄을 「2026-10-19 시계도 cockpit-main 으로 옮겼다(설계서 §3-9 D1)」로 · ADR-0713 D3 에 「Aside 경로는 `.claude/worktrees/cockpit-main/data/episodes.json`(2026-10-19)」 한 줄 · USER-TASKS P6 ① 을 「Aside 에게 episodes.json 경로를 알려 주세요」 한 줄로.
- [ ] **Step 6: 커밋** — `git add ops/install-schedule.sh ops/install-schedule.test.sh docs/decisions/0718-the-runner-runs-in-its-own-worktree.md docs/decisions/0713-the-cockpit-lives-in-the-repo-and-aside-reads-episodes-json.md docs/USER-TASKS.md`.

---

### Task 2: 거울에 계정 문서 — `account/snapshots`

**Files:**
- Modify: `scripts/export-episodes.py` · `scripts/export-episodes.test.sh` · `.claude/skills/cockpit-runner/SKILL.md`(§6)

**Interfaces:**
- Produces: `build()` 결과에 `"account": {"snapshots": [...], "follow_attribution": {...}|null, "updated_at": ...}` 블록(`data/insights/_account.json` 그대로 · 없으면 `null`) — Aside 는 모르는 칸을 무시한다.
- Produces: `db_batches(episodes, existing, buffer_ok, account=None)` → `account` 가 있으면 첫 묶음에 `{"op": "set"|"update", "collection": "account", "doc_id": "snapshots", "data": account, "if_version"?}` 하나 추가. 기존 여부는 `existing.get("account/snapshots")`.
- `read_existing(path)` 는 `"account/snapshots": V` 키를 그대로 받는다(이미 str 키 전부 받는다).

- [ ] **Step 1: 시험** — `_account.json` 을 임시 루트에 두고 `build()` → `out["account"]["snapshots"][0]["followers"] == 47`; `db_batches(eps, {"account/snapshots": 4}, account=out["account"])` → 첫 묶음에 `collection == "account"` 항목이 **하나** · `op == "update"` · `if_version == 4`; `existing` 에 없으면 `set`; `_account.json` 없으면 `out["account"] is None` 이고 배치에 account 항목이 없다.
- [ ] **Step 2: 실패 확인** — Run: `bash scripts/export-episodes.test.sh` · Expected: 새 단언 3줄 ❌.
- [ ] **Step 3: 구현** — `build()` 끝에 `account` 블록 · `db_batches` 에 `account=None` 인자 · `main()` 이 `account=out.get("account")` 로 부른다.
- [ ] **Step 4: 통과 확인** — Run: `bash scripts/export-episodes.test.sh` · Expected: `PASS N FAIL 0`.
- [ ] **Step 5: 러너 스킬 §6** — 1 에 「`ArtifactData get account/snapshots` 도 한 번 — 있으면 그 `version` 을 지도에 `"account/snapshots": V` 로」 · 2 의 출력 설명에 「account 문서 1 포함」.
- [ ] **Step 6: 커밋** — `git add scripts/export-episodes.py scripts/export-episodes.test.sh .claude/skills/cockpit-runner/SKILL.md`.

---

### Task 3: 페이지 — 성과판 «표» 뷰 + 차트 셋

**Files:**
- Modify: `ops/cockpit/index.html` · `ops/cockpit/index.test.sh`
- Publish: `Artifact` url `https://claude.ai/artifact/UarPsBvP2as3DbH6FugYY4`(capabilities 생략 = 유지)

**Interfaces:**
- Consumes: `episodes` 구독(이미) · `db.doc("account/snapshots").onSnapshot` (새 구독 하나).
- Produces (페이지 안 순수 함수 · 시험이 node 로 부른다): `tableRows(pub)` → 정렬 가능한 행 배열 `{ep, slug, band, posted_at, views, reach, saves, shares, follows, follow_rate, visits, skip, tv, ending, status}` (null 은 null 그대로) · `chartReach(pub)` → `{labels:[EP…], reach:[…], median5:[…]}` (reach null 인 편은 **빠진다**) · `chartGates(pub)` → `[{x: reach, y: follow_rate, tv}]` (둘 다 숫자인 편만) · `chartAccount(snapshots)` → `{labels:[measured_at…], followers:[…], visits:[…]}`.
- 화면: 성과판 머리에 «카드 | 표 | 차트» 세그먼트(상태는 localStorage try/catch) · 표는 `<div class="tablewrap" style="overflow-x:auto">` 안 · 머리 클릭 정렬(숫자 desc 기본 · null 은 맨 뒤) · 차트는 `<canvas>` 셋 · Chart.js 는 `<script src="https://cdnjs.cloudflare.com/ajax/libs/Chart.js/4.4.1/chart.umd.min.js">` 를 인라인 스크립트 **앞**에 · 로드 실패(`window.Chart` 없음)면 차트 자리에 「차트 라이브러리를 못 불러왔어요」 한 줄.
- 순수 함수는 `window.LT = {tableRows, chartReach, chartGates, chartAccount}` 로 노출하고 `typeof module!=='undefined'` 면 `module.exports` 도 — 시험이 추출해 node 로 돌린다.

- [ ] **Step 1: 시험** — `index.test.sh` 에 ① 문자열: `Chart.js/4.4.1/chart.umd.min.js` · `doc("account/snapshots")` · `class="tablewrap"` · `overflow-x:auto` ② node: 스크립트 추출 후 `LT.chartReach([{m:{reach:N},ep:1,posted_at:'2026-01-01'},{m:{reach:null},ep:2,posted_at:'2026-01-02'}])` → `labels.length == 1`(null 편 빠짐) · `LT.tableRows` 가 `follow_rate` 를 `follows/reach*N` 소수 2자리로, reach null 이면 `null` · `LT.chartGates` 가 둘 다 숫자인 편만.
- [ ] **Step 2: 실패 확인** — Run: `bash ops/cockpit/index.test.sh` · Expected: 새 단언 ❌.
- [ ] **Step 3: 구현** — 뷰 세그먼트 · 표 · 차트 셋 · 순수 함수 넷 · 테마 토큰으로 차트 색(`getComputedStyle(document.documentElement).getPropertyValue('--inner')` 등) · 다크 모드에서도 축 글자색 토큰.
- [ ] **Step 4: 통과 확인** — Run: `bash ops/cockpit/index.test.sh` · Expected: PASS.
- [ ] **Step 5: 발행** — `Artifact` publish(같은 url · label 「v2 표·차트」).
- [ ] **Step 6: 커밋** — `git add ops/cockpit/index.html ops/cockpit/index.test.sh`.

---

### Task 4: 빠진 날 알림 + 주간 원장 커밋

**Files:**
- Modify: `.claude/skills/cockpit-runner/SKILL.md`(§6-4 뒤에 「수집 신선도」)
- Create: `.claude/skills/cockpit-ledger-commit/SKILL.md` · 예약 작업 `cockpit-ledger-commit`(`0 8 * * 1`)
- Modify: `docs/USER-TASKS.md`(P6 에 「월요일 08:00 원장 커밋 — 앱 켜 두기」 한 줄)

**Interfaces:**
- 러너 §6 「수집 신선도」: `python3 - <<'PY'` 로 `data/insights/*.json` 의 `measured_at` 최댓값을 읽어 `NOW − max > 36h` 면 `today/strip` 에 `{level:"warn", html:"수집이 <N>일째 안 돌았어요 — 07:00 시계(launchd)를 봐 주세요 · 마지막 <날짜>"}` + 그날 `events` 에 「수집 경고 보냄」이 없으면 `./scripts/send-telegram.sh --text "…"` 한 번 + events 기록.
- `cockpit-ledger-commit` 절차: `cd ~/dev/little-tale-marketing/.claude/worktrees/cockpit-main` 에서 `git status --porcelain -- data/` 가 비면 끝 → 아니면 `./scripts/branch-start.sh chore/ledger-<YYYY-MM-DD> --worktree`(새 워크트리) → `cp -p` 로 `data/insights/*.json` · `data/episodes.json` 복사 → 그 워크트리에서 `git add data/insights data/episodes.json`(디렉터리는 훅이 막으면 porcelain -z + xargs -0) → 커밋 「원장 주간 커밋 — <날짜>」 → `./scripts/branch-finish.sh` → 끝나면 `git -C cockpit-main checkout -- data/` **하지 않는다**(다음 ff-only 가 같은 내용이라 통과한다 · 다르면 그때 🔴).

- [ ] **Step 1: 스킬 둘 수정·작성** (시험 없음 · 스킬 텍스트).
- [ ] **Step 2: 예약 작업 생성** — `create_scheduled_task`(`cockpit-ledger-commit` · `0 8 * * 1` · 프롬프트 = §1 main 확인 없이 cockpit-main 경로 고정 + SKILL.md Read).
- [ ] **Step 3: 손으로 한 번** — `run_scheduled_task cockpit-ledger-commit` → 오늘 cockpit-main 에 바뀐 원장이 있으면 PR 하나가 main 에 간다 · 없으면 「바뀐 것 없음」.
- [ ] **Step 4: 커밋** — `git add .claude/skills/cockpit-runner/SKILL.md .claude/skills/cockpit-ledger-commit/SKILL.md docs/USER-TASKS.md`.

---

### Task 5: 끝 — main 도착 + 시계 확인

- [ ] **Step 1** — `./scripts/premerge-check.sh` · Expected: 통과(짝 시험 셋: install-schedule · export-episodes · index).
- [ ] **Step 2** — `./scripts/branch-finish.sh` · Expected: PR 머지 · `cockpit-main` 이 다음 러너 실행에서 ff.
- [ ] **Step 3** — 사장님께: 표·차트 링크(같은 주소) · 시계는 내일 07:00 부터 cockpit-main 에서 · Aside 에게 줄 경로 한 줄 · 토큰(P5)은 여전히 사장님 쪽.

---

## 자기 검토

- §3-9 D1 → Task 1 · D2·D3 → Task 3 · D4 → Task 2 · D5 → Task 4 · 「하지 않는 것」 → 과업 없음.
- 이름 일치: `account/snapshots`(Task 2 배치 = Task 3 구독 = 러너 스킬 §6 지도 키) · `LT.chartReach/chartGates/chartAccount/tableRows`(Task 3 시험 = 구현) · `cockpit-main` 경로(Task 1 plist = Task 4 작업 = ADR-0718).
- Review Focus 5건: 1 → Task 1 문서 + Task 4 · 2 → Task 2 시험 · 3 → Task 3 문자열 시험 · 4 → Task 3 node 시험 · 5 → Task 4 절차.
