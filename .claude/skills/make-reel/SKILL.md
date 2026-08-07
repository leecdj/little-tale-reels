---
name: make-reel
description: Little Tale 인스타 릴스/숏폼 영상을 만들 때 반드시 사용. "릴스 만들어줘", "숏폼 만들어줘", "영상 만들어줘", "릴스 다시/수정/재실행", "이 주제로 릴스" 등 영상 제작·재실행 요청이면 이 스킬로. 아이의 질문 → 7프레임 스토리보드(storyboard.json) → 승인 → 장면·클립 생성 → 합성까지 조율한다. 카드뉴스(make-cardnews)와는 다른 포맷이므로 혼동하지 말 것.
---

# make-reel — 릴스 제작 오케스트레이터

릴스는 **카드뉴스의 영상판이 아니다.** 별도 주제·별도 대본·별도 문법으로 만든다.
카드뉴스가 `TOPICS.md`의 **부모 고민**에서 출발한다면, 릴스는 `QUESTIONS.md`의 **아이의 질문**에서
출발한다([ADR-0004](../../../docs/decisions/0004-reel-separate-topic-from-cardnews.md)).
(카드뉴스는 `make-cardnews`)

## 먼저 읽는다
[ADR-0010](../../../docs/decisions/0010-reel-format-hybrid-storyboard.md)(형식 권위) ·
`docs/REEL.md`(제작 지침) · `docs/REEL-SCRIPT.md`(스키마·포맷) ·
`docs/REEL-CTA-VARIANTS.md`(CTA) · `docs/VIDEO.md`(구현 함정)

## 형식 한 줄
**상황(영상)↔해설(칠판) 교차 6프레임 + CTA = 40초.** 영상 생성은 상황 3컷만(편당 $X).

## 실행 모드
순차 파이프라인 + **사람 승인 게이트 2개**. 각 단계는 `Agent`로 호출(**`model: "opus"`**),
데이터는 `output/drafts/{slug}/`에 파일로 넘긴다.

```
storyboard.json (reel-writer)
   → 계약 검사 + 스토리보드 PNG (make-storyboard.sh)
   → 👤 승인 게이트 ①  ← 여기까지 비용 0원
   → 장면 3장 + Kling 클립 3개 + 합성 (reel-designer)
   → 👤 승인 게이트 ②
```

🔴 **게이트 ①을 건너뛰지 않는다.** 지금까지 삽질의 원인이 "만들고 나서 판단"이었다.
승인 전에 크레딧을 태우면 되돌릴 수 없다.

## Phase 0: 컨텍스트 확인
- `output/drafts/{slug}/storyboard.json` 없음 → 초기 실행
- 있음 + "훅만/✅만 다시" → 해당 프레임만 재작성 후 `make-storyboard.sh` 재실행
- 있음 + "그림만 다시" → 해당 장면만 재생성 후 재합성
- 어느 모드인지 한 줄로 알리고 진행한다.

## Phase 1: 주제 선정
- `data/log.jsonl`에서 **최근 3편(`type: "reel"`)의 기둥·테마·질문**을 먼저 읽는다
- `docs/QUESTIONS.md`에서 그와 **다른 기둥의 질문**을 고른다
- ⚠️ **그날 카드뉴스가 쓴 서브토픽은 제외**(릴스는 별도 주제)
- 릴스에 유리한 주제: **대사로 재현 가능한 것**, 눈에 보이는 변화가 있는 것
- 릴스에 불리한 주제(개념 설명·수치 위주)는 카드뉴스로 돌린다

## Phase 2: 대본 (reel-writer)
- 출력: `output/drafts/{slug}/storyboard.json` — `REEL-SCRIPT.md §1` 스키마
- 7프레임 배분(§2)을 지킨다. 합계 34~42초
- CTA 변형은 `REEL-CTA-VARIANTS.md`에서 **직전 편 다음 순번**

## Phase 3: 계약 검사 + 스토리보드 (게이트 ①)
```bash
./scripts/make-storyboard.sh output/drafts/{slug}
```
- 렌더 **전에** 계약을 기계로 검사한다 — 실패하면 렌더까지 가지 않는다
- 통과하면 `storyboard.png`가 나온다.
  🔴 **`SendUserFile`로 그 PNG를 실제로 보낸다** (`display: "render"`).
  말로 요약하거나 경로만 알려주는 건 승인 게이트가 아니다 — 사용자는 **보고** 판정한다
- 여기서 반려되면 Phase 2로 되돌린다. **비용 0원**

## Phase 4: 장면 생성 (reel-designer)
- `kind: "situation"` 프레임 3개 → 참조 이미지로 세로 장면 생성
  ```bash
  ./scripts/gen-scene.sh {DIR}/scenes/cutN.png "<영문 장면>" brand/assets/character/milli-cut.png 9:16
  ```
- 생성 후 `Read`로 열어 화풍·팔다리 개수·글자 유무를 확인한다
- 🔴 밀리의 **노란 우비 + 빨간 장화**를 프롬프트에 매번 명시

## Phase 5: 클립 + 합성 (reel-designer)
- **Higgsfield CLI**(`/opt/homebrew/bin/higgsfield`)로 상황 3컷을 5초·9:16 클립으로.
  🔴 MCP가 아니다 — 커넥터 인증이 안 붙어 `.mcp.json`을 비웠다(2026-08-07).
  `higgsfield auth login`은 **사람이 1회** 해야 한다
- 모델 이름·파라미터는 로그인 뒤 `model list`로 실측한다. `reel-designer.md §2`의
  `[확인 필요]` 항목을 채우기 전에는 **명령을 지어내지 않는다**
- **태우기 전에 `generate cost`로 확인.** 상한 월 $X, 누계는 `docs/COST.md`
- ⚠️ **합성 스크립트는 아직 없다** — `scripts/_archive/`의 옛 파이프라인은 폐기됐다.
  1편은 수동 합성하고, 반복되는 단계가 드러나면 그때 스크립트로 굳힌다

## Phase 6: 자가 검수
`REEL.md §8`의 **사람 체크리스트**를 전부 통과해야 한다.
기계가 잡는 것은 Phase 3에서 이미 걸렀으니 여기서는 **눈으로만 볼 수 있는 것**을 본다:
화풍 드리프트 · 우비/장화 유지 · 부모 얼굴 클로즈업 · 선생님이 해설에만 · 중간 CTA가 스치듯인가

## Phase 7: 승인 게이트 ② (사람)
`output/drafts/{slug}/`에 `reel.mp4` · `storyboard.png` · `storyboard.json`을 남긴다.
🔴 **`SendUserFile`로 `reel.mp4`를 보낸다** — 요약만 쓰지 않는다.
요약(질문·테마·길이·CTA 변형)은 캡션으로 붙인다. 텔레그램이 설정돼 있으면 폰으로도 전송.
**자동 게시하지 않는다.** 게시 시 **인스타 앱에서 음원을 얹어야 한다**(API 불가).

## 제작 후 기록
`data/log.jsonl`에 한 줄 (`REEL.md §9` 형식) — 다음 편의 중복 판정 근거다.
성과(완주율·이탈 지점·팔로우/도달)는 `docs/SWIPE-FILE.md`에.

## 에러 핸들링
- 렌더·합성 실패 → **먼저 `docs/VIDEO.md`의 함정을 확인.** 새로 디버깅하지 말 것
- 계약 검사 실패 → 메시지가 위반한 ADR을 가리킨다. 그 문서를 읽고 고친다
- 자막 넘침 → `reel-writer`에게 축약을 되돌린다 (최대 2회, 그래도 넘치면 사용자 판단)
- Higgsfield 미인증/크레딧 소진 → `USER-TASKS.md` 안내 후 중단
- 실패한 산출물을 성공으로 보고하지 않는다

## 테스트 시나리오
- **정상**: "릴스 만들어줘" → 질문 제안 → storyboard.json → 계약 통과 → storyboard.png → 승인 →
  장면 3장 → 클립 3개 → mp4 → drafts
- **에러**: 중간 CTA를 빠뜨린 채 `make-storyboard.sh` 실행 → `중간 CTA가 0개` 로 **렌더 전 차단**
