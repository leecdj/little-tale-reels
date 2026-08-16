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
4. **먹힌 구조는 이식한다. 산출물은 복제하지 않는다.** 훅 유형·컷 순서·감정 곡선·문형 뼈대까지
   가져오되, 문장·이미지·클립을 그대로 쓰지 않는다(도달이 깎이고 법적 노출이 있다).
   인스타/틱톡 자동 크롤링은 계속 안 한다(ToS·반자동 큐레이션). ([ADR-0012](docs/decisions/0012-benchmark-boundary.md))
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

**훅 다양성 (필수):** 흐름만 돌리면 부족하다 — 재고 11편이 레시피는 6종인데 **훅은 하나**였다
(제목 마지막 줄이 11/11 `…셨죠`). `docs/HOOKS.md`의 **3극**(순수 거울형·선언형·거울-선언 복합형)에서
최근 2편과 다른 걸 고르고, `slides.json` 1장에 **`hook_type` 을 반드시 적는다**
(규칙 22·A7·A8이 기계로 강제).

**에이전트/스킬:** `.claude/agents/`, `.claude/skills/`가 진실 (여기 목록 복제 안 함).

**자동화 경계 (헷갈리지 말 것):**
- ✅ 완전 자동: YouTube 실지표 수집(`scripts/collect-youtube.sh`) · **Reddit·X·Google 니치 리서치**(트랙 C)
  · 트렌드 분석 · 주제 선정(`docs/TOPICS.md`) · 카피 · **카피 검수**(`humanizer` + 자가채점, Phase 3-5)
  · 장면 이미지 생성(`scripts/gen-scene.sh`, 캐릭터 참조 고정) · 카드뉴스 렌더
- ❌ 사람 필요: **인스타·틱톡 캡처 투입** · 최종 승인 · 게시
  → 차단은 **인스타·틱톡에만** 걸린다(ToS. LESSONS K10). 다른 사이트 열람까지 금지가 아니다.
- 사용자에게 **분석을 시키지 않는다.** 캡처만 받고 분석·기록은 AI가 전부 한다.
  URL만 오면 `docs/QUEUE.md`에 쌓고 캡처 요청은 **묶어서 1회**.

## 지식 배선 (여기가 아니라 저기가 진실)

| 무엇 | 어디 | 언제 읽나 |
|------|------|----------|
| 문서·지식을 다루는 원칙 (P0~P8) | **원칙 본문은 second brain canon** · 이 레포의 적용 사례는 `docs/PRINCIPLES.md` | 구조를 바꾸려 할 때 |
| **콘텐츠 원칙** (훅·전환·대비·CTA·서사) | `~/dev/second-brain-knowledge/canon/content/` — **이 레포가 준 지식이 여기 모여 있다.** 원칙 자체를 고칠 일이 있으면 거기서 고친다 | 구성이 안 먹힐 때 |
| **개발 교훈·하네스 패턴** (프로젝트 무관) | `~/dev/second-brain-knowledge/canon/ai-native-dev/` — frontmatter `description`으로 먼저 걸러라 | 도구·환경 문제를 만났을 때 |
| **의사결정 자문** (포지셔닝·오퍼·타겟) | `~/dev/second-brain-knowledge/advisors/_panel.md` — 반드시 `opposes` 쌍을 같이 소환 | 방향이 갈릴 때 |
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
