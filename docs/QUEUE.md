# QUEUE — 벤치마크 접수대

> URL 한 줄을 칸에 넣으면 파이프라인이 받는다. **칸은 «입력이 뭐냐»가 아니라 «뭘 만들래»다** —
> 캐러셀 URL 을 릴스 칸에 넣으면 장 순서를 컷으로 편다.
> 취득은 공개·로그아웃 자동이다 ([ADR-0045](decisions/0045-public-logged-out-fetch-allowed.md)).
> 사람이 하는 건 **URL 붙여넣기**와 **대본 승인** 둘뿐이다.

## 릴스 칸 — 여기 넣으면 릴스가 나온다

| URL | 넣은 날 | 왜 | 상태 |
|-----|---------|-----|------|
| https://www.instagram.com/p/RefPost0018/ | 2026-09-21 | 사용자 지정 · @benchmark_u 「잠 안 자려는 아이의 속마음」 (좋아요 N · 댓글 N · 참여율 0.0021) · 🔴 **각도·구도·배경 1:1 이식** — 셋업 5개를 실측해 옮긴다(대사는 한국어 · 우리 훅 골격). 붉은 스웰 13.4~15.8s 포함 | **분석됨** (2026-09-21 취득 · 해부는 [data/inbox/ref/RefPost0018/analysis.md](../data/inbox/ref/RefPost0018/analysis.md)) |
| https://www.instagram.com/reel/RefPost0026/ | 2026-09-19 | 사용자 지정 · 「말하는 내용을 분석해서 우리 시스템에 알맞게 수정할 방안을 제안」 · @benchmark_ak **마케팅 계정**(육아 아님 · 좋아요 N · 댓글 N · **댓글/좋아요 N**) · 🔴 **릴스를 만들지 않는다 — 시스템에 대는 자다** | **분석됨** (2026-09-19 취득 · 해부는 [data/trends/2026-09-19-ref-RefPost0026.md](../data/trends/2026-09-19-ref-RefPost0026.md)) |
| https://www.instagram.com/reel/RefPost0007/ | 2026-09-15 | 사용자 지정 · 「"엄마 아빠 왜 폰만봐 그때 내속마음은.." 스타일로 짧게 · **영상미·영상구조·클립에 인물이 있는 공간을 다 똑같이** 이식 · 물먹고싶어 편만큼 짧게 · 연구없이」 → `output/held/2026-09-20-왜폰만봐` | **분석됨** (2026-09-16 취득 · 해부는 [data/trends/2026-09-16-ref-RefPost0007.md](../data/trends/2026-09-16-ref-RefPost0007.md)) |
| https://www.instagram.com/reel/RefPost0020/ | 2026-09-13 | 사용자 지정 · **카메라 줌인 + 실제 대사와 입모양 1:1 매핑** 벤치마크 — 물먹고싶어 편(컷1·2 립싱크)의 연출·립싱크 기준. 좋아요·참여율은 취득 후 기록 | 접수 |
| https://www.instagram.com/reel/RefPost0014/ | 2026-08-27 | 사용자 지정 · @benchmark_w 「여권 사진이 나랑 하나도 안 닮았을 때」 (좋아요 N · 참여율 0.0051) · 🔴 **「충전 완료」와 동일한 무자막 1:1 이식** — 컷 경계 9개를 실측해 옮긴다 · 자막 0줄 · 대사 0줄 · CTA 0장 · 소리는 사용자가 CapCut 에서 붙인다 | 제작 → `output/drafts/2026-08-27-여권사진` |
| https://www.instagram.com/reel/RefPost0023/ | 2026-08-27 | 사용자 지정 · @benchmark_w 「엄마 앞에서는 늘 어린 딸」 (좋아요 N · 참여율 0.0109) · 위와 같은 무자막 1:1 이식 · 컷 6개 실측 · 🔴 3D 오냐 할머니 시트를 이 편에서 처음 만들었다 | 제작 → `output/drafts/2026-08-27-엄마앞에서` |
| https://www.instagram.com/reels/RefPost0008/ | 2026-08-27 | 사용자 지정 · @benchmark_af 「아빠 배터리가 0%에서 100%로」 (좋아요 N) · 🔴 **구조만이 아니라 편 전체를 1:1 이식**하라는 지시(«완전히 동일하게 100% 동일하게 우리 캐릭터를 넣어서») · 자막 0줄 · 대사 0줄 · CTA 0장 — **효과음이 대본인 무자막 편** | 제작됨 → `output/drafts/2026-08-27-충전완료` |
| https://www.instagram.com/p/RefPost0021/ | 2026-08-26 | 사용자 지정 · @benchmark_m 「부부 배터리 %」 캐러셀 6장 (좋아요 N · 참여율 0.0075) · **릴스 칸** — 대사·구성 그대로 가되 화풍은 우리 것 + 연구 카드 추가 (사용자 지시) | 제작 |
| https://www.instagram.com/reel/RefPost0005/ | 2026-08-26 | 사용자 지정 · @benchmark_r 「신생아한테 절대 하면 안 되는 행동 5가지」 (좋아요 N · 참여율 0.0261) · **물건이 1인칭으로 말하는 장치** 이식 · 내용은 4~8세로 교체 | 제작됨 → `output/drafts/2026-08-26-위험한물건` |
| https://www.instagram.com/reels/RefPost0017/ | 2026-08-25 | 사용자 지정 · 「찐으로 행복한 아이가 하는 행동 5가지」 반전 프레이밍 (좋아요 N · 댓글 N) | 분석됨 |
| https://www.instagram.com/reel/RefPost0019/ | 2026-08-25 | @benchmark_aa · 편집 효과 튜토리얼 (좋아요 N · 댓글 N · 참여율 1.345) · **모션 어휘 적재용** — 릴스를 만들지 않는다 | 적재됨 → [MOTION-KIT.md](MOTION-KIT.md) |
| https://www.instagram.com/reels/RefPost0003/ | 2026-08-25 | @benchmark_ag · 「딸 키우는 아빠들 울컥하는 순간 5가지」 (좋아요 N · 참여율 0.0943) · 사용자 지정 재생성 | 분석됨 |
| https://www.instagram.com/reel/RefPost0010/ | 2026-08-23 | 파이프라인 실전 검증 · 짜증낸 아이의 속마음 (좋아요 N) | 분석됨 |
| https://www.instagram.com/reel/RefPost0002/ | 2026-08-23 | 파이프라인 실전 검증 · 등원 거부 «주머니 의식» | 분석됨 |
| https://www.instagram.com/p/RefPost0011/ | 2026-08-16 | 사용자가 좋아한 UI 스타일 | 취득됨 (캐러셀 20장) |

✅ **RefPost0007 취득됨 (2026-09-16)** — 2026-09-15 에는 원격 세션의 네트워크 정책이 막고 있었고(프록시 CONNECT 403 · `fetch-ref.sh` 는 그걸 「비공개·삭제된 게시물」로 **오진**한다), 사장님이 환경 허용 목록에 `www.instagram.com` 을 넣자 **바로 받혔다.**
해부는 [`data/trends/2026-09-16-ref-RefPost0007.md`](../data/trends/2026-09-16-ref-RefPost0007.md) — 원본 파일은 `data/inbox/ref/` 라 gitignore 다(컨테이너와 함께 사라진다).

## 브리프 칸 — 여기 넣으면 «AI 시대 교육» 카드뉴스가 나온다 (2026-09-03 신설)

> 종이 지면 트랙. 밀리 지면 카드뉴스 칸과 **다른 트랙**이다 — [`BRIEF.md`](BRIEF.md) 참조.

| URL | 넣은 날 | 왜 | 상태 |
|---|---|---|---|
| https://www.instagram.com/p/RefPost0001/ | 2026-09-03 | 사용자 지정 · **지면 전면 재설계 레퍼런스 ①** | 접수 |
| https://www.instagram.com/p/RefPost0004/ | 2026-09-03 | 사용자 지정 · **레퍼런스 ②** | 접수 |
| https://www.instagram.com/p/RefPost0015/ | 2026-09-03 | 사용자 지정 · **레퍼런스 ③** — 🔴 **첫 장에 모션(애니메이션)이 있다. 참고 필수** | 접수 |
| https://www.instagram.com/p/RefPost0009/ | 2026-09-03 | 사용자 지정 · **레퍼런스 ④** — 🔴 첫 장 모션 + **캐러셀 안에 영상이 여러 장** (P0 이 «혼합 캐러셀은 받는다»로 판정한 그 경로의 실물) | 접수 |

🔴 **사용자 진단 (2026-09-03) — 이 넷을 받은 이유**:
> 「우리 카드뉴스의 문제는 ①글이 너무 많다 ②강조를 색이 아니라 `<>`로 한다
> ③읽기가 어렵다 ④시각적인 흥미·재미 요소가 없다 → 결국 **재미가 없다, 안 읽고 싶다**」

가져오는 것은 **전체 구조 전부**다(화풍만·골격만이 아니라). 절대룰 4 는 그대로 —
구조는 이식하되 문장·이미지는 우리가 새로 만든다.

## 카드뉴스 칸 — 여기 넣으면 카드뉴스가 나온다

| URL | 넣은 날 | 왜 | 상태 |
|-----|---------|-----|------|
| https://www.instagram.com/p/DcazoRlEjEM/ (자매편 2호) | 2026-08-26 | 사용자 지정 · 같은 원본의 자매편 «나는 바보야» (P2 자존감) | 대본 |
| https://www.instagram.com/p/DcU5xo8ko0A/ | 2026-08-25 | 사용자 지정 · @benchmark_n 「내 사람(부부)」 (좋아요 N) · 화풍·구성 이식 | 제작 |
| https://www.instagram.com/p/DbYBQYqGEzq/ | 2026-08-25 | 사용자 지정 · @benchmark_m 「오늘의 지침, 내일의 독립」 (좋아요 N) · 화풍·구성 이식 | 제작 |
| https://www.instagram.com/p/DcazoRlEjEM/ | 2026-08-25 | 사용자 지정 · @benchmark_n 「실패가 무서운 아이와 아빠의 밤 대화」 (좋아요 N · 참여율 0.0078) · 화풍·구성까지 이식 지시 | 제작 |
| https://www.instagram.com/p/RefPost0012/ | 2026-08-16 | 좋아한 UI 스타일 | 대기 |
| https://www.instagram.com/p/RefPost0006/ | 2026-08-16 | 좋아한 UI 스타일 (캐러셀 10장) | 대기 |
| https://www.instagram.com/p/RefPost0024/ | 2026-09-21 | 사용자 지정 · @benchmark_al 「STOP SAYING "IT'S OKAY"」 캐러셀 11장 (♥1756 · 참여율 0.012) · **레이아웃 이식** — 3층(제목/흰박스 핵심/설명+출처) · 금지형 커버 · 매 장 계정명 | **해부됨** → [글쓰기규격](superpowers/specs/2026-09-21-궁금한이야기-글쓰기규격.md) |
| https://www.instagram.com/p/RefPost0025/ | 2026-09-21 | 사용자 지정 · 같은 계정 「calming podcasts」 캐러셀 20장 (♥1616 · **참여율 0.0254**) | 취득됨 · 미해부 |

## 상태 값

`대기` → `취득됨` → `분석됨` → `대본` → `승인` → `제작` · 또는 `버림(North Star)`

상태는 파이프라인이 갱신한다. 사람은 URL 만 넣는다.

## 파이프라인이 하는 일

    ./scripts/fetch-ref.sh <url>                              # → data/inbox/ref/<shortcode>/
    ./scripts/analyze-reel.sh <ref>/<shortcode>.mp4 <ref>     # 영상일 때만
    python3 scripts/reverse-ref.py <ref> --target reel        # 또는 --target cardnews
    → analysis.md 의 판정란을 채운다 (훅 유형 · North Star)
    → 죽지 않았으면 make-reel / make-cardnews 로 대본을 쓴다
    → 🚧 승인 (기존 게이트 ①에 합류 — 새 게이트를 만들지 않는다)

## 하지 않는 것

- 로그인·쿠키·가짜 계정으로 받지 않는다 ([ADR-0045](decisions/0045-public-logged-out-fetch-allowed.md) §2)
- 댓글 «본문»을 받지 않는다 — 좋아요·댓글수·참여율만 쓴다
- 받아온 문장·이미지·클립을 산출물에 쓰지 않는다 ([ADR-0012](decisions/_archive/0012-benchmark-boundary.md) §2)
