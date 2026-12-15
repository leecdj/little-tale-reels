# P3 결정 보드 Implementation Plan (v2 · 2026-10-19 15:12 다시 씀)

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 조종간 성과판을 «매주 바꿀 변수 하나를 고르는 결정 보드»로 — 판정 원장(Wilson 구간 · 사전 등록 증거) · 48시간 유입 귀속 · 세 출처 삼각 대조 · 유지 곡선 칸 · 표와 차트 넷 · 빠진 날 알림 · 주간 원장 커밋.

**Architecture:** 원본은 원장(`data/insights`)에만 쌓인다(Buffer 최상위 · `hand` · `ig_api` · `retention` · `inflow` · `triangulation`). 세 판정기(`judge-episodes.py` · `attribute-inflow.py` · `triangulate-metrics.py`)는 **순수 함수 + 얇은 CLI** 로 원장을 읽고 원장·`data/judgments/` 에 쓴다. `export-episodes.py` 가 그걸 `episodes.json` 과 db 배치(`episodes` · `account/snapshots` · `judgments/{id16}`)로 옮기고, 페이지는 db 만 읽어 표·차트·판정 뷰를 그린다. 러너 §6 이 매 실행 셋을 순서대로 부른다. 시계는 `cockpit-main`(Task 1 · 끝).

**Tech Stack:** bash 3.2 · python3(표준 라이브러리만 · Wilson 은 손으로) · launchd · claude.ai 아티팩트(db·assets·user) · Chart.js 4.4.1 UMD(cdnjs) · Claude 예약 작업.

**Spec:** `docs/superpowers/specs/2026-10-16-reel-ops-performance-os-design.md` §3-9(v2) · §3-5(자) · `docs/SCORECARD.md`(C12 교훈 · 합격선) · ADR-0713 · ADR-0718.

## Global Constraints

- **빈칸은 `null`**(절대룰 7). 판정기는 원본이 없으면 `null`·`모름` 을 쓴다. 차트는 null 을 그리지 않는다.
- **Wilson 95%**: `z=1.96` · `k` 성공 `n` 분모 · 분모 0 이면 `null`. **중앙값 배수 자**: 1.5배 이김 · 0.7배 짐(§3-5). **직전 편 5 미만이면 모름**(C12).
- **사전 등록 증거** 순서: ① 가설이 적힌 원장 파일의 첫 커밋 시각(`git log --diff-filter=A --format=%cI -1 -- <file>`) ② `storyboard.json meta.proposal.at` ③ `.approved-script` 둘째 줄 → 없으면 `null`(「증거 없음」).
- **삼각 대조 허용 오차 ±2%**(상대 · 분모는 큰 값) · 출처가 둘 미만이면 `ok: null`.
- **48시간 창**: `[posted_at, posted_at+48h)` 일별 합(경계 날은 비례) · 기준선 = 직전 7일 일평균 × 2 · 일별 원본 없으면 `null`.
- **외부 스크립트는 cdnjs 고정 버전만**: `https://cdnjs.cloudflare.com/ajax/libs/Chart.js/4.4.1/chart.umd.min.js`.
- **화면·알림 문장은 해요체** · 스크립트 로그는 기존 관례 · bash 3.2 · 파이썬은 임시 파일로 · 고정 이름 임시 파일 금지(`$$`) · 커밋은 자기 파일만.
- **러너·시계·판정기는 git 을 쓰지 않는다**(사전 등록 증거의 `git log` **읽기**만 예외 · ADR-0718 ff-only 예외 그대로). 원장 커밋은 주간 전용 작업만.
- 규칙·ADR 번호는 받는다. 이 계획은 새 ADR 없음(§3-9 v2 가 결정 · ADR-0718 Consequences 한 줄).

## Review Focus

1. **분모가 작은 편이 «이김»으로 뜬다** — 도달 N 에 팔로우 N 같은 편. Wilson 하한이 중앙값을 넘어야만 이김 · 직전 5편 미만이면 모름. → Task 3 `test_small_n_is_unknown`
2. **사전 등록 «증거 없음»이 «사전 등록됨»처럼 보인다** — `preregistered` 는 `true|false|null` 셋이고 페이지는 null 을 「증거 없음」으로 그린다. → Task 3 `test_evidence_null_when_no_timestamp` · Task 6 문자열
3. **세 출처 중 둘만 있을 때 비교 짝이 틀린다**(hand 만 있고 api 없음) — 있는 짝만 비교, 하나뿐이면 `ok: null`. → Task 5 `test_two_sources_only`
4. **48시간 창이 날짜 경계를 반올림한다** — 19:00 게시면 첫날 5시간·둘째날 24시간·셋째날 19시간 비례. → Task 4 `test_window_prorates_days`
5. **거울 배치가 collection 셋을 섞어 한 문서가 두 번 들어간다**(같은 batch 에 같은 doc 두 번은 거절) — doc 당 한 항목. → Task 2/3 `test_batch_has_no_duplicate_docs`

---

### Task 1: 시계 이사 — ✅ 끝 (2026-10-19 15:09 · 커밋 417a10f1)

plist 셋이 `cockpit-main` 을 가리키고 아침 dry-run 86편. 장부에 complete.

---

### Task 2: 원장 칸 — 유지 곡선 3값 + 계정 거울

**Files:**
- Modify: `scripts/log-insight.py` · `scripts/log-insight.test.sh` · `scripts/export-episodes.py` · `scripts/export-episodes.test.sh`

**Interfaces:**
- `log-insight.py <slug> --ret2 F --ret5 F --ret15 F` → `rec["retention"] = {"2s": F, "5s": F, "15s": F}`(없는 값은 null 유지 · 병합) + `rec["hand"]["retention"]` 같은 꼴 + `hand.measured_at`.
- `export-episodes.episode_row` 의 `metrics` 에 `"retention": {...}|None` 추가.
- `export-episodes.build()` 결과에 `"account": {snapshots, follow_attribution, ig_api_daily, updated_at}|None`.
- `export-episodes.db_batches(episodes, existing, buffer_ok=True, account=None, judgments=None)` — `account` 가 있으면 `account/snapshots` 한 항목(기존이면 `update`+`if_version` · 키 `existing["account/snapshots"]`). `judgments` 는 Task 3 에서 채운다(지금은 None 허용).

- [ ] **Step 1: 시험** — `log-insight.test.sh`: `--ret2 80 --ret5 55 --ret15 30` 뒤 `d['retention']['5s'] == 55.0` · `d['hand']['retention']['2s'] == 80.0` · 다시 `--ret15 25` 만 주면 `2s` 는 80 그대로, `15s` 는 25. `export-episodes.test.sh`: 원장에 `retention` 이 있는 편 → `metrics.retention["5s"]` · 없으면 `None`; ACCOUNT ×4 단언(이미 적음).
- [ ] **Step 2: 실패 확인** — Run: `bash scripts/log-insight.test.sh; bash scripts/export-episodes.test.sh` · Expected: 새 단언 ❌.
- [ ] **Step 3: 구현** — 위 시그니처 그대로.
- [ ] **Step 4: 통과 확인** — Expected: 둘 다 PASS.
- [ ] **Step 5: 커밋** — `git add scripts/log-insight.py scripts/log-insight.test.sh scripts/export-episodes.py scripts/export-episodes.test.sh`.

---

### Task 3: 판정 원장 — `scripts/judge-episodes.py`

**Files:**
- Create: `scripts/judge-episodes.py` · `scripts/judge-episodes.test.sh` · `data/judgments/.gitkeep`
- Modify: `scripts/export-episodes.py`(+`judgments`) · `scripts/export-episodes.test.sh`

**Interfaces (순수 함수 · 시험이 import 한다):**
- `wilson(k: int, n: int, z=1.96) -> (lo, hi)|None` (n==0 → None).
- `baseline(prev_values: list[float]) -> float|None` (len<5 → None · 중앙값).
- `judge_rate(k, n, prev_rates) -> {"verdict": "이김"|"짐"|"모름", "value", "ci", "baseline", "n_prev", "reason"}` — 하한>baseline 이김 · 상한<baseline 짐 · 그 밖·None 모름.
- `judge_count(value, prev_values) -> 같은 꼴` — ≥1.5× 이김 · ≤0.7× 짐.
- `gate_for(test_variable: str|None, meta_gate: str|None) -> "reach"|"follow"|"share"|"save"` — `meta_gate` 우선 · `hook→reach` · `ending|payoff_wording|cta→follow` · `topic→reach` · 그 밖 `follow`.
- `evidence(folder, ledger_path, sent_at) -> {"hypothesis_at", "sent_at", "preregistered": bool|None, "source"}`.
- `judge_episode(ep: dict, prev: list[dict], folder, ledger_path, now) -> dict|None` — `posted_at` 7일 미만이면 None(`--force` 로 무시) · 가설·변수 없으면 None.
- CLI: `python3 scripts/judge-episodes.py [--root R] [--json] [--force] [--only <slug>]` → `data/judgments/<slug>.json` = `{slug, ep, judged_at, variable, hypothesis, gate, value, ci, baseline, n_prev, verdict, reason, evidence}` · stdout 한 줄 요약(`판정 N · 이김 a 짐 b 모름 c`).
- `export-episodes`: `episode_row` 에 `"judgment": {verdict, gate, value, baseline, preregistered}|None` · `build()` 에 `"judgments": [...]`(전체) · `db_batches(..., judgments=[...])` → `judgments/{id16(slug)}` 문서들(`existing["judgments/<id16>"]` 로 update).

- [ ] **Step 1: 시험** — `wilson(N)` 하한 < 0.05 이고 상한 > 0.001 · `judge_rate(2,120,[0.001]*5)` 의 verdict == "모름"(`test_small_n_is_unknown`) · `judge_rate(30,1000,[0.005]*5)` == "이김" · `judge_rate(0,1000,[0.01]*5)` == "짐" · `baseline([1,2,3,4])` is None · `judge_count(1600,[1000]*5)` == "이김" · `gate_for("hook",None)=="reach"` · `gate_for("x","save")=="save"` · `evidence` 에 타임스탬프가 하나도 없으면 `preregistered is None`(`test_evidence_null_when_no_timestamp`) · `meta.proposal.at < sent_at` 이면 True · 배치에 같은 doc_id 가 두 번 없다(`test_batch_has_no_duplicate_docs`).
- [ ] **Step 2: 실패 확인** · **Step 3: 구현** · **Step 4: 통과 확인** — Run: `bash scripts/judge-episodes.test.sh; bash scripts/export-episodes.test.sh`.
- [ ] **Step 5: 실물 한 번** — `python3 scripts/judge-episodes.py --root <cockpit-main> --json | tail -3` (쓴다 · 원장이 아니라 `data/judgments/`).
- [ ] **Step 6: 커밋**.

---

### Task 4: 48시간 귀속 — `scripts/attribute-inflow.py`

**Files:**
- Create: `scripts/attribute-inflow.py` · `scripts/attribute-inflow.test.sh`
- Modify: `ops/room.py`(아침에 `admin_daily_trend` 를 `data/insights/_product_daily.json` 으로 · 잠기면 건너뜀) · `scripts/export-episodes.py`(`metrics.inflow` 통과) · `scripts/export-episodes.test.sh`

**Interfaces:**
- `window_sum(series: dict[str, float], start_iso: str, hours=48) -> float|None` — 날짜 경계 비례(`test_window_prorates_days`: 19:00 게시 · 일별 24 씩 → 48.0) · 창의 어느 날이든 없으면 None.
- `baseline_daily(series, start_iso, days=7) -> float|None` — 직전 7일 일평균(하나라도 없으면 None).
- `attribute(posted_at, series) -> {"window", "baseline2d", "lift", "source"}|None`.
- CLI: `python3 scripts/attribute-inflow.py [--root R] [--json]` → 편마다 `rec["inflow"] = {"visits": {...}|None, "product_visits": {...}|None, "payments": {...}|None, "computed_at"}` (시계열: `_account.json["ig_api_daily"][day]["profile_views"]` · `_product_daily.json[day]["visits"|"payments"]`).
- `room.py morning`: `soft("제품 일별", ...)` 가 `probe-wwai` 의 `admin_daily_trend`(30일)를 `_product_daily.json` 에 upsert(day → {visits, payments, books}) · 잠기면 조용히 건너뛴다(기존 관례).

- [ ] **Step 1: 시험** — 위 셋 + `attribute` 가 시계열 없으면 None + CLI 가 `inflow` 블록을 쓴다(`--json`) + export 가 `metrics.inflow` 로 통과.
- [ ] **Step 2~4** — RED → 구현 → GREEN. Run: `bash scripts/attribute-inflow.test.sh; bash scripts/export-episodes.test.sh`.
- [ ] **Step 5: 커밋**.

---

### Task 5: 삼각 대조 — `scripts/triangulate-metrics.py`

**Files:**
- Create: `scripts/triangulate-metrics.py` · `scripts/triangulate-metrics.test.sh`
- Modify: `scripts/export-episodes.py`(`metrics.triangulation` 통과) · `scripts/export-episodes.test.sh`

**Interfaces:**
- `compare(values: dict[str, float|None], tol=0.02) -> {"ok": bool|None, "spread": float|None, "pairs": [...]}` — 있는 출처 둘 미만이면 `ok: None`(`test_two_sources_only`) · 최대 상대차 ≤ tol 이면 True.
- `triangulate(rec) -> {metric: compare(...)}` for `views reach saves shares` with sources `buffer`(최상위) · `hand` · `ig_api`.
- CLI: `python3 scripts/triangulate-metrics.py [--root R] [--json]` → `rec["triangulation"]` 쓰기 · 불일치 편 목록 stdout · exit 1 if any mismatch.

- [ ] **Step 1: 시험** — `compare({"buffer":1000,"hand":1015})["ok"] is True` · `({"buffer":1000,"hand":1100})` False · `({"buffer":1000})` None · `({"buffer":1000,"hand":None,"ig_api":1010})` True.
- [ ] **Step 2~4** — RED → 구현 → GREEN.
- [ ] **Step 5: 실물** — `python3 scripts/triangulate-metrics.py --root <cockpit-main>` (hand 가 있는 18편) · 결과를 장부에.
- [ ] **Step 6: 커밋**.

---

### Task 6: 페이지 — 표 · 차트 넷 · 판정 뷰 · 유지 캡처 칸

**Files:**
- Modify: `ops/cockpit/index.html` · `ops/cockpit/index.test.sh`
- Publish: 같은 url.

**Interfaces:**
- 구독 둘 추가: `db.doc("account/snapshots")` · `db.collection("judgments")`.
- 순수 함수(`window.LT` + `module.exports`): `tableRows(pub, judgments)` → `{ep, slug, band, posted_at, views, reach, saves, shares, follows, follow_rate, follow_ci:[lo,hi]|null, visits, ret5, verdict, preregistered, tv, ending, status}` · `chartReach(pub)` → `{labels, reach, median5}`(reach null 편 제외) · `chartGates(pub)` → `[{x,y,tv}]` · `chartAccount(account)` → `{labels, followers, visits}`(`ig_api_daily` 우선 · 없으면 snapshots) · `chartRetention(pub)` → `[{slug, tv, points:[r2,r5,r15]}]`(세 값 다 있는 편만).
- 화면: 성과판 세그먼트 «카드 | 표 | 차트 | 판정» · 표는 `.tablewrap{overflow-x:auto}` 머리 클릭 정렬 · 차트 넷 `<canvas>` · 판정 뷰는 편마다 가설·판정 칩(이김 🟢 짐 🔴 모름 ⚪)·자·`preregistered` 가 null 이면 「증거 없음」 · 캡처 칸에 유지 2s/5s/15s 세 입력 → `captures` 문서에 `ret2 ret5 ret15`.
- Chart.js 로드 실패면 차트 자리에 「차트 라이브러리를 못 불러왔어요」.

- [ ] **Step 1: 시험** — 문자열: `Chart.js/4.4.1/chart.umd.min.js` · `doc("account/snapshots")` · `collection("judgments")` · `class="tablewrap"` · `overflow-x:auto` · `증거 없음` · `ret15`; node: `LT.chartReach` 가 null 편을 뺀다 · `LT.tableRows` 가 `follow_rate` 소수 2자리 % 와 reach null→null · `LT.chartRetention` 이 세 값 없는 편을 뺀다 · `LT.chartGates` 둘 다 숫자만.
- [ ] **Step 2~4** — RED → 구현 → GREEN. Run: `bash ops/cockpit/index.test.sh`.
- [ ] **Step 5: 발행** — label 「v2 결정 보드」.
- [ ] **Step 6: 커밋**.

---

### Task 7: 러너 §5·§6 + 주간 원장 커밋 + 독립 검증 문서

**Files:**
- Modify: `.claude/skills/cockpit-runner/SKILL.md`(§5 캡처에 `--ret2/5/15` · §6 에 judge → attribute → triangulate → 거울(episodes·account·judgments) → 수집 신선도) · `scripts/worktree-gc.sh`(+`cockpit-main` 이름 예외 ⑤) · `scripts/worktree-gc.test.sh` · `docs/SCORECARD.md`(「독립 검증」 4줄) · `docs/USER-TASKS.md`(P6: 월 08:00 앱 · 유지 그래프 캡처는 Aside(사용자가 쓰는 다른 AI 개발 환경 · 사람이 아님))
- Create: `.claude/skills/cockpit-ledger-commit/SKILL.md` · 예약 작업 `cockpit-ledger-commit`(`0 8 * * 1`)

- [ ] **Step 1: gc 시험** — `worktree-gc.test.sh` 에 「스크립트에 cockpit-main 예외가 있다」 문자열 단언 → RED → 한 줄 → GREEN.
- [ ] **Step 2: 스킬·문서** — 위 그대로. 수집 신선도: 원장 `measured_at` 최댓값이 36h 넘게 낡으면 띠 🟡 + `send-telegram.sh` 하루 한 번(events 로 센다).
- [ ] **Step 3: 예약 작업** — `create_scheduled_task cockpit-ledger-commit` · 손으로 한 번.
- [ ] **Step 4: 커밋**.

---

### Task 8: 끝 — main 도착 · 러너 한 바퀴

- [ ] **Step 1** — `./scripts/premerge-check.sh` · Expected: 통과(짝 시험 7).
- [ ] **Step 2** — `./scripts/branch-finish.sh` · Expected: 머지. `cockpit-main` 이 다음 실행에서 ff.
- [ ] **Step 3** — `run_scheduled_task cockpit-runner` → 띠에 판정 요약·삼각 대조·신선도가 선다. 사장님께: 링크 · 토큰(P5) 오면 D3·계정 차트가 찬다 · 유지 그래프 캡처는 Aside.

---

## 자기 검토

- §3-9 v2: D1 → Task 1(끝) · D2 → Task 3 · D3 → Task 4 · D4 → Task 5 · D5 → Task 2·3 · D6 → Task 6 · D7 → Task 7 · 독립 검증 → Task 7 SCORECARD.
- 이름 일치: `retention{2s,5s,15s}`(Task 2 원장 = Task 6 `chartRetention` = 캡처 `ret2/5/15`) · `judgments/{id16}`(Task 3 배치 = Task 6 구독) · `account/snapshots`(Task 2 = Task 6) · `inflow`·`triangulation`(Task 4·5 원장 = export 통과 = 표) · versions 지도 키 `collection/doc_id`(Task 2·3 = 러너 §6).
- Review Focus 5건: 1 → Task 3 · 2 → Task 3·6 · 3 → Task 5 · 4 → Task 4 · 5 → Task 3.
- 비율: 계획은 설계서 §3-9 의 두 배 안쪽. 코드 본문 없음.
