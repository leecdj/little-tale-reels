---
adr: 0209
status: superseded
date: 2026-09-03
topic: reel
supersedes:
superseded-by: 0273 (§화풍 목록 조항만 — clay 폐기는 그대로 산다)
archived-why: superseded
archived: 2026-10-02
---

# ADR-0209: 클레이 화풍은 열리기 전에 폐기한다

> [ADR-0118](0118-four-styles-soft-flat.md)의 **부분 개정**이다 — 갈음이 아니다.
> 0118 이 세운 소프트 플랫(`flat`)·그림책(`paint`)과 2d 은퇴는 그대로 살아 있고,
> 여기서 죽는 것은 **클레이 한 종**뿐이다. 그래서 frontmatter `supersedes:` 는 비운다.

## Context

사용자: **「clay화풍은 아예 없애자 안할꺼야」** (2026-09-03).

[ADR-0118](0118-four-styles-soft-flat.md)이 화풍을 4종(`flat`·`3d`·`paint`·`clay`)으로
넓히면서 클레이를 신설했다. 그런데 **한 편도 안 나갔다.** 그 사이 clay 가 만든 것은
비용과 마찰뿐이었다:

- `brand/assets/style-anchors/clay.png` 가 없어서 [ADR-0120](../0120-image-anchors-and-two-strike-cap.md)
  의 2중 앵커 중 하나가 빈 채로 굽게 된다 — 「앵커 없이 태운 실패는 모델 실패가 아니라
  시스템 실패다」에 정면으로 걸린다.
- CTA 은행에 `R{n}-clay.png` 가 한 장도 없다.
- 2026-09-02 에 두 세션이 각각 룰렛에서 clay 를 뽑았고 **둘 다 다른 화풍으로 돌렸다.**
  한쪽은 눈으로 알아채서, 다른 한쪽은 게이트에 올려서. 아무도 안 여는 화풍이
  룰렛에 남아 있으면 **매번 같은 판정을 다시 한다.**

## Decision

**룰렛에서 빼는 게 아니라 사전에서 지운다.**

| 어디 | 무엇 |
|---|---|
| `scripts/pick-cast.py` `CASTS` | `("flat","3d","paint")` — clay 제거 |
| `scripts/check-storyboard.py` `CASTS` | 같이 제거 → `S70` 이 `cast:"clay"` 를 **반려**한다 |
| `scripts/scene-prompt.py` | `STYLE` 사전의 clay 항 · `STYLE_ANCHOR_CLAY` 블록 · 분기 삭제 |
| `scripts/clip-prompt.py` | `STYLE_LOCK` 사전의 clay 항 삭제 |
| `docs/DESIGN-STANDARD.md` §6 | clay 행을 폐기 표시로 |

🔴 **`2d` 와 다르게 처리한다.** 2d 는 룰렛에서만 빼고 프롬프트를 남겼다 — **재고가 있어서**
다시 렌더할 편이 있기 때문이다(깜깜한방·미워·거짓말 …). clay 는 재고가 **0편**이라
남겨 둘 이유가 없고, 남기면 도달 불능 코드가 된다.

🔴 **소급 면제 조항이 없다.** 면제할 재고가 없기 때문이다 — 이 규칙은 날짜를 안 본다.

## Consequences

- `2026-09-02-자라고하면` 이 clay 로 잡혀 있었다. 폐기 후 룰렛은 `paint` 를 주는데 그건
  같은 날 ②편이 쓰므로 **`flat`** 으로 잡았다 — flat 은 화풍 정본이 이미 있어 앵커가
  빈 채 굽는 위험이 같이 사라졌다.
- **살아 있는 화풍 셋(flat·3d·paint)은 전부 앵커가 있다.** 그래서
  `plan-clips.py --predict` 의 「화풍 정본이 없다」 경고([ADR-0203](../0203-estimates-are-image-plus-clip-and-stills-are-structural.md))는
  이제 **앞으로 새로 여는 화풍에서만** 뜬다. 그 시험(`plan-clips.test.sh`)의 픽스처를
  실재하지 않는 이름(`newstyle`)으로 바꿨다 — 폐기된 화풍으로 시험을 세워 두면 다음
  사람이 clay 가 살아 있다고 읽는다.
- 화풍을 다시 넷으로 늘리려면 **먼저 앵커와 CTA 은행을 채우고** ADR 로 되살린다.
  순서가 반대였던 것이 이 ADR 의 교훈이다.
