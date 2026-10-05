# FEED-P1-009 — 엔드카드에 «다음 편»을 시험한다 (R5 가지 · 탐색 슬롯 2편)

> 출처: `docs/audits/2026-09-19-feed-cohesion.md` · **승인 대기** — 감사는 고치지 않았다.

## 🔴 먼저 — 이건 닫힌 결정을 다시 여는 게 아니다

[ADR-0067](../../decisions/_archive/0067-reel-two-bottlenecks-follow-conversion.md) **D2**
(「promise 를 다음 편 구체 예고로」)는
[ADR-0161](../../decisions/_archive/0161-cta-promise-is-an-identity-declaration.md) 이
**제3의 길(정체성 선언)로 닫았다.** 이 패치는 그 결정을 **건드리지 않는다**:

- `cta.promise` 상수 — **그대로.**
- `S16` 토씨 일치(`PROMISE_EXACT_SINCE`) — **그대로.**
- 「정기성을 다시 약속하지 않는다」(ADR-0161 D3) — **그대로.** 아래 문안에 「매일」류 없음.
- `title` R1~R4 순환 — **그대로**(ADR-0161 D4: 두 칸을 같이 바꾸면 무엇이 이겼는지 못 가른다).

**달라진 것 셋** (DOCTRINE §2-8 — 이게 없으면 이 항목은 무효다):

1. [ADR-0439](../../decisions/0439-three-gates-and-whose-side-the-title-takes.md)(2026-09-19)가
   **관문을 셋으로 갈랐다.** ADR-0161 이 고친 병은 *"영상만 보고 계정의 정체성을 알기 어려움"* —
   **①도달·정체성** 쪽이다. 지금 새는 곳은 **③팔로우**이고, ADR-0439 는 ②·③이 서로를
   예측하지 못한다는 것까지 실측했다. **한 칸이 두 관문을 다 지지 못한다**는 사실은
   2026-09-01 에 알 수 없었다.
2. **계정 단위 실측이 처음 생겼다** — `data/insights/_account.json`(2026-09-15 앱 캡처):
   30일 시청자 **N** · 프로필 방문 **N**(0.66%) · 팔로워 N · 비팔로워 97.6%.
3. **심판 셋이 독립적으로 같은 자리를 짚었다**(2026-09-18~19):
   - `output/drafts/2026-09-25-몰라만해/referee-follow.md:50` — *"엔드카드가 약속하는 건 **형식**"*
   - `output/drafts/2026-09-24-잘그렸네/referee-follow.md:45` — *"예고되는 건 «속마음에 자막이 붙는다»(형식)이지 «다음에도 오늘 저녁에 쓸 문장을 준다»(쓸모)가 아니에요"*
   - `output/drafts/2026-09-23-오분만/referee-follow.md:27` — *"공감은 달라지는 것이 아니고, 그 값이 도달 N · 팔로우 N 이었다"*

## 이미 있는 칸 — R5 는 만들 필요가 없다

`docs/REEL-CTA-VARIANTS.md:95-102`:

> | **R5** | 🆕 연재 · 다음 편 (**SC 시트콤 전용** · ADR-0037) | 밀리네 동네는 내일도 이래요 |
>
> 🔴 **R5 만 promise 를 아직 쓴다** — `다음 편: [[예고 한 줄]] — 팔로우하면 이어져요.`
> 형태고, `S16` 이 «다음 편»을 요구한다. 하지만 R5 는 SC 전용이고 SC 는 ADR-0114 로
> 보류 중이라 **지금 어떤 편도 이 가지를 안 탄다.**

기계도 이미 서 있다 — `scripts/check-storyboard.py:4753`:

```python
if "다음 편" not in cta.get("promise", ""):
    err.append("S16 R5 promise 에 «다음 편» 예고가 없다 — 연재형의 정체성 문구다 (REEL-CTA-VARIANTS R5)")
```

**SC 트랙은 2026-09-07 에 보관됐다**([ADR-0348](../../decisions/0348-production-sprint-and-the-system-diet.md)).
그래서 R5 는 **주인 없는 칸**이다. 게시 25편의 CTA 분포: R1 7 · R2 7 · R4 5 · R3 4 · 라벨없음 2 · **R5 0**.

## 제안 — 탐색 슬롯 2편으로 재 본다

[ADR-0114](../../decisions/_archive/0114-reel-system-v2-mindreading-axis-and-cast.md) 의 릴스 배분은
**10편 중 «탐색 실험» 2편**이다(`docs/TOPICS.md:138-142`). 그 두 칸을 이 시험에 쓴다.

| 무엇 | 값 |
|---|---|
| 시험 대상 | `cta.variant: "R5"` — promise = `다음 편: [[<한 줄>]] — 팔로우하면 이어져요.` |
| 표본 | **2편** (감사 리포트 §편성안 #6 · #12 자리) |
| 대조군 | 같은 기간 R1~R4 편 |
| 판정 축 | **③팔/도달 하나.** ②체류는 보지 않는다(ADR-0439 D3 — 대리지표로 쓰지 않는다) |
| 합격선·만료 | `docs/SCORECARD.md` 가 정한다 — **이 패치가 정하지 않는다** |
| 라벨 | `meta.cta.variant` 가 진실이고 수집기가 원장 `cta_variant` 로 나른다(이미 있다) |

**예고 한 줄을 쓸 때** (ADR-0161 D3 을 지킨다):

- ✅ `다음 편: "왜 나만 혼나?" — 팔로우하면 이어져요.`  ← 다음 편의 **장면**
- ❌ `다음 편도 매일 밤 올라와요` ← **정기성 재약속 금지**(ADR-0161 D3)
- ❌ `다음 편: 속마음 극장` ← 형식. 지금 문제 그 자체다

## 기계 — 막고 있는 줄은 하나다

R5 는 **「SC 전용」이 코드에 박혀 있다.** 확인: `scripts/check-storyboard.py:4750-4752`

**Before**

```python
    if cta.get("variant") == "R5":
        if fmt != "SC":
            err.append("S16 R5(연재형)는 SC 시트콤 전용이다 — F1~F3 은 R1~R4 로테이션 (ADR-0037)")
        if "다음 편" not in cta.get("promise", ""):
            err.append("S16 R5 promise 에 «다음 편» 예고가 없다 — 연재형의 정체성 문구다 (REEL-CTA-VARIANTS R5)")
```

**After** — 제약을 **없애는** 게 아니라 «시험 중»이라는 문을 낸다.

```python
    if cta.get("variant") == "R5":
        # 🔴 R5 는 SC 시트콤용으로 태어났는데(ADR-0037) SC 는 2026-09-07 에 보관됐다
        #    (ADR-0348). 그래서 이 가지는 게시 25편에서 **한 번도 안 탔다**.
        #    2026-09-19 피드 조화 감사(FEED-P1-009)가 탐색 슬롯 2편(ADR-0114)으로
        #    이 가지를 ③팔/도달에 대해 재 보자고 제안했다. 표본이 설 때까지
        #    `meta.experiment: "R5-next-episode"` 를 명시한 편만 열어 둔다 —
        #    열어 두는 게 아니라 **세는** 것이다. 판정은 docs/SCORECARD.md 가 한다.
        _r5_trial = str((meta or {}).get("experiment") or "") == "R5-next-episode"
        if fmt != "SC" and not _r5_trial:
            err.append("S16 R5(연재형)는 SC 시트콤 전용이다 — F1~F3 은 R1~R4 로테이션 "
                       "(ADR-0037). 탐색 시험이면 meta.experiment 를 "
                       "'R5-next-episode' 로 명시한다 (FEED-P1-009)")
        if "다음 편" not in cta.get("promise", ""):
            err.append("S16 R5 promise 에 «다음 편» 예고가 없다 — 연재형의 정체성 문구다 (REEL-CTA-VARIANTS R5)")
        if _r5_trial and any(w in cta.get("promise", "") for w in ("매일", "하루 한")):
            err.append("S16 R5 시험 promise 에 정기성 재약속이 들어갔다 — ADR-0161 D3 가 폐기한 것이다")
```

🔴 **`meta.experiment` 를 요구하는 이유**: 문을 그냥 열면 «어쩌다 R5 를 쓴 편»과
«재려고 R5 를 쓴 편»이 섞여 표본이 안 선다. 라벨이 있어야 `rank-performance.py` 가 가른다
(*"판정의 전제는 측정이 아니라 라벨링이다"* — `docs/SCORECARD.md` · ADR-0439).

**시험**: `scripts/check-storyboard.test.sh` 에 3건 —
①F1 + R5 + experiment 없음 → 반려 ②F1 + R5 + experiment 있음 → 통과
③F1 + R5 + experiment + promise 에 「매일」 → 반려.
🔴 **규칙 번호를 새로 심지 않는다** — S16 안의 갈래다(`./scripts/rule-claim.sh` 불필요).

🔴 `.frame.c.series .promise` 는 `white-space:nowrap` 이라 **안 접힌다**
(`REEL-CTA-VARIANTS.md:20`). 실측 상한을 넘기면 1080 프레임 밖으로 나간다 —
`check-render.py` 가 잡지만, **예고 한 줄을 짧게** 쓰는 게 먼저다.

## 그리고 — 이 칸이 아닐 수도 있다

심판 하나는 CTA 가 아니라 **본문**을 짚었다(잘그렸네 `referee-follow.md:45`):
*"화면에 「이런 자리가 또 있어요」에 해당하는 줄이 **한 줄도 없어요.**"*
그렇다면 지렛대는 엔드카드가 아니라 **마지막 장면 컷의 자막**이다.
R5 시험 2편 중 **한 편은 CTA 로, 한 편은 본문 마지막 컷으로** 가르면 둘을 같이 잰다.
🔴 단 그러면 표본이 각 1편이라 **판정은 못 한다** — 다음 회차로 넘긴다.
어느 쪽으로 갈지는 사람이 정한다.

## 이 변경이 건드리는 다른 규칙

- [ADR-0161](../../decisions/_archive/0161-cta-promise-is-an-identity-declaration.md) — **뒤집지 않는다.** R1~R4 편의 promise 상수·S16 토씨 일치는 그대로.
- [ADR-0037](../../decisions/) R5 신설 · [ADR-0348](../../decisions/0348-production-sprint-and-the-system-diet.md) SC 보관 — R5 의 «주인»을 옮기는 것이라 둘 다 살아 있다.
- [ADR-0114](../../decisions/_archive/0114-reel-system-v2-mindreading-axis-and-cast.md) 탐색 슬롯 2/10 — **그 칸을 쓰는 것**이다.
- [ADR-0439](../../decisions/0439-three-gates-and-whose-side-the-title-takes.md) D3 — 판정 축은 ③만. 체류로 갈음하지 않는다.
- 절대룰 3 — CTA 최대 2개. R5 는 promise + follow 둘이라 안쪽이다.
- `docs/SCORECARD.md` — 합격선·표본·만료의 유일한 권위. 이 패치는 표본만 제안한다.
