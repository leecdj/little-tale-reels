---
adr: 0746
status: accepted
date: 2026-10-28
topic: pipeline
supersedes:
superseded-by:
partially-supersedes: 0713 (D6 의 「A 아티팩트 + db 로 시작」 구간을 끝낼 길 — D6 의 종착지(제품 /admin + Supabase)는 그대로)
partially-superseded-by: 0755 (D4 의 「제안함 = 매일 대본 3편」 구간 — 제안은 사장님이 고른 첫마디에서만 나온다)
builds-on: 0713 (조종간은 레포에 산다 · D6 종착지) · 0718 (러너는 자기 워크트리에서) · 0481 (운영실 · 공장은 안 고친다)
---

# ADR-0746: 거울과 승인함은 Supabase 에 — 조종간의 데이터 길에서 Claude 세션을 뺀다

## Context

조종간(P2·P3)의 저장소는 claude.ai 아티팩트 `db` 다. 페이지는 그걸 실시간으로 구독하지만, **쓰는 쪽은 Claude 도구(ArtifactData)뿐**이다.
그래서 ① 아침 시계(launchd · `ops/room.py`)는 db 에 아예 못 쓰고 러너가 15분마다 «거울»로 옮겨야 했고 ② 러너(앱 예약 세션)는 그 도구가 있을 때만
거울을 갱신했다 — 2026-10-24~26 실행 기록에 「§6 거울 단계에서 멈춤 · ArtifactData 없음」이 남아 있다 ③ 비공개 아티팩트라 Aside(사용자가 쓰는 다른 AI 개발 환경 · 사람이 아님) 와 같이 못 보고,
스크립트가 읽을 API 도 없다. 「실시간으로 다 연결」(사장님 · 2026-10-18)을 원하는데 데이터 길의 한가운데에 Claude 세션이 서 있다.

2026-10-28 사장님 질문 「웹사이트를 리틀테일에 붙여야 하나, Firebase 로 따로 봐야 하나」 → 「가자」(제품 쪽 · 단계로).

실측: 제품(wonder-words-ai)의 Supabase 는 이 레포에서 이미 service key 로 닿는다(`ops/probe-wwai.py` 5/5 · `admin_daily_trend` 가 `day·visits·previews·payments·books` 를 준다).
그쪽 관례는 `public` 스키마 · `supabase/migrations/<timestamp>_<name>.sql` · RLS + `is_admin()`(SECURITY DEFINER · `authenticated` 에만 실행 권한).

## Decision

### D1. 표 여덟 — 제품 Supabase `public` 에 `mkt_` 접두사로
`mkt_episodes` · `mkt_judgments` · `mkt_account` · `mkt_proposals` · `mkt_approvals` · `mkt_captures` · `mkt_strip` · `mkt_events`.
문서 본문은 **jsonb 한 칸(`doc`)** 에 그대로 둔다 — 아티팩트 db 의 문서 꼴(P2 계획 Task 5 · P3 §3-9)을 바꾸지 않아 페이지의 순수 함수가 그대로 산다.
조회·필터에 쓰는 칸(`slug` · `state` · `status` · `kind` · `at`)만 열로 뺀다. RLS 켬 · `authenticated` 는 `public.is_admin()` 일 때만 읽고 쓴다 · service key(스크립트)는 RLS 를 넘는다.
SQL 은 이 레포 `ops/supabase/marketing-ops.sql` 이 **제안본**이고, 적용은 wonder-words-ai 세션이 자기 관례(타임스탬프 마이그레이션)로 한다(커밋 위생 3 · 남의 레인).

### D2. 스크립트가 직접 쓴다 — Claude 는 데이터 길에 없다
`scripts/supabase-mirror.py` 가 PostgREST 로 upsert 한다(`Prefer: resolution=merge-duplicates`). 아침 시계(`room.py morning`)와 러너 §6 이 부른다.
`.env` 의 `WWAI_SUPABASE_URL`·`WWAI_SUPABASE_SERVICE_KEY`(이미 있음)를 `room.py` 와 같은 식으로 읽는다. 키가 없으면 **조용히 건너뛴다**(아침이 멈추면 안 된다).
🔴 러너·시계가 쓰는 것은 거울·판정·계정·띠·사건뿐이다 — 제품 표(`orders` 등)는 읽기만 한다.

### D3. 승인함·캡처는 Supabase 를 먼저 읽고, 아티팩트는 뒤에 — 페이지가 옮겨 갈 때까지
`scripts/supabase-approvals.py` 가 `mkt_approvals`·`mkt_captures` 의 `pending` 을 집고(`status=eq.pending` 조건의 PATCH = 선점 · 둘이 집어도 하나만 이긴다) 닫는다.
러너 §2·§5 는 **Supabase → 아티팩트** 순으로 둘 다 본다. 아티팩트 쪽은 페이지가 `/admin` 으로 옮겨 가면(D4) 끊는다. 띠(`today/strip`)도 둘 다 쓴다.

### D4. 화면은 제품 `/admin` 「마케팅」 탭 — wonder-words-ai 세션의 일
ADR-0713 D6 의 종착지 그대로. 조종간 페이지의 순수 함수(`<script id="lt-pure">`)와 렌더는 그대로 옮기고 db 어댑터만 Supabase 클라이언트로 바꾼다.
이 ADR 과 `ops/supabase/marketing-ops.sql` 을 그쪽 세션에 넘긴다(SendMessage). 이 레포는 화면을 짓지 않는다.

### D5. Firebase 는 하지 않는다
제품 데이터(가입·결제·방문 일별)가 Supabase 에 있어 「유입」과 독립 검증 E2 가 거기서 조인된다 · `/admin` 로그인이 이미 있다 · 백엔드 둘은 조인과 인증을 한 벌 더 만드는 일이다.

## Consequences

- 시계·러너가 Claude 없이 쓰므로 거울이 «세션에 ArtifactData 가 있는가»에 안 기댄다. 아티팩트 거울은 D4 전까지 **이중 쓰기**(러너 §6)로 남는다 — 그 동안 두 저장소가 잠깐 갈릴 수 있다(둘 다 같은 `episodes.json` 에서 나온다).
- 표가 생기기 전엔 `supabase-mirror.py` 가 404 를 받고 「표 없음 — 마이그레이션 먼저」로 건너뛴다. 적용 전까지 아무것도 안 바뀐다.
- 🔴 service key 가 이 레포 `.env` 에 있다는 전제 — 이미 `room.py` 가 쓰고 있다. 키는 찍지 않는다.
- D4 가 끝나면 ADR-0713 D6 의 A(아티팩트) 구간이 닫힌다. → **2026-10-28 닫힘**: [ADR-0753](0753-the-cockpit-is-admin-and-the-artifact-retires.md).

## Alternatives

| 안 | 왜 안 택했나 |
|---|---|
| **아티팩트 그대로** | 쓰기가 Claude 도구뿐이라 시계가 못 쓰고 예약 세션이 도구를 못 받으면 멈춘다(실측) · Aside 가 못 본다 |
| **Firebase 따로** | 제품 백엔드가 이미 Supabase · 조인·인증 한 벌 더 · 하채은 보드가 Firebase 였던 건 그쪽에 백엔드가 없어서다 |
| **이 레포에 Supabase 프로젝트를 새로** | 유입(가입·결제)이 제품 쪽에 있다 — 같은 프로젝트여야 E2 가 한 쿼리다 |
| **러너가 git 으로 `data/episodes.json` 을 밀고 페이지가 그걸 읽음** | 아티팩트는 외부 fetch 가 막혀 있고(CSP), 러너는 git 을 안 쓴다(ADR-0718) |
