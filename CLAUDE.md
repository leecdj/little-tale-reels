# Little Tale 마케팅 — 작업 계약 (always-on kernel)

> 성격: 매 세션 로딩되는 브랜드 커널 + 하네스 포인터. 상세는 `docs/`가 진실.
> 제품 정의 원본: `../wonder-words-ai/docs/PRODUCT.md` (상충 시 제품 원본이 우선).

## 무엇을 하는 곳인가
인기 육아·아동 콘텐츠의 **후킹 포맷만 벤치마킹**해, Little Tale 브랜드의 **오리지널
카드뉴스/영상**을 반자동으로 제작하는 콘텐츠 공장. **목표 = 기능 소개가 아니라 팔로워 성장 → 자연 유입.**

## 제품 한 줄
Little Tale = 4~8세 아이가 AI와 대화하며 자기만의 동화책을 직접 만드는 서비스. 구매자=부모, 사용자=아이.


## North Star (판정 기준)
> **"동화를 읽는 아이에서, 동화를 만드는 아이로."**
🔴 **North Star 는 «만들 이유»가 아니라 «버릴 이유»다** — 수요·근거로 선 주제를 떨어뜨릴 수는 있어도,
North Star 에 가깝다는 이유로 **근거 없는 주제를 올리지 않는다.** 말로 집어넣지도 않는다 — 장면이 그쪽이면 됐다.
🔴 **주제는 성과 원장부터다** (`python3 scripts/rank-performance.py`) — 외부 수요는 실측 없는 축의 탐색용이다.
🔴 **관문은 셋이고 따로 판정한다 — ①도달 ②체류 ③팔로우.** 실측에서 한 편이 둘 이상 1등한 적이 없다.
   체류는 팔로우의 대리지표가 **아니다**(기각 `T21`).
→ 합격선·표본·만료의 권위는 [`docs/SCORECARD.md`](docs/SCORECARD.md) (`C12`·`C18`) · [ADR-0439](docs/decisions/0439-three-gates-and-whose-side-the-title-takes.md)

## 절대룰 (모든 산출물에 강제)
1. **해요체 하나로. 합니다체 금지.** 선언문·CTA도 예외 없다. 한 문단에 두 어투 섞기 = 최악. (제품 확정 2026-08-01)
2. **제품 직접 광고 금지.** 콘텐츠 본문은 100% 가치·후킹. 제품은 **맨 끝 CTA에서만** (카드뉴스=마지막 1장, 영상=엔드카드).
3. **CTA 1순위 = 팔로우** (지금은 오디언스 성장 단계). 제품 링크는 소프트 2순위, 혜택 프레이밍. CTA 최대 2개.
4. **먹힌 구조는 이식한다. 산출물은 복제하지 않는다.** 훅 유형·컷 순서·감정 곡선·문형 뼈대까지
   가져오되, 문장·이미지·클립을 그대로 쓰지 않는다(도달이 깎이고 법적 노출이 있다).
   **공개·로그아웃 자동 취득은 한다. 로그인 스크래핑·가짜 계정은 안 한다**
   ([ADR-0045](docs/decisions/0045-public-logged-out-fetch-allowed.md) 가 [ADR-0012](docs/decisions/_archive/0012-benchmark-boundary.md) §4 를 갈음).
5. **가격·할인 프로모 언급 금지.** (N원 단일가, 폐기된 할인 재론 금지.)
6. **아이 개인정보·얼굴·음성 수집 없음.** 콘텐츠는 부모 대상.
7. 팩트(조회수·수치·경쟁사)는 추측 금지. 모르면 "확인 필요"로 표시.
8. 🔴 **«끝» = main 도착.** 로컬 커밋도, **열린 PR 도** 끝이 아니다 —
   `./scripts/branch-finish.sh` 가 push → PR → **게이트 통과하면 머지까지** 한다
   (2026-09-02 개정 · [ADR-0170](docs/decisions/0170-finish-means-arrival-not-a-pull-request.md)).
   브랜치는 `./scripts/branch-start.sh <이름>` 으로만 딴다(항상 `origin/main` 에서).
   🔴 **편 산출물이 걸린 브랜치도 자동으로 머지된다** — 대신 `ship-check` 가 **하드**다
   ([ADR-0177](docs/decisions/0177-episodes-merge-automatically-and-ship-check-is-hard.md)
   이 [ADR-0170](docs/decisions/0170-finish-means-arrival-not-a-pull-request.md) 의 편승인
   조항을 걷었다). 사람이 안 볼 것이면 기계가 본다. 사람이 **더 볼 게 남았으면 `--no-merge`**.
   🔴 `--merge-content` 는 **받기만 하고 아무 일도 안 한다** — 옛 문서와 기억에 남아 있어서
   죽이지 않을 뿐이다. 붙여도 안 붙여도 같다. 근거는 아래 §「세션이 여럿이다」 6·7·11.


## 🔴 관리자 채팅 — 사장님은 관리자하고만 일한다 ([ADR-0758](docs/decisions/0758-the-owner-talks-only-to-the-manager-chat.md) · 2026-10-30)
- **사장님이 말을 거는 채팅 하나가 관리자다.** 관리자가 띄운 서브에이전트·세션은 일꾼(칸)이다.
- 관리자는 직접 오래 일하지 않는다 — 도구 몇 번으로 안 끝나는 일은 칸으로 넘기고, 파일이 안 겹치면 병렬로. 절차는 `parallel-work` 스킬(에이전트 `kit-worker` · `kit-reviewer-opus` · `kit-reviewer-sonnet`).
- 관리자가 사장님에게 보여 주는 것은 둘: **결정판**(`decision-brief` · 선택지마다 장면·위험·추천)과 **현황**. 이미 정한 것은 다시 묻지 않는다.
- 🔴 **일꾼은 사장님에게 직접 묻지 않는다** — 막히면 관리자에게. 일꾼 보고는 관리자가 파일·커밋으로 확인한 뒤에 전한다.
- 크레딧 생성 · Buffer · 승인 기록 · 비밀값 자리는 관리자가 쥔다. 칸은 push·`branch-finish.sh` 를 안 하고, 관리자가 합쳐서 도착시킨다.

## 하네스: 마케팅 콘텐츠 제작
**목표:** 트렌드 벤치마킹 → 오리지널 릴스 반자동 제작 (승인 게이트 필수).

🔴🔴 **릴스를 만들기 전에 [`docs/REEL-MASTER.md`](docs/REEL-MASTER.md) 를 먼저 읽는다 — 한 장이다.**
지금 만드는 **한 가지**(속마음 동화 v2)의 골격·화면·관문·발행이 거기 다 있다.
`make-reel` 스킬은 보관된 포맷까지 같이 말하므로 **어긋나면 마스터본이 이긴다.**

**등뼈 하나:** 원장 → 주제 → 대본 → 심판 → **승인 ①** → 그림 → **그림 승인** → 클립·합성·게이트 → 재검수 → **승인 ②** → 발행 → 원장.

**트리거:** 릴스·영상 = `make-reel` · 카드뉴스 = `make-cardnews` · 트렌드 수집 = `collect-trends`.
🔴 **새 편은 `./scripts/new-reel.sh <YYYY-MM-DD-슬러그>` 로 연다 — 옛 편을 베끼지 않는다.**
🔴 **빈 칸은 «실패»가 아니라 «옛 설계»가 된다** ([ADR-0575](docs/decisions/0575-an-empty-field-must-not-mean-the-old-design.md)) —
   안 적은 칸은 템플릿이 **말없이** 옛 꼴로 그린다. 정본은 `brand/reel-defaults.json` 하나이고 `S123` 이 본다.
🔴 **대본 제0규칙 — 첫 줄에서 멈추고 끝까지 보게** ([`docs/SUBSTANCE.md`](docs/SUBSTANCE.md) §0-A).
   이것과 부딪히는 대본 규칙은 버린다(절대룰만 예외). 순서는 **대본 → 릴스 생성 → 재검수**(`make-reel` Phase 6-0).
🔴 **기본 축은 «속마음 번역»이다** ([ADR-0342](docs/decisions/0342-the-axis-returns-to-mind-reading.md)) —
   **웃음은 팔로우 이유가 아니다.** 부모가 «내 아이를 더 잘 읽게 되는» 자리가 팔로우를 만든다.
🔴 **화면에 선 사람은 전부 표정을 연기한다 — 엄마·아빠도 예외가 아니다**
   ([ADR-0035](docs/decisions/0035-every-face-on-screen-acts.md)). 지시가 없으면 모델은 급한 아침에도 웃는 부모를 그린다.

🔴 **카드뉴스는 살아 있다.** 그림은 사장님이 zip 으로 주고 **우리가 만드는 것은 캡션 하나**다.
   시리즈 목록·정본은 `.claude/skills/make-cardnews` 가 든다 — **커널에 베끼지 않는다**(여기 적어 둔 목록이 낡아서 사고가 났다).
**벤치마크 URL 이 오면** [`docs/QUEUE.md`](docs/QUEUE.md) 의 칸에 먼저 적는다 — **칸이 곧 만들 포맷**이다.

🔺 안 쓰는 결정은 `docs/decisions/_archive/` 에 있다 — **번호는 영구히 그 결정 것**이고 인용·발급기·`C7`·`C21`·`C22` 가
   보관함까지 읽는다. 안 보인다고 새로 받지 마라 ([ADR-0634](docs/decisions/0634-document-diet-the-ruler-is-whether-a-new-session-can-make-an-episode-without-it.md)).
🔴 **소리 설정(엔진·배속·피치)의 권위는 `brand/acting-map.json` 하나다** — 숫자를 스크립트에 베끼지 않는다(`gen-voice.sh` 의 `SPEED` 사본이 그 전례다).
**에이전트·스킬:** `.claude/agents/` · `.claude/skills/` 가 진실 — 여기 목록을 복제하지 않는다.

## 🔴 원격(폰·웹)에서 대사부터 버퍼 적재까지 된다
세션을 열면 `check-remote-ready.sh` 가 «어디까지 되나»를 자동으로 찍는다(사장님은 터미널이 없다 — 「이 명령을 돌리세요」는 안내가 아니다).
🔴 **컷 종류가 모델을 고른다** — 대사 컷은 `./scripts/gen-say-clips.py`(**`minimax_h3_max`** · 그림 1장 + 우리 TTS 1개 → 클립 1개 · **돌아온 클립을 자르지도 소리를 갈아끼우지도 않는다** ·
[ADR-0662](docs/decisions/0662-dialogue-cuts-are-one-image-one-audio-one-clip-untouched.md) 가 [ADR-0647](docs/decisions/0647-dialogue-clips-move-to-wan30.md)·[ADR-0653](docs/decisions/0653-wan30-gets-the-whole-prompt.md) 을 갈음 · 2026-10-06 사장님 「다 빼, 5로」), 그 밖은 `./scripts/gen-clips.sh`(Kling).
**Veo 는 안 쓴다** ([ADR-0008](docs/decisions/0008-video-kling-subscription-over-veo.md) · 초당 과금이라 편당 값이 몇 배다).
🔴 **원격에서 클립이 안 열리면 «다른 모델»로 새지 않는다** — 토큰을 받아 온다([`docs/USER-TASKS.md`](docs/USER-TASKS.md) P3).
   그것도 안 되면 **정지 그림으로 내보내지 말고 그 사실을 말한다.**
→ 함정 13건(립싱크·higgsfield·Buffer 슬롯·프레임 판정·머릿수)은 [`docs/LESSONS.md`](docs/LESSONS.md) §2

**자동화 경계 (헷갈리지 말 것):**
- ✅ 완전 자동: YouTube 실지표 수집(`scripts/collect-youtube.sh`) · **Reddit·X·Google 니치 리서치**(트랙 C)
  · 트렌드 분석 · 주제 선정(`docs/TOPICS.md`) · 카피 · **카피 검수**(`humanizer` + 자가채점, Phase 3-5)
  · 장면 이미지 생성(`scripts/gen-scene.sh`, 캐릭터 참조 고정) · 프레임 렌더·합성
- 🔴 **스레드 Buffer 자동 발행은 폐지됐다 (2026-09-29 · 사용자 지시).**
  **스레드는 이제 Aside 가 스레드에 직접 예약·발행한다. 되살리지 않는다.**
  그날 Buffer 스레드 채널(`BUFFER_CHANNEL_THREADS_OLD`)의 예약 **10건을 지웠고**, 매일 20:23
  루틴(`threads-queue-refill`)을 **해제**했다. 기존 글은 사장님이 전부 보관(Archive)했다.
  🔴 **기계가 막는다** — `threads-write.py` · `threads-refill.py` · `publish-threads.py` ·
  `threads-resync.py` 는 `scripts/_threads_retired.py` 가드가 **거부한다.** 문서에만 적으면
  낡은 문서를 읽은 다른 세션이 한 줄로 되살린다(§세션이 여럿이다).
  🔴 **글 «문법»은 안 죽었다** — `docs/THREADS.md` 는 그대로 유효하고 **올리는 손만 옮겼다.**
  읽기 전용 심판(`check-threads-readable.py` · `check-threads-overlap.py` ·
  `make-threads-copydesk.py`)은 계속 쓴다. 되살리려면 **ADR 로 갈음을 적는 게 먼저다**(P3).
  ~~🆕 ✅ 스레드는 생성·적재·발행이 전부 자동이다~~ (2026-09-04 결정 · 위가 갈음했다)
- ❌ 사람 필요: 🆕 **클립 굽기 전 그림 승인** (2026-09-20 사장님 지시 「매번 앞으로 클립
  굽기 전에 나한테 이미지 보여주고 허락 받고 진행해 **앞으로 항상**」). 사람에게 컷 그림을
  **보여준 뒤** `./scripts/approve-scenes.sh <편 폴더>` 를 남긴다 — `gen-clips.sh` 가 그
  기록 없이는 **한 크레딧도 안 태운다**(가드는 `generate cost` **바로 앞**에 선다 — 그 앞의
  무료 검사는 다 돌아야 사람이 그림을 보기 전에 고칠 것을 안다).
  🔴 승인은 «그때 그 그림»에만 붙는다: 한 컷이라도 다시 구우면 해시가 달라져 승인이 깨진다
  (「한 장만 바꿨으니 괜찮겠지」가 제일 비싼 자리다).
- ❌ 사람 필요: 최종 승인 · 게시 · **URL 한 줄 붙여넣기**(`docs/QUEUE.md`)
  · 🔴 **버퍼 적재가 «승인»이다**([ADR-0186](docs/decisions/0186-buffer-upload-is-the-approval.md)).
    올리면 그 뒤는 한 몸이다 — 보관함 복사 → push → PR → **머지**(`branch-finish.sh`).
    🔴 **MCP `edit_post` 로 «갈아끼우면» 그 한 몸이 끊긴다** (2026-09-20 실측 · 여섯 편이
    조용히 빠졌다). 보관은 `publish-buffer.sh` 안에서만 불리므로, 예약의 영상만 바꿨을
    때는 **손으로 부른다**: `./scripts/archive-reel.sh output/drafts/<슬러그>`.
    🔴 **발행 시각은 종류마다 갈렸다 — 릴스 매일 19:00 · 카드뉴스 매일 21:00 · 일요일 포함**
    (2026-10-02 사장님 확정 · [ADR-0604](docs/decisions/0604-reel-captions-are-stories-and-reels-go-out-at-nineteen.md)
    가 [ADR-0185](docs/decisions/_archive/0185-publishing-cadence-caption-line-and-explicit-channel.md)
    **D1·D2 를 갈음**했다 — 「일요일 제외 20:00」과 릴스 간격 경고는 죽었다. **D4 채널 명시는 산다**).
    🔴 **릴스를 21:00 에 넣지 않는다** — 거기는 카드뉴스(Aside 담당) 자리고 `publish-buffer.sh` 가 거절한다.
    🔴 **버퍼에 올릴 때 캡션은 «항상» 이야기형이다.** 머리는 **🙋 🧠 💡 🌱 💬** 이고
    💡 아래에 **1️⃣2️⃣3️⃣ 단계**가 선다 — 💾·❤️ 는 선택이다
    ([ADR-0730](docs/decisions/0730-the-caption-ruler-follows-the-owners-published-form.md) 이 [ADR-0604](docs/decisions/0604-reel-captions-are-stories-and-reels-go-out-at-nineteen.md) **D6 을 갈음** · 사장님 발행본 EP.34·35 에서 뜬 것).
    🔺 **1️⃣2️⃣ 는 «옛 정보형»이 아니다** — 그게 사장님 원고를 거절하던 자리였다.
    옛 정보형의 지문은 **✨ 왜 효과 · 📌 실천 · ─── 이고 🙋 가 없다.**
    `publish-buffer.sh` 가 **R2 업로드보다 먼저** 캡션 자를 돌리고 안 맞으면 **거절한다**(뼈대 자리표시자 포함).
    🔴 **캡션에 회차 번호를 쓰지 않는다**([ADR-0610](docs/decisions/0610-the-caption-drops-the-episode-number.md) · `A29` 가 막는다) — 화면 배지의 회차도 2026-10-21 에 뗐다([ADR-0726](docs/decisions/0726-the-badge-drops-the-episode-number.md)).
    고치는 법은 [`docs/CAPTION-COMMENT.md`](docs/CAPTION-COMMENT.md) §v7-1 에서 본다 —
    자를 고칠 일이 있으면 **`scripts/check-comment.owner.test.sh` 부터** 본다(사장님 원문이 픽스처다).
    이미 나간 편을 일부러 다시 올릴 때만 `--caption-era-waive "<왜>"` (카드뉴스에는 안 걸린다).
    슬롯은 **손으로 세지 말고 `scripts/next-slot.py --kind reel`** 로 고른다(손으로 세다 슬롯이 겹쳤다).
  · 🆕 **음성 녹음 — «작가 소개» 편에서만**([ADR-0176](docs/decisions/0176-owner-voice-is-for-author-reels-only.md)
    이 [ADR-0158](docs/decisions/_archive/0158-voice-is-the-owner-face-stays-milly.md) 범위를 좁혔다).
    사장님이 **화자로 서는** 편(작가·자기 소개)만 직접 녹음한다:
    `python3 scripts/gen-voice-onetake.py <폴더> --print-script` → 녹음 → `--takes <폴더>`.
    🔴 **그 밖의 편은 전부 TTS 가 기본이다** — `--takes` 없이 그냥 돌린다(✅ 자동 쪽이다).
    2026-09-02 에 이 줄을 «전 편»으로 읽고 배역 편의 녹음을 사용자에게 넘겨 한 왕복을 날렸다.
  → 인스타 **공개·로그아웃** 취득은 이제 자동이다([ADR-0045](docs/decisions/0045-public-logged-out-fetch-allowed.md)).
    로그인·쿠키·가짜 계정은 여전히 금지고, 댓글 «본문»도 안 받는다(수치만).
- 사용자에게 **분석을 시키지 않는다.** 캡처만 받고 분석·기록은 AI가 전부 한다.
  URL만 오면 `docs/QUEUE.md`에 쌓고 캡처 요청은 **묶어서 1회**.


## 🔴 세션이 여럿이다 — 커밋 위생

이 레포는 **여러 세션이 동시에** 작업한다.

1. **자기가 만진 파일만 `git add` 한다.** `git add -A` · `git add .` · `git commit -a` **금지**(`settings.json` deny).
   🔴 기계가 있는데도 **매 커밋에서 실제로 걸린다** — 이 레포는 워킹 트리가 늘 더럽다.
2. **남의 미커밋 변경을 고치지 않는다.** 내가 안 만진 파일이 `M` 이면 다른 세션 것이다.
   막히면 **고치지 말고 알린다**(`ListAgents` → `SendMessage`). 🔴 **기계가 없다 — 사람만 지킬 수 있다.**
3. **소관을 먼저 확인한다** — 남의 레인 결정은 ADR 에 적어 넘기고 구현하지 않는다([ADR-0018](docs/decisions/0018-reel-acting-derived-from-emotion.md)).
4. **스크립트가 잡는 «고정 이름»은 전부 충돌 지점이다**(포트·임시파일·프로파일). `$$` 로 가르고 `trap` 으로 치운다.
   확인은 **두 입력을 동시에** 돌리는 것이다 — 순차 실행은 못 잡는다.
5. 같은 요구를 두 세션이 받으면 **먼저 심은 쪽을 살린다.** 중복 구현이 제일 비싸다.
   🔴 **기계가 없다.** 2026-10-06 에 두 세션이 각각 이 줄로 중복 구현을 피했다고 보고했다.
6. **브랜치는 `./scripts/branch-start.sh <이름>` 으로만 딴다**(항상 `origin/main` 에서) — 남의 브랜치 위에서 갈라지지 않는다.
   **하루 안에 닫는다.** 🔴 **번호는 세지 않고 받는다** — ADR `adr-claim.sh` · 규칙 `rule-claim.sh` · 회차 `ep-claim.sh`
   ([ADR-0174](docs/decisions/0174-adr-numbers-are-claimed-not-counted.md) · [ADR-0193](docs/decisions/0193-rule-numbers-are-claimed-not-counted.md) · [ADR-0562](docs/decisions/0562-the-issuer-reads-the-whole-ledger-not-one-file.md)).
   **받은 번호는 계속 당신 것이다** — 더 큰 번호가 생겨도 버리지 마라(필요한 건 최댓값이 아니라 유일성이다).
   🔴 **규격은 브랜치 히스토리가 아니라 `origin/main` 에 있다** — 고치기 전에 `git diff HEAD origin/main -- <파일>`.
7. **워크트리는 레포 안 `.claude/worktrees/` 에 판다** — 밖에 파면 이 레포의 훅·설정·산출물이 하나도 안 걸린다.
   `git worktree add` 는 직접 못 친다(`guard-worktree-add.py`) — `branch-start.sh --worktree` 또는 `worktree-attach.sh`.
   🔴 **«깨끗하다»는 «아무도 안 쓴다»가 아니다** — 지우기 전에 `worktree-gc.sh`([ADR-0205](docs/decisions/0205-a-clean-worktree-is-not-an-unused-one.md)),
   산출물은 `return-artifacts.sh`([ADR-0236](docs/decisions/0236-artifacts-born-in-a-worktree-must-come-home.md)).
8. **«안 터지고 조용히 틀리는» 자리는 기계가 본다** — `python3 scripts/check-harness.py`.
   새 중간 산출물을 만들면 `CONTRACTS` 표에 적는다. 전수 순회는 `scripts/_repo_files.py` 로 —
   `git ls-files` 를 셸 루프에 넣지 않는다(이 레포는 경로가 한글이라 그 병이 «가끔»이 아니라 **항상**이다).
9. **병합에는 주인이 있다** — 시작하면 `merge-guard.sh claim`, 인수는 `takeover`.
   조용히 틀린 산출물이 나올 상태면 `halt.sh set <영역> "<이유>"` — 위험 스크립트가 스스로 멈춘다.
10. 🔴 **«끝»은 머지다** — `./scripts/branch-finish.sh` 가 push → PR → 게이트 → **머지**까지 한다
   ([ADR-0170](docs/decisions/0170-finish-means-arrival-not-a-pull-request.md)). 로컬 커밋도 열린 PR 도 끝이 아니다.
   **게이트가 유일한 심판**이고 `scripts/premerge-check.sh` 한 곳에 있다 — 🔴 **«합친 상태»에서 잰다**(각자 초록 ≠ 합집합 초록).
   편이 걸려도 자동 머지되고 대신 `ship-check` 가 하드다([ADR-0177](docs/decisions/0177-episodes-merge-automatically-and-ship-check-is-hard.md)).
   사람이 더 볼 게 남았으면 `--no-merge`.
   🔺 **그래도 기계가 못 보는 것이 있다** — 「합쳐도 초록인데 내용이 뒤로 가는」 자리다. 낡은 base 의 PR 은 **무엇을 덮는지** 먼저 센다.

## 지식 배선 (여기가 아니라 저기가 진실)

| 무엇 | 어디 | 언제 읽나 |
|------|------|----------|
| 문서·지식을 다루는 원칙 (P0~P8) | **원칙 본문은 second brain canon** · 이 레포의 적용 사례는 `docs/PRINCIPLES.md` | 구조를 바꾸려 할 때 |
| **콘텐츠 원칙** (훅·전환·대비·CTA·서사) | `~/dev/second-brain-knowledge/canon/content/` — **이 레포가 준 지식이 여기 모여 있다.** 원칙 자체를 고칠 일이 있으면 거기서 고친다 | 구성이 안 먹힐 때 |
| **개발 교훈·하네스 패턴** (프로젝트 무관) | `~/dev/second-brain-knowledge/canon/ai-native-dev/` — frontmatter `description`으로 먼저 걸러라 | 도구·환경 문제를 만났을 때 |
| **의사결정 자문** (포지셔닝·오퍼·타겟) | `~/dev/second-brain-knowledge/advisors/_panel.md` — 반드시 `opposes` 쌍을 같이 소환 | 방향이 갈릴 때 |
| 🆕 **기업 방향 · 사업 3층 · 12개월 로드맵** (2026-09-22 확정) | `docs/DIRECTION.md` — **사장님이 직접 쓴 것**이고 회사 방향의 유일한 권위. 커머스는 축 전환이 아니라 생태계 **세 번째 층**이다 — 절대룰·North Star·POSITIONING 은 **안 바뀌었다**. 판정·충돌 해소는 [ADR-0475](docs/decisions/0475-commerce-is-a-third-layer-not-a-new-axis.md) | **회사가 어디로 가는지 물을 때** · 커머스·굿즈·착장·PB 얘기가 나올 때 · 「이거 절대룰 2 위반 아닌가」 싶을 때 |
| **브랜드 정의 · 계정 간판** (본질·축·화자·메시지 3층·이름칸·소개글·핀) | `docs/POSITIONING.md` — 「우리 계정이 뭘 파는 계정인가」의 **유일한 권위**. 문안 실물은 `brand/profile.json`, 기계는 `scripts/check-profile.py` | **간판·소개·외부 소개 문구를 쓸 때** · 새 채널을 열 때 |
| **시리즈 세계관** (「밀리는 못말려」 · 🔴 트랙 보관 중 · ADR-0348) | `docs/SERIES-BIBLE.md` — 시트콤 트랙 **인물의 유일한 권위**(지우지 않는다). 형식은 `docs/_archive/REEL-SITCOM.md`, 결정은 [ADR-0336](docs/decisions/_archive/0336-the-track-turns-into-a-family-sitcom-series.md) · 🔴 **축 되돌림은 [ADR-0342](docs/decisions/0342-the-axis-returns-to-mind-reading.md)** | **시트콤 편을 명시적으로 시킬 때만** (기본 축이 아니다) |
| **회의 루틴 · 웹 오피스 — 🔴 폐지** (2026-09-14 · CEO) | 루틴은 지웠고 스킬은 `.claude/_archive/skills/office-meeting` 에 보관. 지난 회의록·보고서·결정은 `office/` 에 그대로 있고 **결정 원장은 계속 권위**다(`office/README.md`). 설계는 `docs/OFFICE.md` · 결정은 [ADR-0347](docs/decisions/0347-company-v2-web-office-characters-and-autonomous-meetings.md) | **사람이 「회의 열어줘」라고 명시할 때만** — 자동으로는 안 돈다. 열린 결정은 평소 대화에서 닫는다 |
| 🆕 **회사 설계서** (부서 7 · 운영 리듬(시계) · 회의실 · 순서 A~E) | `docs/COMPANY.md` — 회사 «전체»의 유일한 설계서. 빈자리는 `performance-planner`·`performance-analyst` (~~`follow-reason-referee`~~ 는 2026-10-02 에 보관됐다 · ADR-0614). 결정은 [ADR-0346](docs/decisions/_archive/0346-the-company-departments-rhythm-and-the-meeting-room.md) | **회사 구조·루틴·회의실을 만들거나 바꿀 때** |
| 🆕 **장면 그림을 «드라마»로 굽는 법** (한 장면·시간 순 · 무대 가르기 · 앵글 분배 · 소품 · 옷은 서명 · 마지막은 표정 · 함정 6) | `docs/SCENE-DIRECTING.md` — **그림의 유일한 권위**. 2026-09-22 사장님 「사진이 다 연결되어야 하는데 하나의 흐름처럼 드라마처럼」에서 나왔고 근거는 전부 그날 실측이다. 기계는 `scene-prompt.py`(드라마 블록·옷 잠금·컷 단위 주인공)·`gen-scenes.sh`·`clip-prompt.py`(마지막은 얼굴) | **편의 `scene`·`props` 를 쓰기 전에** · 그림이 편마다 비슷해 보일 때 · 같은 컷을 두 번 다시 굽게 됐을 때 |
| 🆕 **제작국 부서 지도 · 연출 문법** (대사=입 · 속마음=얼굴로 다가감 · 회상 표지) | `docs/PRODUCTION.md` — 부서·직원·Phase 의 **유일한 지도**. 카메라 어휘는 `docs/CINEMATOGRAPHY.md`. 직원은 `cinematographer`·`script-supervisor`, 기계는 `K84`·`K85`. 결정은 [ADR-0345](docs/decisions/0345-a-directing-department-inner-voice-approaches-the-face.md) | **컷을 어떻게 찍을지 정하거나 굽기 직전** |
| 🆕 **연구 선생님 말투** (되감기 포맷 정리 컷 · 눈높이 이식 · 실존 인물 금지) | `docs/TEACHER-VOICE.md` — 하단 흉상 카드 어투의 **유일한 권위**. 사람은 `teacher-voice` 에이전트, 기계는 `S73`(ADR-0180). 결정은 [ADR-0343](docs/decisions/0343-rewind-format-and-the-teacher-voice.md) | **선생님 줄을 쓰거나 고칠 때마다** |
| **F3 골든 스펙** (사용자 확정 최종 형식) | `docs/F3-GOLDEN.md` — 「아이가 거짓말하는 순간 Top 3」를 해부한 것. **F3 를 쓰기 전에 먼저 읽는다** | F3 기획·대본을 시작할 때 |
| 🔴 **대본 제0규칙** (첫 줄 정지력 · 끝까지 · 내 이야기 · 몰입) | `docs/SUBSTANCE.md` **§0-A** — 2026-09-16 사용자 확정. **다른 모든 대본 규칙보다 위**다 | **대본을 쓸 때 · 굽기 전 심판 · 구운 뒤 재검수** — 자를 세 자리에서 댄다 |
| **대본 «내용» 관문** (통념 꺾기·페이오프 배치·구체 보존·클리셰) | `docs/SUBSTANCE.md` — 형식은 REEL-GRAMMAR·REEL-SITCOM 이 보고 **«볼 이유»는 여기가 본다** (ADR-0040) | **대본·자막을 쓸 때마다** — 게이트 ① 승인 요청에 내용 3문 표 첨부 |
| **캡션 · 첫 댓글 문법** (후킹·감정 유도·부모 심리) | `docs/CAPTION-COMMENT.md` — 카드뉴스·릴스 **공통 권위**. `scripts/check-comment.py` 가 기계로 본다. 🔴 **릴스 캡션은 이야기형(🙋 🧠 💡 🌱 💬 · 💡 아래 1️⃣2️⃣3️⃣)** 이다 — 쓸 때마다 **§v7-1 을 먼저 읽는다**([ADR-0730](docs/decisions/0730-the-caption-ruler-follows-the-owners-published-form.md) 이 [ADR-0604](docs/decisions/0604-reel-captions-are-stories-and-reels-go-out-at-nineteen.md) D6 을 갈음 · 사장님 발행본에서 뜬 꼴). 🔺 자를 가르는 건 **🌱** 이고(있으면 새 자), v6(다섯 덩어리)과 옛 정보형(✨ 📌 ─── · 🙋 없음)은 나간 편을 읽을 때만 본다. 기계는 **A29~A33**(= 사장님 문서의 C1~C5) | **캡션이나 첫 댓글을 쓸 때마다** |
| **스레드 문법** (원글 + 자답 체인 · 사진 4:5) | `docs/THREADS.md` — 스레드 **실행 규격의 유일한 권위**(채널 정의는 `POSITIONING.md` §10). 결정은 [ADR-0262](docs/decisions/0262-threads-is-a-question-that-opens-a-chain.md) · 🔴 **2026-09-29 Buffer 자동 발행 폐지 — Aside 가 직접 발행. 되살리지 않는다**(문서 머리말) | **스레드 글을 쓸 때마다** — 올리는 건 사람(Aside)이다 |
| ~~영문 어투 규격~~ **보관** (2026-09-07 · ADR-0348 · 산출 0편) | `docs/_archive/EN-VOICE.md` · 직원·스크립트는 `.claude/_archive/agents/en-*` · `scripts/_archive/*-en*`. 되살리면 하네스 계약 셋(source.json · brief.skeleton.json · brief.en.md)도 되살린다 | 영문 트랙을 다시 열 때 |
| **되돌리기 어려운 결정** | `docs/decisions/` | 결정을 뒤집으려 할 때 — **결정의 유일한 권위** |
| **성공 기준 · 규칙 판정 일정** | `docs/SCORECARD.md` | **이식 규칙을 채택·승격·기각하려 할 때** — 합격선·표본·만료의 **유일한 권위**. `python3 scripts/score-rules.py`가 기계로 본다 |
| **재론 금지 · 제작 함정 · 안 먹힌 패턴** | `docs/LESSONS.md` | **새 아이디어를 제안하기 전에** — `EXTERNAL-FACTS.md`와 함께 읽는다 |
| **외부 사실 원장** (플랫폼 메커니즘·확인일·만료일) | `docs/EXTERNAL-FACTS.md` | **새 설계를 제안하기 전에** — LESSONS와 함께 읽는다 |
| 감사 6종 | `/audit:hook-retention` · `brand-consistency` · `copy` · `feed-cohesion` · `growth-funnel` · `backlog` | 품질이 흔들릴 때. 규격 = `.claude/audit/DOCTRINE.md` |
| 사용법·자주 쓰는 말 | `docs/WORKFLOW.md` | "어떻게 하지" 물을 때 |

> **감사는 파일을 고치지 않는다.** 리포트 + `docs/audits/patches/` 제안만 낸다 (PRINCIPLES **P8** — 대외 노출물은 되돌리기 비용이 다르다).

**변경 이력 — 2026-08-04 동결:**
전체 23건은 `docs/history/CHANGELOG-2026-08.md`. **여기에 새 줄을 추가하지 않는다** —
앞으로 결정은 `docs/decisions/`에 ADR로, 실패·함정은 `docs/LESSONS.md`에 쓴다(P3·P5).
아래는 최근 5건만 참고용 — **여기 적힌 결정을 근거로 판단하지 마라.** 살아있는 결정은 전부 `docs/decisions/`로 승격됐다.

| 날짜 | 변경 내용 | 대상 | 사유 |
|------|----------|------|------|
| 2026-08-02 | **릴스 스펙 신설** — REEL.md(구조·레시피 5종) + REEL-PSYCHOLOGY.md(열린고리·자기참조·22초 인터럽트) · 쇼츠 수집 스크립트 · 훅 컷 브랜드마크 제거 | docs/REEL·REEL-PSYCHOLOGY, scripts/collect-shorts.sh, brand/templates/reel.html, data/trends | 릴스를 스펙 없이 만들어 품질이 안 잡혔음. 쇼츠 95편 실측 + 리텐션 리서치로 근거 확보 |
| 2026-08-02 | **릴스 스크립트 스펙 + 전용 에이전트/스킬** — REEL-SCRIPT.md(초 단위 포맷·화풍·피드조화) · reel-writer/reel-designer 에이전트 · make-reel 스킬 · 글자 크기 3단 고정 | docs/REEL-SCRIPT, agents/reel-*, skills/make-reel, brand/templates/reel.html | 릴스를 즉흥 제작해 품질이 안 잡혔음. "폰트가 다 다르다"의 원인은 컷별 글자 크기 제각각 |
| 2026-08-02 | **릴스 1호 제작(스펙 적용)** — Veo 하이브리드(핵심 3컷) + 투명 오버레이 자막 합성 · gen-veo.sh 신설 · 신규 스키마 대응 | scripts/gen-veo·_compose_reel·make-reel·gen-narration, brand/templates/reel.html | Veo 영상 위에도 같은 디자인 시스템 자막을 얹어야 브랜드가 유지됨 |
| 2026-08-02 | **릴스 형식 전면 전환** — 동화책 페이지 넘김(표지→본문→뒷표지) · **나레이션 제거, 자막만** · 전환=slideleft · 컷 길이=글자수 기반 | brand/templates/reel.html, scripts/make-reel·_compose_reel, docs/REEL | 일러스트로 실사 릴스를 흉내내니 엉성했음. 제품이 동화책이므로 형식 자체를 동화책으로 = 차별화 + TTS 어색함 회피 |
| 2026-08-02 | **화풍 전환 + 고정 캐스팅** — 크레용 파스텔 → 제품 마스코트와 같은 플랫 카툰. 밀리·엄마·아빠 참조 시트를 만들어 카드뉴스·릴스가 **같은 배우**를 쓴다. `gen-scene.sh`(참조 이미지 지원) 신설, `gen-illustration.sh` 보관 | brand/assets/character, scripts/gen-scene.sh, agents/cardnews-designer, docs/DESIGN-STANDARD §6 | 카드뉴스와 릴스가 화풍이 갈리면 한 계정으로 안 읽힌다. 배우가 고정되면 그 자체가 팔로우 이유가 된다 |
