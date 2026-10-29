# P5 첫마디·지시함 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 월요일 첫마디 후보 6개가 `mkt_hooks` 에 서고, 사장님이 고른 행이 15분 안에 `littletale-script` 대본으로 제안함에 오르고, `mkt_requests` 의 지시 한 건이 15분 안에 그 컷만 고쳐진 채 답과 함께 닫힌다.

**Architecture:** 쓰는 쪽만 바꾼다 — 선점·닫기는 `supabase-approvals.py` 를 표·조건 일반화로 넓히고, 거울은 `--hooks` 한 분기, 후보 꾸리기(`hooks-pack.py`)·재료 수집(`collect-hook-material.sh`)·지시 파급 계산(`request-apply.py`)은 새 스크립트 셋. LLM 단계(첫마디 표·대본·교정)는 스킬 문서가 `Agent reel-writer` 를 부르고, 기계 단계는 스크립트가 한다. 러너는 git 을 안 쓰므로 피드백·재료는 `data/` 원장 파일이고 주간 커밋이 옮긴다.

**Tech Stack:** python3 표준 라이브러리(`urllib`·`uuid`·`json`) · PostgREST(선점 `PATCH ?status=eq.<from>&…` · upsert `merge-duplicates`) · bash 3.2 · 기존 수집기(`collect-naver.sh`·`collect-comments.sh`) · `Agent reel-writer`·`performance-planner`·`trend-scout`

**Spec:** `docs/superpowers/specs/2026-10-29-hooks-first-script-flow-design.md` · `docs/decisions/0755-the-owner-picks-the-first-line-and-the-request-box.md`

## Global Constraints

- **키는 찍지 않는다.** `.env` 는 `supabase-mirror.load_env` 가 읽는다. 시험은 가짜 전송(`transport=`)만.
- **표 없음(404/PGRST205)·키 없음 = 조용히 건너뛴다(종료 0)** · 401/5xx/연결 = 🔺 종료 1(«없음»이 아니다).
- **선점은 조건부 PATCH 하나.** `--from <status>` 와 `--where` 가 조건에 들어가고 반환 0행 = 남이 집은 것(종료 3).
- **댓글 본문은 어떤 원천에서도 담지 않는다**(ADR-0045 §3 · 스펙 D5). `collect-hook-material.sh` 에 IG 원천은 **없다**.
- **러너·제안자는 git 을 쓰지 않는다**(ADR-0718). 피드백·재료는 `data/script-feedback/`·`data/hook-material/` 파일.
- **지시는 시킨 컷만 바꾼다.** `before.json` 과 비교해 다른 컷이 바뀌었으면 되돌리고 `failed`.
- 빈칸 null · bash 3.2 · 파이썬은 임시 파일로 · 임시 이름은 `$$` · 커밋은 자기 파일만(`git commit -F msg -- <paths>`) · 짝 시험 `X.test.sh` · 새 산출물은 `check-harness.py` CONTRACTS 에.
- **스킬 원문(`littletale-script`)은 사장님 것** — 한 글자도 고치지 않고 넣고, 4·6번 끝에 원장 포인터 한 줄만 **덧붙인다**.

## Review Focus

1. **picked 를 두 러너가 동시에 집는다** → `claim --from picked --where slug=is.null --set slug=…` 가 한 PATCH 이고 0행을 종료 3으로 읽는 시험(Task 1).
2. **지시가 다른 컷까지 바꾼다**(모델이 「흐름상」 옆 컷을 손댄다) → `request-apply.py --settle` 이 `before.json` 과 비교해 지시 밖 컷의 변경을 **되돌리고 failed** 로 보고하는 시험(Task 4).
3. **대사가 바뀐 컷에 클립이 있는데 reply 가 조용하다** → `--settle` 이 `clips/cutN.mp4` 존재 + `vo` 변경을 보고 「클립 다시 필요」를 reply 에 넣는 시험(Task 4).
4. **월요일 재료 원천 하나가 죽어 아침 전체가 멈춘다** → `collect-hook-material.sh` 가 원천별 실패를 `missing` 에 적고 종료 0 인 시험(Task 3).
5. **스킬 파일이 없는데 picked 를 집어 slug 를 채워 버린다**(되돌릴 길이 없다) → 러너 스킬 §3-hook 1단계가 파일 존재를 **선점 전에** 보고, `hooks-pack`/`request-apply` 는 그 검사와 무관 — 검사는 SKILL.md 와 `check-harness` C-행(스킬 파일 없으면 ⓘ)로(Task 7).

---

### Task 1: `supabase-approvals.py` — 표·조건 일반화 (`--status` · `--from` · `--where` · `--set` · `--reply`)

**Files:**
- Modify: `scripts/supabase-approvals.py`
- Test: `scripts/supabase-approvals.test.sh`

**Interfaces:**
- Consumes: `sm.Supa._call(method, path, body, prefer)` · `sm.missing_table`
- Produces: `Approvals.pending(table, status="pending", where=None)` · `Approvals.claim(id_, table, from_status="pending", where=None, set_=None)` → row | None | "error" · `Approvals.finish(id_, status_, table, note=None, reply=None)` · CLI `pending --table T [--status S] [--where k=op.v …]` · `claim ID --table T [--from S] [--where …] [--set k=v …]` · `finish ID --table T --status done|failed [--note …] [--reply …]`

- [ ] **Step 1: 실패 시험 셋을 적는다**

```bash
t "P5 — pending --status picked --where slug=is.null 이 그 조건을 경로에 그대로 싣는다" "$(g PATH_PICKED)" "mkt_hooks?status=eq.picked&slug=is.null&order=at.asc&limit=10"
t "P5 — claim --from picked --where slug=is.null --set slug=x 가 한 PATCH · 본문에 slug·status running·started_at" "$(g CLAIM_PICKED)" "PATCH mkt_hooks?id=eq.h1&status=eq.picked&slug=is.null slug=x status=running"
t "P5 — claim 반환 0행은 None(남이 집었다) · 401 은 error" "$(g CLAIM_RACE)" "None error"
t "P5 — finish --reply 는 reply 열에 · --note 없으면 note 를 안 보낸다" "$(g FINISH_REPLY)" "reply=컷 2 고침 note_absent=True"
```
(가짜 전송이 받은 `method path body` 를 기록해 `print("PATH_PICKED", …)` 로 찍는다.)

- [ ] **Step 2: 돌려 실패를 본다** — Run: `bash scripts/supabase-approvals.test.sh` · Expected: 위 4건 ❌(인자 미지원으로 argparse 오류 또는 경로 불일치)

- [ ] **Step 3: 구현** — `pending(table, status, where)`: `f"{table}?status=eq.{status}" + "".join(f"&{w}" for w in where)`. `claim(..., from_status, where, set_)`: 경로 `?id=eq.{id}&status=eq.{from_status}` + where · 본문 `{"status":"running","started_at":now, **set_}`. `finish(..., reply)`: `reply is not None` 이면 `data["reply"]=reply`. CLI 에 `--status`(pending 기본) · `--from`(pending 기본) · `--where`(append) · `--set`(append `k=v`) · `--reply`.

- [ ] **Step 4: 돌려 통과를 본다** — Run: `bash scripts/supabase-approvals.test.sh` · Expected: `PASS 15 FAIL 0`

- [ ] **Step 5: 커밋**

```bash
git add -- scripts/supabase-approvals.py scripts/supabase-approvals.test.sh
git commit -F "$MSG" -- scripts/supabase-approvals.py scripts/supabase-approvals.test.sh
```

### Task 2: `supabase-mirror.py --hooks` + `scripts/hooks-pack.py`

**Files:**
- Modify: `scripts/supabase-mirror.py` (`rows_from_hooks` · `--hooks` · `PK["mkt_hooks"]="id"`)
- Create: `scripts/hooks-pack.py` · `scripts/hooks-pack.test.sh`
- Test: `scripts/supabase-mirror.test.sh`

**Interfaces:**
- Consumes: Task 1 없음(독립) · `sm.Supa.upsert(table, rows, pk)`
- Produces: `hooks-pack.py --week YYYY-MM-DD --from cand.json --out rows.json [--limit 6] [--by cockpit-propose]` → 행 `{id(uuid4), week, line, reason, fun, source, status:"pending", by, doc, at, updated_at}` · 종료 2 면 「후보 0건」 · `line` 18자 초과·중복은 **버리고** stderr 에 적는다 · `supabase-mirror.py --hooks rows.json`

- [ ] **Step 1: 실패 시험** — `hooks-pack.test.sh`: 후보 8개(그중 1개 19자 · 1개 중복) → 행 6 · 전부 uuid4 · `week` 그대로 · 버린 2개가 stderr 에. `supabase-mirror.test.sh`: `rows_from_hooks` 가 `updated_at` 을 지금으로 · `--hooks` 가 `mkt_hooks` 에 `on_conflict=id` 로 upsert.
- [ ] **Step 2: 실패 확인** — Expected: `hooks-pack.py` 없음 · `--hooks` 인자 없음
- [ ] **Step 3: 구현** — `hooks-pack.py`(표준 라이브러리만) · `rows_from_hooks(rows, now)` 는 `updated_at` 만 덧씌운다.
- [ ] **Step 4: 통과 확인** — Expected: `hooks-pack.test.sh PASS 6 FAIL 0` · `supabase-mirror.test.sh PASS 16 FAIL 0`
- [ ] **Step 5: 커밋** (자기 파일 넷)

### Task 3: `scripts/collect-hook-material.sh` — 원천 셋 · 하나 죽어도 종료 0

**Files:**
- Create: `scripts/collect-hook-material.sh` · `scripts/collect-hook-material.test.sh`
- Modify: `scripts/check-harness.py` (CONTRACTS: `data/hook-material/<week>.json` — 생산 `collect-hook-material.sh` · 소비 `cockpit-propose/SKILL.md`)

**Interfaces:**
- Produces: `collect-hook-material.sh <week> --keywords "k1,k2,…" [--out data/hook-material/<week>.json] [--dry-run]` → `{week, collected_at, sources:{naver_kin:[…], naver_cafe:[…], youtube_comments:[…]}, missing:[…]}` · 항목 `{src, text≤200자, url?, at?}` · Reddit 은 **여기 없다**(스킬이 `trend-scout` 로 받아 같은 파일의 `sources.reddit` 에 덧쓴다 — `--merge reddit.json`)

- [ ] **Step 1: 실패 시험** — `LT_HM_FAKE_NAVER=fail` 로 네이버가 죽어도 종료 0 · `missing:["naver_kin","naver_cafe"]` · youtube 항목은 있다 · `--merge` 가 `sources.reddit` 을 덧쓴다 · `text` 가 200자에서 잘린다.
- [ ] **Step 2: 실패 확인** — Expected: 스크립트 없음
- [ ] **Step 3: 구현** — 기존 `collect-naver.sh --type kin|cafe` · `collect-comments.sh --from-db --top 20` 을 **부르고** 그 산출(`data/naver/*.json` · `data/comments/*.json` 오늘 날짜)을 읽어 요약한다. 원천마다 `|| missing+=`. `$$` 임시 · `trap`.
- [ ] **Step 4: 통과 확인** — Expected: `PASS 5 FAIL 0` · `python3 scripts/check-harness.py` ✅
- [ ] **Step 5: 커밋**

### Task 4: `scripts/request-apply.py` — 스냅샷 · 되돌리기 · 파급 계산 · 피드백 원장

**Files:**
- Create: `scripts/request-apply.py` · `scripts/request-apply.test.sh`
- Modify: `scripts/check-harness.py` (CONTRACTS: `data/script-feedback/<slug>.jsonl` — 생산 `request-apply.py --settle` · 소비 `littletale-script/SKILL.md`·`reel-writer.md`)

**Interfaces:**
- Produces: `--snapshot before.json <폴더> --cut <n|all>` → `{slug, cut, cuts:{n:{vo, scene, who, has_png, has_clip}}, approved: bool}` · `--revert before.json <폴더>` → storyboard 의 컷들을 스냅샷으로 되돌린다(종료 0) · `--settle before.json <폴더> --text "<지시>" --by cockpit --json` → `{changed_cuts:[n…], out_of_scope:[n…], approval_dropped: bool, clip_redo:[n…], feedback_lines: k, reply:"<한 줄>"}` · `out_of_scope` 가 비어 있지 않으면 **되돌리고 종료 4**

- [ ] **Step 1: 실패 시험(픽스처 편 폴더를 임시로 짓는다)** — ① 컷 2 만 `vo` 바꿈 + `scenes/cut2.png`·`clips/cut2.mp4`·`scenes/.approved` 있음 → `approval_dropped True` · `clip_redo [2]` · reply 에 「클립 다시 필요」 · `.approved` 사라짐 · `script-feedback/<slug>.jsonl` 1줄(`before/after/instruction`) ② 컷 2 지시인데 컷 3 도 바뀜 → 종료 4 · 컷 3 이 스냅샷으로 돌아옴 · reply 「지시 밖 컷 3 이 바뀌어 되돌렸어요」 ③ `scene` 만 바뀜(대사 그대로) → `clip_redo []` · `approval_dropped True` · 피드백 0줄 ④ `--cut all` 은 `out_of_scope` 를 안 본다.
- [ ] **Step 2: 실패 확인** — Expected: 스크립트 없음
- [ ] **Step 3: 구현** — storyboard 읽기·쓰기는 `json`(다른 칸 보존) · 파일 존재는 `os.path.isfile` · 피드백 한 줄 `{"at","slug","cut","before","after","instruction","by"}` 를 `data/script-feedback/<slug>.jsonl` 에 append.
- [ ] **Step 4: 통과 확인** — Expected: `PASS 10 FAIL 0` · harness ✅
- [ ] **Step 5: 커밋**

### Task 5: `proposal-pack.py --hook-id` · `export-episodes.py doc.hook_id`

**Files:**
- Modify: `scripts/proposal-pack.py` · `scripts/proposal-pack.test.sh` · `scripts/export-episodes.py` · `scripts/export-episodes.test.sh`

**Interfaces:**
- Produces: `pack()` 반환에 `"hook_id"`(인자 > `meta.hook_id` > null) · 편 문서 `hook_id`(storyboard `meta.hook_id` > null)

- [ ] **Step 1: 실패 시험** — pack: `--hook-id h1` → `hook_id h1` · 없고 `meta.hook_id=h2` → `h2` · 둘 다 없음 → `None`. export: `meta.hook_id` 가 `doc.hook_id` 로 · 없으면 `None`.
- [ ] **Step 2: 실패 확인** — Expected: `KeyError: 'hook_id'` 류 ❌ 2건
- [ ] **Step 3: 구현** — 두 파일에 한 줄씩.
- [ ] **Step 4: 통과 확인** — Expected: 두 시험 모두 `FAIL 0`
- [ ] **Step 5: 커밋**

### Task 6: `littletale-script` 스킬 넣기 · `reel-writer` 포인터 (🔴 사장님 원문 필요 — 오기 전엔 건너뛰고 Task 7 로)

**Files:**
- Create: `.claude/skills/littletale-script/SKILL.md`(원문 그대로 + 4·6번 끝 「`data/script-feedback/*.jsonl` 을 먼저 읽어라 — 사장님이 고친 대사가 거기 쌓인다」 한 줄)
- Modify: `.claude/agents/reel-writer.md`(머리에 「`littletale-script` 스킬이 레포에 있으면 그 골격이 REEL-MASTER §2 보다 위다 — 사장님 원문」)

- [ ] **Step 1: 시험** — `scripts/check-harness.py` 에 C-행: 스킬 파일이 있으면 4·6번 뒤에 포인터 줄이 있는가(없으면 ❌) · 파일이 없으면 ⓘ(막지 않는다).
- [ ] **Step 2~4:** 넣고 · 돌리고 · ✅.
- [ ] **Step 5: 커밋**

### Task 7: 스킬 셋 — 제안자(월요 분기 · requested) · 러너(§2 순서 · `hook`·`request` 공정) · 주간 커밋(원장 둘)

**Files:**
- Modify: `.claude/skills/cockpit-propose/SKILL.md` · `.claude/skills/cockpit-runner/SKILL.md` · `.claude/skills/cockpit-ledger-commit/SKILL.md`

**Interfaces:**
- Consumes: Task 1~5 의 CLI 그대로(명령줄을 스킬에 **그대로** 적는다 — 러너가 추론하지 않게)

- [ ] **Step 1: 시험** — `check-harness.py` 에 C-행: 세 스킬에 `ArtifactData` 0건(이미 있음) · 러너 §3 에 `request-apply.py --snapshot` 과 `--settle` 둘 다 있음 · 제안자에 `hooks-pack.py` 와 `--hooks` 있음 · 주간 커밋 원장 목록에 `script-feedback`·`hook-material` 있음.
- [ ] **Step 2: 실패 확인** — Expected: 넷 ❌
- [ ] **Step 3: 쓴다** — 제안자 §2 = 「월요일인가(`date +%u`==1) → 3-1 · requested 있나 → 3-2 · 둘 다 아니면 끝」 · §3~§5 = 스펙 3-1·3-2 번호 그대로. 러너 §2 = approvals → requests → hooks(picked · **스킬 파일 존재 검사가 선점보다 먼저**) · §3 에 `hook`·`request` 를 스펙 3-3·3-4 번호 그대로. 주간 커밋 §3 원장 목록에 둘 추가.
- [ ] **Step 4: 통과 확인** — harness ✅
- [ ] **Step 5: 커밋**

### Task 8: 문서 · 예약 프롬프트 · 끝

**Files:**
- Modify: `docs/USER-TASKS.md`(P6: ① 월요 첫마디 고르기 추가 · ③ 「매일 3편」 삭제 · ⑧ 지시 칸) · `docs/REEL-MASTER.md` §4(첫마디·지시 한 줄) · ADR-0755 Consequences 에 「구현 2026-10-29 PR #N」
- 예약 작업 프롬프트 셋(`update_scheduled_task` · 분류기가 막으면 문구를 바꿔 한 번 더 · 그래도 막히면 사장님께)

- [ ] **Step 1:** 문서 셋 고치고 `check-adr-citations.py` ✅
- [ ] **Step 2:** `./scripts/branch-finish.sh` → main 도착
- [ ] **Step 3: 실측** — 머지 뒤 첫 러너 틱(15분)과 다음 아침 07:30 제안자를 `list_task_runs`→`list_events` 로 읽는다. 월요일(2026-11-02) 06:00Z 뒤 `mkt_hooks` 6행(E5). 표가 아직 없으면 404 → 건너뛰기(종료 0)가 띠에 ⓘ 로 보여야 한다.
- [ ] **Step 4:** 결과 한 줄을 사장님께 — 되는 것·안 되는 것·Q1~Q5 중 바뀐 기본값.

---

## Self-review

- **Spec coverage:** 3-1(T2·T3·T7) · 3-2(T1·T7) · 3-3(T1·T5·T6·T7) · 3-4(T1·T4·T7) · §4 표의 파일마다 Task 있음 · §5 E5~E9 는 T8 실측 + T3·T4 짝 시험. D4(원장 파일)는 T4·T6·T7. D5(IG 원천 없음)는 T3 Global Constraint.
- **Type consistency:** `claim(... from_status, where, set_)` (T1) 를 T7 스킬이 `--from --where --set` 로 부른다 · `request-apply.py` 의 `before.json` 꼴을 T4 가 정하고 T7 이 경로만 넘긴다 · `hook_id` 는 T5 두 곳 같은 이름.
- **Proportion:** 스펙 ~130줄 · 계획 ~180줄 · 코드 본문 없음(서명·시험 이름·기대값만).
