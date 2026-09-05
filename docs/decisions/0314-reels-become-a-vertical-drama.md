---
adr: 0314
status: proposed
date: 2026-09-05
topic: reel
supersedes:
superseded-by:
---

# ADR-0314: 릴스를 «세로 드라마»로 만든다 — 제목 띠를 걷고 좌상단 간판만 남긴다

> 🔴 **status: proposed** — 사용자 승인 전이다. 다른 세션은 이 문서를 근거로 렌더 템플릿을
> 고치지 마라. 승인되면 `accepted` 로 바꾸고 그때 배선한다.

## Context

사용자 지시 (2026-09-05 11:21):

> «난 좀 드라마처럼 plot이 있고 자극성이 있으며 시트콤같이 진짜 K-drama 자극 시나리오처럼,
> 그 스킬을 적용해서 구조적으로 … 스토리텔링 시나리오 작성 기법을 리서치해서 이걸 기획
> 대본 뽑고 스토리보드까지 해서 영화같이 만들자. 소리 효과음도 넣을 거야. **상단에 제목도
> 없애자.** … 풀스크린으로 드라마를 즐기게 **상단 왼쪽에 드라마 제목만** 있게 하고 실제 TV
> 드라마처럼. 그리고 끝나고 나면 **CTA는 에필로그**가 있는 거야.»

그리고 (11:2x): «내리자 이거 룰 자체가 필요없어» — 제목 띠가 없어지면 `R11-13`(띠가 정수리를
깎나)의 근거도 같이 사라진다는 지적.

### 리서치 — 세로 드라마는 «즉흥»이 아니라 «공학»이다

| 무엇 | 출처 |
|---|---|
| **4비트 골격 — Hook / Friction / Spike / Button.** 타임스탬프 뼈대를 **먼저** 짜고 대사를 나중에 얹는다 | [InkTip — Writing for Vertical Video Scripts](https://www.inktip.com/articles/writing-for-vertical-video-scripts) |
| **첫 3초가 셋을 답해야 한다** — 여긴 어떤 세계인가 · 왜 지금 중요한가 · 무슨 그림인가 | [Character App — What Is a Vertical Drama](https://www.character.app/blog/what-is-a-vertical-drama) |
| 🔴 **Button 은 «답»이 아니라 «질문»에서 끊는다.** 그 미해결 비트가 **상품의 본체**다 | [Real Reel — Writing Vertical Drama](https://www.real-reel.com/vertical-drama-script-guide-film-tv-creators/) |
| **ReelShort 실측 — 60초 편에서 프리즈프레임이 55~58초에 오면 리텐션이 튄다.** 작가가 «페이지»가 아니라 «초»로 쓴다 | [Influencers Time — Vertical Serial Cliffhanger Format](https://www.influencers-time.com/vertical-serial-cliffhanger-format-turns-ugc-into-brand-dram/) |
| **막장은 설계물이다** — *"rigorously engineered, structured to hook, escalate and reward attention"* | [Rolling Stone India — Makjang K-Dramas](https://rollingstoneindia.com/makjang-k-dramas-why-do-we-love-them/) |
| **오디오 훅이 시각보다 먼저 붙잡는다.** 첫 1초의 소리 스파이크가 시각 변화만으로는 못 만드는 주의를 만든다. 라이저 1~2초 → **임팩트 히트를 시각 반전의 정확한 순간에** | [MyInstantPlay — Transition SFX & Video Hooks](https://myinstantplay.com/blog/transition-sound-effects-and-video-hooks-complete-guide) · [Garage Productions — Sound Design for Vertical Video](https://www.garageproductions.in/sound-design-for-vertical-video-audio-strategy-music-selection-for-mobile-first-storytelling/) |

## Decision (제안)

### A. 화면 — 제목 띠를 걷는다

| | 지금 | 바뀌면 |
|---|---|---|
| 상단 제목 띠 | 편 내내 화면 위를 덮는다 | **없앤다.** 풀스크린 |
| 제목 | 그 띠 안 | **좌상단 워터마크** — 작게·반투명·편 내내 고정. 실제 TV 드라마의 채널 로고 자리 |
| 커버(훅 썸네일) | 0.4초 정지 | 그대로 두되 🔴 **제목을 음성으로 읽는다**(예고편 나레이션) |

🔴 **딸려 오는 것 — 다른 세션 소관**: `R11-13`(제목 띠가 정수리를 깎나)의 근거가 사라진다.
**규칙을 지우자는 게 아니다** — 좌상단 워터마크도 그 자리를 조금 먹고, 「정수리가 화면 위에
붙지 않는다」는 구도 규칙으로는 여전히 쓸모가 있다. 다만 **자동 내리기(band-shift)** 는
근거가 없어지므로 그 세션과 같이 판정한다(2026-09-05 통보 완료).

### B. 서사 — 4비트로 짜고 초로 쓴다

```
Hook     0~3초   사건 한가운데서 연다 (in medias res) — 셋을 답한다: 어떤 세계 · 왜 지금 · 무슨 그림
Friction         갈등이 조여든다. 여기가 엔진룸이다
Spike            반전 한 방 — 아이의 한 마디가 부모의 세계를 뒤집는다
Button   마지막   🔴 답이 아니라 «질문»에서 끊는다
Epilogue         드라마가 끝난 뒤 붙는 «속얘기» 한 장면 = CTA
```

🔴 **대사보다 타임스탬프를 먼저 짠다.** 지금 파이프라인은 반대다(대사 → 음성 → 초).
`storyboard.json` 에 `meta.beats` 를 두어 컷마다 어느 비트인지 적고, `check-storyboard` 가
네 비트가 다 있는지 본다.

### C. 🔴 자극의 경계 — 구조는 가져오고 소재는 안 가져온다

막장의 장치(출생의 비밀·불륜·복수·폭력)는 **우리 판에 못 쓴다**:
절대룰 6(부모 대상) · North Star · POSITIONING(「부모를 편 가르면 댓글이 토론이 아니라
싸움이 된다」). 절대룰 4 가 이미 이 자리를 정해 뒀다 — **먹힌 구조는 이식하고 산출물은
복제하지 않는다.**

**우리 판의 «자극»은 이것이다:**

> 부모가 확신하고 있던 것이, **아이의 한 마디로** 그 자리에서 무너진다.

그게 우리의 makjang 이고, 실측 1위 편(`친구가안놀아준대` N)이 이미 그 문형이다
(REEL-GRAMMAR §2 속마음 번역). 새 것이 아니라 **있던 것을 초 단위로 조이는 것**이다.

### D. 소리 — 세 자리에만 넣는다

| 자리 | 무엇 | 은행 |
|---|---|---|
| 훅 0.5초 | **임팩트 히트** — 시각보다 먼저 붙잡는다 | 새로 굽는다(`gen-foley.py`) |
| Spike 직전 1~2초 | **라이저** | 새로 굽는다 |
| 컷 경계 | 전환음 | `sfx-tick.wav` (지금 기본) |

🔴 **임팩트 히트는 시각 반전의 «정확한» 순간에 떨어진다** — 초가 어긋나면 없느니만 못하다.
음악은 종전대로 CapCut 에서 사용자가 붙인다(ADR-0016).

## 🔴 결정이 필요한 것 — 지금 두 편을 갈아엎나

| | 지금 만드는 두 편 | 다음 편부터 |
|---|---|---|
| **A. 화면 규격** (띠 폐지 · 워터마크 · SFX · 에필로그) | ✅ **지금 적용 가능** — 대본을 안 건드린다 | ✅ |
| **B. 서사 문법** (4비트 · 초 단위 · 자극 구조) | 🔴 **적용하려면 사용자 원고를 버려야 한다** | ✅ |

**제안: 화면 규격은 두 편에 지금 넣고, 서사 문법은 다음 편부터.**

근거 셋 —
① 두 편의 대본은 **사용자가 직접 쓴 것**이고 오늘 게이트 ①-A·①-B 를 통과했다. 4비트를
   얹으려면 그 원고를 다시 써야 하는데, 그건 오늘 세 번 반복한 «내가 사용자 원고를 뭉개는»
   그 자리다.
② 두 편의 소재가 **조용한 부모 독백**이다. 자극 구조와 소재가 안 맞는다 — 억지로 얹으면
   자극도 안 되고 원고도 죽는다.
③ 🔴 **한 편을 반쯤 개조하면 무엇이 효과인지 못 가른다.** 새 문법은 **처음부터 그 문법으로
   짠 편**에서 시험해야 판정이 선다(SCORECARD 규율).

## Consequences

**쉬워지는 것**
- 화면이 풀스크린이 되어 그림이 온전히 보인다. 정수리 싸움이 크게 줄어든다.
- 좌상단 간판이 편을 가로질러 **시리즈감**을 만든다 — 팔로우 이유가 하나 는다.
- 서사가 초 단위로 설계되면 완주율(1순위 신호)을 직접 겨눌 수 있다.

**어려워지는 것**
- 🔴 **커버(그리드 썸네일)에서 제목이 사라진다.** 지금은 띠가 제목을 지고 있어서, 피드
  그리드에서 «무슨 편인지»를 그림 하나로 말해야 한다. 커버 규격을 따로 정해야 한다.
- 제목을 음성으로 읽으면 **무음 시청자에게 제목이 없다.** 인스타는 기본 무음이다 —
  좌상단 워터마크가 그 구멍을 다 못 메운다. **이건 미결이다.**
- SFX 타이밍이 초에 걸리므로 **음성 재굽기마다 다시 맞춰야 한다**(`fit-to-voice` 뒤).
- 4비트는 컷 수를 늘린다 → 그림·클립값이 는다.

## Alternatives

- **제목 띠를 유지하고 서사만 바꾼다** — 사용자 지시에 어긋난다. 다만 위 «어려워지는 것»
  둘(그리드 썸네일 · 무음 제목)이 실측으로 아프면 이 안으로 되돌아온다.
- **두 편을 통째로 다시 쓴다** — 기각(위 근거 셋).
- **막장 소재를 그대로 쓴다** — 기각. 절대룰 4·6 과 POSITIONING 이 막는다.
