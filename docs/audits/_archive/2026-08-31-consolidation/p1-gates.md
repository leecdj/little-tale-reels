# P1 — 게이트(검사기) 감사 (2026-08-31 통합 감사)

> 방법: 읽기 전용 코드 감사. 실행은 `python3 scripts/check-harness.py` 1회만
> (전 계약 ✅, C5 경고 5건 — §3 이 그 처분이다). 렌더·게이트 실행 없음, 값 대조만.
> 인용 없는 판정은 무효 규칙을 따라 전 판정에 `파일:줄` 을 단다.

---

## 1. 검사기 지도

검사기 = **24개** (check-* 22 + ship-check.sh + gate-clips.sh) + 상수 가드 1 (`check-constants.test.sh` — 이름은 .test.sh 지만 대상은 코드가 아니라 상수 사본이라 사실상 검사기다, check-constants.test.sh:2-22).

| 검사기 | 무엇을 막나 (한 줄) | 규칙 ID | 권위 문서 (검사기 주석 근거) | 짝 테스트 |
|---|---|---|---|---|
| check-adr-citations.py | 커밋·주석의 `(ADR-XXXX)` 가 없는 번호이거나 내용 없는 문서를 가리키는 것 (check-adr-citations.py:2-27) | ⓐ없는 번호(하드) ⓑ낱말 0(경고) ⓒ일부(경고) ⓓ시점(표시) | CLAUDE.md 지식 배선 «결정의 유일한 권위 = docs/decisions/» (check-adr-citations.py:6-7) | ✅ check-adr-citations.test.sh |
| check-brand.sh | 시각 워드마크가 한글로 갈리거나 커버·보드에서 사라지는 것 (check-brand.sh:2-8) | ①한글 마크 ②커버 마크 실재 ③보드 동일 마크 | ADR-0030 (check-brand.sh:2) | ❌ |
| check-cardnews-reel.py | 카드뉴스→릴스 첫 컷이 그리드 크롭에 잘리고 진행 바가 어긋나는 것 (check-cardnews-reel.py:2-13) | G1~G6 | G1·G2·G5 = ADR-0075 (0075:65·95) · G3·G4 = ADR-0075 §1·계약 절 (0075:46·113) · G6 = 실측 2026-08-26 만 (check-cardnews-reel.py:310-315, 문서 0건 — §4) | ❌ (C5 ①) |
| check-cast.py | 배우 얼굴 일관성 육안 판정을 «안 하고 지나가는 것» — 자동 판정 없음, `.cast.accept` 강제 (check-cast.py:36-44) | (규칙 ID 없음 — 수용 파일 계약) | 사용자 판정 2026-08-26 인용만 (check-cast.py:5-8), ADR·docs 0건 — §4 | ❌ |
| check-clip-motion.py | 컷이 클립의 «죽은 구간»(정지) 위에 앉는 것 (check-clip-motion.py:2-27) | DEAD=1.2 · MAX_RUN=0.40 · HEAD_RUN=0.20 문턱 | 실측 2026-08-27 주석만 (check-clip-motion.py:45-55; ADR-0135 인용은 클립 «이름» 소관, :12-13) — §4 | ❌ |
| check-comment.py | 캡션·첫 댓글이 규격(고백 골격·해요체·성역·해시태그) 밖인 것 (check-comment.py:2-15) | A1~A9 · B2~B7 · G1·G2·G5 (19개) | docs/CAPTION-COMMENT.md 의 기계 구현 (check-comment.py:2) + ADR-0038·0074·0087·0093·0144 등 | ✅ check-comment.test.sh (단 B2·B3·B5·B7 미측정 — C5 ③) |
| check-css.py | CSS 주석 짝 붕괴로 뒤 규칙이 조용히 삼켜지는 것 (check-css.py:4-18) | (단일 규칙 · ID 없음) | 실측 사고 2026-08-17 주석만 — 문서 0건 (§4) | ❌ |
| check-deleted.py | «지우라고 한 판»이 마스터 mp4 프레임에 살아 있는 것 (check-deleted.py:2-17) | 판별 창 대조 (ID 없음) | ADR-0100 (check-deleted.py:4) | ✅ check-deleted.test.sh (ffmpeg 픽스처, check-deleted.test.sh:4-6) |
| check-fonts.py | 한 편 안에서 서체가 오가는 것 — 원격 폰트 잔재 + 획 두께 (check-fonts.py:2-25) | F1(정적) F2(산출물) | ADR-0089 (레포 내 폰트) · ADR-0129 | ✅ check-fonts.test.sh |
| check-harness.py | 하네스 자체의 «조용한 틀림» — 파일/목록/이름/규칙/합성 계약 (check-harness.py:16-22) | C1~C6 | CLAUDE.md §9 가 헌장 (check-harness.py:4-14) | ✅ check-harness.test.sh (행위 단위 — C5 ④는 측정 방식 문제, §3) |
| check-keys.sh | R2·Buffer 자격증명이 «업로드만 되고 발행이 조용히 실패»하는 상태 (check-keys.sh:2-12) | ①~④ | ADR-0025 · docs/EXTERNAL-FACTS.md (check-keys.sh:2·11) | ❌ |
| check-layer2.py | 컷별 육안 검수(층 2)를 «판단한 척»으로 건너뛰는 것 (check-layer2.py:2-22) | 표 6열 완결성 + 무내용 근거 | make-reel 「삽질 방지 규칙 ①」 (check-layer2.py:5) — 스킬 문서 소유 | ❌ |
| check-poster.py | 한 장짜리 top5 포스터의 규격 위반 (check-poster.py:2-11) | P1~P6 + 절대룰1·2, 규칙11·12·18·19·29·30 | ADR-0009·0014·0031·CTA-VARIANTS (check-poster.py:15-33) — 단 **경로 자체가 죽었다** (ADR-0116:46, §3-②) | ❌ (C5 ②) |
| check-prompts.py | 굽기 전 프롬프트↔대본 모순 (자기모순 CAST·의상·없는 배우) (check-prompts.py:2-21) | P1~P6·P8 | ADR-0082 · ADR-0145 (check-prompts.py 인용) | ✅ check-prompts.test.sh |
| check-render.py | 렌더 PNG 가 규격 밖인 것 — 텍스트 게이트가 못 보는 픽셀 층 (check-render.py:2-6) | R1·R1-2·R2·R2-2·R3~R7 · R11-1~15 (약 24개) | REEL-GRAMMAR §5 (check-render.py:84) · ADR-0007·0034·0043·0049·0058·0129 등 · EXTERNAL-FACTS | ✅ check-render.test.sh |
| check-scene-subtitle.py | 장면 자막이 «실제로» 안 읽히는 것 — 대비·자리·연속·계약 (check-scene-subtitle.py:2-14) | S1~S4 (자체 번호 공간) | ADR-0105 (check-harness CONTRACTS 의 사고 기록, check-harness.py:69-73) | ✅ check-scene-subtitle.test.sh |
| check-scene-sync.py | 자막만 바뀌고 그림은 옛 대사 기준인 컷 (check-scene-sync.py:2-16) | P7 (경고 전용 · exit 0) | make-reel/SKILL.md §대사가 바뀌면 그림도 같이 본다 (check-scene-sync.py:10) — 스킬 문서 소유 | ✅ check-scene-sync.test.sh |
| check-scene.py | 생성 그림의 «화면 분할» 명백 결함 (check-scene.py:2-24) | SEAM=38.9 단일 문턱 | 실측 문턱 2026-08-18 주석만 — 문서 0건 (§4) | ❌ |
| check-slides.py | 카드뉴스 slides.json 텍스트 규격 위반 (절대룰·레시피·훅 계약·표정) (check-slides.py:2-9) | 규칙 1~40 계열 + A1~A9 (27개 측정) | RECIPES · HOOKS.md §4 · DESIGN-STANDARD · ADR-0022·0035·0066·0074 등 | ✅ check-slides.test.sh |
| check-storyboard.py | 릴스 대본이 문법 v2 계약 밖인 것 (check-storyboard.py:2-4) | S1~S71 (68개) | **REEL-GRAMMAR.md 가 권위 — 어긋나면 문서가 맞다** (check-storyboard.py:4-5) + ADR 42종 · SUBSTANCE · REEL-SITCOM | ✅ check-storyboard.test.sh (단 8규칙 미측정 — C5 ⑤) |
| check-style-pair.py | 시작·끝 프레임 화풍·의상이 갈려 클립이 모핑되는 것 (check-style-pair.py:2-9) | (컷별 판정 · ID 없음) | ADR-0129 (check-style-pair.py:2) · ADR-0120 대비 | ❌ |
| check-voice-align.py | 자막↔음성이 «내용»으로 안 맞는 것 — STT 되받기 (check-voice-align.py:2-10) | FAIL=0.60 · WARN=0.80 | ADR-0039 (check-voice-align.py:5) · ADR-0137 (수사 표) | ✅ check-voice-align.test.sh |
| ship-check.sh | 「A 를 고쳤는데 파생 B 가 옛것」인 채 내보내는 것 (ship-check.sh:5-17) | 단계 19개: ①·①-2~①-6·②·②-2·②-3·③·③-1~③-5·④·⑤·⑥·⑦ (ship-check.sh:51-728) | ADR-0030·0032·0039·0076·0089·0100·0132·0144 (각 step 표기) | ❌ (자체 짝 시험 없음 — 하위 검사기 시험이 간접 커버) |
| gate-clips.sh | 클립(유료) 태우기 전 6관문을 건너뛰는 것 (gate-clips.sh:2-13) | 단계 1~6 (계약·원고 심판·렌더·픽셀·층2·그림 짝) (gate-clips.sh:52-75) | ADR-0129 (step 6) · 삽질 방지 순서 규칙 | ❌ |
| check-constants.test.sh | «같은 값의 사본»이 한쪽만 낡는 것 + CSS 핀 (check-constants.test.sh:2-21·174-187) | SPECS 1행 + 가드 6절 + CSSPINS 7핀 | ADR-0032·0136·0138 (check-constants.test.sh:68-95·138-158) | (자기 자신이 시험 형식) |

**번호 공간 충돌 (지도의 함정):** 같은 ID 가 다른 검사기에서 다른 규칙이다 —
`G5` 는 check-comment.py:73(투표 골격 금지) ↔ check-cardnews-reel.py:302(릴스 UI) ↔ docs/CAPTION-COMMENT.md:508 의 G6(합니다체) 와도 무관.
`S1~S4` 는 check-scene-subtitle.py:9-12 ↔ check-storyboard.py 의 S1~S4.
`P1~P6` 은 check-prompts.py ↔ check-poster.py. check-harness C5 가 「다른 .test.sh 에 같은 번호가 있어도 그건 이 검사기를 재는 게 아니다」로 이미 방어한다(실행 출력 확인).

---

## 2. 상수 계약쌍 대조표

«계약 관계» 주석 전수 grep 결과(check-render.py:85·165·184·195·216·226 · check-storyboard.py:41·56·103·175·190·216 · ship-check.sh:196·305 · brand/reel-frame.css:66·71·120·153·214 · check-constants.test.sh:174)를 값으로 대조했다. 렌더 실행 없이 확인 가능한 것만 판정.

### A. CSS/템플릿 ↔ 검사기 상수

| # | 검사기 쪽 | 템플릿 쪽 | 판정 |
|---|---|---|---|
| 1 | check-storyboard.py:64 `CAP_WIDTH_MAX=27.0` (ADR-0061 §3 두 줄 개방) | reel-frame.css:233 `.cap{font-size:7.4cqw}` | ✅ 일치 — 핀이 7.4cqw 고정 (check-constants.test.sh:208) |
| 2 | check-render.py:123 `CAP_H1=91`·:135 `CAP_H_MAX=145` | 같은 `.cap` 7.4cqw + 형광펜 (reel-frame.css:255-263) | ✅ 실측쌍 (안가면안돼 16장 실측, check-render.py:111-112) — 핀 커버 |
| 3 | check-render.py:114 `CAP_BOTTOM=1547` | reel-frame.css:255 `.frame.s:not(.rc) .cap{bottom:19%}` | ✅ 일치 (1920×81%=1555 이론 · 1547 실측, check-render.py:111) |
| 4 | check-render.py:121 `CAP_BOTTOM_RC=1611`·:124 `CAP_H1_RC=75`·:144 `CAP_TOP_MIN_RC=1104` | reel-frame.css:621 `.frame.rc .cap{bottom:15%}` | ✅ 일치 (1363+250≈1613 산수 확인, check-render.py:115-121) — 핀 :213 |
| 5 | check-render.py:213 `TTL_BAND_BOTTOM=399` | reel-frame.css:166 `padding:var(--ttl-pad,23.7cqw)…` | 🔴 **불일치 (알려진 빚)** — 산식(×10.8+225, check-render.py:220-229)으로 23.7cqw = **481px** 인데 상수는 399(=16.1cqw 시절). 커밋 02cb295 가 CSS 기본값만 올렸다. 영향: `meta.ttlBand` 없는 편(실측 9/12)에서 R11-13 이 띠를 82px 짧게 봐 **느슨한 쪽으로 틀린다**. 사용자 보류·선택지 ⓐⓑⓒ 기록 (check-render.py:203-219 · check-constants.test.sh:202-206). 낡은 주석 동반: brand/templates/reel-frame.html:55 「기본 16.1cqw = 399px」 |
| 6 | check-render.py:229-232 `ttl_band_bottom()` 산식 ×10.8+225 | reel-frame.css:158-160 «잉크위 = 띠높이 − 225px» (세 점 실측 399→181·480→255·700→475) | ✅ 산식 일치 — meta.ttlBand 를 적은 편은 정확하다 |
| 7 | check-render.py:103 `CAP_BG`·:226 `TTL_BG` = (0x17,0x13,0x1F) | reel-frame.css:68 `--reel-cap-bg:#17131F`·:72 `--reel-ttl-bg:#17131F` | ✅ 일치 (계약 명시: reel-frame.css:66·71) |
| 8 | check-render.py:158 `TTL_Y=(0,560)`·:171 `TTL_Y2_MAX` | reel-frame.css:175 `.lead{5.5cqw}`·:179 `.main{11.05cqw}` | ✅ 상한 방향 안전 (산수 477+여유, check-render.py:163-165) — 핀 :210·211 |
| 9 | check-render.py:104 `CAP_X=(86,993)` | reel-frame.css:223 `.cap{max-width:84%}` | ✅ 일치 (1080×84%=907 중앙 → x86.5~993.5) |
| 10 | check-render.py:237 `LST_Y=(740,1265)`·:238 `LST_X=(86,940)` | reel-frame.css:304 `.lst{top:40%;width:72%}` | ✅ 일치 (실측 y768~1244, check-render.py:230) — 핀 :214 |
| 11 | check-render.py:251 `RC_Y=(362,1560)` | reel-frame.css:625 `.frame.rc .rcard{top:27.5%}` | 🔺 **느슨(안전 방향)** — 하한 362 는 옛 19.5%(y374) 기준 (check-render.py:239-240)이고 CSS 는 2026-08-24 에 27.5%(y528)로 내려갔다 (reel-frame.css:622-624). 하한이라 통과 방향으로만 느슨 · 위반은 아님. 상한은 좌표 대신 자막 윗변을 직접 잰다 (check-render.py:245-250·1105) — 핀 :212 가 이동을 지킨다 |
| 12 | check-storyboard.py:230-233 `TITLE_LEAD_MAX=16`·`TITLE_MAIN_MAX=10`·`TITLE_*_HARD=20`·:234 `TITLE_SOLO_MAX=8` | reel-frame.css:175·179·181 (`lead 5.5`·`main 11.05`·`only-child 11.5cqw`) + fitTitle 하한 (ADR-0129) | ✅ 일치 — 실측 보정 이력 명시 (check-storyboard.py:198-228) — 핀 :210·211 |
| 13 | check-render.py:192 `TTL_SAFE_TOP=108` | docs/EXTERNAL-FACTS (108 최소·200 권장) | ✅ 문서쌍 일치 (check-render.py:173-191 — 하루 108→240→108 왕복 이력 포함) |
| 14 | check-cardnews-reel.py:45 `REEL_UI_TOP/BOTTOM=200/320` · G1·G2 좌표 | EXTERNAL-FACTS 릴스 안전선 (check-cardnews-reel.py:43-44) · cardnews.html — **CSS 를 실시간으로 읽는다** (`css()`, check-cardnews-reel.py:57) | ✅ 사본 없음 설계 («상수를 베끼면 조용히 어긋난다», check-cardnews-reel.py:18-20) |
| 15 | check-scene-subtitle.py:100-108 S4 (계약 칸 좌표 ↔ CSS `at-*`) + 계약색 상수 :26-40 | brand/templates/cardnews.html (TPL 을 직접 읽어 대조, check-scene-subtitle.py:41-42) | ✅ 자기검증형 — S4 자체가 이 대조를 게이트로 만든다 |
| 16 | check-render.py:195 정수리 22%/24% 주석 | scene-prompt.py 정수리 창 | 🔺 #5 의 빚과 연동 — 481 로 올리면 정수리 24%(y460)가 띠 안 21px (check-render.py:212-218). 같은 결정으로만 풀린다 |

### B. 파이썬 ↔ 파이썬/셸 사본쌍

| # | 쌍 | 판정 |
|---|---|---|
| 17 | check-storyboard.py:278 `CLIP_SEC=5.04` ↔ fit-to-voice.py:69 `CLIP_SEC=5.04` | ✅ 일치 — check-constants SPECS 가 상시 감시 (check-constants.test.sh:37) |
| 18 | check-storyboard.py:359 `LAND_STILL=2.5` ↔ compose-reel-v2.sh:145 `landSec` 폴백 `2.5` | ✅ 일치 — 가드 상주 (check-constants.test.sh:96-105) |
| 19 | ship-check.sh:196 `MIN_SLOT=0.9` ↔ fit-to-voice.py:68 `MIN_SLOT=0.9` | ✅ 일치 (계약 명시: ship-check.sh:196) — 단 **이 쌍은 check-constants SPECS 에 없다** (:36-38 은 CLIP_SEC 뿐) → 추가 후보 |
| 20 | check-storyboard.py:117 `VOICE_SPEED=1.25` ↔ gen-voice-onetake.py:74 `SPEED` 기본 `1.25` | ✅ 일치 — 회귀표 원장은 speech-rate.py 하나 (check-storyboard.py:118-122 · ADR-0132) |
| 21 | gen-voice-onetake.py:417 `GAP=0.12` ↔ fit-to-voice.py:55 `GAP=0.12` | ✅ 일치 (ADR-0054 명시, gen-voice-onetake.py:417) |
| 22 | check-clip-motion.py:45 `DEAD=1.2` ↔ smooth-clip.py:37 `DEAD=1.2` | ✅ 일치 («두 도구가 갈리면 서로 고치려 든다», check-clip-motion.py:47) — SPECS 미등재 → 추가 후보 |
| 23 | check-storyboard.py:2040 `CAST` ↔ acting-direction.py:42 `CAST` (+scene-prompt.py 명단) | ✅ 일치 (둘 다 `("밀리","엄마","아빠","토리","오냐")`) — 가드 상주 (check-constants.test.sh:123-136) |
| 24 | check-poster.py:45 `SANCTUM`(옛 2블록) ↔ check-slides.py:86-91 `CAPTION_SANCTUARY`(ADR-0074 4블록) | 🔴 **불일치 — 의도된 방치**. 포스터 경로가 죽어서 «안 바꾼다»가 결정이다 (ADR-0116:46 「check-poster.py 의 옛 문구는 안 바꾼다 — 포스터 경로 자체가 죽었다」). 되살릴 때 함정 — §3-② 처분 참조 |

**집계: 계약쌍 24 — 일치 20 · 알려진 빚 1(#5) · 의도된 방치 1(#24) · 느슨-안전 2(#11·#16).**
파생 관찰: SPECS/CSSPINS 밖의 살아 있는 사본쌍이 둘(#19 MIN_SLOT · #22 DEAD) — check-constants.test.sh:36-38 의 SPECS 에 넣으면 0원으로 상시 감시가 된다.

---

## 3. check-harness C5 경고 5건 처분 제안

실행 확인: `python3 scripts/check-harness.py` 1회 — ⑤절에서 정확히 5건 🔺 (본문 그대로 인용 가능, 실행 출력 기준).

### ① check-cardnews-reel.py — 규칙 6개(G1~G6) 짝 시험 전무 → **시험 추가**
- 살아 있는 경로다: make-reel SKILL.md:1144 가 「③ 게이트 — 반드시」로 부른다. 탄생 사고도 실측이다 (Buffer 4편 중 2편 잘림, check-cardnews-reel.py:5-13).
- G1·G2·G3·G5·G6 은 순수 계산(CSS 읽기 + 기하 + JSON, check-cardnews-reel.py:280-330)이라 픽스처가 싸다. G4(mp4 프레임)는 check-deleted.test.sh:40-65 의 ffmpeg `testsrc2` 픽스처 선례를 그대로 쓰면 된다 — 의존성 하나(ffmpeg)로 끝난다 (check-deleted.test.sh:4-6 의 원칙).
- 특히 G6 은 «who:ink 누락 → 조용히 옛 자막» (check-cardnews-reel.py:311-315) — 사고 재현형 시험의 전형이다.

### ② check-poster.py — 규칙 6개(P1~P6) 짝 시험 전무 → **규칙 폐기(보관)**
- 경로가 죽었다는 게 이미 결정이다: ADR-0116:46 「check-poster.py 의 옛 문구는 안 바꾼다 — 포스터 경로 자체가 죽었다」. 호출자 전수 grep 0건 (스크립트·스킬·훅 어디에도 없다).
- 죽은 채 두면 실해가 있다: SANCTUM 이 ADR-0074 이전 문구라(§2 #24) 되살리는 날 **새 규격 캡션을 반려**한다. 「아무도 안 부르는 파일을 지키는 가드」(ship-check.sh:151-155 의 v1 교훈 · CLAUDE.md §8)의 정확한 재현이다.
- 제안: `scripts/_archive/` 로 보관 (ADR-0138 의 compose-reel.sh v1 선례, check-constants.test.sh:33-35). 되살릴 때는 캡션·첫 댓글 규칙을 자체 구현 대신 check-comment.py/`_caption_shape.py` 위임으로 재작성 (check-comment.py:22-27 의 «한 곳» 원칙). 보관하면 C5 경고도 소멸한다(레포 검사 대상에서 빠짐).

### ③ check-comment.py B2·B3·B5·B7 미측정 → **B5·B7 시험 추가 · B2·B3 수용**
- **B5 (시험 추가)**: 회귀 이력이 실재한다 — «인가요» 꼴을 CHOICE 가 못 받아 **사용자가 고친 정상 원고 4편을 반려**했다 (check-comment.py:66-70 ④). 정규식 한 줄이 네 갈래(①~④)를 감당하므로, 그 네 갈래 + 반려됐던 실문장을 픽스처로 고정할 가치가 크다.
- **B7 (시험 추가)**: 하드 실패 규칙이고(err, check-comment.py:425-429) 시대 분기(ADR-0014 시절 편 3~5개 vs ADR-0031 이후)까지 있어 조용히 틀리기 좋은 자리다. 텍스트 픽스처라 비용 ≈0.
- **B2·B3 (수용)**: 둘 다 경고 전용이고(warn, check-comment.py:381-385·405-410) 검사기 스스로 «못 재는 건 안 잰다 — 형태만 본다»를 선언한다 (check-comment.py:13-14, B2 주석 :44-47 「못 재는 건 막지 않는다」). 경고를 시험으로 고정하면 휴리스틱 개선(2026-08-20 어휘→형태 전환 같은)마다 시험을 다시 쓰는 비용이 생기는데, 틀려도 산출물이 막히지 않으므로 위험 대비 비용이 안 맞는다.

### ④ check-harness.py C3·C4·C5·C6 미측정 → **수용 (측정 방식의 그림자)**
- 넷 다 **행위 단위로는 이미 시험된다**: C3 = `git ls-files` 루프 검출 (check-harness.test.sh:57-66 「SWEEP True」), C4 = 정의 없는 `brTitle` 재현 (:103-124), C5 = stale_assertions/test_expectations 직접 호출 (:125-210), C6 = 합성기 둘 재현 (:240-267).
- C5 미측정으로 잡히는 이유는 시험이 **헬퍼 함수를 직접 불러** 단언 문구에 규칙 ID(C3~C6 리터럴)가 없어서다 — 검출기의 문구 매칭 규약(check-harness.py:769-771) 밖일 뿐 커버리지 구멍이 아니다.
- 수용하되 0원 개선 여지: 시험의 t() 라벨 또는 단언 패턴에 `C3`~`C6` 리터럴을 한 번씩 넣으면 경고 4건이 자연 소멸한다. 자기 자신에게 예외를 파는 것(스킵 목록)보다 이쪽이 낫다 — 예외는 «안전한 척하는 가드»의 씨앗이다 (CLAUDE.md §8).

### ⑤ check-storyboard.py 8규칙(S26-b·S27·S32·S33·S49·S66·S69·S70) 미측정 → **전부 시험 추가 (2단 우선순위)**
8개 전부 주인이 살아 있고(아래) 폐기 사유가 없다. storyboard 픽스처는 JSON 텍스트라 전부 0원이다 (이미 116건 단언이 같은 방식, check-harness 실행 출력).
- **1순위 — 사고 재현·예외 분기가 있는 4개:**
  - S26-b (check-storyboard.py:1552-1558 · SUBSTANCE.md:115 D3-a · F3-GOLDEN.md:131): 사용자 반려 「보드 Top3 랑 대사가 달라서」가 원사고 — 서수 떼기(`ORDINAL_RE`) 분기가 조용히 틀리기 좋다.
  - S33 (:1571-1578): 실사고 «라고 배려해요» 판이 그대로 픽스처가 된다.
  - S69 (:1810-1817 · ADR-0114): CAST_CUTOFF 소급 면제(:81-83) + `meta.waive.S69` 두 갈래 — 날짜 분기는 시험 없이는 항상 침묵 실패 후보다.
  - S70 (:1827-1830 · ADR-0116): STYLE_CUTOFF 분기 + CASTS 화이트리스트(:88) — S69 와 같은 형태.
- **2순위 — 순수 산술 4개:** S27 (:2123-2135 · ADR-0132 계획 폴백 + 여유 0.09), S32 (:2018-2022 · ADR-0018 ③ · voSec 면제), S49 (:1469-1471 · REEL-GRAMMAR §6 · resolved 한정), S66 (:1249-1254 · overLength 예외 분기).

---

## 4. 주인 없는 규칙 (검사기가 강제하는데 어느 문서·ADR 도 권위가 아닌 것)

판정 기준: 검사기 주석에 근거 표기(ADR·docs·스킬 문서)가 없고, docs/ 전수 grep 에도 그 규칙이 없는 것. 스킬 문서(SKILL.md)가 권위인 것은 주인 있음으로 세되 별도 표기.

| 규칙 | 어디 | 지금 근거 | 위험도 |
|---|---|---|---|
| **R11-13** (정수리 ↔ 제목 띠) | check-render.py:652-673 | 사용자 지시 인용 「띠가 내려온 만큼 얼굴이 잘릴 수 있으니」(2026-08-25) 뿐. docs/ 전수 grep **0건** (R11-9 는 REEL-GRAMMAR.md 에 있는데 R11-13 은 없다) | **높음** — §2 #5 의 빚(399↔481)이 정확히 이 규칙의 자다. 문서 주인이 없어서 «어느 값이 맞나»를 정할 권위가 코드 주석뿐이다 |
| **G6** (who:"ink" 강제) | check-cardnews-reel.py:309-315 | 실측 2026-08-26 주석만. ADR-0075 는 G1·G2·G5 만 명시 (0075:65·95) — CAPTION-COMMENT.md:508 의 G6 은 딴 규칙(합니다체)이라 오히려 충돌 | 중 — 9:16 트랙이 굳으면 ADR 승격 필요 |
| **check-cast.py 의 `.cast.accept` 강제** | check-cast.py:36-44 | 사용자 판정 2026-08-26 인용 + R11-9/13 수용 파일 «철학» 원용뿐, ADR 0건 | 중 — 자동 판정 두 방식(픽셀·모델)을 기각한 실측(:17-33)이 코드 주석에만 있다. 기각 근거야말로 ADR 감이다(재론 방지) |
| **check-clip-motion.py 문턱** (DEAD·MAX_RUN·HEAD_RUN) | check-clip-motion.py:45-55 | 실측 표(:9-16)와 사용자 발화 인용뿐. ADR-0135 인용(:12-13)은 클립 «이름» 소관 | 중 — smooth-clip.py 와 값 계약(:47)이 있는데 그 계약의 문서 주인이 없다 |
| **check-scene.py SEAM=38.9** | check-scene.py:44-61 | 실측 문턱(통과 12·반려 10 표본) + 알려진 오탐 2종이 전부 주석 | 낮음 — 오탐 0 설계·재보정 필요까지 주석이 자세하나, 「문턱을 낮추지 않는다」는 결정(:58)은 문서 승격 후보 |
| **check-css.py 주석 짝** | check-css.py:4-18 | 사고 2026-08-17 주석만 | 낮음 — 자명한 무결성 검사 |
| **check-render.py R1·R1-2·R3·R4** (치수·흰 띠·장수·이미지 실재) | check-render.py:437-452·417-435 | 사고 주석만 (2026-08-06 Chrome 에러 페이지 저장 등) | 낮음 — 자명한 무결성. 단 R1-2 (:444-452) 는 `.scene` margin 충돌이라는 특정 병의 재현이라, LESSONS 감이다 |
| (참고) check-layer2.py · check-scene-sync.py P7 | check-layer2.py:5 · check-scene-sync.py:10 | **스킬 문서**(make-reel SKILL.md)가 권위 — docs/·ADR 밖이지만 주인은 있다 | — |

**주인 없는 규칙 = 7건** (규칙/문턱 단위: R11-13 · G6 · cast.accept · clip-motion 문턱 · SEAM · css 짝 · R1계열-4종을 1건으로 묶음). 처분 우선순위는 R11-13 이 압도적이다 — §2 #5 의 보류된 빚을 푸는 결정(ⓐⓑⓒ, check-render.py:216-218)을 ADR 로 적는 순간 이 규칙의 주인 문제도 같이 풀린다.

---

## 요약 (3줄)

1. 검사기 24개 중 짝 시험 있는 것 12 — 없는 12 중 실위험은 check-cardnews-reel(살아 있는 경로·시험 0)과 check-poster(죽은 경로·낡은 SANCTUM 방치, ADR-0116:46)다.
2. 계약쌍 24개 대조 — 20 일치, 실불일치는 TTL_BAND_BOTTOM 399↔481 하나(사용자 보류 빚, check-render.py:203-219)이고, MIN_SLOT·DEAD 두 쌍이 상수 가드(SPECS) 미등재다.
3. 주인 없는 규칙 7건 — 최우선은 R11-13: 띠 빚의 당사자인데 docs 어디에도 없어, 빚 처분 ADR 하나가 두 문제를 같이 닫는다.
