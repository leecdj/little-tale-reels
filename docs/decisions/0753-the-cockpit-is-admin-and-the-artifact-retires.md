---
adr: 0753
status: accepted
date: 2026-10-28
topic: pipeline
supersedes:
superseded-by:
partially-supersedes: 0746 (D3 의 «아티팩트는 뒤에 · 둘 다 쓴다» 이중 구간을 닫는다) · 0713 (D6 의 A 구간 — 아티팩트 조종간 — 을 닫는다)
builds-on: 0746 (거울·승인함은 Supabase 에) · 0713 (조종간은 레포에 산다 · D6 종착지) · 0718 (러너는 자기 워크트리에서)
---

# ADR-0753: 조종간은 `/admin` 이다 — 아티팩트 쓰기를 걷고, 그림은 공개 URL 로

## Context

2026-10-28 14:22 wonder-words-ai PR #1952 가 머지됐다 — `/admin › 운영 › 마케팅 조종간`(https://littletale.co.kr/admin). 조종간 페이지의 순수 함수·렌더를 그대로
옮기고 저장소만 `mkt_*` 로 바꾼 화면이다. 승인(`mkt_approvals`)·캡처(`mkt_captures`)를 거기서 쓰고, 30초마다 다시 읽는다.
ADR-0746 D3 는 «페이지가 옮겨 갈 때까지» 러너가 Supabase 와 아티팩트를 둘 다 보고 둘 다 쓰게 했다. 그 때가 왔다. 둘 다 쓰는 동안은 같은 `episodes.json` 에서
나와 안 갈렸지만, 아티팩트 쓰기는 Claude 도구가 있어야만 돌아(ADR-0746 Context) 러너의 가장 약한 고리였다.

그쪽 세션이 짚은 사실 하나: `/admin` 은 **https 주소만** 그린다. 지금 `doc` 의 `cover` 는 맥 경로, `pictures`·`video` 는 아티팩트 blob id 라 자리 표시로 나온다.
그림을 보려면 공개 URL 이어야 한다 — `publish-buffer.sh` 가 완성본을 R2 에 올리는 길(`scripts/upload-r2.py` · `R2_PUBLIC_BASE`)이 이미 있다.

## Decision

### D1. 러너·제안자·주간 커밋은 아티팩트를 더 읽지도 쓰지도 않는다
승인·캡처는 `mkt_approvals`·`mkt_captures` 에서만 집고 닫는다(`supabase-approvals.py`). 거울·판정·계정·띠·사건은 `supabase-mirror.py` 로만 쓴다.
러너 스킬 §2·§4·§5·§6 과 예약 작업 프롬프트 셋의 `ArtifactData` 호출을 걷는다. §1 의 🔴 띠도 `mkt_strip` 에 쓴다.

### D2. 그림·완성본은 R2 공개 URL — `doc.pictures` 와 `doc.video` 는 https 문자열
러너 §3-a·§3-b·§3-d 가 아티팩트 asset 대신 `python3 scripts/upload-r2.py <slug> <파일…>` 로 올리고, 돌아온 공개 URL 을 `pictures: [url…]`·`video: url` 에 적는다.
`video_too_large` 는 사라진다(R2 는 20 MiB 제한이 없다). `cover` 도 같은 길로 https 가 된다. 🔴 R2 키 다섯이 없으면(`check-keys.sh`) 올리지 않고 `pictures: []` +
`note:"R2 키 없음"` 으로 적는다 — 조용히 넘어가지 않는다.

### D3. 아티팩트 페이지는 안내판 하나만 남긴다
`today/strip` 에 「조종간이 `/admin` 으로 옮겨 갔어요 — https://littletale.co.kr/admin」 info 한 줄을 마지막으로 쓰고, 그 뒤로는 손대지 않는다.
`ops/cockpit/index.html` 은 레포에 남긴다 — `/admin` 의 원본(순수 함수 블록)이고 짝 시험이 거기 있다. 다시 발행하지 않는다.

### D4. 남는 사람 자리는 그대로
대본·그림·완성본 승인 셋(ADR-0713 D4)과 캡처는 `/admin` 에서. 유지 곡선 캡처 칸도 거기 있다. 그 밖엔 사람 손이 0 이다.

## Consequences

- 데이터 길에서 Claude 도구 의존이 **0** 이 된다(러너의 공정 자체는 여전히 Claude 예약 세션이 돈다 · ADR-0713 정정).
- `/admin` 은 wonder-words-ai 레인이다. 화면 결함은 그쪽 ADR·PR 로 간다. 이 레포는 `doc` 꼴을 바꿀 때 그쪽에 알린다(§3-9 D5 의 jsonb 꼴이 계약).
- 🔴 R2 공개 URL 은 누구나 열 수 있다 — 그림·완성본은 어차피 발행되는 것이라 받아들인다. 대본(storyboard)은 올리지 않는다.
- 메모리 「조종간 db 를 러너가 못 읽는다」(다른 세션이 적음)는 이 결정으로 **닫힌다** — 더는 읽을 일이 없다.

## Alternatives

| 안 | 왜 안 택했나 |
|---|---|
| **둘 다 계속 쓴다** | 아티팩트 쓰기가 약한 고리였고(도구 의존) 화면이 둘이면 사장님이 어느 쪽을 믿을지 갈린다 |
| **아티팩트 페이지도 R2 URL 로 고쳐 같이 산다** | 화면 둘을 유지하는 값이 크고 `/admin` 이 결제·가입과 한 화면이라 더 낫다(ADR-0713 D6) |
| **그림을 Supabase Storage 에** | R2 길이 이미 있고 공개 URL 꼴도 정해져 있다. 저장소를 하나 더 열 이유가 없다 |
