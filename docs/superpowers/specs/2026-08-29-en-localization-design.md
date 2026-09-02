# 릴스 영문화 파이프라인 — 설계

> 2026-08-29 · 브랜치 `feat/en-localization` · 승격 예정 ADR — **번호는 T14 에서 `git log --all` 로 다시 센다** (2026-08-29 02:48 이후 다른 세션이 0137·0138 을 가져갔다)
> 목적: 영문 인스타 계정(Buffer 2번째 채널)용으로 **기존 릴스를 미국 부모용 영어로 다시 낸다.**
> 🔴 이건 «번역»이 아니다 — **텍스트 레이어만 다시 굽는 일**이다. 근거는 §2.

---

## 1. 범위

**한다**
- 사용자가 **지정한** 릴스 폴더 하나를 받아 영문판 한 편을 만든다 (`output/en/{슬러그}`).
- 자막·판·연구 카드·착지·CTA·커버 제목 · 영어 음성 · 캡션 · 첫 댓글 · 영문 채널 적재.

**안 한다**
- 편 **선정**. 사용자가 정한다 (2026-08-29 사용자 확정 — 「내가 어떤 릴스를 영문화할 것인지는 정해줄거야」).
  따라서 앞단에 «이식 가능성» 자동 게이트를 **넣지 않는다.**
  값싼 안전장치 하나만 둔다: 지정된 편의 전제가 미국 부모에게 안 서면(한글 떼기·유치원
  적응·한국 나이 등) **작가가 멈추고 보고한다.** 조용히 다른 얘기로 바꾸지 않는다.
- 그림·클립·음악 재생성 (§2).
- 카드뉴스 영문화. 릴스만.

**확정된 전제** (2026-08-29 사용자 선택)
- 영어 종류 = **미국 영어**. kindergarten · preschool · diaper · mom.
- 음성 = **영어 TTS 를 새로 굽는다.** 자막만 가는 판은 안 만든다.

---

## 2. 실측으로 확인한 전제 — 그림에 한국어가 한 글자도 없다

`scripts/scene-prompt.py:67`·`:157` 이 그림 안의 글자를 **전면 금지**한다:

> `· No text, letters, numbers, UI, arrows or logos anywhere in the picture.`

유일한 예외(펼친 그림책 한 줄)조차 모델이 쓰지 않는다 — 마젠타 판만 그리게 하고 진짜
폰트로 얹는다(`scripts/overlay-page-text.py`). 이 레포는 «글자는 폰트가, 그림은 모델이»로
이미 갈라져 있다.

### 2-1. 그대로 재사용 (비용 0원)

| 자산 | 왜 언어 무관인가 |
|------|-----------------|
| `scenes/*.png` | 글자 금지 (위) |
| `clips/*.mp4` | 같은 그림에서 파생 · 구워진 자막 없음 |
| `bgm.mp3` · `ambience.mp3` · foley | 무가사 |
| `faces/` · `cast-sheet.png` · `refmap.json` | 배우 고정 — 같은 배우가 두 계정에 선다 |

편당 제일 비싼 것(Kling 클립 $X + 장면 생성)이 **0원**이 된다.

### 2-2. 다시 만들 것

`storyboard.json` 텍스트 필드 전부 → `frames/` → `voice/` → `reel.mp4` · `reel.srt`
→ `caption.txt` · `comment.txt` · `cover.png`.

### 2-3. 타이밍이 공짜로 풀린다 — 단, 5초 상한

`scripts/compose-reel-v2.sh:13` — **「길이는 목소리가 정한다」**. `storyboard.sec` 은 예산
검사용이고 실제 길이는 «그 줄을 읽는 데 걸린 시간 + 숨»이다. 영어가 길든 짧든 타임라인이
자동으로 다시 잡힌다.

🔴 제약 하나: **클립은 5초다**(Kling). 한 줄이 5초를 넘으면 클립이 모자란다.
정지 그림 + 켄번즈 편(`stills-to-clips.sh`)은 그 제약이 **없다** → 파일럿은 그쪽에서 고른다.

---

## 3. 아키텍처

### 3-1. 폴더 — 기존 스크립트를 한 줄도 안 고치는 배치

```
output/en/{ko-슬러그}/
  storyboard.json      영문 대본
  brief.skeleton.json  슬롯 예산 (기계 생성 · 한국어 문장 없음)
  brief.en.md          Pass A 산출 — «각 줄이 하는 일» (영어)
  source.json          원본 폴더 · 파생 시각 · 원본 clip 해시 · en_title
  frames/  voice/  reel.mp4  reel.srt
  caption.txt  comment.txt  cover.png
  scenes  → ../../drafts/{ko-슬러그}/scenes      (심볼릭 링크)
  clips   → ../../drafts/{ko-슬러그}/clips       (심볼릭 링크)
  bgm.mp3 · ambience.mp3 → 같은 방식
```

`render-reel-frames.sh` · `compose-reel-v2.sh` · `gen-voice*.py` 는 전부 `$DIR` 아래만
본다. 링크를 걸어두면 **인자만 바꿔서 그대로 돈다.** 새 합성 경로를 만들지 않는다.

**왜 `output/drafts/` 밑이 아닌가**: `output/drafts/*` 를 훑는 스크립트
(`recent-reels.py` · `check-deleted.py` · `next-slot.py` · `ship-check.sh`)가 영문판을
«또 하나의 한국 편»으로 세면 안 된다. 큐도 채널이 둘이라 갈려야 한다.

**왜 폴더 이름이 한국어 슬러그 그대로인가**: 1:1 이름이면 추적이 공짜다. 영문 제목은
`source.json` 의 `en_title` 이 든다. (한글 경로는 이 레포의 기본값이고 `scripts/_repo_files.py`
가 이미 처리한다 — CLAUDE.md §9.)

### 3-2. 데이터 흐름

```
output/drafts/{ko}          사용자가 지정
   │
   ├─ derive-en.sh ────────► output/en/{ko}/  (링크 + source.json)
   ├─ en-brief.py ─────────► brief.skeleton.json   (슬롯·초 예산 · 장면 경로)
   │
   ├─ [Pass A] en-brief ───► brief.en.md            한국어를 읽는 **마지막** 지점
   ├─ [Pass B] en-writer ──► storyboard.json        한국어를 **안 본다**
   ├─ [Pass C] humanizer ──► storyboard.json        translationese 제거
   ├─ [심판]  en-referee ──► 이진 판정              한국어를 **안 본다**
   │
   ├─ check-storyboard.py --lang en
   ├─ render-reel-frames.sh  →  frames/
   ├─ gen-voice-onetake.py   →  voice/
   ├─ compose-reel-v2.sh     →  reel.mp4
   ├─ make-srt.py            →  reel.srt
   ├─ make-caption.py --lang en → caption.txt · comment.txt
   └─ publish-buffer.sh --lang en → Buffer 영문 채널
```

---

## 4. 직역을 «못 하게» 만드는 3패스

한 에이전트가 한국어 문장을 보면서 영어를 쓰면 **반드시** 직역이 나온다 — 어순·생략·조사가
뼈대에 남는다. 그래서 본 작가는 한국어를 **아예 안 본다.**

| 패스 | 에이전트 | 입력 | 출력 | 규율 |
|------|---------|------|------|------|
| **A 해체** | `en-brief` | 한국어 `storyboard.json` + `brief.skeleton.json` | `brief.en.md` | 컷마다 **«이 줄이 하는 일»만** 영어로 적는다 — `hook declaration` / `item call` / `reversal` / `landing`. **문장을 옮기지 않는다.** 편 전체의 insight·ask·감정 곡선, 그리고 줄마다 초 예산. |
| **B 작문** | `en-writer` | `brief.en.md` + `scenes/*.png` **실물** + `docs/EN-VOICE.md` | 영문 `storyboard.json` | 영어로 **처음부터** 쓴다. 한국어 원본 접근 금지. |
| **C 다듬기** | `humanizer` 스킬 | B 결과 | 최종 | AI 티 · em dash 남용 · rule of three · 수동태 제거. |

**심판 `en-referee` 도 한국어를 안 본다.** 영어 대본만 산문으로 이어 읽고 이진 판정:
1. 미국 부모가 쓴 글로 읽히는가 (calque · translationese 가 있는가)
2. 어투가 한 편 안에서 흔들리지 않는가
3. 새로 아는 것 한 줄이 있는가 (SUBSTANCE 내용 3문의 영문판)
4. 낙차가 대사에 있는가

인용 없는 실패는 무효, 리라이트는 금지 — `reel-referee` 와 같은 규율.

🔴 **역번역 대조는 쓰지 않는다.** 직역일수록 역번역이 깨끗하게 맞는다 — 신호가 뒤집힌다.

---

## 5. 영문 규격 — 해요체의 빈자리

절대룰 1(해요체)은 영문 계정에서 **강제할 대상이 없다.** 규격을 새로 쓴다.

### 5-1. `docs/EN-VOICE.md` (새 문서 · 영문 어투의 유일한 권위)

- 2인칭 · **contraction 필수** (`you're` · `don't` · `it's`) — 없으면 즉시 stiff 하다
- 자막 한 줄 = 한 문장 · 12단어 이하
- 금지 오프너: `As a parent,` · `In today's world,` · `It's important to` · `Studies show`
- 훈계형 명령 금지 (`You should…`) → 관찰형 (`Most kids do this because…`)
- 미국 철자·용어 (kindergarten · preschool · diaper · mom · daycare)
- 배우 이름 표기 고정: 밀리 → **Millie** · 엄마 → **Mom** · 아빠 → **Dad** (🔴 2026-08-31 사용자 확정)
- 제품·가격 규칙은 한국판 그대로 (절대룰 2·5).

### 5-2. 검사기 — **포크하지 않고 `--lang` 으로 가른다**

🔴 `check-storyboard-en.py` 를 새로 만들면 규칙이 조용히 갈린다. 이 레포는 그 사고를 이미
겪었다 — CLAUDE.md §9 ③「렌더가 아는 타입과 검사기가 아는 타입이 갈려 검사기가 **헛돌았다**」.

그래서:

```
scripts/check-storyboard.py   --lang {ko|en}    기본 = meta.lang (§5-3)
scripts/check-comment.py      --lang {ko|en}
scripts/make-caption.py       --lang {ko|en}
scripts/make-srt.py           --lang {ko|en}
scripts/_locale_ko.py · scripts/_locale_en.py   언어별 상수·어휘 표
```

**규칙 본체는 공유하고 표만 갈아끼운다.**

| 언어 무관 (그대로) | 언어별 (`_locale_*.py` 로 이동) |
|---|---|
| 컷 수 · 초 예산 · `TOTAL_MAX` | 어미 판정 (해요체 / contraction) |
| seg 순서 · 리스트 항목 수 · 착지 종류 | 서수 낱말 (`첫째` / `First,`) |
| 화자 일관성 · 클립 5초 · 안전여백 | 자막 폭 상수 (§6) · 음성 회귀 (§7) |
| 이모지 개수 · 해시태그 금지 | 문장 부호 · 훅 문형 · 금지 오프너 |

### 5-3. 🔴 언어의 단일 진실 = `storyboard.meta.lang`

`--lang` 플래그를 여섯 군데에 손으로 넘기면 **언젠가 하나가 어긋난다.** 그리고 어긋나도
안 터진다 — 영문 대본을 한국어 규칙으로 검사하면 «실패»가 아니라 **헛돈다**(CLAUDE.md §9).

→ `storyboard.json` 에 **`meta.lang: "ko" | "en"`** 을 둔다. 이것이 템플릿(`lang` 속성)·
  검사기·음성 회귀·자막 폭·캡션 문법·Buffer 채널의 **하나뿐인 출처**다.
  `--lang` 플래그는 **덮어쓰기용**이고 기본값은 항상 `meta.lang` 이다.
  `meta.lang` 이 없으면 `ko` (기존 편 전부가 그렇다 — 마이그레이션 0건).

`check-harness.py` 가 이 계약을 본다: `meta.lang` 을 **쓰는 쪽**(`en-writer`)과
**읽는 쪽**(위 다섯) 중 하나라도 빠지면 보고한다.

---

## 6. 조판 캘리브레이션 — 🔴 실측 없이 상수를 쓰지 않는다 (절대룰 7)

### 6-1. `word-break: keep-all` 은 영어에서 **틀린 규칙**이다

`brand/reel-frame.css` 에 16곳 있다. 한글에서는 낱말 중간을 안 끊는 규칙이지만, 영어는
**단어 사이에서 끊어야** 한다. 안 풀면 긴 문장이 한 줄로 흘러 넘친다.

### 6-2. 폰트 = **Quicksand**

`brand/tokens.css:65` 의 `--font-display: "Jua", "Quicksand"` — Quicksand 는 이미 브랜드
라틴이고 Jua 와 같은 둥근 지오메트릭 결이다. **새 폰트를 들이면 두 계정이 같은 브랜드로
안 읽힌다.** 자막·제목 = Quicksand 600/700, 본문 = 400.

### 6-3. 두 개의 폭 상한이 **둘 다** 다시 재야 한다

| 상한 | 지금 | 성격 | 영문에서 |
|------|------|------|---------|
| `CAP_WIDTH_MAX = 27.0` (`check-storyboard.py:61`) | 픽셀 실측 | «한글 한 자» 단위 · `CAP_W_LATIN=0.55` 는 **Gowun Dodum/Jua 의 라틴** 비율 | Quicksand 로 바뀌므로 **재측정** |
| `CAP_WIDTH_VOICED` (`:163`) | `(2.5 − SPEECH_B) / SPEECH_A` | **회귀 파생** — 2.5초 자리에 들어가는 글자량 | 영어 TTS 회귀가 없으므로 **재측정** (§7) |

### 6-4. 🔴 공유 파일 충돌 — 조율이 필요하다

`brand/reel-frame.css` 와 `brand/templates/reel-frame.html` 은 **지금 다른 세션이 만지고
있다**(본 체크아웃에 `M` 으로 떠 있음). CLAUDE.md §2 — 남의 미커밋 변경을 고치지 않는다.

→ 영문 규칙은 **덧대는 파일** `brand/reel-frame-en.css` 에 쓰고, 공유 템플릿 수정은
  «`lang` 속성 + 조건부 `<link>`» **두 줄로 최소화**한다. 그 두 줄을 넣기 전에
  `ListAgents` → `SendMessage` 로 해당 세션에 알린다.

---

## 7. 음성 캘리브레이션

### 7-1. `brand/acting-map.en.json`

persona 지시가 지금 한국어다 — `"일곱 살 여자아이가 혼잣말하듯"`. 영어 TTS 에 한국어
스타일 프롬프트를 주면 톤이 안 붙는다. 영어로 다시 쓴다.

### 7-2. 🔴 속도를 물려받지 않는다

`VOICE_SPEED = 1.25` (`check-storyboard.py:113`)는 **한국어 실측값**이다. 파일 주석 자체가
「비율 환산은 틀렸다 — 쓰는 속도에서 **직접 잰 값**만 쓴다」고 못 박아 뒀다(2026-08-23 실측:
비율 환산을 믿었다가 예측 25.3초 vs 실측 31.7초).

→ `_locale_en.py` 에 `SPEECH_CAL_EN` 을 두고, **첫 편을 굽고 나서 실측 회귀를 채운다.**
  그전까지는 어림값 + 경고(기존 fallback 과 같은 방식)로 돌린다. 재측정은 음성 파일이
  이미 있으므로 0원이다.

### 7-3. 배역 보이스 — 사람 게이트 1회

child · parent · teacher 3종의 영어 보이스를 **청음으로 확정**한다. 여기만 사람이 필요하다.
한국어 보이스가 영어를 읽으면 억양이 샌다.

---

## 8. 캡션 · 첫 댓글

- 구조는 `docs/CAPTION-COMMENT.md` 골격을 그대로 쓴다(A3 독자 호명 · A7 연구 한 문단 ·
  B2~B5). **형태만** 영어로 다시 정의한다(`_locale_en.py`).
- 🔴 **연구 인용은 원본이 영어라 오히려 세진다** — `(Frazier et al., Child Development, 2009)`
  를 그대로 쓴다. 한국어 번역을 거치며 흐려졌던 표현이 원문으로 돌아간다.
- 해시태그: 한국 계정 규칙(금지)을 **일단 그대로 물려받는다.** 영문 인스타 관행은 다르지만
  추측으로 뒤집지 않는다 — 뒤집으려면 실측 근거로 ADR 을 쓴다(§11).
- 계정 정체성 문구(「매일 밤 한 장, 리틀테일」)의 영문판이 필요하다 → §11.

---

## 9. Buffer — 🔴 여기가 제일 위험하다

`scripts/publish-buffer.sh:176` 은 채널을 자동조회할 때 **첫 인스타그램 채널**을 집는다:

```
[.data.channels[]? | select(.service|ascii_downcase|test("instagram"))][0].id
```

계정이 둘이 되는 순간 영문 편이 **한국 계정 큐에 꽂히고 에러가 안 난다** — CLAUDE.md §9
의 「안 터지고 조용히 틀리는」 자리다.

**막는 방법**
1. `.env` 에 `BUFFER_CHANNEL_ID_EN` 을 못 박는다.
2. `publish-buffer.sh` 가 **폴더 경로와 `storyboard.meta.lang` 이 일치하는지 먼저 본다.**
   (`output/en/` ↔ `en` · `output/drafts/` ↔ `ko`). 어긋나면 **거절**한다 —
   둘 중 하나만 보면 «영문 폴더에 든 한국어 대본»을 못 잡는다.
3. `en` 이면 `BUFFER_CHANNEL_ID_EN` 을 **요구**한다. 자동조회(첫 인스타)로 폴백하지
   **않고 거절**한다. `ko` 는 지금 동작을 그대로 둔다(회귀 0).
4. `--dry-run` 페이로드에 채널 ID 와 언어를 같이 찍어 사람이 눈으로 본다.

큐 슬롯(`next-slot.py`)도 채널별로 갈려야 한다 — 지금은 한 큐 가정이다.

---

## 10. 파일 계약 · 검증

### 10-1. `check-harness.py` `CONTRACTS` 에 등록할 새 중간 산출물

| 파일 | 쓰는 쪽 | 읽는 쪽 |
|------|--------|--------|
| `output/en/*/source.json` | `derive-en.sh` | `publish-buffer.sh` · 감사 |
| `output/en/*/brief.skeleton.json` | `en-brief.py` | `en-brief` 에이전트 |
| `output/en/*/brief.en.md` | `en-brief` 에이전트 | `en-writer` 에이전트 |

### 10-2. 검증 전략

1. **캘리브레이션 게이트** — §6-3 · §7-2 의 상수를 실측으로 채우기 전에는 파일럿을 안 굽는다.
2. `check-storyboard.py --lang en` 통과 · `check-render.py --reel` 픽셀 게이트 통과
   (안전여백·자막 넘침은 언어 무관 — 폭 상수만 영문값).
3. `en-referee` 이진 판정 통과.
4. **완성본을 확대·전수로 본다** — 썸네일·표본 검수는 세 번 놓쳤다.
5. Buffer `--dry-run` 으로 **채널 ID 를 눈으로 확인**한 뒤 사용자 승인 → 적재.
6. 기존 한국어 경로가 **하나도 안 바뀌었는지** 회귀 확인 (`--lang` 기본값 = ko).

### 10-3. 파일럿 선정 기준

**정지 그림 + 켄번즈 편**에서 고른다 (예: `output/drafts/2026-08-25-잘크는신호`).
Kling 클립 편은 한 줄이 5초를 못 넘는데(§2-3) 영어 길이가 어디로 튈지 모른다 — 첫 편에서
«번역 품질»과 «타이밍 초과» 두 문제를 동시에 만나지 않는다.

---

## 11. 미결 — 사용자에게 물을 것

🔴 **언제 묻는지가 중요하다.** U2·U3 는 Pass B 가 첫 문장을 쓰기 전에 있어야 한다 —
나중에 바꾸면 대본·프레임·음성을 통째로 다시 굽는다.

| # | 결정 | 언제 | 왜 |
|---|------|------|-----|
| ~~U2~~ | ✅ **확정 (2026-08-31)** — `Turning what's on your kid's mind into stories.` / `One insight every night.` | 완료 | CTA·프로필·캡션이 전부 여기서 파생된다 |
| ~~U3~~ | ✅ **확정 (2026-08-31)** — Millie / Mom / Dad | 완료 | 편이 쌓이면 못 바꾸는 자리였다 |
| **U4** | 배역별 영어 보이스 3종 | 🔴 **음성 굽기 전** | 청음이 필요하다 (§7-3) · 한국어 보이스가 영어를 읽으면 억양이 샌다 |
| U1 | 영문 계정 핸들 · 프로필 링크 | 적재 전 | 계정이 아직 Buffer 에 연동 전 · 캡션 서명에만 쓰인다 |
| U5 | 해시태그 | 나중 | 실측 없이 안 뒤집는다 (§8) — 지금은 «금지» 그대로 |

U1 이 늦어도 파일럿은 돈다(서명 한 줄이 자리표시자로 남는다). **U4(영어 보이스)만 남았다** — U2·U3 는 2026-08-31 확정.

---

## 12. ADR 로 승격할 결정

되돌리기 비용이 큰 것 셋:

1. **산출물 위치 = `output/en/{ko-슬러그}` + 심볼릭 링크** (§3-1) — 편이 쌓이면 못 옮긴다.
2. **검사기를 포크하지 않고 `--lang` 으로 가른다** (§5-2) — 포크했다가 되돌리면 규칙이 갈린 채로 남는다.
3. **영문 서체 = Quicksand** (§6-2) — 편이 쌓이면 브랜드가 갈린다.
