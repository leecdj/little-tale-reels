# 릴스 운영 성과 OS — P1 구현 계획 (원장 · 대조 · 수집 · 내보내기 · 시계)

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 「뭐가 나갔고 뭐가 남았는지」를 Buffer 를 증인으로 삼아 기계가 매일 세 번 대조하고, 성과 원장이 인스타 공식 API 로 매일 자라며, 그 둘을 `data/episodes.json` 하나로 내보내 Aside(사용자가 쓰는 다른 AI 개발 환경 · 사람이 아님) 와 다음 단계(조종간)가 같은 숫자를 읽게 한다.

**Architecture:** 제작 공장은 건드리지 않는다. 신설 스크립트 넷(`reconcile-buffer.py` · `buffer-delete-post.sh` · `collect-ig-insights.py` · `export-episodes.py`)이 기존 원장(`output/queued.log` · `data/insights/*.json`)과 Buffer·인스타 API 를 **읽어** 파생물(`output/posted.log` · `data/episodes.json`)을 쓴다. Buffer 를 **바꾸는** 자리는 `publish-buffer.sh --replace` 안의 옛 글 삭제 하나뿐이다. 시계는 기존 launchd 설치기(`ops/install-schedule.sh`)를 세 작업으로 넓힌다.

**Tech Stack:** Python 3 표준 라이브러리만(`urllib` · `json` · `statistics`) · bash 3.2 호환 쉘 · 짝 시험 `*.test.sh`(파이썬은 임시 파일로 부른다) · launchd · Buffer GraphQL(`api.buffer.com`) · Instagram API with Instagram Login(`graph.instagram.com/v21.0`)

**Spec:** `docs/superpowers/specs/2026-10-16-reel-ops-performance-os-design.md` (v2 · §3-1 상태 기계 · §3-3 시계 · §3-5 지표 · §3-7 episodes.json 계약 · §4 P1 표)

## Global Constraints

- **Buffer 를 바꾸는 명령은 `deletePost` 하나, 자리는 `publish-buffer.sh --replace` 안뿐이다.** 대조기·수집기·내보내기는 Buffer 에 **쓰지 않는다**(설계서 §3-0 원칙 4).
- **빈칸은 `null` 이다. 0 이 아니다**(절대룰 7). API 가 빈 `data: []` 를 주면 그 칸은 `null` 로 둔다.
- **토큰·키를 화면에 찍지 않는다.** `IG_ACCESS_TOKEN` · `BUFFER_API_KEY` 는 `.env` 에서만 읽고 로그·오류 메시지에 값이 섞이지 않게 한다.
- **조인 키는 슬러그 ← Buffer `post_id` ← 인스타 `shortcode`** 다. **EP 번호를 키로 쓰지 않는다**(겹침 15건 · 설계서 §3-2).
- **원장 형식은 그대로다.** `output/queued.log` 는 탭 5열 `<적재일>\t<슬러그>\t<종류>\t<post_id>\t<dueAt UTC>` · `output/posted.log` 는 탭 4열 `<게시일 YYYY-MM-DD>\t<슬러그>\t<종류>\t<게시ID>`(`docs/WORKFLOW.md` 폴더 지도). 머리줄을 넣지 않는다.
- **`data/insights/<슬러그>.json` 의 손 실측(`hand` 블록 · `follows` · `profile_visits`)을 기계가 덮지 않는다.** API 값은 **빈 칸만** 채우고 출처를 `follows_source: "ig-api"` 처럼 적는다.
- **bash 3.2 에서 돈다.** `mapfile -d` · `declare -A` 금지. 파이썬 조각은 `$(python3 - <<EOF)` 가 아니라 **임시 파일**로(`collect-ig-metrics.test.sh` 머리말). macOS 엔 `timeout` 이 없다.
- **고정 이름 임시 파일 금지** — `$$` 로 가르고 `trap` 으로 치운다. 경로는 한글이라 `git diff --name-only` 를 grep 하지 않는다(`-z`).
- **자기가 만진 파일만 `git add`.** `git add -A` · `git add .` · `git commit -a` 금지.
- **ADR 번호는 `./scripts/adr-claim.sh` 로 받는다.** 세지 않는다. 받은 번호는 계속 그 것이다.
- **사장님께 가는 알림 문장은 해요체**(절대룰 1 은 대외 산출물 규칙이지만 폰 알림도 사장님이 읽는 글이다). 스크립트 내부 로그는 기존 관례(한다체)대로.
- **커밋 메시지는 한국어 한 문장 + 왜**(이 레포 관례). 끝에 `Co-Authored-By: Claude Fable 5.1 <noreply@anthropic.com>`.
- **launchd 는 본 체크아웃(`~/dev/little-tale-marketing`)에 설치한다.** 워크트리 경로에 걸면 설치기가 경고한다 — 그 경고가 나오면 멈춘다.

## Review Focus

1. **같은 편의 글이 둘인데 하나가 `draft`** — Aside 레인 초안이다. 중복 판정은 `scheduled`·`sending`·`sent` 만 센다. → Task 1 `test_duplicate_ignores_draft`
2. **Buffer 가 `dueAt` 을 비워 돌려준 글** — 대조기가 터지지 않고 그 글을 «자리 모름»으로 보고한다. → Task 1 `test_missing_dueat_is_unknown_not_crash`
3. **`--replace` 의 옛 글이 이미 `sent`** — Buffer 에서 지워도 인스타 글은 안 지워진다. 삭제를 **거부**하고 「인스타에서 직접」이라고 말한다. → Task 2 `delete refuses sent`
4. **인스타 API 가 메트릭에 `data: []` 를 준 편** — 0 이 아니라 `null`. 손 실측 `follows` 가 있으면 API 값이 와도 덮지 않는다. → Task 4 `test_empty_data_is_null` · `test_hand_follows_not_overwritten`
5. **EP 번호가 같은 두 편**(EP.23 이 셋이다) — `episodes.json` 에 **각자 슬러그로 둘 다** 나간다. 합치지 않는다. → Task 5 `test_duplicate_ep_numbers_stay_separate`

---

### Task 1: `reconcile-buffer.py` — 로그 ↔ Buffer 대조 (읽기 전용)

**Files:**
- Create: `scripts/reconcile-buffer.py`
- Create: `scripts/reconcile-buffer.test.sh`
- Read only: `scripts/collect-ig-metrics.py`(`gql` · `load_env` · `map_slug` · `folder_captions` · `read_queued` · `shortcode` 를 **import 해서 쓴다** — Buffer 클라이언트를 두 번 쓰지 않는다. 불러오는 법은 `collect-ig-metrics.test.sh` 의 `importlib.util.spec_from_file_location` 꼴)

**Interfaces:**
- Consumes: `output/queued.log`(5열) · Buffer `posts(status:[scheduled,sending,sent])` 노드(`id status dueAt sentAt createdAt updatedAt sharedNow externalLink text assets{source}`) · `send-telegram.sh --text "<메시지>"`
- Produces:
  - `load_queued(path: str) -> list[dict]` — 행마다 `{"logged_at","slug","kind","post_id","due_at"}`. 5열 미만 행은 `due_at=None`.
  - `fetch_posts(channel_id: str, statuses: list[str]) -> list[dict]` — 위 필드의 노드 목록(페이지 전부).
  - `reconcile(queued: list[dict], posts: list[dict], now: datetime, slug_of: Callable[[dict], str|None]) -> list[dict]` — **순수 함수.** 발견 하나 = `{"kind","level","slug","post_id","detail"}`. `kind` 는 다음 중 하나:
    `duplicate`(같은 슬러그가 scheduled/sending/sent 둘 이상 · level `red`) · `unexpected_sent`(`sent` 인데 `sharedNow` 이거나 `sentAt` 이 로그 `due_at` 보다 10분 넘게 이르다 · `red`) · `slot_mismatch`(`scheduled` 인데 `dueAt` ≠ 로그 `due_at` · `yellow`) · `missing`(로그에 있고 Buffer 에 없다 · `yellow`) · `unknown_slot`(`dueAt` 비어 있음 · `yellow`) · `today_slot`(오늘 19:00 KST 에 `scheduled` 가 정확히 1편이 아니다 · `red` · **preflight 모드만**) · `not_sent`(오늘 19:00 글이 `now` 기준 아직 `sent` 가 아니다 · `red` · **postflight 모드만**).
  - `posted_rows(posts: list[dict], slug_of) -> list[tuple[str,str,str,str]]` — `sent` 글마다 `(sentAt KST 날짜, slug, "reel", shortcode or post_id)`.
  - `write_posted(path: str, rows) -> int` — 이미 있는 `(slug, 게시ID)` 는 건너뛴다(멱등). 추가한 줄 수를 돌려준다.
  - CLI: `python3 scripts/reconcile-buffer.py [--preflight|--postflight] [--write-posted] [--notify] [--json] [--now <ISO8601>] [--channel <id>]`. 종료코드 0 = red 없음 · 1 = red 있음 · 2 = Buffer 조회 실패. `--notify` 는 red 가 있을 때만 `send-telegram.sh --text` 를 **한 번** 부른다(발견을 줄바꿈으로 묶어 한 통).

- [ ] **Step 1: 짝 시험을 쓴다** — `scripts/reconcile-buffer.test.sh`. 임시 파이썬 파일로 모듈을 불러 아래를 단언한다(날짜는 `--now` 주입 · 2026-10-16T10:00:00+09:00 고정).

```python
# 로그: EP.34 가 post A(01:26 생성)·post B(14:38 생성) 둘 다 10-17T10:00Z 예약으로 적혀 있다
q = [row("2026-10-30-아빠죽어","A","2026-10-17T10:00:00.000Z"), row("2026-10-30-아빠죽어","B","2026-10-17T10:00:00.000Z"),
     row("2026-10-31-엄마싫어","C","2026-10-18T10:00:00.000Z")]
posts = [post("A","sent",due="2026-10-16T05:14:20Z",sent="2026-10-16T05:15:18Z",shared_now=True),
         post("B","sent",due="2026-10-16T05:44:46Z",sent="2026-10-16T05:45:42Z",shared_now=True),
         post("C","scheduled",due="2026-10-18T10:00:00.000Z"),
         post("D","draft",due="2026-09-29T11:00:00.000Z")]        # Aside 초안 — 센 안 된다
f = rec.reconcile(q, posts, now, slug_of)
print("DUP", sum(1 for x in f if x["kind"]=="duplicate"))                 # 기대 1 (EP.34 한 건)
print("UNEXP", sorted(x["post_id"] for x in f if x["kind"]=="unexpected_sent"))   # 기대 ['A','B']
print("DRAFT_IGNORED", any(x["post_id"]=="D" for x in f))                # 기대 False
print("NO_DUE", [x["kind"] for x in rec.reconcile([], [post("E","scheduled",due=None)], now, slug_of)])  # 기대 ['unknown_slot']
print("PREFLIGHT", [x["kind"] for x in rec.reconcile(q, posts, now, slug_of, mode="preflight")])  # 오늘 19:00 scheduled 0편 → 'today_slot' 포함
rows = rec.posted_rows(posts, slug_of); n1 = rec.write_posted(tmp, rows); n2 = rec.write_posted(tmp, rows)
print("POSTED", n1, n2)                                                   # 기대 2 0 (멱등)
```

- [ ] **Step 2: 돌려서 실패를 확인한다** — Run: `bash scripts/reconcile-buffer.test.sh` · Expected: `❌` 줄들 · 「No such file」또는 import 실패.

- [ ] **Step 3: `scripts/reconcile-buffer.py` 를 구현한다** — 위 Interfaces 의 시그니처 그대로. `slug_of(node)` 는 CLI 에서 `cig.map_slug(node, cig.read_queued(), cig.folder_captions())[1]` 로 만들어 넘긴다. 머리 docstring 에 **왜**(2026-10-16 EP.34 · 로그 10-17 ↔ Buffer 10-16 `sent` ×2 · `sharedNow`)와 「이 스크립트는 Buffer 에 쓰지 않는다」를 적는다. 사람 보는 표는 `rank-performance.py` 꼴(슬러그 폭 30 · 탭 아님). `--notify` 문장은 해요체 한 통: 첫 줄 `🔴 Buffer 대조 — 발견 N건`, 다음 줄부터 `· <kind 한국어> <슬러그> — <detail>`.

- [ ] **Step 4: 시험 통과 확인** — Run: `bash scripts/reconcile-buffer.test.sh` · Expected: `❌` 0줄, 마지막 줄 `PASS N FAIL 0`.

- [ ] **Step 5: 실물로 한 번 돌린다(읽기만)** — Run: `python3 scripts/reconcile-buffer.py --json | head -40` · Expected: EP.34 두 글이 `unexpected_sent` 로, 내일 10-17 자리는 preflight 모드에서 `today_slot` 이 **안** 뜬다(오늘이 아니라서). 종료코드 1.

- [ ] **Step 6: 커밋**

```bash
git add scripts/reconcile-buffer.py scripts/reconcile-buffer.test.sh
git commit -m "Buffer 대조기 — 우리 로그는 증인이 아니라서 Buffer 글 상태로 편의 자리를 다시 센다 (EP.34 · 설계서 P1-1)

Co-Authored-By: Claude Fable 5.1 <noreply@anthropic.com>"
```

---

### Task 2: `--replace` — 새 글을 확인한 뒤 옛 글을 지운다

**Files:**
- Create: `scripts/buffer-delete-post.sh`
- Create: `scripts/buffer-delete-post.test.sh`
- Modify: `scripts/publish-buffer.sh:41-53`(인자 파싱) · `:600-612`(`case "$CSTAT"` 의 `scheduled` 확인 **직후**, `queued.log` 기록 **직전**) · 머리 사용법 주석
- Modify: `scripts/publish-buffer.test.sh`(dry-run 케이스 추가)
- Modify: `docs/REEL-MASTER.md` §7 「교체는 …」 줄에 `--replace` 한 구절

**Interfaces:**
- Consumes: Buffer `post(input:{id}){ id status dueAt }` · `deletePost(input:{id}){ __typename ... on MutationError { message } }` → 성공 `__typename == "DeletePostSuccess"`. `gql` 헬퍼는 `publish-buffer.sh` 의 것과 같은 꼴(`.env` 의 `BUFFER_API_KEY`).
- Produces:
  - `scripts/buffer-delete-post.sh <post_id> [--dry-run] [--assume-status <status>]` — 먼저 상태를 읽고(`--assume-status` 는 시험용 주입), `sent`·`sending` 이면 **종료 3 · 거부** 메시지 「이미 나간 글은 Buffer 에서 지워도 인스타 글이 안 지워져요 — 인스타 앱에서 직접 지우세요」; 그 밖(`scheduled`·`draft`)이면 `deletePost` 를 보내고 **되읽어** `post` 가 null/오류이면 종료 0, 아니면 종료 1. `--dry-run` 은 보낼 mutation 을 찍고 종료 0.
  - `publish-buffer.sh <폴더> --at <ISO> --replace <old_post_id>` — `CSTAT` 가 `scheduled` 로 확정된 **뒤에만** `buffer-delete-post.sh "$REPLACE"` 를 부른다. 삭제가 거부되거나 실패해도 **예약은 되돌리지 않고**(이미 큐에 있다) stdout 으로 「옛 글이 남아 있어요 — 같은 편이 둘입니다」를 찍는다. `--replace` 값이 새 `POST_ID` 와 같으면 즉시 종료 2.

- [ ] **Step 1: `buffer-delete-post.test.sh` 를 쓴다** — `--dry-run --assume-status scheduled` 출력에 `deletePost(input: {id: "X"})` 가 있다 · `--dry-run --assume-status sent` 는 종료코드 3 이고 출력에 「인스타 앱에서 직접」이 있다 · 인자 없이 부르면 종료 2.
- [ ] **Step 2: 실패 확인** — Run: `bash scripts/buffer-delete-post.test.sh` · Expected: 스크립트 없음으로 실패.
- [ ] **Step 3: `scripts/buffer-delete-post.sh` 구현** — 머리 주석에 왜(설계서 §2-3 · REEL-MASTER §7 「옛것 삭제」가 규칙만 있고 기계가 없었다). `set -euo pipefail` · `halt.sh check publish` 를 첫 줄에(publish-buffer.sh 와 같은 이유).
- [ ] **Step 4: 통과 확인** — Run: `bash scripts/buffer-delete-post.test.sh` · Expected: 전부 ✓.
- [ ] **Step 5: `publish-buffer.test.sh` 에 케이스 추가** — `--dry-run --replace OLD` 출력에 `교체 예정: OLD (적재 확인 뒤 삭제)` 가 있다 · `--replace` 에 값이 없으면 종료 ≠ 0.
- [ ] **Step 6: 실패 확인** — Run: `bash scripts/publish-buffer.test.sh 2>&1 | tail -5`.
- [ ] **Step 7: `publish-buffer.sh` 수정** — 인자 `--replace) REPLACE="${2:?--replace 에는 옛 post_id 가 필요합니다}"; shift 2 ;;` · dry-run 이면 `echo "  · 교체 예정: $REPLACE (적재 확인 뒤 삭제)"` · 확인 블록에서 `CSTAT = scheduled` 인 갈래 끝에 `[ -n "${REPLACE:-}" ] && "$ROOT/scripts/buffer-delete-post.sh" "$REPLACE" || echo "⚠️  옛 글이 남아 있어요 — 같은 편이 둘입니다: $REPLACE"`(실패해도 죽지 않는다 — 큐는 못 무른다). `SENT_EARLY` 갈래에서는 **부르지 않는다**(나간 글 옆에 옛 글을 지우면 사고의 증거가 사라진다).
- [ ] **Step 8: 통과 확인** — Run: `bash scripts/publish-buffer.test.sh 2>&1 | tail -5` · Expected: 전부 ✓.
- [ ] **Step 9: `docs/REEL-MASTER.md` §7** — 「교체는 «새로 잡고 → Buffer 에 물어서 확인 → 옛것 삭제»다」 뒤에 ` — 기계는 \`publish-buffer.sh <폴더> --at <ISO> --replace <옛 post_id>\` 한 명령이다(2026-10-16 · EP.34).` 를 잇는다.
- [ ] **Step 10: 커밋**

```bash
git add scripts/buffer-delete-post.sh scripts/buffer-delete-post.test.sh scripts/publish-buffer.sh scripts/publish-buffer.test.sh docs/REEL-MASTER.md
git commit -m "재업로드가 옛 글을 지운다 — publish-buffer --replace (새 글 scheduled 확인 뒤 · 나간 글은 거부) · EP.34 가 둘이던 자리

Co-Authored-By: Claude Fable 5.1 <noreply@anthropic.com>"
```

---

### Task 3: 수집기가 변수 라벨을 나르고 API 블록을 지킨다

**Files:**
- Modify: `scripts/collect-ig-metrics.py:132-172`(`storyboard_labels`) · `:254-302`(`merge`)
- Modify: `scripts/collect-ig-metrics.test.sh`

**Interfaces:**
- Produces: `storyboard_labels()` 가 편마다 `test_variable` · `role` · `hypothesis` · `ending` 을 더 돌려준다(`meta.test_variable` · `meta.role` · `meta.hypothesis` · `meta.ending`). `merge()` 의 `rec` 에 같은 네 칸이 들어가고(대본 값 우선 · 없으면 옛 값), **보존 키 목록**(`for k in ("views_prev", "follows_prev", "approx", "role")`)에 `"ig_api"` · `"follows_source"` · `"profile_visits_source"` · `"skip_rate"` 를 더해 Task 4 가 쓴 블록이 다음 수집에서 안 지워진다.

- [ ] **Step 1: 시험 추가** — `collect-ig-metrics.test.sh` 의 파이썬 조각에: `storyboard_labels` 는 파일 글로브라 임시 폴더 하나에 `storyboard.json`(`meta.test_variable="hook"`, `meta.ending="punch"`)을 만들고 `cim.ROOT` 를 그 임시 루트로 바꾼 뒤 호출 → `print("LAB", lab[slug]["test_variable"], lab[slug]["ending"])` 기대 `hook punch`. `merge(old={"ig_api":{"views":1},"follows":7,"follows_source":"hand"}, ...)` → `print("KEEP", rec.get("ig_api"), rec.get("follows"), rec.get("follows_source"))` 기대 `{'views': 1} 7 hand`.
- [ ] **Step 2: 실패 확인** — Run: `bash scripts/collect-ig-metrics.test.sh` · Expected: `LAB`·`KEEP` 두 줄 ❌.
- [ ] **Step 3: 구현** — 라벨 네 칸 추가(주석에 왜: 설계서 §2-4 「대본엔 있는데 원장엔 0/63」· Content OS G5). 보존 키 넷 추가.
- [ ] **Step 4: 통과 확인** — Run: `bash scripts/collect-ig-metrics.test.sh` · Expected: ❌ 0줄.
- [ ] **Step 5: 매핑 실패 10건을 닫는다** — Run: `python3 scripts/collect-ig-metrics.py --dry-run 2>&1 | grep "매핑 실패"`. 건마다 `gql` 로 그 글의 `text` 첫 줄과 `assets.source` 를 읽어 편 폴더(`output/drafts/*` · `~/dev/little-tale-marketing/output/drafts/*`)와 맞춘다. 폴더가 있으면 `MANUAL_MAP` 에 `"<shortcode>": "<슬러그>",  # <날짜> · <근거 한 줄>`, 없으면 `OFF_PIPELINE` 에 같은 꼴로. **추측으로 매핑하지 않는다** — 캡션 첫 줄이 편의 `caption.txt` 첫 줄과 글자 단위로 맞을 때만.
- [ ] **Step 6: 확인** — Run: `python3 scripts/collect-ig-metrics.py --dry-run 2>&1 | grep -c "매핑 실패"` · Expected: `0`.
- [ ] **Step 7: 커밋**

```bash
git add scripts/collect-ig-metrics.py scripts/collect-ig-metrics.test.sh
git commit -m "수집기가 test_variable·role·hypothesis·ending 을 원장으로 나르고 ig_api 블록을 지킨다 · 매핑 실패 10건을 닫는다

Co-Authored-By: Claude Fable 5.1 <noreply@anthropic.com>"
```

---

### Task 4: `collect-ig-insights.py` — 인스타 공식 API 수집기

**Files:**
- Create: `scripts/collect-ig-insights.py`
- Create: `scripts/collect-ig-insights.test.sh`
- Modify: `data/insights/README.md`(출처 둘 — Buffer · 인스타 API — 와 새 칸 설명 한 절)

**Interfaces:**
- Consumes: `.env` 의 `IG_ACCESS_TOKEN` · `IG_USER_ID`(없으면 **조용히 종료 0** + 한 줄 「토큰 없음 — USER-TASKS P 참고」· 아침 작업이 이걸 매일 부르므로 터지면 안 된다) · `data/insights/*.json` · `data/insights/_account.json` · `cig.folder_captions` · `cig.shortcode`
- API(`graph.instagram.com/v21.0`): `GET /me?fields=user_id,username,followers_count` · `GET /{IG_USER_ID}/insights?metric=follower_count,reach&period=day&since&until` · `GET /{IG_USER_ID}/insights?metric=profile_views&period=day&metric_type=total_value&since&until` · `GET /me/media?fields=id,media_product_type,timestamp,permalink&limit=50` · `GET /{media_id}/insights?metric=reach,views,saved,shares,likes,comments,total_interactions,ig_reels_avg_watch_time` · 그리고 **따로 하나씩** `follows` · `profile_visits` · `reels_skip_rate` · `GET /refresh_access_token?grant_type=ig_refresh_token&access_token=…`
- Produces:
  - `parse_media_insights(resp: dict) -> dict` — `{"views","reach","saves","shares","likes","comments","total_interactions","avg_watch_sec"}`; 없는 메트릭·빈 `data` 는 **`None`**. `ig_reels_avg_watch_time` 은 **밀리초**라 ÷1000 해 `avg_watch_sec` 로.
  - `parse_daily(resp: dict) -> list[dict]` — `[{"date":"YYYY-MM-DD","<metric>":value}]`(`end_time` 의 KST 날짜).
  - `upsert_daily(account: dict, rows: list[dict]) -> dict` — `account["ig_api_daily"]` 에 날짜 키로 병합(같은 날은 덮는다 · 멱등).
  - `apply_to_episode(rec: dict, m: dict, extra: dict, at: str) -> dict` — `rec["ig_api"] = {**m, **extra, "measured_at": at}` · 최상위 `avg_watch_sec` 가 `None` 이면 `m["avg_watch_sec"]` 로 · `follows`/`profile_visits` 는 **최상위가 `None` 일 때만** `extra` 값으로 채우고 `follows_source`/`profile_visits_source` 에 `"ig-api"` · `skip_rate` 는 항상 API 값.
  - `media_slug(media: dict, ledger: dict, captions: dict) -> str|None` — `permalink` 의 shortcode 를 원장 `shortcode`·`attempts[].shortcode` 에서 찾고, 없으면 `None`(캡션 매핑은 Task 3 의 수집기 몫 — 여기서 추측하지 않는다).
  - `maybe_refresh_token(env_path: str, now) -> bool` — `.env` 의 `IG_TOKEN_EXPIRES`(ISO 날짜)가 없거나 7일 안이면 갱신 호출 → `.env` 의 `IG_ACCESS_TOKEN=` · `IG_TOKEN_EXPIRES=` 두 줄만 바꿔 쓴다(다른 줄은 글자 그대로). 값은 로그에 안 찍는다.
  - CLI: `python3 scripts/collect-ig-insights.py [--days 7] [--dry-run] [--probe]`. `--probe` 는 최근 릴스 1편에 `follows`·`profile_visits`·`reels_skip_rate` 를 하나씩 쳐서 **오는지 안 오는지만** 표로 찍고 `_account.json["api_capabilities"] = {"reel_follows": bool, "reel_profile_visits": bool, "reel_skip_rate": bool, "checked_at": …}` 에 적는다(이 답이 설계서 Q5 를 닫는다).

- [ ] **Step 1: 시험** — `collect-ig-insights.test.sh`(네트워크 없음 · 응답 JSON 을 손으로 만든다): `parse_media_insights` 에 `ig_reels_avg_watch_time=3640`(ms) → `avg_watch_sec == 3.64`; 메트릭 빠진 응답 → 그 칸 `None`; `data: []` → 전부 `None`(**`test_empty_data_is_null`**); `apply_to_episode(rec={"follows":7,"follows_source":"hand"}, extra={"follows":12})` → `follows == 7`, `follows_source == "hand"`(**`test_hand_follows_not_overwritten`**); `apply_to_episode(rec={"follows":None}, extra={"follows":12})` → `12`, `"ig-api"`; `upsert_daily` 두 번 → 날짜 수 그대로; `maybe_refresh_token` 은 임시 `.env` 에 다른 줄(`BUFFER_API_KEY=x`)이 **글자 그대로** 남는지와 두 줄만 바뀌는지(갱신 호출은 `fetch=lambda url: {"access_token":"NEW","expires_in":5184000}` 로 주입).
- [ ] **Step 2: 실패 확인** — Run: `bash scripts/collect-ig-insights.test.sh`.
- [ ] **Step 3: 구현** — 머리 docstring 에 **문서 근거**(설계서 §2-6 · Meta Media Insights 문서 「follows·profile_visits 는 FEED·STORY」· 지연 48h · 계정 일별 90일)와 「토큰은 출력하지 않는다」. HTTP 오류는 `error.message` 만 160자까지 찍는다.
- [ ] **Step 4: 통과 확인** — Run: `bash scripts/collect-ig-insights.test.sh` · Expected: 전부 ✓.
- [ ] **Step 5: `data/insights/README.md`** — 「출처가 둘이다」 절: Buffer(`collect-ig-metrics`) · 인스타 API(`collect-ig-insights` · `ig_api` 블록 · `_account.json.ig_api_daily` · `api_capabilities`) · 손 캡처(`hand`). 「빈칸은 모름」 재확인.
- [ ] **Step 6: 토큰이 들어온 뒤(사장님 · Aside) 한 번** — Run: `python3 scripts/collect-ig-insights.py --probe` → 표를 그대로 사장님께. 이어서 `python3 scripts/collect-ig-insights.py --days 30` 첫 적재.
- [ ] **Step 7: 커밋**

```bash
git add scripts/collect-ig-insights.py scripts/collect-ig-insights.test.sh data/insights/README.md
git commit -m "인스타 공식 API 수집기 — 계정 일별(순증·프로필 방문)과 릴스 평균 시청을 원장에 · 릴스별 팔로우는 probe 로 확인한다

Co-Authored-By: Claude Fable 5.1 <noreply@anthropic.com>"
```

---

### Task 5: `export-episodes.py` — `data/episodes.json` (Aside 계약)

**Files:**
- Create: `scripts/export-episodes.py`
- Create: `scripts/export-episodes.test.sh`
- Produces file: `data/episodes.json`(**파생물 · 커밋한다** — Aside 가 로컬 파일을 읽는다)

**Interfaces:**
- Consumes: 편 폴더(`output/drafts/*` · `output/approved/*` · `output/held/*`)의 `storyboard.json`·`scenes/*.png`·`scenes/.approved`·`clips/*.mp4`·`reel.mp4` · `data/insights/*.json` · Task 1 의 `load_queued` · (있으면) `reconcile-buffer.py --json` 결과 파일 또는 Buffer 노드
- Produces:
  - `folder_state(dir: str) -> str` — 11단계 중 하나(설계서 §3-1): `storyboard.json` 없음 → `planned` · 있음 → `scripted` · `scenes/*.png` 있음 → `pictured` · `scenes/.approved` 있음 → `pictures-approved` · `clips/*.mp4` 있음 → `clipping`(중간값 · 표엔 `제작 중`) · `reel.mp4` 있음 → `baked` · `.ship-check.ok` 있음 → `ship-checked`(🔺 지금은 아무도 안 쓴다 — ship-check 가 표식을 안 남긴다. 이 계획에서 만들지 않는다) · Buffer `scheduled` → `queued` · `sent` → `sent` · 원장 `measured_at` 있고 게시 +3일 → `measured`.
  - `fold_status(state: str, ledger_status: str|None) -> str` — Aside 다섯 낱말: `planned`·`scripted` → `계획` · `pictured`~`final-approved` → `제작 중` · `queued` → `예약` · `sent`·`measured`·`judged` → `발행` · 원장 `gone` → `삭제`.
  - `episode_row(slug, meta, state, buffer, ledger) -> dict` — 설계서 §3-7 꼴 그대로. `ep` 는 `meta.ep`(`"EP.34"`) → `34`(정수 · 못 읽으면 `null`) · `band` 는 `meta.title` 원문 · `cover` 는 `output/<폴더>/<슬러그>/scenes/cut1*.png` 첫 매치의 레포 상대경로, 없으면 `null` · `metrics.skip_rate` 는 `ledger.skip_rate` · `metrics.measured_at` 은 `ledger.measured_at`.
  - CLI: `python3 scripts/export-episodes.py [--out data/episodes.json] [--no-buffer]`(Buffer 조회 실패 시 `buffer` 블록은 `null`, 종료 0 · 파일은 쓴다 — 아침 작업이 Buffer 때문에 멈추면 안 된다).

- [ ] **Step 1: 시험** — 임시 루트에 편 폴더 셋을 만든다: ⓐ `storyboard.json` 만 → `scripted`/`계획` · ⓑ + `scenes/cut1.png` + `scenes/.approved` + `clips/cut1.mp4` → `clipping`/`제작 중` · ⓒ + `reel.mp4` + 원장 `{"status":"live?","posted_at":"2026-09-25T20:24+09:00","views":null,"reach":null,"follows":None}` + Buffer `sent` → `sent`/`발행` · 그리고 **EP 가 같은 둘**(ⓐ·ⓒ 둘 다 `meta.ep="EP.23"`) → 결과 `episodes` 길이 3, 슬러그 셋 다 있음(**`test_duplicate_ep_numbers_stay_separate`**) · `metrics.follows is None`(0 아님) · `ep == 23` 정수.
- [ ] **Step 2: 실패 확인** — Run: `bash scripts/export-episodes.test.sh`.
- [ ] **Step 3: 구현** — docstring 에 계약 JSON 과 「파생물이다 · 모르는 값은 null · 상태는 레포가 계산한 값 그대로」(Aside 답 9). `generated_at` 은 KST ISO.
- [ ] **Step 4: 통과 확인** — Run: `bash scripts/export-episodes.test.sh`.
- [ ] **Step 5: 실물 내보내기** — Run: `python3 scripts/export-episodes.py && python3 -c "import json;d=json.load(open('data/episodes.json'));print(len(d['episodes']),[e['status'] for e in d['episodes']][:8])"` · Expected: 편 수 ≥ 70, 상태 다섯 낱말만.
- [ ] **Step 6: 커밋**

```bash
git add scripts/export-episodes.py scripts/export-episodes.test.sh data/episodes.json
git commit -m "data/episodes.json — 편별 상태·예약·게시·지표를 한 파일로 (Aside 계약 · 설계서 §3-7)

Co-Authored-By: Claude Fable 5.1 <noreply@anthropic.com>"
```

---

### Task 6: 시계 셋 — `ops/install-schedule.sh` 를 작업 셋으로

**Files:**
- Modify: `ops/install-schedule.sh`(전체 · 지금은 라벨 하나 `com.littletale.opsroom.morning`)
- Create: `ops/install-schedule.test.sh`

**Interfaces:**
- Produces: `./ops/install-schedule.sh [--job morning|preflight|postflight|all] [HH MM] [--status] [--remove] [--print-plist]`. 라벨 `com.littletale.opsroom.{morning,preflight,postflight}`. 기본 시각 morning 07:00 · preflight 18:30 · postflight 19:30(KST · 설계서 §3-3). ProgramArguments: morning = `python3 ops/room.py morning` · preflight = `python3 scripts/reconcile-buffer.py --preflight --notify` · postflight = `python3 scripts/reconcile-buffer.py --postflight --write-posted --notify`. 로그는 `~/Library/Logs/littletale/opsroom-<job>.log`. `--print-plist` 는 설치하지 않고 plist 본문을 stdout 에 찍는다(시험용). `--status` 는 세 라벨을 다 보여 준다. 워크트리 경로 경고는 그대로.

- [ ] **Step 1: 시험** — `--print-plist --job preflight` 출력에 `com.littletale.opsroom.preflight` · `<integer>18</integer>` · `<integer>30</integer>` · `reconcile-buffer.py` · `--preflight` 가 있다 · `--job postflight` 출력에 `--write-posted` 가 있다 · `--job morning` 은 `room.py` 와 `morning` · `--job bogus` 는 종료 2.
- [ ] **Step 2: 실패 확인** — Run: `bash ops/install-schedule.test.sh`.
- [ ] **Step 3: 구현** — plist 생성을 함수 `emit_plist LABEL HOUR MIN LOG ARGS...` 로 빼고 세 작업을 표(`case "$JOB"`)로. 기존 동작(인자 없이 = morning 07:00 설치)은 그대로 유지한다 — 오늘 설치한 plist 와 라벨이 같아야 덮어쓰기가 된다.
- [ ] **Step 4: 통과 확인** — Run: `bash ops/install-schedule.test.sh`.
- [ ] **Step 5: 본 체크아웃에서 설치** — Run: `cd ~/dev/little-tale-marketing && ./ops/install-schedule.sh --job all && ./ops/install-schedule.sh --status` · Expected: 세 라벨 ✅. 🔴 본 체크아웃 브랜치가 `main` 이 아니면(지금 `feat/profile-link-goes-live` · 554 뒤) 그 사실을 보고에 적는다 — 아침 작업은 그 브랜치의 스크립트로 돈다.
- [ ] **Step 6: 커밋**

```bash
git add ops/install-schedule.sh ops/install-schedule.test.sh
git commit -m "시계 셋 — 07:00 수집 · 18:30 발행 전 점검 · 19:30 발행 후 확인 (launchd · 설계서 §3-3)

Co-Authored-By: Claude Fable 5.1 <noreply@anthropic.com>"
```

---

### Task 7: 아침 작업에 수집기·내보내기를 잇는다

**Files:**
- Modify: `ops/room.py:366-369`(`elif cmd == "morning":`)

**Interfaces:**
- Produces: `morning` 이 순서대로 ① `scripts/collect-ig-metrics.py` ② `scripts/collect-ig-insights.py`(토큰 없으면 스스로 종료 0) ③ `cmd_perf` ④ `cmd_brief` ⑤ `scripts/export-episodes.py` 를 돈다. 각 단계는 `subprocess.run([...], cwd=REPO)` 로 부르고(`os.system` 문자열 조립 대신) 실패해도 **다음 단계로 간다** — 한 줄 `🔺 <단계> 실패 (exit N)` 를 찍는다.

- [ ] **Step 1: 확인 방법을 먼저 정한다** — Run: `python3 ops/room.py morning --dry-run 2>&1 | tail -12` 를 돌려 지금 출력 꼴을 적어 둔다(시트에 안 쓴다).
- [ ] **Step 2: 구현** — 위 순서. `--dry-run` 이면 ①②⑤ 도 `--dry-run` 을 넘긴다(수집기 둘은 받는다 · 내보내기는 `--out` 을 임시 경로로).
- [ ] **Step 3: 확인** — Run: `python3 ops/room.py morning --dry-run 2>&1 | grep -E "insights|episodes|🔺"` · Expected: 두 단계 이름이 보이고 🔺 는 「토큰 없음」 한 줄뿐(토큰 전).
- [ ] **Step 4: 커밋**

```bash
git add ops/room.py
git commit -m "아침 작업이 인스타 API 수집과 episodes.json 내보내기까지 돈다 — 한 단계가 죽어도 다음으로

Co-Authored-By: Claude Fable 5.1 <noreply@anthropic.com>"
```

---

### Task 8: `rank-performance.py --by test_variable`

**Files:**
- Modify: `scripts/rank-performance.py`
- Modify: `scripts/rank-performance.test.sh`

**Interfaces:**
- Produces: `--by <칸>`(허용: `test_variable` · `ending` · `place` · `stance` · `format`) — 공개 편을 그 칸의 값으로 묶어 값마다 `n` · 도달 중앙값 · 공유율 중앙값 · 팔/도달 중앙값(팔로우 있는 편만 · n 표기)을 한 표로. **n < 5 는 중앙값 대신 `모름`**(insights README). 칸이 비면 `(없음)` 묶음.

- [ ] **Step 1: 시험** — 임시 원장 7편(`test_variable`: `payoff_wording` ×5 · `hook` ×2) → `--by test_variable` 출력에 `payoff_wording` 줄은 숫자, `hook` 줄은 `모름`, `(없음)` 줄 없음. `--by bogus` 는 종료 2.
- [ ] **Step 2: 실패 확인** — Run: `bash scripts/rank-performance.test.sh`.
- [ ] **Step 3: 구현** — 기존 로딩·중앙값 함수를 재사용한다. 머리 안내문에 「변수는 대본 `meta.test_variable` 에서 왔다(수집기가 나른다 · Task 3)」.
- [ ] **Step 4: 통과 확인** — Run: `bash scripts/rank-performance.test.sh`.
- [ ] **Step 5: 커밋**

```bash
git add scripts/rank-performance.py scripts/rank-performance.test.sh
git commit -m "rank-performance --by test_variable — 변수별 중앙값 표 (Content OS G5 · 표본 5 미만은 모름)

Co-Authored-By: Claude Fable 5.1 <noreply@anthropic.com>"
```

---

### Task 9: 낡은 문서 셋을 바로잡는다

**Files:**
- Modify: `docs/AUTOMATION.md:54,77,146`
- Modify: `docs/ACCOUNTS.md` · `docs/THREADS.md`(스레드 채널 ID 줄)
- Modify: `scripts/threads-refill.py` · `scripts/publish-threads.py` · `scripts/threads-resync.py`(기본값 상수 `BUFFER_CHANNEL_THREADS_OLD` → `BUFFER_CHANNEL_THREADS` · 가드로 멈춰 있는 스크립트라 동작 변화 없음 · 주석에 「2026-10-06 옛 채널 끊김 · Aside 확인 2026-10-16」)
- Modify: `docs/USER-TASKS.md`(「P3 하나만」 절 아래에 **P5 인스타 API 토큰** 한 절 — 테스터 초대 수락 경로 · Aside 가 `.env` 두 줄 · 60일 갱신은 기계)
- **건드리지 않는다:** `CLAUDE.md` 의 `BUFFER_CHANNEL_THREADS_OLD…`(그날 지운 예약의 기록이다) · `scripts/_threads_retired.py`

- [ ] **Step 1: AUTOMATION.md** — 세 줄 각각 뒤에 `🔴 **정정(2026-10-16):** 검수(Advanced Access)는 **남의 계정**을 다룰 때다. 자기 계정 하나는 Standard Access + 개발 모드로 **검수 없이** 된다(설계서 2026-10-16 §2-6).` 를 잇는다. 절을 다시 쓰지 않는다.
- [ ] **Step 2: 채널 ID** — `grep -rn "BUFFER_CHANNEL_THREADS_OLD" docs/ACCOUNTS.md docs/THREADS.md scripts/threads-refill.py scripts/publish-threads.py scripts/threads-resync.py` 가 가리키는 줄마다 현행 ID 로 바꾸고 날짜 주석을 단다.
- [ ] **Step 3: USER-TASKS.md P5** — 네 줄: ① 인스타 앱 → 설정 및 활동 → 앱 및 웹사이트 → 테스터 초대 → 수락(@littletale.kids 로 로그인) ② Aside 브라우저도 같은 계정으로 로그인 ③ Aside 가 Meta 대시보드에서 토큰 생성 → `.env` 에 `IG_ACCESS_TOKEN` · `IG_USER_ID` ④ 그 뒤는 기계(`collect-ig-insights.py --probe`).
- [ ] **Step 4: 확인** — Run: `python3 scripts/check-harness.py 2>&1 | tail -5` · Expected: 실패 0(C21 링크 검사 포함).
- [ ] **Step 5: 커밋**

```bash
git add docs/AUTOMATION.md docs/ACCOUNTS.md docs/THREADS.md docs/USER-TASKS.md scripts/threads-refill.py scripts/publish-threads.py scripts/threads-resync.py
git commit -m "낡은 문서 셋 — 「검수 2~4주」는 남의 계정 얘기 · 스레드 채널 ID 현행값 · 인스타 토큰 받는 길(P5)

Co-Authored-By: Claude Fable 5.1 <noreply@anthropic.com>"
```

---

### Task 10: ADR 둘

**Files:**
- Create: `docs/decisions/<번호>-buffer-is-the-only-witness-of-publishing.md`
- Create: `docs/decisions/<번호>-the-cockpit-lives-in-the-repo-and-aside-reads-episodes-json.md`

**Interfaces:**
- 번호는 `./scripts/adr-claim.sh` 를 **두 번** 불러 받는다. frontmatter 는 기존 꼴(`adr · status: accepted · date: 2026-10-16 · topic · supersedes · superseded-by` · ADR-0481 참조). `builds-on: 0553 · 0186 · 0481`.

- [ ] **Step 1: 번호 둘 받기** — Run: `./scripts/adr-claim.sh && ./scripts/adr-claim.sh`.
- [ ] **Step 2: ADR ① 「Buffer 가 발행의 유일한 증인이다」** — Context: 2026-10-16 EP.34(로그 10-17 ↔ `sent` ×2 · `sharedNow`) · Decision: D1 발행 상태의 권위는 Buffer 글(`status·sentAt·sharedNow`) · D2 `queued.log` 는 «부탁한 자리» 기록이지 증인이 아니다 · D3 하루 세 번 대조(07:00·18:30·19:30) · D4 재업로드는 `--replace` 로 옛 글을 지운다 · D5 기계는 Buffer 를 그 밖에 바꾸지 않는다 · Consequences(맥이 자면 대조도 쉰다) · Alternatives(로그를 고치는 길 — 사람 손 발행을 못 본다).
- [ ] **Step 3: ADR ② 「조종간은 레포에, Aside 는 `episodes.json` 을 읽는다」** — Context: 사장님 요구(2026-10-16 저녁) · Aside 답 8~10 · Decision: D1 레포 = 원장·실행·조종간 · D2 Aside = 보기 + 캡처 손 · D3 계약 파일 `data/episodes.json`(꼴은 설계서 §3-7 · 파생물 · 커밋) · D4 그림 승인 게이트는 남긴다(사장님 추천값 수락 2026-10-16 20:40) · D5 러너는 맥 launchd 로 시작 · D6 조종간은 아티팩트로 시작해 제품 /admin 으로 옮긴다 · Consequences · Alternatives(Aside 가 실행까지 · 시트가 원장).
- [ ] **Step 4: 확인** — Run: `python3 scripts/check-harness.py 2>&1 | tail -3` · Expected: C7(번호·frontmatter) · C21(링크) 통과.
- [ ] **Step 5: 커밋**

```bash
git add docs/decisions/<번호1>-*.md docs/decisions/<번호2>-*.md
git commit -m "ADR 둘 — Buffer 가 발행의 유일한 증인 · 조종간은 레포에, Aside 는 episodes.json 을 읽는다

Co-Authored-By: Claude Fable 5.1 <noreply@anthropic.com>"
```

---

### Task 11: 끝 — main 도착

- [ ] **Step 1: 합친 상태에서 전부** — Run: `./scripts/premerge-check.sh` · Expected: `머지 가능`. 짝 시험 전부(`reconcile-buffer` · `buffer-delete-post` · `publish-buffer` · `collect-ig-metrics` · `collect-ig-insights` · `export-episodes` · `install-schedule` · `rank-performance`)가 여기서 돈다.
- [ ] **Step 2: 머지** — Run: `./scripts/branch-finish.sh` · Expected: PR #554 머지 · `main 도착`. (편 산출물은 이 브랜치에 없다 — ship-check 하드는 안 걸린다.)
- [ ] **Step 3: 본 체크아웃 알림** — 아침 작업이 도는 본 체크아웃이 `main` 이 아니면 그 세션(또는 사장님)에게 「`main` 으로 옮겨야 새 수집기가 돈다」를 한 줄로 알린다. **남의 체크아웃을 직접 옮기지 않는다**(CLAUDE.md 커밋 위생 2).
- [ ] **Step 4: 다음 계획의 입구** — P2(조종간 화면 · 러너 · 제안함)는 `data/episodes.json` 과 Task 1 의 `reconcile()` 을 입력으로 삼는다. 별도 계획 `2026-10-??-reel-ops-os-p2.md` 로.

---

## 자기 검토 (쓴 뒤 한 번)

- **설계서 P1 표 ↔ 과업:** 1-1 → Task 1 · 1-2 → Task 2 · 1-3 → Task 6 · 1-4 → Task 4 · 1-5 → Task 3 · 1-6 → Task 3 Step 5 · 1-7 → Task 5 · 1-8 → Task 5(`ep` 는 표시용 · 조인은 슬러그) + Task 8 은 라벨 기준 · 1-9 → Task 9. §3-3 「아침에 내보내기」 → Task 7. §5 「ADR 둘」 → Task 10. 빠진 것 없음.
- **이름 일치:** `reconcile()` · `load_queued()` · `posted_rows()` · `write_posted()`(Task 1) 을 Task 5 가 그대로 쓴다 · `folder_state()` · `fold_status()`(Task 5) · `parse_media_insights()` · `apply_to_episode()`(Task 4) · 라벨 네 칸 이름 `test_variable`·`role`·`hypothesis`·`ending`(Task 3 ↔ Task 5 ↔ Task 8) 동일.
- **Review Focus 5건:** 각자 소유 과업의 시험 이름으로 박혔다(1·2 → Task 1 · 3 → Task 2 · 4 → Task 4 · 5 → Task 5).
- **비례:** 계획 ≈ 설계서 길이. 코드 본문은 시험 단언과 CLI·시그니처뿐.
