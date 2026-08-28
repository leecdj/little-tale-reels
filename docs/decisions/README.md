# 결정 기록 (Decision Records)

> **성격:** 이 하네스의 되돌리기 어려운 결정들의 **불변 기록**. 결정은 여기서만 권위를 가진다
> ([PRINCIPLES](../PRINCIPLES.md) **P2·P5**).
> **작성법:** [`_template.md`](_template.md) 복사 → 다음 번호 부여. **한번 쓰면 수정하지 않는다.**
> 결정이 바뀌면 *새 ADR*이 옛 것을 `superseded-by`로 대체한다.

## 규칙

- ADR은 **진짜 되돌리기 어려운 결정만** 기록한다. **대부분의 작업은 ADR이 0개다** —
  카피 수정·색 조정·주제 선정·버그 수정처럼 되돌리기 쉬운 것은 ADR이 아니다.
- **판정 기준 한 줄:** *"6개월 뒤에 누군가 이걸 다시 하자고 제안할 것 같은가?"* → 예면 ADR.
- 번호는 **순차**(0001, 0002, …). 날짜가 아니라 번호로 — 대체 참조를 깔끔하게 유지하려고.
- 살아있는 결정(accepted, 대체 안 됨)은 아래 "살아있는 결정"에, 대체된 것은 "대체된 결정"으로 내린다.
- ADR의 `## Alternatives`에 적힌 기각 항목은 자동으로 **재론 금지** 대상이 된다 →
  요약은 [`../LESSONS.md`](../LESSONS.md) 반증·기각 원장.

### 원본과 다른 점 (우리식 변형)

원본(`wonder-words-ai/docs/decisions/README.md`)은 **"going-forward만 — 과거 결정을 소급해
ADR로 만들지 않는다"** 였다. 마케팅 하네스는 **소급을 한 번만 허용**했다(2026-08-04):

- 이유: 결정 24건이 `CLAUDE.md` 변경이력 표 한 칸씩에 압축돼 있었고, 커널을 가볍게 하려면
  (**P3**) 표를 동결해야 하는데, 살아있는 결정을 표와 함께 이력으로 내려버리면 권위가 사라진다.
- 범위: **재론 위험이 큰 8건만**(0001~0008). 나머지는 [`../history/CHANGELOG-2026-08.md`](../history/CHANGELOG-2026-08.md)에 이력으로 남는다.
- **이후로는 going-forward만.** 0009부터는 소급 없이 결정 시점에 쓴다.

---

## 살아있는 결정 (accepted · 주제별)

### brand
- [ADR-0001](0001-honorific-haeyo-only.md) — 모든 산출물 **해요체 하나**, 합니다체 금지. 한 문단 두 어투 금지
- [ADR-0011](0011-brand-tone-high-arousal.md) — 릴스 각성원은 안도가 아니라 **경이·놀람·웃음**. 착지는 그대로 안도, 불안 증폭 금지는 유지
- [ADR-0012](0012-benchmark-boundary.md) — **먹힌 구조는 이식, 산출물은 복제 금지**. 훅 유형·컷 순서·감정 곡선·문형 뼈대까지 O, 문장·이미지·클립 그대로는 X
- [ADR-0030](0030-wordmark-english-only.md) — **시각 워드마크는 영문 `Little Tale` 하나**(카드뉴스 알약 = 릴스 커버). 해시태그 `#리틀테일` 은 **한글 예외**(영문은 검색량 0) · CTA 문구는 미정 · `check-brand.sh` 가 기계로 강제

### funnel
- [ADR-0038](0038-first-comment-is-confession-not-ballot.md) — **첫 댓글은 투표용지가 아니라 «고백»이다**. 7층 서사(장면·안 되는 것·**남한테 못 한 말**·교육관·질문+보기·호흡·해시태그) · 카드뉴스·릴스 공통 · 투표 골격(1️⃣/2️⃣)과 「어떻게 하세요」 금지를 폐지 · 규격은 `docs/CAPTION-COMMENT.md`

### cardnews
- 🆕 [ADR-0113](0113-caption-reads-as-told-not-transcribed.md) — **캡션은 «받아 적은 대본»이 아니라 «들려주는 말»이다.** 사용자 판정 *「quote 가 있으면 AI 가 쓴 거 같고 실제 상황 같지가 않아」* — **A8 고백부 인용부호 금지**(대사는 간접화법 · 따옴표만 지우면 반만 고친 것이다, 사실을 마침표로 끊어 나열하지 말고 `~있길래`·`~놀라서` 로 잇는다) · **A9 문장이 끝나면 줄바꿈**(긴 문장을 쉼표에서 끊어 두 줄은 통과 · 연구 문단이 한 덩어리로 붙어 「더 보기」 안에서 벽이 되고 있었다) · **이모지는 고백부 3~4개**(서명의 🌙 는 안 셈 — 그걸 세는 바람에 상황 이모지가 실측 평균 1.4개였다 · 연구 문단은 비운다). 같이 고침: `cross_check` 가 **출처 표기 줄을 중복으로 안 센다**(같은 연구를 지면 서지는 글자까지 같아야 맞다). 예약 14편 전부 다시 씀. 같은 커밋에서 **[ADR-0067](0067-reel-two-bottlenecks-follow-conversion.md) D3(캡션 팔로우 한 줄)에 기계를 달았다** — 규칙만 있고 검사가 없어서 이틀 만에 12편에서 사라져 있었다
- [ADR-0002](0002-cardnews-8-slides-type-rhythm.md) — **8장 기본**(7~9) + 타입 11종 리듬. 연속 두 장 같은 타입 금지 · 최소 5타입 · 1장 시각요소 필수
- [ADR-0022](0022-cardnews-debate-format.md) — **토론형(R7) 축 신설**. 갈림 지수로 주제 선정 · `fork` 착지(우리 답 유보, `compare` 재사용 금지) · **우리 답은 첫 댓글** · CTA·정체성 문구는 안 바꾼다 · 렌더 전 사람이 글자를 고친다(`edit-slides.py`)

### content
- [ADR-0015](0015-narrow-to-three-pillars.md) — 니치 기둥 **6→3 축소**(상상·창작·정서·공감·읽기·문해력). 말·어휘·학교준비는 **보류**(삭제 아님) · 부모 자신은 모든 기둥에 섞는다

### funnel
- [ADR-0009](0009-cta-v3-three-blocks-launch-teaser.md) — CTA는 **세 덩어리 + 제품 한 줄**(호명·정기성·행동·런칭 예고). 예고(`hint`)·슬로건(`sign`) 삭제 · "매일 밤 한 장"은 한 번만 · 릴스도 같은 문법
- [ADR-0013](0013-share-over-save.md) — 성공 판정 축 = **도달 → 공유 → 저장**(저장→팔로우 폐기). 팔로우는 CTA 1순위 그대로 · 공유 유도 CTA는 만들지 않는다
- [ADR-0031](0031-hashtags-in-caption.md) — 해시태그는 **캡션 맨 끝 한 줄**, 3~5개 · 니치 5만~50만 · **한글**. 권위는 `reach.json` 하나 · 첫 댓글에는 «우리 말 + 투표»만 남는다
- ~~[ADR-0014](0014-hashtags-first-comment.md)~~ — 0031이 갈음(자리만). 개수 3~5 · 니치 규모 · "레버가 아니라 라벨"은 유효
- ~~[ADR-0003](0003-cta-v2-regularity-promise.md)~~ — 0009가 갈음(구성·제품 줄). 정기성이 주인공 · CTA 최대 2개 · "나중에 꺼내보세요" 금지는 유효

### reel
- 🆕 [ADR-0084](0084-scene-is-camera-space-event.md) — **장면을 «카메라 · 공간 · 사건» 셋으로 가른다.** 사용자 반려 「그림 자체가 이상해」의 정체는 **물건이 공간에 안 놓인 것**이었다(학습지가 상판 위가 아니라 화면에 붙은 판처럼 뜸 · 손이 페이지에 안 닿음 · 원근이 둘). `cuts[].camera`·`cuts[].where` 신설 + `SPACE_BLOCK`(접촉 그림자·하나의 시선 높이)을 모든 컷에. 같이: `COSTUME_LOCK` — 밀리 의상이 한 편에서 **세 번** 샜다. `CAST` 가 프롬프트 맨 끝이라 묻혀서, `FACE_LOCK` 자리로 올리고 「실내에서도 입는 배우의 서명」이라는 **이유까지** 적는다
- 🆕 [ADR-0081](0081-text-in-scenes-is-composited-not-generated.md) — **장면 안의 글자는 생성이 아니라 «합성»이다.** 모델에게 한국어를 쓰게 하자 세 번 다 틀렸다(배경으로 샘 · **180도 뒤집힘** · 「가나다라」가 가나다라 아님) — 이미지 모델은 한글 자소를 못 쓴다. 이 레포는 이미 «글자는 폰트가, 그림은 모델이»인데 **장면 안만 예외**였다. `cuts[].overlay` 를 들면 그 자리를 **마젠타 판**으로 그리게 하고 `overlay-page-text.py` 가 진짜 폰트로 **원근 변환**해 얹는다 · 워딩을 고쳐도 **그림을 다시 안 굽는다(0원)**
- 🆕 [ADR-0080](0080-shot-size-is-an-axis.md) — **샷 크기가 축이 된다**(`cuts[].shot`: close·two·wide·insert). 사용자 반려 「너무 비슷해」를 세어 보니 첫 편 6컷이 **6컷 다 투샷**, 둘째 편 12컷이 **12컷 다 같은 미디엄**이었다 — 파이프라인에 샷 어휘가 없고 `FRAME` 이 머리 폭을 **항상** 요구해서 «손과 물건만 나오는 인서트»가 원리적으로 불가능했다. `insert` 는 머리 폭·`FACE_LOCK`·`FACES` 에서 빠진다 · `S67` 이 «장면 컷이 전부 같은 샷»을 기계로 반려 · 재고 소급 없음
- 🆕 [ADR-0079](0079-per-episode-waiver-for-craft-rules.md) — **작법 규칙에 «편 단위 예외»(`meta.waive`).** 규칙을 폐기하지 않고 그 편에만 이유(10자 이상)를 적어 통과시킨다 · 여는 목록이 **닫혀 있다**(`S5·S22·S26·S35·S39·S61` — 전부 작법). 🔴 **실측 게이트는 안 넣는다**(자막 폭 S13·총 길이 S47·연구 카드 시간 S66·픽셀 — 화면에서 실제로 깨지는 자리라 원고가 진다) · 면제는 이유를 화면에 같이 찍는다 · 같이 든 것: `S9` 는 **부모 화자 편도 `NOT_MILLI` 면제**(규칙 개정) · `RESOLVE_RE` 가 「않」을 못 보던 결함 수정
- 🆕 [ADR-0078](0078-script-final-cut-belongs-to-user.md) — **대본의 최종 수정권은 사용자다.** AI 는 1차 초안만 쓰고, 게이트 ①-A 는 **두 장**(판정 페이지 + 교정 책상)을 «매번» 낸다. 책상 하단에 **«대본 전문»**이 붙어 칸을 고치는 즉시 다시 조립된다(「대본만 복사」 — 기존 「고친 칸만」과 다른 버튼). 돌아온 워딩은 그대로 적용하고 계약에 걸리면 **고치지 않고 알린다**(ADR-0061). 🔴 같은 지시를 **세 번**(08-19·08-23·08-26) 받고서야 ADR 이 됐다 — 산문으로만 적힌 규칙은 안 지켜진다
- 🆕 [ADR-0077](0077-format-chosen-by-topic-not-rotation.md) — **형식 로테이션(`S12`) 폐기. 형식은 «주제가 어느 그릇에 담기냐»가 정한다** — 앞 편이 정하지 않는다. `F3 → F1 → F3 → F2 → …` 강제가 여드레에 세 번 막았고 세 번 다 편이 아니라 규칙이 틀렸다(면제 ADR 0023·0062 가 그 증거). `S11`(`meta.format` 필수)은 그대로 · `format_history()` 는 남지만 아무것도 안 막는다 · [ADR-0062](0062-transplant-episodes-exempt-from-format-rotation.md) 갈음. 수용한 비용: **편성으로 만들던 대조군이 없어진다** → 게시 실측(`SCORECARD` `T14`)에서 본다
- 🆕 [ADR-0058](0058-motion-card-track.md) — **카드뉴스 모션판 = 제3 트랙.** 같은 `slides.json` 에서 판(`slide-N.png`)과 영상(`reel.mp4`)이 나오고 **영상만 게시한다** · 릴스 계약(S12·S22·S60·T11)은 이 산출물을 안 본다 · 프레임 사이 글자가 안 움직이게 안 나온 행은 지우지 않고 **숨긴다** · 마지막 «꽉 찬 판»이 스크린샷·DM 자리 · 속도 초당 18자 + 가속(약 18초) · 화면 CTA = 팔로우 + 댓글 키워드(**engagement bait 반대 근거를 기록한 채 사용자 확정**, 판정 예약) · 크레딧 0원. 경계: **장면·클립이 필요하면 릴스, 판이 그대로 화면이면 모션판**
- 🆕 [ADR-0057](0057-pause-comes-from-the-take.md) — **줄 사이 쉼은 상수가 아니라 «화자가 실제로 쉰 만큼»**. 원테이크가 `voice/.gaps.json` 에 줄별 실측 간격을 남기고 `fit-to-voice` 가 상수(0.15) 대신 그걸 쓴다(0.04~0.40 절단). 문장 한가운데를 쪼갠 줄이 끊겨 들리던 원인 — 화자는 안 쉬었는데 기계가 쉼을 넣었다
- 🆕 [ADR-0056](0056-research-segment-teacher-voice.md) — **연구 구간은 이야기 선생님 목소리**. 원테이크 단위가 «편»에서 **«역할»**로 (ADR-0033 의 «한 편 한 목소리»는 이야기 부분에만 유효). 목소리·페르소나·톤은 `brand/acting-map.json`
- 🆕 [ADR-0055](0055-research-card-is-the-landing.md) — **착지 투표 폐지. 연구 카드가 릴스의 마지막 장**(CTA 직전) · `meta.landing: "research"` · `landQ`·`landChoices`·`landSec`·`takeaway` 금지 · 착지 문구는 마지막 연구 컷 자막 · 연구 없으면 **실패**(S60) · 신설일 2026-08-24, 지목 2편만 소급 승격. [ADR-0017](0017-open-landing.md) 을 갈음
- [ADR-0004](0004-reel-separate-topic-from-cardnews.md) — 릴스는 **별도 주제·별도 스크립트**. 카드뉴스=부모 고민(TOPICS) / 릴스=아이 질문(QUESTIONS)
- ~~[ADR-0006](0006-reel-no-narration-subtitles-only.md)~~ — **나레이션 없음**, 자막+BGM만.
  [ADR-0033](0033-reel-speaker-axis-one-voice-per-episode.md)이 갈음(§1 나레이션 · §3 컷 길이) ·
  [ADR-0016](0016-reel-handoff-three-outputs-capcut-audio.md)이 §2 음원 위치를 갈음.
  **더 이상 근거로 쓰지 않는다** — 음성은 `meta.voiced` 로 편마다 켠다
- [ADR-0016](0016-reel-handoff-three-outputs-capcut-audio.md) — 릴스 산출물 **3종**(mp4·클립·SRT) · 음원은 **CapCut**
- [ADR-0010](0010-reel-format-hybrid-storyboard.md) — 형식은 **상황↔해설 교차 7프레임 + CTA**(40초). 영상 생성은 상황 3컷만 · ❌/✅ 대사쌍 필수 · 중간 CTA 필수 · **이야기 선생님**이 고정 캐스팅 4번째
- ~~[ADR-0005](0005-reel-format-storybook-page-turn.md)~~ — 0010이 갈음. 세로 9:16·자막 하단·실사 문법 금지는 유효, 페이지 넘김·동화책 은유는 폐기
- [ADR-0032](0032-reel-runtime-budget-measured-on-mp4.md) — 길이·정지를 **실측 mp4**로 판정. 드라마 20초 / 정보 30초 · 컷 3초 · **꼬리 정지 ≤5초 · 컷 안 정지 0** · **슬로모·tpad 폐지** · 커버 정지 → 첫 클립 위 1초 · CTA 5→2.5초 · `resolved` 착지는 마지막 컷에 흡수. 🔴 `K15` 재론이 아니다(도달 레버가 아니라 시청 상한)
- [ADR-0033](0033-reel-speaker-axis-one-voice-per-episode.md) — 화자 축 **`child`|`parent`**. 🔴 **한 편 안에서는 화자가 하나**(목소리는 편과 편 사이에서 갈린다) · 「둘 다」 기각 · 부모 목소리 성인 여성 1종 · **착지는 언제나 아이**(North Star) · 편성 아이 2 : 부모 1. ADR-0006 §1·§3 갈음
- [ADR-0034](0034-reel-stimulus-four-devices.md) — 자극 4종: 컷 ≤3초 + **같은 클립 인접 컷은 점프컷**(간격 ≥0.5초) · 훅 자막에 `?`|숫자|부정어 · **효과음 신설**(ffmpeg 합성, 컷 전환마다 자동) · **자막 강조 낱말 1개**(`T11` 부분 개방 — 색만, 컷당 1·편당 3)
- [ADR-0035](0035-every-face-on-screen-acts.md) — **표정연기가 1순위 품질 축**(사용자 확정). 화면에 선 사람 **전부**가 3단 표정을 받는다 · 상대역은 «대극»(한 박자 늦게 · 반대편에서) · `face.other` 23종 · `cuts[].face` 배우별 딕셔너리 · 카드뉴스는 **규칙 39**(눈썹·입·눈 중 두 갈래) · 빈칸은 하드 실패 · 신규 편부터

### art
- [ADR-0007](0007-art-style-flat-cartoon-fixed-casting.md) — 화풍 **플랫 카툰**(제품 상속) + **고정 캐스팅**(밀리·엄마·아빠 참조 시트). 크레용 파스텔 폐기
  · 2026-08-07 [ADR-0010](0010-reel-format-hybrid-storyboard.md)이 **이야기 선생님**을 네 번째 배역으로 추가

### cost
- [ADR-0008](0008-video-kling-subscription-over-veo.md) — 영상은 **Kling 구독**(편당 $X), Veo 종량제($X) 기각. 월 상한 $X

### pipeline
- 🆕 [ADR-0138](0138-one-compose-chain-for-make-and-fix.md) — **합성 체인은 한 벌이다 — «만들 때»와 «고칠 때»가 같은 스크립트를 부른다.** `recompose-reel.sh` ⑦ 이 v1(`compose-reel.sh`)을 부르고 커버를 안 붙이고 있었다 — v1 은 `cuts[].clipTail` 을 모르는 필드로 무시해서 또읽어줘 컷9 가 피하던 구간이 재합성 뒤에 다시 나왔고 **스크립트는 `exit 0`** 이었다. 재합성 = `compose-reel-v2.sh` → `prepend-cover.sh`(커버 없으면 실패) · v1 은 `scripts/_archive/` 로 · 무음 편은 `cuts.json` + `compose-silent-reel.sh` 로 **조기 관문**이 가른다 · 배선은 `check-harness.py` ⑤ 가 본다(합성기 하나 · 부르는 자리 같은 체인 · «합성 때만» 듣는 대본 필드 8개를 담당 스크립트가 실제로 읽는다)
- 🆕 [ADR-0105](0105-subtitle-gate-finds-outlined-glyph.md) — **자막 게이트는 «획 색»이 아니라 «테두리 있는 획»으로 글자를 찾는다.** 검사기가 계획된 지면(`ground`)을 믿고 그쪽 극단만 뒤져서, «계획은 잉크인데 렌더가 흰 글자»를 통째로 못 봤다 — 불합격 표본에서 자막과 **640px 떨어진 나무 선화**를 글자로 잡고 5.31:1 로 «통과»시켰다. 실패가 아니라 **헛도는 게이트**(§9). 템플릿이 어느 지면에서든 «심 + 9px 반대극 테두리» 한 벌이므로 «반대극에 감싸인 극단 화소»만 글자다 · 채움/테두리는 **네 방향 감싸임**으로 가른다(면적·침식으로는 안 갈린다) · **S5 신설**(계획한 지면 ↔ 렌더가 그린 색이 갈리면 실패) · 표본은 무르지 않았다
- [ADR-0029](0029-confirm-in-chat-telegram-executes.md) — **확정은 챗에서, 텔레그램은 집행만**. 승인/보류 버튼 폐기 · 확정 = 큐 적재(`confirm.sh`) · `approved/`→`queued/` · 슬롯을 기계가 계산(릴스 비연속, **금→월도 연속**) · 릴스 자동발행 / 카드뉴스 알림발행(**Buffer 가 음원을 못 붙인다**) · 텔레그램 2통 · 번호 고정
- [ADR-0025](0025-buffer-queue-via-r2.md) — 게시 경로 = **R2 공개 URL → Buffer 큐**. Meta 앱 검수(2~4주)를 안 기다린다 · 미디어 키에 **내용 해시**(재렌더가 예약본을 안 덮는다) · **큐 적재일 뿐 게시가 아니다**(발행은 사람) · `queued.log` 와 `posted.log` 를 가른다 · 무료 플랜이라 첫 댓글은 손으로

## 대체된 결정 (superseded)

| ADR | 무엇이었나 | 갈음한 것 |
|---|---|---|
| [0003](0003-cta-v2-regularity-promise.md) | CTA 6덩어리 · 정기성이 주인공 | [0009](0009-cta-v3-three-blocks-launch-teaser.md) — 구성·제품 줄만 갈음(나머지 유효) |
| [0005](0005-reel-format-storybook-page-turn.md) | 릴스 형식 = 동화책 페이지 넘김 | [0010](0010-reel-format-hybrid-storyboard.md) — 상황↔해설 교차 7프레임 |
| [0014](0014-hashtags-first-comment.md) | 해시태그는 첫 댓글에 | [0031](0031-hashtags-in-caption.md) — **자리만** 갈음(캡션 끝). 개수·니치·"라벨"은 유효 |
| [0017](0017-open-landing.md) | 열린 착지 = 부모 투표 두 칸 | [0047](0055-research-card-is-the-landing.md) — 투표 폐지. **연구 구간이 착지를 겸한다**(CTA 직전). 착지 그림 `-a` 규약도 같이 죽는다 |
| [0006](0006-reel-no-narration-subtitles-only.md) | 릴스 나레이션 없음 · 컷 길이 = 글자수 | [0033](0033-reel-speaker-axis-one-voice-per-episode.md) — 음성은 `meta.voiced` 로 켜고 컷 길이는 `fit-to-voice.py`(음성 길이)가 정한다. §2 음원 위치는 [0016](0016-reel-handoff-three-outputs-capcut-audio.md)→[0020](0020-no-capcut-publish-as-is.md) |
