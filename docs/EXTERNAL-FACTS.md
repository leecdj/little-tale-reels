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
5. 🔴 **연구 «채택» 게이트** — 원장에 적재됐다고 화면에 올리는 게 아니다
   (2026-08-28 사용자 «이번 연구가 너무 약해, 연구 채택하는 게이트도 필요» · ADR-0121).
   네 문을 다 지나야 그 편의 연구 카드가 된다:
   | 문 | 판정 |
   |---|---|
   | ① **직접성** | 그 편의 속마음 번역을 **정면으로 시험**했나. 유병률 조사·설문은 «흔해요» 한 줄밖에 못 갚는다 — 기전·실험이 이긴다 |
   | ② **무게** | 동료검토는 바닥선이고, **교과서급 고전·유명 실험**이면 가산. 약한 연구를 크게 말하지 않는다 |
   | ③ **장면성** | 절차·행동·숫자가 보드에 **그림**으로 옮겨지나 (steps·bars 로 그릴 수 있나) |
   | ④ **연령** | 🔴 **카드 주인은 타겟(유치원 나이대)과 겹쳐야 한다** — 명시로는 부족하다 (2026-08-28 사용자 «내용 자체가 유치원 아이니까 그 나이대로 봐야지» — 1세 Ainsworth 도 이 문에서 반려됐다). 배경·캡션 근거는 종전대로 연령 명시로 산다 |
   ①이 죽으면 탈락이다. 실측: 안가면안돼 1호가 유병률 리뷰(Hanna 2006)로 갔다가
   «연구가 약하다»로 반려됐고, 같은 밤 Ainsworth 1970(분리 순간의 반응 실험)으로 교체됐다.

6. 🆕 **브리프 트랙(AI 시대 교육)의 근거는 «id 가 붙는 표»에서만 온다** (2026-09-03 ·
   [ADR-0258](decisions/0258-a-fact-on-screen-carries-a-ledger-id.md)).
   아래 §「AI 시대 교육 축」 표가 그것이고, `brief.json` 은 그 id 로만 사실을 참조한다.
   🔴 **옛 행에 id 를 소급으로 붙이지 않는다** — 릴스는 지금처럼 쓰고, 브리프는 새 표만 쓴다.
   기계는 `python3 scripts/index-facts.py --check`.


## AI 시대 교육 축 — 브리프 트랙 원장 (2026-09-03 신설 · id 가 붙는 표)

> 🔴 **여기 없는 사실은 브리프 카드 화면에 못 올라간다.** `brief.json` 의 `fact` 필드가
> 이 표의 `id` 를 가리키고, `check-brief.py` 가 대조한다.
> **급(tier)**: 1 = 기관 1차 보고서·동료검토 논문·기업 공식 발표 · 2 = 신뢰 매체의 실명
> 취재·인터뷰 · 🔴 **3(블로그·집계·SEO 글)은 화면 금지** — 단서로만 쓴다.
> **확인**: `본문` = 원문을 직접 읽었다 · `초록` = 초록까지 · `2차일치` = 독립된 복수 2차 출처가 일치.

### 채택 게이트 — 넷을 다 지나야 카드에 오른다

릴스의 연구 채택 게이트(위 운영 규칙 5)는 «발달 연구 + 유치원 연령»을 본다. 브리프의
근거는 산업·정책이라 그 문이 안 맞는다. 이 트랙은 이 넷을 본다:

| 문 | 판정 |
|---|---|
| ① **급** | tier 1·2 인가. 3 이면 탈락 |
| ② **원문** | 우리가 실제로 받아서 읽었나 (`확인` 칸이 증거다) |
| ③ **쉬운 말** | 부모가 한 번 읽고 알아듣는 말로 옮길 수 있나 ([ADR-0173](decisions/0173-research-segment-speaks-plainly.md) 논리) |
| ④ 🔴 **다리** | **4~8세로 내려가는 다리가 있나.** 없으면 그건 남의 계정 소재다 |

④가 이 트랙의 급소다 — 「AI 시대 교육」 재료는 전부 중고등·대학·취업 얘기라서,
다리가 없는 근거를 실으면 우리 계정이 «어른 커리어 계정»이 된다.

| id | tier | 확인 | 주장 | 출처 | 확인일 | 만료일 |
|---|:-:|:-:|---|---|---|---|
| **F-0001** | 1 | 본문 | **기업이 꼽은 2025년 핵심 역량 1위가 «분석적 사고»였다 — 69%, 10곳 중 7곳.** 2위 회복탄력성·유연성 67%, 3위 리더십·사회적 영향력 61%, **4위 창의적 사고 57%**, 5위 동기·자기인식 52%. 원문 보고: *"analytical thinking remains the top core skill for employers, with seven out of 10 companies considering it as essential"* | WEF 「Future of Jobs Report 2025」 Figure 3.3 (p.34) — [보고서 PDF](https://www3.weforum.org/docs/WEF_Future_of_Jobs_Report_2025.pdf) · ✅ **PDF 본문 직접 확인** | 2026-09-03 | 2027-09-03 |
| **F-0007** | 1 | 본문 | **OpenAI 를 만든 사람이 «AI 시대에 값이 오를 것»으로 꼽은 것은 기술이 아니라 태도였다.** 🔴 원문은 **두 단**으로 적혀 있다 — «아주 값질 것»(extremely valuable)은 스스로 정하고(agency)·밀고 나가는 힘(willfulness·determination)이고, «길러 두면 도움»(helpful skills to cultivate)이 되튀는 힘(resilience)·바뀌는 데 맞추는 힘(adaptability)이다. 둘을 같은 높이로 옮기면 왜곡이다. 원문: *"Agency, willfulness, and determination will likely be extremely valuable. Correctly deciding what to do and figuring out how to navigate an ever-changing world will have huge value; resilience and adaptability will be helpful skills to cultivate."* | Sam Altman 「Three Observations」 — [본인 블로그](https://blog.samaltman.com/three-observations) · ✅ **본문 직접 확인** (`verify-quote.py`) | 2026-09-04 | 2027-09-04 |
| **F-0002** | 1 | 본문 | **2025~2030 에 «중요해진다»가 «덜 중요해진다»를 가장 크게 앞선 역량 순위에서, 기술 셋 바로 뒤가 사람 역량이었다** — AI·빅데이터 87, 네트워크·보안 70, 기술 문해력 68, **창의적 사고 66**, 회복탄력성 66, **호기심·평생학습 61**, 분석적 사고 55 (순증 기준) | WEF 「Future of Jobs Report 2025」 Figure 3.4 (Skills on the rise, 2025-2030) — [보고서 PDF](https://www3.weforum.org/docs/WEF_Future_of_Jobs_Report_2025.pdf) · ✅ **PDF 본문 직접 확인** | 2026-09-03 | 2027-09-03 |
| **F-0003** | 1 | 본문 | **AI 를 더 믿는 사람일수록 비판적 사고를 덜 했고, 자기 자신을 더 믿는 사람일수록 더 했다** — 지식노동자 **319명**을 조사하고 실제 사용 사례 **936건**을 받았다. 원문 보고: *"higher confidence in GenAI is associated with less critical thinking, while higher self-confidence is associated with more critical thinking"* · 또 *"GenAI shifts the nature of critical thinking toward information verification, response integration, and task stewardship"* | Lee H-P, Sarkar A, Tankelevitch L, Drosos I, Rintel S, Banks R, Wilson N. 「The Impact of Generative AI on Critical Thinking…」 [*CHI '25*, ACM, 2025](https://www.microsoft.com/en-us/research/wp-content/uploads/2025/01/lee_2025_ai_critical_thinking_survey.pdf) · Microsoft Research + Carnegie Mellon · ✅ **PDF 본문 직접 확인** | 2026-09-03 | — (동료검토 연구) |
| **F-0004** | 1 | 본문 | **OECD 가 2030 학습 나침반에서 정의한 «학생 주도성»은 «목표를 세우고, 돌아보고, 바꾸기 위해 책임 있게 행동하는 힘»이다** — 원문: *"the capacity to set a goal, reflect and act responsibly to effect change. It is about acting rather than being acted upon; shaping rather than being shaped"*. 🔴 그리고 **부모가 정의 안에 있다** — *"Co-agency is defined as interactive, mutually supportive relationships–with parents, teachers, the community, and with each other"* | OECD 「Future of Education and Skills 2030 — Concept note: Student Agency for 2030」 [개념 노트 PDF](https://www.oecd.org/content/dam/oecd/en/about/projects/edu/education-2040/1-1-learning-compass/OECD_Learning_Compass_2030_Concept_Note_Series.pdf) · ✅ **PDF 본문 직접 확인** | 2026-09-03 | — (개념틀) |
| **F-0005** | 1 | 본문 | **한국 교육부가 2026년 업무계획에 «질문중심 수업과 서·논술형 평가 확대»를 넣었다** — 원문: 「모든 학생들이 AI를 주도적이고 비판적으로 활용할 수 있도록 **질문중심 수업과 서‧논술형 평가를 확대**하고, AI 중점학교도 단계적으로 확대한다」. 중점학교의 AI 교과 시수는 **초등학교 2배(34→68시간)**, 규모는 **'26년 1,000개교 → '28년 2,000개교** | 교육부 보도자료 「2026년 교육부 업무계획」 2025-12-12 — [보도자료 PDF](https://www.moe.go.kr/upload/filedown/2026_business_plan_press_release.pdf) p.1 · ✅ **PDF 본문 직접 확인** | 2026-09-03 | 2027-09-03 |
| **F-0006** | 2 | 본문 | **Anthropic 공동창업자가 «인문학 공부가 그 어느 때보다 중요해질 것»이라고 말했다** — 원문: *"I actually think studying the humanities is going to be more important than ever."* 채용 기준으로는 *"we look for people who are great communicators, who have excellent EQ and people skills, who are kind and compassionate and curious"* 를 들었다 | Daniela Amodei (Anthropic 공동창업자·President) ABC News 인터뷰 · [Fortune 2026-02-07](https://fortune.com/2026/02/07/anthropic-cofounder-daniela-amodei-humanities-majors-soft-skills-hiring-ai-stem) · ✅ **기사 본문 직접 확인** — 🔴 **한 사람의 의견이다.** 통계로 말하지 않는다 | 2026-09-03 | 2027-09-03 |
| **F-0007** | 2 | 본문 | **고등학교를 중퇴한 스물두 살이 ChatGPT로 배워 OpenAI 연구원이 됐다 — 그가 말한 비결은 «순서»였다.** 원문 보고: *"universities don't have a monopoly on foundational knowledge anymore. You can just get any foundational knowledge from ChatGPT"* (11분43초). 방법은 **위에서 아래로**다 — 만들 것을 먼저 정하고, 막히면 그때 «왜 이렇게 되는지 직관으로 설명해줘»·«그림 몇 개로 감이 오게 해줘»를 물으며 아래로 내려간다: *"You start with a problem, you recursively go down"* (11분55초). 그리고 **두 진영을 다 물린다**: *"either you're on the camp «AI slop, do all the work for me» or you're in the camp «you need to go to college, taught by a professor» — I'm probably somewhere in between … you should use it to understand everything"* (28분0초) | Gabriel Petersson (OpenAI Sora 팀 research scientist · 2024-12 합류) 「Extraordinary」 팟캐스트 인터뷰 (진행 Sigil Wen) 2025-11-27 · [영상](https://www.youtube.com/watch?v=vq5WhoPCWQ8) · ✅ **자막 전문(75분) + 발화 구간 영상 직접 확인** — 화자를 정지 프레임으로 대조했다 · 2차: Business Insider · Fortune 각각 보도(일치) | 2026-09-04 | 2027-09-04 |

### 🔺 안 씀 — 확인 실패 (다음 세션이 다시 쫓지 않도록)

| 주장 | 왜 안 쓰나 |
|---|---|
| 「철학 전공 실업률 3.2% · 컴퓨터공학 6.1% · 컴퓨터공학(전공) 7.5%」 | 🔴 **1차를 못 봤다.** 집계 블로그(metaintro·kudoswall 류)에서만 나온다. 원 출처로 지목되는 뉴욕 연준 「Labor Market for Recent College Graduates」의 전공별 표는 **JS 로 그려져 본문에 없다**(2026-09-03 확인 실패). 이 수치는 이 축에서 제일 후킹이 세지만 **후킹은 적재 사유가 아니다** |
| 「Google DeepMind 가 철학자(Henry Shevlin)를 채용했다」 | 1차(회사 발표·본인 공지)를 못 찾았다. 2·3차 매체 요약에서만 나온다 |
| 「미국 명문대들이 비판적 사고·메타인지를 강조한다」 | 출처가 국내 칼럼이고 원 근거가 없다. 뭉뚱그린 주장이라 검증 단위가 안 된다 |


## 검증됨

| 주장 | 출처 | 확인일 | 만료일 | 우리 어디에 박혀 있나 |
|---|---|---|---|---|
| 🆕 🔴 **Kling 3.0 은 «네이티브 오디오»로 장면·대사·표정·효과음을 한 번에 만들고, 한국어를 포함한 5개 언어의 립싱크 대사를 프롬프트에서 생성한다** — 화자를 이름 붙여 대사를 쓰는 프롬프트 꼴(«화자, 대사, 감정/전달»). 요약에 따르면 «세 명 이상이 말하면 목소리가 겹칠 수 있다» | [Kling — VIDEO 3.0 Omni Audio: Native Lip Sync Guide](https://kling.ai/blog/kling-video-3-omni-native-lip-sync-audio-guide) (공식 블로그) · [Flowith — Kling 3.0 FAQ: Lip-Sync, Native Audio](https://flowith.io/blog/kling-3-faq-lip-sync-audio-4k/) · [invideo — AI Video Models With Native Sound (Aug 2026)](https://invideo.io/blog/ai-video-models-with-audio/) | 2026-09-06 | 2027-03-06 | [ADR-0344](decisions/0344-cinematography-fields-and-the-native-audio-experiment.md) D3 · `scripts/_probe-kling-audio.sh`. 🔴 **검색 결과 요약까지만 봤다 — 원문은 이 세션 프록시가 막았다(EGRESS_BLOCKED).** 우리는 `kling3_0` 을 `--sound off` 로 부르고 있었다 — 같은 모델이 대사를 만들 수 있다는 뜻이지만 **CLI 의 크레딧·한국어 품질·인물별 목소리 일관은 굽기 전엔 모른다**(D3 실험). 🔴 «5개 언어에 한국어 포함»과 «프롬프트 꼴»은 요약이 옮긴 것이라 원문 대조가 남는다 |
| 🆕 **Higgsfield 는 립싱크 모델 여럿(Speak v2 · lipsync-2 · InfiniteTalk · Kling AI Avatar · Kling Lipsync · Veo 3)을 «Lip-Sync Studio» 한 곳에 두고, «Higgsfield Audio»로 TTS · 보이스 스왑 · 클로닝 · 영상 번역을 제공한다** — 대본을 넣으면 TTS 로 읽고 정지 그림이나 클립의 얼굴에 입을 맞춘다 | [Higgsfield — How to Make Realistic AI Talking & LipSync Videos in 2026](https://higgsfield.ai/blog/make-ai-lipsync-videos) · [Higgsfield Audio](https://higgsfield.ai/blog/higgsfield-audio-ai-voice-tools) · [Higgsfield — AI Talking Avatar](https://higgsfield.ai/ai-talking-avatar) | 2026-09-06 | 2027-03-06 | ADR-0344 Alternatives «후처리 립싱크». 🔴 **원문 미열람**(프록시). 🔴 `docs/COST.md` 의 「웹의 무제한은 CLI/MCP 에 안 걸린다 — 자동화는 크레딧만 쓴다」가 그대로 선다 — 이 스튜디오들이 CLI 에서 무슨 크레딧인지는 모른다. Kling 3.0 네이티브가 안 될 때의 차선이지 첫 선택이 아니다(두 단계 = 두 번 값) |
| 🆕 **영상 모델은 촬영 용어를 알아듣는다 — dolly in/out(카메라가 물리적으로 다가감/물러남) · pan · tilt · tracking(일정 거리로 따라감) · crane, 그리고 «slow»·«rapid» 같은 속도와 시작/끝점을 적으면 더 정확하다. 빛도 «golden hour»·«volumetric fog» 류로 지시가 된다** | [Leonardo — Kling AI Prompt Guide](https://www.leonardo.ai/news/kling-ai-prompts) · [Atlabs — Kling 2.5 Turbo Prompting Guide](https://www.atlabs.ai/blog/kling-2-5-turbo-prompting-guide) · [VIDEOAI.ME — Kling Camera Movement Prompts 2026](https://videoai.me/blog/kling-ai-camera-movement-prompts) · [WaveSpeed — Kling 2.6 Motion Control Prompt Patterns](https://wavespeed.ai/blog/posts/blog-kling-2-6-motion-control-prompt-patterns/) | 2026-09-06 | 2027-03-06 | [`CINEMATOGRAPHY.md`](CINEMATOGRAPHY.md) §2 어휘 · `clip-prompt.py` `CAM_EN` · K84. 🔴 **원문 미열람 · 2차 가이드**. 🔴 우리 화풍(플랫/3D 카툰)·9:16 에서 검증이 없다 — 가이드가 권하는 dolly-zoom·whip-pan·orbit 은 **안 가져왔다**. 🔴 이 행이 말하는 건 «알아듣는다»까지다. **더 움직이면 더 보나**는 `2026-09-01-motion-measured.md` 의 잣대로 우리가 잰다 |
| 🆕 🔴 **스케치 코미디의 규칙은 «전제 하나»(the game)이고, 짧은 판일수록 그 규칙이 형식 자체가 된다** — 농담의 뼈대는 **전제 → 셋업 → 펀치라인**이고 *"jokes benefit from brevity, containing no more detail than is needed to set the scene for the punchline"* 다. 🔴 **숏폼에서 결정적인 조항은 «혼자 서야 한다»** — *"a great comedy clip must work completely on its own, and if a viewer needs any context from earlier to understand the joke, the clip will underperform."* 그리고 길이는 **펀치가 정하고, 펀치 직후 자른다**(스킷·코믹 비트는 **10~15초**에서도 완주·재생으로 이긴다). 훅은 **첫 3초** | [CreativeStandUp — Comedy Writing 101 & Mechanics of Comedy](https://creativestandup.com/wp-content/uploads/manual/comedy-101-mechanics-of-comedy.pdf) · [Are there rules to writing sketch comedy? (Quora)](https://www.quora.com/Are-there-rules-to-writing-sketch-comedy) · [Wikipedia — Joke](https://en.wikipedia.org/wiki/Joke) · [ClipSpeed — How to Clip Comedy and Standup Content for TikTok and Shorts](https://www.clipspeed.ai/blog/comedy-standup-clips-tiktok-shorts.html) · [Shortimize — Video Length Sweet Spots: TikTok, Reels & Shorts](https://www.shortimize.com/blog/video-length-sweet-spots-tiktok-reels-shorts) · [ScreenWeaver — Writing a Short Film Designed to Blow Up](https://www.screenweaver.ai/blog/writing-short-film-tiktok-youtube-shorts-reels) | 2026-09-06 | 2027-03-06 | [ADR-0338](decisions/0338-a-short-is-one-gag-not-a-plot.md) · `check-storyboard.py` **S97** · [`REEL-SITCOM.md`](REEL-SITCOM.md) §5 · [`SERIES-BIBLE.md`](SERIES-BIBLE.md) §6. 🔴 **원문을 이 환경에서 열지 못했다** — 세션 프록시가 위 도메인을 전부 막아(EGRESS_BLOCKED) 검색 결과 요약까지만 봤다. 인용문은 그 요약이 옮긴 문장이고 **원문 대조는 안 됐다**(절대룰 7 — 로컬 세션에서 다시 열어 대조할 것). 🔴 **업계 가이드지 실측이 아니다** — 우리 판정은 파일럿의 완주율이다(ADR-0338 반증). 🔴 **10~15초는 안 가져왔다** — 우리는 대사극이라 대사 4~6줄이 최소로 필요해 상한을 **22초**로 잡았다 |
| 🆕 **숏폼 세로 드라마 한 편의 뼈대는 «훅(첫 5초) → 턴(60% 지점) → 클리프행어(마지막 5초)»이고, 시즌은 그 마이크로 에피소드 60~100편을 쌓는다** · 콜드오픈은 **첫 3초**에 «어떤 세계 · 왜 지금 · 무슨 그림»을 답한다 · 🔴 **클리프행어를 같은 편에서 풀지 않는다 — 안 풀린 그 비트가 리텐션 엔진이다** · 클리프행어는 네 꼴로 돌린다(**폭로 · 반전 · 마감시한 · 침입**) · 🔴 **마지막 대사는 주인공이 하지 않는다 — 적대자나 «세상»이 준다** | [ScreenWeaver — Short Drama Episode Structure](https://www.screenweaver.ai/blog/short-drama-episode-structure) · [Character App — What Is a Vertical Drama](https://www.character.app/blog/what-is-a-vertical-drama) · [Real Reel — Writing Vertical Drama](https://www.real-reel.com/vertical-drama-script-guide-film-tv-creators/) | 2026-09-06 | 2027-03-06 | [`SERIES-BIBLE.md`](SERIES-BIBLE.md) §에피소드 공식 · [ADR-0336](decisions/0336-the-track-turns-into-a-family-sitcom-series.md). 🔴 **업계 가이드지 실측이 아니다** — 우리 편으로 재현되는지가 판정이다(SCORECARD). 「마지막 줄은 주인공이 안 한다」는 우리 판에서 **내레이터(밀리)가 아니라 타인의 인용 한 줄로 닫는다**로 번역했고, 그게 [ADR-0335](decisions/0335-the-narrator-never-moves-their-mouth.md) 의 인용 상한과 정확히 겹친다 |
| 🆕 **짱구 계열의 엔진은 «필터도 부끄러움도 없는 아이 + 지친 어른의 반응»이고, 웃음이 두 층으로 갈린다** — 아이는 몸개그에 웃고 어른은 «저 부모의 피로»를 알아본다. 본편은 5~7분 세그먼트 세 토막으로 굴러가고, 밑바닥에는 **가난하고 지치고 늘 창피한 부부를 애정으로 그리는 태도**가 깔려 있다 | [TV Tropes — Crayon Shin-chan](https://tvtropes.org/pmwiki/pmwiki.php/Manga/CrayonShinChan) · [Wikipedia — Crayon Shin-chan (TV series)](https://en.wikipedia.org/wiki/Crayon_Shin-chan_(TV_series)) | 2026-09-06 | — (작품 사실) | [`SERIES-BIBLE.md`](SERIES-BIBLE.md) §엔진·§금지선. 🔴 **가져오는 것은 «엔진»뿐이다** — 캐릭터·이름·외형·명대사는 절대룰 4 로 금지고, 🔴 **배변·노출 개그 축은 안 가져온다**(절대룰 6 · 구매자가 부모다). 우리가 쓰는 층은 «어른이 알아보는 피로» 하나다 |
| 🆕 **시리즈 바이블에서 캐릭터는 «원하는 것(want) vs 필요한 것(need) · 두려움 · 치명적 결함»으로 적고, 앙상블 자체가 에피소드 엔진이다** — 백스토리는 엔진에 안 걸리면 쓰지 않는다. 가족 시트콤 같은 «상태 복귀형»은 **돌아가고 싶은 status quo + 매 편을 굴릴 아이러니** 한 쌍이 있어야 한다 | [The 6-Step Framework for Writing TV Series Bibles](https://jpenberth.substack.com/p/the-6-step-framework-for-writing) · [Fiveable — Writing Series Bibles](https://fiveable.me/tv-writing/unit-6/writing-series-bibles/study-guide/0Tu4dmkKjC1UnOgv) | 2026-09-06 | 2027-03-06 | [`SERIES-BIBLE.md`](SERIES-BIBLE.md) §캐스트 — 인물마다 want·fear·결함을 적고 그게 **개그 엔진**이 된다 |
| 🆕 🔴 **Buffer 는 스레드 «체인»을 네이티브로 받는다 — 자답을 사람이 안 달아도 된다** · `metadata.threads.thread: [ThreadedPostInput]` 에 원글+자답을 순서대로 넣으면 *"published in order, each replying to the previous one"* 이고 *"The first item is the root post and should match the top-level `text`"* 다. 항목마다 `text`·`assets` 를 따로 준다. 🔴 **`metadata.threads.type` 은 `post` 다 — `thread` 가 아니다.** `PostType` enum 에 `thread` 가 **있지만** 스레드 채널이 거절한다: *"Threads does not support the 'thread' post type. Valid types are post or ghost_post."* — 인스타의 `carousel` 과 **같은 함정**이다(enum 에 있다고 그 채널이 받는 게 아니다). 태그는 `metadata.threads.topic` (문자열 1개) | 자체 실측 2026-09-04 — 스키마 introspection + `createPost` 실호출(4글 체인 1편 적재 성공 후 삭제) | 2026-09-04 | 2027-03-04 | `scripts/publish-threads.py` · [ADR-0262](decisions/0262-threads-is-a-question-that-opens-a-chain.md). 🔴 **반환이 유니온(`PostActionPayload`)이라 에러 갈래를 안 펴면 실패가 «빈 응답»으로 조용히 지나간다** — `PostActionSuccess`·`LimitReachedError`·`InvalidInputError`… 를 전부 편다. 위 `type` 오류도 그렇게 잡혔다 |
| 🆕 🔴 **스레드 체인 1편이 큐를 «1칸»만 먹는다** — 4글짜리 체인을 적재해도 `posts` 조회에 **항목 1개**로 잡힌다. 즉 무료 플랜의 «채널당 동시 대기 10개»는 **10편**이라는 뜻이다(40글이 아니다) | 자체 실측 2026-09-04 — 미워 편(원글+자답 3) 적재 → 큐 항목 1개 확인 → 삭제 | 2026-09-04 | 2027-03-04 | `THREADS.md` §9 판정 완료. 🔴 그래도 **14편은 한 번에 못 넣는다** — 10칸이 상한이고, 발행되면 자리가 돌아온다 |
| 🆕 🔴 **`mode: addToQueue` 가 `dueAt` 버그를 우회한다** — `dueAt` 은 다음 날 이후를 못 잡지만(아래 행), `addToQueue` 는 **채널 게시 스케줄의 다음 빈 슬롯**을 Buffer 가 배정한다. 스케줄이 「하루 1회」면 넣는 순서대로 하루 하나씩 깔린다. 🔴 **다만 게시 스케줄 자체는 API 로 못 바꾼다** — 스케줄 뮤테이션이 **없다**(2026-09-04 전수 확인: createPost·deletePost·editPost·movePostInQueue·createContentItem…·createIdea 뿐). 사람이 publish.buffer.com 에서 맞춰야 한다 | 자체 실측 2026-09-04 — `ShareMode` enum(`addToQueue`·`customScheduled`·`shareNext`·`shareNow`) + 뮤테이션 전수 조회 + 실적재(스케줄 기본값이라 다음 슬롯 09:20 배정됨) | 2026-09-04 | 2027-03-04 | `scripts/publish-threads.py` · `THREADS.md` §6 — **「매일 하나씩」을 만드는 유일한 경로다** |
| 🆕 🔴 **스레드 이미지에는 «권장 비율»이 없다** — 공식 스펙은 **종횡비 한계 10:1** · 폭 **320~1440px** · JPEG/PNG · **8MB** · sRGB 가 전부다. 🔴 **널리 인용되는 「9:16 권장」은 «영상» 줄이다**: *"Required aspect ratio is between 0.01:1 and 10:1 but we recommend 9:16 to avoid cropping or blank space"* 는 **Video Posts** 항목에 있다 | [Meta for Developers — Threads Overview](https://developers.facebook.com/documentation/threads/overview) (공식) · 원문 직접 확인 | 2026-09-03 | 2027-03-03 | `THREADS.md` §5 · `threads-image.sh`. 🔴 **2026-09-03 에 이미지·영상 스펙을 섞어 읽고 사용자에게 「4:5 보다 길면 잘린다」고 틀린 규격을 말했다** — 2차 가이드가 그렇게 요약해 놨고 공식 문서를 안 봤다. **4:5 는 규정이 아니라 «피드 세로 점유» 전술**이고, 잘리는지는 아래 「미검증」에서 잰다 |
| 🆕 **스레드는 «답글»이 최강 신호다** — 좋아요 100 + 댓글 N 인 글보다 **댓글 15개**인 글이 이긴다. 첫 노출은 팔로워의 **2~5%** 뿐이고 **첫 30분의 참여 속도**로 확장 여부가 갈린다. 🔴 **참여 유도 낚시는 down-rank 다** — 모세리 공식: *"We've seen an increase in engagement-bait on Threads and we're working to get it under control"* | [Metricool](https://metricool.com/threads-algorithm/) · [Postory](https://postory.io/blog/threads-algorithm) · [MomentumHive](https://momentumhive.app/blog/threads-algorithm-2026-how-it-really-works) (2차 가이드 다수 일치) + 모세리 발언은 [Engadget](https://www.engadget.com/social-media/meta-is-working-to-fix-threads-engagement-bait-problem-173135011.html) | 2026-09-03 | 2027-03-03 | `THREADS.md` §0·§7 — **인스타(공유>완주>저장)와 지표가 갈리는 근거.** 「공감되면 ♡」류 금지의 근거이기도 하다 |
| 🆕 🔴 **자기 글에 자기가 답글을 달면 참여가 42% 오른다** — Buffer 데이터과학자(Julian Winternheimer)가 **12.8만 건**을 분석. 게시 빈도 권장은 하루 **2~3편**(급성장 3+), 최소 유지선 1편 | [Buffer — How to grow on Threads](https://buffer.com/resources/how-to-grow-on-threads/) (자체 데이터 · 2차 출처) | 2026-09-03 | 2027-03-03 | `THREADS.md` §2 — **자답 체인의 유일한 수치 근거.** 🔴 Buffer 는 스케줄러 판매자라 이해관계가 있다(자기 도구가 체인을 예약해 준다) |
| 🆕 **스레드 글 규격**: 글당 **500자** · **토픽 태그는 글당 1개**(해시태그 스터핑 불가 · `#` 없이 클릭 가능한 라벨로 뜨고 공백·특수문자 허용) · 링크 페널티는 **해제됐다**(모세리가 URL 포함 글의 가중치를 올렸다고 확인) | [Search Engine Land](https://searchengineland.com/threads-hashtags-topic-tags-435595) · [Buffer 헬프](https://support.buffer.com/article/857-using-threads-with-buffer) · 링크 건은 [Postory](https://postory.io/blog/threads-algorithm) | 2026-09-03 | 2027-03-03 | `THREADS.md` §1·§6 — 인스타 해시태그 3~5개 규격을 **그대로 못 쓰는** 근거. 링크 해제는 **제품 링크가 서는 날** 스레드가 유일한 링크 표면이 된다는 뜻 |
| 🆕 **Buffer 가 스레드를 지원한다 — 무료 플랜 포함** (*"You can connect your Threads account and start scheduling posts on our free plan"*). 전제: 스레드 계정이 **공개** + **인스타 계정 연동**. **`+ Start Thread` 로 체인 예약**(체인당 **25글** · 글당 500자) · **250글/24시간**(체인의 각 글이 따로 센다) · 이미지 20장 또는 영상 1개 · **GIF 불가** | [buffer.com/threads](https://buffer.com/threads) · [Buffer 헬프 — Using Threads with Buffer](https://support.buffer.com/article/857-using-threads-with-buffer) | 2026-09-03 | 2027-03-03 | `THREADS.md` §6 · ADR-0262 — **자답을 사람이 안 달아도 되는 유일한 근거.** ✅ **2026-09-04 해소 — 우리 계정에서 됐다.** 헬프의 *"only available on our new plans"* 는 우리에게 안 걸렸다(레거시 아님). `channels` 조회에 `service: threads` 가 잡힌다 → `docs/ACCOUNTS.md` |
| 🆕 **한국의 스레드 체류시간이 전년비 +80%** 늘었고 전 세계 MAU 는 **5억**을 넘겼다. 다만 한국 안에서는 여전히 작다 — 인스타 N만(49.5%) · 카카오톡 N만(95.1%) | [Digital Today](https://www.digitaltoday.co.kr/en/view/66123/meta-threads-monthly-users-top-500-million-expands-community-features-in-south-korea) · [DataReportal Digital 2026 South Korea](https://datareportal.com/reports/digital-2026-south-korea) | 2026-09-03 | 2027-03-03 | ADR-0262 — 「한국 스레드가 너무 얇아서 무슨 글이든 도달이 안 난다」는 **반증 시나리오를 약화시키는** 근거. 채널을 여는 판단의 배경이지 성과 예측이 아니다 |
| 🆕 **«한 번은 불러도 돼»라고 카드 한 장을 정해 주자, 아이가 부르고 나오는 횟수가 오히려 줄었다** — 취침 저항을 보이는 **3~6세 19명**을 «취침 카드(Bedtime Pass)» 조건과 관찰 대조 조건에 **무작위 배정**했다. 카드는 «잠자리에 든 뒤 한 번, 부모를 부르거나 방을 나올 수 있는 권리»와 교환되고 그 뒤의 요구는 부모가 응하지 않는다. 카드를 받은 아이들은 대조군보다 **방을 나오고 부르고 우는 횟수가 유의하게 적었고**, **잠들기까지 걸리는 시간도 유의하게 줄었으며**, **3개월 뒤에도 유지**됐다. 원문 보고: *"Children in the Bedtime Pass condition left their rooms and called and cried out significantly less frequently than controls. They demonstrated significant reductions in the time required to quiet each night. Treatment effects were maintained at 3-month follow-up."* | Moore BA, Friman PC, Fruzzetti AE, MacAleese K. 「Brief report: evaluating the Bedtime Pass Program for child resistance to bedtime—a randomized, controlled trial」 [*Journal of Pediatric Psychology* 32(3), 2007, 283–287](https://doi.org/10.1093/jpepsy/jsl025) · [PubMed 16899650](https://pubmed.ncbi.nlm.nih.gov/16899650/) · 🔴 **초록 전문까지 확인**(Europe PMC REST) — 본문 PDF 는 Oxford 유료라 미열람 | 2026-09-02 | — (동료검토 연구 · 플랫폼 사실 아님) | 릴스 「자라고 하면 할 말이 많아질 때」 연구 카드 후보. 🔴 **표본이 19명이다 — 크게 말하지 않는다**(채택 게이트 ②). 🔴 **«대부분은 카드를 쓰지도 않았다»·퍼센트 수치는 초록에 없다** — 화면에 올리지 않는다(절대룰 7). 쓸 수 있는 건 «무엇이 일어났나»까지다(ADR-0043 수치 규칙). 🔴 **«아이가 원한 건 확신이었다»는 이 연구가 시험한 게 아니다** — 해석으로 말하되 연구가 말했다고 하지 않는다 |
| 🆕 **미취학 아이는 혼자일 때보다 «사람이 옆에 있을 때» 실망을 웃음으로 더 가렸다 — 세 문화 모두에서 그랬다** — 중국·일본·미국 미취학 아동 **150명**(평균 52~54개월 · 범위 **40~68개월**)에게 «마음에 안 드는 선물»을 주고, **사람이 옆에 있는 상황**과 **혼자 있는 상황**에서 표정을 각각 코딩했다. 문화와 무관하게 혼자일 때보다 **낯선 검사자·친숙한 검사자가 옆에 있을 때 긍정 표정(«가짜 웃음»)이 더 많았다**(혼자 M=.04 · 낯선 사람 M=.07 p=.003 · 친숙한 사람 M=.15 p<.001). 문화차도 보고됐다 — 미국 아동이 더 표현적이었고, 중국·일본 아동은 **말로는 부정 감정을 더 말하면서 표정은 더 중립**이었다. 원문 보고: *"regardless of culture … they showed more positive expressions of emotion ("fake smile") in social contexts (in the presence of unfamiliar and familiar examiners) relative to when they were alone, suggesting that preschool-aged children are able to mask their disappointment with positive displays"* | Ip KI, Miller AL, Karasawa M, Hirabayashi H, Kazama M, Wang L, Olson SL, Kessler D, Tardif T. 「Emotion expression and regulation in three cultures: Chinese, Japanese, and American preschoolers' reactions to disappointment」 [*Journal of Experimental Child Psychology* 201, 2021, 104972](https://doi.org/10.1016/j.jecp.2020.104972) · [PubMed 32919326](https://pubmed.ncbi.nlm.nih.gov/32919326/) · [PMC7583664](https://pmc.ncbi.nlm.nih.gov/articles/PMC7583664/) · 🔴 **초록 전문 + 본문의 참여자·결과 절까지 확인** | 2026-09-02 | — (동료검토 연구 · 플랫폼 사실 아님) | 릴스 「놀림받았는데 아무렇지 않은 척할 때」 연구 카드 후보. 🔴 **놀림을 시험한 연구가 아니다 — «마음에 안 드는 선물»이다.** 옮겨오는 건 «남이 보면 표정을 관리한다»는 기전 하나이고, 그 사실을 화면에서 숨기지 않는다(절대룰 7). 🔴 **M 값(.04/.07/.15)은 코딩 구간의 비율이라 판에 안 올린다** — 부모가 한 번 읽고 못 알아듣는다(ADR-0173). 🔴 또래 앞에서 특히 더 감춘다는 축은 Zeman J, Garber J. 「Display rules for anger, sadness, and pain: it depends on who is watching」 *Child Development* 67, 1996, 957–973 · [PubMed 8706538](https://pubmed.ncbi.nlm.nih.gov/8706538/) 이 보고했지만(1·3·5학년 192명 · 또래 앞에서 유의하게 더 억제 · 이유 1위는 «말하면 관계가 나빠질 것 같아서»), **표본이 7~12세라 채택 게이트 ④(연령)를 통과하지 못한다** — 화면에 올리지 않는다 |
| 🆕 **부모가 «○○는 잘하는데» 를 쓸 때, 부모 쪽 눈금과 아이 쪽 눈금이 반대를 가리켰다** — 중국 부모의 상향 사회비교를 재는 척도를 만들고(연구1), 부모 **194명**(평균 33.7세)과 아이 **102명**(평균 5.1세)에게서 각각 아이의 숙달동기를 쟀다(연구2·3). 부모가 지각한 바로는 비교가 숙달동기와 **양(+)의 관계**였는데, 아이 쪽에서 재면 **아이의 자기개념을 거쳐 음(−)의 관계**였다. 원문 보고: *"positively associated with children's mastery motivation according to parents' perceptions but were negatively associated with mastery motivation through children's self-concept from children's perspectives"* | Zhang Y, Yan N. 「Comparing upward: How parental social comparisons shape children's self-concept and mastery motivation in China」 [*Journal of Experimental Child Psychology* 247, 2024, 106048](https://doi.org/10.1016/j.jecp.2024.106048) · [PubMed 39182460](https://pubmed.ncbi.nlm.nih.gov/39182460/) · 🔴 **초록 전문까지 확인**(Europe PMC REST 로 초록 원문을 받았다) — 본문 PDF 는 ScienceDirect 가 403 이라 미열람 | 2026-09-02 | — (동료검토 연구 · 플랫폼 사실 아님) | `2026-09-02-비교당할때` 후보 근거(게이트 ⓪ A·B안). 🔴 **인과로 말하지 않는다** — 상관연구다. 「비교가 아이 의욕을 떨어뜨린다」가 아니라 **«부모 쪽 보고와 아이 쪽 보고가 반대였다»** 까지만 쓴다. 🔴 «중국 표본»이라는 사실을 숨기지 않는다. 🔴 표본은 부모 194·아이 102 로 **따로** 쓴다 — 합치지 않는다. 🔴 **예외 1건 (2026-09-02)**: `2026-09-02-비교당할때` 는 사용자 판정으로 **화면 자막이 인과로 나간다** (「의욕과 자신감을 잃었어요」·「마음을 꺾어버려요」). 「자신감」도 이 연구가 잰 항목이 아니다. 넘은 근거·장점·되돌리기는 그 편 `meta.note` 에 세 줄로 적혀 있고, 출처 줄은 「상관 연구(인과 아님)」를 계속 단다. **선례가 아니다** — 다음 편은 다시 상관을 상관으로 쓴다 |
| 🆕 **«네 또래가 4개 더 했어» 한 번에 4~5세의 다음 시도가 갈렸다 — 갈린 축은 «상대가 누구였나»였다** — 4~5세 **58명**(평균 5년 2개월)이 도형 채우기 과제를 하고, 비교 상대가 **같은 성별/다른 성별/성별 미지정**이라는 정보만 다르게 받았다. 2차 시도에서 같은 성별 조건은 **90%**, 성별 미지정은 79% 가 빨라졌는데 다른 성별 조건은 **63%가 느려졌다**(χ²(2, N=58)=14.18, p<.001). 또 다른 성별 조건 아이들은 2차에서 더 잘하고도 자기평가가 **안 올랐다**(d=1.14). 원문 보고: *"the majority of children in the same-gender (90%) and gender-unidentified (79%) conditions sped up across trials, whereas the majority of children in the other-gender condition (63%) slowed down"* | Rhodes M, Brickman D. 「Preschoolers' Responses to Social Comparisons Involving Relative Failure」 [*Psychological Science* 19(10), 2008, 968–972](https://doi.org/10.1111/j.1467-9280.2008.02184.x) · [PubMed 19000203](https://pubmed.ncbi.nlm.nih.gov/19000203/) · ✅ **본문 PDF 전문을 직접 읽었다** ([저자 배포본](https://nyu-cdsc.squarespace.com/s/Rhodes_Brickman_2008_PS.pdf)) | 2026-09-02 | — (동료검토 연구 · 플랫폼 사실 아님) | `2026-09-02-비교당할때` 후보 근거(게이트 ⓪ C안 — **보류**). 🔴 **가른 축이 «성별»이다.** 정확히 쓰려면 화면에 성별을 올려야 하고, 그건 [REEL-GRAMMAR §4](REEL-GRAMMAR.md) ①(성별은 갈림 축이 될 수 없다)과 정면으로 만난다. 🔴 **«다른 부류면 더 오래 남는다»로 일반화하지 않는다** — 저자들도 그건 *possible* 이라고만 적었고 시험한 건 성별 하나다(절대룰 7) |
| 🆕 **부모가 번아웃일수록, 아이는 «남의 감정이 왜 그런지»를 더 잘 읽었다 — 특히 딸이 그랬다** — 부모-아이 **251쌍**(아이 평균 **4.92세**, 범위 3~7세)에게 부모 번아웃 척도(Parental Burnout Inventory)와 아이의 정서이해 검사(TEC)를 함께 쟀다. 부모 번아웃은 아이의 정서이해 중 **«외적 원인» 이해**(B=0.20)와 **«마음 원인» 이해**(B=0.22)와 양(+)의 관계였고, 이 효과는 **딸에서 유의하게 더 컸다**(B=0.54). 원문 보고: *"Parental burnout positively correlates with child emotional comprehension skills, specifically understanding of external causes (B = 0.20) and mental causes of emotions (B = 0.22). This effect is gender dependent and is significantly higher for girls (B = 0.54)"* | Yakupova V, Suarez A. 「Parental burnout, depression and emotional development of the preschoolers」 [*Frontiers in Psychology* 14, 2023, 1207569](https://doi.org/10.3389/fpsyg.2023.1207569) · [PubMed 37408967](https://pubmed.ncbi.nlm.nih.gov/37408967/) · [PMC10318402](https://pmc.ncbi.nlm.nih.gov/articles/PMC10318402/) · 🔴 **초록 + PMC 본문 페이지 직접 확인** | 2026-09-04 | — (동료검토 연구 · 플랫폼 사실 아님) | 릴스 「번아웃」(P6·parent 화자) 연구 카드 후보. 🔴 **인과로 말하지 않는다** — 상관연구다. 「번아웃이 아이를 예민하게 만든다」가 아니라 **«부모 번아웃과 아이의 감정이해 점수가 같이 움직였다»** 까지만 쓴다. 🔴 표본이 러시아라는 사실을 숨기지 않는다. 🔴 저자 해석(«아이가 줄어든 정서적 가용성에 보상적으로 더 예민해졌을 수 있다»)은 **해석으로만** 쓰고 연구가 증명한 것처럼 말하지 않는다(절대룰 7) |
| 🆕 **아이가 «화났는데 동시에 좋아한다»를 겹쳐 놓는 건 일곱 살이 넘어서다** — 4~12세 아이들에게 «두 감정이 동시에 드는 상황»을 말해 보라고 하고 답을 분류해 **5단계 순서**를 세웠다(레벨 0~4). 단계는 ①두 감정의 방향이 같은가 다른가 ②대상이 하나인가 둘인가 의 조합으로 정의되고, **마지막 레벨 4 가 «반대 방향 감정을 같은 대상에게»**다. 연령별 보고: *4–5세는 «두 감정이 동시에 드는 상황»을 아예 말하지 못했고*, *6–7세는 같은 방향 감정 둘까지*, *일곱 살이 넘은 아이들이 반대 방향 감정을 같은 대상에게* 보고했다 | Harter S, Buddin BJ. 「Children's Understanding of the Simultaneity of Two Emotions: A Five-Stage Developmental Acquisition Sequence」 [*Developmental Psychology* 23(3), 1987, 388–399](https://eric.ed.gov/?id=EJ355913) · 연령별 단계는 오픈액세스 리뷰가 인용한 문장을 직접 확인했다 ([Frontiers in Psychology 12:659346, 2021](https://www.frontiersin.org/journals/psychology/articles/10.3389/fpsyg.2021.659346/full)) · 🔴 **초록·2차 인용 수준까지만 확인** — 원문 PDF 미열람 | 2026-09-02 | — (동료검토 연구 · 플랫폼 사실 아님) | `2026-09-02-미워` 연구 카드. 🔴 **표본 수를 화면에 쓰지 않는다** — 「각 연령 14명 × 9개 연령대(=126명)」는 한 검색 요약에만 나왔고 초록·리뷰 어디서도 재확인이 안 됐다. 쓸 수 있는 건 **나이대(4~12세)·단계 수(5)·연령별 순서**까지다. 🔴 **«못 한다»를 결함으로 쓰지 않는다** — 이건 순서지 지연이 아니다(원문도 «acquisition sequence» 다). 화면 문구는 «아직 안 겹쳐진다»까지고 «발달이 늦다»는 안 쓴다. 🔴 **«그러니 혼내도 된다»로 쓰지 않는다** — 이 연구는 훈육 효과를 재지 않았다. 말할 수 있는 건 «아이가 그 순간 무엇을 못 하고 있나»뿐이다 |
| 🆕 **밤이 무서운 아이는 «상상과 진짜»를 가르는 판별이 또래보다 덜 서 있다** — 심한 야간 공포가 있는 4~6세 **80명**과 공포가 없는 대조군 **32명**에게 **같은 그림들**(공상적인 존재·상황 / 실제 존재·상황)을 보여주고 «이건 상상인가, 실제로 일어날 수 있는가»를 물었다. 밤이 무서운 아이들이 대조군보다 **상상–현실 혼동을 더 많이** 보였고, 그 차이는 **나이가 어릴수록 더 컸다**. 원문 보고: *"children with nighttime fears demonstrated more fantasy–reality confusion compared to their controls"* · *"These differences ... were more pronounced in younger children"* | Zisenwine T, Kaplan M, Kushnir J, Sadeh A. 「Nighttime Fears and Fantasy–Reality Differentiation in Preschool Children」 [*Child Psychiatry & Human Development* 44(2), 2013, pp.186–199](https://doi.org/10.1007/s10578-012-0318-x) · [PubMed 22760490](https://pubmed.ncbi.nlm.nih.gov/22760490/) · [ERIC EJ998347](https://eric.ed.gov/?id=EJ998347) · 🔴 **초록 수준까지만 확인했다** — PubMed 는 쿠키벽, Springer 는 인증 리다이렉트라 이 환경에서 본문 PDF 를 못 봤다. 표본(80 vs 32)·연령(4~6세)·방법(그림 제시 후 상상/실제 판별)·결과 문장은 **독립된 두 검색 결과가 일치**한다(Weems 2005 항목과 같은 취급). 본문을 볼 수 있게 되면 직접 확인으로 승격할 것 | 2026-09-01 | — (동료검토 연구 · 플랫폼 사실 아님) | `2026-09-01-깜깜한방` 연구 카드(컷5~7)와 `meta.research`. 🔴 **인과로 말하지 않는다** — 이 연구는 두 집단의 «차이»를 잰 상관 연구이고 저자도 *preliminary* 라고 쓴다. 「무서워서 못 가른다」·「못 갈라서 무서워진다」 **어느 쪽도 안 쓴다.** 🔴 «발달 지연»이라는 낱말을 화면에 안 쓴다 — 원문의 *developmental delay* 는 임상 문맥이고, 부모 대상 화면에 그대로 옮기면 병증 선고로 읽힌다. 쓸 수 있는 건 **«그 판별이 아직 자라는 중»** 까지다. 🔴 옛 편(`2026-08-18-깜깜한방`)이 안 쓴 「4~6세의 74%가 귀신·괴물을 무서워한다」류 2차 인용 수치는 여전히 **안 쓴다** |
| 🆕 **인스타 검색은 검색어와 «username 또는 profile name(이름칸)» 의 유사도를 본다** — 공식 설명이 드는 신호는 ①검색창에 넣은 글자(가장 중요) ②사용자 활동(팔로우·본 게시물·상호작용)이다. 핸들·이름칸에 «무엇을 하는 계정인지» 를 넣는 것이 관련 검색에 뜨는 가장 좋은 방법이라고 명시한다. 🔴 이름칸 30자·소개글 150자 상한은 **공식 문서가 아니라 2차 출처**다(신뢰 중간) — 「이름칸이 유일한 검색 필드」·「키워드 이름칸이 발견율 24% 상승」 같은 블로그 수치는 **쓰지 않는다**(근거 없음) | [Meta 투명성센터 — Instagram Search](https://transparency.meta.com/features/explaining-ranking/ig-search/) · [About Instagram — Breaking Down How Instagram Search Works](https://about.instagram.com/blog/announcements/break-down-how-instagram-search-works) · 상한값은 [Sprout Social](https://sproutsocial.com/insights/instagram-seo/) 🔴 두 공식 페이지는 이 환경의 프록시가 막아 **직접 열지 못했고 검색 결과 요약으로 확인**했다 | 2026-09-01 | 2027-03-01 | [POSITIONING §5-1](POSITIONING.md) 이름칸을 한글로 쓰는 근거 · [ADR-0156](decisions/0156-positioning-canon-and-profile-shopfront.md) D3 · `scripts/check-profile.py` P1·P2 상한 |
| 🆕 **여섯 살 아이를 엄마와 1시간 떨어뜨렸다 다시 만나는 «재회 3~5분»의 행동만 보고도 애착이 판독됐다** — 아기 때(낯선 상황) 애착 분류에서 예측 가능했고 1개월 뒤 재검에서도 안정적이었다. 개발 표본 33명 + 확장 표본 50명 | Main M, Cassidy J. 「Categories of Response to Reunion with the Parent at Age 6: Predictable from Infant Attachment Classifications and Stable over a 1-Month Period」 [*Developmental Psychology* 24(3), 1988, 415–426](https://www.semanticscholar.org/paper/33332c056ceaffc2f19f2bd4b94aae817b4aafdb) · 🔴 서지·핵심 결과를 독립 복수 2차 출처로 확인(Semantic Scholar 초록·애착 문헌 다수 일치) — 원문 PDF 미열람 | 2026-08-28 | — (동료검토 연구 · 플랫폼 사실 아님) | `2026-08-28-안가면안돼` 연구 카드 = **착지** (steps: 분리 1시간→재회 3분→판독 · 채택 게이트 4문 통과 — 6세라 ④ 강화 기준도 통과). 🔴 A/B/C/D «유형 비율»은 이 논문 밖 값 — 화면에 쓰지 않는다 |
| 🆕 **한 살 아기는 엄마가 있으면 낯선 방을 신나게 탐색하고, 엄마가 나가면 탐색이 꺾이며 울음·찾기가 늘고, 재회하면 접근·접촉을 구한다** — 낯선 상황(Strange Situation) 8단계 절차, 1세(49~51주) 백인 중산층 56명. 애착 연구의 교과서 고전 | Ainsworth MDS, Bell SM. 「Attachment, Exploration, and Separation: Illustrated by the Behavior of One-Year-Olds in a Strange Situation」 [*Child Development* 41(1), 1970, 49–67](https://www.scirp.org/(S(ny23rubfvg45z345vbrepxrl))/reference/referencespapers?referenceid=2004642) · 🔴 **서지 + 핵심 결과를 독립된 복수 2차 출처로 확인** ([simplypsychology](https://www.simplypsychology.org/mary-ainsworth.html) · 교육자료 PDF 다수 일치) — 원문 PDF 미열람 | 2026-08-28 | — (동료검토 연구 · 플랫폼 사실 아님) | 🔴 **카드에서 내려왔다** (2026-08-28 · 게이트 ④ 강화 — 1세라 유치원 나이대와 안 겹침). 배경 근거로만 남는다. 🔴 70/15/15 애착 유형 분포는 이 논문이 아니라 후속 연구 값이라 **화면에 쓰지 않는다**. «우는 건 애착이 깊다는 신호»는 분리 시 애착 행동 발현이라는 원문 결과의 표준 해석 — «안정 애착의 증거»로까지는 쓰지 않는다 |
| 🆕 **첫 출산 여성의 뇌는 임신 전후로 회색질이 줄고, 그 변화가 2년 뒤에도 남는다** — 임신 «전»과 «후»를 같은 사람에게서 찍어 비교한 전향 설계. 사회적 인지를 맡는 영역의 회색질이 줄었고, 그 감소는 **엄마에게만** 나타나 임신 여부를 전원 정확히 분류했다. 줄어든 영역은 **자기 아이 자극에 반응하는 영역과 겹쳤고** 출산 후 애착 지표를 예측했다. 원문 보고: *"pregnancy renders substantial changes in brain structure, primarily reductions in gray matter (GM) volume in regions subserving social cognition"* · *"the changes endure for at least 2 years after pregnancy"* | Hoekzema E 외. 「Pregnancy leads to long-lasting changes in human brain structure」 [*Nature Neuroscience* 20:287–296, 2017](https://www.nature.com/articles/nn.4458) · [PubMed 27991897](https://pubmed.ncbi.nlm.nih.gov/27991897/) | 2026-08-27 | — (동료검토 연구 · 플랫폼 사실 아님) | ✅ **2026-08-27-여권사진 캡션 A7.** 🔴 **표본 수를 확인 못 했다** — 검색 결과에 안 나왔으므로 캡션에 «몇 명»을 쓰지 않는다. 🔴 «회색질 감소 = 능력 저하»로 쓰지 않는다. 원문은 그걸 **가지치기·특화**로 해석했고 우리도 그렇게만 쓴다 |
| 🆕 **엄마 «목소리만» 들은 아이의 옥시토신·코르티솔 회복이 안긴 아이와 거의 같았다** — 7~12세 여자아이들에게 낯선 심사자 앞 즉석 발표 + 암산으로 사회적 스트레스를 준 뒤 ①완전 접촉(안기) ②목소리만(전화) ③접촉 없음 으로 무작위 배정. 원문 보고: *"children receiving a full complement of comfort ... showed the highest levels of oxytocin and the swiftest return to baseline of salivary cortisol, but a strikingly similar hormonal profile emerged in children comforted solely by their mother's voice"* | Seltzer LJ, Ziegler TE, Pollak SD. 「Social vocalizations can release oxytocin in humans」 [*Proc. R. Soc. B* 277(1694):2661–2666, 2010](https://royalsocietypublishing.org/doi/abs/10.1098/rspb.2010.0567) · [PubMed 20462908](https://pubmed.ncbi.nlm.nih.gov/20462908/) | 2026-08-27 | — (동료검토 연구 · 플랫폼 사실 아님) | ✅ **2026-08-27-엄마앞에서 캡션 A7.** 🔴 대상이 **여자아이**다 — 「아이들은」으로 일반화하지 않는다. 🔴 표본 수를 확인 못 했으므로 «몇 명»을 쓰지 않는다 |
| 🆕 **같은 그림책을 반복해 들은 아이만 일주일 뒤에도 새 단어를 기억했다** — 세 살 아이 **16명**(조건당 8명), 일주일 동안 3회 방문, 매 방문 «같은 책 3번» 또는 «다른 책 3권». 원문 보고: *"Children who heard the same stories repeatedly were very accurate on both the immediate recall and retention tasks. In contrast, children who heard different stories were only accurate on immediate recall during the last two sessions and failed to learn any of the new words."* | Horst JS, Parsons KL, Bryan NM. 「Get the Story Straight: Contextual Repetition Promotes Word Learning from Storybooks」 [*Frontiers in Psychology* 2:17, 2011](https://pmc.ncbi.nlm.nih.gov/articles/PMC3111254/) · PMC 원문 직접 확인 | 2026-08-27 | — (동료검토 연구 · 플랫폼 사실 아님) | ✅ **2026-08-07-반복읽기 캡션 A7.** 🔴 **표본이 16명뿐이다** — «몇 배»로 부풀리지 않고 «반복해 들은 쪽만 남았다»로만 쓴다. 연령도 3세라 우리 타겟(4~8세)의 아래쪽이다 |
| 🆕 **책을 읽을 때 부모의 말이 영상을 같이 볼 때보다 더 많고·풍부하고·복잡했다** — 그리고 **읽어 준 문장을 빼고 세도 차이가 그대로였다**. 원문 보고: *"parent language ... is more frequent, rich, and complex during reading relative to television viewing regardless of child age"* · *"the difference between media held even when the storybook text read aloud was not considered"* | Hanson KG, Lavigne HJ, Gover SG, Anderson DR. 「Parent language with toddlers during shared storybook reading compared to coviewing television」 *Infant Behavior and Development* 65:101646, 2021 — [PubMed 34509712](https://pubmed.ncbi.nlm.nih.gov/34509712/) | 2026-08-27 | — (동료검토 연구 · 플랫폼 사실 아님) | ✅ **2026-08-08-읽어주는법 캡션 A7.** 🔴 **대상이 15·30개월이다** — 우리 타겟(4~8세)과 안 겹치므로 **캡션에 연령을 밝힌다.** 그리고 이 연구는 «매체» 차이를 말했지, «끝나고 물어보면 된다»까지는 말하지 않았다 — 그 줄은 캡션에서 **내 생각**으로 적는다 |
| 🆕 **아이의 마음가짐을 예측한 건 부모의 «지능관»이 아니라 «실패관»이었다** — 아이는 부모가 실패를 어떻게 대하는지를 정확히 지각한다 | Haimovitz K, Dweck CS. 「What Predicts Children's Fixed and Growth Intelligence Mind-Sets?」 [*Psychological Science* 27(6), 2016](https://journals.sagepub.com/doi/abs/10.1177/0956797616639727) · `data/trends/2026-08-25-ref-dad-failure-dialogue.md` | 2026-08-25 | — (동료검토 연구 · 플랫폼 사실 아님) | ✅ **2026-08-25-못하면어떡해 캡션 A7** · 같은 편 화면 근거. 🔴 레포 안 근거 파일에서 2026-08-25 에 웹 검색으로 확인한 것을 원장으로 옮긴 행이다 — 원문 PDF 는 미열람이고 서지·초록 수준까지 봤다 |
| 🆕 **걱정되는 장면을 «다르게 생각해 보게»(인지 재평가) 하면 불안한 아이의 부정 정서가 줄었다** | Carthy T, Horesh N, Apter A, Edge MD, Gross JJ. *Behaviour Research and Therapy*, 2010 — [ScienceDirect](https://www.sciencedirect.com/science/article/abs/pii/S0005796709003076) · `data/trends/2026-08-25-ref-dad-failure-dialogue.md` | 2026-08-25 | — (동료검토 연구 · 플랫폼 사실 아님) | ✅ **2026-08-08-주인공되기 캡션 A7** — 「안 넘어져」로 안심시키는 대신 「넘어지면 어떻게 돼?」로 되묻는 것의 근거. 🔴 레포 안 근거 파일에서 2026-08-25 에 웹 검색으로 확인한 것을 원장으로 옮긴 행이다 — 원문 PDF 는 미열람이고 서지·초록 수준까지 봤다 |
| 🆕 **속 얘기를 꺼낸 것만으로는 부족하고, 상대가 알아듣고 반응해 줬다고 느낀 날에만 친밀감이 올라갔다** — 일기법 2주 | Laurenceau JP, Barrett LF, Pietromonaco PR. [*JPSP* 74(5), 1998](https://www.affective-science.org/wp-content/uploads/2024/04/LaurenFBPl1998.pdf) · `data/trends/2026-08-25-ref-your-person-couple.md` | 2026-08-25 | — (동료검토 연구 · 플랫폼 사실 아님) | ✅ **2026-08-25-내사람 릴스 캡션 A7.** 🔴 **부부 연구지 육아 연구가 아니다** |
| 🆕 **스트레스가 클수록 파트너에게 더 기댔고, 반응적 돌봄을 받은 뒤 기분이 실제로 나아졌다** — 커플 **93쌍** 실험 | Collins NL, Feeney BC. [*JPSP* 78(6), 2000](https://pubmed.ncbi.nlm.nih.gov/10870908/) · `data/trends/2026-08-25-ref-your-person-couple.md` | 2026-08-25 | — (동료검토 연구 · 플랫폼 사실 아님) | ✅ **2026-08-25-내사람 카드뉴스 캡션 A7.** 🔴 위 Laurenceau 행과 **같은 편의 다른 연구**다 — 두 게시물이 캡션이 달라서 각각 하나씩 진다(ADR-0093 §3) |
| 🆕 **가족과 함께 보내는 시간이 10~18세 사이 깨어 있는 시간의 35%에서 14%로 줄었다** — 경험표집 **16,477회** | Larson RW, Richards MH, Moneta G, Holmbeck G, Duckett E. [*Developmental Psychology* 32(4), 1996](https://eric.ed.gov/?id=EJ529867) · `data/trends/2026-08-25-ref-phase-ends-tomorrow.md` | 2026-08-25 | — (동료검토 연구 · 플랫폼 사실 아님) | ✅ **2026-08-25-내일이면 캡션 A7.** 🔴 **10세부터의 자료다** — 4~8세 구간을 말한 연구가 아니므로 캡션에 연령을 밝힌다. 🔴 레포 안 근거 파일에서 2026-08-25 에 웹 검색으로 확인한 것을 원장으로 옮긴 행이다 — 원문 PDF 는 미열람이고 서지·초록 수준까지 봤다 |
| 🆕 **다섯·여섯 살 아이를 «사람»으로 칭찬하면(«넌 참 착한 아이야») 한 번의 실수를 «내가 나쁜 아이라서»로 믿는다** — 역할극 실험 2건, 표본 **67명·64명**. 그래서 칭찬은 아이 자체가 아니라 **행동**에 건다 | Kamins ML, Dweck CS. 「Person Versus Process Praise and Criticism: Implications for Contingent Self-Worth and Coping」 *Developmental Psychology* 35(3), 1999 — [ERIC EJ586556](https://eric.ed.gov/?id=EJ586556) | 2026-08-26 | — (동료검토 연구 · 플랫폼 사실 아님) | ✅ **2026-08-26-나는바보야 — 화면 연구 카드(2장) + 캡션 A7 문단**(ADR-0093 첫 적용). 🔴 확인은 `data/trends/2026-08-26-ref-selftalk-sister.md` 에서 한 것을 원장으로 옮긴 행이다 — 원문 PDF 는 미열람이고 ERIC 서지까지 봤다. 🔴 **«칭찬하지 마라»가 아니다** — 이 연구가 가른 건 칭찬의 «대상»(사람 vs 행동)이다 |
| 🆕 **네 살·여섯 살 아이 180명 — 자기를 한 발 떨어져 다른 사람 보듯 대한 아이가 지루한 과제를 제일 오래 버텼다** («Batman Effect»). 자기 이름을 부르며 «○○야, 조금만 더 해보자» 하는 쪽이 «나»라고 한 쪽보다 오래 갔다 | White RE, Prager EO, Schaefer C, Kross E, Duckworth AL, Carlson SM. 「The “Batman Effect”: Improving Perseverance in Young Children」 *Child Development* 88(5), 2017 — [PubMed 27982409](https://pubmed.ncbi.nlm.nih.gov/27982409/) | 2026-08-26 | — (동료검토 연구 · 플랫폼 사실 아님) | `2026-08-26-나는바보야` 화면 연구 카드(7장). 🔴 **캡션에는 안 쓴다** — ADR-0093 §3: «어떻게 하면 되나»를 설명하는 연구는 영상에 남기고, 캡션은 «왜 안 먹혔나»(위 Kamins·Dweck)까지만 준다. 확인 경로는 위 행과 같다 |
| 🆕 **아이에게 «만지면 안 돼»를 «무섭게» 말하면 그 물건이 덜 나빠 보인다 — 약하게 말한 쪽이 더 많이 덜 좋아하게 됐다** (22명 · 3.8~4.6세 · 하버드 부속 유치원 · 11남 11녀. 약한 위협 조건이 강한 위협 조건보다 금지된 장난감을 **더 많이 깎아내렸다**. 인지부조화 설명: 강한 위협은 «안 만진 이유»를 밖에서 주므로 마음을 바꿀 필요가 없다) | Aronson & Carlsmith, *Journal of Abnormal and Social Psychology* 66(6), 584–588 (1963) · 원문 PDF 확인 | 2026-08-27 | — (동료검토 연구 · 플랫폼 사실 아님) | 2026-08-26-위험한물건 **캡션** |
| 🆕 **부부가 스트레스를 «같이» 다루는 정도(dyadic coping)는 부부 만족도와 붙어 있다** — 메타분석 표본은 **57편 보고에서 나온 독립 표본 72개 · 참가자 17,856명**. 원문 보고(초록): *"A total of 72 independent samples from 57 reports with a combined sum of 17,856 participants were included."* · *"Aggregated positive forms of dyadic coping were a stronger predictor of relationship satisfaction than aggregated negative forms of dyadic coping."* | Falconier MK, Jackson JB, Hilpert P, Bodenmann G. 「Dyadic coping and relationship satisfaction: A meta-analysis」 *Clinical Psychology Review* N [doi:10.1016/j.cpr.2015.07.002](https://doi.org/10.1016/j.cpr.2015.07.002) · 초록 전문을 기관 리포지터리([sonar.ch 287390](https://sonar.ch/global/documents/287390))에서 직접 확인. 🔴 **PubMed·ScienceDirect·ZORA 는 이 환경에서 쿠키벽·Anubis 차단이라 본문·권·쪽수는 못 봤다** — 권 42 · pp.28–46 은 검색 요약에만 나온 값이라 **카드에 쓰지 않는다** | 2026-08-26 | — (동료검토 연구 · 플랫폼 사실 아님) | `2026-08-26-배터리` 연구 카드(6장 착지). 🔴 **«상관»이지 «인과»가 아니다** — 카드에 «높았대요»로 쓰고 «좋아진대요»로 쓰지 않는다. 그리고 **부부 대상 연구지 육아 연구가 아니다** |
| 🆕 **자막이 읽히는 속도는 초당 12~17자이고, 넘으면 인지부하가 올라간다 — 다만 «어디서 끊었나»가 속도보다 크다** — 자막 업계가 쓰는 CPS 기준이 12~17이다. 그런데 동료검토 눈추적 연구는 «시청자는 빠른 자막도 따라온다»고 보고한다 — 문제는 속도가 아니라 **의미 경계를 안 지킨 분할**이다 | [Amara — Characters Per Second](https://blog.amara.org/2024/10/17/crafting-accessible-subtitles-the-critical-role-of-characters-per-second-cps/)(자막 업계 표준 · 2차) · [Szarkowska & Gerber-Morón, *PLOS ONE* / PMC6007935](https://www.ncbi.nlm.nih.gov/pmc/articles/PMC6007935/) 「Viewers can keep up with fast subtitles」 · [분할이 읽기에 미치는 영향 · PMC7901653](https://www.ncbi.nlm.nih.gov/pmc/articles/PMC7901653/) · 🔴 **초록 수준까지만 확인** | 2026-08-26 | 2027-02-26 (업계 기준) · 연구는 만료 없음 | `docs/SUBSTANCE.md` **D7**(의미 경계에서 끊어 다음 자막으로 잇는다)이 이 결론과 같다 — 이 행은 D7 의 외부 근거다. 🔴 **CPS 를 계약에 박지 않는다** — 우리 자막은 음성과 짝이라 폭 상한(S13)이 이미 그 자리를 잡고 있다 |
| 🆕 🔴 **「애니메이션이라 집중이 빨리 떨어진다」는 근거를 못 찾았다 — 찾은 자료는 반대를 말하고, 그 자료는 애니메이션을 파는 쪽이 썼다** — 「애니가 실사보다 주의 유지가 2초 길다 / 설명형에서 25% 길다 / 완주율 70~85% vs 50~65%」류 수치가 여럿 나오는데 출처가 전부 **애니메이션 제작사 블로그**이고 1차 연구가 안 붙어 있다. 반대 방향(애니가 불리하다)의 근거도 못 찾았다. 즉 **어느 쪽도 우리 근거로 못 쓴다** | [educationalvoice.co.uk](https://educationalvoice.co.uk/effective-animated-video-statistics/) 등 벤더 블로그 다수 · 학술 쪽은 [CITE Journal — 3D 애니 vs 실사 교육 영상](https://citejournal.org/volume-12/issue-1-12/general/3-d-computer-animation-vs-live-action-video-differences-in-viewers-response-to-instructional-vignettes/) 하나뿐이고 **교실 수업 영상**이라 숏폼에 못 옮긴다 | 2026-08-26 | — | 🔴 **화풍을 의심하기 전에 길이·밀도를 줄인다** — 그쪽은 근거가 있고 되돌리기가 0원이다. 판정은 우리 게시 실측으로만 한다 (`data/trends/2026-08-26-pacing-research.md`) |
| 🆕 **글자를 못 읽는 아이도 «읽고» 있다 — 읽기는 그림에서 글자로 옮겨 가는 여러 칸짜리 사다리다** — 좋아하는 그림책을 아이에게 «읽어보라»고 하고 그 말을 분류하면 ①그림 이름 대기 ②그림 보고 이야기 만들기 ③책의 말투·억양으로 말하기 ④글자를 따라 읽기 로 나뉘고, 나이가 올라갈수록 뒤쪽으로 간다. 분류표는 **11개 하위 범주**이고 맨 위가 «글자로 혼자 읽기»다. 🔴 **말할 수 있는 건 «순서가 있다»까지다** — 칸을 몇 살에 지난다든가, 어느 칸에 얼마나 머문다는 건 이 연구가 말하지 않는다 | Sulzby E. 「Children's Emergent Reading of Favorite Storybooks: A Developmental Study」 [*Reading Research Quarterly* 20(4), 1985, pp.458–481](https://eric.ed.gov/?id=EJ319727) · 🔴 **ERIC 초록까지만 직접 확인했다** — 초록이 밝히는 건 «유치원 입학기 24명 + 2·3·4세» 와 «연령대별 발달 추세»다. «11개 하위 범주»·«그림 주도 → 글자 주도» 는 **독립된 복수의 2차 출처가 일치**한다([ResearchGate 분류표](https://www.researchgate.net/figure/Sulzby-classification-scheme-for-childrens-emergent-reading-of-favorite-storybooks_fig1_242310194) 등). 원문 PDF 는 유료라 미열람 | 2026-08-26 | — (동료검토 연구 · 플랫폼 사실 아님) | `2026-08-26-아직글을못읽어요` 연구 카드 = **착지**(ADR-0055) · `rows` 4행. 🔴 **연령을 카드에 밝힌다** — 2~5세라 우리 타겟(4~8세)의 **아래쪽만** 겹친다. 🔴 **«11칸»을 화면에 쓸 때 «우리 아이는 몇 칸»으로 읽히지 않게 한다** — 진단 도구가 아니다 |
| 🆕 **«책을 읽어준 것»과 «글자를 가르친 것»은 서로 다른 곳으로 이어졌다** — 5년 추적에서 **책 노출**은 어휘·듣기 이해로 이어졌고 그 언어 능력이 **3학년 독해**와 직접 연결됐다. 반면 **부모가 글자·쓰기를 가르친 것**은 초기 문해 기술로 이어져 **1학년 단어 읽기**를 직접 예측했고 3학년 독해는 간접적으로만 예측했다. 즉 학습지가 쓸모없다는 게 아니라 **둘이 다른 능력을 키운다** | Sénéchal M, LeFevre J. 「Parental Involvement in the Development of Children's Reading Skill: A Five-Year Longitudinal Study」 [*Child Development* 73(2), 2002, pp.445–460](https://eric.ed.gov/?id=EJ651056) · 표본 **168명**(중·중상류층) · 유치원 이전~3학년 추적 · 🔴 **초록 수준까지만 확인했다** — Wiley 본문은 403, PubMed 는 쿠키벽이다. 두 갈래 경로와 학년 시점은 ERIC·Wiley 초록이 일치한다. 경로계수·상관값은 **못 봤으므로 화면에 숫자를 쓰지 않는다** | 2026-08-26 | — (동료검토 연구 · 플랫폼 사실 아님) | `2026-08-26-이미읽고있어요4` 연구 카드 = **착지** · `rows` 2행(숫자 없는 표). 🔴 **«읽어주기가 더 낫다»로 쓰지 않는다** — 연구는 «다른 데로 간다»만 말한다. 🔴 표본이 중·중상류층 캐나다 가정이라 일반화에 한계가 있다 |
| 🆕 **소아 화상의 압도적 1위는 «열탕화상»이다 — 15세 미만 화상 환자의 78.1%** (영아기는 81.9%). 원인은 국·라면·커피·끓는 물이고, **전기포트 줄을 잡아당겨** 데는 영아가 가장 많다. 정수기 온수는 약 85℃라 아이 피부에 **1초만 닿아도 깊은 2도 화상**이 된다. 영유아 화상의 **70~80%가 집 안**에서 난다 | [복지로 — 「화상피해 아동 10중 8명은 열탕화상」](https://www.bokjiro.go.kr/ssis-tbu/cms/pc/news/news/5540961.html) · [육아 매체 A — 어린이 화상 사고 대처](https://www.ibabynews.com/news/articleView.html?idxno=114711) · [다음 뉴스 2026-08 — 소아 열탕화상 골든타임](https://v.daum.net/v/20260810112937127) · 🔴 **2차 보도 수준까지 확인했다** — 원자료(화상 전문병원 통계)는 못 봤다. 78.1%·81.9%·85℃ 는 독립된 보도 둘이 일치했다 | 2026-08-26 | 2027-08-26 | `2026-08-26-위험한물건` 항목 4 = **페이오프** · `meta.density`(claim 「뜨거운 물에 데일 수 있어요」 · badge 「열탕화상 78%」). 🔴 표본이 **15세 미만/영아기**라 4~8세만의 값이 아니다 — 자막에 수치를 넣지 않고 기전만 말한다 |
| 🆕 **에어로졸 스프레이는 아이 얼굴에 분사되면 눈·피부·호흡기를 다치게 한다** — 살충제·탈취제·헤어스프레이 모두 추진제와 용제가 들어 있어 근거리 분사 시 각막 손상과 기도 자극이 보고된다. 🔴 **우리 자막은 기전까지만 말한다**(「눈과 피부를 다칠 수 있어요」) — 발생 빈도 수치는 우리 원장에 없다 | ⚠️ **확인 필요** — 2026-08-26 검색으로 «에어로졸 소아 손상» 의 표본·빈도 통계를 찾지 못했다. 일반 안전 권고(제품 경고 문구 수준)는 널려 있지만 **수치 근거는 미확보**다 | 2026-08-26 | — | `2026-08-26-위험한물건` 항목 1. 🔴 **수치를 쓰면 안 된다.** 자막이 「~수 있어요」로 끝나는 이유가 이것이다 (절대룰 7) |
| 🆕 **순간접착제(시아노아크릴레이트)는 피부끼리 순간 접착되고, 눈에 들어가면 눈꺼풀이 붙거나 각막을 다칠 수 있다** — 튜브를 꾹 누르면 튀는 구조라 아이 손에서 특히 위험하다. 🔴 **우리 자막은 기전까지만 말한다**(「피부끼리 붙을 수 있고 / 눈에 들어가면 위험해요」) | ⚠️ **확인 필요** — 2026-08-26 검색에서 소아 대상 표본·빈도 통계를 확보하지 못했다. 제품 경고와 임상 증례는 있으나 **우리가 쓸 수치는 없다** | 2026-08-26 | — | `2026-08-26-위험한물건` 항목 2. 🔴 **수치를 쓰면 안 된다** (절대룰 7) |
| 🆕 **동전(버튼) 배터리가 식도에 걸리면 «2시간 안에» 알칼리 화상이 시작된다** — 침이 전류를 만들고 수산화이온이 생겨 조직이 녹는다(liquefactive necrosis). 미국 응급실은 **75분마다 한 명**의 배터리 관련 소아 환자를 받는다(1990~2009 기간의 160분에서 두 배 이상 악화). 환자의 **84%가 5세 이하** | [ACEP 소아응급 2025](https://www.acep.org/pediatrics/newsroom/2025/button-battery-ingestions) · [CHOP 손상예방 프로그램](https://www.chop.edu/centers-programs/injury-prevention-program/lithium-button-batteries) · [Nationwide Children's 2022 연구 보도](https://www.nationwidechildrens.org/newsroom/news-releases/2022/08/jatana_battery_study) · 🔴 **2차 보도·기관 페이지 수준까지 확인했다** — 원논문 PDF 는 못 봤다. 「2시간」과 「84%가 5세 이하」는 서로 독립된 세 출처가 일치했다 | 2026-08-26 | 2027-08-26 | `2026-08-26-위험한물건` 항목 5 = **페이오프** · `meta.density` (claim 「침에 닿아서 2시간이면 식도가 녹아요」). 🔴 **연령을 밝힐 것** — 84% 는 5세 이하라 우리 타겟(4~8세)의 아래쪽만 겹친다 |
| 🆕 **네오디뮴 자석을 «둘 이상» 삼키면 장을 사이에 끼고 서로 붙어 구멍을 낸다** — 한 개는 대개 지나가지만 둘 이상(또는 자석+금속)이면 장벽이 압착되어 천공·염전(volvulus)·누공으로 간다. CPSC 는 2005년 이후 **사망 7건**을 알고 있다(20개월 아이가 자석 조립 장난감을 삼켜 염전으로 사망한 사례 포함) | [CPSC 자석 안전기준 (Federal Register 2022-09-21)](https://www.federalregister.gov/documents/2022/09/21/2022-20200/safety-standard-for-magnets) · [NASPGHAN 자석 삼킴 팩트시트](https://www.naspghan.org/files/documents/pdfs/advocacy/2013/NASPGHAN%20Magnet%20Ingestion%20Fact%20Sheet%202013.pdf) · [Hussain et al., *JPGN* 2012](https://onlinelibrary.wiley.com/doi/10.1097/MPG.0b013e3182687be0) | 2026-08-26 | 2027-08-26 | `2026-08-26-위험한물건` 항목 4. 🔴 **«둘 이상»이 조건이다** — 「자석을 삼키면 장을 뚫는다」로 줄이면 과장이다 |
| 🆕 **워터비즈(개구리알)는 물을 먹으면 부피가 «백 배 이상» 커져 장을 막는다** — 2017~2023 사이 미국 응급실이 워터비즈 관련으로 **1만 2천 명 이상**을 봤고 대부분 아이다. 2023-09 에 5만 개 이상이 리콜됐다(10개월 아이 사망 1건 보고) | [CPSC 위원 성명 (Trumka)](https://www.cpsc.gov/About-CPSC/Commissioner/Richard-Trumka/Statement/Water-Beads-Can-Cause-Intestinal-Obstruction-and-Lead-to-Death-Get-Them-Out-of-Your-Home) · [CPSC 리콜 — Chuckle & Roar (2023-09)](https://www.cpsc.gov/Recalls/2023/Buffalo-Games-Recalls-Chuckle-Roar-Ultimate-Water-Beads-Activity-Kits-Due-to-Serious-Ingestion-Choking-and-Obstruction-Hazards-One-Infant-Death-Reported-Sold-Exclusively-at-Target) · [*Pediatrics* 155(2), 2025 — 장폐색·신경독성](https://publications.aap.org/pediatrics/article/155/2/e2023065575/200683/Intestinal-Obstruction-and-Neurotoxicity) | 2026-08-26 | 2027-08-26 | `2026-08-26-위험한물건` 항목 2 |
| 🆕 **액상 세제 캡슐은 사탕처럼 보여서 아이가 만지고, 터지면 눈에 화상을 입힌다** — 3~4세의 세제 캡슐 관련 «눈» 화학화상이 2012년 **12건**에서 2015년 **480건**으로 늘었고(40배), 그 나이대 화학성 눈 부상의 **26%**를 차지한다. 대개 캡슐이 터져 눈에 튀거나, 손에 묻은 채 눈을 비벼서 다친다 | [미국안과학회(AAO)](https://www.aao.org/eye-health/news/eye-injuries-from-laundry-packets-on-rise) · [Consumer Reports](https://www.consumerreports.org/product-safety/laundry-detergent-pods-sharp-increase-chemical-eye-burns-in-children) · [CNN 2017 (JAMA Ophthalmology 보도)](https://www.cnn.com/2017/02/02/health/laundry-pods-detergent-packets-eye-burns-study/index.html) · 🔴 원논문(*JAMA Ophthalmology*) 초록까지는 못 갔다 — 기관 페이지 + 독립 보도 2건이 수치까지 일치했다 | 2026-08-26 | 2027-08-26 | `2026-08-26-위험한물건` 항목 3. 🔴 표본이 **3~4세**라 우리 타겟(4~8세)의 아래쪽만 겹친다 |
| 🆕 **미니컵 젤리는 «밑이 좁아» 쉽게 넘어가고 위쪽이 목에 걸린다** — 2004년 한국에서 어린이 3명이 미니컵 젤리로 질식했다. 규정은 지름 4.5cm 이상을 요구하지만 밑부분은 2.5cm 정도라, 쉽게 넘어갈 줄 알고 삼켰다가 걸린다. 최근 5년(2021-01~2025-12) 한국소비자원 CISS 이물질 삼킴 사고는 **4,113건**이고 그중 **67.6%(2,781건)가 7세 이하**다. 같은 기간 소방청 «음식 섭취 중 기도 막힘» 이송 환자는 **1,196명** | [MBC 뉴스데스크 2007 (미니컵 젤리 질식)](https://imnews.imbc.com/replay/2007/nwdesk/article/2028325_30657.html) · [서울시 — 삼킴·질식 소비자안전주의보](https://news.seoul.go.kr/economy/archives/572526) · [뉴스핌 2026-05 (CISS 4,113건 집계)](https://www.newspim.com/news/view/20260511000230) · 🔴 **한국소비자원 원자료(CISS)는 직접 못 봤다** — 보도 2건이 같은 숫자를 냈다 | 2026-08-26 | 2027-08-26 | `2026-08-26-위험한물건` 항목 1. 🔴 삼킴 사고 연령 분포는 **1세(25.2%)·0세(17.5%)·2세(13.6%)** 가 상위라 어릴수록 많다 — 「4~8세가 제일 위험하다」로 쓰면 **틀린다.** 우리는 «7세 이하가 67.6%» 까지만 말한다 |
| 🆕 **릴스 배포는 «소규모 시딩 → 성과 상위만 단계 확장»이다 — 팔로워 수와 무관하게** (2024-04-30 공식 개편, 2025-02 전면 적용). 시딩 풀에서 시청 시간이 눌리면 확장이 없다 — 팔로워 N 계정의 도달 격차(우리 131~N)는 여기서 난다 | [TechCrunch (공식 발표 1차 보도)](https://techcrunch.com/2024/04/30/instagram-is-updating-its-ranking-systems-to-surface-more-content-from-smaller-original-creators) · [about.fb.com](https://about.fb.com/news/2024/12/trial-reels-try-content-non-followers-first-see-what-perfoms-best/) | 2026-08-25 | 2027-02-25 | [REEL-DIAGNOSIS §6](REEL-DIAGNOSIS.md) · [ADR-0067](decisions/0067-reel-two-bottlenecks-follow-conversion.md) — **C-9(첫 5초)를 1순위에 두는 근거** |
| 🆕 **benchmark_ao 2025-01 확인 3대 랭킹 신호 = ①시청 시간(상대+절대 둘 다) ②도달당 좋아요 ③도달당 보내기** — 발견(Explore·릴스 탭) 확장에는 공유가 좋아요보다 중요. 🔴 «보내기 가중치 3~5배» 수치는 공식 출처가 없다(블로그주장) | [dataslayer](https://www.dataslayer.ai/blog/instagram-algorithm-2025-complete-guide-for-marketers) · [socialpilot](https://www.socialpilot.co/blog/instagram-reels-algorithm) (공식 발언 2차 인용, 복수 일치) | 2026-08-25 | 2027-02-25 | 2026-08-15 행(완주율·공유·좋아요)의 **정밀화** — `FUNNEL.md` 판정 축(도달→공유→저장)은 그대로 선다 |
| 🆕 **프로필 방문 → 팔로우 전환 월평균 13.5%** (2025-01 · N계정 표본). 도달→프로필 방문은 3~8%(블로그주장 — 신뢰 낮음). 🔴 **팔로워 N 미만 계정 전용 조회→팔로워 벤치마크는 어느 소스에도 없다** — 0.5~1%(Gaudet)는 평균이 아니라 본인 목표치다 | [Flick (실측)](https://www.flick.social/learn/instagram-analytics-benchmarks/insights/conversion-rate/3-months) · [Kelowna Founders Club — Gaudet](https://www.kelownafoundersclub.com/playbook/sam-gaudet-content-machine-insights) | 2026-08-25 | 2027-02-25 | [ADR-0067](decisions/0067-reel-two-bottlenecks-follow-conversion.md) D4(프로필 정비) — 팔로우의 지배 경로가 프로필 방문이라는 근거 |
| 🆕 **아이의 불안은 나이에 따라 «다른 증상»으로 갈아입는다 — 사라지는 게 아니다** — 지역사회 표본 145명을 세 나이대로 갈라 재니 나이대마다 우세한 증상이 달랐다: **6~9세는 분리불안 증상**, **10~13세는 죽음·위험 공포**, **14~17세는 사회불안 + 실패·비판 공포**. 즉 「이제 안 그러네?」는 불안이 없어진 게 아니라 **그 나이의 형태로 옮겨 간 것**일 수 있다 | Weems CF, Costa NM. 「Developmental Differences in the Expression of Childhood Anxiety Symptoms and Fears」 [*Journal of the American Academy of Child and Adolescent Psychiatry* 44, 2005, pp.656–663](https://doi.org/10.1097/01.chi.0000162583.25829.4b) · [PubMed 15968234](https://pubmed.ncbi.nlm.nih.gov/15968234/) · 🔴 **초록 수준까지만 확인했다** — PubMed·ScienceDirect 본문이 이 환경에서 403/쿠키벽이라 PDF 원문은 못 봤다. 표본 구성(6~9세 47 · 10~13세 52 · 14~17세 46)과 결과 문장은 **독립된 두 검색 결과가 일치**했다. PDF 를 볼 수 있게 되면 직접 확인으로 승격할 것 | 2026-08-25 | — (동료검토 연구 · 플랫폼 사실 아님) | `2026-08-25-울컥하는순간` 연구 카드. 🔴 **연령을 카드에 밝힌다** — 우리 타겟(4~8세)과 겹치는 건 아래쪽 6~8세뿐이고, 「말·행동·회피로 바뀐다」까지는 이 연구가 말하지 않는다. 말할 수 있는 건 **«나이대마다 우세한 증상이 다르다»** 하나다 |
| 🆕 **아이가 같은 질문을 다시 하는 건 «답이 안 됐다»는 신호다** — 설명을 받았을 때 원래 질문을 다시 한 비율은 **1.2%**, 설명이 아닌 답을 받았을 때는 **21.4%** 였다(약 18배). 반대로 동의(「아」·끄덕임)는 설명 29.5% vs 비설명 12.6%, 후속 질문은 21.4% vs 6.6% 다. 원문 보고: *"Children were significantly more likely to agree…or ask a follow-up question…in response to explanations than to non-explanatory answers. Conversely, children were significantly more likely to respond by re-asking their question…or by providing their own explanation…following non-explanations compared to explanations."* | Frazier BN, Gelman SA, Wellman HM. 「Preschoolers' Search for Explanatory Information Within Adult–Child Conversation」 [*Child Development* 80(6), 2009, pp.1592–1611](https://pmc.ncbi.nlm.nih.gov/articles/PMC2784636/) · PMC 원문 직접 확인 · 연구2 표본 **42명**(3;5~5;3세, 평균 3;11·4;9 두 집단) · 연구1 은 CHILDES 자연 대화 6명(2~4세) 인과 질문 N개 | 2026-08-25 | — (동료검토 연구 · 플랫폼 사실 아님) | `2026-08-25-잘크는신호` 연구 카드 = **착지** (ADR-0055). 🔴 **연령을 카드에 밝힌다** — 3~5세라 우리 타겟(4~8세)의 **아래쪽만** 겹친다 |
| 🆕 **다섯 살 미만 아이의 «정보를 구하는» 질문은 한 시간에 평균 76개다** — 그리고 그 질문의 대부분이 관심끌기·허락받기가 아니라 **정보 요구**였다. 원문 보고(인용): *"The majority of children's questions were information-seeking (as opposed to attention-seeking, action-seeking, or asking for permission). These information-seeking questions were frequent, occurring at an average of 76 per hour"* | Chouinard MM. 「Children's questions: a mechanism for cognitive development」 *Monographs of the Society for Research in Child Development* 72(1), 2007 ([ERIC EJ835244](https://eric.ed.gov/?id=EJ835244) 에서 설계·표본 확인 — CHILDES 4명(1;2~5;1) · 부모 일지 68명(1;0~5;0) · 동물원 관찰 112쌍 · 4세 실험 67명). 🔴 76 이라는 수치는 위 Frazier 2009 **PMC 원문의 인용문**에서 직접 확인했다(동료검토 2차 출처) — 모노그래프 원문은 유료라 미열람 | 2026-08-25 | — (동료검토 연구 · 플랫폼 사실 아님) | 🔴 **화면에 수치로 쓰지 않는다** — 연구 카드는 Frazier 한 편으로 세운다(두 연구를 한 판에 섞으면 표본이 무엇인지 흐려진다). 이 행은 「같은 걸 또 묻기」 항목이 실재한다는 배경 근거다 |
| 🆕 🔴 **Buffer 는 `dueAt` 을 요청한 대로 안 잡는다 — 날짜를 «오늘»로 당기고 시각만 지킨다** · `editPost` 은 `dueAt` 을 **아예 무시**한다(8/26·8/27 을 보내도 저장값이 8/25 로 고정). `SchedulingType` 은 `automatic`·`notification` 둘뿐이라 «커스텀»이 없다. 채널 예약 슬롯(화 17:48·19:16)과도 무관하다 — 저장된 18:00 은 슬롯이 아니다 | 자체 실측 2026-08-25 — `createPost --at 2026-08-26T09:00Z` → 저장 `2026-08-25T09:00Z`. 같은 날 `--at 2026-08-25T06:00Z` 는 정확히 저장됨(=«오늘»이라서). `editPost` 로 옮기기 3회 시도 전부 실패 | 2026-08-25 | 2027-02-25 | `publish-buffer.sh --at` · 🔴 **다음 날 이후 예약은 API 로 못 잡는다** — 사람이 publish.buffer.com 에서 옮겨야 한다 |
| 🆕 **«감정 코칭»은 다섯 요소로 정의된 구조다 — 우리 3단계가 그걸 셋으로 접은 것이다** — 원문 보고(p.244): *"parents (a) said that they were **aware of low intensity emotions in themselves and in their children**; (b) viewed the child's negative emotion as an opportunity for intimacy or teaching; (c) **validated their child's emotion**; (d) **assisted the child in verbally labeling** the child's emotions; and (e) **problem solved with the child, setting behavioral limits**, and discussing goals and strategies"*. 설계는 *"a longitudinal study beginning when the children were **5 years old** and ending when they were **8 years old**"* (초록). Time 2 실측 연령 *"on average, 8 years old (M = 96.9 months; range = 82–110 months)"* (p.252). 표본은 **56가족**(*"53 out of 56 of the families in the initial sample"* · p.252) | Gottman JM, Katz LF, Hooven C. 「Parental Meta-Emotion Philosophy and the Emotional Life of Families: Theoretical Models and Preliminary Data」 [*Journal of Family Psychology* 10(3), 1996, pp.243–268](https://www.johngottman.net/wp-content/uploads/2011/05/Parental-meta-emotion-philosophy-and-the-emotional-life-of-families-Theoretical-models-and-preliminary-data.pdf) · **PDF 원문 p.243·244·251·252 직접 확인** · 결과 요약은 동료검토 2차 출처로 보강([Katz et al., *Clin Child Fam Psychol Rev*, PMC5355507](https://pmc.ncbi.nlm.nih.gov/articles/PMC5355507/)) | 2026-08-24 | — (동료검토 연구 · 플랫폼 사실 아님) | `2026-08-24-부모노트01` PDF 의 뼈대 — 3단계(①자기 감정 자각 ②인정·이름 붙이기 ③한계 설정)가 각각 (a)·(c)(d)·(e) 다. 🔴 **한계를 PDF 안에 적는다**: 표본이 **56가족뿐**이고 논문 부제가 스스로 *"Preliminary Data"* 다. 단일 연구를 처방으로 옮기지 않는다 |
| 🆕 **떼쓰기는 대부분 짧고, 바닥에 드러눕는 건 «시작»이 아니라 «꼭대기»다** — 원문 보고: *"Modal tantrum durations were **0.5 to 1 minute**; **75% of the tantrums lasted 5 minutes or less**."* · *"**If the child stamped or dropped to the floor in the first 30 seconds, the tantrum was likely to be shorter** and the likelihood of parental intervention less."* · *"**Anger rises quickly, has its peak at or near the beginning** of the tantrum, and declines thereafter. Crying and comfort-seeking, components of Distress, slowly increase in probability across the tantrum."* | Potegal M, Kosorok MR, Davidson RJ. 「Temper tantrums in young children: 2. Tantrum duration and temporal organization」 [*Journal of Developmental and Behavioral Pediatrics* 24(3), 2003, pp.148–154](https://doi.org/10.1097/00004703-200306000-00003) · 부모 서술 335명 · 18~60개월 · 초록 전문을 저자 소속 기관 리포지터리([UMN Experts](https://experts.umn.edu/en/publications/temper-tantrums-in-young-children-2-tantrum-duration-and-temporal/))에서 직접 확인 | 2026-08-24 | — (동료검토 연구 · 플랫폼 사실 아님) | `2026-08-19-마트드러눕기` 연구 카드 (ADR-0055 — 착지가 연구로 바뀐 첫 편). 🔴 **연령을 카드에 밝힌다** — 18~60개월이라 우리 타겟(4~8세)의 아래쪽만 겹친다 |
| 🆕 **숏폼 페이싱 목표는 «1.5~2초마다 시각 변화»다** — 컷만이 아니라 카메라 이동·텍스트 교체·줌·색 전환을 다 센다. 1.2초 미만은 뇌가 소음으로 처리해 이탈하고, 2.5초 초과는 자극 밀도가 낮아 리텐션이 떨어진다 | [Aibrify — YouTube Shorts Retention Curve Playbook 2026](https://aibrify.com/blog/youtube-shorts-retention-curve-playbook) · [HypeNest — TikTok Algorithm 2026](https://hypenest.ai/blogs/tiktok-algorithm-2026-video-hooks-retention) (2차 가이드 · 원논문 아님) | 2026-08-23 | 2027-02-23 | 🔴 **`S4`(장면 5~8개)와 대는 자리.** 우리는 «컷»만 세는데 이 기준은 **시각 변화**를 센다 — @benchmark_i 이 하드컷 0개인데도 성과가 제일 좋았던 이유일 수 있다(줌·표정·카메라 이동으로 채움). `ref-beats.py` 의 변화량이 이걸 재는 값이다 |
| 🆕 **3초 리텐션이 2026 알고리즘의 1순위 신호다** — 첫 3초에서 25% 넘게 빠지면(«Hook Drop Delta») 도달이 눌린다 | [Aibrify](https://aibrify.com/blog/youtube-shorts-retention-curve-playbook) · [TrueFan — AI Video Hooks 2026](https://www.truefan.ai/blogs/trending-hook-formats-2026) (2차 가이드) | 2026-08-23 | 2027-02-23 | `REEL-GRAMMAR` §2 훅 규칙 · 🔴 우리는 **3초 리텐션을 재는 장치가 없다** — 게시해야 안다(로드맵 P5) |
| 🆕 **첫 자막은 7단어 이하** · 도입 5초 안에 디졸브 전환을 쓰지 않는다 | [Aibrify](https://aibrify.com/blog/youtube-shorts-retention-curve-playbook) (2차 가이드) | 2026-08-23 | 2027-02-23 | `T11` 자막 폭 규칙과 같은 방향 — 우리 13폭이 대략 여기 든다 |
| 🆕 **AI 영상 제작 상위 조합은 클로드 + 제미나이 + 힉스필드 + 캡컷이다** — YouTube 조회수순 54편(방법론 31편) 제목·설명 실측: 클로드 32 · 제미나이 27 · 힉스필드 13 · 캡컷 9 회 언급 | YouTube Data API 실측 2026-08-23 (`data/youtube/2026-08-23-*.json` · order=viewCount) | 2026-08-23 | 2027-02-23 | 🔴 **우리가 쓰는 조합과 같다** — 도구는 맞고 **방법이 다르다.** 이 줄은 «도구를 바꿀 이유가 없다»의 근거다 |
| 🆕 **분리불안장애의 발병이 가장 잦은 나이는 7~9세다** — 원문 보고: *"Peak age at onset is in middle childhood, around **7 to 9 years** of age"*. 🔴 흔히 붙는 «50%»는 **8세 수치**라 이 줄과 섞어 쓰면 안 된다 — 두 문장은 다른 값이다 | Hanna GL, Fischer DJ, Fluent TE. [*Pediatrics in Review* N(2), 2006, pp.56–63](https://papers.ucalgary.ca/paediatrics/assets/separation-anxiety-and-school-refusal-pir.pdf) (동료검토 리뷰 · PDF 원문 직접 확인) | 2026-08-23 | — (연구) | `2026-08-23-현관에서` 연구 카드 타일 «7~9세» · 자막 「7살 무렵이 제일 잦대요」 |
| 🆕 **분리불안 «증상»과 «진단»은 자릿수가 다르다** — 원문 보고: *"prevalence estimates ranging from **3.2% to 4.1%**"*(분리불안장애 SAD) vs *"The prevalence of separation anxiety symptoms without significant interference is much higher, with **up to 50% of 8-year-olds** reporting such symptoms"*. 즉 8세의 최대 절반이 증상을 말하지만 그중 진단 기준을 넘는 건 극소수다 | Hanna GL, Fischer DJ, Fluent TE. 「Separation Anxiety Disorder and School Refusal in Children and Adolescents」 [*Pediatrics in Review* N(2), 2006, pp.56–63](https://papers.ucalgary.ca/paediatrics/assets/separation-anxiety-and-school-refusal-pir.pdf) (동료검토 리뷰 · PDF 원문 직접 확인) | 2026-08-23 | — (연구 · 플랫폼 사실 아님) | `2026-08-23-현관에서` 연구 카드 (ADR-0046 — 드라마 첫 적용) |
| 🆕 **안아준 사람이 있었던 날은, 힘든 일이 있어도 기분이 덜 무너지고 그 차이가 다음 날까지 간다** — 원문 보고: *"Receiving a hug was associated with a smaller conflict-related decrease in positive affect"* · *"Hug receipt was also prospectively associated with a smaller conflict-related increase in next day negative affect"* · *"Both men and women may benefit equally from being hugged on days when conflict occurs."* | Murphy MLM, Janicki-Deverts D, Cohen S. 「Receiving a hug is associated with the attenuation of negative mood that occurs on days with interpersonal conflict」 [*PLOS ONE* 13(10): e0203522, 2018](https://journals.plos.org/plosone/article?id=10.1371/journal.pone.0203522) · 성인 404명(남 217·여 187 · 평균 33.5세) · **14일 연속 매일 밤 전화 인터뷰** · 5,622 person-days | 2026-08-27 | — (연구) | ✅ **2026-08-27-충전완료 캡션에 씀.** 🔴 **«아이가 안아주면»이 아니다** — 이 연구는 성인이 그날 안아줌을 «받았는지»만 물었고 **누가 안아줬는지는 특정하지 않는다.** 찾아봤지만 «아이가 부모를 안아주면 부모가 회복된다»를 직접 시험한 연구는 없다. 그래서 화면·캡션에 쓸 때 **«안아준 사람이 있었던 날»로만 쓴다.** «아이가 안아주면»으로 바꾸면 과대주장이다 |
| 🆕 **헤어짐에 «의식·의례»가 들어가면 스트레스가 줄고, 엄마가 남아서 교사와 이야기하면 울음이 는다** — 원문 보고: *"Separation processes initiated by the mother that included repeated patterns of ceremony and ritual were identified as reducing stress"* · *"More crying was observed when mothers remained to talk to the caregiver after separation"* | Klein PS, Kraft RR, Shohet C. 「Behaviour patterns in daily mother–child separations」 [*Early Child Development and Care* 180(3), 2010](https://eric.ed.gov/?id=EJ882832) · 이스라엘 · 어린이집 첫날부터 3개월 관찰 | 2026-08-23 | — (연구) | 🔴 **아직 안 씀** — 관찰 대상이 **6~18개월**이라 우리 타겟(4~8세)에 그대로 못 붙인다. 기전 근거로만 두고, 화면에 쓰려면 연령을 카드에 명시해야 한다 |
| 🆕 **어린이집 적응기 아이의 코르티솔은 엄마가 떠난 뒤 60분 동안 집보다 75~100% 높아진다** — 원문 보고: *"salivary cortisol rose over the first 60 min following the mothers' departures to levels that were 75% to 100% higher than at home"* | Ahnert L, Gunnar MR, Lamb ME, Barthel M. 「Transition to Child Care」 [*Child Development* 75(3), 2004, pp.639–650](https://doi.org/10.1111/j.1467-8624.2004.00698.x) · 15개월 70명 | 2026-08-23 | — (연구) | 🔴 **아직 안 씀** — 대상이 **15개월**이다. 위와 같은 이유로 연령을 밝히지 않고 쓰면 과대주장이다 |
| 해시태그는 도달을 만들지 않는다. 검색 라벨 용도다 | benchmark_ao 공개 발언 · 2024-12 해시태그 팔로우 기능 삭제 | 2026-08-15 | 2027-02-15 | ADR-0014 · `check-slides.py` 규칙 12 |
| 최상위 랭킹 신호 = 완주율 · 공유(sends per reach) · 좋아요 | benchmark_ao 공개 발언 | 2026-08-15 | 2027-02-15 | ADR-0013 · `FUNNEL.md` §성공 판정 축 |
| 추천 분류는 캡션 키워드 · 영상 속 말 · 화면 텍스트로 한다 | 인스타 알고리즘 가이드 2026 | 2026-08-15 | 2027-02-15 | `scripts/make-reach.py` |
| 4:5(1080×1350) + 좌우 34px 안전영역이 3:4 프로필 그리드 크롭을 견딘다 | 인스타 규격 가이드 2026 | 2026-08-15 | 2027-02-15 | `DESIGN-STANDARD.md` §1 |
| **릴스 상단 안전선 = 108px(최소)~200px(권장)** · 하단 ≈320px · **프로필 그리드는 9:16 의 가운데 3:4 = 위아래 각 240px(12.5%) 크롭** (2026-08-25 실측: «친구가안놀아준대» 타일에서 제목 앞줄 잘림 — «위아래 20%» 옛 수치를 실측이 갈음) | Outfy·Kreatli·Verve 릴스 안전영역 가이드 2026 + 프로필 그리드 실측 2026-08-25 | 2026-08-25 | 2027-02-25 | 🔴 그리드 크롭의 책임자는 띠가 아니라 **썸네일**이다(2026-08-25 심야 사용자 확정). 🔴 Buffer 는 커스텀 커버 이미지를 **거절한다** — 스키마에 `VideoAssetInput.thumbnailUrl` 이 있어도 createPost 가 「social networks do not accept custom video thumbnail images」로 반려(2026-08-26 실측). 커버는 «영상 속 프레임»만 가능 → **f-cover 를 영상 머리 0.4초로 굽고**(`scripts/prepend-cover.sh` · 1프레임 covov 는 인스타 재인코딩이 놓친 실측) `BUFFER_THUMBNAIL_MS=200`. 띠·정수리는 원위치 — `.ttl` 10cqw · TTL_SAFE_TOP=108 · 정수리 22% |
| 🔴 **릴스 «탭» 타일의 크롭은 미측정이다** — 위 20% 는 프로필 «그리드» 값이고 릴스 탭은 다른 표면이다. 한 커버가 **세 표면**(릴스 탭 타일 · 프로필 그리드 · 피드/탐색)에 동시에 나가는데 원장에 하나뿐이다 | **확인 필요** — 눈금 커버 1장을 실제로 게시해서 재야 한다 | — | — | `check-render.py` `COVER_SAFE_Y` 주석 · 그때까지 가로는 «크롭선»이 아니라 **«프레임 밖으로 넘쳤나»** 만 본다(R11-8·R11-14 — 크롭 비율과 무관하다) |
| 🔴 **릴스 커버는 원본이 9:16 이 아니면 «가운데 9:16 사각형»으로 잘린다** — 재생 중 잘리는지와 **별개로** 썸네일은 무조건 잘린다. 4:5(1080×1350)를 9:16 으로 자르면 좌우 각 **160px(14.8%)** 가 날아간다 | [Instagram Help — Reel size & aspect ratios](https://help.instagram.com/1038071743007909) (공식) | 2026-08-26 | 2027-02-26 | 🔴 **ADR-0075 조항 3 이 4:5 를 접은 직접 근거.** `check-cardnews-reel.py` G1·G2 |
| **4:5 를 릴스로 올리면 레터박스가 되고 도달이 깎인다** — 인스타 공식 문구는 「9:16 권장 — 그래야 **잘림이나 빈 공간**을 피한다」 | [Instagram Help](https://help.instagram.com/1038071743007909) (공식) + [Growthscribe](https://growthscribe.com/instagram-reel-aspect-ratio/) · [PostEverywhere](https://posteverywhere.ai/blog/instagram-reels-aspect-ratio) (2차 가이드 2026, 서로 일치) | 2026-08-26 | 2027-02-26 | ADR-0075 · `cardnews-to-reel.sh` 는 이제 9:16 판을 굽는다 |
| **Buffer 인스타 프리뷰는 9:16 틀에 «채워서» 보여준다** — 4:5 를 올리면 좌우가 잘린 모습으로 렌더된다. 인스타 실물과 같은지는 별개지만 **사용자가 보는 화면**이다 | 사용자 캡처 실측 2026-08-26 (못하면어떡해 예약본) | 2026-08-26 | 2027-02-26 | 승인 게이트에서 이 프리뷰를 근거로 쓸 수 있다 |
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
| **Pixabay 공개 API 에는 «음악»이 없다** | `/api/`(이미지)·`/api/videos/` 는 키로 200. **`/api/audio/` 는 403 Access denied**, `/api/music/` 은 API 가 아니라 웹페이지다. CDN 직접 받기도 **403** | 2026-08-18 실호출 | 2027-02-18 (재확인은 음원 자동화를 다시 시도할 때 — 운영 규칙 1: 플랫폼 사실 6개월) | — |
| YouTube 오디오 보관함은 **로그인 필요** — 자동 수집 불가 | 자체 확인 | 2026-08-18 | 2027-02-18 | — |
| 🆕 **Buffer 가 공개 API·MCP·CLI 를 열었다** (2026-05-27). MCP 는 `https://mcp.buffer.com/mcp`, 인증은 `Authorization: Bearer <API 키>`, **무료 플랜 포함 전 플랜**에서 쓴다. API 는 GraphQL 단일 엔드포인트(`https://api.buffer.com`) | [Buffer MCP](https://buffer.com/mcp) · [개발자 문서](https://developers.buffer.com/guides/integrations/mcp.html) | 2026-08-18 | 2027-02-18 | `.mcp.json` · `AUTOMATION.md` §Buffer · ADR-0025 |
| 🔴 **Buffer API 에는 파일 업로드 엔드포인트가 없다.** 미디어는 «공개·직링크·HTTPS» URL 이어야 하고, Buffer 는 예약 시점이 아니라 **발행 시점**에 가지러 온다 → presigned 같은 만료 URL 은 못 쓴다 | [Hosting Media](https://developers.buffer.com/guides/hosting-media.html) | 2026-08-18 | 2027-02-18 | `scripts/upload-r2.py` · ADR-0025 — **R2 를 앞에 두는 유일한 이유** |
| **Buffer 무료 플랜 = 채널 3개 · 채널당 «동시 대기» 10개.** 발행되면 자리가 돌아온다(총량 제한이 아니다) | [Buffer 요금제](https://buffer.com/pricing) | 2026-08-18 | 2027-02-18 | `AUTOMATION.md` §무료 플랜 — 하루 1편이면 여유 |
| **Buffer 유료는 «채널당» 과금** — Essentials $X/월(연납) · $6(월납), Team $X/$X. 채널 1개면 월 $X~6. Essentials 가 여는 것 = **첫 댓글 예약 · 대기 10개 한도 해제 · 고급 분석 · API 3,000→7,500 req/월** | [Buffer 요금제](https://buffer.com/pricing) · 2026-08 리뷰 다수 일치 | 2026-08-18 | 2027-02-18 | 아직 **안 산다**(ADR-0025 Alternatives). 사는 조건은 «자동발행 전환» 또는 «2주치 몰아 예약» |
| **Buffer 의 첫 댓글 자동 등록은 유료 플랜 + 프로페셔널 계정 + «자동발행» 릴스에서만** 된다. 알림 발행(음악·효과 포함 영상)은 첫 댓글이 안 붙는다 | [Buffer 헬프 — 인스타 예약](https://support.buffer.com/article/657-scheduling-instagram-posts-and-reels) | 2026-08-18 | 2027-02-18 | `publish-buffer.sh` 끝의 «손으로 답니다» 안내 — 무료 플랜인 동안 첫 댓글은 사람 몫 |
| **Buffer 경유 릴스 요건**: MP4 **H.264**(HEVC·MOV 불가) · 3초~15분 · 4:5~9:16 · 300MB 이하. 인스타 영상은 전부 릴스로 나간다 | 같은 출처 | 2026-08-18 | 2027-02-18 | `scripts/compose-reel-v2.sh`(libx264·yuv420p·faststart·1080×1920) 가 이미 안쪽 — 인코딩을 바꾸면 여길 다시 본다 (옛 `compose-reel.sh` 는 `_archive/` 로 은퇴 · 2026-09-01 정정) |
| 🆕 🔴 **Buffer API 한도는 «분당»이 아니라 «하루 250콜»이다 — 그리고 다 쓰면 조회까지 막힌다** · 응답 헤더가 정책을 그대로 준다: `ratelimit: "100-in-15min"` + `ratelimit: "250-in-1day"` · `retry-after` 초 · `x-ratelimit-remaining`. 429 는 **읽기 쿼리에도** 걸린다. 🆕 **헤더를 안 봐도 된다 — 에러 «본문»이 창을 말해 준다**: `{"code":"RATE_LIMIT_EXCEEDED","extensions":{"window":"24h"}}` (2026-09-04 실측). `curl -i` 없이 `.errors[0].extensions.window` 만 읽으면 «15m»과 «24h»가 갈린다 — 스크립트가 판정하기엔 이게 제일 싸다 | 자체 실측 2026-09-03 — 예약 릴스 9편 커버 교체(`sync-buffer.sh --media-only` 9회 + 큐 조회) 뒤 `250-in-1day` 가 r=0, `retry-after: 15717`(≈4시간 22분). 15분 창은 r=98 로 멀쩡했다 — **막은 건 일 한도**다. 같은 날 23:54 에 **다른 세션**이 `account { organizations }` **한 방**에 429 를 맞았다(잔여 0 · 리셋 09-04 03:25 KST) | 2026-09-03 | 2027-03-03 | 🔴 **일괄 작업은 하루 예산으로 계획한다.** `sync-buffer.sh` 는 보낸 뒤 되읽어 대조하므로 편당 최소 3콜 — 9편이면 27콜, 여기에 큐 조회가 편당 1~2콜 더 붙는다. 🔴 **막혔는지 추측하지 말고 헤더를 본다** — `curl -i` 로 `ratelimit`·`retry-after` 를 읽으면 «순간 체증»과 «일 한도 소진»이 갈린다(전자는 기다리면 풀리고 후자는 안 풀린다 — 이걸 몰라서 45초·5분 간격으로 열 번을 헛되게 두드렸다). 🔴 **막혀도 이미 보낸 것은 반영돼 있다**(편마다 «✅ 반영 확인» 을 찍고 끝난다) — 막힌 자리에서 다시 시작한다 🔴 **한도는 세션이 공유한다** — 내가 아무것도 안 했는데 막힌다. 남의 일괄 작업이 내 조회 한 방을 막고, 그때 남는 건 «몇 시간»이다. 일괄 작업 전에 다른 세션에 알린다(CLAUDE.md §세션이 여럿이다). |
| 🆕 🔴 **Buffer `posts` 는 페이지로 준다 — `first` 를 안 주면 기본 10건이다** · 페이지 인자는 `input` 안이 아니라 **필드 인자**다: `posts(first:Int, after:String, input:PostsInput)`. `after` 를 input 에 넣으면 「Field "after" is not defined by type "PostsInput"」. 이어받는 커서는 `pageInfo.endCursor` | 자체 실측 2026-09-04 — 같은 계정에서 `first` 없이 부르면 **10건**, `first:100` 이면 **75건**. `next-slot.py` 가 그 10건만 보고 이미 찬 자리(9/5)를 «빈 자리»로 내주고 있었다 ([ADR-0263](decisions/0263-the-queue-answer-was-only-the-first-page.md)) | 2026-09-04 | 2027-03-04 | 🔴 **안 터진다** — 200 이고 edges 도 안 비어서 «적게 받은 것»과 «없는 것»이 구분되지 않는다. `posts` 를 새로 부르는 코드는 `first:` 를 **반드시** 적고 `hasNextPage` 로 끝까지 돈다. 🔴 `PostsFiltersInput` 에는 `status`·`channelIds`·`dueAt` 이 **있다**(옛 주석 「안 받는다」는 낡았다) — 다만 거른다고 쪽 크기가 커지지는 않는다 |
| 🔴 **Buffer 는 게시물에 음원을 못 붙인다** (API 제약). 음원이 필요하면 **「Notify Me」 알림 발행**으로 돌려 사람이 인스타 앱에서 마무리해야 한다 | [Buffer 헬프 — Using Instagram with Buffer](https://support.buffer.com/article/554-using-instagram-with-buffer) · [인스타 예약](https://support.buffer.com/article/657-scheduling-instagram-posts-and-reels) | 2026-08-18 | 2027-02-18 | [ADR-0029](decisions/0029-confirm-in-chat-telegram-executes.md) 조항 5 — **갈래 C(카드뉴스=알림 / 릴스=자동)의 유일한 근거.** 릴스는 음원이 영상에 이미 입혀져 있어 자동으로 내보내도 잃는 게 없다 |
| 🔴 **인스타 «댓글 투표»·«캡션 투표»는 점진 롤아웃 중** — 기능은 실재하고(선택지 최대 4개, 게시물에 붙어 계속 모임) 저커버그가 «곧 전 계정 배포»를 공지했지만 **2026-08 지금도 계정마다 갈린다.** 앱 업데이트로도 안 열린다(서버가 켜준다) | [Social Media Today](https://www.socialmediatoday.com/news/instagram-adds-polls-comment-streams-feed-posts-reels/697259/) · [Scott Social — 캡션 투표](https://www.scottsocialmarketing.com/blog/how-to-add-polls-to-instagram-captions) · **사용자 실측: 우리 계정에는 안 보임**(2026-08-18) | 2026-08-18 | 2027-02-18 | [ADR-0026](decisions/0026-offscreen-text-as-poll.md) 정정 — 「투표」는 UI 기능이 아니라 **글자로 쓴 선택지**다. 🔴 **「아이콘이 보이는 날 캡션 투표로 승격」 계획은 폐기됐다** (2026-09-01 주석): [ADR-0074](decisions/0074-caption-comment-structure-v2.md) §3 이 투표 두 줄을 폐지하며 ADR-0026 을 갈음했고, [ADR-0087](decisions/0087-first-comment-abolished-caption-carries-it.md) 이 첫 댓글 자체를 없앴다. **사실(롤아웃 진행 중)은 유효하므로 행은 남긴다 — 쓰는 곳만 죽었다** |

## 기각됨

| 주장 | 왜 죽었나 | 확인일 | 어디로 갔나 |
|---|---|---|---|
| 릴스 34~42초가 최적 길이다 | 알고리즘은 길이가 아니라 리텐션을 본다. 90% 완주 15초보다 70% 완주 45초가 더 밀린다 | 2026-08-15 | `LESSONS.md` §1 · `REEL-PSYCHOLOGY.md` §1 개정 |
| 해시태그 계층 믹스(소형5+중형3+대형2)로 도달을 연다 | 해시태그가 도달 레버가 아니다. 상한도 3~5개다 | 2026-08-15 | ADR-0014 |
| 무료 플랜에서 `metadata.instagram.firstComment` 가 실제로 «발행»되는가 | **판정 대상 자체가 소멸했다** — [ADR-0087](decisions/0087-first-comment-abolished-caption-carries-it.md)(2026-08-27)이 첫 댓글을 폐지하고 그 내용을 캡션이 지게 했다. `comment.txt` 가 없는 것이 정상이다. 사실 관계(무료 플랜 API 가 값을 **저장**은 한다 · 2026-08-20 큐 12편 확인)는 참이지만 **쓰는 곳이 없다** | 2026-09-01 해소(무의미) | ADR-0087 · 위 「검증됨」의 Buffer 첫 댓글 조건 행은 그대로 유지(플랜 사실이라 유효) |

## 미검증 — 우리 실측으로만 판정 가능

| 주장 | 출처 | 등재일 | 어디에 박혀 있나 | 판정 예정 |
|---|---|---|---|---|
| **4:5(1080×1350)가 9:16 원본보다 스레드 피드에서 낫다** | 2차 가이드 다수가 「세로 공간을 제일 많이 먹는다」로 권하지만 **공식 규정이 아니고**, 같은 가이드들끼리 「원본 그대로 잘림 없이 표시」와 「4:5가 온전히 보이는 최대」로 **엇갈린다** | 2026-09-03 | `THREADS.md` §5 · `threads-image.sh` | 🔴 **1편.** 4:5 로 올려 피드에서 잘리는지 본다. 안 잘리면 9:16 원본이 이긴다(세로 30% 손실 + 1.4배 업스케일이 사라진다) |
| **Buffer 무료 「채널당 동시 대기 10개」에 체인의 각 글이 따로 센다** | 자체 전제 — 미확인. 헬프는 **250글/24h 한도**에서만 「각 글이 따로 센다」고 밝힌다 | 2026-09-03 | `THREADS.md` §6·§9 | 🔴 **1편.** 4단 체인이 4칸을 먹으면 큐가 **2.5일치**뿐이라 주 2회 몰아 예약으로 바꿔야 한다 |
| **Buffer 체인이 스레드에서 «자답»으로 뜬다** (별개 글 4개가 아니라 이어진 실타래로) | 자체 전제 — 헬프는 «multi-post Thread»라고만 한다 | 2026-09-03 | `THREADS.md` §2 · ADR-0262 | 🔴 **1편.** 별개 글로 뜨면 +42% 근거가 이 경로에 안 걸린다 — 자답을 사람이 달아야 한다 |
| **브랜드 선언체는 스레드에서 천장이 낮다** — 참고 계정 `@benchmark_p`(육아 브랜드 · 팔로워 N)이 **질문 0개 · 선언 4글**로 **♡N = 0.1%** 였고 체인 아래로 급감(♡N→2→1→0) | 자체 관찰 2026-09-03 — **표본 1계정 · 4글**. 로그아웃 공개 취득([ADR-0045](decisions/0045-public-logged-out-fetch-allowed.md)) | 2026-09-03 | ADR-0262 Alternatives · `THREADS.md` §3 | **우리 14편으로 재현되는지가 판정.** 🔴 표본이 하나라 배수를 만들지 않는다 — 「되묻기가 선언을 이긴다」의 **방향 근거**일 뿐이다 |
| **평일 21:00(아이 재운 뒤)이 우리 시간대다** | 서울 활동 피크 19~21시(2차 가이드) + IG 20:00 과 안 겹치게 한다는 자체 판단. Buffer 의 2.5M 글 분석은 **미국 기준 평일 오전 6~11시**라 우리와 어긋난다 | 2026-09-03 | `THREADS.md` §6 | 2주(14편) 뒤 시간대별 반응 비교 |
| 22초 패턴 인터럽트가 완주율을 올린다 | CreatorScope + 쇼츠 95편 관찰 | 2026-08-15 | `REEL-PSYCHOLOGY.md` §3 | 완주율 측정 후 |
| 정기성 약속이 팔로우를 만든다 | 자체 가설 | 2026-08-15 | `ACCOUNTS.md` · 모든 CTA | 팔로우 전환 측정 후 |
| `compare` 타입이 저장률이 가장 높다 | 외부 관찰 | 2026-08-15 | `DESIGN-STANDARD.md` | 저장률 측정 후 |
| 반전 프레이밍이 공감을 키운다 | 해외 대형 육아 계정 관찰 | 2026-08-15 | `TOPICS.md` 앵글규칙2 · `RECIPES.md` R1 | 공유율 측정 후 |
| 대체 텍스트(alt)가 검색 표면으로 색인된다 | 자체 전제 — 미확인 | 2026-08-15 | `check-slides.py` 규칙 18 | 확인 필요 — 외부 리서치로 확인 가능 |
| 첫 댓글의 해시태그도 캡션 해시태그와 같게 색인된다 | 자체 전제 — 미확인 | 2026-08-15 | ADR-0014 | 확인 필요 — 외부 리서치로 확인 가능 |
| **Buffer 자동 발행에 인스타 «프로페셔널(비즈니스/크리에이터)» 계정이 필요한가** | 자체 전제 — 미확인 | 2026-08-18 | ADR-0029 조항 5 | 🔴 **확인 필요.** 개인 계정이면 릴스도 알림 발행뿐이라 갈래 C 의 절반이 무너진다. 사용자가 Buffer 에 채널 연결한 직후 «자동 발행» 옵션이 뜨는지 본다 |
| 같은 IP·같은 채널에서 **숏폼이 본편보다 크게 이긴다** (브레드이발소 실측 N vs N = 6.81배) | YouTube Data API 실수집 45편 · `data/trends/2026-08-16-benchmark-B.md` | 2026-08-16 | `SWIPE-FILE.md` 이식 원장 `R4` | 🔴 **유튜브 관찰이다. 인스타 릴스로의 이전은 미검증** — 우리 릴스 도달 실측 후 |
| **커머스·제품 게시물은 같은 계정에서 도달이 폭락한다** (@benchmark_c 콜라보 ♡N vs 커머스 ♡N = **79배**) | 인스타 캡처 실측 · `data/trends/2026-08-16-benchmark-B-instagram.md` ② | 2026-08-16 | `CLAUDE.md` 절대룰 2 | 남의 계정 2건 표본이다. **우리 계정 실측은 아니다** — 절대룰 2를 보강할 뿐 근거로 승격하진 않는다 |
| **공유/좋아요 비가 감정 종류를 가른다** — 밈·공감 > 1.0, 경이 0.3~0.5 | 인스타 캡처 실측 8건 · 같은 문서 ① | 2026-08-16 | `FUNNEL.md` 1급 지표 · `SCORECARD.md` `T2` | 🔴 표본 8건·계정 5개. **우리 편으로 재현되는지가 `T2` 판정이다** |
| **인스타 릴스는 계정 안에서도 멱법칙이다** (@benchmark_c 1위/최하 520배 · @benchmark_f 175배) | 같은 문서 ⑤ | 2026-08-16 | `SWIPE-FILE.md` `R5` · `RECIPES.md` 규칙 1 | 릴스 탭 상위 표시분만 본 것이라 **하위 꼬리는 못 봤다** — 실제 배수는 더 클 수 있다 |

| 🔴 **돋보기(Explore) 타일이 1:1 인가** — 프로필 그리드 3:4 는 실측돼 있지만(위 표) **돋보기는 원장에 없다.** 4:5 원본을 1:1 로 자르면 위아래 각 **135px**(10%)이 없어지고, 3:4 로 자르면 세로는 하나도 안 잘리고 좌우 34px 만 잘린다 — 어느 쪽이냐에 따라 1장 안전대가 완전히 달라진다 | 산수는 확실 · 타일 비율은 미확인 | 2026-08-26 | `check-cardnews-reel.py` G1(1:1 최악 가정으로 잠금) · ADR-0075 | 🔴 **4편이 8/26~8/29 에 나간다 — 돋보기 노출을 캡처해 판정** |
| ✅ **해소됨 → 위 «검증됨» 으로 옮김.** 4:5 를 릴스에 올리는 것 자체를 그만뒀다 (ADR-0075 조항 3) | | 2026-08-26 | | |

## 놀이에 끼는 법 — 어른이 없을 때 (2026-08-25 · 「친구가 안 놀아준대」 편)

🔴 **이 편의 근거는 이것으로 교체됐다.** 아래 「또래 거부」 절의 Molinero-González 는
어른(교사) 개입 효과라 이야기와 어긋났다 — 자세한 건 `decisions/0053`.

출처: **Corsaro, W. A. (1978)** 「'We're Friends, Right?': Children's Use of Access Rituals
in a Nursery School」 · Working Papers in Sociolinguistics No. 43 (Southwest Educational
Development Laboratory) · 뒤에 *Language in Society* 8(3), 1979 로 실림.
원문 PDF: [ERIC ED155923](https://files.eric.ed.gov/fulltext/ED155923.pdf) ·
사본 `data/inbox/corsaro-1978-access-rituals.pdf`

표본: 어린이집 두 반 **각 약 25명**(오전·오후) · 3주 비관여 관찰 + 2개월 참여관찰 +
**5개월 비디오 녹화**.

| 사실 | 확인일 | 쓰는 곳 |
|---|---|---|
| 🔴 초록 첫 문장: **「어른이 없거나 도와주지 않는 상황에서** 아이가 어떻게 또래 사이에 끼는지는 거의 알려진 게 없다」 | 2026-08-25 | 이 편의 각도 자체 — **어른 개입이 아니라 아이가 하는 것** |
| **그냥 다가가 서 있기**(비언어 진입 단독, 1라운드)는 성공률 **25.7%** | 2026-08-25 | 연구 카드 막대 ① |
| **다가간 뒤 하던 놀이를 따라 하기**(nonverbal entry + producing a variant)는 성공률 **90%** — 가장 흔한 다라운드 전략 | 2026-08-25 | 연구 카드 막대 ② |
| 「하던 놀이 따라 하기」는 **단독으로도** 긍정 반응을 받을 만한 **유일한** 전략(56%) | 2026-08-25 | 카드 보조 · 왜 그 방법인지 |
| 아이들은 이 방식을 **「인사·질문·끼워달라는 요청(requests for access)」 같은 더 직접적인 전략보다 선호**한다 | 2026-08-25 | 🔴 **우리 대본을 뒤집은 문장** — 「나도 껴도 돼?」가 바로 그 requests for access 다 |
| 비언어 진입은 1라운드 시퀀스의 **45.5%** 로 가장 흔한 시작인데 성공은 25.7% — 「아이들은 남이 들어오는 걸 예상하고 막을 준비가 돼 있다」 | 2026-08-25 | 「진짜 이유」의 근거 |

### 🔺 못 본 것 · 주의

- **나이**가 명시적으로 안 적혀 있다 — nursery school 이므로 통상 **3~5세**다. 밀리는 6세라
  근접하지만 정확히 같지는 않다. 카드 타일에 «어린이집»으로 적고 나이를 단정하지 않는다.
- **1978년 자료**다. 놀이 진입은 플랫폼·시대를 타는 사실이 아니라 발달 행동이라 만료를
  두지 않지만, 표본이 미국 한 곳이다.
- 90% 는 **그 전략이 쓰인 경우** 중 성공 비율이다 — 「누구나 하면 90% 된다」가 아니다.

## 또래 거부 (2026-08-24 · 「친구 사귀는 법」 편)

| 사실 | 출처 | 확인일 | 만료 | 쓰는 곳 |
|---|---|---|---|---|
| **어느 교실에나 또래에게 거부당하는 아이가 10~15% 있다** (3~6세) | Molinero-González et al., *Children* 10(11), 2023 · [PMC10670711](https://pmc.ncbi.nlm.nih.gov/articles/PMC10670711/) | 2026-08-24 | 연구 사실(만료 없음) | 연구 카드 · 「우리 아이만 그런 게 아니다」 |
| **8개월 개입한 반은 9.9% → 7.3%, 그냥 둔 반은 9.5% → 10.2%** — 표본 637명·33개 학급·6개 학교·스페인·35회기 | 같은 출처 | 2026-08-24 | 연구 사실 | 연구 카드 **막대 2개** · 낙차의 근거 |
| 개입 프로그램 구성요소에 **그림책**이 들어간다 (교사 배포 물품) | 같은 출처 | 2026-08-24 | 연구 사실 | 제품 연결 — 🔴 «우리 책이 효과 있다»로 쓰면 **비약**이다 |

### 🔺 안 씀 — 확인 실패

| 주장 | 왜 안 쓰나 |
|---|---|
| 「초등 저학년 거부 아동의 **3분의 2**가 다음 해 새 학급에서는 거부되지 않는다」 | 검색 요약 **두 곳**이 같은 말을 했지만 **원문에서 확인 못 했다.** Frontiers(Martín-Antón 2016)를 열어 보니 오히려 「거부 지위는 **안정적·지속적**」(Coie & Dodge 1983 등)이라고 쓴다. 두 요약이 같은 2차 출처를 베꼈을 수 있다 — **요약 두 개는 검증이 아니다** |
| 「25%가 한 해 이상 거부당한다」 | 같은 이유. 1차 출처 미확인 |

---

## 또래 다툼은 어떻게 끝나나 (2026-09-02 · 「친구가 나 때렸어 — 못 본 진짜 3분」 편)

출처: **Chen DW, Fein GG, Killen M, Tam HP.** 「Peer Conflicts of Preschool Children:
Issues, Resolution, Incidence, and Age-Related Patterns」 *Early Education and Development*
12(4), 2001, 523–544 · [ERIC EJ637779](https://eric.ed.gov/?id=EJ637779) ·
[원문 PDF (Univ. of Tartu 사본)](https://sisu.ut.ee/wp-content/uploads/sites/233/chen_et_al._2001_peer_conflicts_of_preschool_children.pdf)

🔴 **초록이 아니라 본문(Results)에서 직접 떴다.** 아래 수치는 전부 원문 문장이 있다.

표본: **2~4세 400명 · 25개 교실** · 자유놀이 시간을 **영상으로 관찰**.
아이 하나를 따라 찍고 **첫 다툼 하나만** 분석에 넣었다.

| 사실 | 원문 | 확인일 | 쓰는 곳 |
|---|---|---|---|
| 400회 관찰 중 **322회에서 다툼이 났다** (발생률 80.5%) | “Of the 400 target-child observations, 322 generated a conflict event.” | 2026-09-02 | 연구 카드 타일 · 「다툼은 원래 잦다」 |
| 🔥 **아이가 어른을 부른 건 7.8%(25건)뿐** | “children’s solicitation of teacher assistance accounted for only 7.8% (n = 25) of all conflicts” | 2026-09-02 | 자막 컷7 — **이 편의 핵심 수치** |
| 🔥 **싸움이 커진 건 19.9%(64건)** — 다섯 번에 한 번 | “only 64 out of 322 conflicts (19.9%) involved escalation.” | 2026-09-02 | 자막 컷8 |
| 아이들끼리 해결한 건 전체 **37.3%**, 4세는 **47.6%** (나이와 함께 유의하게 증가) | “Overall, children resolved 37.3% (n = 120) of their conflicts… 47.6% (n = 59) of the 4-year-olds’” | 2026-09-02 | 아직 안 씀 — 예비 |
| 다툼의 원인 1위는 **물건 배분 58.4%**, **신체적 가해는 7.8%**뿐 | 표 2 (Conflict Issues) | 2026-09-02 | 아직 안 씀 — **「때렸대」의 진짜 분포**로 다음 편에 쓸 수 있다 |
| 저자 결론: 다툼은 아이가 사회적·도덕적·인지적으로 자라는 **자연스러운 맥락**이다 | “These findings support the proposal that conflicts are natural contexts in which children develop socially, morally and cognitively.” | 2026-09-02 | 캡션 · 착지 톤 |

### 🔺 못 본 것 · 주의

- 🔴 **「싸운 뒤 다시 같이 논다」의 비율은 이 연구가 재지 않았다.** 화해율을 이 출처로
  말하면 안 된다. → 2026-09-02 사용자 리라이트가 「스스로 다시 화해하고 해결해요」를
  넣었으므로 **다른 출처를 붙였다** (바로 아래 절). 컷5 의 «10시 23분» 장면 자체는
  여전히 드라마이고, 연구 카드가 그 3분을 수치로 주장하지는 않는다.

### 화해 — 다른 연구다 (2026-09-02 · 같은 편 컷8)

| 사실 | 원문 | 확인일 | 만료 | 쓰는 곳 |
|---|---|---|---|---|
| **화해는 보통 싸움 직후 몇 분 안에 일어난다** | “reconciliation between former opponents typically occurred within the first several minutes after conflict.” (Butovskaya 외 2000 을 인용) | 2026-09-02 | — (연구) | 컷8 「스스로 다시 화해하고」 · 이 편의 «10시 23분»과 같은 시간대라 착지가 선다 |
| 2~7세 아이 상당수가 다툼 뒤 상대와 **화해한다** — 이탈리아·칼미크·러시아·스웨덴·미국 5개 문화권 | “a significant percentage of young children (aged 2–7 years) do make peace with their opponents following a conflict-induced separation” | 2026-09-02 | — (연구) | 컷8 보조 |
| 스웨덴 표본에서 **5~6세의 화해가 3세의 3배 이상** | “post-conflict peacemaking in 5-6 year olds was over three times that of 3-year olds.” | 2026-09-02 | — (연구) | 아직 안 씀 — 나이 축 편에 예비 |

출처: Butovskaya, Verbeek, Ljungberg, Lunardini 외 · 『Natural Conflict Resolution』(2000) ·
확인 경로 = [Columbia Teachers College ICCCR 「Peacemaking in Young Children: Cross-Cultural
Evidence」](https://icccr.tc.columbia.edu/peacemaking-in-young-children-cross-cultural-evidence/)

🔺 **2차 출처까지만 확인했다.** 단행본 원문을 못 열었다(Wiley·PubMed 403). 위 세 줄은
ICCCR 정리 페이지의 **문장 그대로**이고, 원문 표·표본 수는 **안 봤다.**
그래서 컷8 자막은 **비율을 말하지 않는다** — 「스스로 다시 화해하고 해결해요」까지다.
숫자를 쓰려면 원문을 먼저 열어야 한다.
🔴 관련: Verbeek & de Waal 2001 이 「4분의 1~3분의 2」를 보고했다는 2차 언급을 봤으나
**그 문장을 원문에서 확인하지 못했다 — 쓰지 않는다.**
- 나이가 **2~4세**다. 우리 대상(4~8세)의 아래쪽에 걸친다 — 「어린이집」으로 적고
  나이를 자막에서 단정하지 않는다.
- 7.8%는 **아이가 부른 경우**다. 교사가 스스로 개입한 비율은 이 표에 없다
  (다른 연구의 「31.4%」를 찾았으나 **원문 확인 실패** — 쓰지 않는다).
- 「첫 다툼 하나만」 분석에 넣었으므로 아이 한 명이 하루에 몇 번 다투는지는 이 값이 아니다.

## 소유는 «허락을 정하는 힘»이다 (2026-09-02 · 「내 거 만지지 마」 편)

출처: **Neary KR, Friedman O, Burnstein CL.** 「Preschoolers Infer Ownership From
"Control of Permission"」 *Developmental Psychology* 45(3), 2009, 873–876 ·
doi [10.1037/a0014088](https://doi.org/10.1037/a0014088) ·
[PubMed 19413438](https://pubmed.ncbi.nlm.nih.gov/19413438/)

🔺 **초록·2차 정리까지만 확인했다.** 원문 PDF 는 못 열었다(Ovid 402 · PhilPapers 403).
아래는 초록 문장과 [Friedman 2013 리뷰](https://cs.uwaterloo.ca/~cdimarco/pdf/cogsci600/Friedman2013b.pdf)
정리에 있는 것까지다 — **표본 수·문항 수는 안 봤다.** 그러니 자막에서 «명»을 말하지 않는다.

전제: 주인은 허락을 통제한다 — 남이 쓰는 걸 **허락하거나 막는다.** 그래서 아이가
«허락을 정하는 사람»을 주인으로 고르는지를 시험했다.

| 사실 | 원문 | 확인일 | 쓰는 곳 |
|---|---|---|---|
| 🔥 **4·5세는 «허락을 주거나 거절한 인물»을 주인으로 골랐다. 3세는 못 골랐다** | “4- and 5-year-olds, but not 3-year-olds, chose as owner of an object a character who granted or denied another character permission to use it.” | 2026-09-02 | 연구 카드 · 이 편의 핵심 |
| 나이 많은 3세는 **«허락을 통제해서» 막았을 때만** 그 인물을 주인으로 골랐다 — 다른 방식으로 막았을 땐 아니었다 | “older 3-year-olds chose as owner… when prevention was accomplished by controlling permission but not otherwise.” | 2026-09-02 | 카드 2단 · 「막는 것 ≠ 주인」 |
| 어린 3세는 두 인물 사이에서 **우연 수준** | “Younger 3-year-olds chose between the characters at chance.” | 2026-09-02 | 아직 안 씀 — 나이 축 예비 |

**연구 채택 게이트 4문** — ①직접성 ✅ 「허락 없이 만질 때 왜 화나나」를 정면으로 시험한다
(소유의 정의 자체가 «허락을 정하는 힘»인지) · ②무게 ✅ Developmental Psychology(APA) ·
③장면성 ✅ 두 인물 중 «허락한 쪽»을 고르는 그림 · ④연령 ✅ 3·4·5세 = 유치원 나이대.

### 🔺 못 본 것 · 주의
- **표본 수를 모른다.** 「몇 명에게 물었더니」로 쓰지 않는다.
- 이 연구는 «아이가 화내는 이유»를 잰 게 아니라 **«아이가 주인을 어떻게 판정하는가»**를
  쟀다. 자막은 그 선까지만 간다 — 분노의 크기·빈도를 이 출처로 말하면 안 된다.

## 스스로 하고 있을 때의 «도움»만 관계가 있었다 (2026-09-02 · 「내가 하려고 했는데」 편)

출처: **Obradović J, Sulik MJ, Shaffer A.** 「Learning to Let Go: Parental Over-Engagement
Predicts Poorer Self-Regulation in Kindergartners」 *Journal of Family Psychology* (2021,
online first 3/11) · doi [10.1037/fam0000838](https://doi.org/10.1037/fam0000838) ·
[APA 공개 PDF](https://www.apa.org/pubs/journals/releases/fam-fam0000838.pdf)

🔴 **본문(Method·Results·Table 3)에서 직접 떴다.** 아래 수치는 전부 원문 문장이 있다.

표본: **102쌍** · 아이 **4~6세**(평균 5.61세, SD 0.56) · 91%가 유치원 재학·입학기 ·
스탠퍼드 실험실 2.5시간 방문. 과제 넷(자유놀이 · 정리 · 문제해결 대화 · 가르치기)을
영상으로 찍고 **초 단위**로 부모 상태 4종 · 아이 상태 4종을 동시에 코딩했다(State-Space Grid).

**«과잉개입» 정의** = *아이가 스스로 하고 있을 때*(active on-task) 부모가 지시·설명·
방향전환(positive control/scaffolding)한 시간 ÷ (그 시간 + 지켜보며 따라간 시간).
🔴 «나쁜 개입»이 아니다 — 저자도 「obviously intrusive」가 아니라고 못박는다. 착한 도움이다.

| 사실 | 원문 | 확인일 | 쓰는 곳 |
|---|---|---|---|
| 🔥 **아이가 스스로 하고 있을 때의 개입**은 hot EF 를 낮게 예측했다 (β=−0.21, p=.008) — 나이·소득·부모학력 통제 | Table 3, Model 2 | 2026-09-02 | 연구 카드 |
| 🔥 같은 개입이 **관찰된 자기조절**도 낮게 예측했다 (β=−0.23, p=.016) | Table 3, Model 2 | 2026-09-02 | 연구 카드 |
| 🔥🔴 **아이가 멈춰 있을 때**의 같은 개입은 **아무 관계가 없었다** — cool EF p=.292 · hot EF p=.119 · 자기조절 p=.428 | “it was unrelated to cool EFs (β = −0.06… p = 292), hot EFs (β = −0.13… p = .119), and observed SR (β = −0.07… p = .428).” | 2026-09-02 | **이 편의 반전** — 도움 자체가 아니라 «타이밍»이다 |
| 저자 요약: 예측력은 **아이가 적극적으로 하고 있던 때에만** 있었다 | “The predictive validity of over-engagement was unique to times when the child was actively engaged and was absent when the child was passively engaged.” (초록) | 2026-09-02 | 착지·캡션 |
| 설명한 분산은 hot EF **+4.2%**, 자기조절 **+4.9%** | “explaining an additional 4.2% and 4.9% of the variance” | 2026-09-02 | 아직 안 씀 — 크기를 부풀리지 않으려면 여기 있다 |

**연구 채택 게이트 4문** — ①직접성 ✅ 변수 자체가 「스스로 하려는데 부모가 대신해줄 때」다 ·
②무게 ✅ APA *Journal of Family Psychology* · 스탠퍼드 · ③장면성 ✅ 막대 둘(아이가 하고
있을 때 / 멈춰 있을 때)의 대비가 곧 보드다 · ④연령 ✅ 4~6세.

### 🔺 못 본 것 · 주의
- 🔴 **상관이지 인과가 아니다.** 「대신해주면 자기조절이 나빠진다」로 단정하지 않는다.
  자막은 「관계가 있었다」·「함께 낮았다」선까지다.
- 효과 크기가 작다(분산 4~5%). **「망친다」류 공포 문구 금지** — 절대룰 7.
- 아이가 **힘들어할 때** 돕는 것은 이 연구가 부정하지 않는다. 오히려 저자는 그때의
  도움은 이롭다고 선행연구를 인용한다. 편의 착지가 이 선을 넘으면 안 된다.
## 지켜보면 덜 하고 싶어진다 (2026-09-02 · 「엄마가 옆에 있으면 더 하기 싫어져요」 편)

출처: **Lepper MR, Greene D.** 「Turning Play Into Work: Effects of Adult Surveillance and
Extrinsic Rewards on Children's Intrinsic Motivation」 *Journal of Personality and Social
Psychology* 31(3), 1975, 479–486 ·
[원문 PDF (Stanford Bing Nursery School 사본)](https://bingschool.stanford.edu/sites/bingschool/files/1975_leppergreene.pdf)

🔴 **초록이 아니라 본문(Method·Results)에서 직접 떴다.** 아래 수치는 전부 원문 문장이 있다.

표본: **4세 0개월 ~ 5세 3개월 80명** · Stanford 부설 유치원. 설계는 2×2 —
**상 기대(있음/없음) × 감시(있음/없음)**. 아이는 방에서 혼자 퍼즐 여섯 개를 푼다.

감시 조작이 이 편의 핵심이다: 책상 옆 **TV 카메라에 줌렌즈**를 달아 책상을 겨누고,
아이 앞에 **작은 불**을 놓는다. 실험자는 방을 나가면서 「가끔 카메라로 네가 얼마나 잘하나
볼 거야, 볼 때마다 저 불이 켜져」라고 말한다. 비감시 조건은 카메라를 돌려놓고 렌즈를 빼고
불도 치운다 — 감시 얘기를 아예 안 한다.

| 사실 | 원문 | 확인일 | 쓰는 곳 |
|---|---|---|---|
| 🔥 **지켜본 것만으로 나중에 그 활동을 덜 했다** — 상과 **별개**의 효과 | “subjects who had been placed under surveillance showed less subsequent interest than those not previously monitored.” · “significant main effects of both reward expectancy, F(1/∞) = 4.86, p < .05, and surveillance, F(1, ∞) = 4.86, p < .05, but no interaction between these two variables (F < 1)” | 2026-09-02 | **이 편의 핵심** — 자막 |
| 🔥 **«가끔 봤다»와 «거의 계속 봤다»가 차이가 없었다** (불이 6개 중 1개 / 6개 중 4개) | “no significant differences between the high-surveillance and low-surveillance conditions on any measure; and these two treatments were therefore collapsed into a single condition” · “the light … was turned on while the subject was working on one of the six puzzles; in the high-surveillance conditions, the light was turned on during four of the six puzzles.” | 2026-09-02 | **낙차** — 「덜 보면 되겠네」를 막는 줄 |
| 상은 하나도 없었는데도 그랬다 | “even when there is no explicit expectation of any tangible reward for engaging in the activity, appears sufficient to decrease later interest in the task.” | 2026-09-02 | 착지 |
| 잰 시점은 **1~3주 뒤 교실 자유놀이**다 (초록은 「2주 뒤」로 요약) | “One to 3 weeks after the completion of these individual experimental sessions…” · 초록 “Two weeks later, unobtrusive measures … were obtained in their classrooms.” | 2026-09-02 | 연구 카드 타일 |
| 관찰자는 **조건을 모르는 두 명**이 일방투시경 뒤에서 쟀다 | “two observers, each blind to the subjects' experimental conditions … were stationed behind a one-way mirror” | 2026-09-02 | 연구 카드 절차 |
| 머문 **시간**으로 봐도 감시 효과만 살아남았다 | “the effect of the surveillance, F(1, 76) = 4.30, p < .05, and not the effect of the reward expectancy manipulation, F(1,76) = 2.42, p > .10, was statistically significant” | 2026-09-02 | 아직 안 씀 — 예비 |
| 원래는 **재미있는** 활동이었다 — 다른 반 사전조사에서 34명 중 29명(85%)이 갖고 놀았다 | “29 of 34 children (85%) played with the materials, suggesting quite a high level of initial interest in the activity.” | 2026-09-02 | 「원래 좋아하던 걸」의 근거 |

### 🔺 못 본 것 · 주의

- 🔴 **재료가 «공부»가 아니다 — 퍼즐이다.** 자막에서 「공부」로 단정하면 이 연구가 시험하지
  않은 걸 말하는 것이다(절대룰 7). 「원래 좋아하던 걸」·「하고 싶어서 하던 걸」로 적는다.
- 🔴 **감시자가 «엄마»가 아니라 실험자다.** 부모의 감시로 일반화한 문장을 이 출처로
  쓰지 않는다. 드라마 장면은 엄마여도 되지만 **연구 카드 자막은 「누가 본다는 걸 알면」**까지다.
- 🔴 **Figure 1 의 조건별 퍼센트를 안 쓴다.** 그림 축이 PDF 추출에서 깨져 읽을 수 없었다 —
  숫자를 말하려면 그림을 다시 확인해야 한다. 지금 쓸 수 있는 건 **방향과 유의성**뿐이다.
- 이 연구엔 **사전 흥미 측정이 없다**(저자들도 그렇게 적었다). 그래서 「감시가 떨어뜨렸다」와
  「비감시가 올렸다」를 이 연구 하나로는 못 가른다 — 저자는 앞선 연구들로 전자를 지지한다.
- 1975년 연구다. **플랫폼 사실이 아니라 심리 실험**이라 만료를 두지 않는다(연구 항목 관례).

## 시켜서 나눈 것은 다음으로 안 이어진다 (2026-09-02 · 「동생한테 양보해」 편)

출처: **Chernyak N, Kushnir T.** 「Giving Preschoolers Choice Increases Sharing Behavior」
*Psychological Science* 24(10), 2013, 1971–1979 · [PubMed 23955355](https://pubmed.ncbi.nlm.nih.gov/23955355/)
· doi:10.1177/0956797613482335

표본: **3~4세**. 아이는 도움이 필요한 상대에게 자원을 나눠 주는데, 조건이 셋이다 —
**손해 보는 선택**(내가 가질 수 있는 걸 준다) · **손해 없는 선택**(어차피 버려질 걸 준다) ·
**선택 없음**(주라는 지시를 따른다). 그다음 **처음 보는 새 상대**에게 **새 자원**을
나눠 주게 하고 그걸 잰다.

| 사실 | 원문 | 확인일 | 쓰는 곳 |
|---|---|---|---|
| 🔥 **첫 상대에겐 대부분 나눠 줬다 — 그런데 다음이 갈렸다** | “Although the majority of children shared with the first individual, children who were given costly alternatives shared more with the new individual.” | 2026-09-02 | **이 편의 핵심** — 자막 |
| 조건 셋의 정의 — 강요는 «선택 없음»이다 | “making a costly choice (allocating a resource they could have kept for themselves), a noncostly choice (allocating a resource that would otherwise be thrown away), or no choice (following instructions to allocate the resource)” | 2026-09-02 | 연구 카드 절차 |
| 잰 것은 **다음 사람에게 하는 행동**이다 | “We measured subsequent prosociality by allowing children to then allocate new resources to a new individual.” | 2026-09-02 | 연구 카드 절차 |
| 저자 해석: 아이는 **어려운 자율적 선택을 하는 과정에서** 자기를 「나눠 주는 사람」으로 추론한다 | “a prosocial-construal hypothesis, which suggests that children rationally infer their prosociality through the process of making difficult, autonomous choices.” | 2026-09-02 | 착지 |

절차 실물(2차 출처 — 장면 설계용이지 자막 근거가 아니다): 슬픈 인형 **Doggie** 에게
스티커 하나를 줄지 고르게 하고, 나중에 또 다른 슬픈 인형 **Ellie** 에게 스티커를
**최대 세 장까지** 나눠 주게 했다 —
[APS 보도자료](https://www.psychologicalscience.org/news/releases/giving-preschoolers-choice-increases-sharing-behavior.html) ·
[Cornell Chronicle](https://news.cornell.edu/stories/2013/08/research-finds-kids-share-when-its-done-choice)

### 🔺 못 본 것 · 주의

- 🔴 **본문을 못 열었다 — PubMed 초록까지다** (SAGE·ResearchGate 403). 그래서 **표본 수·
  조건별 인원·평균 스티커 수를 모른다.** → 연구 카드와 자막에 **숫자를 쓰지 않는다.**
  절차와 «방향»만 말한다. 화해 편(Butovskaya)에 쓴 처리와 같다.
- 🔴 상대가 **형제가 아니라 인형**이다. 「동생에게」로 단정하지 않는다 — 연구 카드는
  「도움이 필요한 다른 아이에게」까지고, 동생은 드라마 쪽에서 다룬다.
- 🔴 나이가 **3~4세**로 우리 타겟(4~8세) 아래쪽에 걸친다. Chen 2001(2~4세) 선례와 같이
  **자막에서 나이를 단정하지 않는다.**
- 「시키면 오히려 덜 나눈다」가 아니다 — 첫 나눔은 조건 사이에 크게 안 갈렸다.
  **차이는 «그다음»에 있다.** 문장을 이 선 밖으로 밀지 않는다.
