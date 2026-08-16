---
name: make-reel
description: Little Tale 인스타 릴스/숏폼 영상을 만들 때 반드시 사용. "릴스 만들어줘", "숏폼 만들어줘", "영상 만들어줘", "릴스 다시/수정/재실행", "이 주제로 릴스" 등 영상 제작·재실행 요청이면 이 스킬로. 아이의 질문 → 장면 5~8컷 스토리보드(storyboard.json) → 승인 → 장면·클립 생성 → 합성까지 조율한다. 카드뉴스(make-cardnews)와는 다른 포맷이므로 혼동하지 말 것.
---

# make-reel — 릴스 제작 오케스트레이터

릴스는 **카드뉴스의 영상판이 아니다.** 별도 주제·별도 대본·별도 문법으로 만든다.
카드뉴스가 `TOPICS.md`의 **부모 고민**에서 출발한다면, 릴스는 `QUESTIONS.md`의 **아이의 질문**에서
출발한다([ADR-0004](../../../docs/decisions/0004-reel-separate-topic-from-cardnews.md)).
(카드뉴스는 `make-cardnews`)

## 먼저 읽는다
🔴 **`docs/REEL-GRAMMAR.md` 가 릴스 문법의 권위다** (`REEL.md` 를 갈음 · 2026-08-16) ·
[ADR-0010](../../../docs/decisions/0010-reel-format-hybrid-storyboard.md)(형식) ·
`docs/REEL-SCRIPT.md`(필드 사전) · `docs/REEL-CTA-VARIANTS.md`(CTA) · `docs/VIDEO.md`(구현 함정)

## 형식 한 줄
**전부 움직이는 장면 5~8컷 + CTA 엔드카드.** 제목 카드·칠판 해설 프레임은 폐기됐다.
🔴 **자막은 1종이다** — 검은 라운드 박스·흰 글씨·한 줄·**18자 이하**([REEL-GRAMMAR](../../../docs/REEL-GRAMMAR.md) §5 · 이식 규칙 `T11`).
말풍선·❌ 표시·선생님 말풍선을 쓰지 않는다. `make-storyboard.sh` 가 하드 실패시킨다.

## 🔴 역할 분담 — 누가 어디까지 하나 ([ADR-0016](../../../docs/decisions/0016-reel-handoff-three-outputs-capcut-audio.md))

| | 🤖 AI | 👤 주은님 |
|---|---|---|
| 주제·구성 | 질문 선정 · 구성 3안 | **택1** (게이트 ⓪) |
| 대본 | storyboard.json · 스토리보드 PNG | **승인** (게이트 ①) |
| 그림·영상 | 장면 생성 · Kling 클립 | — |
| 자막 | **굽는다** (자막 1종 `T11`) | — |
| 산출물 | `reel.mp4` · `clips/` · `reel.srt` **3종** | **승인** (게이트 ②) |
| 편집 | — | **CapCut** — 컷·트림·전환 |
| 🎵 음원 | — | **CapCut에서 넣는다** |
| 게시 | — | 인스타 앱 |

🔴 **음원은 CTA 문구가 아니라 CapCut에서 붙는다.** ADR-0006 원안(인스타 앱 트렌드 음원)을
ADR-0016이 갈음했다 — 포기한 것(트렌드 음원 도달 이점 · 저작권 안전)은 거기 적혀 있다.

🔴 **어느 버전을 올렸는지 기록한다** — `data/log.jsonl` 에 `edited: "as-is" | "capcut"`.
안 적으면 `T11`(자막 통일이 완주율을 올리나) 판정이 섞여서 무의미해진다.

## 실행 모드
순차 파이프라인 + **사람 승인 게이트 3개**. 각 단계는 `Agent`로 호출(**`model: "opus"`**),
데이터는 `output/drafts/{slug}/`에 파일로 넘긴다.

```
구성 3안 (reel-strategist)
   → 👤 승인 게이트 ⓪ — 어느 구성으로 갈지 택1
storyboard.json (reel-writer)
   → 계약 검사 + 스토리보드 PNG (make-storyboard.sh)
   → 👤 승인 게이트 ①  ← 여기까지 비용 0원
   → 장면 생성 + Kling 클립 + 자막 합성 (reel-designer)
   → 👤 승인 게이트 ②  ← mp4 · 클립 · SRT 3종
   → 👤 CapCut 손질 + 음원 → 인스타 게시
```

🔴 **게이트 ①을 건너뛰지 않는다.** 지금까지 삽질의 원인이 "만들고 나서 판단"이었다.
승인 전에 크레딧을 태우면 되돌릴 수 없다.

## Phase 0: 컨텍스트 확인
- `output/drafts/{slug}/storyboard.json` 없음 → 초기 실행
- 있음 + "훅만/착지만 다시" → 해당 컷만 재작성 후 `make-storyboard.sh` 재실행
  🔴 `meta.format` 을 바꾸라는 요청이면 **대본 전체를 다시 쓴다** (F1↔F2는 변형이 아니다)
- 있음 + "그림만 다시" → 해당 장면만 재생성 후 재합성
- 어느 모드인지 한 줄로 알리고 진행한다.

## Phase 1: 주제 선정
- `data/log.jsonl`에서 **최근 3편(`type: "reel"`)의 기둥·테마·질문**을 먼저 읽는다
- `docs/QUESTIONS.md`에서 그와 **다른 기둥의 질문**을 고른다
- ⚠️ **그날 카드뉴스가 쓴 서브토픽은 제외**(릴스는 별도 주제)
- 릴스에 유리한 주제: **대사로 재현 가능한 것**, 눈에 보이는 변화가 있는 것
- 릴스에 불리한 주제(개념 설명·수치 위주)는 카드뉴스로 돌린다

## Phase 1-5: 구성 3안 (reel-strategist) — 게이트 ⓪
- 출력: `output/drafts/{slug}/concepts.md` — **같은 질문을 다르게 푸는 3안** + 추천 1개
- 🔴 **대본이 아니다.** 형식(F1/F2) · 한 줄 요약 · 🎯**부모가 가져갈 것** · 장면 흐름 4줄 ·
  거울 자리 · 노리는 감정 · 약한 점
- 🔴 **사용자에게 3안을 그대로 보여주고 택1을 받는다.** 추천만 밀지 않는다 —
  첫 아이디어가 곧 최종안이 되는 걸 막으려고 만든 단계다
- 고른 안의 **한 줄 요약이 `meta.concept`**, **가져갈 것이 `meta.takeaway`** 가 된다 (둘 다 계약 필수)
- 🔴 **「가져갈 것」이 안 나오는 안은 약한 안이다.** 나머지는 *어떻게 만드나*이고 이것만이 *왜 만드나*다
- 여기서 되돌아가면 **질문 선정(Phase 1)까지** 갈 수도 있다. 비용 0원

## Phase 2: 대본 (reel-writer)
- 입력: **택1된 구성 1개.** 3안을 다 들고 가지 않는다
- 출력: `output/drafts/{slug}/storyboard.json` — `REEL-SCRIPT.md §1` 스키마
- **장면 5~8컷 + CTA 엔드카드.** 구간은 `seg`: H(훅) → P(약속) → B(본문)
- 🔴 **길이를 맞추지 않는다** — 34~42초 고정은 K15로 기각됐다
- 🔴 `meta.format`(F1 거울 재현 / F2 아이의 논리)을 **직전 편과 다르게** 고른다
- CTA 변형은 `REEL-CTA-VARIANTS.md`에서 **직전 편 다음 순번**

## Phase 3: 계약 검사 + 스토리보드 (게이트 ①)
```bash
./scripts/make-storyboard.sh output/drafts/{slug}
```
- 렌더 **전에** 계약을 기계로 검사한다 — 실패하면 렌더까지 가지 않는다.
  규칙 본문은 `scripts/check-storyboard.py`(테스트 `check-storyboard.test.sh`)
- 통과하면 `storyboard.png`가 나온다.
  🔴 **`SendUserFile`로 그 PNG를 실제로 보낸다** (`display: "render"`).
  말로 요약하거나 경로만 알려주는 건 승인 게이트가 아니다 — 사용자는 **보고** 판정한다
- 여기서 반려되면 Phase 2로 되돌린다. **비용 0원**

## Phase 4: 장면 생성 (reel-designer)
- 컷마다(`kind: "scene"`) 참조 이미지로 세로 장면 생성
  ```bash
  ./scripts/gen-scene.sh {DIR}/scenes/cutN.png "<영문 장면>" brand/assets/character/milli-cut.png 9:16
  ```
- 생성 후 `Read`로 열어 화풍·팔다리 개수·글자 유무를 확인한다
- 🔴 밀리의 **노란 우비 + 빨간 장화**를 프롬프트에 매번 명시

## Phase 5: 클립 + 합성 (reel-designer)
- **Higgsfield CLI**(`/opt/homebrew/bin/higgsfield`)로 컷마다 5초·9:16 클립을 만든다.
  🔴 MCP가 아니다 — 커넥터 인증이 안 붙어 `.mcp.json`을 비웠다(2026-08-07).
  `higgsfield auth login`은 **사람이 1회** 해야 한다
- 모델 이름·파라미터는 로그인 뒤 `model list`로 실측한다. `reel-designer.md §2`의
  `[확인 필요]` 항목을 채우기 전에는 **명령을 지어내지 않는다**
- **태우기 전에 `generate cost`로 확인.** 상한 월 $X, 누계는 `docs/COST.md`
- 자막 오버레이는 `./scripts/render-reel-frames.sh output/drafts/{slug}` 로 뽑는다
  (투명 PNG 1080×1920 · 대사 한 줄에 프레임 하나)
- ⚠️ **합성 스크립트는 아직 없다** — `scripts/_archive/`의 옛 파이프라인은 폐기됐다.
  1편은 수동 합성하고, 반복되는 단계가 드러나면 그때 스크립트로 굳힌다

## Phase 5-1: 🔴 자막 게이트 (기계 · 합성 전)
```bash
python3 scripts/check-render.py --reel output/drafts/{slug}
```
프레임을 **픽셀에서** 잰다 — 자막 박스가 규격 위치·높이·색인지(`T11` · `REEL-GRAMMAR` §5).
소스 게이트(Phase 3)는 글자수까지밖에 못 본다. **말풍선이 되살아났는지는 렌더에만 있다.**
🔴 **실패하면 합성으로 안 간다.** 클립을 태우기 전에 여기서 막는다.

## Phase 6: 자가 검수
`REEL.md §8`의 **사람 체크리스트**를 전부 통과해야 한다.
기계가 잡는 것은 Phase 3·5-1에서 이미 걸렀으니 여기서는 **눈으로만 볼 수 있는 것**을 본다:
화풍 드리프트 · 🔴 **우비/장화 유지**(클로즈업 컷에서 잘 바뀐다) ·
어른이 자막으로 말하지 않는가(얼굴은 보여도 된다 — 2026-08-16) ·
🔴 **클립 안에 모델이 구워 넣은 자막이 없는가**(Kling 산출물 결함 — `REEL-DIAGNOSIS` §2③)

## Phase 6-5: 편집 팩 3종 (ADR-0016)
```bash
python3 scripts/make-srt.py output/drafts/{slug}
```
`output/drafts/{slug}/` 에 **셋 다** 남긴다:
| 파일 | 무엇 | 쓰는 곳 |
|---|---|---|
| `reel.mp4` | 자막 박힌 완성본 | 그대로 올릴 수 있다 |
| `clips/` | 자막 없는 원본 클립 | CapCut에서 다시 편집 |
| `reel.srt` | 자막 문구 + 타이밍 초안 | CapCut에 얹어 문구를 안 다시 친다 |

⚠️ SRT 타이밍은 **대본 계획값**이다 — 실제 클립 길이와 다를 수 있으니 CapCut에서 맞춘다.

## Phase 7: 승인 게이트 ② (사람)
🔴 **`SendUserFile`로 `reel.mp4`를 보낸다** — 요약만 쓰지 않는다.
요약(질문·테마·길이·CTA 변형)은 캡션으로 붙인다. 텔레그램이 설정돼 있으면 폰으로도 전송.
**자동 게시하지 않는다.**

승인 뒤는 주은님 몫이다: **CapCut 손질 + 음원 → 인스타 게시.**
게시 후 `data/log.jsonl` 에 `edited: "as-is" | "capcut"` 을 남긴다 — 안 적으면 `T11` 판정이 섞인다.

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
  장면 생성 → 클립 → 자막 게이트 → mp4 → drafts
- **에러**: 직전 편과 같은 `format` 으로 `make-storyboard.sh` 실행 → `S12 직전 편도 F1` 로 **렌더 전 차단**
