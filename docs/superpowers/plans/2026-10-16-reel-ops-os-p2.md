# 릴스 운영 성과 OS — P2 구현 계획 (조종간 · 러너 · 제안함)

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 사장님이 **한 화면**(조종간)에서 아침에 올라온 대본을 승인하면 그림이 구워져 같은 화면에 오고, 그림을 승인하면 영상이 구워져 오고, 영상을 승인하면 Buffer 에 적재되며, 그 사이 «어디까지 갔나»와 나간 편의 성과가 같은 화면에서 보인다.

**Architecture:** 조종간은 어제 목업과 **같은 아티팩트**(같은 링크)를 `db`·`assets`·`user` 능력으로 다시 발행한 것이다. 페이지는 `db` 에 **승인만 쓰고**(`approvals/`), 읽기는 `proposals/`·`episodes/`·`today/` 를 구독한다. 공정을 실제로 돌리는 것은 **Claude 예약 작업 둘**(앱이 켜져 있을 때 돈다 · `cockpit-runner` 15분마다 · `cockpit-propose` 07:30)이고, 결정적인 조각은 레포 스크립트(`ops/runner.sh` · `scripts/approve-script.sh` · `scripts/proposal-pack.py` · `export-episodes.py --db-batch`)가 든다. 제작 공장(gen-scenes · gen-clips · compose · ship-check · publish-buffer)은 **부르기만** 한다. 그림·영상은 아티팩트 `assets` 로 올려 `db` 문서에 id 로 가리킨다.

**Tech Stack:** HTML/CSS/JS 한 파일(의존성 0 · `claude.use("db"|"assets"|"user")`) · Python 3 표준 라이브러리 · bash 3.2 · Claude 예약 작업(`scheduled-tasks`) · `ArtifactData`(Claude 쪽 db 읽기·쓰기) · `Artifact`(발행 · `asset: true` 업로드)

**Spec:** `docs/superpowers/specs/2026-10-16-reel-ops-performance-os-design.md` (§3-6 조종간 · §3-8 러너 · §4 P2 표) · 결정 `docs/decisions/0713-…md` · 목업 https://claude.ai/artifact/UarPsBvP2as3DbH6FugYY4

## Global Constraints

- **공장은 안 고친다** — 러너는 `gen-scenes.sh` · `approve-scenes.sh` · `gen-clips.sh` · `gen-say-clips.py` · `gen-voice-onetake.py` · `render-reel-frames.sh` · `compose-reel-v2.sh` · `ship-check.sh` · `make-caption.py` · `check-comment.py` · `next-slot.py` · `publish-buffer.sh` 를 **부른다.** 그 안의 게이트(❌61 · ship-check 하드 · A29~33 · 그림 승인 없이는 크레딧 0)는 그대로 돈다.
- **사람 자리 넷은 전부 조종간 안이다** — 대본(①) · 그림(①-B) · 완성본(②) 승인 · 적재(= ② 의 버튼). **그림 승인 게이트는 남긴다**(사장님 2026-09-20 · 추천값 수락 2026-10-16).
- **페이지는 `approvals/` 와 `captures/` 에만 쓴다.** `proposals/`·`episodes/`·`today/` 는 기계(러너)가 쓴다. 상태는 러너가 계산한 값 그대로(Aside(사용자가 쓰는 다른 AI 개발 환경 · 사람이 아님) 답 9 와 같은 규칙).
- **db 문서는 256 KiB · 아티팩트당 25,000 개.** 이벤트는 **하루 한 문서**(`events/YYYY-MM-DD`)에 배열로 모은다 — 항목마다 문서를 만들지 않는다.
- **assets 는 20 MiB/파일.** 그림(png)·완성본(mp4 · 10~20 MB)은 그 안이다. 넘으면 올리지 않고 문서에 `too_large: true` 를 적고 Buffer 공개 URL 로 대신 가리킨다.
- **기존 문서에 쓸 때는 `if_version` 을 댄다**(ArtifactData 규칙 — 없으면 거절). 러너는 먼저 `list --out_dir` 로 받아 version 을 들고 쓴다.
- **빈칸은 `null`**(절대룰 7) · **토큰·키를 문서나 페이지에 넣지 않는다** · **커밋은 자기 파일만** · **bash 3.2 · 파이썬은 임시 파일로** · **고정 이름 임시 파일 금지(`$$`)**.
- **러너는 본 체크아웃이 `main` 이 아니면 아무것도 안 하고 그 사실을 적는다**(지금 `feat/profile-link-goes-live` · 커밋 위생 2). 러너는 **git 을 쓰지 않는다**(커밋·푸시 없음 · 설계서 M7 보류 그대로).
- **알림·화면 문장은 해요체.** 스크립트 로그는 기존 관례.
- **ADR 번호·EP 번호는 받는다**(`adr-claim.sh` · `ep-claim.sh`). 제안함이 여는 편은 `ep-claim.sh` 로 번호를 받는다.

## Review Focus

1. **같은 승인을 두 번 처리** — 러너가 15분마다 도는데 앞 실행이 아직 굽는 중이면 두 번째가 같은 `pending` 을 또 집는다. 승인 문서를 `running` 으로 **먼저**(if_version) 바꾸고 실패하면 건너뛴다. → Task 6 스킬 절차 · Task 3 `runner.sh` 는 멱등(이미 구운 그림이 있으면 다시 안 굽는다 · `test_script_step_is_idempotent`)
2. **본 체크아웃이 main 이 아닌데 러너가 돈다** — 옛 스크립트로 굽거나 없는 스크립트를 부른다. `runner.sh` 가 **첫 줄에서** 브랜치를 보고 멈춘다. → Task 3 `test_refuses_off_main`
3. **그림 4장 중 1장만 다시 구웠을 때 승인 해시가 깨진다**(CLAUDE.md «한 장만 바꿨으니 괜찮겠지») — `redo-cut` 뒤 `episodes/{slug}` 의 `pictures_approved` 를 **false 로 되돌리고** 페이지가 다시 승인을 요구한다. → Task 3 `redo-cut` 결과 · Task 5 화면
4. **completion 영상이 20 MiB 를 넘는다** — `assets.upload` 가 `too_large` 로 거절 → 문서에 `video: null · video_too_large: true · video_path` 를 적고 페이지는 「파일이 커서 여기선 못 틀어요 — 맥의 output/drafts/…/reel.mp4」를 보여 준다. → Task 6 절차 · Task 5 `renderVideo`
5. **사장님이 성과판에서 숫자를 적었는데 러너가 못 적는다**(원장 파일이 없는 편 · 도달 없음) — `captures/{slug}` 를 `failed` 로 바꾸고 이유를 적는다, 조용히 버리지 않는다. → Task 3 `capture` 서브커맨드 `test_capture_missing_ledger_fails_loud`

---

### Task 1: `scripts/proposal-pack.py` — 편 폴더 → 제안 문서

**Files:**
- Create: `scripts/proposal-pack.py` · `scripts/proposal-pack.test.sh`

**Interfaces:**
- Consumes: `output/drafts/<slug>/storyboard.json`(`meta` · `cuts[]` · `cuts[].vo` · `cuts[].voWho|who`) · `python3 scripts/check-flow.py <폴더>` 의 stdout(「드라마 N줄 · 사건 M (P%)」 또는 「밝힘형」)
- Produces: `pack(folder: str, flow_text: str|None) -> dict` — `{"slug","ep","title","topic","hyp","tv","ending","place","parentLine","cuts":[{"who":"said|inner|parent","vo":[...],"sec"}],"flow","flowLow","status":"pending","created_at"}`. `who` 접기: `child·밀리 → said` · `parent·엄마·아빠 → parent` · 그 밖·없음 → `inner`. `flow` 는 `사건 M/N줄 (P%) · 목표 60%+` 또는 `밝힘형 · 흐름 검사 밖` · `flowLow = P < 60`. 제목의 `==`·`//` 는 걷는다.
- CLI: `python3 scripts/proposal-pack.py <폴더> [--out <json>]` — `check-flow.py` 를 돌려 `flow` 를 채우고 JSON 을 찍거나 쓴다.

- [ ] **Step 1: 시험** — 임시 폴더에 `storyboard.json`(meta ep "EP.40" · title "a//==b==" · cuts 셋: `vo:["\"엄마 싫어!\""], voWho:["child"]` · `vo:["그게 아니라"]`(who 없음) · `vo:["해 준다니까?"], voWho:["parent"]`) → `pack(folder, "── x · 드라마 5줄 · 사건 1 (20%)")` → `print(d["ep"], d["title"], [c["who"] for c in d["cuts"]], d["flow"], d["flowLow"], d["status"])` 기대 `40 a b ['said', 'inner', 'parent'] 사건 1/5줄 (20%) · 목표 60%+ True pending`; `pack(folder, "밝힘형이라 흐름 검사 밖")` → `flow` 가 `밝힘형 · 흐름 검사 밖`, `flowLow False`.
- [ ] **Step 2: 실패 확인** — Run: `bash scripts/proposal-pack.test.sh`.
- [ ] **Step 3: 구현** — docstring 에 왜(조종간 제안함이 읽는 꼴 · 설계서 §3-6 ①). `ep` 는 정수(`re.search(r"\d+")`).
- [ ] **Step 4: 통과 확인** — Run: `bash scripts/proposal-pack.test.sh` · Expected: `PASS N FAIL 0`.
- [ ] **Step 5: 실물 한 번** — Run: `python3 scripts/proposal-pack.py output/drafts/2026-10-31-엄마싫어 | head -20`.
- [ ] **Step 6: 커밋** — `git add scripts/proposal-pack.py scripts/proposal-pack.test.sh` · 메시지 「제안 문서 포장기 — 편 폴더를 조종간 제안함 꼴로」.

---

### Task 2: `scripts/approve-script.sh` — 게이트 ① 승인 기록

**Files:**
- Create: `scripts/approve-script.sh` · `scripts/approve-script.test.sh`
- Mirror of: `scripts/approve-scenes.sh`(해시 기록 · `--check`)

**Interfaces:**
- Produces: `./scripts/approve-script.sh <폴더>` → `<폴더>/.approved-script` 에 `sha256(storyboard.json)` 한 줄 + 시각 한 줄. `--check` → 기록이 없으면 종료 1(「대본 승인이 없다 — 조종간 또는 사장님 말로 승인한 뒤」), 해시가 다르면 종료 1(「승인 뒤에 대본이 바뀌었다」), 같으면 0. `storyboard.json` 이 없으면 종료 2.
- `ops/runner.sh script` 와 `export-episodes.folder_state`(`script-approved` 단계 · `.approved-script` 가 있으면 `scripted` 대신)가 읽는다.

- [ ] **Step 1: 시험** — 임시 폴더: 기록 → `--check` 0 · `storyboard.json` 한 글자 바꿈 → `--check` 1 + 「바뀌었다」 · 기록 없이 `--check` → 1 · 폴더에 storyboard 없음 → 2.
- [ ] **Step 2: 실패 확인** · **Step 3: 구현**(approve-scenes.sh 와 같은 꼴 · `set -euo pipefail` · 해시는 `shasum -a 256` 또는 `sha256sum` 둘 다 — macOS 기본엔 `shasum`) · **Step 4: 통과 확인**.
- [ ] **Step 5: `export-episodes.py` 에 한 줄** — `folder_state` 에서 `storyboard.json` 있고 `.approved-script` 있으면 `script-approved`(scenes 없을 때). `export-episodes.test.sh` 에 단언 하나(`.approved-script` 만 있는 폴더 → `script-approved` · 접힌 상태 `계획`).
- [ ] **Step 6: 커밋** — `git add scripts/approve-script.sh scripts/approve-script.test.sh scripts/export-episodes.py scripts/export-episodes.test.sh`.

---

### Task 3: `ops/runner.sh` — 승인 하나 → 공정 하나 (결정적인 조각)

**Files:**
- Create: `ops/runner.sh` · `ops/runner.test.sh`

**Interfaces:**
- CLI: `./ops/runner.sh <서브커맨드> <슬러그> [옵션] [--dry-run] [--json]`
  - `script <슬러그>` — `approve-script.sh` → `gen-scenes.sh <폴더>`(이미 `scenes/cut*.png` 가 있으면 **안 굽는다** · 멱등) → 결과 `assets: ["output/drafts/<slug>/scenes/cutN.png", …]` · `to_state: pictured`
  - `pictures <슬러그>` — `approve-scenes.sh <폴더>` **기록만**(굽기는 스킬이 make-reel Phase 5~6 으로 한다 · 아래 Ruling) · `to_state: pictures-approved`
  - `redo-cut <슬러그> --cut N` — `gen-scenes.sh <폴더> --cut N`(옵션이 없으면 그 사실을 `note` 에 적고 종료 3 — 실행 전에 `grep -c -- '--cut' scripts/gen-scenes.sh` 로 확인) · `scenes/.approved` 를 지운다(승인이 깨졌다는 뜻 · 해시가 달라지므로 어차피 깨진다) · `to_state: pictured`
  - `ship <슬러그>` — `ship-check.sh <폴더>` 통과하면 `<폴더>/.ship-check.ok` 를 쓴다 · `assets: ["…/reel.mp4"]` · `to_state: ship-checked`
  - `final <슬러그> [--replace <옛 post_id>]` — `make-caption.py` → `check-comment.py` → `AT=$(next-slot.py --kind reel --from-buffer)` → `publish-buffer.sh <폴더> --at $AT --channel BUFFER_CHANNEL_IG_KR [--replace …]` → `to_state: queued`
  - `skip <슬러그>` — `mv output/drafts/<slug> output/held/` · `to_state: held`
  - `capture <슬러그> --follows N --visits N` — `log-insight.py <슬러그> --follows N --visits N`(원장 파일 없으면 종료 4 + 「원장에 없는 편이에요」)
  - `state <슬러그>` — `export-episodes.folder_state` 를 그대로(파이썬 한 줄)
  - 공통: **첫 줄에서** `git rev-parse --abbrev-ref HEAD` 가 `main` 이 아니면 종료 9 + 「본 체크아웃이 main 이 아니에요 — 러너를 멈춥니다」(`LT_RUNNER_ALLOW_BRANCH=1` 로 시험·개발에서만 끈다). `--dry-run` 은 부를 명령을 줄마다 찍고 종료 0. `--json` 은 `{"slug","cmd","ok","from_state","to_state","assets":[],"note","exit"}` 한 줄.
- 폴더 찾기: `output/drafts/<slug>` → 없으면 `output/held/<slug>` → 없으면 종료 2.

- [ ] **Step 1: 시험**(전부 `--dry-run` 또는 가짜 폴더 · 네트워크·크레딧 0) — `LT_RUNNER_ALLOW_BRANCH=1` 로: `script` dry-run 출력에 `approve-script.sh` 와 `gen-scenes.sh` 가 순서대로 있다 · 이미 `scenes/cut1.png` 가 있는 가짜 폴더에 `script --json` → `note` 에 「이미 있다」, `gen-scenes` 호출 없음(`test_script_step_is_idempotent`) · `final --dry-run --replace OLD` 출력에 `--replace OLD` 와 `--channel BUFFER_CHANNEL_IG_KR` · `skip` 이 가짜 폴더를 `output/held/` 로 옮긴다(임시 루트 `LT_ROOT`) · `capture` 에 원장 파일이 없으면 종료 4 + 「원장에 없는 편」(`test_capture_missing_ledger_fails_loud`) · `redo-cut` 이 `scenes/.approved` 를 지운다 · **`LT_RUNNER_ALLOW_BRANCH` 없이**(이 워크트리는 main 이 아니다) 어떤 서브커맨드든 종료 9(`test_refuses_off_main`).
- [ ] **Step 2: 실패 확인** · **Step 3: 구현**(`LT_ROOT` 로 레포 루트를 바꿀 수 있게 — 시험이 임시 루트를 준다 · `--json` 은 `python3 -c` 로 안전하게 조립) · **Step 4: 통과 확인**.
- [ ] **Step 5: 커밋** — `git add ops/runner.sh ops/runner.test.sh`.

---

### Task 4: `export-episodes.py --db-batch` — 원장 → db 거울용 배치

**Files:**
- Modify: `scripts/export-episodes.py` · `scripts/export-episodes.test.sh`

**Interfaces:**
- Produces: `db_batches(episodes: list[dict], existing: dict[str, int]) -> list[list[dict]]` — `episodes/{slug}` 마다 한 항목. 문서가 이미 있으면(`existing[slug] = version`) `{"op":"update","collection":"episodes","doc_id":slug,"data":{...},"if_version":v}`(**update = 병합** — 러너가 쓴 `pictures`·`video`·`pictures_approved` 를 지우지 않는다), 없으면 `{"op":"set", …}`. **50개씩** 자른다.
- CLI: `python3 scripts/export-episodes.py --db-batch <listing_dir> <out_prefix>` — `<listing_dir>/episodes/<slug>.json`(ArtifactData `list --out_dir` 가 남긴 파일 · 안에 `version`)에서 `existing` 을 읽고 `<out_prefix>-1.json`, `-2.json`… 을 쓴다(각각 `{"writes":[…]}`). `--no-buffer` 와 같이 쓸 수 있다.
- `doc_id` 는 슬러그 그대로(한글 허용? — db 경로 세그먼트는 `[A-Za-z0-9_\-.~:@+]` 만이다 → 🔴 **슬러그를 그대로 못 쓴다.** `doc_id = sha1(slug)[:16]` 로 하고 문서 안에 `slug` 를 둔다. 페이지·러너는 `slug` 필드로 찾는다).

- [ ] **Step 1: 시험** — 51편 가짜 목록 + `existing` 에 2편(version 3·7) → `db_batches` 가 두 묶음(50·1) · 그 2편은 `update`+`if_version`, 나머지 `set` · `doc_id` 가 16자 영숫자 · 문서 `data.slug` 가 원 슬러그.
- [ ] **Step 2: 실패 확인** · **Step 3: 구현** · **Step 4: 통과 확인**.
- [ ] **Step 5: 커밋**.

---

### Task 5: 조종간 페이지 v1 — 같은 링크, 진짜 저장소

**Files:**
- Create: `ops/cockpit/index.html`(목업 `littletale-opsroom.html` 에서 출발 · 데이터 블록을 걷고 db 구독으로)
- Publish: `Artifact` 에 `url: https://claude.ai/artifact/UarPsBvP2as3DbH6FugYY4` · `capabilities: {db: {}, assets: {}, user: {}}` · `contract: "latest"` · icon 유지

**Interfaces (db 문서 꼴 — 러너·제안함 스킬과 공유):**
- `proposals/{id16}` = Task 1 `pack()` 꼴 + `status: pending|approved|skipped` · `approved_at`
- `approvals/{auto}` = `{slug, kind: "script"|"pictures"|"final"|"redo-cut"|"skip", cut?, at, status: "pending"|"running"|"done"|"failed", note?, finished_at?}` — **페이지가 쓴다**(`collection("approvals").add`)
- `episodes/{id16}` = Task 4 거울 + 러너가 더하는 `state`(11단계) · `pictures: [asset id…]` · `pictures_approved: bool` · `video: asset id|null` · `video_too_large?` · `video_path?` · `last_run_at` · `note`
- `captures/{auto}` = `{slug, follows, visits, at, status: pending|done|failed, note?}` — **페이지가 쓴다**
- `today/strip` = `{alerts:[{level, html, meta}], generated_at}` · `events/YYYY-MM-DD` = `{items:[{at, text, level}]}`

**화면 계약(목업 그대로 · 바뀌는 것만):**
- 제안함: `proposals` where `status == "pending"` 구독. 「대본 승인」 → `approvals.add({slug, kind:"script", at, status:"pending"})` + 해당 proposal `update({status:"approved", approved_at})` → 카드가 사라지고 토스트 「승인했어요. 러너가 15분 안에 그림을 굽기 시작해요(앱이 켜져 있을 때)」. 「넘기기」 → `approvals.add(kind:"skip")` + proposal `skipped`. 「고치기」 → 토스트 「채팅에서 cut2 를 ○○로 라고 말해 주세요 — 교정 책상이 그 자리예요」(v1 은 편집 안 함).
- 진행판: `episodes` where `status in ["계획","제작 중","예약"]` 구독 → 레일은 `state` 로 · `pictures` 가 있고 `pictures_approved != true` 면 그림 격자(`/_blob/<id>`) + 「그림 승인 → 클립 굽기」(`approvals.add(kind:"pictures")`) + 컷마다 「이 컷 다시」(`kind:"redo-cut", cut:n`) · `state == "ship-checked"` 고 `video` 있으면 `<video controls src="/_blob/<id>">` + 「완성본 승인 → 버퍼 적재」(`kind:"final"`) · `video_too_large` 면 안내문 · `approvals` 중 이 편의 `pending|running` 이 있으면 버튼을 잠그고 「처리 중…」.
- 성과판: `episodes` where `status == "발행"` 구독(지표 포함) · 캡처 칸 저장 → `captures.add(...)` → 토스트 「원장에 적어요 — 다음 러너 실행 때」.
- 오늘 띠: `today/strip` 구독. 머리에 「러너 마지막 실행 HH:MM」(`episodes` 의 `last_run_at` 최댓값 또는 `today/strip.generated_at`) — **15분 넘게 낡으면 🟡 「앱이 꺼져 있나요?」**.
- `claude.use(...)` 가 `null` 이면(권한 없음·로그아웃) 각 판에 「읽기 전용 · 로그인」 안내. 버튼은 `user.can("data.write")` 가 false 면 숨긴다.

- [ ] **Step 1: 데이터 블록 걷기** — 목업의 `const DATA = …` 와 `live` 상태 조작을 전부 걷고 `db` 구독으로 바꾼다. 렌더 함수(`proposalCard` · `progressCard` · `perfCard` · `rail`)는 **그대로** 쓴다 — 입력 꼴만 위 문서 꼴로 맞춘다. 구독은 판마다 **한 번**(subscribe-once 규칙).
- [ ] **Step 2: 발행** — `Artifact` publish(위 url · capabilities · contract latest · description 「조종간 v1 — 승인하면 러너가 굽는다」).
- [ ] **Step 3: 기능 한 바퀴(한 번만)** — ArtifactData `list` `proposals`·`approvals`·`episodes`(비어 있으면 빈 목록이 정상) · `set today/strip` 에 알림 둘(🟡 「러너가 아직 한 번도 안 돌았어요」 · 🔵 「제안함은 내일 07:30 부터」) · 페이지를 열어 띠가 보이는지 확인 · 사장님께 「무엇을 눌러 봤고 무엇은 못 봤는지」 한 줄.
- [ ] **Step 4: 거울 한 번** — Task 4 로 `episodes` 첫 적재(`export-episodes.py --db-batch` → ArtifactData `batch` ×N). 진행판·성과판이 찬다.
- [ ] **Step 5: 커밋** — `git add ops/cockpit/index.html`.

---

### Task 6: 러너·제안함 스킬 + 예약 작업 둘 + 문서

**Files:**
- Create: `.claude/skills/cockpit-runner/SKILL.md` · `.claude/skills/cockpit-propose/SKILL.md`
- Create (예약 작업 · 도구 호출): `cockpit-runner` (`*/15 * * * *`) · `cockpit-propose` (`30 7 * * *`)
- Modify: `docs/USER-TASKS.md`(P6 「조종간 — 앱을 켜 두세요」) · `docs/REEL-MASTER.md` §4 머리에 「조종간 경로」 한 줄 · `docs/decisions/0713-…md` 에 「## 정정 — 2026-10-16 저녁 (D5 러너)」 절

**Interfaces — `cockpit-runner` 스킬 절차(자기완결 · 예약 작업 프롬프트가 이 파일을 Read 한다):**
1. `cd ~/dev/little-tale-marketing` · `git rev-parse --abbrev-ref HEAD` ≠ `main` 이면 `today/strip` 에 🔴 「본 체크아웃이 main 이 아니에요 — 러너가 멈춰 있어요」 를 쓰고 **끝**.
2. `ArtifactData query approvals where status == "pending"` (url 고정) → 각 승인: `update status:"running"`(if_version · 실패하면 건너뜀 — 다른 실행이 집었다).
3. kind 별: `script` → `ops/runner.sh script <slug> --json` → 그림을 `Artifact publish asset:true file_paths:[…]`(≤25) → `episodes/{id16}` `update {state, pictures:[ids], pictures_approved:false}` · `pictures` → `runner.sh pictures` 기록 → **make-reel 스킬 Phase 5 ~ 6-9 를 그대로 따라 굽는다**(클립 · 음성 · 프레임 · 합성 · 재검수 · ship-check) → `runner.sh ship <slug> --json` → `reel.mp4` 를 asset 으로(20 MiB 넘으면 `video_too_large`) → `episodes` `update {state:"ship-checked", video}` · `final` → `runner.sh final <slug> [--replace <episodes.buffer.post_id if status scheduled>] --json` → `update {state:"queued"}` · `redo-cut` → `runner.sh redo-cut --cut N` → 그림 재업로드 · `pictures_approved:false` · `skip` → `runner.sh skip`.
4. 승인 문서 `update {status:"done"|"failed", note, finished_at}` · `events/YYYY-MM-DD` 에 한 줄 append(get → update).
5. `captures` pending → `runner.sh capture …` → done/failed.
6. 거울: `ArtifactData list episodes --out_dir /tmp/…` → `export-episodes.py --db-batch /tmp/… /tmp/batch` → `batch` ×N. `reconcile-buffer.py --json` → `today/strip` set(if_version) — 발견을 알림 꼴로.
7. 끝에 한 줄 요약(처리 N · 실패 N · 거울 N편).

**`cockpit-propose` 절차:** `main` 확인 → `proposals` pending 이 3 이상이면 끝 → `performance-planner` 로 주제 3안 → 안마다 `ep-claim.sh` · `new-reel.sh <slug> "<제목>"` → `reel-writer`(check-flow --winners 먼저) → `check-storyboard.py` 통과까지 최대 2회 고침, 못 하면 그 안은 버리고 `events` 에 적는다 → `proposal-pack.py <폴더> --out /tmp/p.json` → `ArtifactData set proposals/{id16}`(file_path) · `storyboard.json meta.proposal = {by:"cockpit-propose", at}`.

- [ ] **Step 1: 스킬 둘을 쓴다** — 위 절차를 번호 그대로 · 아티팩트 url · `id16 = sha1(slug)[:16]` 셈법 · 「절대 git 을 쓰지 않는다」 · 「크레딧이 드는 단계(gen-scenes · gen-clips · 음성)는 승인 문서가 있을 때만」.
- [ ] **Step 2: 예약 작업 둘 생성** — `create_scheduled_task`(`taskId: cockpit-runner` · `cronExpression: */15 * * * *` · prompt: 「`~/dev/little-tale-marketing` 에서 `.claude/skills/cockpit-runner/SKILL.md` 를 Read 하고 그 절차를 그대로 따른다. 승인이 없으면 거울·대조만 하고 끝낸다」 · `notifyOnCompletion: false`) · `cockpit-propose`(`30 7 * * *`).
- [ ] **Step 3: 러너를 한 번 손으로 돌린다** — `run_scheduled_task cockpit-runner` → 본 체크아웃이 main 이 아니므로 **🔴 멈춤 알림이 `today/strip` 에 서는지** 확인(그게 지금 맞는 동작이다).
- [ ] **Step 4: 문서** — USER-TASKS P6(앱이 켜져 있어야 러너가 돈다 · 조종간 링크 · 본 체크아웃 main) · REEL-MASTER §4 한 줄 · ADR-0713 정정 절(D5: launchd 가 db 를 못 읽어 러너는 **앱 예약 작업**이다 · 한계 = 앱이 켜져 있을 때 · 2주 뒤 재검토).
- [ ] **Step 5: 커밋** — `git add .claude/skills/cockpit-runner/SKILL.md .claude/skills/cockpit-propose/SKILL.md docs/USER-TASKS.md docs/REEL-MASTER.md docs/decisions/0713-the-cockpit-lives-in-the-repo-and-aside-reads-episodes-json.md`.

---

### Task 7: 끝 — main 도착

- [ ] **Step 1** — `./scripts/premerge-check.sh` · Expected: 통과(새 짝 시험 넷 포함).
- [ ] **Step 2** — `./scripts/branch-finish.sh` · Expected: PR 머지 · main 도착.
- [ ] **Step 3** — 사장님께: 조종간 링크 · 「앱을 켜 두면 15분마다 승인을 처리해요」 · 본 체크아웃 main 전환이 선행 조건 · 다음 아침 07:30 첫 제안 3편.

---

## 자기 검토

- **§3-6 세 판 + 오늘 띠** → Task 5 · **§3-8 러너(승인 = 시작 · 한 번에 한 공정 · 공장 게이트 그대로 · 폴더에만 씀)** → Task 3 + Task 6 · **§4 P2 표** 2-1 저장소 → Task 5(db) · 2-2 러너 → Task 3·6 · 2-3 제안함 → Task 6 propose + Task 1 · 2-4 페이지 → Task 5 · 2-5 approve-script → Task 2 · 2-6 월요일 한 장 → **이 계획 밖**(P1 의 주간은 room.py brief 가 맡는다 · 보류) · 2-7 캡처 묶음 → 성과판 캡처 칸(Task 5) + `capture`(Task 3)로 **대체**.
- **이름 일치:** `id16 = sha1(slug)[:16]`(Task 4·5·6) · 승인 `kind` 다섯(Task 3 서브커맨드 = Task 5 버튼 = Task 6 분기) · `episodes` 필드 `state·pictures·pictures_approved·video·video_too_large·video_path·last_run_at`(Task 4 update 가 보존 · Task 5 읽음 · Task 6 씀) · `.ship-check.ok`(Task 3 ship 이 쓰고 `export-episodes.folder_state` 가 읽는다 — P1 에서 미리 둔 자리).
- **Review Focus 5건:** 1 → Task 3 멱등 시험 + Task 6 running 선점 · 2 → Task 3 `test_refuses_off_main` · 3 → Task 3 redo-cut + Task 5 · 4 → Task 6 절차 + Task 5 · 5 → Task 3 capture 시험.
- **Ruling(선):** 「그림 승인 → 완성본」 공정은 `runner.sh` 가 아니라 **러너 스킬이 make-reel Phase 5~6 을 따라** 돌린다 — 그 구간엔 판단 단계(Phase 6-0 재검수 · 클립 프롬프트 점검)가 있어 셸 체인으로 박으면 공장 규칙을 우회한다. `runner.sh` 는 양 끝(기록 · ship 표식 · 적재)만 든다. 틀리면 그 구간의 재현성이 세션 품질에 달리는 비용.
- **Ruling(선):** 러너는 launchd 가 아니라 **앱 예약 작업**이다 — launchd 는 db 를 못 읽는다(ArtifactData 는 Claude 도구). 한계는 앱이 켜져 있을 때만 돈다는 것(ADR-0481 교훈 1). 2주 실측 뒤 클라우드 루틴 검토. ADR-0713 D5 정정 절로 적는다.
