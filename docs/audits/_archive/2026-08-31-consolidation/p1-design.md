# P1 — 디자인·브랜드 클러스터 감사 (2026-08-31 통폐합)

> 대상 6문서 전수 정독 + `brand/reel-frame.css`·`brand/tokens.css` 주석 계약 전수 추출.
> 대조 ADR: 0088 · 0089 · 0099 · 0115 · 0116(참고) · 0118 · 0129 §7.
> 인용 없는 판정 없음. 모든 경로는 워크트리 루트 기준.

## 1. 커버리지 표

| 문서 | 판정 | 사유 (인용 근거) |
|---|---|---|
| `docs/DESIGN-STANDARD.md` | **살림 (부분 개정)** | 카드뉴스 규격의 실질 권위 — 기계 배선이 실재함(규칙 32 `check-slides.py:1433`, 규칙 4-2, S70 `check-storyboard.py:1818`, `hook_layout` `check-slides.py:152`). 단 §6 에 편집 사고로 남은 **모순 인용문 2개**(발견 #7)와 2026-08-02 화풍절이 ADR-0118 사전과 어긋난 채 병존(발견 #8) |
| `docs/BRAND.md` | **통합 후보 (§3·§4·§4-0 을 DESIGN-STANDARD 로 흡수)** | §1 보이스·§2 앵글은 유일 권위로 살아 있으나, 비주얼 절이 DESIGN-STANDARD 와 **권위 중복 + 4건 정면 모순**: 6장 기본(#3) · 풀블리드 훅(#4) · mint 배경(#9) · 페이지 번호(#12). 전부 BRAND 쪽이 낡았다 |
| `docs/CTA-VARIANTS.md` | **폐기 후보 (동결 보관 + 후계 표기)** | ①「고정 (변경 금지)」표의 제품 줄이 ADR-0088 이 갈아치운 옛 문구(#1) ②V1~V4 전부 「매일 밤 한 장」— ADR-0116 D5 «한 장→한 편» 미반영(#2) ③살아 있는 후계 `docs/REEL-CTA-VARIANTS.md` 는 이미 갱신됨(«매일 밤 한 편» :71~74, ADR-0116 언급 :40). 카드뉴스 중단(ADR-0116 :20 「카드뉴스 중단·매일 릴스 리듬과 정합」) 상태라 실행 경로 없음. 단 DESIGN-STANDARD §1-2 가 이 문서를 링크하므로 삭제 아닌 동결 |
| `docs/BENCHMARKS.md` | **살림** | 수치에 「확인 필요」라벨이 붙어 있고(:4, :47, :69), 릴스 축을 카드뉴스 목록과 분리한 사유가 명시돼 있으며(:43~45), 재현 경로 실재(`scripts/lt-query.sh` 존재 확인). 폐기·모순 없음 |
| `docs/SWIPE-FILE.md` | **살림 (부분 개정)** | 후킹 라이브러리는 «유일한 권위» 선언(:12)대로 기계가 읽는다(`check-slides.py:415` `load_hook_types("docs/SWIPE-FILE.md")`). 단 요약 수치 불일치(#13) · 표 3조각 분리(#14) · 죽은 경로 2건 + 로그 동결(#15) |
| `docs/CALENDAR.md` | **폐기 후보** | ①「`daily-run.sh`와 CTA가 이 표를 읽는다」(:5) — **거짓**: `grep -rln CALENDAR scripts/` = 0건, `daily-run.sh` 에 편성표 독취 없음 ②「카드뉴스 ↔ 릴스 격일. 매일 하나」(:8) — ADR-0115 D4 「발행 리듬 = 매일 밤, 당분간 2~3편/일」과 모순 ③표가 2026-08-04~07 4행에서 동결 — 이후 실제 22편 제작(`output/drafts/` 실측) ④1행 경로 `output/drafts/2026-08-02-책안보는아이-v2` 부재(실물은 `output/_archive/2026-08-02-책안보는아이`) ⑤참조하는 살아 있는 문서 없음(ADR-0003 뿐) |

## 2. CSS 주석 계약 지도

CSS 주석이 «문서 노릇»을 하는 자리 전수. **짝 상대가 코드 상수인 줄은 문서로 옮기면 안 되고, 산문 규칙인 줄이 통폐합 재료다.**

### brand/reel-frame.css

| CSS 파일:줄 | 계약 내용 한 줄 | 짝 상대 (파일·상수) |
|---|---|---|
| reel-frame.css:2~11 | 릴스 프레임 스타일의 **유일한 원본** — px 금지·전부 cqw, 미리보기/실물이 자동 동일 | `brand/templates/storyboard.html` · `brand/templates/reel-frame.html` |
| reel-frame.css:31~35 | 자막은 `.cap` 1종뿐 — 변형 추가하려면 문서부터 | `docs/REEL-GRAMMAR.md` §5 (T11) |
| reel-frame.css:42~44 | 상단 스크림 최대 알파 .58(=148)은 게이트 판정선 아래라 요소로 안 세어짐 | `scripts/check-render.py:145` `ALPHA_ON=200` |
| reel-frame.css:65~68 | `--reel-cap-bg` 를 픽셀 게이트가 픽셀에서 찾는다 — 바꾸면 같이 바꿔야 | `scripts/check-render.py:103` `CAP_BG=(0x17,0x13,0x1F)` |
| reel-frame.css:70~71 | `--reel-ttl-bg` 동일 계약 (자막과 같은 잉크색·다른 형태) | `scripts/check-render.py:226` `TTL_BG` |
| reel-frame.css:114~120 | (이력 표기됨 · ADR-0049 가 갈음) 제목 6.0cqw ↔ 18자 상한 계약 | `scripts/check-storyboard.py:229` `TITLE_MAX=18` |
| reel-frame.css:127~129 | 줄당 자수는 글자 크기의 함수 — S20 이 줄별로 센다 | `scripts/check-storyboard.py:1157~` S20 · `TITLE_LEAD_MAX`/`TITLE_MAIN_MAX(:218)` |
| reel-frame.css:144~153 | 띠 표준 399px — «TTL_BAND_BOTTOM=399·줄당 자수와 계약 관계» | `scripts/check-render.py:213` `TTL_BAND_BOTTOM=399` — 🔴 현행 기본과 어긋남, 발견 #6 |
| reel-frame.css:154~166 | `meta.ttlBand` 편 손잡이 · 상한 23.7cqw(=481px)는 그림 «상단 25% 빈 배경» 계약 | `scripts/check-render.py:217~225` `ttl_band_bottom()` · `scripts/scene-prompt.py` 정수리 지시 |
| reel-frame.css:171~174 | `.lead/.main` nowrap 없으면 fitTitle 축소가 안 걸린다 | `brand/reel-frame.js` `fitTitle` (ADR-0129 §7) |
| reel-frame.css:192~195 | 제목 속 따옴표만 본문 폰트(.qg)로 — S68 실측의 해소 장치 | `scripts/check-storyboard.py` S68 · ADR-0129 §7 |
| reel-frame.css:203~215 | 자막 bottom 28% — CAP_BOTTOM·CAP_TOP_MIN 과 계약, 한쪽만 고치면 멀쩡한 프레임이 막힘 | `scripts/check-render.py:114,143` `CAP_BOTTOM=1547`·`CAP_TOP_MIN=1288` |
| reel-frame.css:224~231 | T11 v2·v3 자막 크기 개정 시 픽셀 상수 동시 갱신 이력 | `scripts/check-render.py:123,131` `CAP_H1`·`CAP_H_MAX` |
| reel-frame.css:248~250 | 연기/선생님 자막을 `:not(.rc)` 로 가르고 게이트도 둘을 가른다 | `scripts/check-render.py:121,144` `CAP_BOTTOM_RC=1611`·`CAP_TOP_MIN_RC` (ADR-0129 §10) |
| reel-frame.css:275~277 | 리스트 판은 제목~자막 사이 창 안 — F3 일 때만 3번째 덩어리 허용 | `scripts/check-render.py:237~238` `LST_Y=(740,1265)`·`LST_X=(86,940)` |
| reel-frame.css:290 | 6항목이면 자막과 16px — 상한 5로 내림 | `scripts/check-storyboard.py:425` `LIST_MAX=5` |
| reel-frame.css:293 | 판 알파는 ALPHA_ON 위라 요소로 센다 (⚪ 주석은 .82, 코드 기본은 :315 `--board-a,.80` — 발견 #17) | `scripts/check-render.py:145,233` |
| reel-frame.css:339~342 | 커버 제목 잉크는 그리드 크롭 안 — R11-8 이 픽셀 검사. 옛 «가운데 1:1» 표기를 원장 값으로 정정한 이력 | `scripts/check-render.py:317` `COVER_SAFE_Y=(420,1500)` · `docs/EXTERNAL-FACTS.md:42` |
| reel-frame.css:344~350 | `meta.coverTitle` 은 **글자수 계약이 없다** — 픽셀 게이트가 유일 방어 | `scripts/check-render.py` `cover_faults()` R11-8·R11-14 |
| reel-frame.css:386~389 | 커버 전면 스크림 기본 .38 — «ADR-0115 (템플릿 기본과 계약)» | `brand/templates/reel-frame.html:396` `0.38` · ADR-0115 정정(2026-08-28) — 🟡 위 두 줄 주석은 «기본 0», 발견 #11 |
| reel-frame.css:393~394 | `.covttl::after` 스크림 층 — 옛 `.frame.v` 에만 있던 병의 수리 자리 | ADR-0115 Consequences 정정 절 |
| reel-frame.css:559~563 | 연구 배지 오프셋은 자막 규격의 함수 — 자막 바꾸면 같이 본다 | `scripts/check-render.py` R11-3 (밴드 검사) |
| reel-frame.css:609~620 | 연구 컷 넷(띠·자막·카드·선생님)은 서로 물려 있다 — 픽셀로 재계산하라 | `scripts/check-render.py` R11-5 · CAP_BOTTOM_RC |
| reel-frame.css:632~635 | `.rc.peek .rcard` 블러는 **죽은 규칙** — 옛 편 재렌더 호환으로만 잔존 | `brand/templates/reel-frame.html` (peek 에 .rcard 미주입) |
| reel-frame.css:761~771, 804~813 | 입 오려내기 좌표는 흉상 에셋별(2D/3D)로 다르다 — 틀리면 «조용한 실패» | `brand/assets/character/teacher-bust-*` · ADR-0064 |
| reel-frame.css:823~829 | 티저 자리 — 자막 밴드 겹침을 R11-7 이 본다 | `scripts/check-render.py` R11-7 · ADR-0048 §3 |
| reel-frame.css:852~876 | 커버 제목 7.6/15.2cqw — 폭 상한 994px 실측 파생 · 편 배율 손잡이 3종 | ADR-0099 정본 · `brand/templates/reel-frame.html` coverTitleScale/LeadInk/LeadScale |
| reel-frame.css:886~896 | `--cover-ttl-veil` 기본 .52 — 편 단위로 끌 수 있음 | `brand/templates/reel-frame.html` `coverTitleVeil` (ADR-0099 §2) |

### brand/tokens.css

| CSS 파일:줄 | 계약 내용 한 줄 | 짝 상대 (파일·상수) |
|---|---|---|
| tokens.css:1~3 | 색·폰트는 제품 디자인 시스템 상속 — 임의 변경 금지·동기화 책임 | `../wonder-words-ai/src/index.css` · `tailwind.config.ts` (레포 밖 계약) |
| tokens.css:5~19 | 서체는 레포 안 파일 — 원격 참조 0건·파일 실재를 기계가 본다 | `scripts/check-fonts.py` F1 · ADR-0089 |
| tokens.css:44~48 | `--bg-mint` 폐기 사유와 대체(butter) — 죽은 토큰은 기계가 막음 | `scripts/check-slides.py:1433` 규칙 32 · `docs/DESIGN-STANDARD.md` §1-2·§5-2 |
| tokens.css:67~69 | `--fs-hook 92px` 폐기 예정 — «참조처 확인 전엔 값 유지» | `brand/templates/cardnews.html` `.slide.hook .hl`(72px) — ⚪ 참조 0건 실측, 발견 #18 |
| tokens.css:77~82 | 4:5 캔버스·safe-x 34px 산식 (1350×3/4 크롭) | `docs/DESIGN-STANDARD.md` §1-2 캔버스 행 · `docs/BRAND.md` §3 |

**통폐합 재료 판정:** 위 지도에서 짝이 «코드 상수»인 줄(대부분)은 CSS 주석이 맞는 자리다 — 문서로 옮기면 두 곳이 된다. 반면 **reel-frame.css:48~54(카드뉴스/릴스 팔레트 분리 원칙)·:31~35(자막 1종 원칙)·:19~29(제목·착지 카드가 생긴 사유)** 는 순수 설계 산문이라, 릴스 디자인 문서가 서는 날 그쪽이 원본이 되고 CSS 는 포인터만 남기는 게 맞다.

## 3. 발견 표

| # | 심각도 | 어디 | 상대 | 처분 제안 |
|---|---|---|---|---|
| 1 | 🔴 | `docs/CTA-VARIANTS.md:13` 「고정 (4종 공통 · **변경 금지**) … 제품 줄 `아이가 직접 만드는 동화책, 곧 나와요.`」 | ADR-0088 「전: 아이가 직접 만드는 동화책, 곧 나와요. / 후: **동화를 읽는 아이에서 동화를 만드는 아이로, 곧 나와요.**」 + `scripts/check-storyboard.py:654` `SOFT_HISTORY`(2026-08-26 전환) | 문서 상단에 갈음 표기(«soft 는 ADR-0088 이력이 정본») 또는 동결 보관. «변경 금지» 낱말이 ADR 을 이기는 것처럼 읽히는 게 핵심 위험 |
| 2 | 🔴 | `docs/CTA-VARIANTS.md:23~26` V1~V4 전부 「[[매일 밤 한 장]]」 + `:32` 「"매일 밤 한 장"은 통째로 넣는다 … 줄이면 계정 정체성이 깨진다」 | ADR-0116 D5 「«매일 밤 한 장» → «매일 밤 한 편»」 · 후계 `docs/REEL-CTA-VARIANTS.md:71~74` 는 이미 «한 편», `:101` 「여기에 "한 장"을 쓰지 않는다」 | 카드뉴스 재개 전까지 동결 보관 + 머리에 «릴스는 REEL-CTA-VARIANTS 가 정본» 한 줄. 재개 시 PROMISE_HISTORY 와 정합 필요 |
| 3 | 🔴 | `docs/BRAND.md:47` 「카드뉴스는 **6장이 기본**이다(5~8장 허용)」 | `docs/DESIGN-STANDARD.md:19` 「**8장 기본**(7~9장 허용). 6장은 반전·근거·실천을 담기에 짧다」 | BRAND §4 슬라이드 구성 절 삭제, DESIGN-STANDARD §1 로 단일화 (DESIGN-STANDARD 쪽이 후행 확정 + 기계 배선) |
| 4 | 🔴 | `docs/BRAND.md:75~76` 「후킹 장 = **풀블리드**(가장자리까지, 16:11) … 로고는 이미지 위에 얹히므로 **알약 배경**을 깔아」 | `docs/DESIGN-STANDARD.md:188` 「~~풀블리드 + 스크림~~은 … 폐기」(2026-08-15) + `:25` 훅 5안 로테이션 + `:110` 「첫 장(훅)과 마지막 장(CTA)에는 (브랜드마크를) 넣지 않는다」 | BRAND §4-0 비율 규격 절 삭제 — 훅 1장에 로고를 얹으라는 서술은 현행 규칙과 정반대 |
| 5 | 🔴 | `docs/CALENDAR.md:5` 「`daily-run.sh`와 CTA가 이 표를 읽는다. 여기가 "다음 편"의 진실이다」 · `:8` 「카드뉴스 ↔ 릴스 격일. 매일 하나」 | 실측 `grep -rln CALENDAR scripts/` = **0건** · ADR-0115 D4 「발행 리듬 = **매일 밤, 당분간 2~3편/일**」 · ADR-0116:20 「카드뉴스 중단」 · 표 최종행 2026-08-07 vs `output/drafts/` 22편 | **폐기(보관 이동)** — 배선 주장부터 거짓이라 «진실» 선언이 위험. 발행 리듬 권위는 ADR-0115 D4 로 포인터만 |
| 6 | 🔴 | `brand/reel-frame.css:163~166` 「기본값을 23.7 로 올렸다」(=띠 481px) ↔ `:153` 「`check-render.py` TTL_BAND_BOTTOM=399 … 계약 관계」 | `scripts/check-render.py:200~213` 스스로 기록: 「이 상수와 템플릿 주석을 안 고쳤다 … R11-13 이 띠를 **82px 짧게** 본다 — 게이트가 느슨한 쪽으로 틀렸다」 + `brand/templates/reel-frame.html:461` 기본 `16.1` | 미결 계약 드리프트 — check-render.py 가 제시한 3길(ⓐ상수 481 ⓑ481+정수리 28.2% ⓒCSS 16.1 환원) 중 택1을 레인 주인 결정으로 올려라. 통폐합 문서에 «미결» 등재 |
| 7 | 🟡 | `docs/DESIGN-STANDARD.md:180~186` 연속 인용문 둘: 「이 절은 이제 **H1·H2 두 안**의 규격이다. 나머지 **셋**은 …」 vs 바로 아래 「이 절은 이제 **H1 한 안**의 규격이다. 나머지 **넷**은 …」 | `docs/superpowers/specs/2026-08-19-hook-layout-rotation-design.md:64~67` 「H1 의 실측 3계명은 그대로 유효하다 … **H2 는 같은 규칙을 상하 반전해 적용한다**」 | 편집 사고(교체 대신 병기). 스펙 §4 기준 «H1·H2 두 안» 쪽이 맞으니 아래 인용문 삭제 |
| 8 | 🟡 | `docs/DESIGN-STANDARD.md:227` 「~~크레용 파스텔~~ → 제품 마스코트와 같은 플랫 카툰(**굵은 갈색 아웃라인**, 셀 셰이딩)」(2026-08-02 절) · `docs/BRAND.md:62` 「플랫 카툰 — … **굵은 갈색 아웃라인**」 | ADR-0118 「«플랫» = **소프트 플랫 v2 — 검정 외곽선 없음**·톤온톤 경계」 + 옛 외곽선 플랫(`2d`)은 「재고 재생성 전용·룰렛 제외」 · DESIGN-STANDARD 자기 사전(`:242~259`)과도 불일치 | §6 2026-08-02 절을 «고정 캐스팅 원칙»만 남기고 화풍 서술은 사전 표로 위임. BRAND §4-0 은 #4 처분에 흡수 |
| 9 | 🟡 | `docs/BRAND.md:32~33` 「파스텔: lilac … **mint** 155 35% 68% … → **슬라이드 배경은 이 hue를 밝게 틴트**(93% L)」 | `brand/tokens.css:44` 「🔴 2026-08-16: --bg-mint … 폐기 (사용자 지시 — 초록 금지)」 · `docs/DESIGN-STANDARD.md:69~74` 「**mint 는 배경이 아니다** … 살아 있는 배경은 여섯뿐」 | BRAND §3 색 목록에서 mint 를 배경 후보에서 제외 표기 (또는 §3 전체를 tokens.css 포인터로 축소 — #3·#4 와 같은 수술) |
| 10 | 🟡 | `docs/SWIPE-FILE.md:126` 「**요약:** 채택 12 · 보류 2 · 기각 5」 | 같은 표 실측: 채택 **13**(T1~T7·T10~T13·T17·T18) · 보류 2(T8·T9) · 기각 4(R1~R4) + 부분 기각 1(R5) — T18(2026-08-23) 추가 후 요약 미갱신 | 요약 줄 재계산. 팩트 추측 금지 문서에서 자체 수치가 틀린 상태 |
| 11 | 🟡 | `brand/reel-frame.css:386~387` 「`meta.coverScrim` … — **기본은 0**(2026-08-27 세션 통일)」 · `:785` 「전면 스크림은 `coverScrim:0`(기본)으로 이미 껐다」 · `:885` 동일 | 바로 아래 코드 `:389` `var(--cover-scrim,rgba(23,19,31,.38))` + 「기본 .38 — ADR-0115」 · ADR-0115 정정(2026-08-28) 「**사용자 택1로 기본 = 0.38** (D1 의 0.30 을 갈음)」 | 주석 3곳을 .38 로 정정 — 코드와 한 몸인 주석이 옛 결정을 말하는 자리(다음 편집자가 0 으로 «복원»할 위험) |
| 12 | 🟡 | `docs/BRAND.md:96` 「이미지가 있는 장은 본문 2줄 이내 (… 3줄이면 **페이지 번호와 겹친다**)」 | `docs/DESIGN-STANDARD.md:102` 「**페이지 번호는 쓰지 않는다**(2026-08-06 …)」 | 근거 절만 수정(«페이지 번호» 삭제) — 2줄 상한 자체는 유효 |
| 13 | 🟡 | `brand/reel-frame.css:780~798` `.frame.covfree .ttl` 블록(그라디언트 **하드코드 .52**) ↔ `:886~901` 같은 선택자 재정의(`var(--cover-ttl-veil,.52)`) | 같은 파일 안 중복 — 뒤 블록이 이겨서 동작은 var 판. 앞 블록(:780~798)은 죽은 권위(«유일한 원본» 선언 :2 위반) | 앞 블록 삭제 (동작 무변). `coverTitleVeil` 손잡이가 앞 블록만 보고 «안 먹힌다»로 오판될 자리 |
| 14 | 🟡 | `docs/SWIPE-FILE.md:120~124` T13·T17·T18 이 본 표에서 **빈 줄로 끊긴 별도 표 3조각** | 같은 문서 :101~119 본 표 (마크다운 렌더 시 헤더 없는 조각은 표로 안 붙는다) | 한 표로 병합 — «이 표가 유일한 권위» 문서에서 조각난 줄은 기계·사람 모두 놓친다 |
| 15 | 🟡 | `docs/SWIPE-FILE.md:51` 성과 로그 「`output/drafts/화난마음-이야기`」 · `:61,66` 제작 로그 「`output/drafts/2026-08-06-거짓말이아니라이야기`」·「`…밤이무서운아이`」 · 제작 로그 최종 2026-08-06 | 실측: 해당 경로 전부 부재(실물 `output/_archive/2026-08-01-화난마음-이야기` 등) · 이후 `output/drafts/` 22편 무기록 | 경로 정정 + 로그 절을 «`data/log.jsonl` 이 원장, 여긴 요약» 포인터로 전환 검토 |
| 16 | 🟡 | ADR-0099 Context 「커버 규격 … **스크림 0** · 판 없음」(정본 서술) | ADR-0115 D1→정정 「기본 = **0.38**」 — 0115 frontmatter `supersedes: 0114` 뿐, 0099 에 `superseded-by` 미표기 | ADR-0099 에 «스크림 값은 ADR-0115 가 갈음» 한 줄 추가 (커버 정본을 0099 로 찾아간 독자가 0 을 정본으로 읽는다 — 발견 #11 주석들이 그 증거) |
| 17 | ⚪ | `brand/reel-frame.css:293` 「알파 **.82** 는 ALPHA_ON(200) 위」 ↔ `:315` 코드 기본 `--board-a,**.80**` | `scripts/check-render.py:233` 「판은 알파 **.82(=209)**」 — 양쪽 주석 모두 .80(=204) 갱신 누락 (204>200 이라 동작은 유효) | 주석 두 곳 .80 으로 — 경계값(200)과의 여유가 5 뿐이라 다음 인하 때 조용히 깨질 자리 |
| 18 | ⚪ | `brand/tokens.css:67~69` 「`--fs-hook` 92px … 다른 참조처가 있을 수 있어 **확인 전엔** 값을 바꾸지 않는다」 | 실측 `grep -rn fs-hook brand/ scripts/ docs/` = tokens.css 외 **0건** | «확인» 완료 — 토큰 삭제 가능 (통폐합 때 처리) |
| 19 | ⚪ | `brand/tokens.css:47` 「배경 **5종**은 서로 구별돼야」 (정의도 5종: cream·lilac·butter·peach·sky) | `docs/DESIGN-STANDARD.md:73` 「살아 있는 배경은 **여섯**뿐 — … `note`」 · `note` 실체는 `brand/templates/cardnews.html:124` `.bg-note` 에만 | tokens.css(«진실의 원천» :1)에 note 부재를 한 줄 표기하거나 토큰 승격 — 여섯째 배경이 원천 밖에 산다 |
| 20 | ⚪ | `docs/DESIGN-STANDARD.md:160` 「고친 것 … `brand/reel-frame.css:35` `--reel-accent` → `var(--accent)`」 | 실제 위치 `brand/reel-frame.css:61` (파일 성장으로 줄 이동) | 줄 번호 삭제·앵커(변수명)만 남기기 — 줄 번호 인용은 반감기가 짧다 |
| 21 | ⚪ | `brand/reel-frame.css:N` fallback `var(--cover-ttl-top,**44%**)` | ADR-0099 §2 「기본값(**63%** …)은 정본 편의 실측값」 · `brand/templates/reel-frame.html:455` 템플릿이 항상 63 주입(`m.coverTitleTop === undefined ? 63 : …`) — CSS fallback 은 도달 불능 | fallback 을 63% 로 맞추거나 «템플릿이 항상 주입» 주석 — 지금은 두 «기본»이 다른 값 |
| 22 | ⚪ | `docs/CTA-VARIANTS.md:51~52` 「**판정선**: 2바퀴(8편) 뒤 팔로우/도달 최고안 승격 … 차이 20% 안이면 "차이 없음"」 | `CLAUDE.md` 지식 배선 표 「합격선·표본·만료의 **유일한 권위** = `docs/SCORECARD.md`」 | 문서 동결(#1·#2) 시 판정선도 SCORECARD 로 이관 표기 — 합격선이 두 집에 사는 셈 |

## 4. 요약

1. **BRAND.md §3·§4 가 이 클러스터 모순의 최다 발원지다** — 6장/8장·풀블리드·mint·페이지 번호 4건 전부 BRAND 쪽이 낡았고, DESIGN-STANDARD 로의 흡수(보이스·앵글만 잔류)가 가장 싼 수술이다.
2. **CTA-VARIANTS 와 CALENDAR 는 ADR(0088·0115·0116)이 이미 갈아치운 값을 «고정·진실»로 선언한 채 동결돼 있다** — 삭제가 아니라 «후계 표기 + 보관»이 처분이고, CALENDAR 의 배선 주장(daily-run.sh)은 실측 거짓이다.
3. **CSS 는 계약 지도의 실질 원장이며 대체로 정확하다** — 진짜 🔴 는 띠 계약 드리프트(23.7cqw=481px vs TTL_BAND_BOTTOM=399, 결정 대기) 하나이고, 나머지는 코드와 어긋난 주석 3곳(coverScrim «기본 0»)과 covfree 중복 블록 정도다.
