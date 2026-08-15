# 카드뉴스 훅 리디자인 구현 계획

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 1장 훅에서 글자가 그림을 덮는 구조를 없앤다 — 그림 위에 찢긴 종이를 얹고 배지와 제목만 남긴다.

**Architecture:** 두 구간이다. ①템플릿과 기계 게이트를 먼저 바꿔 새 구조가 렌더되고 검사되게 하고,
②문서·생성 지시를 맞춘 뒤 재고 11편을 재렌더해 전수 확인한다. 바뀌는 건 **1장뿐**이고,
2~7장·CTA 렌더가 안 바뀌었음을 픽셀로 증명하는 게 완료 조건에 들어간다.

**Tech Stack:** HTML/CSS(템플릿 문자열 렌더) · `python3`(표준 라이브러리) · headless Chrome 스크린샷.
테스트는 저장소 관례대로 `scripts/*.test.sh` 실행 기반 검증(테스트 프레임워크 없음).

**Spec:** [`docs/superpowers/specs/2026-08-15-cardnews-hook-redesign-design.md`](../specs/2026-08-15-cardnews-hook-redesign-design.md)

## Global Constraints

- 🔴 **범위는 1장 훅의 시각 스타일뿐.** 워딩·카피 규칙(A/B 교대·톤·서사 함수)은 **다음 건이다.**
  이 계획에서 문구 규칙을 만들지 마라
- 🔴 **2~7장·CTA를 건드리지 마라.** 렌더가 바뀌면 실패다
- **필드명을 바꾸지 마라** — 배지는 기존 `kicker`, 제목은 기존 `headline`을 그대로 쓴다.
  이름을 바꾸면 기존 11편 데이터가 깨진다
- **`punch`·`sub` 데이터를 지우지 마라** — 렌더에서 안 쓰고 데이터는 남긴다 (PRINCIPLES **P7**)
- 캔버스 1080×1350 · 좌우 34px 안전영역 유지
- 폰트 3종 상한 유지 (Jua · Gowun Dodum). 새 폰트 금지
- 🔴 작업 트리에 **다른 작업의 미커밋 변경이 약 69건** 있다. `git add -A`·`git add .` **금지.**
  고친 파일만 이름으로 add하고, 커밋 후 `git status --short | wc -l`을 보고한다
- **렌더한 건 반드시 열어서 눈으로 본다.** 2026-08-15에 확인 없이 보냈다가 배지가 잘린 걸
  사용자가 먼저 발견했다

---

## 구간과 리뷰어

| 구간 | 태스크 | 검수하는 것 | 리뷰어 |
|---|---|---|---|
| **1. 템플릿·게이트** | T1–T2 | 새 훅이 렌더되는가 · 게이트가 실제로 무는가 | `/code-review high` |
| **2. 문서·재렌더** | T3–T5 | 규격이 코드와 맞는가 · 11편 전수 통과 · 2~8장 불변 | 렌더 전수 + 👤 주은님 |

---

## File Structure

| 파일 | 책임 | 신규/수정 |
|---|---|---|
| `brand/templates/cardnews.html` | `.slide.hook` CSS + 훅 렌더 분기 | 수정 |
| `scripts/check-slides.py` | 규칙 20 — 훅 제목 줄 수·길이 | 수정 |
| `scripts/check-slides.test.sh` | 규칙 20 테스트 | 수정 |
| `docs/DESIGN-STANDARD.md` | §1-2 1장 규격 · 4슬롯 계약 · §6 풀블리드 | 수정 |
| `.claude/agents/cardnews-writer.md` | 훅 4슬롯 → 2슬롯 | 수정 |
| `scripts/gen-scene.sh` | 훅 그림 생성 지시(960px 밴드) | 수정 |
| `brand/_hookmock.html` · `_bodymock.html` · `_slidesmock.html` · `_sheet.html` · `_deck/` | 임시 목업 | **삭제** |

---

# 구간 1 — 템플릿·게이트

## Task 1: 훅 템플릿 교체

**Files:**
- Modify: `brand/templates/cardnews.html` (CSS `.slide.hook` 블록 · JS 훅 분기)

**Interfaces:**
- Consumes: `slides.json`의 훅 슬라이드 — 필드 `img` · `kicker` · `headline` (기존 이름 그대로)
- Produces: 훅 DOM 구조 `.art > img` · `.lift` · `.paper > .badge + .hl`.
  Task 5의 재렌더가 이 구조를 전제한다

- [ ] **Step 1: 현재 훅 렌더를 기준선으로 저장한다**

```bash
cd ~/dev/little-tale-marketing
mkdir -p /tmp/hook-before
cp output/drafts/2026-08-08-형제갈등/slide-*.png /tmp/hook-before/
ls /tmp/hook-before | wc -l   # 8 이어야 한다
```

이게 Task 5의 "2~8장이 안 바뀌었다" 비교 대상이다. **지우지 마라.**

- [ ] **Step 2: CSS를 교체한다**

`brand/templates/cardnews.html`의 `.slide.hook` 로 시작하는 블록 전체
(`.slide.hook { padding: 0; ... }` 부터 `.slide.hook .sub { ... }` 까지)를 아래로 **통째로 바꾼다**:

```css
  /* ── 1장 훅 (2026-08-15 개정) ─────────────────────────────────────
     글자 4덩어리(배지+headline+punch+sub)가 화면 아래 40%를 덮어 그림의 주인공이
     가려졌다. 배지+제목 2슬롯으로 줄이고, 그림 위에 찢어 붙인 종이를 얹는다.
     정체성 앵커 = "아이가 만든 흔적". 앵커는 1장에만 산다(2~7장은 기존 그대로). */
  .slide.hook { padding: 0; background: var(--bg-cream); }

  /* 🔴 그림은 960px — 종이(453px)와 합이 1413 > 1350 이라 종이 밑으로 63px 들어간다.
     897px 로 딱 맞추면 찢긴 틈으로 **그림이 아니라 배경색**이 비쳐 경계가 직선으로 보인다. */
  .slide.hook .art { position: absolute; inset: 0 0 auto 0; height: 960px; overflow: hidden; }
  .slide.hook .art img { width: 100%; height: 100%; object-fit: cover; object-position: center 46%; }

  /* clip-path 에는 box-shadow 가 안 먹는다 — 들림 효과는 별도 레이어로 깐다 */
  .slide.hook .lift { position: absolute; left: 0; right: 0; bottom: 0; height: 453px;
                      box-shadow: 0 -10px 30px rgba(58,42,34,.16); z-index: 1; }

  /* 🔴 clip-path 는 자식 요소까지 자른다 — 배지를 찢긴 경계(최대 40px) 위에 두면 잘린다.
     진폭은 36px 이상이어야 한다. 20px 는 1080px 폭에서 직선으로 보였다. */
  .slide.hook .paper {
    position: absolute; left: 0; right: 0; bottom: 0; height: 453px;
    background: #FBF8F1; z-index: 2; padding: 84px 84px 0;
    clip-path: polygon(0 40px, 12% 10px, 23% 34px, 34% 6px, 46% 30px, 57% 4px,
                       68% 32px, 79% 8px, 89% 30px, 100% 12px, 100% 100%, 0 100%);
  }

  /* 배지 = 기존 kicker 필드. 회전 없음(2026-08-15 사용자 지시: 삐뚤어져 보인다) */
  .slide.hook .badge { display: inline-block; margin-bottom: 30px;
                       font-family: var(--font-display); font-size: 40px; color: #fff;
                       background: var(--accent); padding: 12px 32px; border-radius: 999px;
                       box-shadow: 0 5px 14px rgba(58,42,34,.20); }

  /* 제목은 2줄로 끝난다 — 72px × 12자 ≈ 864px 로 종이 폭 912px 안에 들어온다 */
  .slide.hook .hl { font-size: 72px; font-weight: 800; line-height: 1.34;
                    letter-spacing: -.025em; color: var(--ink-900); word-break: keep-all; }

  /* 손으로 그은 형광 — 사각 블록이 아니라 불규칙 모서리 + 미세 회전 */
  .slide.hook .hl mark { background: none; color: inherit; position: relative;
                         display: inline-block; }
  .slide.hook .hl mark::after { content: ""; position: absolute; left: -6px; right: -6px;
    bottom: 1px; height: 18px; background: #FFE168; z-index: -1;
    border-radius: 12px 20px 14px 18px / 10px 12px 8px 14px; transform: rotate(-.6deg); }
```

> `body.v916` 블록에 `.slide.hook .over`·`.headline`·`.punch` 를 조정하는 줄이 있다면
> 그것도 지운다 — 9:16 릴스 프레임용이고 이제 해당 요소가 없다.

- [ ] **Step 3: 렌더 분기를 교체한다**

같은 파일 `if (s.type === "hook") { ... }` 블록의 `inner = ...` 를 아래로 바꾼다:

```js
  if (s.type === "hook") {
    /* 2026-08-15 개정 — punch·sub 는 렌더하지 않는다. 데이터는 지우지 않는다(P7).
     * 브랜드마크는 여전히 없다: 첫 장에 로고가 보이면 광고 신호로 읽혀 그 자리에서 넘긴다. */
    inner = `
      <div class="art"><img src="${esc(s.img)}" alt=""></div>
      <div class="lift"></div>
      <div class="paper">
        ${s.kicker ? `<div class="badge">${esc(s.kicker)}</div>` : ""}
        <div class="hl">${fmt(s.headline)}</div>
      </div>`;
  } else if (s.type === "quote") {
```

`fmt()`가 `==강조==` 를 어떤 태그로 바꾸는지 **먼저 확인해라.** `<mark>` 가 아니면
Step 2의 `.hl mark` 선택자를 실제 태그명에 맞춰 고친다.

- [ ] **Step 4: 렌더해서 눈으로 확인한다**

```bash
cd ~/dev/little-tale-marketing/brand
pgrep -f "http.server 4599" >/dev/null || (python3 -m http.server 4599 >/dev/null 2>&1 &)
sleep 2
CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
perl -e 'alarm 25; exec @ARGV' "$CHROME" --headless=new --no-sandbox --disable-gpu \
  --hide-scrollbars --force-device-scale-factor=1 --window-size=1080,1350 \
  --user-data-dir=/tmp/lt-t1 --screenshot=/tmp/hook-after.png >/dev/null 2>&1 \
  "http://localhost:4599/templates/cardnews.html?slug=2026-08-08-형제갈등&only=0" || true
ls -la /tmp/hook-after.png
```

> ⚠️ 위 URL의 쿼리 형식은 **추측이다.** `cardnews.html` 이 `slides.json` 을 어떻게 읽는지
> (`?slug=`·`?only=`·별도 `render.html` 생성 등) **파일을 읽어 확인하고 실제 방식으로 렌더해라.**
> `.claude/skills/cardnews-design/SKILL.md` 42~59행에 실제 렌더 명령이 있다.

🔴 **`Read` 도구로 `/tmp/hook-after.png` 를 열어 눈으로 확인한다.** 확인할 것:
- 배지가 **잘리지 않고** 종이 안에 있는가
- 찢긴 경계로 **그림이** 비치는가 (배경색이 아니라)
- 제목이 **2줄** 인가
- 그림의 인물이 잘려서 어색하지 않은가

- [ ] **Step 5: 커밋**

```bash
git add brand/templates/cardnews.html
git commit -m "feat: 훅을 2슬롯으로 — 그림 위에 찢어 붙인 종이"
git status --short | wc -l
```

---

## Task 2: 훅 게이트 (규칙 20)

**Files:**
- Modify: `scripts/check-slides.py`
- Modify: `scripts/check-slides.test.sh`

**Interfaces:**
- Consumes: `slides.json` 훅 슬라이드의 `headline`(줄바꿈은 `\n`)
- Produces: 규칙 **20**. Task 5의 전수 검사가 이 규칙을 쓴다

- [ ] **Step 1: 실패하는 테스트를 쓴다**

`scripts/check-slides.test.sh` 끝의 요약 출력 **앞**에 추가한다.
파일의 `t()`·`mk()`·`break_it()` 관례를 **먼저 읽고** 따른다:

```bash
echo "── 규칙 20 (훅 제목 2줄·줄당 13자)"
d="$(mk hook3line)"
python3 - "$d" <<'PY'
import json, sys
p = sys.argv[1] + "/slides.json"
s = json.load(open(p, encoding="utf-8"))
s[0]["headline"] = "한 줄\n두 줄\n세 줄"
json.dump(s, open(p, "w", encoding="utf-8"), ensure_ascii=False)
PY
out=$(python3 scripts/check-slides.py "$d" 2>&1 || true)
t "훅 제목 3줄은 실패" "$out" "20 훅"

d="$(mk hooklong)"
python3 - "$d" <<'PY'
import json, sys
p = sys.argv[1] + "/slides.json"
s = json.load(open(p, encoding="utf-8"))
s[0]["headline"] = "열네글자가넘어가는아주긴줄\n짧은 줄"
json.dump(s, open(p, "w", encoding="utf-8"), ensure_ascii=False)
PY
out=$(python3 scripts/check-slides.py "$d" 2>&1 || true)
t "훅 제목 줄이 길면 실패" "$out" "20 훅"

d="$(mk hookok)"
out=$(python3 scripts/check-slides.py "$d" 2>&1 || true)
t "정상 훅 제목은 통과" "$(echo "$out" | grep -c '20 훅')" "^0$"
```

- [ ] **Step 2: 실패를 확인한다**

Run: `./scripts/check-slides.test.sh 2>&1 | grep -A4 "규칙 20"`
Expected: 앞의 두 줄이 ✗ (규칙 20이 아직 없으니 안 잡힌다), 세 번째는 ✓

- [ ] **Step 3: 규칙 20을 넣는다**

`scripts/check-slides.py`의 규칙 19 블록 **뒤**, `return fails, warns, manual` **앞**에 추가한다.
들여쓰기는 규칙 18·19와 같은 4칸이다:

```python
    # 20. 훅 제목은 2줄, 줄당 13자 (2026-08-15 신설)
    #   72px × 12자 ≈ 864px 로 종이 폭 912px 안에 들어온다. 3줄이면 종이를 넘고,
    #   한 줄이 길면 자동 줄바꿈이 일어나 결과적으로 3줄이 된다.
    #   ⚠️ 글자 수는 근사다 — 최종 판정은 렌더를 눈으로 본다(DESIGN-STANDARD §7).
    HOOK_MAX_LINES, HOOK_MAX_CHARS = 2, 13
    for s in slides:
        if s.get("type") != "hook":
            continue
        lines = [ln for ln in str(s.get("headline", "")).split("\n") if ln.strip()]
        if len(lines) > HOOK_MAX_LINES:
            fails.append(f"20 훅: 제목 {len(lines)}줄 — {HOOK_MAX_LINES}줄까지입니다")
        for ln in lines:
            if len(ln) > HOOK_MAX_CHARS:
                fails.append(f"20 훅: 제목 줄이 {len(ln)}자 «{ln}» — {HOOK_MAX_CHARS}자까지입니다")
```

- [ ] **Step 4: 통과를 확인한다**

Run: `./scripts/check-slides.test.sh`
Expected: `전부 통과`

- [ ] **Step 5: 커밋**

```bash
git add scripts/check-slides.py scripts/check-slides.test.sh
git commit -m "feat: 규칙 20 — 훅 제목 2줄·줄당 13자"
git status --short | wc -l
```

---

## 🔍 구간 1 검수

**T1–T2를 마친 뒤 실행한다. 통과 전에는 구간 2로 넘어가지 않는다.**

```
/code-review high
```

**리뷰어가 판정할 것:**
1. `fmt()`가 만드는 강조 태그와 `.hl mark` 선택자가 **실제로 일치**하는가
2. 규칙 20이 훅이 아닌 슬라이드를 건드리지 않는가
3. `punch`·`sub` 데이터가 남아 있는데 렌더만 안 되는가 (지워지지 않았는가)
4. 2~7장·CTA의 CSS·렌더 분기가 **하나도 안 바뀌었는가**

---

# 구간 2 — 문서·재렌더

## Task 3: 규격 문서 개정

**Files:**
- Modify: `docs/DESIGN-STANDARD.md`
- Modify: `.claude/agents/cardnews-writer.md`

**Interfaces:**
- Consumes: Task 1이 구현한 실제 규격
- Produces: 다음 편을 만들 때 읽히는 정본

- [ ] **Step 1: `DESIGN-STANDARD.md` §1-2 표를 고친다**

`| **1장** |` 행과 `| **1장 글자 크기** |` 행, `| **1장 4슬롯 계약** |` 행을 아래로 바꾼다.
**옛 문구를 지우지 말고 취소선으로 남긴다**(P7 — 지우면 6개월 뒤 다시 제안한다):

```markdown
| **1장** | **그림 960px + 찢어 붙인 종이 453px**. 종이가 그림 위에 얹힌다(2026-08-15). ~~풀블리드 + 스크림~~은 글자가 그림을 덮어 폐기 |
| **1장 글자 크기** | 배지 40px · `headline` **72px** (2026-08-15. ~~92px 4슬롯~~ 폐기) |
| **1장 2슬롯 계약** | 배지(`kicker`, 고정 문구) → `headline` 2줄. **`punch`·`sub`는 1장에서 폐지**(2026-08-15). 데이터는 남기되 렌더 안 함 |
```

- [ ] **Step 2: `DESIGN-STANDARD.md` §6 풀블리드 절을 고친다**

`### 🔴 1장 = 풀블리드` 제목과 본문을 아래로 바꾼다:

```markdown
### 🔴 1장 = 그림 + 찢어 붙인 종이 (2026-08-15 확정 — 풀블리드 폐기)

~~풀블리드 + 스크림~~은 글자 4덩어리가 화면 아래 40%를 덮어 **그림의 주인공이 가려졌다.**
스크림을 아무리 조절해도 겹침 자체가 원인이라 안 풀린다.

**그림 960px 위에 종이 453px가 찢긴 채 얹힌다.** 겹침이 0이라 그림도 글자도 산다.
종이 위 경계는 손으로 찢은 것처럼 불규칙하고, 그 틈으로 그림이 비친다.

🔴 **렌더 실측 3가지 — 어기면 조용히 깨진다:**
1. `clip-path`는 **자식 요소까지 자른다.** 배지를 종이 안, 찢긴 경계(최대 40px) 아래에 둔다
2. **그림이 종이 밑으로 63px 들어가야 한다.** 딱 맞추면 찢긴 틈으로 배경색이 비쳐 직선으로 보인다
3. 찢긴 경계 **진폭 36px 이상.** 20px는 1080px 폭에서 직선으로 보인다
```

- [ ] **Step 3: `cardnews-writer.md`의 훅 계약을 고친다**

"훅 4슬롯 계약" 절을 찾아 **2슬롯**으로 고친다. 🔴 **문구 규칙·예시 문장은 손대지 마라** —
워딩은 다음 건이다. 바꾸는 건 **슬롯이 몇 개이고 무엇인가**뿐이다:

```markdown
## 훅 2슬롯 계약 (2026-08-15 개정)

1. **배지**(`kicker`) — 고정 문구 `4~8세 부모님께`
2. **제목**(`headline`) — **2줄, 줄당 13자 이내.** `check-slides.py` 규칙 20이 강제한다

~~`punch`(전제 깨기)·`sub`(1인칭 고백)~~는 1장에서 폐지됐다(2026-08-15).
글자 4덩어리가 그림을 덮어 주인공이 가려졌다. 데이터는 기존 편에 남아 있으나 렌더되지 않는다.

> 문구를 어떻게 쓸지(질문형·고백형 등)는 **다음 건**이다. 이 절은 슬롯 구조만 정한다.
```

- [ ] **Step 4: 검증 — 문서와 코드가 어긋나지 않는가**

```bash
cd ~/dev/little-tale-marketing
grep -n "92px\|4슬롯\|풀블리드" docs/DESIGN-STANDARD.md
grep -n "4슬롯" .claude/agents/cardnews-writer.md
grep -n "HOOK_MAX_LINES\|HOOK_MAX_CHARS" scripts/check-slides.py
```
Expected: 앞 두 명령의 결과에 남은 `4슬롯`·`92px`·`풀블리드`가 **전부 취소선 안** 이거나
"폐기"라는 말과 같은 줄에 있어야 한다. 살아 있는 규칙으로 남은 게 있으면 고친다.
세 번째는 `2`와 `13`이 나와야 하고, 그 값이 §1-2 문서의 값과 같아야 한다.

- [ ] **Step 5: 커밋**

```bash
git add docs/DESIGN-STANDARD.md .claude/agents/cardnews-writer.md
git commit -m "docs: 1장 규격을 2슬롯으로 — 풀블리드 폐기, 찢어 붙인 종이"
git status --short | wc -l
```

---

## Task 4: 훅 그림 생성 지시

**Files:**
- Modify: `scripts/gen-scene.sh`

**Interfaces:**
- Consumes: 없음
- Produces: 훅용 그림이 960px 밴드에서 인물이 안 잘리게 하는 프롬프트 지시

- [ ] **Step 1: 현재 훅 그림이 어떻게 잘리는지 확인한다**

4:5(1080×1350) 원본을 1080×960 밴드에 `object-position:center 46%` 로 넣으면
**위아래가 잘린다.** 실제로 아빠 얼굴 윗부분이 잘린 사례가 있었다.

`scripts/gen-scene.sh` 를 읽고 **훅용 프롬프트에 지시를 넣을 자리**를 찾는다.
비율 인자(`9:16` 등)를 받는 부분이 있으면 거기가 후보다.

- [ ] **Step 2: 지시를 추가한다**

훅 장면 생성 시 프롬프트에 아래 취지를 **영문으로** 덧붙인다
(이 저장소의 프롬프트는 영문이다 — `brand/assets/*.prompt.txt` 참고):

```
Compose for a horizontal safe band: keep all faces and full bodies within the
CENTER 70% of the frame vertically. The top 15% and bottom 15% will be cropped.
Do not place important subject matter near the top or bottom edge.
```

**정확한 문구는 기존 프롬프트의 어투에 맞춰 조정하되, 뜻은 위와 같아야 한다.**

- [ ] **Step 3: 검증**

🔴 **새 그림을 생성하지 마라** — 비용이 든다. 대신 지시가 프롬프트에 실제로 들어가는지
드라이런으로 확인한다. `gen-scene.sh` 에 프롬프트를 출력만 하는 경로가 없으면
`echo` 로 임시 확인 후 되돌린다.

```bash
grep -n "CENTER 70%\|safe band" scripts/gen-scene.sh
```
Expected: 지시가 훅 경로에 들어가 있다

- [ ] **Step 4: 커밋**

```bash
git add scripts/gen-scene.sh
git commit -m "feat: 훅 그림을 가로 세이프밴드에 맞춰 생성"
git status --short | wc -l
```

---

## Task 5: 재고 11편 재렌더 + 전수 확인

**Files:**
- Modify: `output/drafts/*/slide-0.png` (11편)
- Delete: `brand/_hookmock.html` · `_bodymock.html` · `_slidesmock.html` · `_sheet.html` · `_deck/`

**Interfaces:**
- Consumes: Task 1의 템플릿 · Task 2의 규칙 20
- Produces: 새 훅이 적용된 11편

- [ ] **Step 1: 규칙 20 위반 편을 먼저 찾는다**

```bash
cd ~/dev/little-tale-marketing
for d in output/drafts/*/; do
  [ -f "$d/slides.json" ] || continue
  python3 scripts/check-slides.py "$d" --quiet 2>&1 | grep -q "20 훅" && echo "❌ $(basename $d)"
done
```

위반이 나오면 **제목을 2줄·13자로 줄인다.** 🔴 **뜻을 바꾸지 마라** — 줄바꿈 위치 조정과
군더더기 제거만 한다. 워딩 재설계는 다음 건이다. 판단이 필요하면 그 편을 보고에 남기고 넘어간다.

- [ ] **Step 2: 11편을 재렌더한다**

`.claude/skills/cardnews-design/SKILL.md` 42~59행의 **실제 렌더 명령**을 그대로 쓴다.
1장만 다시 뽑으면 되므로 `only=0` 에 해당하는 인자만 돌린다.
Chrome은 스크린샷 후 안 죽으니 `perl -e 'alarm N; exec @ARGV'` + `|| true` 로 감싸고,
성공은 **파일 존재**로 판정한다.

- [ ] **Step 3: 🔴 11편의 1장을 전부 눈으로 확인한다**

`Read` 도구로 `output/drafts/*/slide-0.png` 를 **11장 다 연다.** 확인할 것:
- 배지가 잘리지 않았는가
- 찢긴 경계로 **그림이** 비치는가
- 제목이 2줄인가
- **인물이 잘려서 어색한 편이 있는가** — 있으면 그 편의 `object-position` 을 조정한다

편별 판정을 보고에 표로 남긴다.

- [ ] **Step 4: 2~8장이 안 바뀌었음을 증명한다**

```bash
cd ~/dev/little-tale-marketing
# Task 1 Step 1에서 저장한 기준선과 비교
for n in 1 2 3 4 5 6 7; do
  if cmp -s "/tmp/hook-before/slide-$n.png" "output/drafts/2026-08-08-형제갈등/slide-$n.png"; then
    echo "✅ slide-$n 동일"
  else
    echo "🔴 slide-$n 바뀜 — 범위 위반"
  fi
done
```
Expected: 7장 전부 `동일`. 하나라도 바뀌었으면 **Task 1로 되돌아간다** — 훅만 고쳐야 한다.

> ⚠️ 형제갈등 편의 2~8장을 재렌더하지 않았다면 파일이 그대로라 당연히 같다.
> **재렌더를 했다면** 이 비교가 진짜 의미를 갖는다. 재렌더 여부를 보고에 명시해라.

> 🔴 **판정 전제 예외 (2026-08-15 재리뷰 F2)** — 위 "7장 전부 동일" 기대는 **깨진 전제** 위에
> 서 있다. Task 1 커밋 `9d03538`("훅만 바꿈")은 실제로는 `brand/templates/cardnews.html`에
> 있던 **다른 작업의 미커밋 변경 4건**을 함께 실어갔다(파일 이름으로 add 해도 그 파일에 남아
> 있던 남의 변경은 딸려온다):
> - `cardnews.html:150` — `.card:has(.corner-art) .title { padding-right: 200px; }` (note 장)
> - `cardnews.html:239-243` — `body.tx-tape .slide.compare .cmp.good::before` (compare 장 테이프)
> - `cardnews.html:307` — `.slide.stat .caption small { display: block; ... }` (stat 장 각주)
> - `cardnews.html:431` — `.slide.list .foot` CSS + `slideHTML()` list 분기의 `${s.foot ? ... }` 렌더
>
> 그래서 **아래 경우는 이 비교에서 차이가 나도 범위 위반이 아니다**(위 4건으로 설명되는 차이):
> - list 장에 `foot` 필드가 있는 편(읽어주는법·자존감·주인공되기)의 해당 장
> - 읽어주는법 편의 stat 장 (caption의 `{{ }}` 각주가 인라인 → 블록으로 바뀐다)
> - corner-art 가 있는 note 장
> - `tx-tape` 을 쓰는 compare 장
>
> **그 외의 차이는 여전히 범위 위반**이며 위 판정대로 Task 1로 되돌아간다.
>
> 차이가 났을 때 원인을 가르는 법: 먼저 그 장의 diff가 위 4건 중 하나로 설명되는가를 본다.
> 설명되면 예외, 안 되면(훅과 무관한 다른 변화라면) 범위 위반이다.
>
> 🔴 **실측 결과 (최종 리뷰어, 독립 재렌더)**: 형제갈등 1~7장이 08-08 기준선과 **7/7 바이트 동일** —
> 위 예외는 **발동되지 않았다.** (08-08 기준선 PNG 자체가 그 4건이 든 작업 트리로 렌더된 것이었다.)
> 다음 사람은 이 카브아웃을 근거로 검사를 느슨하게 하지 마라 — 실측이 안 그럴 필요가 없다고 말했다.

- [ ] **Step 5: 전수 게이트**

```bash
for d in output/drafts/*/; do
  [ -f "$d/slides.json" ] || continue
  python3 scripts/check-slides.py "$d" --quiet || echo "❌ $d"
done
```
Expected: `❌` 는 A1·A4·A6(이력 규칙)만. 규칙 20·18·19 실패는 0건

- [ ] **Step 6: 임시 목업을 지운다**

```bash
cd ~/dev/little-tale-marketing
rm -f brand/_hookmock.html brand/_bodymock.html brand/_slidesmock.html brand/_sheet.html
rm -rf brand/_deck
ls brand/_* 2>/dev/null || echo "목업 정리 완료"
```

- [ ] **Step 7: 커밋**

```bash
git add output/drafts brand
git commit -m "content: 재고 11편 훅 재렌더 + 임시 목업 정리"
git status --short | wc -l
```

> ⚠️ `git add output/drafts` 는 **추적되지 않던 다른 파일까지 끌어올 수 있다.**
> `git status --short -- output/` 로 먼저 확인하고, 딴 게 섞이면 편 폴더를 하나씩 add 한다.

---

## 완료 판정

- [ ] `./scripts/check-slides.test.sh` 통과 (규칙 20 테스트 포함)
- [ ] 11편 전부 규칙 20 통과
- [ ] **11편의 1장을 눈으로 확인**했고, 편별 판정이 보고에 있다
- [ ] 2~8장 픽셀 동일 확인 (재렌더 여부 명시)
- [ ] `docs/DESIGN-STANDARD.md` · `cardnews-writer.md` 에 살아 있는 옛 규칙이 없다
- [ ] 임시 목업 파일이 저장소에 없다
- [ ] 커밋마다 `git status --short | wc -l` 이 기준선(69)에서 안 늘었다

> `verification-before-completion` 을 따른다 — **명령을 실제로 돌린 출력**과
> **열어본 PNG** 를 근거로 말한다. "코드가 맞아 보임"은 증거가 아니다.
