# PRODUCTION — 드라마 제작국 (부서 · 직원 · 연출 문법)

> 신설 2026-09-06 · 사용자 지시 「드라마 제작국이면 스크립트뿐만 아니라 **카메라 감독 · 연출가 ·
> 대사 체크** 이런 것까지 다 해야 하지 않나 … 드라마 제작실 연출실 PD 직원들을 구축해야 할 것
> 같은데 **스킬들도 구분하여**」 · [ADR-0345](decisions/0345-a-directing-department-inner-voice-approaches-the-face.md).
> 🔴 작가실은 [`WRITERS-ROOM.md`](WRITERS-ROOM.md), 카메라 어휘는 [`CINEMATOGRAPHY.md`](CINEMATOGRAPHY.md).
> 여기는 **부서 지도**와 **연출 문법**만 진다.

## 0. 왜 — 작가실만 있고 연출실이 없었다

「이 컷을 **어떻게** 찍나」를 정하는 직원이 없었다. `reel-strategist` 는 구성을, `reel-writer` 는
대사를, `reel-designer` 는 굽기를 맡는데 그 사이 — 카메라가 어디 서고, 입이 움직이나, 이게 지금인가
그때인가 — 는 아무도 안 맡았다. 그래서 잠금(카메라 고정)이 «연출»을 대신하고 있었다.

## 1. 부서 지도 — 직원 · 스킬 · 단계

| 부서 | 직원(에이전트) | 스킬/단계 | 무엇을 내나 |
|---|---|---|---|
| **기획실** Development | `trend-scout` · `content-strategist` · `reel-strategist` · (곁가지 `sitcom-showrunner`) | `collect-trends` · `make-reel` Phase 0~1-5 | 주제 · 구성 3안 (게이트 ⓪) |
| **작가실** Writers' Room | `reel-writer` · `teacher-voice` · `brief-writer` · `en-writer` · (곁가지 `sitcom-writer`) | `make-reel` Phase 2 · 2-4-b | `storyboard.json` · 선생님 줄 |
| **심판실** Standards | `reel-referee` · `copy-referee` · `brief-referee` · `en-referee` · (곁가지 `gag-doctor` · `bible-keeper`) | Phase 2-5 | `referee.md` (게이트 ①-A 직전) |
| 🆕 **연출실** Directing | 🆕 **`cinematographer`**(촬영 감독) · 🆕 **`script-supervisor`**(스크립터 · 대사 체크) | 🆕 Phase **3-7** · **3-8** | `shotlist.md` + `cam`·`light`·`flashback` 필드 · `continuity.md` |
| **제작실** Production | `reel-designer` | Phase 4~5 (`gen-scenes` · `gen-clips` · `compose`) | 그림 · 클립 · mp4 |
| **발행실** Distribution | (기계) `next-slot` · `sync-buffer` · `publish-threads` · **사람: 버퍼 적재** | Phase 6-9 · 7 | 슬롯 · 적재(=승인) |
| **성과실** Performance | (기계) `collect-ig-metrics`(인스타 실측 적재) · `collect-youtube` · `rank-performance` · `score-rules` · 🔴 **사람 자리 비어 있음** | — | 원장 |

🔴 **스킬을 가르는 선** — `make-reel` 은 여전히 한 오케스트레이터다(부서마다 스킬을 쪼개면 게이트 순서가
파일 여섯 개에 흩어진다). 대신 **부서 = Phase 묶음**으로 가른다: 기획 0~1-5 · 작가 2~2-6 · 스토리보드 3~3-5 ·
**연출 3-7~3-8** · 제작 4~5 · 발행 6~7. 직원은 자기 Phase 밖의 파일을 건드리지 않는다.

## 2. 🔴 연출 문법 — 시청자가 «눈으로» 가르는 셋

> 사용자: 「quote 는 실제 영상에서 심고 실제 말하는 것처럼 입 모양 움직이고, 속마음은 실제로 드라마에서
> 주인공이 속마음 말할 때 **주인공 얼굴에 줌인**하는 연출을 하잖아 — 대사와 속마음을 구분할 수 있게」

| 컷 종류 | 대본에서 어떻게 아나 | 입 | 카메라 | 기계 |
|---|---|---|---|---|
| **대사** | `voWho` 가 있거나 자막 전체가 인용(따옴표) | **움직인다** — 입의 주인 = 들리는 말의 주인 | **선다**(`static`) 또는 wide/two 에서 pan·track. 🔴 close 로 다가가지 않는다 | `mouth_owner` · K85 |
| **속마음** | voWho 없음 · 따옴표 없음 | **닫힌다** | 🔴 **얼굴로 천천히 다가간다** — `dolly-in`(기본 파생) · 끝 프레임에서 얼굴이 위 1/3 | K3 · K85 · `derived_cam` |
| **회상** | 「그때」로 돌아간다 — `flashback: true` | 그때 한 말은 인용으로, `voWho` 없이 | 보통 `static` · 멀어지는 기억이면 느린 `dolly-out` | K85 (표지) |

- 🔴 **둘이 같이 서야 구분이 된다** — 입만 닫히면(K3) «말이 없는 컷»이고, 카메라까지 다가가야(K85) «속마음»이다.
- 🔴 **파생이 기본, 대본이 덮어쓴다**(ADR-0018 ②). 속마음 컷에 `cam` 을 안 적으면 `dolly-in` 이 붙는다.
  다르게 하려면 `cam.move` + **`cam.note` 에 왜**. 말없이 끄면 반려.
- 🔴 **소급 안 한다** — 2026-09-07 이전 폴더는 옛 문장 그대로다(재고를 다시 구워도 그림이 안 바뀐다).
- 회상의 **합성 처리**(색 빼기 · 비네트 · 「그때」 표지)는 미결이다(ADR-0345 D3). 지금은 그림·클립의 **톤**만 바뀐다.

## 3. 연출실의 하루 — 두 직원의 순서

```
게이트 ①-B (스토리보드 승인)
   → cinematographer   컷마다 cam·light·flashback 을 채운다 → shotlist.md
   → script-supervisor 기계 셋 + C1~C7 연속성 → continuity.md   ← 굽기 전 마지막 눈
   → reel-designer     그림 → 클립 → 합성 (Phase 4~5)
```
🔴 스크립터가 「막힘」을 내면 **굽지 않는다.** 누가 고치나(작가/촬영 감독/디자이너)까지 적혀 나온다.

## 4. 성과실 — 🆕 사람을 채웠다 (2026-09-06 · [ADR-0346](decisions/0346-the-company-departments-rhythm-and-the-meeting-room.md))

`performance-planner`(성과 기획자 · 새 편 «전에» 원장이 말하는 주제 3안) · `performance-analyst`(퍼포먼스 분석가 · 원장 → «다음에 바꿀 변수 하나» · 캡처 요청 묶기).
심판실에는 `follow-reason-referee`(«오늘 저녁 달라지는 것» 한 줄). 🔴 셋 다 점수화 금지(ADR-0114).
회사 전체(리듬·회의실·순서)는 [`COMPANY.md`](COMPANY.md).
