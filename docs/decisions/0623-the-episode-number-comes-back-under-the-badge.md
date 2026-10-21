---
adr: 0623
status: accepted
date: 2026-10-05
topic: reel
supersedes:
superseded-by: 0726
---

# ADR-0623: 회차 번호가 배지 아래로 돌아온다

## Context

### 사장님 지시 (2026-10-05)
> 「**속마음 동화 하단에 ep. 숫자가 있어야 한다 (앞으로도 항상 있어야 한다)**」

### 뺐던 자리
[ADR-0607](0607-the-hook-box-replaces-the-signboard.md) 이 훅 박스 v2 를 열면서 배지를
「속마음 동화」 **한 줄**로 줄였다 — 회차 번호 없음. 근거는 「띠가 생겨 위가 빽빽해졌으니
배지는 간판 하나로」였다. 기계는 CSS 한 줄이다:
`.frame.s.v2 .bug .bugrow{display:none}` — `.bugrow` 안에 `.ep` 가 들어 있었다.

🔺 **캡션의 `[EP.NN]` 과는 다른 칸이다.** [ADR-0610](0610-the-caption-drops-the-episode-number.md)
이 걷은 것은 **캡션 첫 줄의 번호**이고 그 결정은 그대로 산다. 이 ADR 은 **화면 배지**다.

## Decision

v2 배지는 **두 줄**이다 — 「속마음 동화」 아래에 **회차**.

- `.frame.s.v2 .bug .bugrow{display:block}` · `.ep{font-size:4.4cqw}` (간판 6.8cqw 보다 작게).
- **`.chan`(채널명)은 계속 숨긴다** — 되돌린 것은 회차뿐이다.
- 값은 `meta.ep` 다. 템플릿은 이미 그 줄을 그리고 있었고 CSS 만 숨기고 있었다.

🔴 **「앞으로도 항상」이므로 편마다 켜는 칸을 두지 않았다.** CSS 한 곳이라 `layout:
"hookbox-v2"` 인 모든 편에 자동으로 선다 — 새 편이 켜는 걸 잊을 자리가 없다
([ADR-0575](0575-an-empty-field-must-not-mean-the-old-design.md) 의 「빈 칸은 옛 설계가 된다」).

## Consequences

**좋아지는 것**
- 그리드에서 편이 몇 번째인지 보인다. 연재물로 읽힌다.

**나빠지는 것 / 지켜볼 것**
- 🔺 배지가 한 줄 자랐다. 띠 아래 2cqw 에서 시작하므로 **영상 위쪽 여유를 그만큼 먹는다** —
  정수리 규격(`scene-prompt` v2 29% · `check-render` R11-13)은 **띠 아랫변(490)** 기준이라
  안 바뀐다. 배지가 머리를 덮는지는 사람이 완성본에서 본다.
- 🔺 **재고 편(v1 코너 간판)은 한 픽셀도 안 바뀐다** — 고친 선택자가 `.frame.s.v2` 뿐이다.
