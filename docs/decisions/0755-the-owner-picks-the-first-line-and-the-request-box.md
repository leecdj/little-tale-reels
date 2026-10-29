---
adr: 0755
status: accepted
date: 2026-10-29
topic: pipeline
supersedes:
superseded-by:
partially-supersedes: 0746 (D4 의 「제안함 = 매일 대본 3편」 구간 — 제안은 이제 사장님이 고른 첫마디에서만 나온다) · 0713 (D4 사람 자리 셋에 «첫마디 고르기»와 «지시»가 더해진다)
builds-on: 0753 (조종간은 /admin · 저장소는 mkt_*) · 0718 (러너는 자기 워크트리에서 · git 을 안 쓴다) · 0045 (공개·로그아웃 취득 경계 — 댓글 본문은 안 담는다) · 0342 (축은 속마음 번역) · 0114 (점수화 금지)
---

# ADR-0755: 첫마디는 사장님이 고른다 — 후보표(`mkt_hooks`)와 지시함(`mkt_requests`)

## Context

2026-10-29 사장님 결정(wonder-words-ai 세션에서 · 그쪽이 /admin 화면을 짓는다): 릴스 대본 흐름을 `/admin` 안에서
**「첫마디 고르기 → 5컷 대본 → 지시·답」**으로 돌린다. 주 3~4편. 첫마디 후보는 **월요일 07:30 에 6개**, 사장님이 3~4개를 고른다.
「후보 더 받기」를 누르면 다음 아침에 3개가 더 온다. 대본은 사장님이 주신 `littletale-script` 스킬(5컷 겉말형 · 첫마디 표 먼저 · 6살 점검 · 금지표 · 승인본)로 쓴다.
사장님이 고친 대사는 그 스킬의 4·6번에 쌓인다. 첫마디 재료는 우리 릴스 댓글 + 맘카페·Reddit 을 주 1회 모은다.

같은 날 사장님이 이 레포 세션에 한 말: 「릴스 만드는 모든 작업을 … 중간중간 시키는 것·튜닝도 그 웹사이트 안에서 다 하고 싶다」.
ADR-0753 까지의 조종간은 **승인 버튼만** 있었다 — 「cut2 를 ○○로」는 채팅에서만 받았다. 이 ADR 이 그 빈자리를 채운다.

실측 전제(2026-10-29):
- 러너는 git 을 쓰지 않는다(ADR-0718) → 스킬 파일(`.claude/skills/littletale-script/SKILL.md`)을 러너가 고칠 수 없다.
- 댓글 본문은 ADR-0045 §3 이 «받을 수 있어도 담지 않는다»로 막는다. 우리 계정 댓글도 IG API 토큰(USER-TASKS P5)이 비어 있어 지금은 못 받는다.
- 맘카페는 로그인 벽이다(절대룰 4). 대신 네이버 검색 오픈 API(`collect-naver.sh` · 지식iN·카페 스니펫)·YouTube 댓글 API(`collect-comments.sh`)·Reddit(트랙 C)이 이미 있고, 안 돌려서 `data/comments`·`data/naver` 가 0개다.

## Decision

### D1. 제안은 첫마디에서만 나온다 — 매일 대본 3편(ADR-0746 D4 의 제안함)은 끝난다
`cockpit-propose` 는 **월요일**에 첫마디 후보 6개를 `mkt_hooks` 에 쓴다(`status:pending` · `by:cockpit-propose` · `week:<그 주 월요일>`).
**다른 날**은 「후보 더 받기」 행(`status:requested` · 화면이 넣은 빈 행)만 처리한다 — `PATCH ?id=eq.<id>&status=eq.requested` 로 `running` 선점 → 같은 주 후보 3행 추가 → 그 행을 `done`.
주제 축은 그대로 **성과 원장**에서 온다(`performance-planner` 3~4안 · ADR-0114 점수화 없음). 재료는 **첫마디 문장을 고르는 데만** 쓴다.
후보 한 행 = `line`(첫마디) · `reason`(진짜 이유 한 줄) · `fun`(재미 포인트) · `source`(재료 출처 한 줄 · 선택) · `doc`(주제 축 · 가설 · 재료 발췌).

### D2. 고른 첫마디(`picked`)는 러너가 15분 안에 대본으로 만든다
러너 §3 에 공정 하나가 더 선다 — `mkt_hooks` 의 `status=eq.picked&slug=is.null` 을 **slug 를 채우는 PATCH 로 선점**한다(0행이면 남이 집은 것).
그 뒤 `ep-claim.sh` → `new-reel.sh` → `reel-writer`(**`littletale-script` 스킬을 따른다** · 첫마디는 컷 1 의 고정값) → `check-flow` → `check-storyboard`(❌ 는 최대 2회 고침) →
`proposal-pack.py`(`doc.hook_id` 한 칸 추가) → `supabase-mirror.py --proposal` → `mkt_proposals(pending)`. 그 다음은 ADR-0753 의 길 그대로(대본 승인 → 그림 → 완성본).
2회 고쳐도 ❌ 면 폴더는 `output/held/` 로, 행은 `status:failed` + `doc.note`(첫 ❌). 사장님이 보고 다시 고르거나 버린다.

### D3. 지시함 `mkt_requests` — 「cut2 를 ○○로」가 화면에서 들어온다
행 = `slug · cut(null = 편 전체) · text · status(pending|running|done|failed) · reply · by`. 선점·닫기는 `mkt_approvals` 와 같은 길.
러너는 매 틱 `pending` 을 집어 **그 편·그 컷만** 고친다 — `reel-writer` 에 지시문을 그대로 주고 교정 책상 규칙으로(시킨 것만 바꾼다 · 해요체 · 18자 · 제0규칙) 고치게 하고 `check-storyboard` 를 다시 댄다.
❌ 면 `failed` + `reply`(첫 ❌ 그대로). 통과면 `done` + `reply` 한 줄(무엇이 어떻게 바뀌었나).
🔴 **파급은 기계가 센다**: 바뀐 컷에 그림이 있으면 `scenes/.approved` 를 지우고(한 장이 바뀌면 해시가 깨진다 · CLAUDE.md), 대사가 바뀐 컷에 클립이 있으면 reply 에 「컷 N 클립 다시 필요」를 적는다(대사 클립은 소리가 구워져 있다 · ADR-0662).
제안이 아직 `pending` 이면 `proposal-pack.py` 로 다시 꾸려 `mkt_proposals` 를 갱신한다 — 카드가 옛 대본을 보여 주지 않게.

### D4. 사장님이 고친 대사는 **원장 파일**에 쌓인다 — 스킬 본문이 아니라
러너는 git 을 쓰지 않으므로(ADR-0718) 스킬 파일을 못 고친다. 대신 `data/script-feedback/<slug>.jsonl`(한 줄 = `{at, cut, before, after, instruction, by}`)에 적고,
`littletale-script` 스킬 4·6번은 **그 폴더를 읽어라**고 가리킨다(스킬 7-5 의 «쌓는다»를 파일로 푼다). 주간 원장 커밋(`cockpit-ledger-commit`)이 `data/script-feedback/`·`data/hook-material/` 을 함께 main 으로 보낸다.

### D5. 재료는 공식 경로 셋 — 댓글 본문은 아직 아니다
월요일 재료 수집 = `collect-naver.sh --type kin,cafe`(주제 축 키워드) + `collect-comments.sh --from-db --top 20`(YouTube 공식 API) + Reddit(트랙 C · `trend-scout`).
산출은 `data/hook-material/<week>.json`. **우리 릴스 댓글 본문은 넣지 않는다** — ADR-0045 §3 과 P5 토큰 부재 둘이 막는다. 넣으려면 ADR-0045 를 «남의 글»로 좁히는 ADR 한 장 + 토큰이 **먼저**다.

### D6. 화면·표는 wonder-words-ai 레인
표 둘(`mkt_hooks` · `mkt_requests`)의 마이그레이션과 `/admin` 의 ① 첫마디 고르기 ② 대본 승인 + 칸별 지시 ③ 지시·답 표시는 그쪽이 짓는다. 이 레포는 쓰는 쪽(제안자·러너·거울)과 읽는 꼴(`doc.hook_id`)만 맞춘다.
표 꼴 합의(2026-10-29): `mkt_hooks.status` 는 CHECK 없는 text(`pending|picked|dropped|requested|running|done|failed`) · `by` 있음 · 화면은 `picked·dropped` 갱신, `requested` 빈 행 insert, `mkt_requests` insert(`by:cockpit`)만 한다.

## Consequences

- 사람 자리가 셋에서 다섯이 된다 — 첫마디 고르기 · 대본 승인 · 그림 승인 · 완성본 승인 · 지시(선택). 전부 `/admin` 안이다. 채팅은 막혔을 때만.
- 주 3~4편으로 편수가 **줄고** 첫마디가 사장님 손을 거친다 — 성과 원장에 `hook_id` 가 남아 뒤에 「첫마디가 도달을 움직였나」를 편 단위로 볼 수 있다(지금은 묻지 않는다 · 표본 뒤에).
- `cockpit-propose` 의 「매일 3편」 코드와 문서(ADR-0746 D4 · USER-TASKS P6 ③)는 **이 ADR 로 죽는다**. 되살리지 않는다.
- 🔴 `littletale-script` 스킬 원문이 레포에 들어오기 전에는 D2 가 **못 돈다** — 그 전까지 `picked` 행은 집지 않는다(러너가 「스킬 없음」으로 띠에 warn).
  → **2026-10-29 20:37 원문 도착**(사장님이 wonder-words-ai 세션에 붙임 · 그 세션이 전달 · 전사본과 88줄 대조 동일) → `.claude/skills/littletale-script/SKILL.md` 로 들어왔다(포인터 두 줄만 덧붙임 · C23).
- **구현 2026-10-29** — 브랜치 `feat/hooks-first-and-requests`(P5 계획 `docs/superpowers/plans/2026-10-29-reel-ops-os-p5-hooks-and-requests.md`). 실측으로 바뀐 것 하나: `mkt_hooks` 에 `started_at`·`finished_at`·`note` 열이 **없다**(그쪽 마이그레이션 그대로) — `supabase-approvals.py` 가 그 표엔 시각을 안 보내고 실패 메모는 `finish --doc-note` 로 `doc.note` 에 얹는다. 표 둘은 2026-10-29 운영 DB 에 적용됐다(`20261029090000_marketing_hooks_requests.sql`).
- 🔺 사장님 원문 7-6 의 캡션 규격(🙋 🧠 💡 💬💾❤️)은 레포 자(ADR-0730 · 🌱 포함)와 **다르다** — 원문은 고치지 않았다. 캡션은 `make-caption.py` 가 만들고 `A29~A33` 이 보므로 실제 충돌은 없다. 사장님이 원문을 고치면 그때 맞춘다.
- 🔴 번호 0756 도 이 브랜치가 받았다(`branch-start.sh` 와 `adr-claim.sh` 가 각각 하나씩 줬다). ADR-0045 좁히기에 쓰거나 비워 둔다 — **반납하지 않는다**(ADR-0174).

## Alternatives

| 안 | 왜 안 택했나 |
|---|---|
| **매일 3편 제안 유지 + 첫마디만 표에 추가** | 사장님이 고르지 않은 편이 계속 쌓인다 — 「고른 첫마디에서만」이 결정의 핵이다 |
| **picked → 대본을 아침 제안자(하루 1회)가** | 월요일 아침에 골라도 대본은 화요일에 온다. 러너 15분이면 같은 아침에 승인까지 간다 |
| **고친 대사를 러너가 스킬 파일에 직접 적고 커밋** | 러너는 git 을 안 쓴다(ADR-0718 · 48회 멈춤의 원인이 그 자리였다). 원장 파일 + 주간 커밋이 같은 결과를 낸다 |
| **지시를 자유 채팅으로 계속** | 채팅은 세션에 묶이고 기록이 화면에 남지 않는다. 표에 들어가야 답과 함께 남는다 |
| **우리 릴스 댓글을 로그아웃 취득으로** | ADR-0045 §3 이 막고, 실측으로도 안 온다(로그인 벽). 공식 API + ADR 이 먼저다 |
