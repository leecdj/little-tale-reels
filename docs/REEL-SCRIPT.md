# REEL-SCRIPT — 릴스 대본 포맷 (`storyboard.json`)

> **이 문서는 필드 사전이다.** 어떤 필드가 있고 무엇을 담는지만 적는다.
> 개정 **2026-08-18** — 길이·정지 예산([ADR-0032](decisions/_archive/0032-reel-runtime-budget-measured-on-mp4.md)) · 화자 축([ADR-0033](decisions/_archive/0033-reel-speaker-axis-one-voice-per-episode.md)) · 자극 4종([ADR-0034](decisions/_archive/0034-reel-stimulus-four-devices.md))
> 개정 **2026-09-01** (통폐합) — `sec` 상한([ADR-0132](decisions/0132-clip-duration-from-dialogue.md)) · `coverSec` 부활([ADR-0129](decisions/_archive/0129-viewer-feedback-structural-fixes.md) §8) · 로테이션 폐기([ADR-0077](decisions/0077-format-chosen-by-topic-not-rotation.md)) · `dad` 화자 · CTA 문구 포인터화
>
> 🔴 **왜 그렇게 쓰는가는 여기 없다** — 권위가 갈리면 둘 다 못 믿게 된다:
> - **문법·구조·자막** → [`REEL-GRAMMAR.md`](REEL-GRAMMAR.md) (릴스 문법 v2)
> - **기계 계약** → `scripts/check-storyboard.py` (규칙 본문 · 테스트 `check-storyboard.test.sh`)
> - **CTA 문구** → [`REEL-CTA-VARIANTS.md`](REEL-CTA-VARIANTS.md) · [ADR-0009](decisions/_archive/0009-cta-v3-three-blocks-launch-teaser.md)
> - **화풍·캐스팅** → [ADR-0007](decisions/_archive/0007-art-style-flat-cartoon-fixed-casting.md) · [ADR-0116](decisions/_archive/0116-style-roulette-and-promise-word.md)/[0118](decisions/_archive/0118-four-styles-soft-flat.md)(화풍 4종 룰렛 · `meta.cast`) · `DESIGN-STANDARD` §6

---

## 1. 스키마

```jsonc
{
  "meta": {
    "title":   "엄마는 내가 없을 때 뭐 해?",   // 편 제목 — 화면에 안 나간다(관리용)
    "concept":  "손바닥 하트로 시간을 눈에 보이게", // 🆕 고른 구성 한 줄 (40자 이하)
    "takeaway": "시계 대신 손바닥에 표시를 남긴다",  // 🆕 부모가 오늘 밤 할 수 있는 것
    "format":  "F1",                           // 🆕 F1 거울 재현 | F2 아이의 논리
    "pillar":  "P2 정서·공감",                 // QUESTIONS.md 기둥
    "theme":   "가족",                         // 밤|성장|가족|자연|마법|모험
    "casting": "엄마",                         // 엄마 | 아빠 — 편당 한 명
    "speaker": "child",                        // child | parent | dad — 한 편 안에서는 하나 (ADR-0033 · dad 는 parent 의 대체, 2026-08-26)
    "coverSec": 0.4,                           // 커버 세그먼트 길이(기본 0.4) — prepend-cover.sh 가 읽는다 (ADR-0129 §8)
    "landing": "research",                     // 🆕 착지 = 연구 구간 (ADR-0055). landQ·landChoices·landSec·takeaway 금지
    "note":    "제작 메모 (렌더에 안 들어감)"
  },
  "cuts": [
    {
      "n": 0,
      "kind": "scene",              // 유일한 값. 전부 움직이는 장면이다
      "seg":  "H",                  // 🆕 H 훅 | P 약속 | B 본문
      "sec":  2,
      "mirror": true,               // 🆕 부모가 자기 장면을 목격하는 컷인가
      "emotion": "이별",            // card-map.json 키 — pick-card.py 입력
      "card": "family.ep0.bye0.a.webp",   // 캐릭터 참조용 (장면이 아니다)
      "scene":  "어린이집 문 앞. 밀리가 엄마 가디건 자락을 붙잡는다.",
      "motion": "밀리가 옷자락을 더 꽉 쥔다.",   // 필수 — 비면 실패
      "img": "d1.png",              // 생성된 장면. 없으면 card로 자리를 채운다
      "clip": 0,                    // 🆕 어느 클립을 쓰나. 없으면 n 이 클립 번호다.
                                    //    같은 clip 인 인접 컷은 clipFrom 이 0.5초 이상
                                    //    벌어져야 한다 — 이어 붙이면 컷이 아니라 연속 재생이다 (S42)
      "vo": [                       // 자막 = **밀리의 해설**. 문자열이다(화자 없음)
        "그림자가 먼저 도착해 있어"   // 한 줄에 프레임 하나가 렌더된다
      ]
    }
  ],
  "cta": {
    "sec": 4.0,                             // 🔴 4초 고정 (2026-09-22 사장님 — ADR-0032 ④ 의 2.5 를 갈음)
    "variant": "R1",                        // REEL-CTA-VARIANTS.md 순환
    "img": "cta.png",                       // 4:3 장면 — 훅의 고리를 감정으로 닫는다
    "title":   "이런 질문은 늘 갑자기 와요",  // 호명 — 주어는 아이 (변형은 REEL-CTA-VARIANTS)
    "promise": "…",   // 🔴 문구 사본을 여기 안 적는다 — 정본 = check-storyboard.py PROMISE_HISTORY (날짜로 가른다 · ADR-0116 D5) + REEL-CTA-VARIANTS R1~R5
    "follow":  "팔로우하고 받기",             // 고정 (FOLLOW_HISTORY)
    "soft":    "…"    // 🔴 정본 = check-storyboard.py SOFT_HISTORY (ADR-0088 — S16 이 글자 단위로 강제)
  }
}
```

### 필드 하나씩

| 필드 | 값 | 비고 |
|---|---|---|
| `meta.concept` | 40자 이하 한 줄 | `reel-strategist` 3안 중 **고른 것의 요약**. 왜 이 구성이었나가 편에 남는다 |
| `meta.takeaway` | 40자 이하 한 줄 | 🔴 **이 편의 과녁.** 부모가 **오늘 밤 실제로 할 수 있는 것**(§4). 화면에 나가는 문구가 아니라 **콘텐츠 안에 있어야** 한다. 추상 교훈 금지 |
| `meta.format` | `F1` \| `F2` \| `F3` \| `SC` (`S11`) | 🔴 **형식은 주제가 고른다** ([ADR-0077](decisions/0077-format-chosen-by-topic-not-rotation.md) · GRAMMAR §6 표) — 이력은 안 본다. ~~로테이션 `F3→F1→F3→F2`~~ 는 폐기 |
| `meta.speaker` | `child` \| `parent` \| `dad` | **한 편 안에서는 하나.** 「둘 다」는 없다 (ADR-0033 · `S44`~`S46`). `dad` 는 parent 의 **대체**(2026-08-26 신설 · `SPEAKERS`) |
| `meta.coverSec` | 초 (기본 `0.4`) | 🆕 커버(훅썸네일) 세그먼트 길이 — `prepend-cover.sh` 가 읽어 `reel.mp4` **앞에 붙인다.** 합성 체인의 필수 마지막 단계 (ADR-0129 §8 · ADR-0138) |
| `meta.landing` | `research` (2026-08-24~) | 🆕 착지 카드 폐지 — **연구 구간이 겸한다** (ADR-0055 · `S31`·`S59`). `landQ`·`landChoices`·`landSec`·`takeaway` 가 남으면 반려한다. 옛값 `open`·`resolved` 는 재고 전용 |
| `meta.ending` | `full` (기본) \| `punch` | 🆕 **꼬리 전체를 켜고 끈다** ([ADR-0626](decisions/0626-the-tail-is-all-of-it-or-none-of-it.md) · `S131` 하드). `full` = 닫는 커튼 + CTA 엔드카드 + 엔딩곡. `punch` = **전부 없이** 펀치 클로즈업에서 끝 — 그때 `curtainCloseSec: 0` 을 **명시**하고 `cta` 블록을 통째로 지우고 `sayCard` 를 켜지 않는다(셋이 한 묶음이다). 🔴 `parentLine` 은 **지우지 않는다**(캡션 💡 와 `S101` 면제가 쓴다). 안 적으면 `full` — 재고 불변 |
| `meta.tailHoldSec` | 초 `0`~`2` (기본 `0.5`) | 🆕 `ending: "punch"` 전용 — 마지막 프레임을 그만큼 들고 끝낸다(`compose-reel-v2.sh` 맨 끝 · `tpad`+`apad`). 커튼도 카드도 없어 영상이 **뚝** 끊기므로 그 0.5초가 「끝났다」는 신호 전부다. 🔴 컷 `sec` 에 더하지 않는다 — 더하면 「클립 ≥ 컷」 검사가 멀쩡한 클립을 반려한다(ADR-0626 ⓓ) |
| `cuts[].rcard` | `true` | 🆕 연구 컷 표시. 리스트 판·SC 비트 시트·`motion`·클립 굽기에서 **전부 빠진다** (ADR-0043 §5 · ADR-0055) |
| `cuts[].clip` | 정수 (기본 = `n`) | 🆕 같은 클립을 쓰는 인접 컷은 `clipFrom` 간격 **≥0.5초**(점프컷). 이어 붙이면 컷이 아니라 연속 재생이다 (`S42`) |
| `cuts[].sec` | **4.5초 이하**(자막판) · **6.0초 이하**(음성판 — 연출 상한, `meta.overLength` 로 예외) · 클립 계획(`clips/.clip-plan.json`) 이하 | 슬로모·tpad 보정은 폐지 — 넘치면 하드 실패 (ADR-0032 ③ · [ADR-0132](decisions/0132-clip-duration-from-dialogue.md) · `S38`·`S40`). ~~3.0초~~ 는 2026-08-18 값 |
| `cuts[].kind` | `scene` 고정 | 제목 카드·해설 프레임은 폐기 |
| `cuts[].seg` | `H` \| `P` \| `B` | 순서는 `H…→P→B…`. 훅 컷 **3초 이하**, 약속은 **5초 안에 시작** |
| `cuts[].mirror` | `true` | 편당 **1개 이상**. 🔴 부모를 **고치는** 컷이 아니다 |
| `cuts[].motion` | 문장 | **필수.** 정지 화면은 정보량이 0이다 |
| `cuts[].vo[]` | 문자열 배열 — 🔴 **폭 상한 숫자를 여기 안 적는다.** 정본 = `check-storyboard.py` 의 `CAP_WIDTH_*` 상수(자막 자리 기반 동적 · ADR-0132 실측으로 이미 한 번 갈렸다) | 🔴 **밀리의 해설**이지 인물 대사가 아니다. `vo[].speaker` 는 폐기 — 화자 표시 없이 편의 화자가 읽는다(줄 전체 인용 «"…"» 만 아이가 읽는다 · ADR-0129 §12) |
| " | 금지 | 마크업(`//` `[[`) — 🔴 `==강조==` 는 **열렸다**(낱말 1개 · 컷당 1 · 편당 3 · ADR-0034 ④) · `…세요`(2인칭 명령) · `아이는`·`부모는`(훈계 주어) · `중요해`·`필요해` |
| `cta.*` | ADR-0009 네 덩어리 | 자막이 아니라 **이야기 밖 엔드카드**. 여기서만 `[[강조]]` 를 쓴다 |

**마크업**: `//` 줄바꿈 · `[[개념]]` 코랄 덩어리는 **CTA에서만**.
🔴 `==강조==` 는 **자막에서도** 쓴다 — 낱말 하나만 코랄, 컷당 1개 · 편당 3개
(ADR-0034 ④ · `S43` · 픽셀 `R11-11`). CTA 에서도 계속 쓴다.

**연출 메모는 화면에 안 나간다**: `scene` · `motion` · `note` (해요체 검사 대상 밖).

---

## 2. 폐기된 필드 — 들고 있으면 계약이 실패시킨다

조용히 무시하면 승인본과 영상이 갈리므로, **전부 하드 실패**다.

| 필드 | 언제 죽었나 | 무엇이 갈음했나 |
|---|---|---|
| `title` · `question` | 2026-08-16 | 제목 카드 폐기. 열린 고리는 훅 컷의 `vo` 자막으로 |
| `board` · `sub` | 2026-08-16 | 해설(칠판) 프레임 폐기. 해설자를 지웠다 |
| `midCta` | 2026-08-08 | 폐기 — 페이오프를 깔고 앉았다 |
| `caption` (`❌` 마커) | 2026-08-16 | `mirror: true` — 장면은 남기되 판결을 안 붙인다 |
| `beat` (기승전결) | 2026-08-16 | `seg`(H·P·B) — 기승전결은 기계가 못 잰다. 🔴 **SC 편은 예외** — `beat` 가 부활했다 ([ADR-0037](decisions/_archive/0037-reel-sitcom-universe-pilot.md) · `S52` 가 존재·순서를 강제) |
| `teacherCommentary` | 2026-08-16 | 해설자 삭제. 착지는 아이의 선택 |
| `vo[].speaker` | 2026-08-16 | 자막이 **해설**로 바뀌었다 — 목소리가 밀리 하나라 화자 표시가 필요 없다 |
| `voice` | 2026-08-08 | `vo[]` 배열 — 대사 한 줄에 프레임 하나 |
| `series`·`index`·`total` | 2026-08-08 | 시즌 진행 바 폐기 — CTA 첫 시선을 우리 사정이 가져갔다 |

> 🔄 **`coverSec` 은 이 표에 있다가 부활했다** (2026-08-18 폐기 → 2026-08-28 부활 ·
> ADR-0129 §8 · ADR-0138). 뜻이 바뀌었다 — 옛것은 «영상 앞 정지», 지금 것은
> «`prepend-cover.sh` 가 앞에 붙이는 훅썸네일 세그먼트 길이»다(§1 필드 표).
> `check-storyboard.py` `DEAD_FIELDS` 에도 없다.

**없어진 규칙도 있다** — 되살리지 말 것:

- **길이 34~42초 고정** → [K15](LESSONS.md)로 기각. 알고리즘은 길이가 아니라 리텐션을 본다
- **`❌`/`✅` 대사쌍 필수** → `mirror` 가 갈음. `❌`는 교정이고, v2는 부모를 안 고친다
- **기승전결 네 박자** → `seg` 로 교체
- **대사 자막** → **해설 자막**. 자막 1종으로는 화자를 못 가른다(릴스 1호에서 실측)

---

## 3. 작성 순서

| | 누가 | 무엇 |
|---|---|---|
| 1 | `make-reel` | **형식은 주제가 고른다** ([ADR-0077](decisions/0077-format-chosen-by-topic-not-rotation.md) · GRAMMAR §6 표) — 직전 편 이력은 안 본다 |
| 2 | " | 주제를 고른다 — **성과 원장부터** 읽고(`rank-performance.py` · ADR-0114 D1), 진입문은 아이의 질문 또는 `TOPICS.md` 부모 고민(속마음 번역 변환 필수 · ADR-0114 D6) |
| 3 | 🆕 `reel-strategist` | **구성 3안** → 👤 **택1**(게이트 ⓪ · 비용 0원). 여기서 대본을 쓰지 않는다 |
| 4 | `reel-writer` | 택1된 구성으로 컷을 펼친다 — `REEL-GRAMMAR` §2·§3·§6 |
| 5 | " | 컷마다 **감정 태그** (`brand/card-map.json` 키) → `pick-card.py` 로 `card` 채움 |
| 6 | " | CTA는 `REEL-CTA-VARIANTS.md`에서 **직전 편 다음 순번** |
| 7 | `make-storyboard.sh` | 계약 검사 + 스토리보드 렌더 → 👤 **승인**(게이트 ①) |

---

## 4. 사람이 반려하는 것

기계가 잡는 것(§1·§2)은 여기 적지 않는다. **눈으로만 보이는 것**만:

- 훅 컷에서 **사건이 일어나지 않는다** — 라벨만 있고 아무 일도 안 생김
- `mirror` 컷이 **진짜 거울이 아니다** — 남 얘기로 읽히거나, 그 부모를 고친다
- 자막이 **밀리가 본 것**으로 안 들린다 — 설명하는 어른 목소리가 섞였다
- 어른이 **자막으로 말한다** — 어른은 몸으로만 등장한다
- 자막이 짧긴 한데 **설명이다** — 재현이 아니라
- 최근 편과 기둥·테마·캐스팅이 겹친다
