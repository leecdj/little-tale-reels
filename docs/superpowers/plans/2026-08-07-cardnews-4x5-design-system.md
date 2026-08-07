# 카드뉴스 4:5 전환 + 폼 보강 구현 계획

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 카드뉴스 캔버스를 1080×1080에서 1080×1350(4:5)으로 바꾸고, 기존 폼을 유지한 채 2·3·7장만 보강해 매 편이 달라 보이게 한다.

**Architecture:** `brand/tokens.css`의 `--canvas` 하나를 `--canvas-w`/`--canvas-h`로 쪼개는 것이 전환의 축이다. 템플릿은 그 변수만 참조하므로 레이아웃 CSS를 대부분 건드리지 않는다. 폼 보강 3건은 기존 타입 CSS에 규칙을 **더하는** 방식이고, 질감 축은 `<body>`의 클래스로 얹는다. 검증은 새 스크립트 없이 `check-render.py`·`check-slides.py`를 확장한다.

**Tech Stack:** HTML/CSS(브라우저 내장만) · python3 표준 라이브러리 + Pillow · headless Chrome · bash. **Node/npm 없음, 빌드 단계 없음.**

**설계 원본:** [`docs/specs/2026-08-07-cardnews-design-system-design.md`](../../specs/2026-08-07-cardnews-design-system-design.md)

## Global Constraints

- **Node/npm 없다.** bash · jq · curl · python3 stdlib(+Pillow) · ffmpeg · headless Chrome이 전부다. 설치 금지
- **테스트 프레임워크 없다.** 검증은 `scripts/<이름>.test.sh` 실행 기반 (관례: `t()` 헬퍼 · mktemp 픽스처 · FAIL 카운터 · 종료코드)
- **"코드가 맞아 보임"은 증거가 아니다** — 렌더된 PNG를 **눈으로 본다**
- **폰트 2종 고정**: Jua(제목·버튼) + Gowun Dodum(그 외). **3종째 추가 금지**
- 🔴 **액센트는 주황(코랄) `--accent` 하나 + 형광 노랑 `#FFE68A` 하나.** 대화 말풍선은 **부모=주황 배경/흰 글씨, 아이=흰 배경**(`.bub.parent`/`.bub.kid`). 파랑을 액센트로 쓰지 않는다
- 🔴 **기존 타입 스타일 9종을 지우지 않는다.** 이 계획은 **확장**이지 대체가 아니다. `stat`(주황 초대형 중앙정렬)·`compare`(분홍 `#FDECEA` / 초록 `#E9F6EC`)는 **변경 금지**
- 🔴 **브랜드마크는 좌상단 알약, 1장·8장 제외 전 장.** 내용은 `Little Tale <span>· 동화를 만드는 아이</span>` (`cardnews.html:402` 정본)
- 🔴 **캐릭터 일러스트가 8장 중 최소 4장**에 들어가야 한다 (기존 편과 같은 수준)
- 🔴 **`cover` 타입은 폐기됐다(2026-08-06).** 1장은 `hook` 팝업북 고정. `slide1_style`/1장 번갈기 규칙을 코드·주석·문서 어디에도 되살리지 않는다
- **페이지 번호 없음** · 팔레트 세트는 편마다 P1~P4 중 하나(직전 편과 다르게)
- **팩트 추측 금지.** 돌리지 않은 것을 돌렸다고 쓰지 않는다

## 🔴 커밋 규칙 — 이 저장소 특유

작업 트리에 **다른 세션의 미커밋 변경이 상시 20개 이상** 쌓여 있다. `git add <파일>`은 그 파일의 **기존 미커밋 변경까지 통째로** 스테이징한다. 2026-08-06에 이 사고가 실제로 났고, 사용자가 "무관한 변경을 내 커밋에 섞지 않는다"고 판정했다.

**태스크를 시작하기 전에 반드시 확인한다:**

```bash
git status --porcelain <대상파일>
```

- 출력이 **비어 있으면(깨끗)** → 커밋해도 된다
- `M`(수정됨) 또는 `??`(미추적)이면 → **커밋하지 않는다.** 작업 트리에만 남기고 리포트에 명시한다
- `git add -A` / `git add .` / `git commit -am` **절대 금지**

이 계획 작성 시점(2026-08-07)의 상태:

| 파일 | 상태 | 커밋 |
|---|---|---|
| `.claude/agents/cardnews-designer.md` | 깨끗 | ✅ 가능 |
| `docs/BRAND.md` | 깨끗 | ✅ 가능 |
| `brand/tokens.css` | 깨끗 | ✅ 가능 |
| `brand/templates/cardnews.html` | `M` | ❌ |
| `scripts/check-render.py` · `check-render.test.sh` | `??` | ❌ |
| `scripts/check-slides.py` · `check-slides.test.sh` | `??` | ❌ |
| `.claude/skills/cardnews-design/SKILL.md` | `M` | ❌ |
| `docs/DESIGN-STANDARD.md` | `M` | ❌ |
| `scripts/gen-scene.sh` | `M` | ❌ |

**상태는 바뀔 수 있으니 태스크마다 직접 확인하라.** 커밋 못 하는 파일은 리뷰를 커밋 range 대신 사전 스냅샷 대비 diff로 한다.

## 파일 구조

| 파일 | 이 계획에서의 책임 |
|---|---|
| `brand/tokens.css` | `--canvas` → `--canvas-w`/`--canvas-h`/`--safe-x`. **전환의 유일한 축** |
| `brand/templates/cardnews.html` | 캔버스 변수 참조 · 질감 클래스 · 폼 보강 3건 · 죽은 코드 삭제 |
| `scripts/check-render.py` | 치수 검사 1080×1350 · 좌우 안전영역 침범 검사(신규 R6) |
| `scripts/check-render.test.sh` | 위 검사의 회귀 테스트 |
| `scripts/check-slides.py` | `meta.json`의 `texture` 필드 검사(A6) |
| `scripts/check-slides.test.sh` | A6 회귀 테스트 |
| `.claude/skills/cardnews-design/SKILL.md` | 렌더 명령의 `--window-size` |
| `.claude/agents/cardnews-designer.md` | 질감 선택 지시 |
| `docs/DESIGN-STANDARD.md` | 규격 정본 갱신 |

---

## Task 1: 캔버스를 4:5로 (토큰 + 템플릿)

**Files:**
- Modify: `brand/tokens.css:45`
- Modify: `brand/templates/cardnews.html:13` · `:17`
- Modify: `.claude/skills/cardnews-design/SKILL.md` (렌더 `--window-size`)

**Interfaces:**
- Produces: CSS 변수 `--canvas-w: 1080px` · `--canvas-h: 1350px` · `--safe-x: 34px`
- Produces: 모든 `.slide`가 1080×1350으로 렌더된다

- [ ] **Step 1: 현재 상태를 스냅샷으로 남긴다 (되돌릴 근거)**

```bash
mkdir -p _workspace/4x5-baseline
cp brand/tokens.css brand/templates/cardnews.html _workspace/4x5-baseline/
git status --porcelain brand/tokens.css brand/templates/cardnews.html
```

`brand/tokens.css`가 깨끗하면 Step 6에서 커밋한다. `cardnews.html`은 `M`이므로 커밋하지 않는다.

- [ ] **Step 2: 토큰을 쪼갠다**

`brand/tokens.css:45`의 `--canvas: 1080px;`를 아래로 교체:

```css
  /* 인스타 피드·그리드 규격 (2026-08-07 전환).
     1:1은 프로필 그리드(3:4)에서 좌우 각 135px가 잘렸다. 4:5면 34px로 줄어든다. */
  --canvas-w: 1080px;
  --canvas-h: 1350px;
  /* 그리드 크롭 밖으로 나가면 안 되는 좌우 폭. 계산: 1350 × 3/4 = 1012.5 → (1080-1012.5)/2 ≈ 34 */
  --safe-x: 34px;
```

- [ ] **Step 3: 템플릿이 새 변수를 쓰게 한다**

`brand/templates/cardnews.html:13`:

```css
    width: var(--canvas-w); height: var(--canvas-h);
```

- [ ] **Step 4: 남은 `--canvas` 참조가 없는지 확인한다**

```bash
grep -rn "var(--canvas)" brand/ scripts/ .claude/ 2>/dev/null
```

기대: 출력 없음. 남아 있으면 그 자리도 `--canvas-w` 또는 `--canvas-h`로 고친다(가로 폭이면 `-w`, 세로면 `-h`).

- [ ] **Step 5: 렌더 명령의 창 크기를 바꾼다**

`.claude/skills/cardnews-design/SKILL.md`에서 `--window-size=1080,1080`을 `--window-size=1080,1350`으로, 본문의 "1080×1080 뷰포트" 문구를 "1080×1350 뷰포트"로 바꾼다.

- [ ] **Step 6: 실제로 렌더해서 치수를 확인한다**

```bash
python3 -m http.server 8899 >/dev/null 2>&1 &
sleep 1
CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
perl -e 'alarm 30; exec @ARGV' "$CHROME" --headless=new --no-sandbox --disable-gpu --hide-scrollbars \
  --force-device-scale-factor=1 --window-size=1080,1350 --user-data-dir=/tmp/lt-4x5 \
  --screenshot=/tmp/4x5-check.png "http://localhost:8899/brand/templates/cardnews.html?only=1"
pkill -f "http.server 8899"
python3 -c "from PIL import Image; print(Image.open('/tmp/4x5-check.png').size)"
```

기대: `(1080, 1350)`. **`(1080, 1080)`이면 Step 2~3이 안 먹은 것이다.**

- [ ] **Step 7: PNG를 눈으로 본다**

`/tmp/4x5-check.png`를 Read 도구로 연다. 확인할 것: 세로가 늘어난 만큼 **콘텐츠가 위로 쏠리거나 아래가 비지 않았는지**. 비었으면 리포트에 적는다(Task 3에서 잡는다).

- [ ] **Step 8: 커밋 (깨끗한 파일만)**

```bash
git status --porcelain brand/tokens.css
```

비어 있으면:

```bash
git add brand/tokens.css
git commit -m "feat: 카드뉴스 캔버스 4:5 전환 (--canvas-w/-h/--safe-x)

인스타 프로필 그리드가 3:4로 잘라 1:1은 좌우 각 135px가 날아갔다. 4:5면 34px.

Co-Authored-By: Claude Opus 5 <noreply@anthropic.com>"
```

`cardnews.html`·`SKILL.md`는 `M`이므로 커밋하지 않는다.

---

## Task 2: 치수·안전영역 검사 (check-render)

**Files:**
- Modify: `scripts/check-render.py:32` · `:81-82`
- Modify: `scripts/check-render.test.sh`

**Interfaces:**
- Consumes: Task 1의 1080×1350 렌더
- Produces: `CANVAS_W = 1080` · `CANVAS_H = 1350` · `SAFE_X = 34`
- Produces: 검사 R1(치수) 갱신 · **R6(좌우 안전영역 침범)** 신규

- [ ] **Step 1: 실패하는 테스트를 쓴다**

`scripts/check-render.test.sh`의 마지막 `exit` 직전에 추가:

```bash
# ── 4:5 전환 + 안전영역 (2026-08-07) ──
echo "▶ 4:5 규격"

# R1: 1080x1350 이 정상, 1080x1080 은 실패
D="$(mktemp -d "$TMP/r1XXX")"
python3 -c "
from PIL import Image
for i in range(3): Image.new('RGB',(1080,1350),(250,248,245)).save('$D/slide-%d.png'%i)"
t "1080x1350 은 치수 실패를 내지 않는다" "$(python3 scripts/check-render.py "$D" 2>&1 | grep -c 'R1 치수')" "^0$"

D2="$(mktemp -d "$TMP/r1bXXX")"
python3 -c "
from PIL import Image
for i in range(3): Image.new('RGB',(1080,1080),(250,248,245)).save('$D2/slide-%d.png'%i)"
t "옛 1080x1080 은 치수 실패" "$(python3 scripts/check-render.py "$D2" 2>&1)" "R1 치수"

# R6: 좌우 34px 안전영역에 잉크가 닿으면 실패
D3="$(mktemp -d "$TMP/r6XXX")"
python3 -c "
from PIL import Image, ImageDraw
for i in range(3):
    im=Image.new('RGB',(1080,1350),(250,248,245))
    if i==1:
        ImageDraw.Draw(im).rectangle([0,600,20,700], fill=(20,20,20))   # 좌측 20px 지점에 검은 막대
    im.save('$D3/slide-%d.png'%i)"
t "안전영역 침범을 잡는다" "$(python3 scripts/check-render.py "$D3" 2>&1)" "R6 안전영역"
t "침범한 장 번호를 알려준다" "$(python3 scripts/check-render.py "$D3" 2>&1)" "2장"
```

- [ ] **Step 2: 테스트를 돌려 실패를 확인한다**

```bash
./scripts/check-render.test.sh
```

기대: `4:5 규격` 블록의 항목들이 ✗ (아직 `CANVAS=1080` 정사각 검사이고 R6이 없다)

- [ ] **Step 3: 상수를 바꾼다**

`scripts/check-render.py:32`의 `CANVAS = 1080`을 교체:

```python
CANVAS_W = 1080
CANVAS_H = 1350   # 4:5 — 인스타 피드·그리드 규격 (2026-08-07 전환)
# 프로필 그리드는 3:4로 자른다. 1350×3/4 = 1012.5 → 좌우 각 (1080-1012.5)/2 ≈ 34px 이 잘린다.
SAFE_X = 34
```

- [ ] **Step 4: R1 검사를 고친다**

`scripts/check-render.py:81-82`를 교체 (`shape`는 `(높이, 너비, 채널)` 순서다):

```python
        if shape[1] != CANVAS_W or shape[0] != CANVAS_H:
            fails.append(f"R1 치수: {n}장 {shape[1]}x{shape[0]} (규격 {CANVAS_W}x{CANVAS_H})")
```

- [ ] **Step 5: R6 안전영역 검사를 추가한다**

`check(folder)` 안, R1 검사 바로 아래에 넣는다:

```python
        # R6 — 프로필 그리드(3:4) 크롭 밖으로 잉크가 나가면 잘린다.
        #      좌우 각 SAFE_X 픽셀 열에 배경과 뚜렷이 다른 색이 있으면 침범으로 본다.
        #      배경색은 팔레트가 편마다 달라 고정할 수 없다 → bg_of 가 낸 최빈색을 기준으로 쓴다.
        if shape[1] == CANVAS_W:
            a = np.array(Image.open(os.path.join(folder, p)).convert("RGB"), dtype=np.int16)
            edges = np.concatenate([a[:, :SAFE_X], a[:, -SAFE_X:]], axis=1)
            dist = np.abs(edges - np.array(bg, dtype=np.int16)).sum(axis=2)
            ink = int((dist > 90).sum())
            if ink > 400:                      # 안티에일리어싱 여유 400px
                fails.append(f"R6 안전영역: {n}장 좌우 {SAFE_X}px 안에 잉크 {ink}px "
                             f"— 프로필 그리드에서 잘린다")
```

⚠️ **`bg_of(path)`는 배열이 아니라 `(배경색튜플, 점유율, shape)`를 낸다**(`check-render.py:39-46`).
그래서 위 코드는 이미지를 한 번 더 연다. `bg`와 `shape`는 루프 앞에서
`bg, share, shape = bg_of(...)`로 이미 잡혀 있으니 그대로 쓴다.
`np`와 `Image`는 파일 상단(`:26-30`)에서 이미 임포트돼 있다.

- [ ] **Step 6: 테스트를 돌려 통과를 확인한다**

```bash
./scripts/check-render.test.sh
```

기대: 전부 ✓ + `✅ 전부 통과`

- [ ] **Step 7: 커밋 여부를 확인한다**

```bash
git status --porcelain scripts/check-render.py scripts/check-render.test.sh
```

`??`(미추적)이면 **커밋하지 않는다.** 작업 트리에만 남기고 리포트에 명시한다.

---

## Task 3: 폼 보강 3건 (2·3·7장)

**Files:**
- Modify: `brand/templates/cardnews.html` — `.slide.quote` · `.slide.note` · `.slide.list` 블록

**Interfaces:**
- Consumes: Task 1의 4:5 캔버스
- Produces: 세 장이 하단 20% 이상을 비우지 않는다
- ⚠️ **`.slide.stat`·`.slide.compare`는 건드리지 않는다** (기존이 더 낫다고 판정됨)

- [ ] **Step 1: 현재 3장의 렌더를 먼저 본다**

```bash
python3 scripts/check-render.py output/drafts/2026-08-06-거짓말이아니라이야기 || true
```

`output/drafts/2026-08-06-거짓말이아니라이야기/slide-1.png`(quote) · `slide-2.png`(note) · `slide-6.png`(list)를 Read 도구로 열어 **지금 어디가 비는지 눈으로 확인**하고 리포트에 적는다. 이게 보강의 기준선이다.

- [ ] **Step 2: quote — 하단 실체 블록을 추가한다**

`.slide.quote` 규칙 아래에 추가 (기존 `.saidcard`·`.said`·`.after`는 **그대로 둔다**):

```css
  /* 2026-08-07 보강 — 4:5로 늘어난 하단이 비었다. 부모 속마음 카드로 채운다.
     아이 말(saidcard)이 주장, 부모 속마음(mind)이 실체. 둘의 역할이 다르다. */
  .slide.quote { justify-content: space-between; padding-bottom: calc(var(--safe) + 24px); }
  .slide.quote .mind { position: relative; background: #fff; border-radius: 26px;
                       padding: 44px 48px; box-shadow: 0 4px 16px rgba(60,45,30,.10); }
  .slide.quote .mind .lead { font-size: 30px; color: var(--ink-500); margin-bottom: 14px; }
  .slide.quote .mind .body { font-size: 46px; line-height: 1.45; color: var(--ink-700); }
  /* 테이프 두 조각 — 메모를 붙인 느낌. 질감 축이 tape 일 때만 보인다 */
  body.tx-tape .slide.quote .mind::before,
  body.tx-tape .slide.quote .mind::after {
    content: ""; position: absolute; top: -22px; width: 190px; height: 46px;
    background: hsla(40 22% 74% / .85); box-shadow: 0 3px 6px rgba(0,0,0,.10); }
  body.tx-tape .slide.quote .mind::before { left: 72px;  transform: rotate(-4deg); }
  body.tx-tape .slide.quote .mind::after  { right: 72px; transform: rotate(3deg); }
```

`SLIDES` 렌더 함수에서 `quote` 타입이 `mind` 필드를 받으면 아래 마크업을 낸다:

```html
<div class="mind"><div class="lead">그때 제 속마음</div><div class="body">${mind}</div></div>
```

`mind`가 없으면 블록을 내지 않는다(기존 편 호환).

- [ ] **Step 3: note — 찢긴 종이 재질 분할을 추가한다**

```css
  /* 2026-08-07 보강 — 위=주장(현 배경) / 아래=근거(밝은 종이). 재질이 물리적으로 갈린다.
     ⚠️ 캐릭터 컷(.corner-art)은 그대로 둔다 — 그림이 화면을 살리고 있다. */
  body.tx-rip .slide.note .card { position: relative; overflow: visible; }
  body.tx-rip .slide.note .proof {
    position: relative; margin-top: 56px; padding: 76px 56px 0;
    background: #FFFDFA;
    background-image: linear-gradient(hsl(34 24% 89%) 1.4px, transparent 1.4px),
                      linear-gradient(90deg, hsl(34 24% 89%) 1.4px, transparent 1.4px);
    background-size: 54px 54px; }
  /* 찢김: 위 종이가 아래 종이 위에 얹힌 것으로 보여야 한다 → 명도차 + 그림자 둘 다 필요 */
  body.tx-rip .slide.note .proof::before {
    content: ""; position: absolute; top: -1px; left: 0; right: 0; height: 86px;
    background: var(--bg-cream);
    filter: drop-shadow(0 7px 7px rgba(60,45,30,.13));
    clip-path: polygon(0 62%,3% 22%,6% 70%,10% 14%,14% 66%,18% 10%,23% 72%,28% 18%,
                       33% 60%,38% 8%,43% 68%,48% 16%,53% 74%,58% 12%,63% 64%,68% 20%,
                       73% 70%,78% 10%,83% 66%,88% 18%,93% 72%,97% 24%,100% 60%,
                       100% 0,0 0); }
```

`SLIDES` 렌더에서 `note`가 `proof` 필드를 받으면 `.card` 뒤에 `<div class="proof">${proof}</div>`를 낸다. 없으면 내지 않는다.

- [ ] **Step 4: list — 번호를 동그라미 뱃지로 키운다**

기존 `.slide.list` 규칙은 두고, 번호 요소만 키운다:

```css
  /* 2026-08-07 보강 — 번호가 작아 리듬이 안 살았다. 92px 원형 뱃지로. */
  .slide.list .num { width: 92px; height: 92px; border-radius: 50%; flex: none;
                     background: var(--ink-900); color: #fff;
                     font-family: var(--font-display); font-size: 44px;
                     display: flex; align-items: center; justify-content: center; }
```

기존 마크업의 번호 요소 클래스명이 `.num`이 아니면 **그 클래스명에 맞춰 셀렉터를 고친다** — 마크업을 바꾸지 말 것. `grep -n "slide.list" -A12 brand/templates/cardnews.html`로 확인한다.

- [ ] **Step 5: 질감 클래스를 `<body>`에 붙일 수 있게 한다**

렌더 스크립트가 `?tx=rip,tape` 쿼리를 받아 `document.body.classList.add('tx-rip','tx-tape')` 하도록 한 줄 추가:

```javascript
// 질감 축 — 편마다 2개. 없으면 아무 질감도 안 붙는다(기존 편 호환).
new URLSearchParams(location.search).get('tx')?.split(',').filter(Boolean)
  .forEach(t => document.body.classList.add('tx-' + t.trim()));
```

- [ ] **Step 6: 세 장을 렌더해서 눈으로 본다**

```bash
python3 -m http.server 8899 >/dev/null 2>&1 &
sleep 1
CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
for i in 1 2 6; do
  perl -e 'alarm 30; exec @ARGV' "$CHROME" --headless=new --no-sandbox --disable-gpu --hide-scrollbars \
    --force-device-scale-factor=1 --window-size=1080,1350 --user-data-dir=/tmp/lt-form$i \
    --screenshot=/tmp/form-$i.png "http://localhost:8899/brand/templates/cardnews.html?only=$i&tx=rip,tape"
done
pkill -f "http.server 8899"
```

`/tmp/form-1.png`(quote) · `/tmp/form-2.png`(note) · `/tmp/form-6.png`(list)를 Read로 열어 확인:
- 하단 20% 이상이 비지 않는가
- **note의 찢긴 경계가 "직선"이 아니라 "찢김"으로 읽히는가** — 안 읽히면 리포트에 적는다(스펙 §9의 알려진 미해결)
- 주황·형광 노랑 외의 액센트 색이 생기지 않았는가

- [ ] **Step 7: 커밋 여부를 확인한다**

```bash
git status --porcelain brand/templates/cardnews.html
```

`M`이면 **커밋하지 않는다.**

---

## Task 4: 1장 타겟 배지 승격 + 죽은 코드 삭제

**Files:**
- Modify: `brand/templates/cardnews.html` — `.slide.hook .kicker` · `:318` 두 줄 삭제

**Interfaces:**
- Consumes: Task 1의 4:5 캔버스
- Produces: 1장 `kicker`가 Jua 44px 주황 알약

- [ ] **Step 1: 타겟 배지를 승격한다**

`.slide.hook .kicker`(현재 `font-size: 30px`)를 교체:

```css
  /* 2026-08-07 승격 — 타겟이 4~8세 자녀 부모다. 30px 흰 글씨는 배경에 묻혔다.
     첫 장은 피드 썸네일이자 그리드 얼굴이라 여기서 타겟이 읽혀야 한다. */
  .slide.hook .kicker { display: inline-block; font-family: var(--font-display);
                        font-size: 44px; font-weight: 700; color: #fff;
                        background: var(--accent); padding: 14px 30px; border-radius: 999px; }
```

- [ ] **Step 2: 죽은 코드를 지운다**

`brand/templates/cardnews.html:318-319` 두 줄을 삭제한다:

```css
  .slide.cta .brandmark { background: rgba(30,22,18,.55); color: #fff; backdrop-filter: blur(8px); }
  .slide.cta .brandmark span { color: rgba(255,255,255,.85); }
```

위 `:298`의 `.slide.cta .brandmark { display: none; }`이 이미 숨기고 있어 `display`를 안 건드리는 이 두 줄은 아무 효과가 없다. 바로 위 주석("그림이 16:9로 커지면서…")도 함께 지운다. **`:296-298`(display:none과 그 주석)은 남긴다** — 8장에 배지를 넣지 않기로 확정됐다.

- [ ] **Step 3: 8장 CTA에 세로 여유를 준다**

4:5로 세로가 270px 늘었다. CTA는 4덩어리(제목·약속·팔로우 버튼·소프트 링크)라 늘어난 공간을
그냥 두면 아래가 뜬다. `.slide.cta` 규칙에 추가한다 (**구조와 V1~V4 문구는 건드리지 않는다**):

```css
  /* 2026-08-07 4:5 — 늘어난 270px을 덩어리 사이 숨으로 쓴다. 구조는 그대로. */
  .slide.cta { justify-content: space-between; }
  .slide.cta .promisebox { margin-top: 40px; }
  .slide.cta .followrow { margin-top: 44px; }
```

기존 마크업의 클래스명이 `.promisebox`·`.followrow`가 맞는지 먼저 확인한다:

```bash
grep -n "slide.cta" brand/templates/cardnews.html
```

다르면 **실제 클래스명에 맞춰 셀렉터만 고친다** — 마크업을 바꾸지 말 것.

- [ ] **Step 4: 1장을 렌더해서 눈으로 본다**

```bash
python3 -m http.server 8899 >/dev/null 2>&1 &
sleep 1
CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
perl -e 'alarm 30; exec @ARGV' "$CHROME" --headless=new --no-sandbox --disable-gpu --hide-scrollbars \
  --force-device-scale-factor=1 --window-size=1080,1350 --user-data-dir=/tmp/lt-hook \
  --screenshot=/tmp/hook.png "http://localhost:8899/brand/templates/cardnews.html?only=0"
pkill -f "http.server 8899"
```

`/tmp/hook.png`를 Read로 열어 확인: 주황 알약이 **좌우 34px 안전영역 안**에 있는가, 일러스트를 가리지 않는가, 훅 문장의 형광 하이라이트가 살아 있는가.

- [ ] **Step 5: 8장을 렌더해 배지 부재와 세로 균형을 확인한다**

같은 방식으로 `?only=7`을 렌더해 `/tmp/cta.png`를 Read로 연다. 확인할 것:
- **브랜드마크 알약이 없어야** 한다 (보이면 Step 2에서 `:298`까지 잘못 지운 것)
- 4덩어리가 세로에 고르게 퍼졌는가 — 아래가 뜨면 Step 3의 `margin-top` 값을 조정한다
- 팔로우 버튼이 좌우 34px 안전영역 안에 있는가

- [ ] **Step 6: 커밋 여부를 확인한다**

`cardnews.html`은 `M`이므로 커밋하지 않는다.

---

## Task 5: 질감 축을 이력 규칙에 넣기 (check-slides A6)

**Files:**
- Modify: `scripts/check-slides.py` — `check_history()`
- Modify: `scripts/check-slides.test.sh`

**Interfaces:**
- Consumes: `meta.json`의 `texture` 필드 (예: `["rip","tape"]`)
- Produces: 규칙 **A6** — 직전 편과 같은 질감 조합 금지
- `data/log.jsonl` 스키마: 8필드 → **9필드**(`texture` 추가)

- [ ] **Step 1: 실패하는 테스트를 쓴다**

`scripts/check-slides.test.sh`의 A5 블록 아래에 추가:

```bash
# ── A6 질감 조합 (2026-08-07) ──
echo "▶ A6 질감"
LOG6="$TMP/log6.jsonl"
cat > "$LOG6" <<'JSONL'
{"date":"2026-08-05","pillar":"P1","subtopic":"질문의 힘","recipe":"R4","casting":"엄마","palette":"P1","texture":["rip","tape"],"title":"a"}
JSONL
meta_tx() { # meta_tx <폴더> <질감 JSON 배열>
  cat > "$1/meta.json" <<JSON
{"date":"2026-08-07","type":"cardnews","pillar":"P1","subtopic":"결말 바꾸기",
 "recipe":"R1","casting":"아빠","palette":"P2","texture":$2,"title":"테스트"}
JSON
}
run6() { python3 scripts/check-slides.py "$1" --log "$LOG6" 2>&1; }

D="$(mk tx-same)"; meta_tx "$D" '["rip","tape"]'
t "A6 직전 편과 같은 질감 조합은 실패" "$(run6 "$D")" "A6 질감"

D="$(mk tx-same-order)"; meta_tx "$D" '["tape","rip"]'
t "A6 순서만 바꾼 같은 조합도 실패" "$(run6 "$D")" "A6 질감"

D="$(mk tx-diff)"; meta_tx "$D" '["grid","hl"]'
t "A6 다른 조합은 통과" "$(run6 "$D")" "✅ 검수 통과"

D="$(mk tx-none)"
cat > "$D/meta.json" <<'JSON'
{"date":"2026-08-07","type":"cardnews","pillar":"P1","subtopic":"결말 바꾸기",
 "recipe":"R1","casting":"아빠","palette":"P2","title":"질감없음"}
JSON
t "texture 없으면 A6를 건너뛴다" "$(run6 "$D")" "✅ 검수 통과"
```

- [ ] **Step 2: 테스트를 돌려 실패를 확인한다**

```bash
./scripts/check-slides.test.sh
```

기대: `A6 질감` 항목 3개가 ✗ (A6 규칙이 없으니 전부 통과해버린다)

- [ ] **Step 3: A6 규칙을 넣는다**

`check_history(meta, log)`의 A5 블록 아래, `return fails` 앞에 추가:

```python
    # A6 — 질감 조합. 폼이 같아도 질감이 다르면 다르게 보인다(스펙 §2 확장 ③).
    #      순서는 의미가 없으므로 집합으로 비교한다.
    tx = meta.get("texture")
    if prev and tx and prev.get("texture") and set(tx) == set(prev["texture"]):
        fails.append(f"A6 질감: 직전 편과 같은 조합 {sorted(tx)} — 5종(rip·grid·tape·hl·arrow) 중 "
                     f"편당 2개를 직전 편과 다르게 고를 것")
```

- [ ] **Step 4: 테스트를 돌려 통과를 확인한다**

```bash
./scripts/check-slides.test.sh
```

기대: 전부 ✓ + `✅ 전부 통과`

- [ ] **Step 5: 기존 초안이 여전히 통과하는지 확인한다 (회귀)**

```bash
for d in output/drafts/*/; do
  [ -f "$d/slides.json" ] && python3 scripts/check-slides.py "${d%/}" --log data/log.jsonl 2>&1 | head -1
done
```

기대: 전부 `✅ 검수 통과` (기존 편엔 `meta.json`이 없어 이력 검사를 건너뛴다)

- [ ] **Step 6: 커밋 여부를 확인한다**

`check-slides.py`·`check-slides.test.sh`는 `??`이므로 커밋하지 않는다.

---

## Task 6: 문서·에이전트 갱신

**Files:**
- Modify: `.claude/agents/cardnews-designer.md` (깨끗 — 커밋 가능할 수 있음)
- Modify: `docs/DESIGN-STANDARD.md`

**Interfaces:**
- Consumes: Task 1~5의 결과
- Produces: 디자이너 에이전트가 질감 2개를 고르고 4:5로 렌더한다

- [ ] **Step 1: 디자이너 에이전트에 질감 선택을 넣는다**

`.claude/agents/cardnews-designer.md`에 절을 추가한다(기존 내용 삭제 금지):

```markdown
### 🔴 캔버스는 1080×1350 (4:5)

정사각형으로 만들면 인스타 프로필 그리드(3:4)에서 **좌우 각 135px가 잘린다**(2026-08-07 실측).
렌더는 `--window-size=1080,1350`. 브랜드마크·제목 끝·CTA 버튼은 **좌우 34px 안전영역 안**에 둔다.
`check-render.py`의 R1·R6이 이걸 기계로 막는다.

### 🔴 질감은 편마다 2개

5종 중 2개를 고르고 렌더 URL에 `?tx=` 로 넘긴다 — 예: `?only=2&tx=rip,tape`

| 값 | 무엇 |
|---|---|
| `rip` | 찢긴 종이로 상하 재질 분할 (note) |
| `grid` | 모눈종이 배경 |
| `tape` | 마스킹 테이프 조각 (quote·compare) |
| `hl` | 형광펜 하이라이트 강조 |
| `arrow` | 손그림 화살표 |

**직전 편과 같은 조합을 쓰지 않는다.** `check-slides.py` A6가 막는다.
고른 조합을 `meta.json`의 `texture` 배열에 적는다.
```

- [ ] **Step 2: DESIGN-STANDARD 규격을 갱신한다**

`docs/DESIGN-STANDARD.md`의 규격 항목에서 캔버스를 1080×1350으로 고치고, 아래 두 줄을 §1-2 "절대 고정" 표에 추가한다:

```markdown
| **캔버스** | 1080×1350 (4:5). 좌우 34px은 프로필 그리드에서 잘리는 안전영역 |
| **1장 타겟 배지** | "4~8세 부모님께" — Jua 44px 흰 글씨 + 주황 알약 |
```

그리고 "매 편 변형" 칸에 한 줄 추가:

```markdown
| **질감 세트** | rip·grid·tape·hl·arrow 중 **2개** (직전 편과 다르게) |
```

- [ ] **Step 3: 커밋 여부를 확인한다**

```bash
git status --porcelain .claude/agents/cardnews-designer.md docs/DESIGN-STANDARD.md
```

`cardnews-designer.md`가 비어 있으면 그것만 커밋한다:

```bash
git add .claude/agents/cardnews-designer.md
git commit -m "feat: 디자이너 에이전트에 4:5 규격·질감 축 지시 추가

Co-Authored-By: Claude Opus 5 <noreply@anthropic.com>"
```

`DESIGN-STANDARD.md`는 `M`이므로 커밋하지 않는다.

---

## Task 7: 기존 2편 재렌더 + 전체 검증

**Files:**
- Create: `output/drafts/<기존슬러그>-4x5/` (재렌더본)

**Interfaces:**
- Consumes: Task 1~6 전부
- Produces: 4:5 렌더본 2편 · 테스트 5종 통과

- [ ] **Step 1: 재렌더 대상을 확인한다**

```bash
ls -d output/drafts/*/ | while read d; do
  [ -f "$d/slides.json" ] && echo "$d ($(jq length "$d/slides.json")장)"
done
```

`slides.json`이 있는 편만 대상이다. **원본 폴더를 덮어쓰지 않는다** — `-4x5` 접미사를 붙인 새 폴더로 낸다.

- [ ] **Step 2: 한 편을 4:5로 재렌더한다**

`.claude/skills/cardnews-design/SKILL.md`의 렌더 절차를 그대로 따르되 `--window-size=1080,1350`과 `?tx=rip,tape`를 쓴다. 카피(`slides.json`)와 그림(`brand/assets/`)은 **그대로 재사용**한다.

- [ ] **Step 3: 검사를 돌린다**

```bash
python3 scripts/check-render.py output/drafts/<슬러그>-4x5
python3 scripts/check-slides.py output/drafts/<슬러그>-4x5 --log data/log.jsonl
```

기대: 둘 다 통과. **R6 안전영역 실패가 나오면 그 장의 레이아웃을 고친다** — 이 검사가 존재하는 이유다.

- [ ] **Step 4: 8장을 전부 눈으로 본다**

재렌더본 8장을 Read로 열고 스펙 §10 성공 판정으로 채점한다:

1. 1080×1350인가
2. 하단 20% 이상 빈 장이 없는가
3. **캐릭터 일러스트가 4장 이상**인가
4. 주황·형광 노랑 외 액센트가 안 생겼는가
5. 브랜드마크가 1장·8장 빼고 다 있는가

각 항목을 리포트에 ✅/❌로 적는다.

- [ ] **Step 5: 나머지 한 편도 같은 절차로 재렌더한다**

- [ ] **Step 6: 테스트 5종을 돌린다**

```bash
./scripts/lt-index.test.sh && ./scripts/viz-coverage.test.sh && \
./scripts/check-slides.test.sh && ./scripts/check-render.test.sh && ./scripts/pick-card.test.sh
```

기대: 전부 통과, 종료코드 0

- [ ] **Step 7: 작업 폴더를 치운다**

```bash
rm -rf _workspace/4x5-baseline
```

- [ ] **Step 8: 커밋 여부를 확인한다**

렌더된 PNG는 `.gitignore`의 `output/**/*.png`에 걸려 커밋되지 않는다. 새로 생긴 `slides.json`·`caption.txt`가 있으면 그것만 명시해서 커밋한다.

---

## 완료 판정

기계로:

```bash
./scripts/check-render.test.sh && ./scripts/check-slides.test.sh
python3 -c "from PIL import Image; import glob; \
print({Image.open(p).size for p in glob.glob('output/drafts/*-4x5/slide-*.png')})"
```

기대: 테스트 통과 · 크기 집합이 `{(1080, 1350)}` 하나뿐

사람 눈으로 (스펙 §10):
- 재렌더본 2편을 나란히 놓았을 때 **배경색·배치·질감이 서로 다른가**
- 그럼에도 폰트·주황·브랜드마크·CTA 구조가 같아 **한 계정으로 읽히는가**

## 남는 한계

- **찢긴 종이가 "물결"로 읽힐 수 있다.** `clip-path`의 톱니가 규칙적이라 그렇다. Task 3 Step 6에서 확인하고, 안 읽히면 불규칙 SVG 마스크로 교체하는 별도 작업이 필요하다(스펙 §9)
- **질감 5종 중 2개 = 10조합.** A6는 직전 편만 막으므로 3편마다 반복될 수 있다. 실제 편이 쌓인 뒤 "최근 3편과 다르게"로 조일지 판단한다
- **`gen-scene.sh` 출력이 1:1이다.** 1장 전면(4:5)·3장 코너컷(1:1)·7장 상단 밴드(16:9)로 요구 비율이 다르다. 이 계획은 기존 그림을 재사용만 하므로 건드리지 않는다 — 새 편을 만들 때 별도로 정한다
