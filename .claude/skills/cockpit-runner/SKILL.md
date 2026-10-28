---
name: cockpit-runner
description: 조종간(/admin 마케팅 조종간 · Supabase mkt_* 표)의 승인 하나를 공정 하나로 바꾸는 러너. 예약 작업 `cockpit-runner`(15분마다)가 이 파일을 Read 하고 번호 그대로 따른다. 「러너 돌려」「승인 처리해」「거울 갱신」「띠 갱신」도 이 스킬. 승인이 없으면 판정·귀속·대조·거울만 하고 끝낸다. git 은 자기 워크트리 ff-only 한 줄만(ADR-0718). 크레딧이 드는 단계(그림·클립·음성)는 승인 행이 있을 때만. 아티팩트(ArtifactData)는 더 쓰지 않는다(ADR-0753).
---

# cockpit-runner — 승인 = 시작 (설계서 §3-8 · ADR-0713 정정 · ADR-0718 · ADR-0746 · ADR-0753)

**자기완결이다.** 이 파일만 읽고 돌 수 있어야 한다 — 예약 작업 세션은 아무 기억이 없다.
**공장은 안 고친다, 부른다.** 게이트(❌61 · 그림 승인 없이 크레딧 0 · ship-check 하드 · A29~33)는 부른 스크립트 안에서 그대로 돈다.
🔴 **저장소는 제품 Supabase 의 `mkt_*` 표 하나다**(ADR-0746 · ADR-0753). 읽고 쓰는 손은 `scripts/supabase-approvals.py`(승인·캡처)와 `scripts/supabase-mirror.py`(거울·띠·사건)뿐이다.
   ArtifactData·Artifact 도구는 **부르지 않는다** — 아티팩트 조종간은 은퇴했다(화면은 https://littletale.co.kr/admin › 운영 › 마케팅 조종간).
🔴 **git 은 §1 의 ff-only 한 줄뿐이다.** 폴더와 db 에만 쓴다. 편 폴더의 커밋·머지는 주간 작업(원장)과 사람 세션(편)의 일이다.

## 0. 고정값

| 이름 | 값 |
|---|---|
| `REPO` | `~/dev/little-tale-marketing/.claude/worktrees/cockpit-main` — **러너 전용 워크트리**(브랜치 `runner-main` · 항상 origin/main · ADR-0718). 본 체크아웃의 브랜치는 보지 않는다 |
| `ADMIN` | `https://littletale.co.kr/admin` — 사장님이 보는 화면(wonder-words-ai 레인) |
| `NOW` | `date '+%Y-%m-%dT%H:%M:%S+09:00'` — 모든 시각은 KST ISO · `TODAY` = `date '+%Y-%m-%d'` |
| `T` | `mktemp -d "${TMPDIR:-/tmp}/lt-cockpit-XXXXXX"` — 실행마다 새로 · 거울·띠·사건 파일이 여기 선다 |
| `CH` | `BUFFER_CHANNEL_IG_KR` (한국 릴스 채널 · `runner.sh final` 이 단다) |

표 꼴(`ops/supabase/marketing-ops.sql`): `mkt_approvals{id, slug, kind: script|pictures|final|redo-cut|skip, cut, status: pending|running|done|failed, note, at, started_at, finished_at}` ·
`mkt_captures{id, slug, follows, visits, ret2, ret5, ret15, status, note, at}` · `mkt_episodes{slug, state, status, doc}`(doc = `export-episodes.py` 의 편 문서 · `pictures`·`video`·`note` 는 **폴더 파일에서** 나온다 · ADR-0753 D2) ·
`mkt_strip{alerts[], generated_at}` · `mkt_events{day, items[]}`.

**띠를 쓰는 법**(§1·§6·§7 공통): `{"alerts":[{"level":"red|warn|good|info","html":"…","meta":"cockpit-runner · <NOW>"}],"generated_at":"<NOW>","by":"cockpit-runner"}` 를 `$T/strip.json` 에 쓰고
`python3 scripts/supabase-mirror.py --strip "$T/strip.json"`. **사건을 쓰는 법**: `python3 scripts/supabase-approvals.py pending --table mkt_events` 는 안 된다 — 오늘 행은 `$T/events.json` 에 모아
`python3 scripts/supabase-mirror.py --events-day <TODAY> --events "$T/events.json"` (하루 한 행 · 실행 안에서만 모은다 · 덮어쓰기라 **먼저 읽지 않는다** — 그날 앞 실행의 줄은 strip 의 info 로 남는다).

## 1. 안전 — 돌리는 코드가 origin/main 인가 (첫 줄 · 아니면 아무것도 안 한다)

러너는 **자기 워크트리** `REPO` 에서 돈다(ADR-0718).
1. **폴더가 없으면 만든다**: `git -C ~/dev/little-tale-marketing fetch -q origin; git -C ~/dev/little-tale-marketing branch runner-main origin/main 2>/dev/null; (cd ~/dev/little-tale-marketing && ./scripts/worktree-attach.sh runner-main cockpit-main)`
   실패하면 띠에 red 「러너 작업 폴더를 못 만들었어요 — <첫 줄>」 → **끝**.
2. **맞춘다**: `git -C "$REPO" fetch -q origin && git -C "$REPO" merge --ff-only origin/main` — 🔴 러너가 쓰는 **유일한 git**. 실패하면 red 「러너 폴더 동기화 실패 — <stderr 첫 줄> · 사람 세션이 cockpit-main 을 봐야 해요」 → **끝**.
3. `git -C "$REPO" rev-parse HEAD` == `git -C "$REPO" rev-parse origin/main` 이 아니면 red 「러너 코드가 origin/main 과 달라요」 → **끝**. `ops/runner.sh` 도 같은 판정으로 종료 9 — 두 겹이다.
이 아래는 전부 `cd "$REPO"` 에서.

## 2. 승인 집기 (Supabase)

1. `python3 scripts/supabase-approvals.py sweep --minutes 45` — 끊긴 running 을 failed 로(시간 초과 메모). 종료 1 이면 띠에 warn 「승인함을 못 읽었어요(401·5xx·연결)」 하고 **5 → 6** 으로.
2. `python3 scripts/supabase-approvals.py pending` → JSON 배열(없으면 `[]` · **종료 1 = 못 읽음** → 같은 warn · 5 → 6 으로).
3. 항목마다 **순서대로** `python3 scripts/supabase-approvals.py claim <id>` → 종료 3 이면 남이 집었다(건너뜀) · 종료 1 이면 못 읽음(warn · 건너뜀) · 0 이면 출력 JSON 이 승인 행이다.
편 폴더 = `output/drafts/<slug>` (없으면 `output/held/<slug>`). 없으면 그 승인은 `failed · "편 폴더 없음"` 으로 **4** 로. `kind` 가 다섯 밖이면 `failed · "모르는 kind"`.

## 3. kind 별 공정 — 한 승인에 한 공정

모든 `runner.sh` 호출은 `--json` 으로 끝 줄 `{"slug","cmd","ok","from_state","to_state","assets":[],"note","exit"}` 을 받는다. `ok:false` 면 그 승인은 `failed · note` (그래도 **4·5·6 은 계속** 돈다).
🔴 **db 에 편 상태를 직접 쓰지 않는다** — `runner.sh` 가 폴더에 파일을 남기고(`scenes/*.png` · `scenes/.approved` · `scenes/.r2-urls.json` · `reel.mp4` · `.ship-check.ok` · `.r2-video.json` · `.runner-note`),
§6 의 거울이 그 폴더를 읽어 `mkt_episodes.doc` 를 통째로 다시 쓴다. 그래서 러너가 쓴 것과 거울이 쓴 것이 갈릴 자리가 없다(ADR-0753 D2).

### 3-a. `script` — 대본 승인 → 그림
`./ops/runner.sh script <slug> --json` — 대본 승인 기록 → `gen-scenes.sh`(이미 그림이 있으면 안 굽는다 · Gemini 편당 $X) → **R2 업로드**(`upload-r2.py` · `scenes/.r2-urls.json` 에 공개 URL · R2 키가 없으면 `note` 에 「R2 키 없음」). `assets` 에 그림 경로.

### 3-b. `pictures` — 그림 승인 → 완성본 (가장 긴 공정 · 10~20분 · 크레딧이 든다)
1. `./ops/runner.sh pictures <slug> --json` (그림 승인 기록만 · 해시).
2. **`make-reel` 스킬의 Phase 5 ~ 6-9 를 그대로 따른다** — `.claude/skills/make-reel/SKILL.md` 의 `## Phase 5`(클립 + 합성) · `5-1`(자막 게이트) · `6-0`(대본 재검수 — 구운 실물을 보고) · `6`(자가 검수) · `6-9`(게시 전 점검) 을 Read 하고 그 순서대로.
   명령 순서는 `docs/REEL-MASTER.md` §4 의 ⑤~⑨(`gen-clips.sh` · `gen-say-clips.py` · `gen-voice-onetake.py` · `render-reel-frames.sh` · `compose-reel-v2.sh`). 🔴 셸 체인으로 박지 않는다 — 6-0 재검수는 판단 단계다. 🔴 `--takes` 없이(TTS 기본).
3. `./ops/runner.sh ship <slug> --json` (ship-check 하드 → 통과하면 `.ship-check.ok` + `reel.mp4` **R2 업로드** → `.r2-video.json`). 실패면 `failed · "ship-check 반려 — <첫 줄>"` → **4** 로.

### 3-c. `final` — 완성본 승인 → Buffer 적재 (= 승인 · ADR-0186)
1. `mkt_episodes` 의 `doc.buffer` 를 본다(`python3 scripts/supabase-approvals.py pending --table mkt_episodes` 는 아니고, `$T/episodes.json` 을 먼저 만들어 거기서 읽는다 — §6-2 의 export 를 이 단계에서 한 번 먼저 돌려도 된다). `status == "scheduled"` 이고 `post_id` 가 있으면 `--replace <post_id>`.
2. `./ops/runner.sh final <slug> [--replace <post_id>] --json` (캡션 v7 → A29~A33 → `next-slot.py --kind reel --from-buffer` → `publish-buffer.sh --channel CH`). 보관(`archive-reel.sh`)은 그 안에서.
3. `$T/events.json` 에 「커밋 필요 — output/drafts/<slug> 를 사람 세션이 branch-start → branch-finish 로」 한 줄(러너는 git 을 안 쓴다).

### 3-d. `redo-cut` — 한 컷만 다시
`./ops/runner.sh redo-cut <slug> --cut <cut> --json` (그림 승인 `.approved` 가 깨진다 · 전체 그림을 R2 에 다시 올려 `.r2-urls.json` 갱신).

### 3-e. `skip` — 넘기기
`./ops/runner.sh skip <slug> --json` → 폴더가 `output/held/` 로. 거울이 `held` 로 읽는다. `mkt_proposals` 의 행은 화면이 `skipped` 로 바꿔 둔다(그쪽 일).

## 4. 승인 닫기 + 사건

- `python3 scripts/supabase-approvals.py finish <id> --status done|failed --note "<runner note 또는 실패 이유>"`.
- 🔴 `kind:"script"` 가 **failed** 면 `mkt_proposals` 의 그 slug 를 `pending` 으로 되돌린다 — `python3 scripts/supabase-mirror.py --proposal "$T/p.json"` 에 `{"slug":"<slug>","status":"pending","note":"실패 — <note> · 다시 승인하면 이어서 해요"}` 를 넣어(기존 doc 은 제안 문서 그대로이므로 **`proposal-pack.py <폴더> --out "$T/p.json"` 로 다시 만든 뒤 status 만 pending 으로**). 안 그러면 카드가 사라진 채 멈춘다.
- `$T/events.json` 에 `{at:<NOW>, text:"<kind> <slug> — <done|failed> · <note>", level:"good"|"bad"}` 를 모은다(§6-7 에서 한 번에 쓴다).

## 5. 캡처 — 사장님이 성과판에 적은 숫자

`python3 scripts/supabase-approvals.py pending --captures` → 행마다(`follows·visits·ret2·ret5·ret15·at`):
- `follows` 나 `visits` 가 있으면 `./ops/runner.sh capture <slug> [--follows N] [--visits N] --json` (둘 다 null 이면 부르지 않는다 — 종료 2 로 거절한다).
- `ret2/ret5/ret15` 가 하나라도 있으면 `python3 scripts/log-insight.py <slug> --ret2 A --ret5 B --ret15 C --at <at>`(없는 값은 빼고).
- 끝나면 `python3 scripts/supabase-approvals.py finish <id> --captures --status done|failed [--note]`. 원장에 없는 편(종료 4/2 + 「원장에 없는 편」)은 `failed · "원장에 없는 편 — 수집기가 먼저 매핑해야 해요"`. 🔴 조용히 버리지 않는다.

## 6. 판정 · 귀속 · 대조 · 거울 (승인이 없어도 매번)

1. **판정** `python3 scripts/judge-episodes.py` → `data/judgments/<slug>.json`. 요약(이김 a 짐 b 모름 c)을 기억한다.
2. **48시간 귀속** `python3 scripts/attribute-inflow.py` → 원장 `inflow`(일별 원본이 없으면 null).
3. **삼각 대조** `python3 scripts/triangulate-metrics.py --json` → 원장 `triangulation`. **exit 1 이면** stdout 의 불일치 편·지표를 띠에 red 로.
4. **내보내기** `python3 scripts/export-episodes.py --out "$T/episodes.json"` — 편(폴더 상태 · 그림 URL · 영상 URL · 메모 · 판정 요약)·판정·계정이 한 파일에. Buffer 글 목록은 20분 캐시(`data/.cache/`).
   🔴 `data/episodes.json` 은 안 쓴다 — 그건 아침 시계의 파생물이다.
5. **거울** `python3 scripts/supabase-mirror.py --from-episodes "$T/episodes.json"` → `mkt_episodes`·`mkt_judgments`·`mkt_account` upsert(200행씩). **종료 1 이면**(401·5xx·연결) 띠에 warn 「Supabase 거울 실패 — 키·주소」.
   출력에 「Buffer 없이」가 있으면 그날 대조(6)는 건너뛰고 strip 에 「Buffer 를 못 읽었어요」 warn.
6. **Buffer 대조** `python3 scripts/reconcile-buffer.py --json` (종료 1 = red 있음) → `findings[]` 를 알림으로(`KIND_KO`: duplicate 같은 편 둘 · unexpected_sent 예정 없던 발행 · slot_mismatch 자리 어긋남 ·
   missing Buffer 에 없음 · unknown_slot 자리 모름 · today_slot 오늘 19:00 자리 · not_sent 아직 안 나감). 발견 0 이면 good 「로그와 Buffer 가 같은 말을 해요 · 글 N개」.
7. **사건** `$T/events.json` 에 모은 줄들을 `python3 scripts/supabase-mirror.py --events-day <TODAY> --events "$T/events.json"` (모은 게 없으면 안 쓴다).
8. **수집 신선도** — 원장(`data/insights/*.json` · `_` 제외)의 `measured_at` 최댓값이 **36시간** 넘게 낡았으면 warn 「수집이 N일째 안 돌았어요 — 07:00 시계(launchd · cockpit-main)를 봐 주세요 · 마지막 <날짜>」
   + 그날 사건에 「수집 경고 보냄」이 없으면 `./scripts/send-telegram.sh --text "<같은 문장>"` 한 번.
9. **띠** `$T/strip.json` → `python3 scripts/supabase-mirror.py --strip "$T/strip.json"`. alerts 순서: 삼각 red → 대조 red/warn → 거울·승인함 warn → 신선도 warn → 판정 info(「판정 N · 이김 a 짐 b 모름 c」) → good/info.
   🔴 `generated_at` 이 화면 머리의 「러너 N분 전」이다 — **매 실행 끝에 반드시 쓴다.**

## 7. 끝 — 한 줄

「러너 <NOW> · 승인 처리 N(실패 M) · 캡처 N · 판정 N(이김 a 짐 b 모름 c) · 삼각 불일치 N · 거울 N편 · 대조 발견 N(red R)」. 그 밖의 말은 하지 않는다.

## 함정
- 🔴 **크레딧은 승인 행이 있을 때만** — `gen-scenes`·`gen-clips`·`gen-say-clips`·음성은 3-a·3-b·3-d 안에서만. 판정·귀속·대조·거울은 공짜다(Buffer 한 번).
- 🔴 **`approve-scenes.sh` 뒤에 그림이 바뀌면 해시가 깨진다** — 3-b 에서 그림을 다시 굽지 않는다. 바꾸려면 사장님이 `redo-cut` 을 누른다.
- 🔴 **같은 승인을 둘이 집는 자리**는 `claim` 의 조건부 PATCH 가 막는다 — 종료 3 이면 남의 것이다.
- 🔴 **`REPO`(cockpit-main) 하나에서만 돌린다** — 그림·클립·완성본은 gitignore 라 다른 체크아웃엔 없다. 지우려면 먼저 `return-artifacts.sh`(ADR-0236) · `worktree-gc.sh` 는 이름으로 남긴다.
- 🔴 R2 공개 URL 은 누구나 연다 — 그림·완성본만 올린다. 대본은 안 올린다(ADR-0753).
- 🔴 **ArtifactData 를 부르고 싶어지면 틀린 것이다** — 그 조종간은 은퇴했다(ADR-0753). 화면은 `/admin` 이고 저장소는 `mkt_*` 다.
