---
name: cockpit-propose
description: 조종간 제안함을 매일 07:30 에 대본 3편으로 채우는 제안자. 예약 작업 `cockpit-propose` 가 이 파일을 Read 하고 번호 그대로 따른다. 「제안함 채워」「대본 3편 올려」도 이 스킬. 주제는 성과 원장에서(performance-planner), 대본은 reel-writer 가, check-storyboard 를 통과한 편만 올린다. 크레딧 0 (그림을 굽지 않는다) · git 을 절대 쓰지 않는다.
---

# cockpit-propose — 아침 07:30 · 제안함 3편 (설계서 §3-6 ① · P2 Task 6)

**자기완결이다.** 예약 작업 세션은 아무 기억이 없다 — 이 파일과 여기서 가리키는 문서만 읽는다.
🔴 **크레딧 0.** 그림·클립·음성은 여기서 안 굽는다 — 사장님이 조종간에서 승인하면 `cockpit-runner` 가 굽는다.
🔴 **git 을 쓰지 않는다.** 편 폴더(`output/drafts/<slug>`)와 db 에만 쓴다.
🔴 **주제는 성과 원장부터다**(CLAUDE.md North Star) — 외부 수요로 올리지 않는다.

## 0. 고정값

`URL` · `REPO` · `id16(slug)` · `NOW` · `TODAY` 는 `.claude/skills/cockpit-runner/SKILL.md` §0 과 같다 — 거기서 복사해 쓴다.
`mkt_proposals` 의 `doc` = `scripts/proposal-pack.py` 의 `pack()` 출력(`slug ep title topic hyp tv ending place parentLine cuts[] flow flowLow status created_at`) · 열 `status: pending|approved|skipped` 는 `/admin` 화면이 바꾼다.

## 1. 안전 — main 인가

`cockpit-runner` §1 과 **같다**(전용 워크트리 `cockpit-main` 만들기 → `fetch` + `merge --ff-only origin/main` → HEAD == origin/main 확인 · ADR-0718). 어느 단계든 실패하면 띠에 같은 🔴 를 쓰고(`meta:"cockpit-propose · <NOW>"` · 띠 쓰는 법은 러너 §0 — `supabase-mirror.py --strip`) **끝**. 모든 명령은 `REPO` 안에서. 🔴 ArtifactData 는 부르지 않는다(ADR-0753).

## 2. 몇 편이 필요한가

`python3 scripts/supabase-approvals.py pending --table mkt_proposals` → 배열 길이 `P`(종료 1 이면 못 읽은 것 — 띠에 warn 하고 **끝**). `P ≥ 3` 이면 **끝**(「제안함 P편 · 채울 것 없음」). 아니면 `N = 3 − P`.

## 3. 주제 N안 — 원장에서

1. `python3 scripts/check-flow.py --winners` 를 **먼저** 읽는다(이긴 편의 구조 · REEL-MASTER §4 ②-0).
2. `Agent performance-planner` 를 부른다 — 「`data/insights` 를 읽고 실측이 말하는 다음 주제 3안을 내라. 점수화 없음(ADR-0114). 안마다: 아이 상황 한 줄 · 속마음(번역) 한 줄 · 왜 지금(어느 편의 어느 수치)」. 그중 **N안**을 쓴다. 이미 `output/drafts`·`output/held` 에 같은 상황의 편이 있으면 그 안은 버리고 다음 안.
3. 🔴 `docs/LESSONS.md` 의 재론 금지 목록과 부딪히는 안은 버린다.

## 4. 안마다 — 편을 열고 대본을 쓴다

1. `EP=$(./scripts/ep-claim.sh)` — 번호를 **받는다**(세지 않는다 · ADR-0639).
2. 슬러그 날짜 = `python3 scripts/next-slot.py --kind reel --from-buffer` 의 날짜에 안 순서만큼(0·1·2일) 더한 것 · 실패하면 오늘 + 7일. 이름은 한글 2~4어절(`2026-11-03-엄마미워`). `output/drafts/<slug>` 가 이미 있으면 하루 더한다.
3. `./scripts/new-reel.sh <slug> "<제목//두 줄>"` — 뼈대(정본 칸이 다 박힌 채 · 옛 편을 베끼지 않는다).
4. `Agent reel-writer` — 「`output/drafts/<slug>/storyboard.json` 의 TODO 를 채워 대본을 써라. 골격은 `docs/REEL-MASTER.md` §2(반전형 「~한 거 아니야」) · 제0규칙 `docs/SUBSTANCE.md` §0-A · 축은 속마음 번역(ADR-0342) · 해요체 · `meta.ep = "EP.<EP>"` · `meta.tv`(변수 하나) · `meta.hyp`(가설 한 줄) · `meta.ending` · 사건 비율 60%+ 를 노려라(`check-flow.py <폴더>`)」.
5. `python3 scripts/check-flow.py output/drafts/<slug>` (안 막는다 · 숫자만 본다) → `python3 scripts/check-storyboard.py output/drafts/<slug>`.
   ❌ 가 있으면 reel-writer 에게 **그 줄을 그대로** 주고 고치게 한다 — **최대 2회**. 그래도 ❌ 면 그 안은 **버린다**: `mv output/drafts/<slug> output/held/` · `events/{TODAY}` 에 「제안 실패 <slug> — <첫 ❌>」 · 다음 안으로(채우지 못한 수는 요약에 적는다).
6. `python3 scripts/proposal-pack.py output/drafts/<slug> --out "$T/<id16>.json"` (`T=$(mktemp -d …)` · `check-flow` 를 돌려 `flow` 를 채운다).
7. `python3 scripts/supabase-mirror.py --proposal "$T/<id16>.json"` → `mkt_proposals` 에 upsert(slug 충돌 병합 · status pending). 종료 1 이면(키·401·연결) 그 안은 올라가지 않은 것 — 띠에 warn 하고 요약에 센다. 🔴 아티팩트에는 쓰지 않는다(ADR-0753).
8. `storyboard.json` 의 `meta.proposal = {"by":"cockpit-propose","at":"<NOW>"}` 를 적는다(`python3` 로 읽고 쓰기 · 다른 칸은 손대지 않는다).

## 5. 끝

사건 한 줄 「제안 N편 — <slug>, <slug>, …」 을 `$T/events.json` 에 두고 `python3 scripts/supabase-mirror.py --events-day <TODAY> --events "$T/events.json"`(러너 §0 과 같은 꼴).
요약 한 줄: 「제안 <NOW> · 올림 N(요청 N) · 버림 M · 제안함 지금 P편」. 그 밖의 말은 하지 않는다.

## 함정
- 🔴 **그림을 굽지 않는다** — `gen-scenes.sh` 를 부르면 승인 없이 크레딧이 나간다(CLAUDE.md ❌ 사람 필요).
- 🔴 **같은 아침에 둘이 돌면** 제안이 6편이 된다 — §2 의 개수 확인이 그 자리다. 실행 사이에 `proposals` 를 다시 세지 않으므로 한 번에 N 을 넘기지 않는다.
- 🔴 **번호는 받는다** — `meta.ep` 를 손으로 세지 않는다. `ep-claim.sh` 가 준 것만 쓴다.
- 대본 규칙의 권위는 `docs/REEL-MASTER.md` · `docs/SUBSTANCE.md` 다 — 여기 베끼지 않았다. 바뀌면 거기가 이긴다.
