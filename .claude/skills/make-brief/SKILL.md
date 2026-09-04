---
name: make-brief
description: Little Tale 「AI 시대 교육」 카드뉴스(브리프)를 만들 때 반드시 사용. "AI 시대 교육 카드뉴스", "브리프 만들어줘", "근거 카드뉴스", "에듀테크 소개 카드", "이 근거로 카드뉴스" 등 브리프 트랙 제작·재실행·부분수정 요청이면 이 스킬로. 근거 원장(EXTERNAL-FACTS id 표) → 주제 → brief.json → 심판 → 렌더 → 사람 승인까지 조율한다. 🔴 릴스(make-reel)·밀리 지면 카드뉴스(make-cardnews)와 다른 트랙이므로 혼동하지 말 것.
---

# make-brief — AI 시대 교육 카드뉴스

🔴 **먼저 읽어요**: [`docs/BRIEF.md`](../../../docs/BRIEF.md)(지면·문법 권위) ·
[`docs/BRIEF-TOPICS.md`](../../../docs/BRIEF-TOPICS.md)(소재) ·
설계 원본 [`docs/superpowers/specs/2026-09-03-cardnews-brief-track-design.md`](../../../docs/superpowers/specs/2026-09-03-cardnews-brief-track-design.md)

## 이 트랙이 다른 트랙과 뭐가 다른가

| | 릴스 (`make-reel`) | 밀리 카드뉴스 (`make-cardnews`) | **브리프 (여기)** |
|---|---|---|---|
| 지면 | 파스텔·캐릭터 | 파스텔·캐릭터 | **종이·잉크·숫자** |
| 축 | 아이 속마음 번역 | 〃 | **세상이 옮겨간 자리 → 오늘 저녁** |
| 화자 | 밀리·엄마 | 〃 | **작가 주은(실명 전문가)** |
| 계약 | `storyboard.json` (S 규칙) | `slides.json` (check-slides) | **`brief.json` (E 규칙)** |
| 상태 | 운영 중 | 🔴 **중단** (ADR-0152) | 운영 중 |

🔴 **밀리 지면 규칙을 여기 대지 않아요** — 레시피 R1~R8·첫 댓글·팔레트 교대는 저쪽 것이에요.

## 🔴 이 트랙이 막히는 자리는 «아이디어»가 아니라 «1차 출처»예요

2026-09-03 실측: 이 축에서 제일 후킹이 센 수치 둘(「철학 전공 실업률 3.2%」·「DeepMind
철학자 채용」)이 1차 확인 실패로 떨어졌어요. 후킹이 세다는 건 적재 사유가 아니에요.
그래서 **주제보다 근거가 먼저**예요.

---

## Phase 0 — 무엇으로 만들 수 있나

```bash
python3 scripts/rank-brief.py
```

- **안 쓴 근거**가 다음 편의 재료예요. 여기서 고르세요
- 🔴 **점수가 없어요.** 게시 실측이 쌓이기 전까지 점수를 지어내지 않아요(ADR-0114 규율)
- 안 쓴 근거가 **3행 밑이면 Phase 1 로 가지 말고 근거부터 적재**해요

## Phase 1 — 근거 적재 (필요할 때만)

1. 웹에서 찾고 **원문을 실제로 받아서** 읽어요 (`WebFetch`·`curl`+`pdftotext`)
2. [`docs/EXTERNAL-FACTS.md`](../../../docs/EXTERNAL-FACTS.md) 의 **id 표**에 행을 적어요 —
   채택 게이트 넷(급·원문·쉬운 말·다리)이 그 문서에 있어요
3. `python3 scripts/index-facts.py`

🔴 **tier 3(블로그·집계)은 적재 자체가 막혀요.** 못 쓰는 걸 알고도 적으면 검사기가 반려해요.
1차를 못 찾으면 **「🔺 안 씀 — 확인 실패」 표에 이유를 적어요** — 다음 세션이 다시 쫓지 않게.

## Phase 2 — 주제 한 줄

고른 근거로 **한 문장**을 만들어요: *「밖에서 이런 일이 있었고, 그래서 오늘 저녁 여섯 살한테 ○○를 해요」*

이 문장이 안 만들어지면 그 근거로는 **아직 편을 못 만들어요.** 다리가 없는 거예요.

## Phase 3 — 원고 (`brief-writer`)

```
Agent(subagent_type="brief-writer")
```
받는 것: 슬러그 · 쓸 `fact` id 들 · Phase 2 의 한 문장 · 쓸 훅 극(`rank-brief.py` 가 알려줘요)

```bash
python3 scripts/check-brief.py output/drafts/{슬러그}/brief.json
```
E1~E14 를 통과할 때까지 작가가 고쳐요.

## Phase 4 — 심판 (`brief-referee`) 🔴 게이트 ① 직전, 비용 0원

```bash
python3 scripts/extract-manuscript.py output/drafts/{슬러그}
```
```
Agent(subagent_type="brief-referee")
```
장 경계를 벗긴 산문만 읽고 네 문을 이진 판정해요. **②(다리가 진짜 4~8세인가)에서
실패하면 다른 셋이 다 통과해도 반려**예요 — 이 트랙의 급소니까요.

## Phase 5 — 렌더

```bash
./scripts/rerender-cardnews.sh output/drafts/{슬러그}
```
①시트 되박기 → ①-b 컴파일 → ③작업본 → ⑤캡처 → ⑥픽셀 게이트까지 한 번에 가요.
🔴 **재렌더는 0원**이에요(브라우저 스크린샷). 그러니 마음껏 다시 구워요.

👤 **PNG 를 눈으로 봐요.** 픽셀 게이트가 통과해도 글자 잘림·줄바꿈 사고·없는 글자
얼룩은 안 잡혀요 — 파일럿에서 셋 다 났어요.

## Phase 6 — 게이트 ① 사람 승인 + 워딩 왕복

```bash
python3 scripts/edit-brief.py --export output/drafts/{슬러그}
./scripts/watch-brief.sh output/drafts/{슬러그}     # 저장할 때마다 자동 반영
```
🔴 **사용자가 쓴 워딩이 규격이에요.** 게이트가 사용자 원고를 반려하면 틀린 건 게이트예요.

## Phase 7 — 캡션 · 게이트 ② · 발행

```bash
python3 scripts/next-slot.py --kind brief      # 일요일·수요일 20:00
./scripts/publish-buffer.sh output/drafts/{슬러그}
```
🔴 **Buffer 적재가 곧 승인이에요**([ADR-0186](../../../docs/decisions/0186-buffer-upload-is-the-approval.md)).
올리면 그 뒤는 한 몸 — 보관함 복사 → push → PR → 머지(`branch-finish.sh --merge-content`).

---

## 삽질 방지 (실측으로 생긴 것)

### ① 후킹이 센 수치일수록 1차를 확인해요
제일 잘 퍼지는 숫자가 제일 출처가 흐려요. 집계 블로그는 서로를 인용해서
**여러 곳에 나온다는 게 확인이 아니에요.**

### ② 「그러니 아이에게도」로 건너뛰지 않아요
근거(어른·중고등) → 착지(4~8세) 사이에 **논리가 있어야** 해요. 없으면 형식은 통과하고
심판 ②에서 죽어요. 다리를 못 놓겠으면 **그 근거가 이 편에 안 맞는 거예요.**

### ③ 시각 요소는 한 편에 둘까지
장마다 그림이 있으면 「그림이 있는 장」의 무게가 사라져요. 그리고 **원문 실물과 인용
블록을 한 장에 같이 두지 않아요** — 실물이 그 문장을 이미 보여줘요(파일럿 1판 실수).

### ④ 새 장 유형을 만들면 **세 곳**을 같이 고쳐요
`cardnews.html`(렌더) · `build-brief.py`(컴파일) · `extract-manuscript.py`(FIELDS).
한 곳만 고치면 조용히 갈려요 — 2026-08-25 에 다섯 편이 원고 게이트에 못 올라갔어요.

### ⑤ 계약을 통과 못 하면 **굽지 않아요**
`build-brief.py` 가 거부해요. 잘못된 입력으로 그럴듯한 출력을 내면 그 뒤 게이트는
전부 «맞는 모양의 틀린 것»을 검사하게 돼요.
