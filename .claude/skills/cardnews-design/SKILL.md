---
name: cardnews-design
description: Little Tale 카드뉴스를 예쁘고 브랜드 일관되게 이미지로 렌더할 때 반드시 사용. 슬라이드 카피가 준비돼 이미지(PNG)로 만들거나, 카드뉴스 비주얼/레이아웃/디자인을 다루거나, "카드뉴스 예쁘게", "슬라이드 이미지 뽑기", "디자인 입히기" 요청이면 이 스킬로. brand/templates/cardnews.html 템플릿과 tokens.css 규격을 강제해 매번 같은 시리즈처럼 보이게 한다. cardnews-designer 에이전트의 주력 스킬.
---

# cardnews-design — 카드뉴스 비주얼 품질 (코드로 고정)

## 왜 이 스킬인가
카드뉴스가 예뻐야 팔로우가 된다. 예쁨을 감(感)에 맡기면 매번 흔들린다. 그래서 **디자인을
템플릿+토큰으로 고정**하고, 카피만 갈아끼운다. 결과: 모든 카드가 한 시리즈처럼 보이고 = 브랜드 각인.

## 절대 규칙 (BRAND.md·CLAUDE.md에서)
- 색은 `brand/tokens.css` 변수만 쓴다. **하드코딩 색상 금지.** 새 무드가 필요하면 토큰을 먼저 추가.
- 텍스트는 안전 여백(`--safe`) 안. 슬라이드당 **한 메시지.**
- 마지막 1장만 `cta`. 제품 언급은 cta의 `soft`에서만. 어투는 해요체.
- 대비 확보: 옅은 파스텔 배경 위 옅은 텍스트 금지.

## 입력
`content-strategist`+`cardnews-writer`가 만든 슬라이드 카피 (JSON 또는 표). 각 슬라이드:
`type(hook|body|cta)`, `bg(cream|lilac|mint|peach|sky)`, 그리고 type별 텍스트 필드.

## 절차

### 1. 슬라이드 데이터 구성
`brand/templates/cardnews.html`의 `SLIDES` 배열 스키마에 맞춰 데이터를 만든다.
- `hook{headline, sub?}` · `body{kicker?, title, text?}` · `cta{title, follow, soft}`
- 줄바꿈은 `\n`. cta의 `soft` 안 `[[강조]]`는 액센트 색으로 렌더됨(예: `[[프로필 링크]]`).
- 무드 배치 원칙: 후킹=lilac/sky로 시선 끌고, 전개=cream/mint로 차분히, cta=peach로 따뜻하게 마무리(고정 아님 — 주제 톤에 맞춰 조정).

### 2. 렌더 (로컬 서버 + headless Chrome, 검증된 방식)
브라우저 프리뷰/‑devtools MCP는 외부 폴더를 정적 스냅샷으로 열거나 프로파일 충돌이 나므로,
**로컬 서버 + headless Chrome CLI**가 검증된 기본 경로다.

**a. 카피 주입**: 카피를 `SLIDES` 배열로 만들어 템플릿에 넣는 방법 2택 —
- (권장) 템플릿을 그대로 두고, 슬라이드 데이터를 `_workspace/{slug}/03_slides.json`에 저장한 뒤
  템플릿의 `SLIDES = [...]` 부분만 그 내용으로 교체한 **작업본**을 `_workspace/{slug}/render.html`로 복사.
  (원본 `brand/templates/cardnews.html`는 훼손 금지.)
- render.html은 `<link rel="stylesheet" href="/tokens.css">`가 서버 루트에서 풀리도록 서버를 `brand/`에서 띄운다.

**b. 서버 (백그라운드)**:
```bash
cd ~/dev/little-tale-marketing/brand && python3 -m http.server 4599
```

**c. 슬라이드별 캡처** — `?only=N`으로 한 장만 1080×1080 뷰포트에 꽉 차게 렌더한다.
Chrome이 스크린샷 후 자동 종료 안 하는 경우가 있어 `perl alarm`으로 감싼다(macOS엔 `timeout` 없음):
```bash
CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
OUT="~/dev/little-tale-marketing/output/drafts/{slug}"; mkdir -p "$OUT"
N=$(SLIDES 개수)
for i in $(seq 0 $((N-1))); do
  rm -rf /tmp/lt-shot-$i
  perl -e 'alarm 20; exec @ARGV' "$CHROME" --headless=new --no-sandbox --disable-gpu \
    --no-first-run --no-default-browser-check --disable-extensions --hide-scrollbars \
    --force-device-scale-factor=1 --window-size=1080,1080 --user-data-dir=/tmp/lt-shot-$i \
    --screenshot="$OUT/slide-$i.png" \
    "http://localhost:4599/{slug}/render.html?only=$i" >/dev/null 2>&1   # 또는 templates/cardnews.html
done
ls -la "$OUT"   # 파일이 다 생겼는지 = 산출 증거
```
> **증거는 실제 렌더된 PNG 파일.** Read 도구로 몇 장 열어 눈으로 확인한다. "코드가 맞아 보임"은 증거 아님.
> 폰트(Jua·Gowun Dodum)는 Google Fonts에서 로드되므로 `--virtual-time-budget=4000`으로 웹폰트 로딩을
> 기다린 뒤 캡처한다(없으면 시스템 폰트로 폴백돼 브랜드가 깨진다). 서버가 이미 떠 있으면 재사용.

### 3. 자가 검수 (넘기기 전)
- [ ] 슬라이드마다 텍스트가 안전 여백 안, 잘림/넘침 없음
- [ ] 대비 충분(제목이 또렷)
- [ ] 마지막 1장만 cta, 제품은 soft에서만, 해요체
- [ ] 전체가 한 시리즈로 보임(폰트·여백·컬러 일관)
- [ ] 브랜드마크(Little Tale) 모든 장에 노출

문제가 있으면 SLIDES 데이터나 tokens를 고쳐 **다시 렌더**한다. 텍스트가 길어 넘치면
카피를 줄이도록 `cardnews-writer`에게 되돌린다(디자인이 카피를 늘리지 않는다).

## 출력
`output/drafts/{주제-slug}/` 폴더에 `slide-0.png … slide-N.png` + `slides.json`(원본 데이터).
승인 게이트로 넘긴다 — 사람이 보고 `output/approved/`로 옮긴다.

## 진화
새 레이아웃(예: 인용형·통계형)이 반복 필요하면 템플릿에 슬라이드 `type`을 추가하고 여기에 규칙을 적는다.
성과 좋은 무드/레이아웃 조합은 `docs/SWIPE-FILE.md`에 기록.
