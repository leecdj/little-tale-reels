# P4 Supabase 거울 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 조종간의 거울·판정·계정·띠·사건과 승인함·캡처를 제품 Supabase(`mkt_*` 표)에 스크립트가 **직접** 쓰고 읽게 해, 데이터 길에서 Claude 세션을 뺀다(ADR-0746 · 1단계). 화면 이식(2단계)은 wonder-words-ai 세션에 넘긴다.

**Architecture:** 표 꼴은 `doc jsonb` 중심(아티팩트 문서 꼴 그대로). 전송은 PostgREST 한 줄(`urllib` · `room.py admin()` 과 같은 헤더). 순수 함수(행 만들기 · 선점 PATCH 조립)와 얇은 전송 계층을 가르고, 시험은 **가짜 전송**을 주입해 네트워크 0 으로 돈다. 러너 스킬은 Supabase 를 먼저 보고 아티팩트를 뒤에 본다.

**Tech Stack:** python3 표준 라이브러리(`urllib`) · PostgREST(upsert `Prefer: resolution=merge-duplicates` · 선점 `PATCH ?status=eq.pending`) · bash 3.2 짝 시험.

**Spec:** `docs/decisions/0746-the-mirror-and-the-approvals-move-to-supabase.md` · `docs/superpowers/specs/2026-10-16-reel-ops-performance-os-design.md` §3-10 · ADR-0713 D6 · ADR-0718.

## Global Constraints

- **키는 찍지 않는다.** `.env` 는 스크립트가 읽는다(`room.py` 와 같은 두 변수). 시험은 가짜 전송만 쓴다.
- **키가 없거나 표가 없으면(404) 조용히 건너뛴다**(종료 0 · 한 줄 ⓘ). 아침·러너가 그것 때문에 멈추지 않는다.
- **upsert 는 `slug`(또는 표의 PK) 충돌 병합** · 행마다 `updated_at` 을 지금(KST ISO)으로.
- **선점은 조건부 PATCH 하나** — `PATCH /mkt_approvals?id=eq.<id>&status=eq.pending` → 반환 0행이면 남이 집은 것(건너뛴다).
- **빈칸은 null** · 해요체 · bash 3.2 · 파이썬은 임시 파일로 · 고정 이름 임시 파일 금지 · 커밋은 자기 파일만 · 러너·시계는 git 을 안 쓴다.
- **SQL 은 제안본** — 이 레포는 적용하지 않는다(남의 레인). wonder-words-ai 세션이 적용한다.

## Review Focus

1. **키가 있는데 표가 아직 없을 때** 러너·아침이 멈춘다 → 404 를 «표 없음»으로 읽고 건너뛰는 시험(`test_missing_table_is_soft`)
2. **두 러너가 같은 승인을 집는다** → 선점 PATCH 가 `status=eq.pending` 조건을 달고, 반환 0행을 «남의 것»으로 읽는 시험
3. **jsonb 에 NaN·날짜가 들어간다** → `json.dumps(allow_nan=False)` · 날짜는 문자열 그대로(시험: NaN 이면 ValueError 로 그 행만 건너뛰고 세운다)
4. **아티팩트와 Supabase 가 갈린다**(이중 쓰기 구간) → 둘 다 같은 `episodes.json` 에서 만든다는 것을 러너 §6 순서로 못 박는다(스킬 텍스트)
5. **upsert 가 50 행 넘는 큰 본문** → PostgREST 는 한 요청에 배열을 받는다. 행을 200개씩 자른다(시험: 450행 → 3요청)

---

### Task 1: 표 제안본 `ops/supabase/marketing-ops.sql`

**Files:** Create `ops/supabase/marketing-ops.sql` · `ops/supabase/marketing-ops.test.sh`

**Interfaces:** 표 여덟(ADR-0746 D1) · 각 표 `enable row level security` · 정책 `authenticated` + `public.is_admin()` (읽기·쓰기) · `mkt_approvals`/`mkt_captures` 는 `id uuid default gen_random_uuid()` · `mkt_strip` 은 `id text default 'today'` · `mkt_events` 는 `day date` PK · 모든 표 `updated_at timestamptz default now()`.

- [ ] **Step 1: 시험** — 파일에 표 여덟 이름이 다 있고(`create table if not exists public.mkt_<name>`) · `enable row level security` 가 8번 · `is_admin()` 이 정책에 있다 · `on conflict` 를 위한 PK 가 표마다 하나.
- [ ] **Step 2: 실패 확인** · **Step 3: 작성** · **Step 4: 통과 확인** — Run: `bash ops/supabase/marketing-ops.test.sh`.
- [ ] **Step 5: 커밋**.

---

### Task 2: `scripts/supabase-mirror.py` — 거울 쓰기

**Files:** Create `scripts/supabase-mirror.py` · `scripts/supabase-mirror.test.sh`

**Interfaces:**
- `load_env() -> (url, key)|(None, None)` — `room.py` 와 같은 두 변수 · 없으면 None.
- `Supa(url, key, transport=None)` · `transport(method, path, body, headers) -> (status, text)` (기본은 urllib) · `upsert(table, rows, on_conflict="slug", chunk=200) -> {"sent": n, "requests": k}` · `missing_table(status, text) -> bool`(404 또는 `PGRST205`).
- `rows_from_episodes(doc: dict) -> {"mkt_episodes": [...], "mkt_judgments": [...], "mkt_account": [...]}` — `doc` = `episodes.json`(+ `judgments` · `account`) · 행 = `{"slug", "state", "status", "doc": <편 문서>, "updated_at"}` 등.
- `rows_from_strip(strip: dict) -> [{"id": "today", "alerts", "generated_at", "updated_at"}]` · `rows_from_events(day, items)`.
- CLI: `python3 scripts/supabase-mirror.py --from-episodes F [--strip F] [--events-day D --events F] [--dry-run]` → 요약 한 줄 · 키 없음/표 없음은 ⓘ + 종료 0.

- [ ] **Step 1: 시험**(가짜 전송) — 86편 → `mkt_episodes` 86행 + judgments 25 + account 1 · 450행 → 3요청 · 헤더에 `Prefer: resolution=merge-duplicates` 와 `on_conflict=slug` 쿼리 · 404/PGRST205 → `missing_table` True 이고 CLI 종료 0 + 「표 없음」 · NaN 행은 건너뛰고 센다 · 키 없음 → 종료 0 + ⓘ.
- [ ] **Step 2~4** — RED → 구현 → GREEN.
- [ ] **Step 5: 커밋**.

---

### Task 3: `scripts/supabase-approvals.py` — 승인함·캡처 읽기·선점·닫기

**Files:** Create `scripts/supabase-approvals.py` · `scripts/supabase-approvals.test.sh`

**Interfaces:**
- `pending(table="mkt_approvals") -> list[dict]` (`GET ?status=eq.pending&order=at.asc&limit=10`).
- `claim(table, id, now) -> dict|None` (`PATCH ?id=eq.<id>&status=eq.pending` · body `{"status":"running","started_at":now}` · `Prefer: return=representation` · 0행이면 None).
- `finish(table, id, status, note, now) -> bool`.
- CLI: `pending [--captures]` → JSON 배열 · `claim <id>` → JSON|빈 · `finish <id> --status done|failed [--note]`. 키 없음·표 없음 → 빈 배열 + 종료 0.

- [ ] **Step 1: 시험**(가짜 전송) — `claim` 이 `status=eq.pending` 을 URL 에 단다 · 0행 → None · 1행 → dict · `pending` 쿼리 문자열 · 404 → 빈 목록.
- [ ] **Step 2~4** — RED → 구현 → GREEN. **Step 5: 커밋**.

---

### Task 4: 배선 — 아침 시계 · 러너 §2·§5·§6 · 설계서 · 넘기기

**Files:** Modify `ops/room.py`(morning 끝에 `soft("Supabase 거울")`) · `.claude/skills/cockpit-runner/SKILL.md`(§2·§5 Supabase 먼저 · §6 거울을 Supabase 에도 · 띠 둘 다) · `docs/superpowers/specs/2026-10-16-reel-ops-performance-os-design.md`(§3-10) · `docs/USER-TASKS.md`(P6 ⑦ 마이그레이션은 제품 세션)

- [ ] **Step 1: room.py** — `product_daily` 뒤에 `soft("Supabase 거울", lambda *_: supabase_mirror(dry))` → `scripts/supabase-mirror.py --from-episodes <episodes.json 경로>` 를 subprocess 로(dry 면 `--dry-run`). `ops/room.test.sh` 가 있으면 단언 한 줄(「Supabase 거울」 단계가 dry 에서 돈다).
- [ ] **Step 2: 러너 스킬** — §2: `python3 scripts/supabase-approvals.py pending` 을 먼저, 빈 배열이면 아티팩트 `query approvals` · 선점은 각 저장소의 방식 · §4 닫기도 같은 저장소에 · §5 캡처 같은 식 · §6 5 뒤에 `python3 scripts/supabase-mirror.py --from-episodes "$T/episodes.json" --strip "$T/strip.json"`(띠는 9 에서 만든 alerts 를 파일로 써서) · 함정에 「두 저장소가 잠깐 갈릴 수 있다 — 둘 다 같은 episodes.json」.
- [ ] **Step 3: 넘기기** — wonder-words-ai 세션(`ListAgents` 에 뜬 것)에 SendMessage: SQL 경로 · ADR-0746 · 「마이그레이션으로 적용 + /admin 마케팅 탭은 2단계(ADR D4)」. 응답은 기다리지 않는다.
- [ ] **Step 4: 문서** — §3-10 한 절(결정 = ADR-0746 포인터 + 단계 셋) · USER-TASKS P6 ⑦.
- [ ] **Step 5: 커밋**.

---

### Task 5: 끝 — main 도착

- [ ] `./scripts/premerge-check.sh` → `./scripts/branch-finish.sh`. 표가 생기면 `python3 scripts/supabase-mirror.py --from-episodes <cockpit-main>/data/episodes.json` 을 한 번 손으로 돌려 행 수를 장부에.

## 자기 검토
- ADR-0746 D1 → Task 1 · D2 → Task 2·4 · D3 → Task 3·4 · D4 → Task 4 Step 3 · D5 → 과업 없음.
- 이름 일치: 표 이름 여덟(Task 1 SQL = Task 2 `rows_from_*` 키 = Task 3 기본 표) · `status` 값 `pending|running|done|failed`(아티팩트 꼴 그대로) · `doc` 칸.
- Review Focus 1 → Task 2 `missing_table` · 2 → Task 3 claim · 3 → Task 2 NaN · 4 → Task 4 스킬 · 5 → Task 2 chunk.
