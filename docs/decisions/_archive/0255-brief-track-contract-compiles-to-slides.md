---
adr: 0255
status: archived
date: 2026-09-03
topic: harness
supersedes:
superseded-by:
archived: 2026-10-06
archived-why: incident
lives-in: docs/decisions/0348-production-sprint-and-the-system-diet.md
---

# ADR-0255: 브리프는 «사람이 쓰는 계약»과 «렌더 입력»을 가른다 — brief.json → slides.json

## Context

2026-09-03 에 카드뉴스를 두 트랙으로 갈랐다. 새 트랙(**브리프** — AI 시대 교육)은
근거를 파는 지면이라, 장마다 **어느 근거에서 나왔는지**가 붙어야 한다.

그런데 `slides.json` 은 렌더러가 읽는 입력이고 근거 id 를 담을 자리가 없다. 하나로 두면
둘 중 하나가 진다 — 근거를 못 달거나, 렌더러가 근거를 알아야 하거나. `build-note-slides.py`
가 2026-08-25 에 같은 이유로 생겼다(그때 이유가 「두 판이 갈렸다」였다).

## Decision

### D1. 두 파일로 가른다

| 파일 | 누가 쓰나 | 무엇이 있나 |
|---|---|---|
| `brief.json` | **사람** | 장 유형이 뜻으로(`cover`·`alarm`·`paper`·`beats`·`bridge`·`today`·`tool`·`cta`) · 근거 `fact` id |
| `slides.json` | **`build-brief.py`** | 렌더러 스키마 — 자리(`pg`)·배경은 컴파일러가 채운다 |

🔴 그래서 렌더·픽셀 게이트·캡션·R2·버퍼를 **한 줄도 안 고친다.** 브리프는 기존 렌더
경로에 그대로 얹힌다.

### D2. 계약을 통과 못 하면 **굽지 않는다**

`build-brief.py` 는 `check-brief.py` 를 먼저 돌리고, 실패하면 컴파일을 멈춘다.
잘못된 입력으로 그럴듯한 출력을 내면 **그 뒤 게이트가 전부 «맞는 모양의 틀린 것»을
검사하게 된다.**

### D3. 계약 규칙은 `E` 접두어다 (E1~E17)

`check-brief.py` 가 본다. 필수 칸(E1) · 장 수 8~10(E2 — 인스타 캐러셀 10칸) ·
첫 장 cover / 끝 장 cta(E3) · 불안 ≤2(E4) · 다리 1 + 오늘 1 + 근거 ≥2(E5) ·
수치·기관명은 `fact` id 를 달아야 한다(E6) · id 실재·tier·만료(E7) · 착지 3장에 공포
어휘 금지(E8) · 오늘 한 문장은 따옴표 8~40자(E9) · 도구 장은 `edtech.jsonl` 행 참조(E10) ·
어투·가격·제품(E11) · 훅 유형 3연속 금지(E12) · 영상 도구 장이면 9장 상한(E13) ·
근거 실물은 `rights` 를 단다(E14) · 문장 길이(E15) · 강조는 마크업으로(E16) ·
장마다 시각 요소 ≥1(E17).

### D4. 근거는 **id 가 붙은 표**에서만 온다

`docs/EXTERNAL-FACTS.md` 에 id 표(F-0001…)를 새로 열었다. **옛 행은 소급하지 않는다** —
릴스 트랙은 그 문서를 계속 문장으로 읽고, 브리프만 id 행을 읽는다.
`index-facts.py` 가 `data/facts-index.json` 으로 파생한다.

## Consequences

- 사람은 뜻으로 쓰고(`t: "bridge"`), 기계가 자리를 채운다 — 쪽번호를 손으로 안 센다.
- 🔴 중간 산출물이 하나 늘었다(`slides.json` 이 이제 **파생물**이다). `slides.json` 을
  직접 고치면 다음 컴파일에 지워진다 — 고치는 자리는 `brief.json` 이다.
- 🔴 컴파일러가 «모르는 장 유형»을 만나면 죽는다(`SystemExit`). 그건 `check-brief.py` 가
  먼저 잡았어야 하는 것이라, 죽는 자리가 곧 «검사기에 구멍이 있다»는 신호다.
