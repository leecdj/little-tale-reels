# Little Tale 마케팅 자동화 — 시작점

📍 **모든 파일은 여기 있습니다**: `~/dev/little-tale-marketing/`
Finder에서 열기: `open ~/dev/little-tale-marketing`

---

## 🔥 제일 먼저 볼 것

| 문서 | 무엇 |
|---|---|
| **[docs/USER-TASKS.md](docs/USER-TASKS.md)** | 👤 **내가 할 일만 모아둔 곳.** 막히면 여기만 보면 된다 |
| **[docs/BLUEPRINT.md](docs/BLUEPRINT.md)** | 🧬 **시스템 설계도 + 다른 주제로 복제하는 가이드** |
| [docs/WORKFLOW.md](docs/WORKFLOW.md) | 뭐라고 말하면 뭐가 도는지 (사용법) |
| [docs/AUTOMATION.md](docs/AUTOMATION.md) | 무엇이 자동이고 무엇이 사람 몫인지 (SETUP-ROADMAP 은 2026-09-01 [아카이브](docs/history/SETUP-ROADMAP.md)) |
| [docs/PHONE-APPROVAL.md](docs/PHONE-APPROVAL.md) | 폰으로 승인하기 (텔레그램 설정) |

## 📦 결과물 (실제 만들어진 카드뉴스)

| 폴더 | 상태 |
|---|---|
| [output/drafts/](output/drafts/) | 🕐 **승인 대기** — 폰이나 채팅으로 승인 |
| [output/approved/](output/approved/) | ✅ 승인됨 — 게시 대기 (PNG 8장 + caption.txt) |
| [brand/samples/](brand/samples/) | 디자인 샘플 |

## 📚 기준 문서 (AI가 따르는 규칙)

| 문서 | 무엇 |
|---|---|
| [CLAUDE.md](CLAUDE.md) | **절대룰** — 해요체, 광고 금지, 브랜드 커널. 매 세션 로딩 |
| [docs/BRAND.md](docs/BRAND.md) | 문장 규칙 · 비주얼 규격 · 이미지 스타일 |
| [docs/DESIGN-STANDARD.md](docs/DESIGN-STANDARD.md) | **"이쁨의 기준"** — 렌더 후 체크리스트 11개 |
| [docs/RECIPES.md](docs/RECIPES.md) | 흐름 레시피 6종 (매번 다르게 생기는 이유) |
| [docs/TOPICS.md](docs/TOPICS.md) | 주제 지도 6기둥 × 서브토픽 30여 개 |
| [docs/FUNNEL.md](docs/FUNNEL.md) | 퍼널 · CTA 정책 (팔로우를 만드는 법) |
| [docs/ACCOUNTS.md](docs/ACCOUNTS.md) | 계정 상태·핸들·정체성 (정기성 약속 문구의 정본은 `check-storyboard.py` `PROMISE_HISTORY`) |
| [docs/BENCHMARKS.md](docs/BENCHMARKS.md) | 벤치마크 계정 티어 (국내+미국) |
| [docs/REEL.md](docs/REEL.md) | **릴스 제작 스펙** — 구조·훅·CTA·레시피 |
| [docs/REEL-SCRIPT.md](docs/REEL-SCRIPT.md) | **초 단위 스크립트 포맷** — 화풍·자막·피드 조화 |
| [docs/REEL-PSYCHOLOGY.md](docs/REEL-PSYCHOLOGY.md) | **몰입 심리 설계** — 왜 그 초수·그 구조인가 |
| [docs/VIDEO.md](docs/VIDEO.md) | 영상(릴스) 전략 · 규격 · 렌더 함정 기록 |

## 🗂 자산 (계속 쌓이는 것)

| 폴더 | 무엇 |
|---|---|
| [docs/SWIPE-FILE.md](docs/SWIPE-FILE.md) | 잘 터진 포맷 + 우리 제작·성과 로그 |
| [data/trends/](data/trends/) | 유튜브 실데이터 분석 |
| [data/youtube/](data/youtube/) | 유튜브 수집 원자료 (JSON) |
| [data/inbox/](data/inbox/) | 인스타 벤치마크 캡처 넣는 곳 |
| [brand/assets/](brand/assets/) | 생성된 일러스트 |

## ⚙️ 실행 스크립트

| 스크립트 | 무엇 |
|---|---|
| [scripts/daily-run.sh](scripts/daily-run.sh) | 매일 자동 (생성·게시·트렌드·승인폴링) |
| [scripts/collect-youtube.sh](scripts/collect-youtube.sh) | 유튜브 트렌드 수집 |
| [scripts/gen-scene.sh](scripts/gen-scene.sh) | 장면 이미지 생성 (Gemini · 캐릭터 참조 고정) |
| [scripts/collect-research.sh](scripts/collect-research.sh) | 기술·방법론 리서치 수집 |
| [scripts/make-storyboard.sh](scripts/make-storyboard.sh) | 릴스 계약 검사 + 스토리보드 렌더 (영상 생성 **전** 승인 게이트) |
| [scripts/pick-card.py](scripts/pick-card.py) | 감정 태그 → 제품 에셋 카드 1장 선정 |
| [scripts/_archive/](scripts/_archive/README.md) | 보관 — 옛 릴스 파이프라인(동화책 페이지 넘김) |
| [scripts/publish-instagram.sh](scripts/publish-instagram.sh) | 인스타 게시 (공식 API) |
| [scripts/send-telegram.sh](scripts/send-telegram.sh) | 폰 인계 — `--stage queued` 예약 알림 · `--stage publish` 발행 알림 (승인 버튼 없음 · ADR-0029) |
| [scripts/setup-cron.sh](scripts/setup-cron.sh) | 스케줄 등록/해제 |

## 🤖 하네스 (AI 구성)

- [.claude/agents/](.claude/agents/) — trend-scout · content-strategist · cardnews-writer · cardnews-designer · **reel-writer · reel-designer**
- [.claude/skills/](.claude/skills/) — collect-trends · make-cardnews · cardnews-design · **make-reel**
- [.claude/settings.json](.claude/settings.json) — 무인 실행 권한 허용목록

---

## 지금 상태

- ✅ 콘텐츠 공장 전체 자동 (수집→분석→기획→카피→일러스트→렌더→캡션)
- ✅ 매일 cron 4개 (트렌드·생성·승인폴링·게시)
- ✅ 승인본 2건 + 자동생성 1건
- ⏳ 인스타 게시 = API 검수 후 자동 / 폰 승인 = 텔레그램 토큰 후 활성
