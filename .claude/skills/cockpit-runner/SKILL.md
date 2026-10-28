---
name: cockpit-runner
description: 조종간(아티팩트 db)의 승인 하나를 공정 하나로 바꾸는 러너. 예약 작업 `cockpit-runner`(15분마다)가 이 파일을 Read 하고 번호 그대로 따른다. 「러너 돌려」「승인 처리해」「조종간 거울 갱신」「오늘 띠 갱신」도 이 스킬. 승인이 없으면 거울·대조만 하고 끝낸다. git 을 절대 쓰지 않는다. 크레딧이 드는 단계(그림·클립·음성)는 승인 문서가 있을 때만.
---

# cockpit-runner — 승인 = 시작 (설계서 §3-8 · ADR-0713 정정 · P2 Task 6)

**자기완결이다.** 이 파일만 읽고 돌 수 있어야 한다 — 예약 작업 세션은 아무 기억이 없다.
**공장은 안 고친다, 부른다.** 게이트(❌61 · 그림 승인 없이 크레딧 0 · ship-check 하드 · A29~33)는 부른 스크립트 안에서 그대로 돈다.
🔴 **git 을 쓰지 않는다** — 폴더와 db 에만 쓴다. 편 폴더의 커밋·머지는 사람 세션의 일이다(`events` 에 「커밋 필요」로 남긴다).

## 0. 고정값

| 이름 | 값 |
|---|---|
| `URL` | `https://claude.ai/artifact/UarPsBvP2as3DbH6FugYY4` — 모든 `ArtifactData`·`Artifact` 호출의 `url` |
| `REPO` | `~/dev/little-tale-marketing/.claude/worktrees/cockpit-main` — **러너 전용 워크트리**(브랜치 `runner-main` · 항상 origin/main · [ADR-0718](../../../docs/decisions/0718-the-runner-runs-in-its-own-worktree.md)). 본 체크아웃이 **아니다** — 거기 브랜치는 보지 않는다 |
| `id16(slug)` | `python3 -c 'import hashlib,sys;print(hashlib.sha1(sys.argv[1].encode("utf-8")).hexdigest()[:16])' "<slug>"` — `episodes/{id16}` · `proposals/{id16}` 의 문서 id (db 경로에 한글이 못 들어간다) |
| `NOW` | `date '+%Y-%m-%dT%H:%M:%S+09:00'` — 모든 시각은 KST ISO |
| `TODAY` | `date '+%Y-%m-%d'` — `events/{TODAY}` |
| `CH` | `BUFFER_CHANNEL_IG_KR` (한국 릴스 채널 · `runner.sh final` 이 이미 단다) |

db 문서 꼴(페이지와 공유 · P2 계획 Task 5 Interfaces):
- `approvals/{auto}` = `{slug, kind: script|pictures|final|redo-cut|skip, cut?, at, status: pending|running|done|failed, note?, started_at?, finished_at?, by}`
- `episodes/{id16}` = 거울(`export-episodes.py`) + 러너가 더하는 `state`(11단계) · `pictures:[asset id…]` · `pictures_approved` · `video` · `video_too_large` · `video_path` · `last_run_at` · `note`
- `captures/{auto}` = `{slug, follows, visits, at, status: pending|done|failed, note?}`
- `today/strip` = `{alerts:[{level: red|warn|good|info, html, meta}], generated_at, by}` · `events/{TODAY}` = `{items:[{at, text, level}]}`

🔴 **모든 쓰기는 `if_version` 을 단다**(읽은 문서의 `version`). 거절되면 다른 실행이 먼저 썼다 — 그 항목은 건너뛰고 `events` 에 적는다. 새 문서(없던 것)만 `if_version` 없이 `set`.

## 1. 안전 — 돌리는 코드가 origin/main 인가 (첫 줄 · 아니면 아무것도 안 한다)

러너는 **자기 워크트리** `REPO` 에서 돈다([ADR-0718](../../../docs/decisions/0718-the-runner-runs-in-its-own-worktree.md)). 본 체크아웃의 브랜치는 보지 않는다 —
2026-10-16~18 그걸 보다가 48번 첫 줄에서 멈췄고 데이터가 한 번도 안 흘렀다.
1. **폴더가 없으면 만든다**(러너 자기 것이라 러너가 직접):
   `git -C ~/dev/little-tale-marketing fetch -q origin; git -C ~/dev/little-tale-marketing branch runner-main origin/main 2>/dev/null; (cd ~/dev/little-tale-marketing && ./scripts/worktree-attach.sh runner-main cockpit-main)`
   실패하면 `today/strip` 에 red 「러너 작업 폴더를 못 만들었어요 — <첫 줄>」 + `generated_at:<NOW>` → **끝**.
2. **맞춘다**: `git -C "$REPO" fetch -q origin && git -C "$REPO" merge --ff-only origin/main` — 🔴 **러너가 쓰는 유일한 git** 이다(자기 워크트리 · 커밋·푸시·브랜치 전환 절대 없음).
   실패(추적 파일이 손으로 바뀌었거나 갈라짐)면 red 「러너 폴더 동기화 실패 — <stderr 첫 줄> · 사람 세션이 cockpit-main 을 봐야 해요」 → **끝**.
3. `git -C "$REPO" rev-parse HEAD` == `git -C "$REPO" rev-parse origin/main` 이 아니면 red 「러너 코드가 origin/main 과 달라요 — 멈춰 있어요」 → **끝**.
   `ops/runner.sh` 도 같은 판정(HEAD == origin/main)으로 종료 9 — 두 겹이다.
🔴 `data/insights/*.json` 은 **추적 파일**이고 `data/judgments/` 는 미추적이다 — 러너가 거기 쓴 뒤 main 이 같은 파일을 받으면(주간 커밋 `cockpit-ledger-commit` · 리뷰 C1) 2 가 막힌다.
그래서 주간 커밋 작업이 머지 뒤 **파일은 손대지 않고** 브랜치 포인터만 옮긴다(`merge-base --is-ancestor HEAD origin/main && reset -q origin/main` · 지우는 명령은 권한 분류기가 막는다 · 2026-10-28 실측).
그래도 2 가 막히면 사람이 같은 명령으로 푼다. 러너는 커밋하지 않는다.

## 2. 승인 집기

`ArtifactData query approvals where status == "pending"` (`order_by at asc` · `limit 10`). 없으면 **5 → 6** 으로.
🔴 **먼저 끊긴 실행을 치운다**(리뷰 #6): `query approvals where status == "running"` → `started_at` 이 **45분** 넘게 지난 것은
`update {status:"failed", note:"시간 초과 — 러너 세션이 끊겼어요. 조종간에서 다시 누르면 이어서 해요(공정은 멱등)", finished_at:<NOW>}`
(if_version) 하고 `today/strip` 에 red 한 줄. 안 치우면 그 편의 카드가 「처리 중」으로 영영 잠긴다.
🔴 **Supabase 먼저**(ADR-0746 D3 · 2026-10-28): `python3 scripts/supabase-approvals.py sweep --minutes 45`(끊긴 running → failed · 리뷰 I3) 다음
`python3 scripts/supabase-approvals.py pending` → JSON 배열(키·표 없으면 `[]` · **종료 1 이면 못 읽은 것** — 띠에 warn 「승인함(Supabase)을 못 읽었어요」 · 리뷰 I2). 항목마다
`python3 scripts/supabase-approvals.py claim <id>`(종료 3 = 남이 집었다 → 건너뜀 · 출력 JSON 이 승인 문서다 · `source: supabase` 로 기억).
그 다음 아티팩트 `query approvals where status == "pending"` 도 본다(페이지가 /admin 으로 가기 전까지 거기 쓴다 · `source: artifact`).
(계획은 「Supabase 가 비면 아티팩트」였지만 이중 쓰기 구간엔 **둘 다 매번** 본다 — 어느 쪽에 적혔든 집는다.)
각 승인마다 **순서대로**: 아티팩트 것은 `update {status:"running", started_at:<NOW>}` with `if_version` → 거절되면 **건너뛴다**(다른 실행이 집었다).
편 폴더 = `output/drafts/<slug>` (없으면 `output/held/<slug>`). 없으면 그 승인은 `failed · "편 폴더 없음"` 으로 **4** 로.
🔴 `kind` 가 `script|pictures|final|redo-cut|skip` 밖이면 `failed · "모르는 kind"`.

## 3. kind 별 공정 — 한 승인에 한 공정

모든 `runner.sh` 호출은 `--json` 으로 끝 줄 `{"slug","cmd","ok","from_state","to_state","assets":[],"note","exit"}` 을 받는다. `ok:false` 면 그 승인은 `failed · note` (그래도 **4·5·6 은 계속** 돈다).

### 3-a. `script` — 대본 승인 → 그림
1. `./ops/runner.sh script <slug> --json` (대본 승인 기록 → `gen-scenes.sh` · 이미 그림이 있으면 안 굽는다 · Gemini 편당 $X)
2. `assets` 의 `output/drafts/<slug>/scenes/cutN.png` 를 **컷 번호순**으로 `Artifact` publish `url:URL · asset:true · file_paths:[절대경로…]`(≤25 · 한 호출). 결과의 `id` 들을 같은 순서로 모은다.
3. `episodes/{id16}`: 있으면 `update`(if_version) · 없으면 `set` — `{slug, state:"pictured", pictures:[ids], pictures_approved:false, status:"제작 중", last_run_at:<NOW>, note:"그림 N장 · 승인 대기"}`.

### 3-b. `pictures` — 그림 승인 → 완성본 (가장 긴 공정 · 10~20분 · 크레딧이 든다)
1. `./ops/runner.sh pictures <slug> --json` (그림 승인 기록만 · 해시) → `episodes` `update {state:"pictures-approved", pictures_approved:true, last_run_at}`.
2. **`make-reel` 스킬의 Phase 5 ~ 6-9 를 그대로 따른다** — `.claude/skills/make-reel/SKILL.md` 의 `## Phase 5`(클립 + 합성) · `5-1`(자막 게이트) · `6-0`(대본 재검수 — 구운 실물을 보고) · `6`(자가 검수) · `6-9`(게시 전 점검) 을 Read 하고 그 순서대로. 명령 순서는 `docs/REEL-MASTER.md` §4 의 ⑤~⑨ 와 같다(`gen-clips.sh` · `gen-say-clips.py` · `gen-voice-onetake.py` · `render-reel-frames.sh` · `compose-reel-v2.sh`). 🔴 셸 체인으로 박지 않는다 — 6-0 재검수는 판단 단계다. 🔴 `--takes` 없이(TTS 기본 · 작가 소개 편만 녹음).
   중간에 한 번 `episodes` `update {state:"baked", last_run_at, note:"합성 끝 · 검사 중"}`.
3. `./ops/runner.sh ship <slug> --json` (ship-check 하드 → 통과하면 `.ship-check.ok`). 실패면 `failed · "ship-check 반려 — <첫 줄>"` · `episodes` `update {state:"baked", note}` → **4** 로.
4. `output/drafts/<slug>/reel.mp4` 크기: **20 MiB 이하**면 `Artifact` asset 업로드 → `video:<id>` · 넘으면 `video:null, video_too_large:true, video_path:"output/drafts/<slug>/reel.mp4"`.
5. `episodes` `update {state:"ship-checked", video, video_too_large, video_path, last_run_at, note:"완성본 · 승인 ② 대기"}`.

### 3-c. `final` — 완성본 승인 → Buffer 적재 (= 승인 · ADR-0186)
1. `episodes/{id16}` 의 `buffer` 를 본다 — `status == "scheduled"` 이고 `post_id` 가 있으면 `--replace <post_id>` 를 단다(옛 글을 지워야 EP.34 처럼 둘이 안 나간다 · ADR-0712).
2. `./ops/runner.sh final <slug> [--replace <post_id>] --json` (캡션 v7 → A29~A33 → `next-slot.py --kind reel --from-buffer` → `publish-buffer.sh --channel CH`). 보관(`archive-reel.sh`)은 `publish-buffer.sh` 안에서 된다.
3. `episodes` `update {state:"queued", status:"예약", last_run_at, note:"적재 <AT>"}` (`AT` 는 runner 의 `note` 에서).
4. `events` 에 **「커밋 필요 — output/drafts/<slug> 를 사람 세션이 branch-start → branch-finish 로」** 한 줄(러너는 git 을 안 쓴다).

### 3-d. `redo-cut` — 한 컷만 다시
`./ops/runner.sh redo-cut <slug> --cut <cut> --json` (그림 승인 `.approved` 가 깨진다) → 3-a 의 2·3 과 같이 **전체 그림을 다시 업로드**하고 `pictures_approved:false` · `note:"컷 N 다시 구움 · 그림 승인 다시"`.

### 3-e. `skip` — 넘기기
`./ops/runner.sh skip <slug> --json` → `episodes` `update {state:"held", status:"계획", note:"넘김 · output/held/", last_run_at}` (문서가 없으면 아무것도 안 한다).

## 4. 승인 닫기 + 사건 원장

- 승인 문서는 **집은 저장소에** 닫는다: Supabase 면 `python3 scripts/supabase-approvals.py finish <id> --status done|failed --note "<note>"` · 아티팩트면
  `update {status:"done"|"failed", note:<runner note 또는 실패 이유>, finished_at:<NOW>}` (`if_version` = running 으로 바꿀 때 받은 version).
- 🔴 `kind:"script"` 가 **failed** 면 `proposals/{id16}` 을 `update {status:"pending", note:"실패 — <note> · 다시 승인하면 이어서 해요"}` 로 되돌린다(if_version) —
  안 그러면 제안 카드는 사라졌고 편은 script-approved 에 멈춰 사장님이 누를 자리가 없다(리뷰 #6).
- `events/{TODAY}`: `get` → 있으면 `items` 에 `{at:<NOW>, text:"<kind> <slug> — <done|failed> · <note>", level:"good"|"bad"}` 를 **덧붙여** `update`(if_version) · 없으면 `set {items:[…]}`. 🔴 한 문서에 모은다 — 사건마다 문서를 만들지 않는다(25,000 문서 캡).

## 5. 캡처 — 사장님이 성과판에 적은 숫자

`python3 scripts/supabase-approvals.py pending --captures`(행의 `follows·visits·ret2·ret5·ret15·at` · 끝나면 `finish <id> --captures --status done|failed`)를 **먼저**, 그 다음 아티팩트
`query captures where status == "pending"` → 각각:
- `follows` 나 `visits` 가 있으면 `./ops/runner.sh capture <slug> [--follows N] [--visits N] --json` (둘 다 null 이면 **부르지 않는다** — runner.sh 가 종료 2 로 거절한다 · 리뷰 I2).
- `ret2/ret5/ret15` 가 하나라도 있으면 `python3 scripts/log-insight.py <slug> --ret2 A --ret5 B --ret15 C --at <captures.at>`(유지 곡선 · P3 · 없는 값은 빼고 · `--at` 은 문서의 `at`).
- 원장에 없는 편(둘 다 종료 4/2 + 「원장에 없는 편」)이면 `failed · "원장에 없는 편 — 수집기가 먼저 매핑해야 해요"`.
→ `ok` 면 `update {status:"done", finished_at}` · 종료 4(원장에 없는 편)·실패면 `update {status:"failed", note:"원장에 없는 편 — 수집기가 먼저 매핑해야 해요"|<note>}`. 🔴 조용히 버리지 않는다.

## 6. 판정 · 귀속 · 대조 · 거울 (승인이 없어도 매번 · P3 결정 보드)

0. `T=$(mktemp -d "${TMPDIR:-/tmp}/lt-cockpit-XXXXXX")`. 아래 넷은 **원장만 읽고 원장·판정 파일만 쓴다**(git 없음 · 네트워크는 Buffer 한 번).
1. **판정** `python3 scripts/judge-episodes.py` → `data/judgments/<slug>.json`(게시 7일 지난 편 · 가설·변수 있는 편). 요약 한 줄(이김 a 짐 b 모름 c)을 기억한다.
2. **48시간 귀속** `python3 scripts/attribute-inflow.py` → 원장 `inflow`(일별 원본이 없으면 null — 토큰·RPC 가 열려야 찬다).
3. **삼각 대조** `python3 scripts/triangulate-metrics.py --json` → 원장 `triangulation`. **exit 1 이면** stdout 의 불일치 편·지표를 띠에 red 로(`html:"수치 불일치 · <slug> — views 10.2% · reach 9.1%"`). 측정 시각이 24h 넘게 다른 짝은 알아서 안 견준다.
4. **거울 — versions 지도** (🔴 없으면 배치 전체가 거절된다 · 리뷰 #1):
   `ArtifactData list episodes` with `query.limit 1000` · `out_dir "$T/listing"` → 결과 글의 줄 `- "<doc_id>"  N bytes  version V  "<path>"` 과 50개 넘어 접힌 꼴
   `[33 more … (id, version): "<doc_id>" V, …]` 에서 **전부** `{doc_id: V}` 로 긁는다(`next_cursor` 가 있으면 다음 쪽도).
   `ArtifactData list judgments`(같은 식) → 키는 `"judgments/<doc_id>": V`. `ArtifactData get account/snapshots` → 있으면 `"account/snapshots": V`.
   셋을 합쳐 `$T/versions.json` 으로 쓴다. 확인: episodes 키 수 == `$T/listing/episodes/*.json` 파일 수. 다르면 5·6 을 건너뛰고 strip 에 warn.
5. `python3 scripts/export-episodes.py --out "$T/episodes.json" --db-batch "$T/versions.json" "$T/batch"` → `$T/batch-1.json`, `-2.json`… (episodes + `account/snapshots` + `judgments/{id16}` · 기존은 update+if_version ·
   🔴 출력에 「Buffer 없이」가 있으면 기존 문서의 상태 칸은 보존된 것 — 그날은 7 을 건너뛰고 strip 에 「Buffer 를 못 읽었어요」 warn).
   Buffer 글 목록은 20분 캐시(`data/.cache/` · `LT_BUFFER_CACHE_MIN`)라 5 와 7 이 **한 번만** 친다(2026-10-19 429 실측).
6. 배치 파일마다 `ArtifactData batch` with 그 `writes` 배열 그대로. 거절된 항목은 다음 실행이 다시 쓴다 — 재시도하지 않는다.
   🔴 **Supabase 에도**(ADR-0746 D2): `python3 scripts/supabase-mirror.py --from-episodes "$T/episodes.json"` — 같은 파일에서 편·판정·계정을 upsert 한다.
   표가 아직 없으면(ⓘ 「표 없음」) 건너뛴다. **종료 1 이면**(401·5xx·연결 · 리뷰 I1) 띠에 warn 「Supabase 거울 실패 — 키·주소」 한 줄. 이게 데이터 길의 본줄이고 아티팩트 배치는 페이지가 옮겨 갈 때까지의 이중 쓰기다.
7. **Buffer 대조** `python3 scripts/reconcile-buffer.py --json` (종료 1 = red 있음) → `findings[]` 를 알림으로(`KIND_KO`: duplicate 같은 편 둘 · unexpected_sent 예정 없던 발행 · slot_mismatch 자리 어긋남 ·
   missing Buffer 에 없음 · unknown_slot 자리 모름 · today_slot 오늘 19:00 자리 · not_sent 아직 안 나감). 발견 0 이면 good 한 줄 「로그와 Buffer 가 같은 말을 해요 · 글 N개」.
8. **수집 신선도** — 원장(`data/insights/*.json` · `_` 제외)의 `measured_at` 최댓값이 지금보다 **36시간** 넘게 낡았으면 warn
   「수집이 N일째 안 돌았어요 — 07:00 시계(launchd · cockpit-main)를 봐 주세요 · 마지막 <날짜>」. 그날 `events` 에 「수집 경고 보냄」이 없으면 `./scripts/send-telegram.sh --text "<같은 문장>"` 한 번 + events 기록(하루 한 번).
9. `today/strip` `get` → `set {alerts, generated_at:<NOW>, by:"cockpit-runner"}` (if_version). alerts 순서: 삼각 red → 대조 red/warn → 신선도 warn → 판정 info(「판정 N · 이김 a 짐 b 모름 c」) → good/info.
   🔴 `generated_at` 이 조종간 머리의 「러너 N분 전」이다 — **매 실행 끝에 반드시 쓴다.**
   같은 `{alerts, generated_at, by}` 를 `$T/strip.json` 에 쓰고 `python3 scripts/supabase-mirror.py --strip "$T/strip.json"` — Supabase 띠도 같이(ADR-0746 D3).
   `events/<TODAY>` 를 덧붙였으면 그 `items` 를 `$T/events.json` 에 쓰고 `python3 scripts/supabase-mirror.py --events-day <TODAY> --events "$T/events.json"`.

## 7. 끝 — 한 줄

「러너 <NOW> · 승인 처리 N(실패 M) · 캡처 N · 판정 N(이김 a 짐 b 모름 c) · 삼각 불일치 N · 거울 N편(배치 K) · 대조 발견 N(red R)」. 그 밖의 말은 하지 않는다.

## 함정
- 🔴 **크레딧은 승인 문서가 있을 때만** — `gen-scenes`·`gen-clips`·`gen-say-clips`·음성은 3-a·3-b·3-d 안에서만 부른다. 거울·대조는 공짜다.
- 🔴 **`approve-scenes.sh` 뒤에 그림이 바뀌면 해시가 깨진다** — 3-b 에서 그림을 다시 굽지 않는다. 바꾸려면 사장님이 `redo-cut` 을 누른다.
- 🔴 **같은 승인을 둘이 집는 자리**는 `running` 선점(`if_version`)이 막는다 — 거절되면 그 승인은 남의 것이다.
- 🔴 **`REPO`(cockpit-main) 하나에서만 돌린다** — 그림·클립·완성본은 gitignore 라 다른 체크아웃엔 없다. 러너가 만든 편의 산출물은 전부 여기 산다.
  이 워크트리를 지우려면 먼저 `return-artifacts.sh`(ADR-0236) · `worktree-gc.sh` 는 유료 산출물이 있으면 안 지운다(ADR-0205).
- `Artifact` asset 업로드는 20 MiB/파일 — 완성본이 넘으면 `video_too_large` 로 **그 사실을 적는다**(정지 그림으로 대신하지 않는다).
- 🔴 **두 저장소(Supabase · 아티팩트)가 잠깐 갈릴 수 있다** — 둘 다 같은 `$T/episodes.json` 에서 나오므로 순서만 지키면 같아진다. 페이지가 `/admin` 으로 가면(ADR-0746 D4) 아티팩트 쓰기를 걷는다.
