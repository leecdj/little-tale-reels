---
adr: 0230
status: archived
date: 2026-09-03
topic: reel
supersedes:
superseded-by:
archived: 2026-10-06
archived-why: absorbed
lives-in: scripts/scene-prompt.py (CHILD_NAMES · meta.kidCast)
---

# ADR-0230: 둘째 아이는 어른이 아니다

## Context

형제 편(「동생한테 양보해」)의 그림 프롬프트가 `check-prompts` **P8** 에 걸렸다:

```
P8 컷1 끝 그림 — 장면에 어른이 없는데 프롬프트가 «어른은 앞쪽 조각으로»를 허가한다.
P8 컷4 끝 그림 — 같음
```

두 컷의 출연진은 `["밀리", "동생"]` — **어른이 한 명도 없다.** 그런데 프롬프트는
「An adult in this scene appears as a FOREGROUND FRAGMENT — a shoulder, an upper arm,
a hand or a knee entering from the frame edge」를 지시하고 있었다.

원인은 `scene-prompt.py` 의 한 줄이었다:

```python
_adults = [w for w in _here if w != "밀리"]
```

**«밀리가 아니면 어른»이다.** 그래서 세 살짜리 동생이 어른으로 분류됐고, FRAME 이
그 아이를 «화면 끝에 잘린 어깨»로 그리라고 시켰다.

🔴 **이건 형제 편만의 문제가 아니었다.** 등록 캐스트에 이미 **토리**(7세, 밀리 친구)가
있다 — 토리가 나오는 컷은 전부 같은 지시를 받아 왔다. 새 편이 그 자리를 밟아서 드러난
것이지, 새로 생긴 결함이 아니다.

🔴 **P8 이 굽기 직전에 잡았다.** 이 게이트가 없었으면 그림 두 장을 버렸다
(2026-08-31 · ADR-0145 가 「부부싸움 편 시작 그림 7장 중 5장에 유령 어른」을 보고 세운
게이트다). 같은 게이트가 반대 방향의 결함 — **있어야 할 아이를 어른으로 오인하는 것** —
까지 잡은 셈이다.

## Decision

**1. 등록 캐스트의 «아이»를 표로 둔다.**
`CHILD_NAMES = ("밀리", "토리")`. 정본은 `brand/assets/character/README.md` 다
(밀리 6세 · 토리 7세). 나머지 등록 캐스트(엄마·아빠·선생님·오냐)는 어른이다.

**2. 편에만 나오는 아이는 `meta.kidCast` 로 선언한다.**
`meta.propCast`(편 단위 배역)와 같은 결이다. 형제 편은 `"kidCast": ["동생"]` 을 든다.

```python
_kids = set(CHILD_NAMES) | {str(x).strip() for x in (meta.get("kidCast") or [])}
_adults = [w for w in _here if w not in _kids]
```

**3. 아이만 있는 컷의 문구를 «이름을 세어» 쓴다.**
예전엔 `MILLI IS THE ONLY PERSON IN THIS PICTURE` 로 **하드코딩**돼 있었다. 아이가 둘인
컷에 그대로 쓰면 프롬프트가 제 장면과 싸운다 — 동생을 그리라면서 「밀리 말고 아무도
없다」고 한다. 이제 명단을 그대로 박는다:

```
🔴 THE ONLY PEOPLE IN THIS PICTURE ARE Milli and her LITTLE BROTHER — and NOBODY ELSE.
   No adult: no hand, arm, shoulder, knee or lap belonging to a grown-up, …
```

「Every hand we see is HERS」 꼬리는 **혼자일 때만** 붙인다.

## 왜 이 모양인가

🔴 **판정을 «이름 하나»로 하던 자리를 «부류»로 바꿨다.** 「밀리가 아니면 어른」은 캐스트가
한 명이던 시절에 맞는 말이었고, 그 뒤로 캐스트가 여섯이 됐는데 이 줄만 그대로였다.
CLAUDE.md §9 가 부르는 «안 터지고 조용히 틀리는» 자리다 — 프롬프트는 잘 나왔고,
그림도 나왔고, 틀린 건 **그림 안의 아이가 어른처럼 잘려 있다**는 것뿐이다.

## 남는 것

- 🔺 **동생은 3D 참조 시트가 없다.** `EN` 표에 이름만 넣었고(「her LITTLE BROTHER」),
  외형은 `meta.props` 서술로만 선다. 시트를 만들면 `CHILD_NAMES` 로 올린다 —
  ADR-0050 §만드는 법 3단계.
- 🔺 `meta.kidCast` 는 계약이 강제하지 않는다. 안 적으면 그 아이는 어른으로 분류되고
  P8 이 잡는다 — 즉 **게이트가 안전망이지 예방은 아니다.** 형제 편이 몇 개 더 쌓이면
  「아이 배역인데 kidCast 에 없다」를 계약에 넣을 자리가 생긴다.
