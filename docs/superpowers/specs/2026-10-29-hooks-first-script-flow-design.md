# 첫마디 먼저 — `/admin` 안에서 «첫마디 고르기 → 5컷 대본 → 지시·답» (설계서 · 2026-10-29)

> 결정은 [ADR-0755](../../decisions/0755-the-owner-picks-the-first-line-and-the-request-box.md). 이 문서는 그 결정을 **짓는 사람**이 읽는 설계다.
> 전체 운영 OS 설계는 [`2026-10-16-reel-ops-performance-os-design.md`](2026-10-16-reel-ops-performance-os-design.md) — 이 문서가 그 §3-11 이다.
> 화면·표는 wonder-words-ai 레인(그쪽 브랜치 `feat/admin-cockpit-hooks-requests` · 마이그레이션 `20261029090000_marketing_hooks_requests.sql`). 여기는 **쓰는 쪽**이다.

## 0. 한 줄

사장님은 월요일 아침 `/admin` 에서 첫마디 6개 중 3~4개를 고른다. 15분 안에 러너가 그 첫마디로 5컷 대본을 써 제안함에 올린다.
사장님은 승인하거나, 칸에 「cut2 를 ○○로」를 적는다. 러너가 그 컷만 고쳐 답을 남긴다. 그 뒤는 지금 길(그림 → 완성본 → 19:00 예약) 그대로다.

## 1. 의도 · 목표 · 안 하는 것

**의도** — 사장님 말(10-29): 「릴스 만드는 모든 작업을 … 중간중간 시키는 것·튜닝도 그 웹사이트 안에서」. 승인 버튼만 있던 조종간에 **고르기**와 **시키기**가 들어간다.

**목표**
1. 월요일 07:30 에 `mkt_hooks` 에 후보 6행이 **스스로** 선다(재료 수집 → 주제 3~4안 → 첫마디 표).
2. `picked` 행은 **15분 안에** `mkt_proposals(pending)` 이 된다 — `doc.hook_id` 를 달고.
3. `mkt_requests(pending)` 은 **15분 안에** `done|failed` + `reply` 가 된다. 파급(그림 승인 깨짐 · 클립 다시)은 기계가 센다.
4. 사장님이 고친 대사가 **원장 파일**에 쌓이고 다음 대본이 그걸 읽는다.

**안 하는 것 (non-goals)** — 성과 판정·귀속·대조(P3)는 손대지 않는다 · 발행 시각·캡션 자(ADR-0604·0730)는 그대로 · 화면은 짓지 않는다.
**하면 실패인 것 (anti-goals)** — 댓글 본문을 담는다(ADR-0045 §3) · 맘카페 본문을 긁는다(절대룰 4) · 러너가 git 을 쓴다(ADR-0718) · 사장님이 안 고른 첫마디로 편을 만든다 · 지시받지 않은 컷을 고친다.

## 2. 표 — 둘 새로, 하나 한 칸

| 표 | 누가 쓰나 | 열 |
|---|---|---|
| `mkt_hooks` | 제안자(insert·done) · 러너(picked 선점 · slug·failed) · 화면(picked·dropped·requested) | `id uuid pk` · `week date`(그 주 월요일) · `line` · `reason` · `fun` · `source?` · `status text`(pending\|picked\|dropped\|requested\|running\|done\|failed) · `slug?` · `by`(cockpit-propose\|cockpit\|human) · `doc jsonb` · `at` · `updated_at` |
| `mkt_requests` | 화면(insert) · 러너(선점·done\|failed·reply) | `id uuid pk` · `slug` · `cut int?`(null = 편 전체) · `text` · `status`(pending\|running\|done\|failed) · `reply?` · `at` · `started_at` · `finished_at` · `by` |
| `mkt_proposals.doc` | 러너 | `hook_id` 한 칸 추가(나머지 ADR-0746 꼴 그대로) |

`doc`(hooks) = `{topic, axis, hyp, material: [{src, quote≤80자, url?}], week_by}`. RLS·revoke·`notify pgrst` 는 지난 마이그레이션과 같다. 이 레포는 적용하지 않는다.

## 3. 흐름 넷

### 3-1. 월요일 07:30 — 후보 6개 (`cockpit-propose` · 주 1회 분기)
1. §1 안전(ADR-0718 그대로). 월요일이 아니면 3-2 로.
2. **재료**: `scripts/collect-hook-material.sh <week>` → `data/hook-material/<week>.json`. 안에서 `collect-naver.sh --type kin` · `--type cafe`(키워드 = 주제 축 명사 · 각 30건) · `collect-comments.sh --from-db --top 20` · `Agent trend-scout`(Reddit r/Parenting·r/toddlers 지난 7일 · 질문형 10건 · WebSearch). 스니펫·질문만. 한 원천이 비어도 멈추지 않는다(파일에 `missing:[…]`).
3. **주제 3~4안**: `check-flow.py --winners` → `Agent performance-planner`(지금 §3 그대로 · `LESSONS` 재론 금지 걸러내기).
4. **첫마디 표**: `Agent reel-writer` 에 「`littletale-script` 스킬 **2번(첫마디 표)** 만 — 안마다 첫마디 후보 2개 · 각각 `line`(아이 입말 · 18자 · 해요체 아님 — 아이 말) · `reason`(진짜 이유 한 줄) · `fun` · `source`(재료 발췌 ≤80자 또는 null)」. 6개를 넘으면 planner 순서로 자른다.
5. `python3 scripts/hooks-pack.py --week <월요일> --from "$T/hooks.json" --out "$T/rows.json"`(uuid4 · status pending · by cockpit-propose · doc) → `python3 scripts/supabase-mirror.py --hooks "$T/rows.json"`.
6. 사건 한 줄 「첫마디 6 — <line…>」. 요약 한 줄.

### 3-2. 매일 07:30 — 「후보 더 받기」 (`cockpit-propose` · 매일)
`python3 scripts/supabase-approvals.py pending --table mkt_hooks --status requested` → 행마다 `claim <id> --table mkt_hooks --from requested`(→ running) → 3-1 의 3~5 를 **3개**로 → 그 행 `finish <id> --status done --table mkt_hooks`. 0행이면 아무것도 안 한다.
🔴 처리 주체는 제안자 **하나**다(러너는 requested 를 보지 않는다) — 두 세션이 각 3개씩 넣는 사고를 막는다.

### 3-3. 매 틱 — `picked` → 대본 (`cockpit-runner` §3 새 공정 `hook`)
1. `pending --table mkt_hooks --status picked --where slug=is.null` → 가장 오래된 것 하나.
2. 🔴 스킬 파일 `.claude/skills/littletale-script/SKILL.md` 가 없으면 집지 않고 띠 warn 「littletale-script 스킬이 아직 레포에 없어요 — 사장님 원문이 먼저예요」. 끝.
3. `EP=$(ep-claim.sh)` · slug = `next-slot.py --kind reel --from-buffer` 날짜 + 한글 2~4어절(첫마디에서) · **선점**: `claim <id> --table mkt_hooks --from picked --where slug=is.null --set slug=<slug>` → 0행이면 남이 집은 것.
4. `new-reel.sh <slug> "<제목>"` → `Agent reel-writer` 「`littletale-script` 스킬 3~6번을 따라 5컷 대본 — 컷 1 첫마디는 `<line>` 그대로 · `meta.hook_id=<id>` · `meta.hyp=<reason>` · 제0규칙 · 축 속마음 번역 · 사장님 고친 대사 원장 `data/script-feedback/` 을 먼저 읽어라」.
5. `check-flow` → `check-storyboard`(❌ → 그 줄 그대로 돌려 최대 2회). 실패 → `mv output/drafts/<slug> output/held/` · hooks 행 `status failed · doc.note=<첫 ❌>` · slug 는 그대로(흔적).
6. `proposal-pack.py <폴더> --hook-id <id> --out "$T/p.json"` → `supabase-mirror.py --proposal` → `meta.proposal={by:cockpit-runner, at}`.
7. 사건 「대본 <slug> ← 첫마디 "<line>"」.

### 3-4. 매 틱 — 지시 (`cockpit-runner` §3 새 공정 `request`)
1. `pending --table mkt_requests` → 가장 오래된 것 하나 → `claim <id> --table mkt_requests`(status=eq.pending → running · 지금 approvals 와 같다).
2. 편 폴더 없으면 `failed · reply "편 폴더 없음"`. 있으면 `python3 scripts/request-apply.py <폴더> --cut <n|all> --text "<지시>" --snapshot "$T/before.json"`(바꾸기 전 컷 스냅샷 · 어떤 파일이 있나: scenes/cutN.png · clips/cutN.mp4 · scenes/.approved).
3. `Agent reel-writer` 「교정 책상 — 지시: "<text>" · 컷 <n> 만(all 이면 편 전체) · 시킨 것만 바꿔라 · 18자 · 제0규칙 · 바꾼 줄을 before/after 로 적어라」.
4. `check-storyboard` ❌ → `request-apply.py --revert "$T/before.json"` · `failed · reply=<첫 ❌>`. 통과 →
   `request-apply.py --settle "$T/before.json"`: 바뀐 컷에 그림이 있으면 `rm scenes/.approved`(reply 「그림 승인 다시 필요」) · 대사가 바뀐 컷에 클립이 있으면 reply 「컷 N 클립 다시 필요」 · 대사가 바뀌었으면 `data/script-feedback/<slug>.jsonl` 에 한 줄.
   제안이 `pending` 이면 `proposal-pack.py` → `--proposal` 로 카드 갱신.
5. `finish <id> --table mkt_requests --status done --reply "<한 줄>"`. 사건 한 줄.

## 4. 기계 — 바뀌는 파일

| 파일 | 무엇 |
|---|---|
| `scripts/supabase-approvals.py` | `pending --status <s> [--where <k=op.v>]` · `claim --from <status> [--where …] [--set k=v…]` · `finish --reply` (`--note` 와 별도 열) |
| `scripts/supabase-mirror.py` | `--hooks <json>`(`mkt_hooks` upsert by `id`) · `rows_from_hooks` |
| `scripts/hooks-pack.py` 🆕 | 후보 목록 → 행(uuid4 · week · status · by · doc) · 6/3 자르기 · `line` 18자·중복 검사 |
| `scripts/collect-hook-material.sh` 🆕 | 원천 셋 모아 `data/hook-material/<week>.json` · 원천 하나 실패해도 종료 0 · 댓글 본문 원천은 **없다**(D5) |
| `scripts/request-apply.py` 🆕 | `--snapshot` · `--revert` · `--settle`(파급 계산 · 피드백 원장) |
| `scripts/proposal-pack.py` | `--hook-id` → `doc.hook_id`(없으면 `meta.hook_id` → null) |
| `scripts/export-episodes.py` | `doc.hook_id`(storyboard `meta.hook_id`) |
| `.claude/skills/cockpit-propose/SKILL.md` | §2 「몇 편」→ 「월요일인가 · requested 있나」 · §3~§5 를 3-1·3-2 로 |
| `.claude/skills/cockpit-runner/SKILL.md` | §2 승인 집기 순서 = approvals → requests → hooks(picked) · §3 에 `hook`·`request` 공정 · §0 에 스킬 파일 존재 검사 |
| `.claude/skills/cockpit-ledger-commit/SKILL.md` | 원장 목록에 `data/hook-material/` · `data/script-feedback/` |
| `.claude/skills/littletale-script/SKILL.md` 🆕 | **사장님 원문 그대로** + 4·6번 끝에 「`data/script-feedback/*.jsonl` 을 읽어라」 한 줄 |
| `.claude/agents/reel-writer.md` | 「`littletale-script` 스킬이 있으면 그 골격을 따른다 — REEL-MASTER §2 와 부딪히면 스킬이 이긴다(사장님 원문)」 |
| `scripts/check-harness.py` | CONTRACTS: `data/hook-material/*.json` · `data/script-feedback/*.jsonl` · `meta.hook_id` |
| 예약 작업 프롬프트 셋 | 제안자: 월요 분기·requested 처리 · 러너: §2 순서 · 주간 커밋: 원장 둘 추가 |
| 문서 | USER-TASKS P6(①~⑦ → 첫마디 고르기·지시 추가 · ③ 매일 3편 삭제) · REEL-MASTER §4 · 설계서 §3-11 포인터 · ADR-0755 |

## 5. 독립 검증 — 무엇이 맞았음을 말해 주나

| 번호 | 무엇 | 어떻게 |
|---|---|---|
| E5 | 월요일 06:00 UTC 뒤 `mkt_hooks` 에 `week=<월요일>` 6행 · 전부 `by=cockpit-propose` · `line` 중복 0 | `read-hooks.py`(scratch) 한 번 · 이 레포가 안 쓴 `by` 가 섞이면 틀린 것 |
| E6 | 화면에서 picked 한 뒤 15분 안에 같은 `id` 가 `slug` 를 갖고 `mkt_proposals` 에 `doc.hook_id==id` 행이 선다 | 둘을 조인해 0건이면 러너 §3 hook 공정이 안 돈 것 |
| E7 | 지시 한 건 → 15분 안에 `done|failed` · `reply` 비어 있지 않음 · 그 편 storyboard 의 **그 컷만** diff | `git diff` 가 아니라 `before.json` 과의 비교(러너 폴더는 git 밖) |
| E8 | 지시로 대사가 바뀐 뒤 그 컷에 클립이 있었으면 reply 에 「클립 다시 필요」가 있고 `scenes/.approved` 가 없다 | 파일 존재 + reply 문자열 |
| E9 | 수집 원천 중 하나를 끊어도(네이버 키 제거) 월요 흐름이 끝까지 가고 `material.missing` 에 그 이름이 있다 | 짝 시험(가짜 실패) |

## 6. 결정 밖 — 사장님이 답하면 바뀌는 것 (문서 끝 표 · 한 번에)

| # | 질문 | 지금의 기본값(안 답하면 이걸로 간다) |
|---|---|---|
| Q1 | **우리 릴스 댓글**을 재료로 쓸까? 쓰려면 ADR-0045 §3 을 «남의 글»로 좁히는 ADR 한 장 + IG API 토큰(P5)이 먼저다 | 안 쓴다 — 네이버 지식iN·카페 스니펫 + YouTube 댓글 + Reddit 셋 |
| Q2 | `littletale-script` 스킬 **원문**을 어디로 주실까(채팅에 붙이기 · 파일) | 올 때까지 `picked` 는 집지 않고 띠에 warn (D2) |
| Q3 | 「더 받기」 3개는 **같은 주의 주제 축** 안에서인가, 새 축을 뽑는가 | 같은 축 안에서(planner 를 다시 안 부른다) |
| Q4 | 금요일 이후 picked 한 첫마디의 편은 **다음 주 슬롯**으로 미는가 | `next-slot.py` 가 주는 다음 빈 19:00 — 요일은 안 본다 |
| Q5 | 대본 2회 실패(`failed`)를 화면에서 **다시 고르기**로 되살릴 수 있게 할까(그쪽 화면 일) | 되살리기 없음 — 새 후보로 |
