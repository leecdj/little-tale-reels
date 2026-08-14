# Phase 0 — 도달 만들기 구현 계획

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 게시물이 사람에게 닿게 만들고, 닿았는지를 기록으로 판정할 수 있게 한다.

**Architecture:** 세 구간이다. ①문서 권위를 먼저 정리해 이후 판단이 낡은 규칙을 근거로 삼지 않게 하고,
②파이프라인에 도달 요소(키워드·대체 텍스트·첫 댓글 해시태그)와 게시 기록을 배선하고,
③재고 12편에 적용해 **도달이 0에서 움직이는지 실측한다.** 신규 스크립트는 2개로 제한하고
검수는 기존 `check-slides.py`에 규칙을 추가해 흡수한다.

**Tech Stack:** `bash` · `python3`(표준 라이브러리만) · `jq`. 테스트는 저장소 관례대로
`scripts/*.test.sh` 실행 기반 검증(테스트 프레임워크 없음).

**Spec:** [`docs/superpowers/specs/2026-08-15-marketing-system-v3-design.md`](../specs/2026-08-15-marketing-system-v3-design.md)

## Global Constraints

- **해요체 하나.** 합니다체 금지 — 산출물·문서 모두 (`CLAUDE.md` 절대룰 1)
- **제품은 마지막 CTA에서만** (절대룰 2)
- **가격·할인 언급 금지** (절대룰 5)
- **팩트 추측 금지** — 모르면 `[확인 필요]`로 표시 (절대룰 7)
- **캡션 본문은 질문 하나, 80자 이내, 물음표로 끝난다** — 이 규칙은 유지한다
- **캡션에 해시태그를 쓰지 않는다** — 해시태그는 첫 댓글로 간다. 캡션 미학은 그대로다
- **승인 게이트는 자동화하지 않는다** (`PRINCIPLES` P8)
- 커밋은 **이 계획이 건드리는 파일만.** 작업 트리에 미커밋 변경이 70건 있다 — 섞지 않는다
- 신규 스크립트를 만들면 `.claude/settings.json` allow 목록도 같이 갱신한다 (`LESSONS` §2)

---

## 구간 나누기와 리뷰어

| 구간 | 태스크 | 끝에서 검수하는 것 | 리뷰어 |
|---|---|---|---|
| **1. 문서 권위** | T1–T3 | 권위 중복·모순이 없는가. 낡은 규칙이 남아 있지 않은가 | `/audit:backlog` |
| **2. 파이프라인** | T4–T6 | 코드가 맞는가. 테스트가 진짜 실패를 잡는가 | `/code-review` |
| **3. 실측** | T7–T9 | 도달이 움직였는가 | 👤 주은님 |

**태스크마다 리뷰어를 붙이지 않는다.** 구간 끝에서 한 번 본다.

---

## File Structure

| 파일 | 책임 | 신규/수정 |
|---|---|---|
| `docs/EXTERNAL-FACTS.md` | 외부 사실 원장 — 주장·출처·확인일·만료일 | 신규 |
| `docs/decisions/0011~0014` | ADR 4건 (톤·복제경계·공유축·해시태그) | 신규 |
| `docs/TOPICS.md` | 기둥 6 → 3 축소 | 수정 |
| `CLAUDE.md` | 절대룰 4 개정 + 지식 배선 표에 EXTERNAL-FACTS 추가 | 수정 |
| `scripts/log-post.sh` | 게시 기록 — 수동 게시도 남는다 | 신규 |
| `scripts/make-reach.py` | 도달 패키지 생성 — `reach.json` | 신규 |
| `scripts/check-slides.py` | 규칙 12 개정 + 규칙 17·18 신설 | 수정 |
| `scripts/log-post.test.sh` · `make-reach.test.sh` | 위 둘의 실행 기반 검증 | 신규 |

---

# 구간 1 — 문서 권위 (T1–T3)

## Task 1: 외부 사실 원장 신설

**Files:**
- Create: `docs/EXTERNAL-FACTS.md`
- Modify: `CLAUDE.md` (지식 배선 표에 한 줄 추가)

**Interfaces:**
- Produces: `docs/EXTERNAL-FACTS.md` — 이후 모든 태스크가 외부 사실을 주장할 때 여기 등재된 것만 쓴다

- [ ] **Step 1: 원장 파일을 만든다**

`docs/EXTERNAL-FACTS.md`:

```markdown
# EXTERNAL-FACTS — 외부 사실 원장

> **성격:** 밖에서 참인 것들의 원장. `LESSONS.md`가 *"우리가 해봤는데 안 됐다"*를 막는다면,
> 여기는 *"밖에서 참이었는데 지금도 참인가"*를 막는다.
> **왜 필요한가:** 2026-08-15에 해시태그를 도달 레버로 설계했다가 뒤집었다. 원인은 판단력이
> 아니라 **확인 날짜가 없었던 것**이다. 플랫폼 사실은 6개월이면 썩는다.

**언제 읽나:** 새 설계를 제안하기 **전에** `LESSONS.md`와 함께 한 번.

## 운영 규칙

1. **플랫폼 메커니즘 주장은 6개월 유효.** 만료되면 재확인 전까지 설계 근거로 쓸 수 없다.
2. **출처 없는 외부 사실은 문서에 못 들어간다** — `[확인 필요]`로만 남긴다.
3. 새 설계 제안 전에 `LESSONS.md`와 이 문서를 **둘 다** 읽는다.
4. 틀린 것으로 밝혀지면 `LESSONS.md` §1(재론 금지)로 보낸다.

## 검증됨

| 주장 | 출처 | 확인일 | 만료일 | 우리 어디에 박혀 있나 |
|---|---|---|---|---|
| 해시태그는 도달을 만들지 않는다. 검색 라벨 용도다 | benchmark_ao 공개 발언 · 2024-12 해시태그 팔로우 기능 삭제 | 2026-08-15 | 2027-02-15 | ADR-0014 · `check-slides.py` 규칙 12 |
| 최상위 랭킹 신호 = 완주율 · 공유(sends per reach) · 좋아요 | benchmark_ao 공개 발언 | 2026-08-15 | 2027-02-15 | ADR-0013 · 성공 판정 D5 |
| 추천 분류는 캡션 키워드 · 영상 속 말 · 화면 텍스트로 한다 | 인스타 알고리즘 가이드 2026 | 2026-08-15 | 2027-02-15 | `make-reach.py` |
| 4:5(1080×1350) + 좌우 34px 안전영역이 3:4 프로필 그리드 크롭을 견딘다 | 인스타 규격 가이드 2026 | 2026-08-15 | 2027-02-15 | `DESIGN-STANDARD.md` §1 |
| Trial Reels는 N 팔로워 미만 계정이 쓸 수 없다 | Instagram for Creators | 2026-08-15 | 2027-02-15 | 계획에서 제외됨 |
| 신규 계정은 릴스 비중이 높을수록 성장이 빠르다 (첫 9편 중 6편 권장) | 성장 가이드 2026 | 2026-08-15 | 2027-02-15 | 발행 리듬 D3 |

## 기각됨

| 주장 | 왜 죽었나 | 확인일 | 어디로 갔나 |
|---|---|---|---|
| 릴스 34~42초가 최적 길이다 | 알고리즘은 길이가 아니라 리텐션을 본다. 90% 완주 15초보다 70% 완주 45초가 더 밀린다 | 2026-08-15 | `LESSONS.md` §1 · `REEL-PSYCHOLOGY.md` §1 개정 |
| 해시태그 계층 믹스(소형5+중형3+대형2)로 도달을 연다 | 해시태그가 도달 레버가 아니다. 상한도 3~5개다 | 2026-08-15 | ADR-0014 |

## 미검증 — 우리 실측으로만 판정 가능

| 주장 | 출처 | 등재일 | 어디에 박혀 있나 | 판정 예정 |
|---|---|---|---|---|
| 22초 패턴 인터럽트가 완주율을 올린다 | CreatorScope + 쇼츠 95편 관찰 | 2026-08-15 | `REEL-PSYCHOLOGY.md` §3 | 완주율 측정 후 |
| 정기성 약속이 팔로우를 만든다 | 자체 가설 | 2026-08-15 | `ACCOUNTS.md` · 모든 CTA | 팔로우 전환 측정 후 |
| `compare` 타입이 저장률이 가장 높다 | 외부 관찰 | 2026-08-15 | `DESIGN-STANDARD.md` | 저장률 측정 후 |
| 반전 프레이밍이 공감을 키운다 | 해외 대형 육아 계정 관찰 | 2026-08-15 | `TOPICS.md` 앵글규칙2 · `RECIPES.md` R1 | 공유율 측정 후 |
```

> **모든 표에 날짜 열이 있어야 한다** — 검증됨·기각됨은 `확인일`, 미검증은 `등재일`.
> Step 3의 검사가 전 행에 날짜를 요구한다.

- [ ] **Step 2: `CLAUDE.md` 지식 배선 표에 한 줄 넣는다**

`CLAUDE.md`의 지식 배선 표에서 `재론 금지 · 제작 함정 · 안 먹힌 패턴` 줄 **바로 아래**에 추가:

```markdown
| **외부 사실 원장** (플랫폼 메커니즘·확인일·만료일) | `docs/EXTERNAL-FACTS.md` | **새 설계를 제안하기 전에** — LESSONS와 함께 읽는다 |
```

같은 표 위쪽의 `**새 아이디어를 제안하기 전에**` 문구가 `LESSONS.md`만 가리키고 있으니
`LESSONS.md`와 `EXTERNAL-FACTS.md` 둘 다 읽으라는 뜻이 되게 문장을 고친다.

- [ ] **Step 3: 검증 — 원장의 모든 주장에 확인일이 있는가**

Run:
```bash
awk '/^\| /{ if ($0 !~ /확인일|---|주장/ && $0 !~ /[0-9]{4}-[0-9]{2}-[0-9]{2}/) print "날짜 없음: " $0 }' docs/EXTERNAL-FACTS.md
```
Expected: 출력 없음 (미검증 표는 확인일 열이 없으므로 이 검사에서 제외되게 표를 짠다 —
미검증 표에는 `판정 예정` 열만 두고 날짜를 쓰지 않는다. 출력이 나오면 그 줄을 고친다)

- [ ] **Step 4: 커밋**

```bash
git add docs/EXTERNAL-FACTS.md CLAUDE.md
git commit -m "docs: 외부 사실 원장 신설 — 플랫폼 주장에 확인일·만료일을 붙인다"
```

---

## Task 2: ADR 4건

**Files:**
- Create: `docs/decisions/0011-brand-tone-high-arousal.md`
- Create: `docs/decisions/0012-benchmark-boundary.md`
- Create: `docs/decisions/0013-share-over-save.md`
- Create: `docs/decisions/0014-hashtags-first-comment.md`
- Modify: `CLAUDE.md` (절대룰 4 문구)
- Modify: `docs/LESSONS.md` (§1에 색인 2줄)
- Modify: `docs/FUNNEL.md` (CTA 정책 — 저장 → 공유)
- Modify: `docs/REEL-PSYCHOLOGY.md` (§1에 **기각 표시만** · §3 각성)
- Modify: `docs/SYSTEM-MAP.md` · `docs/PRODUCT-BRIEF.md` · `docs/PRODUCT-BRIEF-1P.md` (`100% 오리지널` 문구)

> **범위 제한 (프리플라이트 룰링 R2·R2-1):**
> - `100% 오리지널`은 살아있는 문서 **4곳만** 고친다. `docs/specs/`·`docs/superpowers/plans/`는
>   **역사 기록이라 안 고친다**(P2 — 그때의 결정을 지금 문장으로 덮어쓰지 않는다).
> - `34~42초`는 살아있는 문서 8곳에 퍼져 있으나 **여기서는 `REEL-PSYCHOLOGY §1`에 기각 표시만** 한다.
>   나머지 7곳(`REEL-SCRIPT`·`REEL.md`·`SYSTEM-MAP`·`agents/reel-*`·`make-reel`·`audit/hook-retention`)은
>   C2(릴스 문법 재설계)에서 한꺼번에 고친다 — Phase 0의 목표는 도달이지 릴스 문법이 아니고,
>   두 번 고치면 낭비다.

**Interfaces:**
- Consumes: `docs/EXTERNAL-FACTS.md`(T1) — ADR의 근거 인용처
- Produces: ADR 4건. 이후 태스크는 여기를 근거로 코드를 고친다

- [ ] **Step 1: `docs/decisions/_template.md`를 읽어 형식을 맞춘다**

Run: `cat docs/decisions/_template.md`
기존 ADR(`0010-reel-format-hybrid-storyboard.md`)의 절 구성과 문체를 그대로 따른다.
**새 형식을 만들지 않는다.**

- [ ] **Step 2: ADR-0011 브랜드 톤 — 각성원 교체**

핵심 내용 (문장은 템플릿 형식에 맞춰 쓴다):

> **결정:** 불안 증폭 금지는 유지한다. 각성은 **경이·놀람·웃음**에서 얻고 착지는 그대로 안도로 한다.
> **왜:** 알고리즘 최상위 신호가 공유인데 **안도는 저각성이라 공유를 안 만든다**(EXTERNAL-FACTS 검증).
> 각성원을 불안으로 바꾸는 건 윤리적으로도 나쁘고 계정 수명이 짧다.
> **장치 셋:** ①경이 = 아이 결과물의 예상 밖 완성도 ②놀람 = 반전의 강도를 올린다
> ③웃음 = 아이 말의 엉뚱함을 교훈의 재료로 쓰지 말고 그대로 둔다
> **갈음:** `REEL-PSYCHOLOGY.md` §3의 "인지 재평가 + 안도 착지"를 대체한다

- [ ] **Step 3: ADR-0012 벤치마크 경계 — 절대룰 4 개정**

> **결정:** 먹힌 구조는 적극적으로 이식한다 — 훅 유형·컷 순서·전환 타이밍·감정 곡선·포맷·CTA 배치·**문형 뼈대**까지.
> 다만 **문장·이미지·영상 클립은 그대로 쓰지 않는다.**
> **왜:** 기존 문구가 의도보다 좁게 읽혀 실무가 과하게 보수적이었다. 금지 대상은 산출물 복제지 구조 이식이 아니다.
> ❌ 줄의 근거는 취향이 아니라 실익이다 — 인스타 Originality Score가 재활용을 감지해 도달을 깎고, 상업 계정이라 법적 노출이 실재한다.
> **유지:** 인스타·틱톡 **자동 크롤링** 금지는 그대로다 (ToS. `LESSONS` K10과 별개 사안)

그리고 `CLAUDE.md` 절대룰 4를 이렇게 고친다:

```markdown
4. **먹힌 구조는 이식한다. 산출물은 복제하지 않는다.** 훅 유형·컷 순서·감정 곡선·문형 뼈대까지
   가져오되, 문장·이미지·클립을 그대로 쓰지 않는다(도달이 깎이고 법적 노출이 있다).
   인스타/틱톡 자동 크롤링은 계속 안 한다(ToS·반자동 큐레이션).
```

- [ ] **Step 4: ADR-0013 공유 축 · ADR-0014 해시태그**

**0013:** 성공 판정을 `저장 → 팔로우`에서 **`도달 → 공유 → 저장`**으로 바꾼다.
🔴 **공유 유도 CTA는 만들지 않는다** — "친구한테 보내주세요"는 `LESSONS` K5에서 죽은
저장 구걸과 같은 함정이다. 공유는 콘텐츠가 "남 얘기 같은 내 얘기"일 때 일어난다.
`FUNNEL.md`의 "CTA 최대 2개(저장 + 팔로우)"를 같이 고친다.

**0014:** 해시태그를 **첫 댓글에 3~5개**(니치 5만~50만 규모) 단다. 캡션은 지금 그대로 깨끗하게 둔다.
2026-08-07 폐기 결정을 뒤집는 것이며, 달라진 것은 **게시 3편의 도달 N 실측**이다.
해시태그는 **레버가 아니라 라벨**임을 명시한다 — 도달은 릴스·완주율·공유가 만든다.

- [ ] **Step 5: `LESSONS.md`에 색인을 넣는다**

§1 표에 두 줄 추가:

| K15 | **릴스 34~42초 길이 고정** | 2026-08-15 | 알고리즘은 길이가 아니라 리텐션을 본다. 우리는 완주율을 측정한 적조차 없었다 | [ADR-0011] · `EXTERNAL-FACTS` |
| K16 | **해시태그 계층 믹스 10개** | 2026-08-15 | 해시태그는 도달 레버가 아니고 상한도 3~5개다 | [ADR-0014] |

- [ ] **Step 6: 검증 — 낡은 규칙이 남아 있지 않은가**

Run:
```bash
grep -rn "100% 오리지널" CLAUDE.md docs/SYSTEM-MAP.md docs/PRODUCT-BRIEF.md docs/PRODUCT-BRIEF-1P.md
grep -rn "저장 + 팔로우\|저장+팔로우" docs/FUNNEL.md
grep -n "34~42초" docs/REEL-PSYCHOLOGY.md
```
Expected:
- 1번 — **출력 없음**
- 2번 — **출력 없음**
- 3번 — 출력이 **있어야 한다.** 단 그 줄에 `🔴 기각(2026-08-15)` 표시가 함께 있어야 한다
  (문구를 지우는 게 아니라 기각됐음을 남긴다 — P7)

- [ ] **Step 7: 커밋**

```bash
git add docs/decisions/ docs/LESSONS.md docs/FUNNEL.md docs/REEL-PSYCHOLOGY.md CLAUDE.md
git commit -m "docs: ADR 4건 — 톤 각성원·벤치마크 경계·공유 축·해시태그 첫 댓글"
```

---

## Task 3: TOPICS 3기둥 축소

**Files:**
- Modify: `docs/TOPICS.md`

**Interfaces:**
- Consumes: ADR-0013(T2) — 니치를 좁히는 근거
- Produces: 3기둥 체계. `viz-coverage.py`가 읽는 기둥 표기가 바뀌므로 T7 전에 끝나야 한다

> **프리플라이트 룰링 R3:** 승인본 `2026-08-07-왜요`(P4) · `2026-08-07-친구관계`(P5)가 보류 기둥이다.
> **이미 만든 편은 그대로 게시한다** — 기둥 축소는 앞으로 만들 것에 적용되지 완성본을 버리는 게 아니다.
> 재고 12편은 4주치이고, 버리면 발행이 다시 멈춘다(지금 고치려는 문제가 바로 그것이다).
> T7·T9에서 이 2편을 제외하지 말 것.

- [ ] **Step 1: P4·P5를 지우지 말고 보류로 표시한다**

`P4. 말·어휘`와 `P5. 학교 준비` 절 제목을 이렇게 바꾼다:

```markdown
## ~~P4. 말·어휘~~ ⏸ 보류 (2026-08-15)
## ~~P5. 학교 준비~~ ⏸ 보류 (2026-08-15)
```

각 절 첫 줄에 사유를 붙인다:

```markdown
> ⏸ **보류 — 지우지 않는다**(PRINCIPLES P7). 주제를 섞으면 추천 시스템이 흐려져 3기둥으로 좁혔다
> (ADR-0013). 소재가 마르거나 도달이 안정되면 되살린다. 근거가 생기면 ADR로 쓴다.
```

- [ ] **Step 2: 기둥 배분 권장을 고친다**

기존 `상상·창작 3 · 정서·공감 3 · 읽기·문해력 2 · 말 1 · 학교준비 1`을
**`상상·창작 4 · 정서·공감 3 · 읽기·문해력 3`**으로 바꾼다.
"부모 위로는 별도 기둥이 아니라 모든 기둥에 섞어 쓴다"는 그대로 둔다.

- [ ] **Step 3: 진행 상황 표를 3기둥만 남긴다**

- [ ] **Step 4: 검증 — 커버리지 맵이 유령 칸을 만들지 않는가**

Run: `python3 scripts/viz-coverage.py --topics docs/TOPICS.md --log data/log.jsonl --list-gaps`
Expected: 정상 실행되고, 보류 기둥(P4·P5)이 공백 칸 후보로 안 나온다.
나오면 `viz-coverage.py`가 `⏸ 보류` 표시를 건너뛰도록 파서를 고친다.

- [ ] **Step 5: 커밋**

```bash
git add docs/TOPICS.md scripts/viz-coverage.py
git commit -m "docs: 니치를 3기둥으로 좁힌다 — 말·학교준비는 보류(삭제 아님)"
```

---

## 🔍 구간 1 검수 (리뷰어)

**T1–T3을 마친 뒤 실행한다. 통과 전에는 구간 2로 넘어가지 않는다.**

```
/audit:backlog
```

**리뷰어가 판정할 것:**
1. 같은 규칙이 두 곳에 정의돼 있지 않은가 (권위 중복 — PRINCIPLES P2)
2. 개정된 규칙의 **옛 버전**이 다른 문서에 남아 있지 않은가
3. ADR 4건이 서로 모순되지 않는가
4. `EXTERNAL-FACTS`의 주장 중 우리 문서에 반영 안 된 게 있는가

**통과 기준:** 위 4개 전부 🟢. 하나라도 🔴이면 해당 태스크로 되돌아간다.

---

# 구간 2 — 파이프라인 (T4–T6)

## Task 4: 게시 기록 배선

지금은 사람이 손으로 올린 게시가 어디에도 안 남아서, AI가 읽는 상태 문서 전체가 현실과 어긋난다.
같은 사고가 두 번 났다(`posted.log` 0바이트 · `ACCOUNTS.md` 계정 상태).

**Files:**
- Create: `scripts/log-post.sh`
- Create: `scripts/log-post.test.sh`
- Modify: `.claude/settings.json` (allow 목록)

**Interfaces:**
- Produces: `scripts/log-post.sh <slug> [YYYY-MM-DD]` → `output/posted.log`에 `날짜\t슬러그\t타입` 한 줄 append.
  `scripts/log-post.sh --list-unposted` → 승인본 중 기록에 없는 슬러그를 줄바꿈으로 출력.
  T9가 이 명령으로 미게시분을 찾는다.

- [ ] **Step 1: 실패하는 테스트를 쓴다**

`scripts/log-post.test.sh`:

```bash
#!/usr/bin/env bash
# log-post.sh 동작 검증 (저장소 관례: 실행 기반, 프레임워크 없음)
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

t() { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi }

mkdir -p "$TMP/approved/2026-08-07-테스트편"
echo '{"type":"cardnews"}' > "$TMP/approved/2026-08-07-테스트편/meta.json"
mkdir -p "$TMP/approved/2026-08-07-안올린편"
echo '{"type":"reel"}' > "$TMP/approved/2026-08-07-안올린편/meta.json"
: > "$TMP/posted.log"

echo "── log-post.sh"
out=$(LT_OUTPUT_DIR="$TMP" ./scripts/log-post.sh 2026-08-07-테스트편 2026-08-15 2>&1)
t "기록이 남는다" "$(cat "$TMP/posted.log")" "2026-08-15.*2026-08-07-테스트편.*cardnews"

out=$(LT_OUTPUT_DIR="$TMP" ./scripts/log-post.sh 2026-08-07-테스트편 2026-08-15 2>&1)
t "같은 편을 두 번 기록하지 않는다" "$(wc -l < "$TMP/posted.log" | tr -d ' ')" "^1$"

out=$(LT_OUTPUT_DIR="$TMP" ./scripts/log-post.sh --list-unposted 2>&1)
t "미게시분만 나온다" "$out" "안올린편"
t "게시분은 안 나온다" "$(echo "$out" | grep -c 테스트편)" "^0$"

out=$(LT_OUTPUT_DIR="$TMP" ./scripts/log-post.sh 없는편 2026-08-15 2>&1); rc=$?
t "없는 슬러그는 실패한다" "$rc" "^[1-9]"

[ $FAIL -eq 0 ] && echo "전부 통과" || echo "실패 있음"
exit $FAIL
```

- [ ] **Step 2: 실패를 확인한다**

Run: `chmod +x scripts/log-post.test.sh && ./scripts/log-post.test.sh`
Expected: FAIL — `log-post.sh: No such file or directory`

- [ ] **Step 3: 최소 구현을 쓴다**

`scripts/log-post.sh`:

```bash
#!/usr/bin/env bash
# 게시 기록 — 수동 게시도 남긴다.
#   사람이 앱에서 올린 게시가 어디에도 안 남아 상태 문서가 현실과 어긋났다 (2026-08-15).
#   기록이 없으면 "게시 0건"으로 오판한다. 실제로 두 번 났다.
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="${LT_OUTPUT_DIR:-output}"
LOG="$OUT/posted.log"
touch "$LOG"

if [ "${1:-}" = "--list-unposted" ]; then
  for d in "$OUT"/approved/*/; do
    [ -d "$d" ] || continue
    slug="$(basename "$d")"
    [ "$slug" = "README.md" ] && continue
    grep -q "	$slug	" "$LOG" || echo "$slug"
  done
  exit 0
fi

slug="${1:?사용법: log-post.sh <슬러그> [YYYY-MM-DD] | --list-unposted}"
date_str="${2:-$(date +%F)}"
meta="$OUT/approved/$slug/meta.json"
[ -f "$meta" ] || { echo "❌ 승인본이 없습니다: $meta" >&2; exit 1; }

if grep -q "	$slug	" "$LOG"; then
  echo "이미 기록돼 있습니다: $slug"
  exit 0
fi

type_str="$(jq -r '.type // "unknown"' "$meta")"
printf '%s\t%s\t%s\n' "$date_str" "$slug" "$type_str" >> "$LOG"
echo "✅ 기록: $date_str $slug ($type_str)"
```

- [ ] **Step 4: 테스트가 통과하는지 확인한다**

Run: `chmod +x scripts/log-post.sh && ./scripts/log-post.test.sh`
Expected: `전부 통과`

- [ ] **Step 5: allow 목록을 갱신한다**

`.claude/settings.json`의 allow 배열에 추가 — **스크립트를 신설하면 같이 고친다**(`LESSONS` §2):

```json
"Bash(./scripts/log-post.sh:*)",
```

- [ ] **Step 6: 실제 게시 3편을 소급 기록한다**

주은님께 **게시한 3편의 슬러그와 날짜**를 묻는다. 모르면 `[확인 필요]`로 두고 넘어가되,
T9 판정 전에는 반드시 채운다 — 소급 기록이 없으면 도달 실측의 대조군이 사라진다.

- [ ] **Step 7: 커밋**

```bash
git add scripts/log-post.sh scripts/log-post.test.sh .claude/settings.json
git commit -m "feat: 게시 기록 배선 — 수동 게시도 남는다"
```

---

## Task 5: 해시태그 규칙 개정

**Files:**
- Modify: `scripts/check-slides.py:410-413`
- Modify: `scripts/check-slides.test.sh`

**Interfaces:**
- Consumes: ADR-0014(T2)
- Produces: 규칙 12가 **캡션 해시태그 0개**를 계속 강제한다. 해시태그 개수 검사는 T6의 규칙 17로 옮겨간다

- [ ] **Step 1: 실패하는 테스트를 쓴다**

`scripts/check-slides.test.sh`의 캡션 관련 테스트 뒤에 추가한다.
`mk()`가 만드는 픽스처를 복사해 캡션에만 해시태그를 넣는다:

```bash
echo "── 규칙 12 (해시태그는 캡션에 안 쓴다)"
d="$(mk tag1)"
printf '\n#육아팁\n' >> "$d/caption.txt"
out=$(python3 scripts/check-slides.py "$d" 2>&1 || true)
t "캡션 해시태그는 여전히 실패" "$out" "12 해시태그"

d="$(mk tag2)"
out=$(python3 scripts/check-slides.py "$d" 2>&1 || true)
t "해시태그 없는 캡션은 통과" "$(echo "$out" | grep -c '12 해시태그')" "^0$"
```

- [ ] **Step 2: 실패를 확인한다**

Run: `./scripts/check-slides.test.sh 2>&1 | grep "규칙 12" -A3`
Expected: 두 줄 다 ✓ (기존 동작이 이미 이렇다 — 회귀 방지용 고정 테스트다)
✗가 나오면 픽스처 경로나 `mk()` 사용법이 틀린 것이니 고친다.

- [ ] **Step 3: 규칙 12의 주석과 메시지를 개정한다**

`scripts/check-slides.py:410-413`을 이렇게 바꾼다:

```python
        # 12. 캡션에는 해시태그를 쓰지 않는다 — 첫 댓글로 간다 (ADR-0014, 2026-08-15)
        #   2026-08-07엔 "해시태그를 아예 안 쓴다"였다. 게시 3편의 도달이 0으로 나온 뒤
        #   해시태그를 첫 댓글에 3~5개 달기로 바꿨다. **캡션 미학은 그대로 지킨다** —
        #   개수 검사는 규칙 17(reach.json)이 한다.
        tags = cap.count("#")
        if tags:
            fails.append(f"12 해시태그: 캡션에 {tags}개 — 해시태그는 첫 댓글(reach.json)로 간다")
```

- [ ] **Step 4: 테스트가 통과하는지 확인한다**

Run: `./scripts/check-slides.test.sh`
Expected: `전부 통과` (기존 테스트도 전부 유지)

- [ ] **Step 5: 커밋**

```bash
git add scripts/check-slides.py scripts/check-slides.test.sh
git commit -m "refactor: 규칙 12를 ADR-0014에 맞춰 개정 — 캡션은 깨끗하게, 태그는 첫 댓글로"
```

---

## Task 6: 도달 패키지 생성

**Files:**
- Create: `scripts/make-reach.py`
- Create: `scripts/make-reach.test.sh`
- Modify: `scripts/check-slides.py` (규칙 17·18 신설)
- Modify: `.claude/settings.json`

**Interfaces:**
- Consumes: `output/drafts/{slug}/caption.txt` · `meta.json`
- Produces: `output/drafts/{slug}/reach.json`:
  ```json
  {
    "keywords": ["다섯 살 떼쓰기", "아이 감정"],
    "alt": "엄마와 아이가 그림책을 함께 보는 장면. 아이가 같은 책을 다시 가리키고 있어요.",
    "hashtags": ["#다섯살육아", "#그림책추천", "#아이감정", "#육아팁", "#리틀테일"],
    "first_comment": "#다섯살육아 #그림책추천 #아이감정 #육아팁 #리틀테일"
  }
  ```
  T7이 이 파일을 편마다 만들고, T9가 `first_comment`를 게시에 쓴다

- [ ] **Step 1: 실패하는 테스트를 쓴다**

`scripts/make-reach.test.sh`:

```bash
#!/usr/bin/env bash
# make-reach.py 동작 검증
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
t() { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi }

d="$TMP/2026-08-07-반복읽기"; mkdir -p "$d"
cat > "$d/caption.txt" <<'CAP'
다섯 살 아이가 또 같은 그림책만 가져오면 뭐라고 하세요?

—
매일 밤 한 장, 리틀테일.
CAP
echo '{"pillar":"P3","subtopic":"반복 읽기","type":"cardnews"}' > "$d/meta.json"

echo "── make-reach.py"
python3 scripts/make-reach.py "$d" \
  --keywords "다섯 살 그림책" "반복 읽기" \
  --alt "아이가 같은 그림책을 다시 가리키는 장면이에요." \
  --hashtags "#다섯살육아" "#그림책추천" "#반복읽기" "#육아팁" "#리틀테일" >/dev/null 2>&1

t "reach.json 이 생긴다" "$([ -f "$d/reach.json" ] && echo yes)" "yes"
t "해시태그 5개" "$(jq '.hashtags|length' "$d/reach.json")" "^5$"
t "첫 댓글이 조립된다" "$(jq -r '.first_comment' "$d/reach.json")" "#리틀테일"
t "alt 가 담긴다" "$(jq -r '.alt' "$d/reach.json")" "그림책"

out=$(python3 scripts/make-reach.py "$d" --keywords "다섯 살 그림책" --alt "설명" \
  --hashtags "#하나" "#둘" 2>&1); rc=$?
t "해시태그 2개는 거부" "$rc" "^[1-9]"

out=$(python3 scripts/make-reach.py "$d" --keywords "없는키워드" --alt "설명" \
  --hashtags "#하나" "#둘" "#셋" 2>&1); rc=$?
t "캡션에 없는 키워드는 거부" "$rc" "^[1-9]"

[ $FAIL -eq 0 ] && echo "전부 통과" || echo "실패 있음"
exit $FAIL
```

- [ ] **Step 2: 실패를 확인한다**

Run: `chmod +x scripts/make-reach.test.sh && ./scripts/make-reach.test.sh`
Expected: FAIL — `can't open file 'scripts/make-reach.py'`

- [ ] **Step 3: 최소 구현을 쓴다**

`scripts/make-reach.py`:

```python
#!/usr/bin/env python3
"""도달 패키지 생성 — reach.json.

인스타 추천은 해시태그 메타데이터가 아니라 **캡션 키워드·화면 텍스트**로 콘텐츠를 분류한다
(EXTERNAL-FACTS, 2026-08-15 확인). 그래서 키워드가 캡션 안에 실제로 들어 있어야 의미가 있다 —
reach.json 에만 적고 캡션엔 없으면 아무 일도 일어나지 않는다. 그걸 여기서 막는다.

해시태그는 도달 레버가 아니라 라벨이다(ADR-0014). 3~5개만 받는다.
"""
import argparse
import json
import os
import sys

MIN_TAGS, MAX_TAGS = 3, 5


def caption_body(folder):
    path = os.path.join(folder, "caption.txt")
    if not os.path.exists(path):
        sys.exit(f"❌ caption.txt 가 없습니다: {path}")
    return open(path, encoding="utf-8").read().split("\n—\n")[0].strip()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("folder")
    ap.add_argument("--keywords", nargs="+", required=True,
                    help="캡션 본문에 실제로 들어 있는 검색어")
    ap.add_argument("--alt", required=True, help="대체 텍스트 — 장면을 해요체로 묘사")
    ap.add_argument("--hashtags", nargs="+", required=True,
                    help=f"첫 댓글용 니치 해시태그 {MIN_TAGS}~{MAX_TAGS}개")
    a = ap.parse_args()

    if not (MIN_TAGS <= len(a.hashtags) <= MAX_TAGS):
        sys.exit(f"❌ 해시태그는 {MIN_TAGS}~{MAX_TAGS}개입니다 (받음 {len(a.hashtags)}개) — ADR-0014")

    bad = [t for t in a.hashtags if not t.startswith("#")]
    if bad:
        sys.exit(f"❌ '#' 로 시작하지 않는 태그: {bad}")

    body = caption_body(a.folder)
    missing = [k for k in a.keywords if k not in body]
    if missing:
        sys.exit(
            f"❌ 캡션에 없는 키워드: {missing}\n"
            f"   추천 분류는 캡션 본문을 읽습니다. 키워드를 질문 문장 안에 자연스럽게 넣으세요.\n"
            f"   캡션 본문: «{body}»"
        )

    data = {
        "keywords": a.keywords,
        "alt": a.alt,
        "hashtags": a.hashtags,
        "first_comment": " ".join(a.hashtags),
    }
    out = os.path.join(a.folder, "reach.json")
    with open(out, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, indent=1)
        f.write("\n")
    print(f"✅ {out}")


if __name__ == "__main__":
    main()
```

- [ ] **Step 4: 테스트가 통과하는지 확인한다**

Run: `./scripts/make-reach.test.sh`
Expected: `전부 통과`

- [ ] **Step 5: `check-slides.py`에 규칙 17·18을 넣는다**

`scripts/check-slides.py`의 규칙 12 블록 **바로 뒤**, `return fails, warns, manual` **앞**에 추가:

```python
    # 17~18. 도달 패키지 (ADR-0014 · 2026-08-15 신설)
    #   게시물이 사람에게 닿을 경로가 하나도 없어 3편의 도달이 0이었다. 그 경로를 여기서 강제한다.
    rf = os.path.join(folder, "reach.json")
    if not os.path.exists(rf):
        fails.append("N 도달: reach.json 이 없습니다 (make-reach.py 로 만듭니다)")
    else:
        reach = json.load(open(rf, encoding="utf-8"))
        n = len(reach.get("hashtags", []))
        if not (3 <= n <= 5):
            fails.append(f"N 도달: 해시태그 {n}개 — 3~5개입니다 (ADR-0014)")
        if not reach.get("alt", "").strip():
            fails.append("N 도달: alt(대체 텍스트)가 비어 있습니다 — 검색 표면입니다")
        # 18. 키워드가 캡션에 실제로 들어 있는가.
        #   reach.json 에만 적고 캡션에 없으면 추천 분류에 아무 영향이 없다.
        cap_body = ""
        if os.path.exists(cf):
            cap_body = open(cf, encoding="utf-8").read().split("\n—\n")[0]
        for kw in reach.get("keywords", []):
            if kw not in cap_body:
                fails.append(f"N 도달: 키워드 «{kw}» 가 캡션 본문에 없습니다")
        if not reach.get("keywords"):
            fails.append("N 도달: 키워드가 0개입니다 — 추천 분류가 캡션을 읽습니다")
```

`json`은 `check-slides.py:18`에 이미 import 돼 있다 — 추가하지 않는다.

- [ ] **Step 6: 규칙 17·18 테스트를 넣는다**

`scripts/check-slides.test.sh`에 추가:

```bash
echo "── 규칙 17~18 (도달 패키지)"
d="$(mk reachN)"
out=$(python3 scripts/check-slides.py "$d" 2>&1 || true)
t "reach.json 없으면 실패" "$out" "N 도달"

d="$(mk reachN)"
cat > "$d/reach.json" <<'J'
{"keywords":["아이가 그렇게 말하면"],"alt":"장면 설명이에요.",
 "hashtags":["#하나","#둘","#셋"],"first_comment":"#하나 #둘 #셋"}
J
out=$(python3 scripts/check-slides.py "$d" 2>&1 || true)
t "정상 reach.json 은 통과" "$(echo "$out" | grep -cE '1[78] 도달')" "^0$"

d="$(mk reachN)"
cat > "$d/reach.json" <<'J'
{"keywords":["캡션에 없는 말"],"alt":"장면 설명이에요.",
 "hashtags":["#하나","#둘","#셋"],"first_comment":"#하나 #둘 #셋"}
J
out=$(python3 scripts/check-slides.py "$d" 2>&1 || true)
t "캡션에 없는 키워드는 실패" "$out" "N 도달"
```

- [ ] **Step 7: 전체 테스트를 돌린다**

Run: `./scripts/check-slides.test.sh && ./scripts/make-reach.test.sh && ./scripts/log-post.test.sh`
Expected: 셋 다 `전부 통과`

- [ ] **Step 8: allow 목록 갱신 + 커밋**

`.claude/settings.json`에 `"Bash(python3 scripts/make-reach.py:*)"` 추가 후:

```bash
git add scripts/make-reach.py scripts/make-reach.test.sh scripts/check-slides.py \
        scripts/check-slides.test.sh .claude/settings.json
git commit -m "feat: 도달 패키지 — 캡션 키워드·대체 텍스트·첫 댓글 해시태그"
```

---

## 🔍 구간 2 검수 (리뷰어)

**T4–T6을 마친 뒤 실행한다.**

```
/code-review high
```

**리뷰어가 판정할 것:**
1. `log-post.sh`의 중복 판정이 슬러그 부분일치로 오탐하지 않는가 (탭 구분자를 쓰는 이유)
2. 규칙 18의 캡션 본문 절단(`split("\n—\n")`)이 규칙 11과 같은 기준인가 — 두 곳이 갈리면 조용히 어긋난다
3. `make-reach.py`가 `reach.json`을 덮어쓸 때 기존 값을 잃지 않는가
4. 테스트가 **진짜 실패를 잡는가** — 구현을 일부러 망가뜨렸을 때 빨간불이 켜지는지 확인

**통과 기준:** 🔴 발견 0건. 있으면 해당 태스크로 되돌아간다.

---

# 구간 3 — 실측 (T7–T9)

## Task 7: 재고 12편에 도달 패키지 적용

**Files:**
- Create: `output/approved/*/reach.json` · `output/drafts/*/reach.json` (편당 1개)
- Modify: `output/*/caption.txt` (키워드가 없는 편만)

**Interfaces:**
- Consumes: `scripts/make-reach.py`(T6) · `scripts/check-slides.py` 규칙 17·18(T6)
- Produces: 12편 전부 `check-slides.py` 통과. T9의 게시 대상이 된다

- [ ] **Step 1: 편마다 캡션 질문에 검색어를 심는다**

지금 캡션은 검색어가 0개다. 예:

```
❌ 아이가 또 같은 책을 가져오면 뭐라고 하세요?
✅ 다섯 살 아이가 또 같은 그림책만 가져오면 뭐라고 하세요?
```

**규칙:** 질문 문장 안에 **연령대 또는 상황어**가 자연스럽게 들어가야 한다.
80자 상한·물음표 하나·해요체는 그대로 지킨다. 억지로 끼워 넣어 문장이 어색해지면
그 편은 키워드를 하나만 넣는다 — **자연스러움이 먼저다.**

- [ ] **Step 2: 편마다 해시태그 5개를 고른다**

니치 5만~50만 규모. 후보는 `meta.json`의 `pillar`·`subtopic`에서 뽑는다.
브랜드 태그 `#리틀테일`을 항상 마지막에 넣는다.
**실제 규모는 T8에서 확인한다** — 지금은 후보로 둔다.

- [ ] **Step 3: 편마다 실행한다**

```bash
for d in output/approved/*/ output/drafts/*/; do
  [ -f "$d/caption.txt" ] || continue
  echo "=== $d"
done
```
목록을 보고 한 편씩 `make-reach.py`를 돌린다. 키워드·alt·태그는 편마다 다르므로
일괄 자동화하지 않는다 — 여기는 판단이 들어가는 자리다.

- [ ] **Step 4: 전수 검증**

Run:
```bash
for d in output/approved/*/ output/drafts/*/; do
  [ -f "$d/slides.json" ] || continue
  python3 scripts/check-slides.py "$d" --quiet || echo "❌ $d"
done
```
Expected: `❌` 출력 0건

- [ ] **Step 5: 커밋**

```bash
git add output/approved output/drafts
git commit -m "content: 재고 12편에 도달 패키지 적용 — 키워드·대체 텍스트·해시태그"
```

---

## Task 8: 니치 태그 볼륨 확인 👤

**담당: 주은님.** 인스타 앱에서만 보이는 값이라 대신 할 수 없다.

- [ ] **Step 1: 후보 목록을 만들어 전달한다**

T7에서 쓴 해시태그를 중복 제거해 하나의 목록으로 만들고, 주은님께 보낸다.
**요청은 한 번에 묶는다** — 나눠 부탁하지 않는다.

- [ ] **Step 2: 규모를 받아 걸러낸다**

받은 숫자로 분류한다:
- **5만 미만** → 니치는 맞지만 너무 작다. 유지하되 5개 중 1~2개까지만
- **5만~50만** → ✅ 목표 구간. 여기가 대부분이어야 한다
- **50만 초과** → 광범위 태그. 이득이 0이니 **뺀다**

- [ ] **Step 3: `reach.json`을 갱신하고 재검증한다**

Run: `for d in output/approved/*/; do python3 scripts/check-slides.py "$d" --quiet || echo "❌ $d"; done`
Expected: `❌` 0건

- [ ] **Step 4: 커밋**

```bash
git add output/approved output/drafts
git commit -m "content: 해시태그를 실측 규모로 교체 — 50만 초과 광범위 태그 제거"
```

---

## Task 9: 도달 실측 게이트 🔴

**이 계획의 판정 지점이다.** 여기 결과로 다음 계획이 갈린다.

- [ ] **Step 1: 대조군을 확보한다**

기존 3편의 **도달 숫자**를 인사이트에서 확인해 기록한다.
`0`이면 `0`으로 적는다 — 이게 대조군이다.

- [ ] **Step 2: 3편을 게시한다 👤**

도달 패키지가 붙은 편으로 **주 3회 리듬대로** 올린다. 편마다:
1. 캐러셀 업로드 (캡션은 `caption.txt` 그대로)
2. **대체 텍스트에 `reach.json`의 `alt`를 넣는다** (고급 설정 → 대체 텍스트)
3. **첫 댓글에 `reach.json`의 `first_comment`를 붙인다**
4. `./scripts/log-post.sh <슬러그>` 실행

- [ ] **Step 3: 72시간 뒤 도달을 확인한다 👤**

편별 **도달 · 노출 · 저장 · 공유 · 프로필 방문**을 인사이트에서 캡처해 전달한다.
분석과 기록은 제가 합니다.

- [ ] **Step 4: 판정한다**

| 결과 | 뜻 | 다음 |
|---|---|---|
| **도달 > 0** | 발견 표면이 원인이었다 | ✅ 게이트 통과 → 다음 계획(구간 B·C — 릴스 재설계·벤치마크 이식) |
| **여전히 0** | 원인이 다른 데 있다 | 🔴 2차 원인 분석 — 계정 제한·게시 방식·API 상태. **콘텐츠를 고치지 않는다** |

> 🔴 **도달이 0인 채로 다음 계획을 쓰지 않는다.** 이 게이트를 건너뛰면 나머지 45개 태스크가
> 전부 허공에 대고 하는 일이 된다.

- [ ] **Step 5: 결과를 기록한다**

`data/insights/2026-08-{날짜}.json`에 편별 지표를 남기고,
`docs/EXTERNAL-FACTS.md`의 "미검증" 표에서 판정된 항목을 옮긴다.

```bash
git add data/insights output/posted.log docs/EXTERNAL-FACTS.md
git commit -m "data: 도달 실측 — 도달 패키지 적용 후 첫 지표"
```

---

## 완료 판정

이 계획이 끝났다고 말하려면 아래가 전부 참이어야 한다.

- [ ] `./scripts/check-slides.test.sh` · `make-reach.test.sh` · `log-post.test.sh` 전부 통과
- [ ] 재고 12편 전부 `check-slides.py` 통과 (규칙 17·18 포함)
- [ ] `output/posted.log`에 게시 이력이 실제로 쌓여 있다
- [ ] 구간 1·2 리뷰어 검수 통과
- [ ] **T9 게이트 판정이 나왔다** — 통과든 실패든 근거 숫자와 함께

> `verification-before-completion`을 따른다 — **명령을 실제로 돌린 출력**을 보고 말한다.
> "코드가 맞아 보임"은 증거가 아니다.
