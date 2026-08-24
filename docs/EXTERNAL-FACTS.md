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
| 🆕 🔴 **Buffer 는 `dueAt` 을 요청한 대로 안 잡는다 — 날짜를 «오늘»로 당기고 시각만 지킨다** · `editPost` 은 `dueAt` 을 **아예 무시**한다(8/26·8/27 을 보내도 저장값이 8/25 로 고정). `SchedulingType` 은 `automatic`·`notification` 둘뿐이라 «커스텀»이 없다. 채널 예약 슬롯(화 17:48·19:16)과도 무관하다 — 저장된 18:00 은 슬롯이 아니다 | 자체 실측 2026-08-25 — `createPost --at 2026-08-26T09:00Z` → 저장 `2026-08-25T09:00Z`. 같은 날 `--at 2026-08-25T06:00Z` 는 정확히 저장됨(=«오늘»이라서). `editPost` 로 옮기기 3회 시도 전부 실패 | 2026-08-25 | 2026-02-25 | `publish-buffer.sh --at` · 🔴 **다음 날 이후 예약은 API 로 못 잡는다** — 사람이 publish.buffer.com 에서 옮겨야 한다 |
| 🆕 **«감정 코칭»은 다섯 요소로 정의된 구조다 — 우리 3단계가 그걸 셋으로 접은 것이다** — 원문 보고(p.244): *"parents (a) said that they were **aware of low intensity emotions in themselves and in their children**; (b) viewed the child's negative emotion as an opportunity for intimacy or teaching; (c) **validated their child's emotion**; (d) **assisted the child in verbally labeling** the child's emotions; and (e) **problem solved with the child, setting behavioral limits**, and discussing goals and strategies"*. 설계는 *"a longitudinal study beginning when the children were **5 years old** and ending when they were **8 years old**"* (초록). Time 2 실측 연령 *"on average, 8 years old (M = 96.9 months; range = 82–110 months)"* (p.252). 표본은 **56가족**(*"53 out of 56 of the families in the initial sample"* · p.252) | Gottman JM, Katz LF, Hooven C. 「Parental Meta-Emotion Philosophy and the Emotional Life of Families: Theoretical Models and Preliminary Data」 [*Journal of Family Psychology* 10(3), 1996, pp.243–268](https://www.johngottman.net/wp-content/uploads/2011/05/Parental-meta-emotion-philosophy-and-the-emotional-life-of-families-Theoretical-models-and-preliminary-data.pdf) · **PDF 원문 p.243·244·251·252 직접 확인** · 결과 요약은 동료검토 2차 출처로 보강([Katz et al., *Clin Child Fam Psychol Rev*, PMC5355507](https://pmc.ncbi.nlm.nih.gov/articles/PMC5355507/)) | 2026-08-24 | — (동료검토 연구 · 플랫폼 사실 아님) | `2026-08-24-부모노트01` PDF 의 뼈대 — 3단계(①자기 감정 자각 ②인정·이름 붙이기 ③한계 설정)가 각각 (a)·(c)(d)·(e) 다. 🔴 **한계를 PDF 안에 적는다**: 표본이 **56가족뿐**이고 논문 부제가 스스로 *"Preliminary Data"* 다. 단일 연구를 처방으로 옮기지 않는다 |
| 🆕 **떼쓰기는 대부분 짧고, 바닥에 드러눕는 건 «시작»이 아니라 «꼭대기»다** — 원문 보고: *"Modal tantrum durations were **0.5 to 1 minute**; **75% of the tantrums lasted 5 minutes or less**."* · *"**If the child stamped or dropped to the floor in the first 30 seconds, the tantrum was likely to be shorter** and the likelihood of parental intervention less."* · *"**Anger rises quickly, has its peak at or near the beginning** of the tantrum, and declines thereafter. Crying and comfort-seeking, components of Distress, slowly increase in probability across the tantrum."* | Potegal M, Kosorok MR, Davidson RJ. 「Temper tantrums in young children: 2. Tantrum duration and temporal organization」 [*Journal of Developmental and Behavioral Pediatrics* 24(3), 2003, pp.148–154](https://doi.org/10.1097/00004703-200306000-00003) · 부모 서술 335명 · 18~60개월 · 초록 전문을 저자 소속 기관 리포지터리([UMN Experts](https://experts.umn.edu/en/publications/temper-tantrums-in-young-children-2-tantrum-duration-and-temporal/))에서 직접 확인 | 2026-08-24 | — (동료검토 연구 · 플랫폼 사실 아님) | `2026-08-19-마트드러눕기` 연구 카드 (ADR-0047 — 착지가 연구로 바뀐 첫 편). 🔴 **연령을 카드에 밝힌다** — 18~60개월이라 우리 타겟(4~8세)의 아래쪽만 겹친다 |
| 🆕 **분리불안 «증상»과 «진단»은 자릿수가 다르다** — 원문 보고: *"prevalence estimates ranging from **3.2% to 4.1%**"*(분리불안장애 SAD) vs *"The prevalence of separation anxiety symptoms without significant interference is much higher, with **up to 50% of 8-year-olds** reporting such symptoms"*. 즉 8세의 최대 절반이 증상을 말하지만 그중 진단 기준을 넘는 건 극소수다 | Hanna GL, Fischer DJ, Fluent TE. 「Separation Anxiety Disorder and School Refusal in Children and Adolescents」 [*Pediatrics in Review* N(2), 2006, pp.56–63](https://papers.ucalgary.ca/paediatrics/assets/separation-anxiety-and-school-refusal-pir.pdf) (동료검토 리뷰 · PDF 원문 직접 확인) | 2026-08-23 | — (연구 · 플랫폼 사실 아님) | `2026-08-23-현관에서` 연구 카드 (ADR-0046 — 드라마 첫 적용) |
| 🆕 **헤어짐에 «의식·의례»가 들어가면 스트레스가 줄고, 엄마가 남아서 교사와 이야기하면 울음이 는다** — 원문 보고: *"Separation processes initiated by the mother that included repeated patterns of ceremony and ritual were identified as reducing stress"* · *"More crying was observed when mothers remained to talk to the caregiver after separation"* | Klein PS, Kraft RR, Shohet C. 「Behaviour patterns in daily mother–child separations」 [*Early Child Development and Care* 180(3), 2010](https://eric.ed.gov/?id=EJ882832) · 이스라엘 · 어린이집 첫날부터 3개월 관찰 | 2026-08-23 | — (연구) | 🔴 **아직 안 씀** — 관찰 대상이 **6~18개월**이라 우리 타겟(4~8세)에 그대로 못 붙인다. 기전 근거로만 두고, 화면에 쓰려면 연령을 카드에 명시해야 한다 |
| 🆕 **어린이집 적응기 아이의 코르티솔은 엄마가 떠난 뒤 60분 동안 집보다 75~100% 높아진다** — 원문 보고: *"salivary cortisol rose over the first 60 min following the mothers' departures to levels that were 75% to 100% higher than at home"* | Ahnert L, Gunnar MR, Lamb ME, Barthel M. 「Transition to Child Care」 [*Child Development* 75(3), 2004, pp.639–650](https://doi.org/10.1111/j.1467-8624.2004.00698.x) · 15개월 70명 | 2026-08-23 | — (연구) | 🔴 **아직 안 씀** — 대상이 **15개월**이다. 위와 같은 이유로 연령을 밝히지 않고 쓰면 과대주장이다 |
| 해시태그는 도달을 만들지 않는다. 검색 라벨 용도다 | benchmark_ao 공개 발언 · 2024-12 해시태그 팔로우 기능 삭제 | 2026-08-15 | 2027-02-15 | ADR-0014 · `check-slides.py` 규칙 12 |
| 최상위 랭킹 신호 = 완주율 · 공유(sends per reach) · 좋아요 | benchmark_ao 공개 발언 | 2026-08-15 | 2027-02-15 | ADR-0013 · `FUNNEL.md` §성공 판정 축 |
| 추천 분류는 캡션 키워드 · 영상 속 말 · 화면 텍스트로 한다 | 인스타 알고리즘 가이드 2026 | 2026-08-15 | 2027-02-15 | `scripts/make-reach.py` |
| 4:5(1080×1350) + 좌우 34px 안전영역이 3:4 프로필 그리드 크롭을 견딘다 | 인스타 규격 가이드 2026 | 2026-08-15 | 2027-02-15 | `DESIGN-STANDARD.md` §1 |
| **릴스 상단 안전선 = 108px(최소)~200px(권장)** · 하단 ≈320px · 프로필 그리드 커버는 위아래 20% 크롭 | Outfy·Kreatli·Verve 릴스 안전영역 가이드 2026 (셋이 같은 수치대) | 2026-08-18 | 2027-02-18 | `brand/reel-frame.css` `.ttl` padding-top · `check-render.py` **R11-10**(TTL_SAFE_TOP=200) · `scene-prompt.py` 정수리 22% |
| Trial Reels는 N 팔로워 미만 계정이 쓸 수 없다 | Instagram for Creators | 2026-08-15 | 2027-02-15 | 계획에서 제외됨 |
| 신규 계정은 릴스 비중이 높을수록 성장이 빠르다 (첫 9편 중 6편 권장) | 성장 가이드 2026 | 2026-08-15 | 2027-02-15 | 확인 필요 — 권위 문서 없음 |
| 재활용 클립·워터마크·트렌드 그대로 베끼기는 도달을 크게 깎는다 (Originality Score) | 인스타 성장 가이드 2026 | 2026-08-15 | 2027-02-15 | ADR-0012 · CLAUDE.md 절대룰 4 |
| YouTube는 **'아동용(made for kids)'으로 지정된 영상의 댓글을 끈다** (FTC·NY주 합의 + COPPA). 창작자 선택이 아니고 영상 단위로 걸린다 | [YouTube Help — 채널·영상 시청자층 설정](https://support.google.com/youtube/answer/9527654) | 2026-08-16 | 2027-02-16 | `SWIPE-FILE.md` 이식 원장 `R1` — **아동 IP 채널의 댓글 N을 반응 지표로 읽으면 안 된다** |
| **릴스 랭킹 신호 서열**: DM 공유(1) > 완주율(2) > **저장(3)** > 댓글(4) > 스토리 공유(5) > 좋아요(6) | 인스타 알고리즘 가이드 2026 다수 일치 ([Later](https://later.com/blog/how-instagram-algorithm-works/) · [Hootsuite](https://blog.hootsuite.com/instagram-algorithm/) · [Buffer](https://buffer.com/resources/instagram-algorithms/)) | 2026-08-16 | 2027-02-16 | `REEL-GRAMMAR.md` §1 · ADR-0013 보강 |
| **공유를 올리면 저장·완주·댓글이 같이 오른다** — 공유는 품질의 선행지표라 다른 신호와 상관한다 | 같은 출처 | 2026-08-16 | 2027-02-16 | `REEL-GRAMMAR.md` §1 — **저장률 목표를 공유 설계로 푸는 근거** |
| **저장을 만드는 것은 참조 가치**다 — 체크리스트·단계 가이드·튜토리얼·**연재(다음 편 예고)** | 인스타 릴스 가이드 2026 | 2026-08-16 | 2027-02-16 | `REEL-GRAMMAR.md` §4 저장 장치 |
| **공유를 만드는 것은 공감·놀람·유머**와 "친구처럼 구체적이고 따뜻한" 목소리다 | 같은 출처 | 2026-08-16 | 2027-02-16 | `REEL-GRAMMAR.md` §3 · `T2` 거울형 |
| **훅 구조 = 0~3초 훅 → 3~5초 약속 → 본문 → 짧은 CTA**. 훅은 멀티모달(시각 패턴 인터럽트 + 텍스트 오버레이)이어야 한다 | 숏폼 훅 가이드 2026 | 2026-08-16 | 2027-02-16 | `REEL-GRAMMAR.md` §2 |
| **완주율 45~50%면 매우 우수**하다 | 숏폼 리텐션 가이드 2026 | 2026-08-16 | 2027-02-16 | `SCORECARD` `T11` 합격선 |
| 🆕 **심리스 루프** — 마지막 프레임을 첫 프레임과 맞추면 재시청이 조회로 카운트되고 알고리즘에 강한 신호가 된다 | 루프 구조 가이드 2026 | 2026-08-16 | 2027-02-16 | `REEL-GRAMMAR.md` §5 — **우리에게 아예 없던 장치** |
| 🆕 **네이버 검색 API 발급처가 이관됐다** — 개발자센터(`developers.naver.com`)의 「사용 API」 목록에 **검색이 없다**. 검색·데이터랩은 2026-06-25 출범한 **NAVER API HUB**(네이버 클라우드)로 갔고 신규는 거기서만 발급된다. 개발자센터 기존 키는 **2027-06-30** 종료. 쇼핑·책·전문자료 검색은 **2026-07-31 완전 종료**(대체 없음) | [HUB 개요](https://guide.ncloud-docs.com/docs/apihub-overview) · [Application 가이드](https://guide.ncloud-docs.com/docs/apihub-application) · 등록 화면 실측 | 2026-08-17 | 2027-02-17 | `collect-naver.sh` 헤더 · `USER-TASKS.md` U15 |
| 🆕 **HUB 검색 엔드포인트·인증이 바뀌었다** — `openapi.naver.com/v1/search/blog.json` → `naverapihub.apigw.ntruss.com/search/v1/blog`, 헤더 `X-Naver-Client-Id/Secret` → `X-NCP-APIGW-API-KEY-ID`/`X-NCP-APIGW-API-KEY`. **응답 스키마는 동일**(`items[].title/link/description/bloggername/cafename/postdate`) | [블로그 검색 명세](https://api.ncloud-docs.com/docs/naver-api-hub-search-blog) · [카페글 검색 명세](https://api.ncloud-docs.com/docs/naver-api-hub-search-cafearticle) · 2026-08-17 실호출 200 | 2026-08-17 | 2027-02-17 | `collect-naver.sh` |
| 🆕 **HUB 검색은 한시 무료** — 일 25,000 · 월 775,000(검색 API 전체 **합산** 공용) · 50 RPS, 초과 시 **429 차단**(자동 과금 아님). 단 **NCP 결제수단 등록이 콘솔 개통 조건**이다 — 미등록이면 `This account cannot use the service.` 로 전부 막힌다(실측) | 위 공식 문서 + 2026-08-17 실측 | 2026-08-17 | 2027-02-17 | `USER-TASKS.md` §네이버 — 🔴 **「HUB 외 NCP 서비스를 켜지 않는다」 가드의 근거**. 유료 요금제 도입 시 공지 예정이므로 만료 전 재확인 |
| 🆕 **배려 거짓말(흰 거짓말)은 상대의 감정을 추론(마음이론)할 수 있어야 가능하다** — 거짓말은 약 2.5세부터 나타나는 인지 발달 이정표다 | Talwar & Lee 2008 · [Sai et al. 2021 메타분석, Developmental Science](https://onlinelibrary.wiley.com/doi/abs/10.1111/desc.13096) (상세는 [F3-TOPICS 확보된 근거](F3-TOPICS.md)) | 2026-08-20 | — (동료검토 연구 · 플랫폼 사실 아님) | 거짓말 편 항목 «엄마 마음이 보이거든요» (밀도는 체리나무 행이 맡는다) |
| 🆕 **피노키오·양치기 소년은 거짓말을 줄이지 못했고, «조지 워싱턴과 체리나무»(정직해서 칭찬받는 이야기)만 진실 말하기를 유의미하게 늘렸다** — 결말을 부정적으로 바꾸면 효과가 사라졌다 (3~7세 268명) | [Lee, Talwar et al. 2014, Psychological Science](https://journals.sagepub.com/doi/abs/10.1177/0956797614536401) · [U of T 보도](https://www.utoronto.ca/news/moral-story-spare-kids-those-cautionary-tales) (상세는 [F3-TOPICS 확보된 근거](F3-TOPICS.md)) | 2026-08-20 | — (동료검토 연구 · 플랫폼 사실 아님) | 거짓말 편 `meta.density` — 페이오프 «정직을 칭찬한 쪽만 통했어요» + takeaway |
| 🆕 **멈추는 힘(억제 통제)은 실행기능 3핵심의 하나이고 유아기 내내 자라는 중이다** — 4세에도 발달 도중이라 «알면서 못 멈추는» 행동은 반항이 아니라 발달 단계다 | [Diamond 2013, Annual Review of Psychology](https://www.annualreviews.org/content/journals/10.1146/annurev-psych-113011-143750) (상세는 [F3-TOPICS 확보된 근거](F3-TOPICS.md)) | 2026-08-21 | — (동료검토 연구 · 플랫폼 사실 아님) | 말안듣 편 `meta.density` — 페이오프 "멈추는 힘은 네 살에도 아직 자라는 중이에요" |
| 🆕 **아이는 새 규칙을 정확히 말하면서도 이전 규칙대로 행동한다** — 「아는 것」과 「그것을 쓰는 것」이 나이에 따라 분리돼 있다 (3세 고집 → 4세 유연) | Zelazo, Frye & Rapus 1996 · [DCCS 표준 절차, Nature Protocols 2006](https://www.nature.com/articles/nprot.2006.46) (상세는 [F3-TOPICS 확보된 근거](F3-TOPICS.md)) | 2026-08-20 | — (동료검토 연구 · 플랫폼 사실 아님) | 말안듣 편 항목 ①·② 배경 (밀도는 억제 통제 행이 맡는다 — 2026-08-21 3번 이유 교체) |
| 🔴 **Buffer 는 예약 게시물을 «병합»하지 않고 «갈아끼운다»** — 캡션만 고쳐 저장하면 **미디어 에셋이 통째로 사라진다**(`assets: []`). UI 도 API(`editPost`)도 같다. 메타데이터도 같아서 `metadata.instagram.type` 을 안 보내면 «Instagram posts require a type» 으로 거절된다 | 자체 실측 — 2026-08-20 사용자가 Buffer UI 에서 릴스 2편 캡션을 수정하자 두 편 다 비디오가 사라졌다(`updatedAt` 02:59 KST 일치). R2 재업로드 + `editPost` 로 복구 확인 | 2026-08-20 | 2027-02-20 | `scripts/sync-buffer.sh` 가 **에셋·메타데이터를 늘 같이 되돌려 보낸다**. 큐 적재 후 UI 에서 문안을 고치지 않는다 — 고칠 일이 있으면 `sync-buffer.sh` 로 한다 |

| **Pixabay 공개 API 에는 «음악»이 없다** | `/api/`(이미지)·`/api/videos/` 는 키로 200. **`/api/audio/` 는 403 Access denied**, `/api/music/` 은 API 가 아니라 웹페이지다. CDN 직접 받기도 **403** | 2026-08-18 실호출 | 만료 없음(재확인은 음원 자동화를 다시 시도할 때) |
| YouTube 오디오 보관함은 **로그인 필요** | 자동 수집 불가 | 2026-08-18 | — |
| 🆕 **Buffer 가 공개 API·MCP·CLI 를 열었다** (2026-05-27). MCP 는 `https://mcp.buffer.com/mcp`, 인증은 `Authorization: Bearer <API 키>`, **무료 플랜 포함 전 플랜**에서 쓴다. API 는 GraphQL 단일 엔드포인트(`https://api.buffer.com`) | [Buffer MCP](https://buffer.com/mcp) · [개발자 문서](https://developers.buffer.com/guides/integrations/mcp.html) | 2026-08-18 | 2027-02-18 | `.mcp.json` · `AUTOMATION.md` §Buffer · ADR-0025 |
| 🔴 **Buffer API 에는 파일 업로드 엔드포인트가 없다.** 미디어는 «공개·직링크·HTTPS» URL 이어야 하고, Buffer 는 예약 시점이 아니라 **발행 시점**에 가지러 온다 → presigned 같은 만료 URL 은 못 쓴다 | [Hosting Media](https://developers.buffer.com/guides/hosting-media.html) | 2026-08-18 | 2027-02-18 | `scripts/upload-r2.py` · ADR-0025 — **R2 를 앞에 두는 유일한 이유** |
| **Buffer 무료 플랜 = 채널 3개 · 채널당 «동시 대기» 10개.** 발행되면 자리가 돌아온다(총량 제한이 아니다) | [Buffer 요금제](https://buffer.com/pricing) | 2026-08-18 | 2027-02-18 | `AUTOMATION.md` §무료 플랜 — 하루 1편이면 여유 |
| **Buffer 유료는 «채널당» 과금** — Essentials $X/월(연납) · $6(월납), Team $X/$X. 채널 1개면 월 $X~6. Essentials 가 여는 것 = **첫 댓글 예약 · 대기 10개 한도 해제 · 고급 분석 · API 3,000→7,500 req/월** | [Buffer 요금제](https://buffer.com/pricing) · 2026-08 리뷰 다수 일치 | 2026-08-18 | 2027-02-18 | 아직 **안 산다**(ADR-0025 Alternatives). 사는 조건은 «자동발행 전환» 또는 «2주치 몰아 예약» |
| **Buffer 의 첫 댓글 자동 등록은 유료 플랜 + 프로페셔널 계정 + «자동발행» 릴스에서만** 된다. 알림 발행(음악·효과 포함 영상)은 첫 댓글이 안 붙는다 | [Buffer 헬프 — 인스타 예약](https://support.buffer.com/article/657-scheduling-instagram-posts-and-reels) | 2026-08-18 | 2027-02-18 | `publish-buffer.sh` 끝의 «손으로 답니다» 안내 — 무료 플랜인 동안 첫 댓글은 사람 몫 |
| **Buffer 경유 릴스 요건**: MP4 **H.264**(HEVC·MOV 불가) · 3초~15분 · 4:5~9:16 · 300MB 이하. 인스타 영상은 전부 릴스로 나간다 | 같은 출처 | 2026-08-18 | 2027-02-18 | `compose-reel.sh`(libx264·yuv420p·faststart·1080×1920) 가 이미 안쪽 — 인코딩을 바꾸면 여길 다시 본다 |
| 🔴 **Buffer 는 게시물에 음원을 못 붙인다** (API 제약). 음원이 필요하면 **「Notify Me」 알림 발행**으로 돌려 사람이 인스타 앱에서 마무리해야 한다 | [Buffer 헬프 — Using Instagram with Buffer](https://support.buffer.com/article/554-using-instagram-with-buffer) · [인스타 예약](https://support.buffer.com/article/657-scheduling-instagram-posts-and-reels) | 2026-08-18 | 2027-02-18 | [ADR-0029](decisions/0029-confirm-in-chat-telegram-executes.md) 조항 5 — **갈래 C(카드뉴스=알림 / 릴스=자동)의 유일한 근거.** 릴스는 음원이 영상에 이미 입혀져 있어 자동으로 내보내도 잃는 게 없다 |
| 🔴 **인스타 «댓글 투표»·«캡션 투표»는 점진 롤아웃 중** — 기능은 실재하고(선택지 최대 4개, 게시물에 붙어 계속 모임) 저커버그가 «곧 전 계정 배포»를 공지했지만 **2026-08 지금도 계정마다 갈린다.** 앱 업데이트로도 안 열린다(서버가 켜준다) | [Social Media Today](https://www.socialmediatoday.com/news/instagram-adds-polls-comment-streams-feed-posts-reels/697259/) · [Scott Social — 캡션 투표](https://www.scottsocialmarketing.com/blog/how-to-add-polls-to-instagram-captions) · **사용자 실측: 우리 계정에는 안 보임**(2026-08-18) | 2026-08-18 | 2027-02-18 | [ADR-0026](decisions/0026-offscreen-text-as-poll.md) 정정 — 「투표」는 UI 기능이 아니라 **글자로 쓴 선택지**다. 아이콘이 보이는 날 캡션 투표로 승격 |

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
| 대체 텍스트(alt)가 검색 표면으로 색인된다 | 자체 전제 — 미확인 | 2026-08-15 | `check-slides.py` 규칙 18 | 확인 필요 — 외부 리서치로 확인 가능 |
| 첫 댓글의 해시태그도 캡션 해시태그와 같게 색인된다 | 자체 전제 — 미확인 | 2026-08-15 | ADR-0014 | 확인 필요 — 외부 리서치로 확인 가능 |
| **Buffer 자동 발행에 인스타 «프로페셔널(비즈니스/크리에이터)» 계정이 필요한가** | 자체 전제 — 미확인 | 2026-08-18 | ADR-0029 조항 5 | 🔴 **확인 필요.** 개인 계정이면 릴스도 알림 발행뿐이라 갈래 C 의 절반이 무너진다. 사용자가 Buffer 에 채널 연결한 직후 «자동 발행» 옵션이 뜨는지 본다 |
| 🔴 **무료 플랜에서 `metadata.instagram.firstComment` 가 실제로 «발행»되는가** — API 는 무료 플랜에서도 값을 **받아서 저장**한다(큐 12편 전부 저장·재조회 확인, 2026-08-20). 하지만 헬프 문서는 첫 댓글 자동 등록을 «유료 + 프로페셔널 + 자동발행 릴스»로 못 박는다. **저장되는 것과 발행되는 것은 다른 문제다** | 자체 실측(저장) + Buffer 헬프(발행 조건) 충돌 | 2026-08-20 | `publish-buffer.sh` · `sync-buffer.sh` · ADR-0038 전체 | 🔴 **2026-08-21 첫 발행(미워)에서 판정.** 첫 댓글이 자동으로 안 달리면 ADR-0038 의 7층이 아무한테도 안 보인다 — 그 경우 발행 직후 `comment.txt` 를 손으로 붙이는 절차가 12편 내내 필요하다 |
| 같은 IP·같은 채널에서 **숏폼이 본편보다 크게 이긴다** (브레드이발소 실측 N vs N = 6.81배) | YouTube Data API 실수집 45편 · `data/trends/2026-08-16-benchmark-B.md` | 2026-08-16 | `SWIPE-FILE.md` 이식 원장 `R4` | 🔴 **유튜브 관찰이다. 인스타 릴스로의 이전은 미검증** — 우리 릴스 도달 실측 후 |
| **커머스·제품 게시물은 같은 계정에서 도달이 폭락한다** (@benchmark_c 콜라보 ♡N vs 커머스 ♡N = **79배**) | 인스타 캡처 실측 · `data/trends/2026-08-16-benchmark-B-instagram.md` ② | 2026-08-16 | `CLAUDE.md` 절대룰 2 | 남의 계정 2건 표본이다. **우리 계정 실측은 아니다** — 절대룰 2를 보강할 뿐 근거로 승격하진 않는다 |
| **공유/좋아요 비가 감정 종류를 가른다** — 밈·공감 > 1.0, 경이 0.3~0.5 | 인스타 캡처 실측 8건 · 같은 문서 ① | 2026-08-16 | `FUNNEL.md` 1급 지표 · `SCORECARD.md` `T2` | 🔴 표본 8건·계정 5개. **우리 편으로 재현되는지가 `T2` 판정이다** |
| **인스타 릴스는 계정 안에서도 멱법칙이다** (@benchmark_c 1위/최하 520배 · @benchmark_f 175배) | 같은 문서 ⑤ | 2026-08-16 | `SWIPE-FILE.md` `R5` · `RECIPES.md` 규칙 1 | 릴스 탭 상위 표시분만 본 것이라 **하위 꼬리는 못 봤다** — 실제 배수는 더 클 수 있다 |
