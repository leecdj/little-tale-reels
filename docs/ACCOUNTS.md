# ACCOUNTS — 채널별 운영 플랜 (안정 컨텍스트)

> 채널 계정 정보·톤·게시 리듬. 실제 계정 핸들·링크는 확정되면 여기에 채운다.

## 계정 정체성 (2026-08-01 확정)

> 🔴 **간판 문구(이름칸·소개글·링크·하이라이트·핀)의 권위는 여기가 아니다** —
> [`POSITIONING.md`](POSITIONING.md) §5 이고 실물 값은 [`brand/profile.json`](../brand/profile.json) 이다.
> 이 문서는 **채널·핸들·게시 리듬**만 갖는다. 아래 정체성 문장은 CTA `promise` 칸의 값이다.

> # **"아이 속마음을 들려주는 짧은 동화"**

🔴 **표어를 여기 박아 두지 않는다** (2026-09-02 병합 정리). 이 자리는 「매일 밤 한 장」 →
「한 편」 → 현재값으로 **세 번 낡았고**, 그때마다 실물(`PROMISE_HISTORY`)과 갈렸다.
위 문장은 **읽는 사람을 위한 스냅샷**이고 강제되는 정본은 아래 문단이 가리키는 곳이다.

🔴 **「한 장」 → 「한 편」** (2026-08-27 사용자 확정 · [ADR-0116](decisions/_archive/0116-style-roulette-and-promise-word.md) D5) —
발행 단위가 카드 「장」이 아니라 릴스 「편」이 됐다. **강제되는 문구의 정본은
`scripts/check-storyboard.py` 의 `PROMISE_HISTORY`** 이고(날짜별 이력 · [ADR-0088](decisions/_archive/0088-cta-soft-is-the-slogan-dated.md)),
옛 편은 자기 날짜의 값으로 계속 통과한다.

- **왜 이 문구인가**: 정기성(매일) + 시간대(밤 = 재우기 전 동화 시간) + 부담 없음(한 편) + 제품 연결.
- **팔로우를 만드는 건 정기성 약속이다.** "더 보려면 팔로우"는 안 눌린다.
  "매일 밤 올려요 → 내일 것도 놓치지 마세요"가 눌린다.
- 모든 카드뉴스 CTA(`promise`)에 이 정체성을 넣는다.

> ⚠️ **약속은 지켜야 신뢰가 된다.** 매일이 부담되면 **"평일 매일"**로 축소하되,
> 문구도 같이 바꾼다. 지키지 못할 약속이 가장 빨리 언팔을 부른다.

## 채널

| 채널 | 상태 | 주 산출물 | 링크 전략 |
|------|------|----------|----------|
| 인스타그램 | ✅ **운영 중** (2026-08-03 개설 · 게시 실측 있음) | **릴스** — 카드뉴스 트랙은 중단([ADR-0152](decisions/_archive/0152-cardnews-track-paused.md)) | 프로필 링크 + **캡션** |
| 스레드 | ✅ **운영 시작** — 10편 예약 완료, **첫 발행 2026-09-04(금) 20:00** | **원글 + 자답 체인** ([`THREADS.md`](THREADS.md)) | 본문 링크 가능 |
| 틱톡 | 계획 (계정 미개설) | 숏폼 영상 (다음 단계) | 프로필 링크 + 캡션 |

🔴 **「고정 댓글」은 없다** — 첫 댓글은 [ADR-0087](decisions/_archive/0087-first-comment-abolished-caption-carries-it.md)(2026-08-27)이
폐지했고 그 내용은 캡션이 진다. `comment.txt` 가 없는 것이 정상이다.

## 계정 핸들 / 링크

### 🔴 인스타는 **두 계정**이다 — 언어로 갈린다 (2026-09-02 사용자 확정)

🔴 **2026-09-21 — 한국 계정 핸들이 바뀌었다** (사장님 확정):
**`@littletale_official` → `@littletale.kids`**. 🔴 **채널 ID 는 그대로다**(`BUFFER_CHANNEL_IG_KR…`) —
바뀐 것은 «핸들»이지 «계정»이 아니다. 그리고 **영어 계정은 안 쓴다**(사장님:
「영어 계정은 안 할 거야」 · 영문 트랙은 ADR-0348 로 이미 보관).

🔴 **그래서 이 표가 한동안 «두 계정에 같은 핸들»로 읽힌다** — 옛 영어 계정이 그 핸들을
쓰고 있었기 때문이다. 인스타 핸들은 유일하므로 **지금 `@littletale.kids` 는 한국 계정 하나뿐**이다.
아래 영어 줄은 **쓰지 않는 채널의 기록**으로만 남긴다.

| 언어 | 핸들 | 버퍼 채널 변수 | 편 폴더 |
|---|---|---|---|
| 한국어 | **`@littletale.kids`** (2026-09-21 변경 · 옛 `@littletale_official`) | `BUFFER_CHANNEL_ID` | `output/drafts/…` |
| ~~영어~~ | 🔴 **안 쓴다** (2026-09-21) — 옛 핸들 기록만 남긴다 | `BUFFER_CHANNEL_ID_EN` | `output/en/…` |

🔴 **2026-09-21 19:36 — 사장님이 ① 로 확정했다: 「기존 계정 이름만 바꾼 거」.**
그래서 **이사는 없다.** 아래 편집장 세션(같은 날 낮)의 «`.kids` 로 옮긴다» 계획은
**전제가 틀렸다** — 옮길 곳이 이미 우리 계정이 아니라 **옛 영어 계정**이다.

| 무엇 | 실제 |
|---|---|
| 한국 계정 | **`BUFFER_CHANNEL_IG_KR`** — 인스타 사용자명이 `@littletale_official` → **`@littletale.kids`** 로 바뀌었다 |
| Buffer 표시명 | 🔴 **아직 `littletale_official` 이다** — Buffer 가 옛 이름을 들고 있을 뿐이다. 재연결하면 따라온다 |
| `BUFFER_CHANNEL_IG_EN_OLD` | **옛 영어 계정.** 표시명이 `littletale.kids` 라 **헷갈리기 딱 좋다.** 안 쓴다 |

🔴 **그래서 「Buffer 채널 목록에서 `littletale.kids` 를 고른다」가 제일 위험한 동작이다** —
그 이름으로 뜨는 건 **옛 영어 계정**이고, 진짜 한국 계정은 아직 옛 이름으로 떠 있다.
👉 **이름을 보지 말고 ID 를 본다: 한국 = `BUFFER_CHANNEL_IG_KR…`.**

---

### 📎 아래는 같은 날 낮 편집장 세션의 실측·결정이다 (기록으로 남긴다)

그 세션이 본 것은 **사실이다** — 두 채널이 따로 살아 있고, `.kids` 채널은 API 권한이 없다.
틀린 것은 «한국 발행을 그쪽으로 옮긴다»는 **결론**뿐이다(사장님 ① 확정으로 취소).

```
instagram  littletale.kids       BUFFER_CHANNEL_IG_EN_OLD   ← 옛 영어 계정 · 글 0건
instagram  littletale_official   BUFFER_CHANNEL_IG_KR   ← 한국(현행) · 76건
threads    littletale.kids       BUFFER_CHANNEL_THREADS   ← 2026-10-16 정정 · 옛 채널 BUFFER_CHANNEL_THREADS_OLD… 은 2026-10-06 연결 끊김 (Aside(사용자가 쓰는 다른 AI 개발 환경 · 사람이 아님) 확인)
```

```
posts(filter:{channelIds:["BUFFER_CHANNEL_IG_EN_OLD…"]})  → ERR: Actor can not access the specified channels.
channel(id:"BUFFER_CHANNEL_IG_EN_OLD…")                   → {name: littletale.kids, isDisconnected: false}   ← 읽기는 된다
```

🔴 **채널 «목록»에는 뜨는데 그 채널의 글은 못 읽는다.** 이 키의 actor 에게 그 채널 권한이 없다.
→ ① 확정으로 **이 권한은 필요 없어졌다.** 다만 `docs/USER-TASKS.md` 에 남긴 «권한 확인» 항목은
**Buffer 표시명 갱신(재연결)**으로 바꿔 두면 다음 사람이 안 헤맨다.

⚠️ 과거 기록(`docs/audits/*` · `docs/LESSONS.md` · 이미 나간 편의 `caption.txt`)은 **고치지 않는다.**
그때 실제로 그렇게 나갔다.

⚠️ 앱 랜딩(`wonder-words-ai` `src/lib/businessInfo.ts` · PR #1493)이 `@littletale.kids` 를
가리키게 바뀐 것은 **① 기준으로 맞다** — 사용자명이 그거니까.

---

**버퍼 채널 ID** (2026-09-02 실측 · `channels` 조회 · 🔴 **ID 는 2026-09-21 에도 안 바뀌었다**):

| 계정 | 서비스 | 채널 ID |
|---|---|---|
| **`@littletale.kids` (한국 · 현행)** | 인스타 | **`BUFFER_CHANNEL_IG_KR`** |
| ~~영어 계정~~ (안 씀) | 인스타 | `BUFFER_CHANNEL_IG_EN_OLD` |
| ~~`@littletale.kids` (한국)~~ **스레드 — 2026-09-29 폐지** | 스레드 | ~~`BUFFER_CHANNEL_THREADS_OLD`~~ |

🔴 **스레드 Buffer 자동 발행은 2026-09-29 에 폐지됐다 — 스레드는 Aside 가 직접 발행한다.**
그날 이 채널의 예약 **10건을 지웠다**(발행분 21건은 기록으로 남겼다). **되살리지 않는다** —
`scripts/_threads_retired.py` 가 적재 스크립트를 거부한다. 근거는 `CLAUDE.md` · `docs/THREADS.md` 머리말.
👉 **채널 한도(무료 3)를 세는 아래 계산은 이제 인스타 둘만 해당한다.**

🔴 **핸들로 채널을 고르지 마라 — ID 로 고른다.** 2026-09-21 에 카드뉴스 1화를 올리다
이 함정 바로 앞에서 멈췄다: `publish-buffer.sh` 를 `--channel` 없이 돌렸는데, 자동조회가
«첫 인스타 채널»(영어)을 집는다는 아래 경고가 그대로 살아 있었다. **Buffer 의 rate limit 이
막아 줘서** 영어 계정 큐에 안 꽂혔다 — 기계가 아니라 운이 막은 것이다.
👉 **올릴 때는 언제나 `--channel BUFFER_CHANNEL_IG_KR`** 를 명시한다.

**조직 ID**: `BUFFER_ORG_ID` (2026-09-04 실측)

🔴 **채널이 셋이 됐다 — 무료 플랜 한도(3)에 딱 찼다.** 영문 스레드를 열면 **4채널이라 유료**
(Essentials $X~6/월 · 채널당 과금). 열기 전에 결정이 필요하다.

✅ **스레드 채널이 인스타 자동조회를 오염시키지 않는다** — `publish-buffer.sh` 의 폴백은
`select(.service|ascii_downcase|test("instagram"))` 로 거르므로 `threads` 는 애초에 후보에 안 든다.
그래도 스레드에 올릴 때는 **`--channel BUFFER_CHANNEL_THREADS` 으로 명시**한다(위 🔴 와 같은 이유). 🔴 옛 ID `BUFFER_CHANNEL_THREADS_OLD…` 는 2026-10-06 에 끊긴 채널이다 — 2026-10-16 Aside 확인으로 현행값으로 고쳤다.

🔴 **자동조회는 영어 계정을 먼저 집는다** — 2026-09-02 실측에서 `channels` 응답 순서가 `littletale.kids` → `littletale_official` 이었다. `publish-buffer.sh` 는 `--channel` 도 `BUFFER_CHANNEL_ID` 도 없으면 **«첫 인스타 채널»**을 쓰므로, 그대로 올리면 한국 영상이 영어 계정 큐에 꽂히고 **에러가 안 난다.** 라우팅(PR #113 계열)이 머지되기 전에는 **반드시 `--channel <위 ID>` 로 명시**한다.

🔴 **핸들이 여기 적히기 전까지 레포 어디에도 `littletale.kids` 가 없었다** (2026-09-02 전수 검색 0건).
라우팅이 환경변수 두 개로만 갈려 있어서 **「어느 채널 ID 가 어느 계정인가」가 사람 머릿속에만**
있었다 — 그 상태로 채널 ID 를 한 번 잘못 넣으면 한국 영상이 영어 계정에 올라가고 **에러가 안 난다.**

🔴 **배선의 권위는 `scripts/publish-buffer.sh` 다.** 언어는 **폴더와 대본(`meta.lang`)이 둘 다**
말해야 하고(하나만 보면 「영문 폴더에 든 한국어 대본」을 못 잡는다), 영문 편에 `BUFFER_CHANNEL_ID_EN`
이 없으면 **자동조회로 폴백하지 않고 멈춘다** — 자동조회는 «첫 인스타 채널»을 집어서 영문 편이
한국 계정 큐에 꽂히고 에러가 안 나기 때문이다.
⚠️ **이 배선은 `feat/en-localization`(PR #113 계열)에 있다.** 그 PR 이 머지되기 전의 `main`
스크립트는 여전히 «첫 인스타 채널»을 집는다 — 그 사이에는 `--channel` 로 명시하거나
`.env` 의 `BUFFER_CHANNEL_ID` 를 확인하고 올린다.

- 스레드: **`@littletale_official`** (인스타 한국 계정과 같은 핸들 · 2026-09-04 Buffer 로 연결 확인).
  🔴 Buffer 가 스레드를 받으려면 **계정이 공개 + 인스타 연동**이어야 한다 — 연결됐다는 건 둘 다 충족했다는 뜻이다.
- 틱톡: `(TBD)`
- 프로필 랜딩 링크: `(TBD — Little Tale 무료 체험 URL + UTM)`
  → 🔴 **없는 동안은 비워 둔다.** 아무 데나 거는 것보다 낫고, 그래서 소개글 넷째 줄의
    «행동 하나»가 팔로우다. 링크가 서면 `brand/profile.json` 의 `link.state` 와
    소개글 4줄이 **같이** 움직인다 (ADR-0156 D6).

> ⚠️ 2026-08-08까지 이 절이 `(TBD)`로 남아 `USER-TASKS.md`(U2 완료)와 어긋나 있었다.
> "계정이 없다"는 오판이 실제로 났다 — 계정 상태의 권위는 **여기 한 곳**이다.

## 게시 리듬 — 🔴 **여기가 정본이 아니다**

**슬롯의 정본은 기계 배선 `scripts/next-slot.py`** 다(월~금 20:00 KST · 릴스 비연속 · 큐 상한).
숫자를 산문에 복제하지 않는다 — 옛 「주 3~5회」가 `COST.md`·`next-slot.py` 와 세 값으로
갈려 있었다(2026-09-01 정정 · 통폐합 감사 p1-process #9).

- 발행은 **Buffer 가 한다 — 맥과 무관하다.** 확정은 챗에서([ADR-0029](decisions/_archive/0029-confirm-in-chat-telegram-executes.md)).
- 🔴 **[확인 필요]** — [ADR-0115](decisions/0115-cover-scrim-mid-and-gemini-copy.md) D4 는
  「발행 리듬 = **매일 밤, 당분간 2~3편/일**」이라고 정했는데 `next-slot.py` 는 **월~금 20:00 한 슬롯**이다.
  결정과 기계가 다르다 — 어느 쪽이 현행인지는 사용자 판정이 필요하다.

## 캡션·해시태그 — 규격은 여기 없다

🔴 **캡션 규격의 유일한 권위는 [`CAPTION-COMMENT.md`](CAPTION-COMMENT.md)** 다
(`scripts/check-comment.py` 가 기계로 본다). 이 문서는 **계정 상태**만 진다.

해시태그만 짚어 두면: **캡션 맨 끝에 3~5개**다
([ADR-0031](decisions/_archive/0031-hashtags-in-caption.md), 2026-08-18 — [ADR-0014](decisions/_archive/0014-hashtags-first-comment.md) 승계).

> 🔴 **2026-09-01 정정.** 이 절이 「캡션에 해시태그를 쓰지 않는다 … 규칙 12가 하나라도 있으면
> 실패시킨다」로 남아 **기계 게이트와 정반대를 가르치고 있었다.** 실제 `check-slides.py` 규칙 12는
> 「ADR-0031 이후 편은 캡션 맨 끝에 3~5개」다. 규격을 두 곳에서 말하면 한 곳은 반드시 낡는다 —
> 그래서 여기서는 말하지 않고 가리키기만 한다(PRINCIPLES **P1·P2** · 통폐합 감사 p1-caption #18).

## 캐러셀 음원 (2026-08-07 신설)

**소리도 브랜드다.** 고르는 규칙과 후보는 `make-cardnews` **Phase 4-7**,
편별로 실제 고른 곡은 `output/*/meta.json` 의 `music` 필드에 남는다.

- 무가사(연주곡) 우선 · 60~80 BPM · 시작 3초가 조용한 곡 · 매 편 다른 곡, 같은 결
- 🔴 **인스타 음원 라이브러리는 계정 유형에 따라 다르다.** 비즈니스/크리에이터 계정은
  상업 음원이 안 뜰 수 있다 — **앱에서 사람이 확인한다.** 추측으로 확정하지 않는다(절대룰 7).
