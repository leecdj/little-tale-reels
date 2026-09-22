# F3-TOPICS — 정보성 릴스 주제 은행

> 신설 **2026-08-17**. `F3`(정보성 리스트) 전용 주제 은행.
> 규격의 권위는 [`REEL-GRAMMAR.md §6 F3`](REEL-GRAMMAR.md)이고, 이 파일은 **무엇을 다룰지**만 정한다.
> 아이 질문 은행([`QUESTIONS.md`](QUESTIONS.md))과 **다른 문서**다 — 저기는 아이의 질문(F1·F2용),
> 여기는 **부모가 배울 것**(F3용)이다.

---

## 🔴 선정 기준 — 브랜드 거리가 아니라 정보성이다 (2026-08-17 사용자 정정)

초판에서 나는 「브랜드 거리」를 1순위로 놓고 `같은 책만 또 읽어달래요` · `결말을 자꾸 바꿔요` ·
`상상 친구가 생겼어요` 를 상위로 추천했다. **사용자가 기각했다:**

> *"꼭 브랜드 거리랑 가까울 필요는 없어. 브랜드 거리 가까운 거 세 개는 이야기가 좀…
> 별로 정보성이 없는 것 같아서."*

맞는 지적이다. 그 셋은 **이야기**지 **정보**가 아니다 — 읽고 나면 흐뭇하지만 부모가
**가져갈 것이 적다.** F3 는 「알려주는」 형식으로 만든 축인데 거기에 감상거리를 넣으면
F1·F2 와 같은 것이 되고, 형식을 셋으로 늘린 이유가 사라진다.

**그래서 기준은 네 축이다. 브랜드 거리는 기준이 아니라 «있으면 좋은 것»이다.**

| 축 | 무엇을 보나 | 낮으면 |
|---|---|---|
| **① 반전 크기** | 부모 예상과 실제가 얼마나 어긋나나 | 아는 걸 다시 듣는다 = 정보 0 |
| **② 항목 확보** | 서로 다른 항목 **4~5개**가 나오나 | 한 문장으로 끝날 걸 늘린 게 된다 |
| **③ 근거 티어** | T1(공공기관·학술)·T2(전문의)가 붙나 | T3 뿐이면 신뢰가 약하다 |
| **④ 수요** | 부모가 실제로 검색·질문하나 | 좋은 정보인데 아무도 안 찾는다 |

> ⚠️ **①과 ②를 같이 봐야 한다.** 반전이 큰데 항목이 하나뿐인 주제가 제일 위험하다 —
> 리스트로 만들면 2~5위가 물타기가 되고, 그게 「분량 채우기」로 읽힌다.

---

## 🔴 골격을 먼저 고른다 — `meta.listKind` (ADR-0021)

주제를 고르면 **바로 다음에** 골격을 정한다: `rank`(순서 실재) · **`list`(나란함 · 기본값)** ·
`step`(절차) · `compare`(대조). 🔴 **없는 서열을 만들지 않는다** — 순위는 근거가 있을 때만이다.

| 편 | 골격 | 왜 |
|---|---|---|
| ~~아이 거짓말 TOP 4 · `rank`~~ → **아이가 거짓말하는 순간 Top 3** | `list` 였어야 한다 | 🔴 **서열 근거가 없었다.** 셋은 아동 거짓말 **분류**(처벌 회피·자기 보호·배려)지 빈도 순서가 아니다 — 그 데이터가 우리한테 없다([`F3-GOLDEN.md`](F3-GOLDEN.md) §4). 게시 실물도 **3항목**이다(4항목은 45초를 넘어 금지) |
| **말 안 듣는 게 아니에요** | **`list`** | 실행기능 넷은 **나란하다**. 1위를 정하면 우리가 만든 서열이다 |

## 주제 은행

**상태:** ⬜ 미제작 · 🔵 제작 중 · ✅ 게시 · ⬛ 보류 · ❓ **확인 필요**

> 🔴 **❓ = Buffer 예약까지는 실물이 확인됐는데 «게시됐는가»는 이 레포에서 못 잰다.**
> 예약 시각은 [`F3-GOLDEN.md`](F3-GOLDEN.md) 머리(8/25 17:00 · 자매편 8/24 17:00)에 있고,
> 게시 여부는 **Buffer 되읽기**로만 확정된다(절대룰 7 — 추측하지 않는다).

| 상태 | 제목 (고정 제목 · 16자 이하) | 부모 예상 → 실제 | ① 반전 | ② 항목 | ③ 근거 | ④ 수요 |
|---|---|---|---|---|---|---|
| ❓ | **아이가 거짓말하는 순간 Top 3** (게시 실물 · 옛 제목 「TOP 4」) | 버릇 나빠졌나 → **남의 머릿속을 상상하게 된 신호** | 큼 | ◎ | **T1** 확보 | 높음 |
| ⬜ | **왜냐고 묻는 이유 4** | 그만 좀 → **답보다 «대화가 이어지는 것»을 원함** | 큼 | ◎ | T1 예상 | 높음 |
| ❓ | **말 안 듣는 게 아니에요** | 반항한다 → **아는 것과 하는 것이 아직 다른 능력** | 큼 | ◎ | **T1 확보** | **최상** |
| ⬜ | **무서운 이야기를 좋아해요** | 왜 저런 걸 → **안전한 자리에서 무서움을 연습** | 큼 | ○ | T2 예상 | 중간 |
| ⬜ | **혼잣말하는 아이 머릿속** | 이상한가 → **소리 내서 자기를 조종하는 중** | **최대** | ◎ | T1 예상 | 낮음 |
| ⬜ | **「몰라」만 반복해요** | 성의가 없네 → **감정에 붙일 이름을 아직 못 찾음** | 중간 | ○ | T2 예상 | 높음 |
| ⬜ | **혼자 노는 시간이 필요해요** | 심심한가 → **머릿속 정리가 일어나는 시간** | 중간 | △ | T2 예상 | 낮음 |
| ⬛ | 같은 책만 또 읽어달래요 | 지겹지도 않나 → 예측이 맞는 걸 확인하는 중 | 중간 | ○ | T2 예상 | 높음 |
| ⬛ | 결말을 자꾸 바꿔요 | 안 듣네 → 이야기를 «만들고» 있는 중 | 작음 | △ | T3 | 낮음 |
| ⬛ | 상상 친구가 생겼어요 | 외로운가 → 혼자서 대화를 연습하는 중 | 중간 | △ | T2 예상 | 중간 |

> 🔴 아래 셋(⬛)이 보류인 이유는 **브랜드 거리가 멀어서가 아니라 그 반대다** —
> 브랜드에는 제일 가까운데 **정보성이 약하다.** 나중에 F1·F2(재현물) 주제로 쓰는 게 맞다.
> 「결말을 바꿔요」는 특히 F2(아이의 논리)에 정확히 맞는다.
>
> 🔴 **「근거 T1 예상」은 확정이 아니다.** 제작에 들어가면 항목마다 실제 출처를 찾아
> [`EXTERNAL-FACTS.md`](EXTERNAL-FACTS.md)에 확인일과 함께 적재한다. 못 찾으면 **항목을 뺀다.**

---

## 확보된 근거 — 아이 거짓말 (1호 · T1)

| 항목 | 사실 | 출처 | 티어 |
|---|---|---|---|
| 시작 시기 | 거짓말은 **약 2.5세**부터 나타나고 취학전기에 나이와 함께 늘어난다 | Talwar & Lee 계열 · [메타분석 Sai et al. 2021, Developmental Science](https://onlinelibrary.wiley.com/doi/abs/10.1111/desc.13096) | T1 |
| 왜 가능해지나 | 거짓말이 성립하려면 **남의 머릿속에 틀린 믿음을 심을 수 있어야** 한다(마음이론 1차) | Talwar & Lee 2008 · [종단 연구 (Frontiers 2021)](https://www.frontiersin.org/journals/psychology/articles/10.3389/fpsyg.2021.766891/full) | T1 |
| 왜 금방 들통나나 | **8세 미만은 첫 부정 이후를 유지하기 어렵다.** 6~8세에 «의미 누출 통제»가 늘어난다 | 같은 종단 연구 | T1 |
| 관여하는 능력 | 억제 통제·작업기억 등 **실행기능**이 함께 관여한다 | [메타분석 Sai et al. 2021](https://onlinelibrary.wiley.com/doi/abs/10.1111/desc.13096) | T1 |
| 🆕 **어떻게 실험했나** | 소리로 **장난감을 맞히는 게임**을 하다가, 실험자가 「책 가지러 간다」며 **1분간 방을 나간다** — 나가며 **책상 위 장난감을 보지 말라**고 한다. 돌아와 넷 중 하나를 읽어 준다(토끼와 거북이 · 양치기 소년 · 피노키오 · **조지 워싱턴과 벚나무**). 읽어 준 **뒤에** 「봤니?」를 물어 사실대로 말하는지 본다 | [APS 보도자료](https://www.psychologicalscience.org/news/releases/moral-tales-with-positive-outcomes-motivate-kids-to-be-honest.html)(**학회 = 이 저널 발행처**) · [ScienceDaily](https://www.sciencedaily.com/releases/2014/06/140618072048.htm) — ✅ **두 곳 직접 열어 문장 대조**(2026-09-21) | T1 |
| 🆕 🔴 **«3배»는 쓸 수 있다** | 원문: *"Children who heard the tale in which the future first president is praised for confessing his transgression were **three times more likely to tell the truth** than their peers who heard other stories."* 🔴 **비교 대상은 «다른 이야기를 들은 또래»** 다 — 「혼내는 것보다 3배」가 아니다 | 위 두 출처 (문장 동일) | T1 |
| 🆕 **대조군이 있었다** | 「토끼와 거북이」는 **정직과 무관한 우화**다 — 피노키오·양치기 소년은 그 대조군보다 **나을 게 없었다**(*"no more effective ... than a fable unrelated to honesty"*) | 위 두 출처 | T1 |
| 🔥 무엇이 먹히나 | **피노키오·양치기 소년은 거짓말을 줄이지 못했다.** 「조지 워싱턴과 체리나무」(정직해서 **칭찬받는** 이야기)만 진실 말하기를 유의미하게 늘렸다. 결말을 부정적으로 바꾸면 효과가 사라졌다 (3~7세 268명) | [Lee, Talwar et al. 2014, Psychological Science](https://journals.sagepub.com/doi/abs/10.1177/0956797614536401) · [U of T 보도](https://www.utoronto.ca/news/moral-story-spare-kids-those-cautionary-tales) | T1 |

### 🆕 「혼내면 거짓말이 주는가」에 직접 답하는 근거 (2026-09-21 확보 · T1)

🔴 **왜 따로 적나** — 위의 Lee 2014 는 「어떤 이야기를 읽어주면 정직해지나」를 시험했지
**「혼내면 거짓말이 주는가」를 시험한 적이 없다.** 그런데 카드 명제는 「아이를 혼내면…」이었다.
사장님이 「저 연구는 거짓말 말하는 책을 읽어준 건데」라고 그 자리를 짚어서 찾았다.

| 항목 | 사실 | 출처 | 티어 |
|---|---|---|---|
| ① 설계 | 「봤니?」를 묻기 **직전에** 한 마디씩 다르게 해 줬다. 2(벌 예고 유/무) × 3(아무 말 없음 / 내적 「네가 뿌듯할 거야」 / 외적 「내가 기쁠 거야」) | [Talwar, Arruda & Yachison 2015, *J. Exp. Child Psychol.* 130, 209–217](https://doi.org/10.1016/j.jecp.2014.09.011) · 4~8세 **372명** · ✅ 전문 PDF 직접 읽음 | T1 |
| ② 벌 예고 문장 | 원문 그대로: *"If you peeked at the toy, you will be in trouble."* | 같은 곳 | T1 |
| ③ 🔥 말 한마디가 갈랐다 | *"Significantly more children lied in the No Appeal conditions (**87.1%** ps < .001) compared with the External Appeal (**46.4%**) and Internal Appeal (**65.9%**) conditions."* | 같은 곳 | T1 |
| ④ 🔥🔥 **벌 예고가 좋은 말을 죽였다** | 「네가 뿌듯할 거야」를 들은 아이 중 거짓말한 비율 — 벌 예고 **없으면 45%**, **있으면 86%** (b=2.14, p=.013). 원문: *"expected punishment only served to **lessen** the effect of appeals to tell the truth."* | 같은 곳 | T1 |
| ⑤ 체벌 환경 | 막대기로 때리기·머리 때리기·꼬집기를 **공개적으로 일상적으로** 하는 학교 vs 타임아웃·꾸짖기를 하는 학교. **거짓말 94% vs 56%**, 체벌 학교 거짓말쟁이의 **69%가 들통 안 나게 둘러댔다.** 3~4세인데 *"behaved as if they were over 6 years of age from a non-punitive environment"* | [Talwar & Lee 2011, *Child Development* 82(6), 1751–1758](https://pmc.ncbi.nlm.nih.gov/articles/PMC3218233/) · 서아프리카 3~4세 **84명** | T1 |

### 🔴 이 근거로 «말하면 안 되는 것»

| 쓰고 싶어지는 말 | 왜 안 되나 |
|---|---|
| 「혼내면 거짓말이 는다」 | 2015 에 **벌 예고의 주효과는 없다.** 있는 것은 **상호작용**이다 — 벌 예고가 «좋은 말»의 효과를 깎았다. 「혼내면 는다」가 아니라 **「혼낸다는 말이 통할 말을 막는다」**로 써야 한다 |
| 「혼내면 거짓말이 3배」 | ④ 의 45%→86% 는 **내적 호소 조건 안에서만**이다. 전체 비교가 아니다 |
| 「벌을 예고하면 «내가 기쁠 거야»도 안 통한다」 | 외적 호소에서는 벌 예고 쪽이 **오히려 낮았다**(35% vs 61%) — 다만 **유의하지 않다**(p=.144). 어느 방향으로도 말하지 않는다 |
| ⑤ 를 「혼내면」에 바로 붙이기 | 🔴 ⑤ 는 **체벌**(막대기·때리기)이다. 한국 부모의 「말로 야단치기」가 아니고, **비교군 학교도 꾸짖기는 했다.** ⑤ 는 「때리면」의 근거이지 「혼내면」의 근거가 아니다 |
| ⑤ 의 「6세처럼」을 일반화 | 표본이 서아프리카 두 학교 84명의 **자연 실험**이다. 무선 배정이 아니라 학교가 다른 것도 같이 다르다 |

> 🔥 **카드가 설 자리는 ③④다.** 아무 말 안 하면 87%가 거짓말했고, 「내가 기쁠 거야」 한 마디로
> 46%까지 내려갔다. 그런데 **「혼날 줄 알아」를 덧붙이자 45%였던 게 86%로 되돌아갔다.**
> 8장의 「말해줘서 고마워」가 바로 ③ 의 **외적 호소**다 — 페이오프가 근거와 한 몸이 된다.

> 🔥 마지막 줄이 이 편의 **페이오프**다. 「어떤 이야기를 읽어주느냐」가 정직을 만든다 —
> 제품을 한마디도 말하지 않으면서 제품이 하는 일에 착지한다(절대룰 2를 안 어긴다).

---

## 확보된 근거 — 말 안 듣는 게 아니에요 (2호 · T1)

> **수요(④):** `data/trends/2026-08-17-questions.md` — `훈육·혼내기` **16회로 2위**(지식iN 실수집).
> 🔴 16건 중 **14건이 「훈육 어떻게 하나요·훈육법」** 이다. 부모가 찾는 건 «방법»인데,
> 이 편은 **방법 앞에 오는 것**을 준다 — 왜 안 들리는지. 그게 이 편의 반전이다.
>
> 🔴 **초판 프레임을 갈아치웠다.** 은행 초판은 「여러 단계 지시를 아직 못 담음」이었는데,
> 그 근거로 흔히 쓰이는 「4세는 3단계 지시까지」는 **T1·T2에 없다**(아래 기각 목록).
> 근거를 먼저 찾은 덕에 대본 전에 프레임이 바뀌었다 — 「쓰는 법」 2번이 작동한 사례다.

| 항목 | 사실 | 출처 | 티어 |
|---|---|---|---|
| ① 아는데 안 지킨다 | 아이는 **새 규칙을 정확히 말하면서도** 이전 규칙대로 계속 행동한다. 「규칙을 아는 것」과 「그것을 쓰는 것」이 나이에 따라 **분리**돼 있다 | Zelazo, Frye & Rapus 1996 · [DCCS 표준 절차 (Nature Protocols 2006)](https://www.nature.com/articles/nprot.2006.46) | T1 |
| ② 멈추는 힘이 아직 약하다 | 억제 통제는 실행기능 3핵심의 하나이고, 자라는 데 시간이 걸린다 | [Diamond 2013, Annual Review of Psychology](https://www.annualreviews.org/content/journals/10.1146/annurev-psych-113011-143750) · [전문 PDF](https://www.devcogneuro.com/Publications/ExecutiveFunctions2013.pdf) | T1 |
| ③ 갈아타기가 어렵다 | 분류 기준을 바꾸라고 하면 3세는 이전 기준을 **고집**하고 4세에 유연해진다 (인지적 유연성) | 위 두 출처 | T1 |
| ④ 여러 개를 동시에 붙잡기 어렵다 | 작업기억도 3핵심의 하나다 | Diamond 2013 | T1 |
| 🔥 페이오프 | **더 세게 하는 방향은 통하지 않는다.** 체벌은 17개 결과 중 **13개에서 나쁜 쪽**과 유의하게 연결됐고 **좋은 쪽 결과는 하나도 없었다** (효과크기 111개 · 아동 160,927명 메타분석) | [Gershoff & Grogan-Kaylor 2016, J. Family Psychology](https://pubmed.ncbi.nlm.nih.gov/27055181/) · [UT Austin 보도](https://news.utexas.edu/2016/04/25/risks-of-harm-from-spanking-confirmed-by-researchers/) | T1 |

### 🔴 기각·보류한 근거 — 쓰지 않는다

| 무엇 | 왜 안 쓰나 |
|---|---|
| 「4세는 3단계 지시까지 따른다」 | ASHA 4~5세 마일스톤은 **「간단한 지시와 놀이 규칙을 따른다」**이고 **단계 수를 명시하지 않는다**([ASHA](https://www.asha.org/public/developmental-milestones/communication-milestones-4-to-5-years/)). 단계 수 주장은 치료실 블로그(T3)에만 있다 |
| 부정문을 못 알아듣는다 (「뛰지 마」) | 아동의 부정문 **«이해»** 연구가 거의 없고 유아 결과가 혼재한다([Stanford langcog](https://langcog.stanford.edu/papers/NF-cogsci2013.pdf)). 그럴싸한데 문헌이 못 받쳐준다 |
| 야단칠 때 눈이 풀리는 건 셧다운이다 | 출처가 전부 다미주신경 이론 기반이고 **그 이론의 과학적 타당성이 논쟁 중**이다. 인기 있지만 근거 없는 주장 = 육아 브랜드에서 제일 위험한 종류 |
| 소리지르기(가혹한 언어 훈육) | 근거는 **T1으로 강하다** — 문제행동을 줄이는 게 아니라 **악화**시켰고, 효과가 신체 처벌과 비슷했으며 🔥**부모의 따뜻함이 완화하지 못했다**([Wang & Kenny, Child Development 2013](https://srcd.onlinelibrary.wiley.com/doi/abs/10.1111/cdev.12143)). 🔴 그런데 **표본이 초기 청소년이다.** 4~8세 편의 항목으로 쓰면 사실 왜곡이다 — **학령기·청소년 편이 생기면 그때 쓴다** |

---

## 확보된 근거 — 한글은 일찍 뗄수록 좋을까 (3호 · T1)

> **수요(④):** `책·읽기` **77회 (2위)** — 수요 원장에서 훈육(51회)보다 위다.
> 🔴 **2026-09-21 에 찾아서 채웠다.** 그 전까지 이 칸은 「Sénéchal & LeFevre 2002」라는
> **이름만** 있었고 사실이 한 줄도 없었다. 원장이 비어 있던 건 «근거가 없어서»가 아니라
> **아무도 찾아본 적이 없어서**였다 — 한 번 치니 바로 열렸다.

| 항목 | 사실 | 출처 | 티어 |
|---|---|---|---|
| ① 일찍 시작하면 처음엔 앞선다 | 5세에 읽기 수업을 시작한 집단이 글자 이름·비단어·단어·지문 읽기에서 **초반에 앞섰다** | [Suggate, Schaughency & Reese 2013, *Early Childhood Research Quarterly*](https://eric.ed.gov/?id=EJ1007877) · 아동 **287명** · 입학 후 6년 추적 | T1 |
| ② 🔥 **그 차이가 11세에 사라졌다** | 원문: *"this difference in reading skill disappeared by age 11"* | 같은 곳 — ✅ **ERIC·York 두 곳에서 같은 문장 확인**(2026-09-21) | T1 |
| ③ 🔥 **오히려 늦게 시작한 쪽이 «이해»가 나았다** | 원문: *"the later RIA had generally greater reading comprehension"* | 같은 곳 | T1 |
| ④ 집에서 하는 일은 **두 갈래**다 — 글자 가르치기 | 원문: *"Parents' literacy teaching related to early literacy skills, which predicted grade 1 word reading and indirectly predicted grade 3 reading."* | [Sénéchal & LeFevre 2002, *Child Development* 73(2) 445–460](https://onlinelibrary.wiley.com/doi/10.1111/1467-8624.00417) · **168명** · 5년 추적 · [ERIC](https://eric.ed.gov/?id=EJ651056) | T1 |
| ⑤ 🔥 두 갈래 — **책 읽어주기** | 원문: *"children's book exposure related to vocabulary development and listening comprehension, and that these skills related directly to grade 3 reading"* | 같은 곳 — ✅ ERIC·Oxford Academic 두 곳 대조 | T1 |
| ⑥ 🔺 듣기가 읽기보다 단어를 더 남겼다 | 2·4학년이 **혼자 읽을 때보다 들을 때** 새 단어를 더 배웠다 | [Suggate, Lenhard, Neudecker & Schneider 2013, *First Language* 33(6) 551–571](https://doi.org/10.1177/0142723713503144) | 🔴 **n≈37 — 소규모.** 「경향」으로만 쓴다. 판에 숫자로 올리지 않는다 |

> 🔥 ④⑤ 가 이 편의 **페이오프**다. 「한글을 가르치는 일」과 「책을 읽어주는 일」은
> **다른 일이고 다른 것을 키운다** — 글자는 «지금 단어 읽기»로 가고, 읽어주기는
> «나중 이해»로 간다. 제품을 한마디도 말하지 않으면서 제품이 하는 일에 착지한다.

### 🆕 한국 아이 데이터 — 「한글을 떼게 해준 능력」은 고학년에 남지 않았다 (2026-09-21)

| 항목 | 사실 | 출처 | 티어 |
|---|---|---|---|
| ⑦ 한글은 **투명한 철자**다 | 글자와 소리가 **1:1로 대응**해 읽기 규칙이 단순하다. 그래서 한국 유치원생은 이미 단어 읽기가 능숙한 경우가 많다 | [Frontiers in Psychology 2022 · Hangul 철자 단위 연구](https://www.frontiersin.org/journals/psychology/articles/10.3389/fpsyg.2022.797874/full) | T2 |
| ⑧ 🔥 **읽기 정확도** | *"Visual cognition, phonological awareness, naming speed and receptive vocabulary significantly predicted reading accuracy in children in Grades 1 and 2, whereas visual cognition, phonological awareness and rapid naming speed **did not predict** reading accuracy in children in higher grades."* → 고학년에 남은 건 **수용 어휘**뿐이다 | [Park 2015, *Dyslexia* 21, 235–253](https://doi.org/10.1002/dys.1500) · 한국 아동 **1~4학년** | T1 |
| ⑨ 🔥 **읽기 유창성** | *"Phonological awareness, rapid naming speed and receptive vocabulary were crucial abilities in children in Grades 1 to 3, whereas **phonological awareness was not a significant predictor in children in Grade 4**."* | 같은 곳 | T1 |

🔴 **막힌 것 — 다시 시도해 볼 자리** (2026-09-21)
Park 2015 의 **표본 수(N)를 못 찾았다.** 막힌 경로: PubMed(쿠키 차단) · Wiley(403) ·
EuropePMC(403) · Semantic Scholar(빈 페이지) · 검색 요약 3회(숫자 없음).
👉 **그래서 카드에 표본 수를 쓰지 않는다.** 다시 시도할 곳: ResearchGate 전문 요청 ·
KCI · 구글 스칼라 캐시 · 이 논문을 인용한 리뷰([Springer 2026 Hangul 읽기 발달 장](https://link.springer.com/rwe/10.1007/978-3-032-01973-8_21)).
🔺 ⑧⑨ 의 문장은 **검색 요약이 두 번 같은 문장을 돌려준 것**이고 초록 원문을 직접 열지는 못했다 —
숫자를 인용할 때 한 번 더 확인한다.

### 🔴 2화에서 «말하면 안 되는 것»

| 쓰고 싶어지는 말 | 왜 안 되나 |
|---|---|
| 「한글 가르치기는 소용없다」 | ④ 에서 글자 가르치기는 **1학년 단어 읽기를 예측했고** 3학년 읽기로 **간접적으로 이어졌다.** 「소용없다」가 아니라 **「가는 길이 다르다」**다 |
| 「어휘가 «이해»를 가른다」 (Park 인용으로) | 🔴 Park 2015 에는 **읽기 이해 측정이 없다** — 정확도·유창성·철자뿐이다. 「이해」는 ⑤(Sénéchal)에서만 말한다 |
| 「한글은 늦게 가르쳐야 한다」 | 어느 연구도 «늦게»를 권하지 않았다. ①~③(Suggate)은 **영어권 학교 수업 시작 나이**이고, 한글은 투명한 철자라 습득 곡선이 다르다 — **한글에 그대로 붙이지 않는다** |
| Park 2015 의 표본 수 | 🔴 **미확인.** 위 「막힌 것」 참조 |

### 🔴 쓸 때 조심할 것

| 무엇 | 왜 |
|---|---|
| 「일찍 가르치면 소용없다」로 쓰면 **틀린다** | ①이 초반 이점을 **실제로 보여준다.** 판정은 「거짓」이 아니라 **「반은 사실」**이다 — 앞서는 건 맞고, **그 앞섬이 남지 않는다**가 결과다 |
| Suggate 의 **리뷰**(RoSE, 2013)를 인용하지 않는다 | 실린 곳이 **슈타이너 교육 저널**이고 저자가 비교 대상 학교 진영이다. 같은 내용을 **원논문**(ECRQ·First Language)이 들고 있으니 거기서만 인용한다 |
| Kern & Friedman 2009 (조기 입학 ↔ 이른 사망) | **기각.** 표본이 영재(Terman 코호트)고, 육아 카드에 올리면 공포 조장이다. 우리 판에 안 올린다 |
| 「듣기가 읽기보다 낫다」를 **숫자로** 쓰지 않는다 | ⑥ 은 n≈37 이다. 🔴 SAGE 초록을 직접 못 열었다(2026-09-21 · 403) — **표본 수를 판에 쓰려면 먼저 원문 초록을 열 것** |

---

## 확보된 근거 — 어린이집에서 우는 아이 (4호 · T1 · 2026-09-21)

> **수요(④):** `기관 적응` **43회 — 수요 원장 1위**다.
> 부모 원문: 「어린이집에 안가려고 해요」 · 「아기 어린이집 안가려는이유」 · 「어린이집 안가려고 우는 아이」
>
> 🔴 **2화 「한글」을 버리고 온 자리다.** 사장님 판정 「주제 자체가 재미없어」 —
> 한글 편의 결론이 「책 읽어주세요」라 **부모가 이미 아는 말**이었고 낙차가 0이었다.
> 👉 **재미의 조건**: ①부모가 «반대로» 알고 있고 ②아이 편을 들고 ③아이 행동을 센 연구가 있을 것.

**출처 하나로 간다** — [Ahnert, Gunnar, Lamb & Barthel 2004, *Child Development* 75(3), 639–650](https://srcd.onlinelibrary.wiley.com/doi/abs/10.1111/j.1467-8624.2004.00698.x)
([전문 PDF](https://www.lieselotte-ahnert.de/files/59/ahnert-gunnar-lamb-barthel-2004.pdf) ✅ **직접 읽음** 2026-09-21)

| 항목 | 사실 (원문) | 티어 |
|---|---|---|
| ① 설계 | *"Seventy 15-month-old infants were studied at home before starting child care, during **adaptation (mothers present)** and **separation (first 9 days without mothers)** phases, and 5 months later."* 침으로 코르티솔을 쟀고 아이를 비디오로 찍었다 | T1 |
| ② 적응 기간 | *"the toddlers attended part-time and were accompanied by their mothers for approximately 2 weeks (**M = 9 days**, SD = 6.9)"* | T1 |
| ③ 🔥 몸이 말한 것 | *"salivary cortisol rose over the first **60 min** following the mothers' departures to levels that were **75% to 100% higher than at home**."* | T1 |
| ④ 🔥🔥 **더 운 쪽이 «안정» 애착이었다** | *"Compared with insecure infants, **secure infants had markedly lower cortisol levels during the adaptation phase and higher fuss and cry levels during the separation phase**, and **their fuss and cry levels were significantly correlated with their cortisol levels**."* | T1 |
| ⑤ 🔥 오래 남은 것 | *"**Attachments remained secure or became secure if mothers spent more days adapting** their children to child care."* 🔴 **애착은 적응 전과 «3개월 뒤»에 쟀다** — 코르티솔 추적이 5개월 뒤까지인 것과 시점이 다르다(2026-09-21 사장님이 잡으심) | T1 |
| ⑥ 🔴 «덜 운 아이»는 편했나 | **아니다.** 분리 첫 며칠 코르티솔은 애착 그룹 간 **차이가 없었다** — 덜 울어도 수치는 비슷하게 높았다. 울음-코르티솔 상관이 없던 쪽이 불안정 애착이다 | T1 |
| ⑦ 🔴 5개월 뒤 | 코르티솔은 줄었지만 **여전히 집보다 높았다** | T1 |

> 🔥 **④ 가 이 편의 페이오프다.** 울음과 몸의 반응이 **같이 움직인 건 안정 애착 아이뿐**이었다.
> 부모가 부러워하는 「안 우는 아이」는 편해서가 아닐 수 있다.

### 🔴 4호에서 «말하면 안 되는 것»

| 쓰고 싶어지는 말 | 왜 안 되나 |
|---|---|
| 🔴 「엄마가 현관에서 조금 더 머물러라」 | **연구가 잰 건 «적응 기간의 일수»다** — 등원 당일 현관에서 더 버티는 게 아니다. 2026-09-21 에 내가 이 둘을 섞어 9장 대사를 「엄마 조금만 더 있다 갈게」로 썼고 사장님이 잡으셨다. 정본은 **「울어도 괜찮아. 이따 꼭 데리러 올게.」 + 「적응기는 넉넉히」** 다 |
| 「울음과 몸이 같이 간다 = 관계가 살아 있다는 신호」 | **해석이 한 겹 얹혔다.** 잰 것은 「안정 애착 아이는 울음이 실제 스트레스를 그대로 반영했다」이지 «살아 있다는 신호»가 아니다 |
| 「적응 기간을 늘리면 아이 스트레스가 준다」 | 🔴 **정반대로 적혀 있다** — *"the number of days mothers spent in child care **did not affect cortisol levels**"*. ⑤ 에서 바뀐 건 **애착**이지 그날의 호르몬이 아니다. 8장은 **「남은 건 관계였어요」**로 착지한다 |
| 「안 우는 아이는 애착에 문제가 있다」 | **공포 조장이고 과장이다.** 연구가 말한 건 «우는 양이 적응의 척도가 아니다»이지 «안 울면 문제»가 아니다. 🔴 부모를 겁주는 문장은 이 시리즈에서 제일 위험한 종류다 |
| 「몰래 나가면 안 된다」 | 🔴 **근거를 못 찾았다.** 검색으로 나온 건 전부 유치원 블로그·육아 매체(T3)이고 *"Research is consistent that…"* 라고 쓰면서 **출처를 대지 않는다.** 널리 퍼진 조언이지만 우리 판엔 못 올린다 |
| 회피 애착의 «감정 억제» 해석을 단정으로 | Cassidy 1994 는 Ahnert 가 **인용한 이론**이지 이 연구가 시험한 게 아니다. 우리가 쓸 수 있는 건 **직접 잰 것** — 「울음과 코르티솔이 같이 움직인 건 안정 애착 아이뿐」 |
| 나이를 안 밝히고 쓰기 | 🔴 **15개월(11~20개월)**이다. 4~8세가 아니다. 카드에 **나이를 적는다.** 수요 원장에 「아기 어린이집」 질문이 있어 대상은 맞지만, 다섯 살 이야기인 척하지 않는다 |

### 🔴 G7 검산

| | |
|---|---|
| **명제(2장)** | 「어린이집에서 **덜 우는 아이**가 더 잘 적응한 아이다」 |
| **4·5·6장** | 이 연구가 **우는 양**과 **애착 안정성**과 **스트레스 호르몬**을 **같이 쟀다** → ✅ 명제를 직접 시험 |

**통과.**

---

## 확보된 근거 — 산만한 건 아이일까 방일까 (5호 · T1 · 2026-09-21)

> **수요(④):** `집중력·산만` **31회 (3위)**.
> 부모 원문: 「산만한 아이 집중력 기르는 방법?」 · 「집중력 5세학습지 하는 아이들은 낮은 편인지」
> · 「조용한 여자 아이인데, 집중력이 너무 부족한 것 같아요」

### 🔴 먼저 — **예고에 걸어 둔 질문은 근거가 없다**

2화 9장 예고를 「**다섯 살이 10분도 못 앉아 있는 게 정상일까요?**」로 걸어 뒀는데,
그 답이 되려면 «유아의 주의 지속 시간 규준»이 필요하다. **찾아보니 1차 출처가 없다.**

검색으로 나온 것은 전부 **육아 매체·치료실·ABA 업체 블로그(T3)** 였고
(`happiestbaby` · `brainbalance` · `teis-ei` · `thetreetop` · 심리학자 개인 블로그),
널리 인용되는 **「나이 × 2~3분」 규칙**의 **1차 연구를 한 곳도 대지 않는다.**
🔺 1화의 「몰래 나가면 안 된다」와 **같은 자리**다 — 널리 퍼졌는데 출처가 없다.

👉 **§7-2 ② 대로 질문을 바꾼다.** 근거가 주제를 정하지, 주제가 근거를 정하지 않는다.
새 질문: **「우리 애가 산만한 걸까요, 방이 산만한 걸까요?」**

### 확보된 근거 — [Fisher, Godwin & Seltman 2014, *Psychological Science*](https://journals.sagepub.com/doi/abs/10.1177/0956797614533801)

*"Visual Environment, Attention Allocation, and Learning in Young Children: When Too Much of a Good Thing May Be Bad"*
([APS 보도자료](https://www.psychologicalscience.org/news/releases/heavily-decorated-classrooms-disrupt-attention-and-learning-in-young-children.html) ✅ 직접 열어 문장·숫자 대조 · 2026-09-21)

| 항목 | 사실 (원문) | 티어 |
|---|---|---|
| ① 설계 | *"24 kindergarten students were placed in **laboratory classrooms** for six introductory science lessons"* — **같은 아이**가 여섯 번 수업을 받았다. 🔴 **«대학 부설 실험 교실»이다** — 다니던 유치원이 아니다. 카드에 그대로 적는다(2026-09-21 사장님 지적) | T1 |
| ② 무엇을 바꿨나 | *"Three lessons were taught in a **heavily decorated** classroom, and three lessons were given in a **sparse** classroom."* | T1 |
| ③ 🔥 딴짓한 시간 | *"the rate of off-task behavior was higher in the decorated classroom (**38.6%** time spent off-task) than in the sparse classroom (**28.4%** time spent off-task)"* | T1 |
| ④ 🔥 배운 양 | *"children's accuracy on the test questions was higher in the sparse classroom (**55%** correct) than in the decorated classroom (**42%** correct)"* | T1 |

> 🔥 **페이오프는 ①이다** — **같은 아이, 같은 선생님, 같은 수업.** 바뀐 건 **벽**뿐이었다.
> 아이의 집중력을 잰 게 아니라 **환경이 같은 아이를 어떻게 바꾸는지**를 쟀다.
> 그래서 이 편은 **아이 편을 든다**(stance = `defend-child` · ADR-0439 가 팔로우 2.55배를 본 축).

### 🔴 5호에서 «말하면 안 되는 것»

| 쓰고 싶어지는 말 | 왜 안 되나 |
|---|---|
| 「집을 꾸미지 마세요」 | 🔴 **교실 연구다.** 집·아이 방은 재지 않았다. 「공부하는 자리」까지가 우리가 말할 수 있는 범위다 |
| 「장식은 나쁘다」 | 논문 제목이 **«Too Much of a Good Thing»** 이다 — 문제는 «너무 많음»이지 장식 자체가 아니다 |
| 「우리 애는 산만한 게 아니에요」로 단정 | 이 연구는 **개인차를 안 다뤘다.** 말할 수 있는 건 「환경이 같은 아이를 바꿨다」까지다 |
| 표본을 안 밝히기 | 🔴 **24명이다.** 작다. 카드에 그대로 적는다 |
| 「다섯 살 집중 시간은 N분」 | 🔴 **1차 출처가 없다**(위 참조). 어떤 숫자도 쓰지 않는다 |

### 🔴 G7 검산

| | |
|---|---|
| **명제(2장)** | 「아이 공부 자리를 예쁘게 꾸며주면 집중이 **잘 된다**」 |
| **4·5장** | 이 연구가 **장식 많은 교실 vs 민 교실**에서 **딴짓 시간과 시험 점수를 실제로 쟀다** → ✅ 명제를 직접 시험 |

**통과.**

### 🔺 같이 찾았지만 아직 못 연 것

[Sustained Attention in Three-Year-Old Children: The Impact of Teaching Conditions and Choice](https://link.springer.com/article/10.1007/s10643-025-01985-w)
(*Early Childhood Education Journal*, 2025) — 검색 요약에 **「아이가 고르면 제일 길고, 어른이 제시하면 제일 짧다」**가 있다.
🔴 **Springer 로그인 벽(303)** 이라 초록을 직접 못 봤다 — **2026-09-21 · 재시도할 자리**다.
열리면 6장 반전 재료가 된다(환경 → 선택권). 지금은 **쓰지 않는다.**

---

## 쓰는 법

1. **주제를 고른다** — 위 표에서 ⬜ 중 ①~④가 가장 높은 것. 브랜드 거리로 고르지 않는다
2. **근거를 먼저 찾는다** — 항목 4~5개가 T1·T2·T3로 채워지는지 확인한다.
   🔴 **여기서 실패하면 주제를 버린다.** 대본을 먼저 쓰면 근거를 대본에 맞추게 된다
3. 확보한 근거를 이 문서(위 「확보된 근거」)와 `EXTERNAL-FACTS.md` 에 적재한다.
   🔴 **적재할 때 사실마다 «자막 후보» 한 줄을 같이 뽑는다** (음성판 폭 13 · 무음판 18자 —
   [`SUBSTANCE.md`](SUBSTANCE.md) R1). 논문 요약은 대본 재료가 아니다 — 폭에 안 들어가는
   구체는 **여기서** 걸러야 하고, 대본 단계에서 걸리면 작가가 구체를 버리고 일반론으로
   도망간다. 재건 2편(2026-08-20)이 정확히 그렇게 «완벽하게 재미없는» 자막 16줄이 됐다
3-5. 🔴 **적재 전에 근거마다 3단 심문을 돈다** (2026-08-21 · 리서치는 수집이 아니라
   심문이다 — `data/trends/2026-08-21-expert-reels-chisang.md` 영상 01 이식). **무난한
   요약에서 멈추려 할 때마다 한 층 더 판다** — 세 답이 다 나와야 그 근거가 대본 재료다:
   | 단 | 질문 | 안 나오면 |
   |---|---|---|
   | ① 낙차 | **부모는 지금 뭐라고 믿고 있나?** (그 통념 문장을 그대로 적는다) | 낙차 없는 사실 = 아는 걸 다시 듣는 것. 항목에서 뺀다 |
   | ② 장면 | **그 사실이 벌어지는 순간이 우리 집 언제인가?** (현관·식탁·잠자리 — 거울 재료) | 장면 없는 사실은 그림이 안 나온다 — F1·F2 로도 못 쓴다 |
   | ③ 한 줄 | **폭 13/18 안에서 그 사실을 말하면?** (위 «자막 후보») | 안 들어가면 페이오프 3컷(D6)으로 쪼갤지 여기서 정한다 |
3-6. 🔴 **부모의 원문을 훔친다** — `rank-questions.py` 가 세는 수집물(`data/trends/*-questions*.md`)
   에는 부모가 실제로 쓴 문장이 있다. 훅·거울 자막은 **그 언어로** 쓴다. 우리가 지은 문장은
   범주어(«훈육이 어려워요»)로 흐르고, 부모 원문(«백 번 말해도 그때뿐이에요»)은
   «누구나 테스트»(HOOKS §5-5 H1)를 그대로 통과한다. 빈도만 세고 원문을 버리는 것은
   리서치의 절반을 버리는 것이다
4. `make-reel` 로 들어간다 — Phase 1 에서 이 문서를 읽는다
5. 게시하면 상태를 ✅ 로 바꾸고, 성과는 `SWIPE-FILE.md` 에 적는다

**수요(④)는 어디서 보나:** `scripts/rank-questions.py` 가 수집물에서 주제별 질문 빈도를 낸다.
✅ **2026-08-17 저녁에 열렸다** — 네이버 검색 API 를 NAVER API HUB 로 다시 배선하고
**지식iN**(`--type kin`)을 붙였다. 지식iN 은 구조적으로 전부 질문이라 수율이 블로그·카페의
10배다(700건→81 vs 1,400건→15). ④는 이제 **사람 판단이 아니라 실측**이다.

```bash
bash scripts/collect-naver.sh --type kin --keywords "5세 훈육" "6세 친구 사귀기"
python3 scripts/rank-questions.py --top 12 --out data/trends/$(date +%F)-questions.md
```

🔴 **랭킹 1위를 그대로 믿지 않는다.** 2026-08-17 실측에서 1위 `책·읽기 19회`는 표본 3건 중
2건이 「교재 괜찮나요·책 추천해주세요」로 **추천 요청**이었다. F3 는 문제 상황을 다루므로
«무엇을 사면 되나» 류가 몰린 버킷은 순위가 높아도 F3 감이 아니다.
