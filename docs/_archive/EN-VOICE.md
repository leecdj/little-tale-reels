# 영문 어투 규격 — 해요체가 비운 자리를 이 문서가 맡는다

> **성격:** 영문 계정(`meta.lang="en"`)의 **대본·자막·캡션·CTA 어투의 유일한 권위**.
> 카드뉴스·릴스 공통이다.
> **왜 있나:** 절대룰 1 은 「해요체 하나로. 합니다체 금지」다. 영어에는 **그 축이 없다** —
> 종결어미로 갈리는 높임이 없으니 그 규칙은 영문 편에서 걸 데가 없다. 규칙이 비면 어투가
> «없어지는» 게 아니라 **편마다 흔들린다**: 한 편은 안내문, 다음 편은 광고, 그다음 편은 논문이 된다.
> 한 계정으로 안 읽히는 건 화풍이 갈릴 때와 똑같다.
> **기계 강제분:** `scripts/_locale_en.py` — `style_violations()` 와 그 재료
> (`_forbidden_openers` · `_forbidden_phrases` · `_uncontracted`).
> 🔴 **금지 패턴의 «값»은 그 파일에만 산다.** 이 문서는 «왜»를 지고 값을 다시 정의하지 않는다.
> 아래 예문은 그 패턴을 보여 주는 것이지 목록이 아니다 — 사본을 두면 둘이 갈리고,
> 갈려도 안 터진다(CLAUDE.md §9 ③). 대조는 `scripts/check-comment.test.sh` 가 기계로 본다.
> **적용 범위:** 영문 편만. 한국어 편은 절대룰 1 이 그대로다.

---

## 어디가 무엇을 보나 — 문서와 기계의 분담

| 무엇 | 어디가 판정하나 |
|------|----------------|
| 어투 위반 (금지 오프너 · 훈계형 · 축약 안 함) | `_locale_en.style_violations()` — **자막·CTA** 는 `check-storyboard.py`(S14), **캡션·첫 댓글** 은 `check-comment.py` |
| 한 줄이 화면에 들어가는가 | `_locale_en.CAP_WIDTH_MAX` (Quicksand 400 · 1080px 픽셀 실측) |
| 캡션 이모지 수 · 독자 호명 · 해시태그 | `_locale_en.EMOJI_RANGE_*` · `READER_ADDRESS` · `HASHTAGS_ALLOWED` → `check-comment.py` |
| 캡션 골격 (고백 → 실토 → 연구 → 질문 → 서명) | 언어와 무관하다 — [`docs/CAPTION-COMMENT.md`](CAPTION-COMMENT.md) 가 그대로 권위다 |
| 대본의 «볼 이유» (통념 꺾기 · 페이오프 · 구체) | 언어와 무관하다 — [`docs/SUBSTANCE.md`](SUBSTANCE.md) |
| 어투가 **말이 되는가** | 사람. 기계는 형태만 잰다 |

🔴 **이 문서를 고칠 때**: 금지 패턴을 하나 더 걸려면 `_locale_en.py` 에 **먼저** 넣고,
여기에는 그 패턴이 들어간 **예문**을 같이 넣는다. 둘 중 하나만 하면 시험이 알려 준다.

---

## E1. 2인칭으로 쓰고, 축약한다 — 이게 1번이다

축약을 안 하면 **한 문장 만에 stiff 해진다.** 영어에서 `It is` · `do not` · `you are` 는
«정확한 말»이 아니라 **«읽어 주는 말»**이다 — 안내문·약관·논문이 그렇게 쓴다.
부모가 밤에 폰으로 보는 피드에서 그 어투는 «나한테 하는 말»로 안 읽힌다.
그리고 3인칭 일반화(`Parents often…`)는 대상을 허공에 둔다. **읽는 사람은 you 다.**

| ❌ 반려 | ✅ 통과 |
|---|---|
| It is not that they are being difficult. | It's not that they're being difficult. |
| You are the safe one, so you get the worst of it. | You're the safe one, so you get the worst of it. |
| She did not lie. She does not have the word yet. | She didn't lie. She doesn't have the word yet. |
| You cannot fix it, and that is fine. | You can't fix it, and that's fine. |
| They will not remember what you said. | They won't remember what you said. |
| Kids do not ask twice because they forgot. | Kids don't ask twice because they forgot. |
| Parents often struggle at bedtime. | You've had that bedtime. |

🔴 축약이 **어울리지 않는 자리가 하나** 있다: 연구 문단이다(E7). 거기서는 문장이
«나»가 아니라 «절차»를 말하므로 축약을 억지로 넣지 않는다 — `Kids who got a real
explanation asked a follow-up.` 처럼 **축약할 자리가 애초에 안 생긴다.**
🔴 «자리가 안 생긴다»지 «안 해도 된다»가 아니다 — 연구 문단에 `do not` 을 쓰면 거기서도 잡힌다.

---

## E2. 자막 한 줄 = 한 문장 · 12단어 이하

한 줄에 두 문장을 넣으면 눈이 두 번 간다. 릴스 자막은 **한 번에 읽히거나 안 읽히거나**다.
12단어는 «문장»의 상한이다.

❌ 반려 — 한 줄에 세 문장, 19단어:
```
He asked why the moon follows the car, and you said you don't know, and he asked again.
```
✅ 통과 — 문장마다 줄을 바꾼다:
```
He asked why the moon follows the car.
You said you didn't know.
He asked again.
```

🔴 **12단어는 «화면에 들어간다»는 뜻이 아니다.** 실제로 한 줄에 들어가는 폭은
`_locale_en.CAP_WIDTH_MAX` 가 **픽셀로 잰 값**이고, 지금은 그쪽이 훨씬 짜다
(라틴 자면이 한글보다 넓게 퍼지는데 자막 크기가 아직 한국어 기준이다).
**두 상한 중 작은 쪽이 이긴다** — 12단어를 채웠는데 게이트가 반려하면 게이트가 맞다.

---

## E3. 금지 오프너 — 첫 줄을 태우지 않는다

훅은 첫 3초다. 아래 넷은 **정보가 0인 도입**이라 그 3초를 통째로 태운다.
🔴 기계는 **글 맨 앞**에서만 잡는다(자막 줄의 첫 글자 · 캡션의 첫 문장). 가운데로 옮기면
기계는 놓친다 — **놓친 게 통과는 아니다.** 그 자리는 사람이 본다.

| ❌ 반려 | 왜 | ✅ 통과 |
|---|---|---|
| `As a parent,` you know bedtime is hard. | 「부모라면」은 아무도 안 거른다. 거르지 않는 문장은 훅이 아니다 | Bedtime got harder the week she turned five. |
| `In today's world,` kids ask more questions. | 시대 진단으로 여는 건 사설이다. 장면이 없다 | She asked the same question four times tonight. |
| `It's important to` answer their questions. | 훈계의 다른 옷이다(E4). 무엇을 볼지 안 준다 | The fourth why isn't the same question. |
| `Studies show` kids need explanations. | 절차 없이 결론만 옮긴다 — 표본도 방법도 없다. 연구는 E7 형식으로 쓴다 | Researchers logged 3,000 causal questions from preschoolers. |

---

## E4. 훈계하지 않는다 — 명령형 대신 관찰형

`You should…` 는 이 계정이 서 있는 자리를 바꿔 버린다. 우리는 **부모를 가르치는 사람**이
아니라 **아이 말을 통역하는 사람**이다. 훈계는 부모를 «틀린 사람»으로 세우고,
틀린 사람은 저장도 팔로우도 안 한다.

| ❌ 반려 | ✅ 통과 |
|---|---|
| You should explain instead of shutting it down. | Most kids ask again because the answer didn't land. |
| You should stay calm when she melts down. | Kids melt down with the person they feel safest with. |
| Don't dismiss their questions. | A brush-off ends the question. An explanation grows it. |

🔴 관찰형은 «부드러운 훈계»가 아니다. **누가 무엇을 하는지**를 말하고 처방을 안 붙이는 것이다.
처방이 필요하면 아이 쪽에 붙인다 — 부모가 아니라.

---

## E5. 미국 영어 — 철자도 낱말도

계정 타겟은 4~8세 자녀를 둔 **미국** 부모다. 영국 낱말이 하나 섞이면 «어디 계정인지»가
흐려진다(화풍이 한 컷만 갈리는 것과 같다).

| 갈래 | ✅ 쓴다 | ❌ 안 쓴다 |
|---|---|---|
| 기관 | kindergarten · preschool · daycare | reception · nursery · creche |
| 물건 | diaper · pacifier · stroller | nappy · dummy · pushchair |
| 호칭 | mom | mum · mummy |
| 철자 | color · behavior · recognize · favorite | colour · behaviour · recognise · favourite |

---

## E6. 배우 이름 표기 — Millie · Mom · Dad

🔴 **2026-08-31 사용자 확정.** 고정 캐스팅은 브랜드다 — 이름이 편마다 흔들리면
«같은 배우»가 아니게 된다.

| 한국어판 | 영문판 | 안 쓴다 |
|---|---|---|
| 밀리 | **Millie** (소유격 `Millie's`) | Milly · Millie the girl |
| 엄마 | **Mom** | Mum · Mommy · Mother · the mother |
| 아빠 | **Dad** | Daddy · Father · the father |

대본·자막·캡션·이미지 프롬프트가 **전부 같은 표기**를 쓴다. 화면에서 부르는 말이
프롬프트와 다르면 그림 쪽 캐스팅도 같이 흔들린다.

---

## E7. 연구 인용 — 영어로 쓰면 **오히려 세진다**

🔴 이 축은 다른 축과 방향이 반대다. 한국어판은 영어 논문을 옮기면서 표현이 **흐려졌다** —
원문의 `re-ask` 가 「또 물어요」가 되고, `explanatory information` 이 「설명」이 된다.
영문판은 그 손실이 **없다.** 원문 용어를 그대로 쓸 수 있으니 문장이 짧아지고 근거가 세진다.

그러니 영문판에서 연구를 **줄이지 않는다.** 원문 어휘로 되돌린다.

**형식은 하나다:**

```
(Frazier et al., Child Development, 2009)
```

- 저자 → 저널 → 연도. **제 줄에** 놓는다(문장 끝에 매달지 않는다).
- 저자 3인 이상이면 `et al.`, 2인이면 `(Sénéchal & LeFevre, Child Development, 2002)`.
- **편당 하나**다 — 둘을 넣으면 캡션이 논문 요약이 된다
  ([ADR-0093](../decisions/_archive/0093-caption-always-carries-research.md) · A7).
- 원장([`docs/EXTERNAL-FACTS.md`](EXTERNAL-FACTS.md))에 **행이 있는 것만** 쓴다. 없으면 먼저 적는다(절대룰 7).

| ❌ 반려 | ✅ 통과 |
|---|---|
| Studies show kids need explanations. | Researchers logged 3,000 causal questions from preschoolers. |
| Experts say answering questions builds curiosity. | After a real explanation, kids re-asked about 1% of the time. |
| Research has shown that explanations matter. | After a brush-off, they asked the same thing again about 21% of the time. |
| It is well known that children ask a lot. | (Frazier et al., Child Development, 2009) |

---

## E8. 정체성 · CTA · 제품 — 한국판 규칙 그대로

**계정 정체성 두 줄** (🔴 2026-08-31 사용자 확정 · 포지셔닝 → 약속 순서):

```
Turning what's on your kid's mind into stories.
For parents raising little minds.
```

프로필·엔드카드·캡션 서명이 **전부 여기서 파생된다.** 편마다 다시 쓰지 않는다.
🔴 **캡션 서명은 기계가 본다** — 두 줄은 `_locale_en.IDENTITY`·`FOLLOW` 에 살고
`check-comment.py` 가 구분선 «—» 아래에서 찾는다. 한국어 서명을 그대로 달면 반려된다.
🔴 **영문 «팔로우» 한 줄은 아직 확정 전이다**(핸들·링크도 미정). 한국어 A6 자리에는 팔로우
CTA 가 오는데 확정된 영문 두 줄에는 그 문장이 없다 — 지어내지 않는다(절대룰 7). 확정되면
표의 `FOLLOW` 를 그 문장으로 바꾼다.

- **CTA 1순위 = 팔로우.** 제품 링크는 소프트 2순위, 혜택 프레이밍. CTA 최대 2개 (절대룰 3).
- **본문에 제품 광고 금지.** 제품은 맨 끝 CTA 에서만 (절대룰 2).
- **가격·할인 언급 금지** (절대룰 5). 영문 계정도 같다.
- **해시태그 금지** — `_locale_en.HASHTAGS_ALLOWED = False`. 영문 인스타 관행이 다르다는
  말이 있지만 **실측 없이 안 뒤집는다.** 뒤집으려면 근거를 들고 ADR 로 간다.

---

## 아직 안 선 자리 — 기계가 여전히 한국어를 요구한다

여기 적힌 게 «규격 위반»이 아니다. **아직 안 옮긴 자리**다. 모르고 부딪히면 규격이 틀린 줄 안다.

| 자리 | 지금 상태 | 언제 푸나 |
|---|---|---|
| ~~캡션 서명 블록~~ | ✅ **닫혔다** — `IDENTITY`·`FOLLOW` 가 로케일 표로 옮겨져 영문 편은 위 두 줄을 요구한다. 한국어 판정은 바이트 동일 | — |
| 영문 «팔로우» 한 줄 | 🔴 2026-09-01 사용자 확정 — 2줄이 **약속형에서 대상 지목형으로 바뀌었다**(`For parents raising little minds.`). 한국어 정체성의 힘은 «정기성 약속»이었는데(ACCOUNTS.md) 영문은 «누구를 위한 계정인가»로 간다 | 확정됨 — 바꾸려면 표의 `FOLLOW` 한 값 |
| 영문 **카드뉴스** | `check-comment.py` 는 언어를 `storyboard.json` 의 `meta.lang` 에서 읽는다 — 그 파일이 없는 카드뉴스 폴더는 **언제나 ko 로 떨어진다.** 영문 카드뉴스를 검사하려면 지금은 `--lang en` 을 손으로 줘야 한다 | 영문 카드뉴스 파이프라인이 생길 때 (지금은 릴스뿐이라 안 막힌다) |
| 자막 글자 크기 | 라틴 자면이 넓어 한 줄 예산이 짧다 — `CAP_WIDTH_MAX` 가 짜게 잡혀 있다 | 자막 크기 ADR 뒤 폭 재측정 |
| 음성 | `_locale_en.SPEECH_CAL` 이 비어 있어 낭독 시간 계산이 **큰 소리로 죽는다** (절대룰 7 — 안 잰 값을 지어내지 않는다) | 영어 보이스 확정 뒤 실측 |

---

## 맺음 — 이 문서가 반려당하면 이 문서가 틀린 것이다

기계가 통과시킨 카피를 사람이 전수 재작성하면 그건 카피 문제가 아니라 **규격 문제**다
(이 레포가 [ADR-0087](../decisions/_archive/0087-first-comment-abolished-caption-carries-it.md) 자리에서
세 번 배운 것). 반대로 사람이 쓴 원고를 기계가 반려하면 **기계 문제**다.
영문 편이 쌓이면 이 문서의 예문도 실측으로 갈아 끼운다 — 지금 예문은 «설계»지 «실측»이 아니다.
