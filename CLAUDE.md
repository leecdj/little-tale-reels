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
콘텐츠 앵글을 소비(읽는) ↔ 창작(만드는) 이분에 댄다. 아이의 창작·상상·질문을 자극하면 강화, 단순 정보 나열은 희석.

🔴 **North Star 는 «만들 이유»가 아니라 «버릴 이유»다** (2026-08-18 사용자 확정).
수요·근거로 이미 선 주제를 North Star 로 **떨어뜨릴 수는 있어도**, North Star 에 가깝다는
이유로 **수요·근거 없는 주제를 올리지 않는다.** 문장도 같다 — North Star 를 말로 집어넣지
않는다. 장면이 그쪽이면 그걸로 됐다. 제품 축은 티어가 아니라 **편성 비중**으로 다룬다
(`docs/TOPICS.md` 배분표). 🔴 **주제 선정은 성과 원장부터다**
(`python3 scripts/rank-performance.py` · [ADR-0114](docs/decisions/0114-reel-system-v2-mindreading-axis-and-cast.md)) —
외부 수요(`python3 scripts/rank-questions.py`)는 **실측 없는 축의 탐색용**이다.
외부 수요는 우리 성과를 예측하지 못했다.
🔴 **그 표는 관문을 셋으로 읽는다 — ①도달 ②체류 ③팔로우**
(2026-09-19 · [ADR-0439](docs/decisions/0439-three-gates-and-whose-side-the-title-takes.md)).
실측 9편에서 **셋의 1등이 전부 다른 편**이었다 — 한 편이 둘 이상 1등한 적이 없다.
🔴 **팔로우를 가른 것은 «제목이 누구 편을 드는가»다.** 아이 행동의 «이유»를 대면
팔/도달 중앙 **0.22%**, 부모 행동이 «틀렸다»고 하면 **0.086%** — **2.55배**.
🔴 «두 무리가 겹치지 않았다»는 **거짓이다**(같은 날 반증) — `깜깜한방` 은 제목이 아이 편인데
팔로우 N 이다. **판정은 중앙값 비 1.5배**이지 «안 겹침»이 아니다. 그리고 `stance` 는
**제목의 것**이다 — 본문은 부모를 교정해도 된다(팔로우 N·3위가 그렇게 착지한다).
🔴 **체류는 팔로우의 대리지표가 아니다**(기각 `T21`): 체류 1위 편(71%)이 팔로우에서
아래에서 둘째였고, 체류 31% 편이 팔로우 1위였다. 「끝까지 보게」와 「팔로우하게」는
**다른 관문**이라 따로 판정한다.

## 절대룰 (모든 산출물에 강제)
1. **해요체 하나로. 합니다체 금지.** 선언문·CTA도 예외 없다. 한 문단에 두 어투 섞기 = 최악. (제품 확정 2026-08-01)
2. **제품 직접 광고 금지.** 콘텐츠 본문은 100% 가치·후킹. 제품은 **맨 끝 CTA에서만** (카드뉴스=마지막 1장, 영상=엔드카드).
3. **CTA 1순위 = 팔로우** (지금은 오디언스 성장 단계). 제품 링크는 소프트 2순위, 혜택 프레이밍. CTA 최대 2개.
4. **먹힌 구조는 이식한다. 산출물은 복제하지 않는다.** 훅 유형·컷 순서·감정 곡선·문형 뼈대까지
   가져오되, 문장·이미지·클립을 그대로 쓰지 않는다(도달이 깎이고 법적 노출이 있다).
   **공개·로그아웃 자동 취득은 한다. 로그인 스크래핑·가짜 계정은 안 한다**
   ([ADR-0045](docs/decisions/0045-public-logged-out-fetch-allowed.md) 가 [ADR-0012](docs/decisions/0012-benchmark-boundary.md) §4 를 갈음).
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

## 🔴 제작 스프린트 (2026-09-08 ~ 09-21 · [ADR-0348](docs/decisions/0348-production-sprint-and-the-system-diet.md))
**새 ADR · 새 규칙 번호 · 새 직원 · 새 문서 = 0.** 편이 실제로 막힐 때만 기계를 «고친다»(신설 아님).
목표는 **편 4** 게시 + 원장 실측 4줄. 고치고 싶은 것은 `docs/LESSONS.md` 에 적어 두고 스프린트 뒤 B 단계에서 본다.
시스템의 «등뼈»는 하나다 — 원장 → 주제 → 구성 ⓪ → 대본 → 심판 → 승인 ①-A → 그림·클립·합성·게이트 → **대본 재검수(실물)** → 승인 ② → 발행 → 원장.
등뼈 밖(카드뉴스·브리프·시트콤·영문·회사 v2 캐릭터)은 **보관**이지 시스템이 아니다. `premerge-check.sh` 가 스프린트 중 새 ADR·규칙을 ⓘ 로 알린다.

## 하네스: 마케팅 콘텐츠 제작
**목표:** 트렌드 벤치마킹 → 오리지널 릴스 반자동 제작 (승인 게이트 필수). 🔴 카드뉴스·브리프 트랙은 **보관**이다(2026-09-07 · ADR-0348 · 중단은 ADR-0152) — `.claude/_archive/skills/{make-cardnews,cardnews-design,make-brief}`. 요청이 오면 되살릴지 먼저 묻는다.

**트리거:** **릴스/영상 제작 요청 시 `make-reel`**.
🔴 **대본 제0규칙 — 첫 줄에서 멈추고 끝까지 보게** (2026-09-16 사용자 확정 · `docs/SUBSTANCE.md` §0-A).
「이것만 지킨다면 **현재 대본 작성 규칙을 다 약하게 해도 된다**」 — 규칙을 지키느라 첫 줄이 죽으면
그 규칙을 버린다(절대룰만 예외). 첫 줄은 **핵심을 다 말하지 않고** 구체적인 상황·대사·의외의 행동으로 연다.
🔴 **업무 순서는 «대본 작성 → 릴스 생성 → 대본 재검수·재작성»** 이다 — 구워진 실물(클립·그림·시각 요소)을
보고 같은 자를 **한 번 더** 댄다(`make-reel` **Phase 6-0** · 게이트 ② 전 필수 · 재작성은 **굽지 않는 범위가 기본**).
🔴 **릴스의 기본 축은 «속마음 번역»(F1·F3)이다** — 2026-09-06 에 하루 동안 시트콤으로 갔다가 **되돌렸다**([ADR-0342](docs/decisions/0342-the-axis-returns-to-mind-reading.md) 가 [ADR-0336](docs/decisions/0336-the-track-turns-into-a-family-sitcom-series.md) D1 을 갈음). 근거는 성과 원장이다 — 상위 4편이 전부 속마음 축이고, **SC 한 편은 도달 N · 팔로우 N** 이었다. 사용자 판정: 「팔로우하고 싶은 욕구가 안 생긴다. 그래서 뭐 싶어. 아무런 유용함이 없어」.
🔴 **웃음은 팔로우 이유가 아니다** — 부모가 «내 아이를 더 잘 읽게 되는» 자리가 팔로우를 만든다.
🔴 **가족 시트콤 「밀리는 못말려」는 보관됐다** (2026-09-07 · ADR-0348 · 실측 도달 N · 팔로우 N). 스킬·직원은 `.claude/_archive/skills/make-sitcom` · `.claude/_archive/agents/{sitcom-showrunner,sitcom-writer,gag-doctor,bible-keeper}` 에 있고, 세계관 [`docs/SERIES-BIBLE.md`](docs/SERIES-BIBLE.md) 는 **지우지 않는다** — 되살리는 조건은 [ADR-0342](docs/decisions/0342-the-axis-returns-to-mind-reading.md) **D4** 다. 「릴스 만들어줘」는 `make-reel` 이다.
**벤치마크 URL 이 오면** `docs/QUEUE.md` 의 칸에 먼저 적고 `scripts/fetch-ref.sh` 로 받는다 —
칸이 곧 만들 포맷이다(캐러셀 URL 을 릴스 칸에 넣으면 릴스를 만든다).
트렌드 수집·분석 요청은 `collect-trends`. 단순 질문은 직접 응답.
사용자가 "어떻게 하면 되지"류로 물으면 `docs/WORKFLOW.md`를 근거로 답한다.

**구조·훅 다양성(카드뉴스)** 은 트랙과 함께 보관됐다 — 규격은 `docs/_archive/RECIPES.md` · [ADR-0022](docs/decisions/0022-cardnews-debate-format.md) · [ADR-0152](docs/decisions/0152-cardnews-track-paused.md). 릴스의 훅 다양성은 `docs/HOOKS.md` 3극 + `meta.hook_type`(check-storyboard 가 강제)이 맡는다.

**표정 연기 (1순위 · [ADR-0035](docs/decisions/0035-every-face-on-screen-acts.md)):**
화면에 선 사람은 **전부** 표정을 연기한다 — 엄마·아빠도 예외가 아니다. 지시가 없는 자리에
모델은 «흐뭇하게 웃는 부모»를 그리고, 급한 아침에도 웃는다. 릴스는 `acting-map.json` 의
`face`(감정의 주인) + `face.other`(상대역)에서 파생한다. 상대역은 복사가 아니라 **대극**이다
(한 박자 늦게 · 반대편에서).

**에이전트/스킬:** `.claude/agents/`, `.claude/skills/`가 진실 (여기 목록 복제 안 함).

## 🔴 원격(폰·웹)에서 이제 «대사부터 버퍼 적재까지» 된다 (2026-09-16 · 세션 실측으로 확인)

사장님이 환경 설정을 열어 줘서 **원격 컨테이너에서 편 하나를 끝까지 구워 Buffer 에 올렸다**
(`2026-09-20-왜폰만봐` · post_id 6aaa4edc… · 09-18 20:00 예약). 다음 세션이 다시 헤매지 않게 적는다.

**세션을 열면 «어디까지 되나»가 자동으로 찍힌다** — `check-remote-ready.sh --brief` 가
시작 훅에 걸려 있다. 막힌 게 있으면 그 줄만 뜬다. 사람이 명령을 칠 필요가 없다
(사장님은 앱을 쓰고 **터미널이 없다** — 「이 명령을 돌리세요」는 안내가 아니다).

🔴 **클립은 Kling 하나다 — Veo 는 안 쓴다** (2026-09-20 사장님 지시 · [ADR-0008](docs/decisions/0008-video-kling-subscription-over-veo.md) 복원).
「veo 는 폰으로 할 때도 비싸니까 안 쓰고 **항상 폰에서도 kling** 을 쓰도록 이번에 모든 규칙을
수정하라」. Veo 3.1 은 **초당 과금**이라 편당 값이 몇 배다(ADR-0008 실측: Veo $X vs Kling $X).
맥이든 폰이든 원격이든 길은 하나다 — `./scripts/gen-clips.sh output/drafts/{슬러그}`.
`gen-veo.sh` 와 `clip-prompt.py --veo` 는 이제 **거부한다**(지우지 않고 막아 뒀다).

🔴 **그래서 원격에서 higgsfield 가 안 열리면 «다른 모델»로 새지 않는다** — 토큰을 받아 온다
(`docs/USER-TASKS.md` P3 · `HIGGSFIELD_CREDENTIALS_JSON`). 그것도 안 되면 그 세션은 클립을
못 굽는 것이고, **정지 그림으로 내보내지 말고 그 사실을 말한다.** 2026-09-16 반려(「아니 왜
정지 이미지야」)와 09-20 의 Veo 우회는 **같은 자리의 두 오답**이다 — 답은 토큰이었다.
🔺 그날의 교훈 「같은 자격증명으로 열리는 다른 경로를 먼저 센다」는 **살아 있다**. 다만
«클립»이라는 능력의 다른 경로는 Veo 가 아니라 **higgsfield 자격**이다.

🔴 **대사 컷 클립 프롬프트에는 대사 원문을 따옴표로 넣는다** — 「말한다」는 지시가 아니다.
그래야 입이 그 음절로 움직인다(Kling 갈래의 규칙이다). 다만 모델 말 속도와
우리 TTS 속도가 달라 **완전 매핑은 오디오 구동 립싱크(higgsfield)** 뿐이다.
(이건 **Kling 얘기다.** Veo 에서는 같은 따옴표가 화면에 «자막»으로 구워졌다 —
2026-09-20 실측이고, Veo 를 걷은 지금은 `docs/LESSONS.md` §2 에만 남는다.)

🔴 **그림에서 «같은 사람을 두 번» 그리는 사고는 명단이 아니라 «머릿수»로 막는다**
(2026-09-20 · 사장님 「가끔 이런 실수 반복하던데 다시는 반복 안 하도록 강화하라」).
옛 문구는 「명단에 없는 사람을 그리지 마라」라서 **명단에 있는 사람을 두 번 그리는 것**을
안 막았다 — 오분만 컷1 에 엄마가 둘, 09-17 엔 밀리가 둘 나왔다. 앞쪽에 잘린 오버숄더
조각을 모델이 «다른 사람»으로 세는 것이 원인이다. `scene-prompt.ROSTER` 가 이제 셋을
말한다: ①머릿수 ②각자 정확히 한 번 ③앞쪽 조각은 «그 사람»이다.

🔴 **프레임을 «판정»할 때 `ffmpeg -ss` 를 입력 앞에 두지 않는다** — 키프레임으로 튄다.
`-i <clip> -vf fps=N` 으로 순서대로 뽑는다. 2026-09-16 에 이걸로 두 번 오판했고,
**없는 문제를 고치다 있는 연결(커버↔첫 프레임)을 깨뜨렸다.**

🔴 **higgsfield 는 brew 가 아니라 npm 이다 — `@higgsfield/cli`** (2026-09-16 확인).
맥의 `/opt/homebrew/bin/higgsfield` 를 보고 brew 인 줄 알았는데 `brew info` 도 `npm view higgsfield` 도
「없다」고 답했다 — **거기가 brew 로 깐 node 의 전역 bin** 이었고, 패키지 이름은 **스코프**였다.
원격 컨테이너에 같은 1.1.20 이 깔린다(셋업 훅 ③-b 가 한다). **CLI 가 없다고 클립을 포기하기 전에
패키지 이름부터 의심한다** — 「없다」는 답은 「이 이름으로는 없다」는 뜻일 수 있다.
🔴 **깔린 것과 로그인된 것은 다른 칸이다.** 로그인은 브라우저 OAuth 뿐이라 원격에서 못 한다 —
맥의 자격 파일을 환경변수 `HIGGSFIELD_CREDENTIALS_JSON` 으로 넘긴다(`docs/USER-TASKS.md` P3).
🔴 **그 파일은 `~/.config/higgsfield/credentials.json` 이다** (2026-09-20 맥 실측 · CLI 1.1.20).
문서·훅·검사기가 전부 `~/.higgsfield-cli/credentials.json` 이라고 적고 있었는데 **그 폴더는
없다** — 사장님이 시트대로 `cat` 을 치면 「그런 파일 없음」이 나오고 거기서 끝났다.
이게 Kling 이 원격에서 못 열린 **진짜 이유**이고, Veo 우회가 생긴 자리다.

🔴 **Buffer 는 적재에 «성공한 뒤에» 슬롯을 옮긴다** — `createPost` 가 돌려준 `dueAt` 도 최종이 아니다.
왜폰만봐 편은 09-18 을 받아 원장에 적었는데 **3분 뒤 Buffer 가 09-16 으로 옮겼다**. 원장이 이틀
틀린 채로, 아무것도 실패하지 않은 채로 있었다. 이제 `publish-buffer.sh` 가 **다시 물어서** 적는다.
**예약 시각을 말하기 전에 Buffer 에 확인한다** — 우리 로그는 증인이 아니다.

상세는 [`docs/LESSONS.md`](docs/LESSONS.md) §2 (교훈 13건) · 설정은
[`docs/USER-TASKS.md`](docs/USER-TASKS.md) 「폰에서 굽기」(붙여넣기 시트).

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
    🔴 발행 규격(일요일 제외 20:00 · 캡션 한 줄 · 채널 명시)은
    [ADR-0185](docs/decisions/0185-publishing-cadence-caption-line-and-explicit-channel.md)가 권위이고
    슬롯은 **손으로 세지 말고 `scripts/next-slot.py`** 로 고른다(손으로 세다 슬롯이 겹쳤다).
  · 🆕 **음성 녹음 — «작가 소개» 편에서만**([ADR-0176](docs/decisions/0176-owner-voice-is-for-author-reels-only.md)
    이 [ADR-0158](docs/decisions/0158-voice-is-the-owner-face-stays-milly.md) 범위를 좁혔다).
    사장님이 **화자로 서는** 편(작가·자기 소개)만 직접 녹음한다:
    `python3 scripts/gen-voice-onetake.py <폴더> --print-script` → 녹음 → `--takes <폴더>`.
    🔴 **그 밖의 편은 전부 TTS 가 기본이다** — `--takes` 없이 그냥 돌린다(✅ 자동 쪽이다).
    2026-09-02 에 이 줄을 «전 편»으로 읽고 배역 편의 녹음을 사용자에게 넘겨 한 왕복을 날렸다.
  → 인스타 **공개·로그아웃** 취득은 이제 자동이다([ADR-0045](docs/decisions/0045-public-logged-out-fetch-allowed.md)).
    로그인·쿠키·가짜 계정은 여전히 금지고, 댓글 «본문»도 안 받는다(수치만).
- 사용자에게 **분석을 시키지 않는다.** 캡처만 받고 분석·기록은 AI가 전부 한다.
  URL만 오면 `docs/QUEUE.md`에 쌓고 캡처 요청은 **묶어서 1회**.

## 🔴 세션이 여럿이다 — 커밋 위생 (2026-08-18 신설)

이 레포는 **여러 세션이 동시에** 작업한다. 그래서:

1. **자기가 만진 파일만 `git add` 한다.** `git add -A` · `git add .` · `git commit -a` **금지**
   (`settings.json` deny 로 막혀 있다). 2026-08-18 에 한 세션이 `-A` 로 다른 세션의 미커밋
   작업을 자기 커밋에 쓸어넣었고, 이력에서 «무엇이 왜 바뀌었나»를 못 찾게 됐다.
2. **남의 미커밋 변경을 고치지 않는다.** 내가 안 만진 파일이 `M` 으로 떠 있으면 다른 세션 것이다.
   그 파일이 깨져서 내 작업이 막히면 **고치지 말고 알린다** (`ListAgents` → `SendMessage`).
3. **소관을 먼저 확인한다.** 지금 분담은 [ADR-0018](docs/decisions/0018-reel-acting-derived-from-emotion.md) 에 있다 —
   음성·텍스트 / 계약·렌더·장면. 남의 레인 결정은 **ADR 에 적어 넘기고 구현하지 않는다.**
4. **스크립트가 잡는 «고정 이름»은 전부 충돌 지점이다** — 포트·임시파일·브라우저 프로파일.
   2026-08-18 에 두 세션이 동시에 렌더하자 한 편의 착지 카드·CTA 가 **다른 편 내용으로 나갔고**
   렌더도 픽셀 게이트도 통과했다. 겹친 자리가 넷이었고, 그중 하나는 청소용 `pkill` 이
   **남의 브라우저를 렌더 도중에 죽이는** 것이었다. 새 스크립트는 `$$` 로 가르고 `trap` 으로 치운다.
   확인은 **두 입력을 동시에 돌려** 각자 자기 결과가 나오는지 보는 것이다 — 순차 실행은 못 잡는다.
   (원칙: canon `dev-shared-names-collide-across-sessions`)
5. 같은 요구를 두 세션이 받으면 **먼저 심은 쪽을 살린다.** 중복 구현이 제일 비싸다
   (2026-08-18: 착지 카드 속도·표정을 양쪽이 각각 만들었다).
6. **브랜치는 `main` 에서 딴다. 남의 브랜치 위에서 갈라지지 않는다** (2026-08-19 신설).
   🔴 실측: 카드뉴스 훅 세션이 `feat/story-reel` **작업 도중**에서 워크트리를 팠다. 그래서
   카드뉴스 17커밋이 릴스 103커밋을 업게 됐고, **머지하려면 남의 미완성 작업을 대신
   main 에 올려야 하는** 상황이 됐다. 골라내는 것도 안 됐다 — 겹치는 파일이 24개였고
   내 작업이 그 103커밋이 바꿔놓은 상태 위에 서 있었다. 결국 릴스가 PR 을 먼저 내고
   그게 머지된 뒤에야 얹을 수 있었다(PR #2 는 138커밋이 됐다).
   → `git fetch && git switch -c <이름> origin/main`. 격리(워크트리)는 옳았지만
   **기준점이 틀렸다.**
   → 그리고 **하루 안에 닫는다.** 안 끝났으면 끝난 부분만 올린다 — PR 이 커질수록
   남이 갈라질 자리가 낡고, 그 위에서 갈라진 사람이 같은 값을 다시 치른다.
   🔴 **이 문단은 2026-08-19 에 옳게 쓰여 있었는데 2026-08-25 에 그대로 재발했다.**
   규칙이 틀린 게 아니라 **규칙에 기계가 한 줄도 없었다.** 그래서 이제 도구가 있다:
   `./scripts/branch-start.sh <이름> [--worktree]` — fetch → `origin/main` 에서만 딴다.
   이미 있는 이름이면 거부한다(머지된 브랜치를 되살려 쓰는 게 사고의 시작이었다).
   **ADR 번호도 여기서 받는다** — 🔴 2026-09-02 부터 «세는» 게 아니라 **«받는다»**
   (`origin` 의 `refs/adr-claims/NNNN` 예약 · [ADR-0174](docs/decisions/0174-adr-numbers-are-claimed-not-counted.md)).
   🔴 **브랜치 도중에 하나 더 필요하면 손으로 세지 말고 `./scripts/adr-claim.sh`** —
   그 자리가 없어서 2026-09-02 에 한 시간 안에 두 번 겹쳤다(0169 · 0170).
   🔴 **받은 번호는 계속 당신 것이다.** 더 큰 번호가 생겨도 버리지 마라 — 필요한 건
   «최댓값»이 아니라 «유일성»이다. 멀쩡한 예약을 「낡았다」고 버린 것이 사고의 시작이었다.
   🔴 **검사 규칙 번호도 같다** (`S77`·`P9`·`R11-16` … · 2026-09-02 신설 ·
   [ADR-0193](docs/decisions/0193-rule-numbers-are-claimed-not-counted.md)).
   ADR 은 «받는데» 규칙 번호는 아직 «세고» 있었다 — 그래서 같은 날 두 브랜치가 각각
   `S73`·`S74` 를 새로 심었고 **둘 다 머지됐다.** 8월엔 `S61` 이 같은 병을 앓았고
   **열흘 넘게 아무도 못 봤다**: 시험이 규칙을 **번호로 grep** 하니 번호가 같으면
   **남의 시험이 내 규칙의 증거**가 된다(양쪽 다 초록이었다).
   → 새 규칙을 심기 전에 `./scripts/rule-claim.sh <접두어>`
     (`S` 대본 · `P` 프롬프트 · `R11`·`R` 렌더 · `A`·`B`·`Q` 캡션 · `K` 클립 · `C` 하네스).
   → 머리글은 `# ── SNN. <제목> ── (신설일 · ADR-NNNN)`. **제목이 있어야**
     `check-harness` **C8** 이 «같은 규칙의 둘째 강제 자리»(정상)와 «남의 번호를 밟은
     새 규칙»(사고)을 가른다. 안 받고 심으면 C8 과 `premerge-check` **ⓘ** 가 머지 때 잡는다.
   🔴 **낡은 base 의 진짜 값은 «헛수고»다** (2026-08-28 실측). 릴스 두 편 제목만 바꾸면
   되는 일에서, 「이미 규격화된 커버 흐림」을 찾으려고 브랜치 히스토리를 뒤져 옛 커밋
   (스크림 .30)을 CSS·템플릿에 **손으로 이식**했다. `origin/main` 에는 이미 **.38 +
   적용 갈래까지 늘어난 최신판**이 있었고, 손이식은 워크트리를 새로 파면서 통째로
   버려졌다. **규격은 브랜치 히스토리가 아니라 `origin/main` 에 있다** — 고치기 전에
   `git diff HEAD origin/main -- <파일>` 을 먼저 본다.
   → 기계: `.claude/hooks/warn-stale-file.py` — Edit·Write 대상 파일을 `origin/main` 이
     앞서 있으면 그 자리에서 알린다(경고만 · 판단은 사람이).

7. 🔴 **«끝»은 push + PR 이다** (2026-08-25 신설 · 절대룰 8).
   🔴 **2026-09-02 에 한 칸 더 갔다 — 이제 «끝»은 머지다.** 아래 11 을 읽어라.
      이 문단은 그 앞 단계의 근거로 남긴다(왜 로컬 커밋이 끝이 아닌지).
   실측: 두 브랜치 **36커밋**이 로컬에만 있었고 열린 PR 이 **0개**였다. 그중 하나는
   원격에 브랜치조차 없었다. **안 밀린 것은 다른 세션이 fetch 해도 못 본다** —
   그래서 두 세션이 같은 결정을 따로 하고 ADR 번호가 넷 겹쳤고, 사용자가 같은 지시를
   두 번 했다(「보드 블러 그게 시스템에 없었니?」 — 있었다, 다른 브랜치에).
   → `./scripts/branch-finish.sh` — fetch → **내 범위**의 안 커밋된 것 확인 →
     ship-check(대본을 만졌으면) → push → **origin 도달 검증** → PR.
     하나라도 빠지면 끝난 게 아니다.
   🔴 «내 범위»인 이유 (2026-08-27 실측): 예전엔 `git status` **전체**가 비어야 통과했다.
     이 레포는 워킹 트리가 늘 더러워서(§1·2) **남의 untracked 20개** 때문에 멈췄고,
     그 안내(「커밋하고 다시 부르세요」)는 §1 이 금지한 짓이었다 — 사람이 push·PR 을
     손으로 밟았다(PR #60). **이 규칙을 세우려던 가드가 이 규칙을 막았다.**
     이제 막는 건 둘뿐이다: ⓐ `origin/main...HEAD` 가 만진 경로의 미커밋 변경
     ⓑ staged 된 것. 나머지는 경고만 하고 지나간다.

8. 🔴 **워크트리는 레포 안 `.claude/worktrees/` 에 판다** (2026-08-25 신설).
   밖에 파면 **이 레포의 `.claude/settings.json`·훅이 하나도 안 걸린다.**
   2026-08-25 에 세션이 홈에서 열리고 워크트리를 `scratchpad` 에 파는 바람에
   규칙 1(`git add -A` 금지)이 그냥 통과했다 — 기계로 올려 둔 규칙이 무력화됐다.
   **격리하면 강제도 같이 격리된다.**
   → 전역 훅(`~/.claude/hooks/`)의 `block-main-commit.sh`·`block-merged-branch-push.sh`
     범위를 이 레포까지 넓혀 뒀다(wonder-words-ai 에서 실측 검증된 것들이다).
     🔴 같이 고친 것: 그 훅들이 `-C` 만 보고 **`cd <워크트리> && git ...` 표기를 놓쳐**
     엉뚱한 체크아웃의 브랜치를 읽고 있었다. 안전한 척만 하는 가드는 없는 가드보다 나쁘다.
   🔴 **격리되는 건 강제만이 아니다 — 설정도 같이 격리된다** (2026-08-26 · 2번째 사례).
     `.env` 는 gitignore 라 `git worktree add` 가 안 가져와서 새 워크트리엔 **API 키가
     하나도 없었고**, `gen-scenes.sh` 는 컷마다 `❌` 만 찍고 `✅ 0 장` 으로 끝났다
     (키 없음과 모델 거부가 구분이 안 됐다).
   🔴 **설정만이 아니다 — 산출물도 같이 격리된다** (2026-08-28 · 같은 병의 재발).
     위 문단을 고칠 때 심은 기계(`_link-env.sh`)가 **`.env` 한 자리에만** 있었다.
     규칙은 넓고 기계는 좁았다. 그래서 새 워크트리에서 `speech-rate.py --measure` 가
     「잰 행이 0개」로 죽었다 — 원장(`voice/.lines.json`)은 **추적되는데** 짝인
     `voice/*.mp3` 는 `*.mp3` 무시 규칙에 걸려 안 따라왔다. 사람이 손으로 293개를 이었다.
     **«추적되는 원장 + 안 추적되는 짝»인 자리는 전부 이 병을 앓는다.**
     → `_link-worktree.sh` 가 `.env` 와 산출물(`voice/*.mp3`·`scenes/*.png`)을 **같이** 잇는다.
       셋을 지킨다: ⓐ링크가 아니라 **복제**다(링크면 워크트리의 ffmpeg 한 줄이 본
       체크아웃의 마스터를 뚫는다 — §커밋 위생 4 의 그 사고를 새 경로로 만드는 셈이다)
       ⓑ**짝인 원본이 갈린 자리는 안 가져오고 말한다**(낡은 그림 위에 새 대본은 안 터진다)
       ⓒ`frames/*.png` 는 **일부러 안** 가져온다 — 렌더 게이트의 입력이라, 깔아 두면 내
       렌더가 조용히 실패해도 옛 프레임으로 통과한다.
   🔴 **그 기계가 «나가는 쪽» 한 방향뿐이었다 — 돌아오는 길이 없었다** (2026-09-03 신설 ·
     [ADR-0236](docs/decisions/0236-artifacts-born-in-a-worktree-must-come-home.md)).
     편이 **워크트리에서 태어나면** 이진 산출물이 본 체크아웃에 한 번도 안 오고, 그
     워크트리를 지우는 순간 **같이 죽는다.** git 이 든 텍스트만 남는다.
     실측: 예약된 릴스 세 편(깜깜한방·비교당할때·미워)의 `scenes`·`clips`·`voice` 가
     전부 0개가 됐다. 워크트리 11곳·R2·git·휴지통·로컬 스냅샷 어디에도 없었고,
     커버 규격(ADR-0210)을 못 입혔다. **누가 지운 게 아니라 돌아올 길이 없었다.**
     → `branch-finish.sh` 가 판정보다 **먼저** `return-artifacts.sh` 를 부른다(막지 않는다).
       손으로도 부른다: `./scripts/return-artifacts.sh [--all]` — 워크트리를 지우기 전에.
       `worktree-gc.sh` ④ 에 걸린 워크트리는 이걸 돌리면 **스스로 풀린다**(ADR-0205 의 출구).
   🔴 **이 문단도 §6 과 같았다 — 규칙만 있고 기계가 없었다.** 그래서 실측으로
     워크트리 10개 중 2개가 `scratchpad` 에 파여 있었다(거기선 이 규칙 전체가 안 걸린다).
     → 이제 **`git worktree add` 를 직접 못 친다** (`guard-worktree-add.py`). 길은 둘이다:
       · 새 브랜치       `./scripts/branch-start.sh <이름> --worktree`
       · 이미 있는 브랜치 `./scripts/worktree-attach.sh <브랜치>`  (PR 검토·이어받기)
     둘 다 레포 안에 파고 `.env` + 산출물을 잇는다(`_link-worktree.sh` 한 곳에서).
     🔴 **막기만 하면 사람은 생짜 명령으로 돌아간다** — 그래서 길을 같이 냈다.
   🔴 **지울 때도 같다 — «깨끗하다»는 «아무도 안 쓴다»가 아니다** (2026-09-02 신설 ·
     [ADR-0205](docs/decisions/0205-a-clean-worktree-is-not-an-unused-one.md)).
     워크트리가 21개·11GB 까지 불어나 「미커밋 0 + main 에 다 들어감」인 12개를 지웠는데
     **그중 셋이 살아 있는 세션의 작업 폴더였다.** `.claude/hooks/` 가 같이 사라져 훅이
     파일을 못 찾자 그 세션들은 **Bash 가 통째로 막혀 스스로 복구도 못 했다.**
     §8 의 「격리하면 강제도 같이 격리된다」의 **거울상**이다.
     🔴 틀린 자는 **파일 mtime** 이었다 — 세션은 파일을 안 건드리고도 그 폴더에 붙어 있다
     (막 시작했거나 · 읽기만 하거나 · 사람 답을 기다리거나). 옳은 자는 **프로세스의 cwd** 다.
     → `./scripts/worktree-gc.sh` — 넷을 보고 하나라도 걸리면 안 지운다:
       ①산 세션이 cwd 로 쓴다 ②미커밋 ③main 에 없는 커밋 ④본 체크아웃에 없는 유료 산출물.
       기본은 판정만. 지우려면 `--remove` 를 명시한다.
     → 되살릴 때는 **같은 경로·같은 브랜치**로 (`worktree-attach.sh <브랜치> <폴더이름>`).
       세션의 cwd 가 그 경로라 경로가 같아야 그 세션이 산다.

9. 🔴 **«안 터지고 조용히 틀리는» 자리는 기계가 본다** (2026-08-25 신설).
   실측: 하루에 셋이 났고 **셋 다 실패하지 않았다.** ①`voice/.gaps.json` 을 읽는 쪽만 남고
   쓰는 쪽이 사라져 `fit-to-voice` 가 예외를 먹고 상수로 떨어졌다 ②`for f in $(git ls-files)`
   가 한글 경로를 건너뛰고 「0건 ✓」이라고 **거짓 보고**했다 ③렌더가 아는 타입과 검사기가
   아는 타입이 갈려 검사기가 «실패»가 아니라 **헛돌았다.**
   → `python3 scripts/check-harness.py` — 파일 계약(쓰는 쪽↔읽는 쪽) · 목록 계약 · 전수 검사
     안전성. 새 중간 산출물을 만들면 `CONTRACTS` 표에 적는다(안 적으면 이 검사가 보고한다).
   → **전수 검사는 `scripts/_repo_files.py` 로 돈다.** `git ls-files` 를 루프에 그대로 쓰지
     않는다 — 이 레포는 편 폴더가 전부 한글이라 그 병이 «가끔»이 아니라 **항상**이다.
     그리고 `cd <한글경로>` 대신 **절대경로**를 쓴다(2026-08-25 에 `.accept` 4개가 레포
     루트에 떨어졌다).

10. 🔴 **병합에는 주인이 있고, 정지는 파일로 건다** (2026-08-25 신설).
   실측: 한 세션이 판정 중이던 병합을 다른 세션이 「주인 없이 한 시간 떠 있다」고 보고
   인수해 커밋했다. **인수한 쪽이 틀린 게 아니다 — `.git/MERGE_HEAD` 에 주인이 안 적힌다.**
   같은 날, 「음성 굽기 멈춰라」를 세 세션에 손으로 보냈고 **세션 이름이 바뀌어 한 번
   실패했다.** 사람이 라우터면 사람이 단일 장애점이다.
   → 병합을 시작하면 `./scripts/merge-guard.sh claim`. 남의 병합 위에서 커밋하려 하면
     훅이 알린다(**막지는 않는다** — 주인이 죽은 병합을 아무도 못 치우면 반대 사고다).
     인수는 명시적으로: `./scripts/merge-guard.sh takeover`.
   → 조용히 틀린 산출물이 나올 상태면 `./scripts/halt.sh set voice "<이유>"`. 위험
     스크립트가 시작할 때 스스로 멈춘다(`exit 3`). 해제도 파일로 남는다.
     정지 신호는 **워크트리 전부가 공유**한다(`--git-common-dir`).

11. 🔴 **머지도 시스템이 한다 — «끝»은 도착이다** (2026-09-02 신설 · 사용자 확정 ·
    [ADR-0170](docs/decisions/0170-finish-means-arrival-not-a-pull-request.md)).
    §7 이 «로컬 커밋은 끝이 아니다»로 한 칸 올렸는데, **PR 도 끝이 아니었다.** 열린 PR 은
    다른 세션이 fetch 해도 «아직 안 들어온 것»이라 그 위에서 갈라질 수 없다 — §7 이 세운
    문제가 한 칸 뒤에서 그대로 재발했다. `branch-finish.sh` 가 머지까지 간다.
    → **게이트가 유일한 심판이다.** 이 레포엔 CI 도(`.github/` 자체가 없다) 사람 리뷰어도
      없다. 그래서 판정은 `scripts/premerge-check.sh` **한 곳**에 있다:
      halt · 미커밋 · **origin/main 통합** · `check-harness.py` · **바뀐 검사기의 짝 시험** ·
      `ship-check` · `check-adr-citations`.
    🔴 **게이트를 «내 브랜치»가 아니라 «합친 상태»에서 돌린다.** PR #118 이 그래서 깨졌다 —
      양쪽이 각자 초록인데 **합집합을 아무도 안 돌려 봤고**, ADR 번호 셋이 틀어진 채 main 에
      올라갔다(PR #121 로 회수). **각자 초록 ≠ 합집합 초록.**
    🔴 **편 산출물도 자동으로 나간다 — 대신 `ship-check` 가 하드다**
      ([ADR-0177](docs/decisions/0177-episodes-merge-automatically-and-ship-check-is-hard.md)).
      같은 날 오전엔 반대였다: 「편이 걸리면 사람 승인 없이는 안 머지」. 그 조건은
      **사용자 지시에 없었고**(지시는 「머지도 시스템이 해야해」 한 줄이었다) **게이트 ②를
      대신하지도 못했다** — 사람이 보는 자리는 여전히 파이프라인 밖이라, 막힌 건 머지뿐이고
      승인은 승인대로 안 받은 채 브랜치만 쌓였다. §7 이 세운 빚 그대로다.
      👉 **사람이 안 볼 것이면 기계가 본다.** 그래서 `ship-check` 실패는 다시 머지를 막는다.
    🔴 `--merge-content` 는 **무력이다** — 받되 아무 일도 안 한다. 문서·다른 세션의 기억에
      남아 있어 «모르는 인자»로 죽이지 않을 뿐이다. **사람이 더 볼 게 남았으면 `--no-merge`.**
    🔴 배운 것 — **«막는 게이트»와 «헛도는 게이트»는 겉이 같다.** 옛 `branch-finish.sh` §③ 은
      대본이 걸리면 ship-check 를 요구하도록 **옳게 적혀 있었는데 한 번도 안 걸렸다.**
      `git diff --name-only` 가 한글 경로를 따옴표로 감싸 grep 이 못 잡았다 — 실측 **654개 중
      653개**를 놓쳤다(ASCII 인 `README.md` 하나만 잡혔다). 통과처럼 보였을 뿐이다.
      → 경로는 **`-z`(NUL)** 로 받는다. 그리고 `$(...)` 에 담지 않는다 — 명령 치환은 NUL 을
        **먹어서** `-z` 를 쓰고도 전부 한 줄이 된다. `while IFS= read -r -d ''` 로 받는다.
      → 그리고 **bash 3.2**(macOS 기본)에서 돈다: `mapfile -d`·`declare -A` 는 없다.

## 지식 배선 (여기가 아니라 저기가 진실)

| 무엇 | 어디 | 언제 읽나 |
|------|------|----------|
| 문서·지식을 다루는 원칙 (P0~P8) | **원칙 본문은 second brain canon** · 이 레포의 적용 사례는 `docs/PRINCIPLES.md` | 구조를 바꾸려 할 때 |
| **콘텐츠 원칙** (훅·전환·대비·CTA·서사) | `~/dev/second-brain-knowledge/canon/content/` — **이 레포가 준 지식이 여기 모여 있다.** 원칙 자체를 고칠 일이 있으면 거기서 고친다 | 구성이 안 먹힐 때 |
| **개발 교훈·하네스 패턴** (프로젝트 무관) | `~/dev/second-brain-knowledge/canon/ai-native-dev/` — frontmatter `description`으로 먼저 걸러라 | 도구·환경 문제를 만났을 때 |
| **의사결정 자문** (포지셔닝·오퍼·타겟) | `~/dev/second-brain-knowledge/advisors/_panel.md` — 반드시 `opposes` 쌍을 같이 소환 | 방향이 갈릴 때 |
| 🆕 **기업 방향 · 사업 3층 · 12개월 로드맵** (2026-09-22 확정) | `docs/DIRECTION.md` — **사장님이 직접 쓴 것**이고 회사 방향의 유일한 권위. 커머스는 축 전환이 아니라 생태계 **세 번째 층**이다 — 절대룰·North Star·POSITIONING 은 **안 바뀌었다**. 판정·충돌 해소는 [ADR-0475](docs/decisions/0475-commerce-is-a-third-layer-not-a-new-axis.md) | **회사가 어디로 가는지 물을 때** · 커머스·굿즈·착장·PB 얘기가 나올 때 · 「이거 절대룰 2 위반 아닌가」 싶을 때 |
| **브랜드 정의 · 계정 간판** (본질·축·화자·메시지 3층·이름칸·소개글·핀) | `docs/POSITIONING.md` — 「우리 계정이 뭘 파는 계정인가」의 **유일한 권위**. 문안 실물은 `brand/profile.json`, 기계는 `scripts/check-profile.py` | **간판·소개·외부 소개 문구를 쓸 때** · 새 채널을 열 때 |
| **시리즈 세계관** (「밀리는 못말려」 · 🔴 트랙 보관 중 · ADR-0348) | `docs/SERIES-BIBLE.md` — 시트콤 트랙 **인물의 유일한 권위**(지우지 않는다). 형식은 `docs/_archive/REEL-SITCOM.md`, 결정은 [ADR-0336](docs/decisions/0336-the-track-turns-into-a-family-sitcom-series.md) · 🔴 **축 되돌림은 [ADR-0342](docs/decisions/0342-the-axis-returns-to-mind-reading.md)** | **시트콤 편을 명시적으로 시킬 때만** (기본 축이 아니다) |
| **회의 루틴 · 웹 오피스 — 🔴 폐지** (2026-09-14 · CEO) | 루틴은 지웠고 스킬은 `.claude/_archive/skills/office-meeting` 에 보관. 지난 회의록·보고서·결정은 `office/` 에 그대로 있고 **결정 원장은 계속 권위**다(`office/README.md`). 설계는 `docs/OFFICE.md` · 결정은 [ADR-0347](docs/decisions/0347-company-v2-web-office-characters-and-autonomous-meetings.md) | **사람이 「회의 열어줘」라고 명시할 때만** — 자동으로는 안 돈다. 열린 결정은 평소 대화에서 닫는다 |
| 🆕 **회사 설계서** (부서 7 · 운영 리듬(시계) · 회의실 · 순서 A~E) | `docs/COMPANY.md` — 회사 «전체»의 유일한 설계서. 빈자리는 `performance-planner`·`follow-reason-referee`·`performance-analyst`. 결정은 [ADR-0346](docs/decisions/0346-the-company-departments-rhythm-and-the-meeting-room.md) | **회사 구조·루틴·회의실을 만들거나 바꿀 때** |
| 🆕 **장면 그림을 «드라마»로 굽는 법** (한 장면·시간 순 · 무대 가르기 · 앵글 분배 · 소품 · 옷은 서명 · 마지막은 표정 · 함정 6) | `docs/SCENE-DIRECTING.md` — **그림의 유일한 권위**. 2026-09-22 사장님 「사진이 다 연결되어야 하는데 하나의 흐름처럼 드라마처럼」에서 나왔고 근거는 전부 그날 실측이다. 기계는 `scene-prompt.py`(드라마 블록·옷 잠금·컷 단위 주인공)·`gen-scenes.sh`·`clip-prompt.py`(마지막은 얼굴) | **편의 `scene`·`props` 를 쓰기 전에** · 그림이 편마다 비슷해 보일 때 · 같은 컷을 두 번 다시 굽게 됐을 때 |
| 🆕 **제작국 부서 지도 · 연출 문법** (대사=입 · 속마음=얼굴로 다가감 · 회상 표지) | `docs/PRODUCTION.md` — 부서·직원·Phase 의 **유일한 지도**. 카메라 어휘는 `docs/CINEMATOGRAPHY.md`. 직원은 `cinematographer`·`script-supervisor`, 기계는 `K84`·`K85`. 결정은 [ADR-0345](docs/decisions/0345-a-directing-department-inner-voice-approaches-the-face.md) | **컷을 어떻게 찍을지 정하거나 굽기 직전** |
| 🆕 **연구 선생님 말투** (되감기 포맷 정리 컷 · 눈높이 이식 · 실존 인물 금지) | `docs/TEACHER-VOICE.md` — 하단 흉상 카드 어투의 **유일한 권위**. 사람은 `teacher-voice` 에이전트, 기계는 `S73`(ADR-0180). 결정은 [ADR-0343](docs/decisions/0343-rewind-format-and-the-teacher-voice.md) | **선생님 줄을 쓰거나 고칠 때마다** |
| **F3 골든 스펙** (사용자 확정 최종 형식) | `docs/F3-GOLDEN.md` — 「아이가 거짓말하는 순간 Top 3」를 해부한 것. **F3 를 쓰기 전에 먼저 읽는다** | F3 기획·대본을 시작할 때 |
| 🔴 **대본 제0규칙** (첫 줄 정지력 · 끝까지 · 내 이야기 · 몰입) | `docs/SUBSTANCE.md` **§0-A** — 2026-09-16 사용자 확정. **다른 모든 대본 규칙보다 위**다 | **대본을 쓸 때 · 굽기 전 심판 · 구운 뒤 재검수** — 자를 세 자리에서 댄다 |
| **대본 «내용» 관문** (통념 꺾기·페이오프 배치·구체 보존·클리셰) | `docs/SUBSTANCE.md` — 형식은 REEL-GRAMMAR·REEL-SITCOM 이 보고 **«볼 이유»는 여기가 본다** (ADR-0040) | **대본·자막을 쓸 때마다** — 게이트 ① 승인 요청에 내용 3문 표 첨부 |
| **캡션 · 첫 댓글 문법** (후킹·감정 유도·부모 심리) | `docs/CAPTION-COMMENT.md` — 카드뉴스·릴스 **공통 권위**. `scripts/check-comment.py` 가 기계로 본다 | **캡션이나 첫 댓글을 쓸 때마다** |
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
