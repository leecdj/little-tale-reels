# NEXT — 새 세션에서 이어받기

> 세션이 바뀌면 **이 문서부터 읽는다.** 지금 어디까지 왔고 다음이 뭔지가 여기 있다.
> 마지막 갱신 2026-08-04 · 브랜치 `feat/story-reel`

## 지금 상태

| | |
|---|---|
| 브랜치 | `feat/story-reel` (커밋 8개, 전부 반영됨) |
| 인스타 계정 | ✅ 생성됨 (게시는 아직 0건) |
| 카드뉴스 | ✅ 1편 완성 — `output/drafts/2026-08-02-책안보는아이-v2/` (PNG 8장 + caption.txt) |
| 릴스 | 🎬 스토리보드 승인됨 — `output/drafts/2026-08-02-엄마는없을때/storyboard.png`. **영상 3컷 미생성** |
| 편성표 | `docs/CALENDAR.md` — 3일치 |

## 최근에 확정된 것 (되돌리지 말 것)

- **화풍 = 플랫 카툰 + 고정 캐스팅.** 밀리·엄마·아빠가 매 편 연기한다 (`brand/assets/character/README.md`)
- **릴스 = 🎬상황 ↔ 📋해설 교차.** 이야기 선생님이 칠판으로 설명한다. 영상은 **3컷만**, 해설·CTA는 HTML 렌더
- **발행 = 매일 하나, 카드뉴스 ↔ 릴스 격일** (각 월 15편)
- **영상은 Kling(Higgsfield Plus).** Veo는 7배 비싸서 기각 (`docs/COST.md`)
- **CTA = 선생님 호명 + 시즌 진행도** (시즌 1 · 20편 단위)

## 다음에 할 일 (순서대로)

1. **카드뉴스 1편 인스타 게시** ← 주은님. 게시해야 완주율·도달 데이터가 처음 생긴다
2. **Gemini 키** ← 주은님. `docs/USER-TASKS.md` B번. 영상 만들기 전에 필수
3. **Higgsfield Plus 구독** ($X/월) → 릴스 영상 3컷 생성 → 1편 완주
4. 게시 3일 뒤 성과를 `docs/SWIPE-FILE.md`에 기록 → 다음 편 조정

## 주의 — 실측으로 확인된 함정

- **`href="../tokens.css"`** — 작업본을 하위 폴더에 두면 CSS가 통째로 안 붙는다. `/tokens.css`로 고칠 것
- **`corner-art`에 장면 이미지 금지.** 캐릭터 누끼(`*-cut.png`)만
- **`colorkey`에 고정 색 금지.** 모델이 근사값을 낸다 → 모서리 샘플링 (`gen-scene.sh`)
- **`.bar` 클래스명 충돌** — 카드 헤더용 `.cut .bar`가 상속된다. 진행 바는 `.pbar`
- **Chrome headless는 스크린샷 후 안 죽는다** → `perl alarm` + `|| true`, 성공 판정은 파일 존재로

## 문서 지도

- **`docs/USER-TASKS.md`** — 주은님만 할 수 있는 일 (지금 3개)
- **`docs/CALENDAR.md`** — 편성표. "다음 편"의 진실
- **`docs/COST.md`** — 비용, 상한 월 $X
- `docs/specs/2026-08-02-reel-redesign-design.md` — 릴스 스펙 (왜 이렇게 만드는가)
- `docs/superpowers/plans/2026-08-02-story-reel.md` — 릴스 구현 계획 (태스크 9개)
