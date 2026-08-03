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

## 절대룰 (모든 산출물에 강제)
1. **해요체 하나로. 합니다체 금지.** 선언문·CTA도 예외 없다. 한 문단에 두 어투 섞기 = 최악. (제품 확정 2026-08-01)
2. **제품 직접 광고 금지.** 콘텐츠 본문은 100% 가치·후킹. 제품은 **맨 끝 CTA에서만** (카드뉴스=마지막 1장, 영상=엔드카드).
3. **CTA 1순위 = 팔로우** (지금은 오디언스 성장 단계). 제품 링크는 소프트 2순위, 혜택 프레이밍. CTA 최대 2개.
4. **타인 콘텐츠 복제 금지.** 포맷·주제만 참고, 산출물은 100% 오리지널. 인스타/틱톡 자동 크롤링 안 함(반자동 큐레이션).
5. **가격·할인 프로모 언급 금지.** (N원 단일가, 폐기된 할인 재론 금지.)
6. **아이 개인정보·얼굴·음성 수집 없음.** 콘텐츠는 부모 대상.
7. 팩트(조회수·수치·경쟁사)는 추측 금지. 모르면 "확인 필요"로 표시.

## 하네스: 마케팅 콘텐츠 제작
**목표:** 트렌드 벤치마킹 → 오리지널 카드뉴스 반자동 제작 (승인 게이트 필수).

**트리거:** 카드뉴스 제작 요청 시 `make-cardnews`, **릴스/영상 제작 요청 시 `make-reel`**.
카드뉴스와 릴스는 **별도 주제·별도 스크립트**다(같은 내용의 영상판이 아니다). 트렌드 수집/분석 요청 시 `make-cardnews` 스킬을 사용하라. 트렌드 수집만 필요하면 `collect-trends`. 단순 질문은 직접 응답.
사용자가 "어떻게 하면 되지"류로 물으면 `docs/WORKFLOW.md`를 근거로 답한다.

**구조 다양성 (필수):** 카드뉴스마다 `docs/RECIPES.md`에서 **최근 3건과 다른 흐름 레시피**를 고른다.
같은 순서를 반복하면 모든 카드뉴스가 똑같이 생겨 재미가 없다. 브랜드(폰트·색·마크)는 고정, 흐름은 매번 변경.

**에이전트/스킬:** `.claude/agents/`, `.claude/skills/`가 진실 (여기 목록 복제 안 함).

**자동화 경계 (헷갈리지 말 것):**
- ✅ 완전 자동: YouTube 실지표 수집(`scripts/collect-youtube.sh`) · 트렌드 분석 · 주제 선정(`docs/TOPICS.md`)
  · 카피 · 장면 이미지 생성(`scripts/gen-scene.sh`, 캐릭터 참조 고정) · 카드뉴스 렌더
- ❌ 사람 필요: **인스타·틱톡 캡처 투입**(크롤링·링크열람 모두 차단) · 최종 승인 · 게시
- 사용자에게 **분석을 시키지 않는다.** 캡처만 받고 분석·기록은 AI가 전부 한다.
  URL만 오면 `docs/QUEUE.md`에 쌓고 캡처 요청은 **묶어서 1회**.

**변경 이력:**
| 날짜 | 변경 내용 | 대상 | 사유 |
|------|----------|------|------|
| 2026-08-01 | 초기 구성 (에이전트 4 · 스킬 3) | 전체 | MVP: 인스타 카드뉴스 파이프라인 |
| 2026-08-01 | 문장 규칙 4개 추가(줄바꿈·길이상한·자연스러움·감정반전 훅) + 템플릿 `word-break: keep-all` | BRAND.md §4-1, agents/cardnews-writer, brand/templates | 렌더 검수에서 어절 중간 끊김·3줄 제목·어색한 카피 발견 |
| 2026-08-01 | **6장 구조 확정 + 이미지 슬롯 도입**(핵심 3장에만 일러스트) + `scripts/gen-illustration.sh`(제품 크레용 파스텔 화풍) + 정보형 훅 규칙 | BRAND.md §4·§4-0·B-1, agents/writer·designer, brand/templates, scripts | 4장·텍스트온리는 정보량·임팩트 부족. 제품 화풍 상속으로 브랜드 일치 |
| 2026-08-01 | 이미지 **비율 규격**(`aspect-ratio`, 고정높이 금지) + 후킹 **풀블리드**·로고 알약배경 + 후킹 이미지 "감정 대비" 규칙 | BRAND.md §4-0, agents/cardnews-designer, brand/templates | 고정 360px 크롭으로 인물이 잘려 "찌부"됨. 후킹 장 임팩트 부족 |
| 2026-08-01 | **TOPICS.md(토픽 지도 6기둥) + BENCHMARKS.md(계정 티어 A/B/C, 국내+미국)** 신설, 에이전트 배선. inbox 투입 절차 문서화 | docs/TOPICS·BENCHMARKS, data/inbox/README, agents/strategist·scout | 매번 백지 기획 방지. 국내 벤치마크에 초등+ 채널이 섞여 타겟 이탈 위험 |
| 2026-08-01 | **YouTube 자동수집 스크립트** 구현 + 자동화 경계 명문화 + URL 큐(QUEUE.md) 도입 | scripts/collect-youtube.sh, CLAUDE.md, skills/collect-trends, docs/QUEUE | "뭐가 자동인지" 불명확했음. 인스타는 링크열람도 차단 → 캡처만 사람, 분석은 AI |
| 2026-08-01 | **템플릿 전면 재설계** — 슬라이드 타입 5종(hook/quote/note/list/cta) · 노트질감 · 형광펜 마크업 · 통일 브랜드마크 + **DESIGN-STANDARD.md(이쁨의 기준 9개 체크)** 신설 | brand/templates, docs/DESIGN-STANDARD·SWIPE-FILE, agents/writer·designer | @benchmark_l 레퍼런스 분석: 6장이 다 같은 레이아웃 = 재미없음. 리듬·형광·레이어가 재미의 핵심 |
| 2026-08-01 | YouTube API 키 배선 + `.gitignore` | .env, .gitignore | 실수집 검증 완료(73개 영상) |
| 2026-08-01 | **타입 9종으로 확장**(+stat·compare·script·big) · **8장 기본**(6→8) · `{{작게}}` 마크업 · 코랄 배경 형광 분기 | brand/templates, DESIGN-STANDARD, agents/writer | 5종·6장으론 리듬·정보량 부족. compare(❌/⭕)·script(말풍선)는 육아 카드뉴스 저장률 최고 포맷 |
| 2026-08-01 | **파이프라인 실전 1건 완주** — 유튜브 73개 실수집→분석→주제선정→8장 제작→승인 | data/trends, output/approved/2026-08-01-화난마음-이야기 | 전 구간 작동 검증. 사람 개입 = 승인만 |
| 2026-08-01 | **RECIPES.md(흐름 레시피 6종) + WORKFLOW.md** 신설 · 타입 11종(+cover·checklist) · "최근 3건과 다른 레시피" 규칙 | docs/RECIPES·WORKFLOW, brand/templates, skills/make-cardnews, agents/writer | 시퀀스 고정 시 모든 카드뉴스가 똑같이 생김. 브랜드는 고정·흐름은 변경으로 분리 |
| 2026-08-01 | **CTA 재설계 v2** — 계정 정체성 "매일 밤 한 장, 리틀테일"(정기성 약속)을 CTA 주인공으로. 브랜드 슬로건은 서명으로 강등. "나중에 꺼내보세요"류 금지 | docs/FUNNEL·ACCOUNTS, brand/templates, agents/writer | 기존 CTA는 우리 슬로건만 앞세워 팔로우 이유가 없었음. 팔로우를 만드는 건 정기성 약속 |
| 2026-08-02 | **매일 자동 운영 구축** — cron(생성 09:00·게시 21:00·트렌드 월요일) + 인스타 공식 API 게시 스크립트 + 캡션 자동 생성 + 무인 실행 권한 허용목록 | scripts/daily-run·publish-instagram·setup-cron, .claude/settings.json, docs/AUTOMATION | 사람은 승인만. 전체 권한 우회 대신 허용목록 — 유튜브 등 외부 텍스트를 읽으므로 인젝션 방어 |
| 2026-08-02 | cover 타입 **art 필수**로 강제 + 1장 시각요소 규칙 · SETUP-ROADMAP.md 신설 | brand/templates, DESIGN-STANDARD §6, agents/writer, docs/SETUP-ROADMAP | 자동생성 1호가 cover에 일러스트 없이 나가 첫 장이 허전했음(설계 결함) |
| 2026-08-02 | **폰 승인(텔레그램 봇)** — 초안 8장+캡션 푸시, [승인]/[보류] 버튼, 5분 폴러 | scripts/telegram-notify·poll, daily-run, setup-cron, docs/PHONE-APPROVAL | 맥 앞에 없어도 승인 가능. 본인 채팅만 처리해 타인 조작 차단 |
| 2026-08-02 | **영상(릴스) 파이프라인** — 같은 slides.json에서 9:16 렌더 → 23초 mp4. + BLUEPRINT.md(복제 가이드) · USER-TASKS.md | scripts/make-reel.sh, brand/templates(v916·strip), docs/VIDEO·BLUEPRINT·USER-TASKS | 카드뉴스와 첫 화면 조화를 구조적으로 보장. 렌더 함정 4개 실측 기록 |
| 2026-08-02 | **릴스에 나레이션 + 켄번스 모션** — 제품 "엄마" 보이스 상속, 슬라이드 시간=음성 길이 기반. zoompan 폭증 버그 해결 | scripts/gen-narration·make-reel, docs/VIDEO, USER-TASKS(U4-1) | 카드뉴스 슬라이드쇼는 영상만의 가치가 없음. 목소리+모션이 차별점 |
| 2026-08-02 | **릴스 전용 포맷 분리** — reel.html/reel.json(10컷, 대사 중심) · 자막 단계 등장 · 세로 9:16 일러스트 · Gemini Aoede 음성 · 자막 외곽선 | brand/templates/reel.html, scripts/make-reel·gen-narration·gen-illustration·_compose_reel.py, docs/VIDEO | 카드뉴스 슬라이드쇼는 릴스로서 재미가 없었음. 합성 인자 NUL 누락·zoompan 과대스케일 버그도 해결 |
| 2026-08-02 | **릴스 스펙 신설** — REEL.md(구조·레시피 5종) + REEL-PSYCHOLOGY.md(열린고리·자기참조·22초 인터럽트) · 쇼츠 수집 스크립트 · 훅 컷 브랜드마크 제거 | docs/REEL·REEL-PSYCHOLOGY, scripts/collect-shorts.sh, brand/templates/reel.html, data/trends | 릴스를 스펙 없이 만들어 품질이 안 잡혔음. 쇼츠 95편 실측 + 리텐션 리서치로 근거 확보 |
| 2026-08-02 | **릴스 스크립트 스펙 + 전용 에이전트/스킬** — REEL-SCRIPT.md(초 단위 포맷·화풍·피드조화) · reel-writer/reel-designer 에이전트 · make-reel 스킬 · 글자 크기 3단 고정 | docs/REEL-SCRIPT, agents/reel-*, skills/make-reel, brand/templates/reel.html | 릴스를 즉흥 제작해 품질이 안 잡혔음. "폰트가 다 다르다"의 원인은 컷별 글자 크기 제각각 |
| 2026-08-02 | **릴스 1호 제작(스펙 적용)** — Veo 하이브리드(핵심 3컷) + 투명 오버레이 자막 합성 · gen-veo.sh 신설 · 신규 스키마 대응 | scripts/gen-veo·_compose_reel·make-reel·gen-narration, brand/templates/reel.html | Veo 영상 위에도 같은 디자인 시스템 자막을 얹어야 브랜드가 유지됨 |
| 2026-08-02 | **릴스 형식 전면 전환** — 동화책 페이지 넘김(표지→본문→뒷표지) · **나레이션 제거, 자막만** · 전환=slideleft · 컷 길이=글자수 기반 | brand/templates/reel.html, scripts/make-reel·_compose_reel, docs/REEL | 일러스트로 실사 릴스를 흉내내니 엉성했음. 제품이 동화책이므로 형식 자체를 동화책으로 = 차별화 + TTS 어색함 회피 |
| 2026-08-02 | **화풍 전환 + 고정 캐스팅** — 크레용 파스텔 → 제품 마스코트와 같은 플랫 카툰. 밀리·엄마·아빠 참조 시트를 만들어 카드뉴스·릴스가 **같은 배우**를 쓴다. `gen-scene.sh`(참조 이미지 지원) 신설, `gen-illustration.sh` 보관 | brand/assets/character, scripts/gen-scene.sh, agents/cardnews-designer, docs/DESIGN-STANDARD §6 | 카드뉴스와 릴스가 화풍이 갈리면 한 계정으로 안 읽힌다. 배우가 고정되면 그 자체가 팔로우 이유가 된다 |
