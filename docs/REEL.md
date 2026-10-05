# REEL — 리다이렉트 (2026-09-01 축소 통합)

> 🔴 **이 문서는 더 이상 스펙이 아니다 — 지도다.** 릴스 문법의 정본은
> [`REEL-GRAMMAR.md`](REEL-GRAMMAR.md) 하나이고, 여기 있던 살아있는 두 절(피드 조화 ·
> 발행 후 기록)은 GRAMMAR §11·§12 로 옮겼다.
> 옛 본문(7프레임 구조 · 40초 · 상황↔해설 교차 · 중간 CTA · BGM · 우비 고정 · 확정표)은
> **전부 폐기**됐고 git 이력(2026-09-01 이전)이 보관한다 — 아래 «무엇이 갈음했나» 참조.

## 어디에 뭐가 있나

| 무엇 | 정본 |
|---|---|
| 문법 · 시간 구조 · 훅 · 자막 · 길이 · 자극 · 피드 조화 · 발행 기록 | [`REEL-GRAMMAR.md`](REEL-GRAMMAR.md) |
| 대본 필드 사전 (`storyboard.json`) | [`REEL-SCRIPT.md`](REEL-SCRIPT.md) |
| 시트콤(SC) 문법 — 🔴 ADR-0114 로 보류 | [`REEL-SITCOM.md`](REEL-SITCOM.md) |
| 감정 설계 | [`REEL-EMOTION.md`](REEL-EMOTION.md) |
| 연기 (목소리 · 표정) | [`REEL-ACTING.md`](REEL-ACTING.md) · `brand/acting-map.json` |
| CTA 문구 변형 | [`REEL-CTA-VARIANTS.md`](REEL-CTA-VARIANTS.md) · [ADR-0009](decisions/_archive/0009-cta-v3-three-blocks-launch-teaser.md) |
| 진단 · 게시 실측 원장 | [`REEL-DIAGNOSIS.md`](REEL-DIAGNOSIS.md) · `data/insights/` |
| 기술 함정 (ffmpeg · Chrome · Higgsfield) | [`VIDEO.md`](VIDEO.md) |
| 모션 · 효과 목록 | [`MOTION-KIT.md`](MOTION-KIT.md) |
| 화풍 · 캐스팅 | [ADR-0007](decisions/_archive/0007-art-style-flat-cartoon-fixed-casting.md) · [ADR-0116](decisions/_archive/0116-style-roulette-and-promise-word.md)/[0118](decisions/_archive/0118-four-styles-soft-flat.md)(4종 룰렛 · `meta.cast`) · `DESIGN-STANDARD` §6 |
| 주제 선정 · 편성 | [`TOPICS.md`](TOPICS.md)(릴스 편성 v2) · [ADR-0114](decisions/_archive/0114-reel-system-v2-mindreading-axis-and-cast.md) D1(성과 원장부터 — `rank-performance.py`) · D6(«아이의 질문» 독점 해제 — ADR-0004 부분 갈음) |
| 캡션 (첫 댓글은 폐지 — ADR-0087) | [`CAPTION-COMMENT.md`](CAPTION-COMMENT.md) |
| 제작 절차 | `.claude/skills/make-reel/SKILL.md` |

## 옛 본문은 무엇이 갈음했나 (이력 안내)

여기 있던 규칙을 근거로 판단하지 마라 — 전부 아래 결정이 갈음했다:

- **7프레임 상황↔해설 교차 · 해설 프레임** → 해설자 삭제 · 전 컷 장면 (GRAMMAR §1 · `S3`)
- **40초 (34~42초)** → 길이 축 기각([K15](LESSONS.md)) · 현행 상한은 기계(`TOTAL_MAX` · GRAMMAR §8 · [ADR-0132](decisions/0132-clip-duration-from-dialogue.md))
- **자막만 + BGM · 음악은 인스타 앱에서** → 편별 원테이크 음성([ADR-0039](decisions/_archive/0039-reel-voice-one-take.md)·[0047](decisions/_archive/0047-one-take-per-speaker.md)·[0129](decisions/_archive/0129-viewer-feedback-structural-fixes.md)) · BGM 폐지, 전환음 1종([ADR-0117](decisions/_archive/0117-no-bgm-one-transition-sound.md) — ADR-0076 의 음악 구조는 재고 재합성 경로에만 남는다)
- **중간 CTA · 시즌 진행 바** → 2026-08-08 폐기 (REEL-SCRIPT §2 폐기 필드)
- **상황 3컷만 Kling · 컷당 5~7초** → 전 컷 클립 · 컷마다 계획([ADR-0132](decisions/0132-clip-duration-from-dialogue.md) `clips/.clip-plan.json`)
- **플랫 카툰 고정 · 노란 우비 매번 명시** → 화풍 4종 룰렛([ADR-0118](decisions/_archive/0118-four-styles-soft-flat.md)) · 의상은 장면이 정한다, 비 컷만 `COSTUME_LOCK`([ADR-0145](decisions/_archive/0145-start-prompt-carries-the-stage.md))
- **`QUESTIONS.md` 독점 진입문** → [ADR-0114](decisions/_archive/0114-reel-system-v2-mindreading-axis-and-cast.md) D6 이 독점을 풀었다
