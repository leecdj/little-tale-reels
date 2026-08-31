# P1 — 프로세스·운영 클러스터 통합 감사 (2026-08-31)

> 대상 12개 + CLAUDE.md 「지식 배선」. 전수 정독 + `ls scripts/` · `.claude/agents/` ·
> `.claude/skills/` · `setup-cron.sh` · `daily-run.sh` · `check-slides.py` · ADR 원본 대조.
> 판정 기준: 인용 없는 판정 무효. 실물을 못 본 것은 「확인 필요」.

## 1. 커버리지 표

| 문서 | 판정 | 사유 |
|---|---|---|
| `docs/WORKFLOW.md` | **부분 개정** | 핵심 사용 문서로 살리되 4곳이 낡음 — 텔레그램 [✅ 승인] 탭(52행, ADR-0029 로 폐기), 월 08:00(51행 ↔ 자기 190행 07:00), 「11개 체크」(66행 ↔ 실측 15개), 교정 책상 「Phase 3-5」(200행 ↔ SKILL 은 Phase 2-6) |
| `docs/AUTOMATION.md` | **부분 개정** | Buffer 절(63~121행)은 현행·정본. 상단 「전체 흐름」(8~20행)은 ADR-0029 이전 그림(승인=폴더 이동, 21:00 게시 중심)이고 `compose-reel.sh`(120행)는 은퇴한 스크립트 |
| `docs/SYSTEM-MAP.md` | **폐기 후보(아카이브)** | 2026-08-06 시점 스냅샷·스스로 「파생·권위 없음」 선언(3행). 목적이던 §4 이식 요청서는 P0~P2 전부 ✅ 완료로 소진. 남은 본문이 ADR-0045(크롤링)·계정 개설·ADR-0029(폴링 폐기)와 정면 어긋남 — 고쳐 유지할 실익보다 오독 위험이 크다 |
| `docs/BLUEPRINT.md` | **부분 개정** | PART 2(복제 가이드)는 고유 가치라 살림. PART 1 의 수치가 전부 낡음 — 에이전트 4(실물 10) · 스킬 3(실물 4) · 문서 13 · 체크리스트 11개(실측 15) · 「폰 텔레그램 버튼」(35행) |
| `docs/SETUP-ROADMAP.md` | **폐기 후보(USER-TASKS 로 통합)** | 전 항목이 USER-TASKS 와 중복이고 상태가 더 낡음 — 1-1 계정 생성 미체크(실제 2026-08-03 완료), 「승인본 2건」(15행, 현재와 무관), 호스팅 「Supabase 확정」(3행, 실물은 `upload-r2.py`/ADR-0025), STEP 2.5 「폰 승인」(ADR-0029 로 개념 소멸) |
| `docs/NEXT.md` | **부분 개정** | 이어받기 문서인데 헤더가 「마지막 갱신 2026-08-16」(4행)이고 상태표(74~85행)가 거짓이 됨 — 「approved/는 비어 있다」(79행) ↔ 실물 `output/approved/` 6폴더. ADR-0012·0014 를 현행으로 인용(46·94행)하는데 각각 ADR-0045·0031 이 갈음/승계함 |
| `docs/QUEUE.md` | **살림** | 최신(2026-08-27까지 갱신). 인용 스크립트 `fetch-ref.sh`·`analyze-reel.sh`·`reverse-ref.py` 전부 실존. 모순 없음 |
| `docs/USER-TASKS.md` | **부분 개정** | 살리되 — U10 「[✅ 승인] 탭」(95행, ADR-0029 모순), U16 「docs/QUEUE.md §C2」(28행, 죽은 참조), U4-1 Typecast(33행, 현행 음성은 Gemini TTS), 「딱 3개」(7행)인데 표는 A·B 2행 |
| `docs/PHONE-APPROVAL.md` | **살림 + 1건 정정** | ADR-0029 정본 문서. 단 흐름도의 `confirm.sh`(19행)가 **레포에 실존하지 않는다**(git 전 이력에도 없음) |
| `docs/APPROVAL-ARTIFACT.md` | **살림** | make-reel SKILL Phase 2-6(교정 책상·게이트 ①-A 두 장)과 정합. 모순 없음 |
| `docs/ACCOUNTS.md` | **부분 개정** | 「계정 상태의 권위는 여기 한 곳」(32행)이라 살리되 — 해시태그 절(39~44행)이 ADR-0031 과 정면 모순, 채널 표가 전부 「계획」(19~23행), 게시 리듬 「주 3~5회」(36행)가 COST·next-slot 과 어긋남 |
| `docs/COST.md` | **부분 개정** | 단가 실측 원장으로 살리되 — 「릴스 1편 원가: 영상은 3컷뿐」(74행)·「월 394크레딧」(84·91행)이 편별 로그 실측(편당 클립 6~7·35~45크레딧, 113~114행)·NEXT 기준선(정지 이미지 전용·크레딧 0)과 세 세대 어긋남. 27행·70행 표 행이 문단 사이에 파편으로 떠 있음(표 깨짐) |
| `CLAUDE.md` 지식 배선 표 | **살림** | 표가 가리키는 것 전수 검증 — `docs/PRINCIPLES.md`·`F3-GOLDEN.md`·`SUBSTANCE.md`·`CAPTION-COMMENT.md`·`decisions/`·`SCORECARD.md`·`LESSONS.md`·`EXTERNAL-FACTS.md`·`.claude/audit/DOCTRINE.md`·`docs/history/CHANGELOG-2026-08.md`·`check-comment.py`·`score-rules.py`·`rank-questions.py`·second-brain 경로 3종(`canon/content`·`canon/ai-native-dev`·`advisors/_panel.md`) **전부 실존**. 유일한 공백: `docs/audits/patches/` 디렉터리 미생성(아래 #29 — DOCTRINE 규격상 필요 시 생성이라 무해 가능, 확인 필요) |

## 2. 발견 표

| # | 심각도 | 어디 (파일:줄 + 인용) | 상대 | 처분 제안 |
|---|---|---|---|---|
| 1 | 🔴 모순 | WORKFLOW.md:52 «📲 **폰 텔레그램에서 [✅ 승인] 탭**» · USER-TASKS.md:95 «승인 (폰 텔레그램 [✅ 승인] 탭)» · BLUEPRINT.md:35 «👤 사람 ← 유일한 인간 개입 (폰 텔레그램 버튼)» · SYSTEM-MAP.md:149 «텔레그램 4메시지(…+버튼), 5분마다 폴링» ·165 «5분마다 승인 폴링» | PHONE-APPROVAL.md:3~6 «확정은 **챗에서** 하고, 텔레그램은 **집행만** 한다. 승인/보류 버튼은 없어졌고» (ADR-0029, 2026-08-18) · setup-cron.sh:13 «5분 폴러(approve-poll)를 뺐다» | 네 문서의 승인 서술을 ADR-0029 기준으로 일괄 교체. 승인 UI 서술의 정본은 PHONE-APPROVAL 한 곳으로 |
| 2 | 🔴 모순 | ACCOUNTS.md:41 «**캡션에 해시태그를 쓰지 않는다.** … `check-slides.py` 규칙 **12**가 해시태그가 하나라도 있으면 실패시킨다» | ADR-0031(2026-08-18, 0014 승계) · check-slides.py:896 «12 해시태그: 캡션에 0개 — ADR-0031 이후 편은 캡션 맨 끝에 3~5개입니다» · WORKFLOW.md:38 «해시태그 포함 완성본» · PHONE-APPROVAL.md:39 «캡션 (**해시태그 포함** · ADR-0031)» | ACCOUNTS 해시태그 절을 ADR-0031 현행으로 다시 쓴다 — 지금 문장은 기계 게이트와 반대를 가르친다 |
| 3 | 🔴 모순 | SYSTEM-MAP.md:60 «인스타·틱톡은 **크롤링·링크 열람 모두 차단**(ToS + 정책)이라 **사람이 스크린샷을 넣는 것이 유일한 경로**다» · :277 «**인스타·틱톡 자동 크롤링 안 함**([ADR-0012])» | ADR-0045(2026-08-23, ADR-0012 §4 갈음) · CLAUDE.md 절대룰 4 «공개·로그아웃 자동 취득은 한다» · QUEUE.md:5 «취득은 공개·로그아웃 자동이다» | 아카이브 이동 시 자연 해소. 유지한다면 두 문장을 ADR-0045 로 교체 |
| 4 | 🔴 모순 | NEXT.md:46 «🔴 인스타·틱톡 자동 크롤링은 금지(ADR-0012)라 **트렌드 음원 목록을 긁어올 수 없다**» | ADR-0045 가 그 금지의 §4 를 갈음(공개·로그아웃 취득 허용) — `fetch-ref.sh` 실존·운용 중 | 해당 항목의 근거를 ADR-0045 기준으로 재판정(음원 목록이 여전히 불가한지는 별개 확인) |
| 5 | 🔴 모순 | NEXT.md:94 «**ADR-0014** 해시태그 — 캡션이 아니라 **첫 댓글**에 3~5개» (「되돌리지 말 것」 목록) · :43~44 «해시태그는 ADR-0014 로 **첫 댓글**에 3~5개다. 「캡션에 함께」는 그 결정과 부딪히므로» | ADR-0031(2026-08-18) 이 이미 뒤집음 — make-caption.py:100 «ADR-0031 이 이 주석을 뒤집었다 — 해시태그는 이제 **캡션 맨 끝**» | 「되돌리지 말 것」 목록에서 0014 를 0031 로 교체, 43~44행 예고 항목은 「이미 ADR-0031 로 반영됨」으로 닫는다 |
| 6 | 🔴 모순 | SYSTEM-MAP.md:23 «게시 현황 🔴 **0건.** 인스타 계정 미개설» | ACCOUNTS.md:27 «인스타: **`@littletale_official`** (2026-08-08 확정. 계정 자체는 2026-08-03 개설)» — 그리고 ACCOUNTS:33 «계정 상태의 권위는 **여기 한 곳**이다» | 아카이브 이동 시 자연 해소 |
| 7 | 🟡 중복권위 | Meta 게시 준비 절차가 세 곳 — AUTOMATION.md:36~44 표(0~6단계) · SETUP-ROADMAP.md STEP 1~4 · USER-TASKS.md U3~U9. 상태가 서로 다르다: SETUP-ROADMAP:21 «[ ] 1-1. 인스타 신규 계정 생성»(미체크) ↔ USER-TASKS:26 «~~U2~~ … ✅ 2026-08-03 완료» | — | 준비 절차의 정본을 USER-TASKS 한 곳으로. AUTOMATION 은 「왜 필요한가」만 남기고 표를 링크로 대체 |
| 8 | 🟡 중복권위 | SETUP-ROADMAP.md:3 «확정(2026-08-02): … 호스팅 **Supabase Storage**» · STEP 3 전체 · USER-TASKS U5·U6(Supabase 버킷·키) | ADR-0025(2026-08-18, R2 경유 Buffer) · AUTOMATION.md:51 «1. **Cloudflare R2** … 가장 무난» · 실물 `scripts/upload-r2.py`(실존) vs `scripts/upload-images.sh`(부재) | 호스팅 결정의 정본은 ADR-0025. SETUP-ROADMAP 폐기, U5·U6 은 「R2 로 대체됨」으로 닫거나 삭제 |
| 9 | 🟡 중복권위 | 게시 리듬이 세 곳 세 값 — ACCOUNTS.md:36 «주 3~5회» · COST.md:7 «**매일 하나. 카드뉴스 ↔ 릴스 격일.** 각 월 15편» · next-slot.py:2 «월~금 20:00 KST»(주 5 슬롯) | — | 리듬의 정본 한 곳을 정하고(next-slot 이 기계 배선이므로 유력) 나머지는 포인터로 |
| 10 | 🟡 중복권위 | 텔레그램 설정 절차 — SETUP-ROADMAP.md:49~56 «STEP 2.5 · 텔레그램 **폰 승인**» ↔ PHONE-APPROVAL.md:61~99 설정 절(정본) | — | SETUP-ROADMAP 폐기로 해소. 명칭도 「폰 승인」이 아니라 「집행 알림」(ADR-0029) |
| 11 | 🟡 중복권위 | 전체 파이프라인 구조도가 4벌 — WORKFLOW.md:56~87 · AUTOMATION.md:5~14 · SYSTEM-MAP.md:132~152 · BLUEPRINT.md:16~38. 승인 방식·체크리스트 개수·cron 시각이 벌마다 다르다(#1·#17·#18 참조) | — | 구조도는 WORKFLOW 한 곳만 유지·갱신, 나머지는 「그림은 WORKFLOW」 포인터로 |
| 12 | 🟡 중복권위 | 발행 경로 서술 갈림 — AUTOMATION.md:13 «매일 21:00 승인본을 인스타 캐러셀 게시 (자동)»(상단 흐름) ↔ PHONE-APPROVAL.md:24~26 «월~금 20:00 발행. 릴스 = Buffer 자동 발행» ·118 «**발행은 Buffer 가 한다 — 맥과 무관하다**» | AUTOMATION 하단(131행)은 「검수 통과 후 자동, 그 전엔 Buffer」로 스스로 정리하나 상단 그림과 어긋남 | AUTOMATION 상단 흐름도를 현행(Buffer 20:00 경로 우선)으로 다시 그린다 |
| 13 | ⚪ 죽은참조 | PHONE-APPROVAL.md:19 «👤 챗에서 확정 → **confirm.sh** → 게이트 → 슬롯 계산 → Buffer 큐» | `scripts/confirm.sh` **부재** — `git log --all -- scripts/confirm.sh` 결과 0건(한 번도 존재한 적 없음). 그런데 daily-run.sh:114·183, publish-buffer.sh:222, ship-check.sh:746 이 안내 문구로 같은 이름을 가리킴 | 🔴급 처리 필요: confirm.sh 를 실제로 만들거나, 문서·스크립트 안내를 실제 경로(publish-buffer.sh + next-slot.py 직접 호출)로 정정 |
| 14 | ⚪ 죽은참조 | AUTOMATION.md:120 «우리 `compose-reel.sh` 는 `libx264 + yuv420p + faststart`» | 실물은 `scripts/compose-reel-v2.sh` — `compose-reel.sh` 는 `scripts/_archive/` 은퇴 | 스크립트명 교체(스펙 문장 자체는 v2 에서 재확인 후) |
| 15 | ⚪ 죽은참조 | SETUP-ROADMAP.md:63 «🤖 업로드 스크립트 작성 (`scripts/upload-images.sh`)» | 미작성. 현행 업로드는 `scripts/upload-r2.py`(실존) | 폐기로 해소 |
| 16 | ⚪ 죽은참조 | USER-TASKS.md:28 «U16 … 목록은 `docs/QUEUE.md` §C2» | QUEUE.md 는 접수대로 전면 개편(커밋 75a4c9d)돼 §C2 가 없다 — 현재 파일 전문에 «C2» 0건 | U16 의 목록 출처를 실존 위치(NEXT.md C2 절 또는 별도 목록)로 교체 |
| 17 | ⚪ 낡음 | AUTOMATION.md:8 «월 08:00 유튜브 트렌드 갱신» · SETUP-ROADMAP.md:12 «트렌드 월 08:00» · WORKFLOW.md:51 «월 08:00 트렌드 갱신» | setup-cron.sh:11 «`0 7 * * 1 … daily-run.sh weekly`» — 실제는 **월 07:00**이고 내용도 «트렌드 + 카드뉴스 5편» 주간 배치. WORKFLOW:190 은 «월 07:00 배치»로 맞아 **같은 문서 안에서도 어긋남** | 세 문서 07:00 으로 정정. 겸사: setup-cron.sh install 에코 25행 «5분마다 텔레그램 승인 버튼 처리»도 낡은 출력(스크립트 쪽 정정 제안) |
| 18 | ⚪ 낡음 | WORKFLOW.md:66 «자가검수(DESIGN-STANDARD **11개** 체크)» · BLUEPRINT.md:33 «체크리스트 **11개**» · SYSTEM-MAP.md:147 «체크리스트 **14개**» ·108 «렌더 후 체크리스트 14개» | DESIGN-STANDARD.md §7 실측 **15개** 항목 | 개수를 박지 말고 «§7 전부 ✅» 로 쓰거나 15 로 정정 |
| 19 | ⚪ 낡음 | BLUEPRINT.md:42 «에이전트 4개» · :54 «스킬 3개» · :64 «문서 13개» · :86 «레시피 6종» | 실물 `.claude/agents/` **10개** · `.claude/skills/` **4개**(make-reel 포함 — 표에 없음) · docs/ 40여 개 · 레시피는 R1~R6+**R7**(ADR-0022) | PART 1 수치를 실물 기준으로 재작성하거나 「.claude/ 가 진실」 포인터로 대체(CLAUDE.md 방식) |
| 20 | ⚪ 낡음 | SYSTEM-MAP.md:39 «에이전트 6 + 스킬 4 + 렌더 파이프라인» | 실물 에이전트 10 | 아카이브 이동 시 자연 해소 |
| 21 | ⚪ 낡음 | USER-TASKS.md:33 «U4-1 🔴 **마케팅 전용 Typecast API 키** — 되살림 (2026-08-08) \| 릴스 음성» | 현행 음성은 Gemini TTS — gen-voice-onetake.py:52 «`gemini-2.5-flash-preview-tts`» · gen-voice.py:43 «이 파일은 옛 Typecast 경로이고 **부르는 곳이 지금 하나도 없다**» (ADR-0039 원테이크) | U4-1 폐기 또는 「Gemini TTS 로 대체됨」으로 닫는다 |
| 22 | ⚪ 낡음 | WORKFLOW.md:200 «릴스 제작 중에는 게이트 ① **직후**가 정식 자리다 (make-reel **Phase 3-5**)» | make-reel SKILL.md:661 «**Phase 2-6**: 🔴 교정 책상 — 게이트 ① 은 «사용자 최종 수정»» — 자리는 게이트 ① **에 붙어**(고치고 승인), 번호도 다름 | Phase 2-6 로 정정, 「직후」→「게이트 ①-A 와 함께 두 장」(SKILL:775) |
| 23 | ⚪ 낡음 | NEXT.md:4 «마지막 갱신 **2026-08-16** · 브랜치 `feat/story-reel`» · :79 «재고 카드뉴스 11편 + 릴스 초안 1편 … **`approved/`는 비어 있다**» · :82 «⏳ Meta 검수 미신청» | 본문에 2026-08-26 항목까지 존재(8~34행) · 실물 `output/approved/` 폴더 **6개** · drafts 에 릴스 다수 · U17 은 «게시 릴스 7편» 전제 | 헤더·상태표를 실물 기준으로 재작성 — 이어받기 문서의 상태표가 거짓이면 문서 전체가 함정이 된다 |
| 24 | ⚪ 낡음 | 벤치마크 화면녹화 필요 편수가 세 곳 세 값 — NEXT.md:56 «화면녹화 **8편**» · NEXT.md:256 «화면녹화 **3편**» · USER-TASKS.md:28 «**5편**» | — | 한 값으로 통일(확인 필요 — 어느 시점 요구가 살아 있는지 사용자 판정) |
| 25 | ⚪ 낡음 | SETUP-ROADMAP.md:15 «🤖 승인본 2건 + 자동생성 1건» · :21 «[ ] 1-1. 인스타 신규 계정 생성»(미체크) | 계정은 2026-08-03 개설(USER-TASKS:26·ACCOUNTS:27) · 승인/재고 현황은 완전히 다른 국면 | 폐기로 해소 |
| 26 | ⚪ 낡음 | ACCOUNTS.md:21 «인스타그램 \| **계획** \| 카드뉴스(캐러셀)» (채널 표 3행 전부 「계획」) | 같은 문서 27행에 핸들 확정 기록 · 게시 이력 존재(NEXT:78 «게시 3편», U17 «게시 릴스 7편») | 채널 표를 «운영 중»으로 갱신 — 이 문서가 계정 상태의 자칭 단일 권위라 더 아프다 |
| 27 | ⚪ 낡음 | COST.md:74 «**영상은 3컷뿐이다.** 해설 3프레임은 HTML 렌더» · :84·91 «월 15편이면 **338크레딧**»/«394크레딧» | 같은 문서 편별 로그(113~114행): 현관에서 클립 **6개**·45크레딧, 아직글을못읽어요 클립 **7개**·43.75크레딧 · NEXT:15 기준선 «정지 이미지 전용 … 크레딧 0» | 「릴스 1편 원가」·「월 비용」 절을 현행 포맷(F 계열 + still 기준선) 실측으로 재산정. 겸사: 27·70행의 표 파편(blockquote 사이에 뜬 `\| Higgsfield…\|`·`\| Veo…\|` 행) 정리 |
| 28 | ⚪ 낡음 | WORKFLOW.md:42 «(`daily-run.sh:28` — 승인 안 한 게 쌓이는 걸 막는 장치)» | 현재 daily-run.sh:28 은 주석 문단(가드 실체는 105행 부근 `[ -f "$NEWD/slide-0.png" ]` 계열) | 줄번호 인용을 지우고 «daily-run.sh 의 초안 가드»로만 지칭(줄번호는 늘 썩는다) |
| 29 | ⚪ 확인 필요 | CLAUDE.md 지식 배선 각주 «리포트 + `docs/audits/patches/` 제안만 낸다» | `docs/audits/patches/` 디렉터리 부재(실물 audits/ 밑에는 리포트 4건뿐). DOCTRINE.md:202 는 «`docs/audits/patches/<FindingID>.md`에 … 쓴다»라 필요 시 생성으로 읽힘 — 위반은 아니나 아직 한 번도 안 쓰인 규약 | 무해 가능. 첫 patches 파일이 생길 때 자연 해소되나, 규약이 죽은 규약인지 1회 점검 권장 |

## 3. 요약

1. 🔴 6건 전부 **한 결정을 옛 문서가 계속 가르치는 병**이다 — 승인 버튼(ADR-0029)·해시태그(ADR-0031)·크롤링(ADR-0045)이 각각 2~4개 문서에 구판으로 남아, 기계 게이트(check-slides 규칙 12)와 반대로 가르치는 곳까지 있다.
2. 죽은 참조의 최중증은 `confirm.sh` — PHONE-APPROVAL 흐름도의 허리인데 **git 전 이력에 존재한 적이 없고**, 살아 있는 스크립트 3곳(daily-run·publish-buffer·ship-check)이 같은 유령을 안내한다.
3. 구조적 처방은 둘 — SYSTEM-MAP·SETUP-ROADMAP 을 아카이브(목적 소진 + 최다 모순 보유)하고, 파이프라인 구조도·게시 준비 절차·게시 리듬처럼 여러 벌 존재하는 서술은 각각 정본 한 곳(WORKFLOW·USER-TASKS·기계 배선)만 남긴다.
