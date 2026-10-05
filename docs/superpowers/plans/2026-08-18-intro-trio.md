# 핀 트리오 구현 계획

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 프로필 상단 고정 3칸에 들어갈 `intro` 3편(릴스①=무엇 · 카드뉴스②=어떻게 · 릴스③=왜)을, 실제 제품 화면을 폰 목업에 담아 만든다.

**Architecture:** 기존 파이프라인을 **수정하지 않고** 그 입력을 새로 만드는 방식이다. 폰 목업은 headless Chrome이 HTML을 PNG로 굽고(`make-phone-shot.sh`), 그 PNG가 카드뉴스에는 `slides.json` 의 `img` 로, 릴스에는 `clips/v-{n}.mp4`(정지 클립)로 들어간다. 렌더러·합성기·계약 검사기는 자기가 늘 받던 것을 그대로 받는다.

**Tech Stack:** `bash` · `python3` · `ffmpeg` · headless Chrome `--screenshot` (이 레포엔 Node/npm도 ImageMagick도 **없다** — 둘 다 쓰지 않는다)

**Spec:** [`docs/superpowers/specs/2026-08-18-intro-trio-design.md`](../specs/2026-08-18-intro-trio-design.md)

## Global Constraints

- **해요체 하나로. 합니다체 금지.** CTA·선언문도 예외 없다 (절대룰 1 · `check-slides.py` 규칙 1)
- **금액 숫자 0개.** 「무료」는 써도 되고 경고로만 잡힌다 (절대룰 5 · `check-slides.py` 규칙 3이 이미 이렇게 구현돼 있다)
- **CTA 1순위 = 팔로우.** 최대 2개 (절대룰 3)
- **`intro` 정원 = 3편.** 넘으면 기계가 반려한다 (Task 1)
- **폰 화면 위에 글자 금지 · 캡처 크롭 금지** (스펙 §6) — 둘 다 「진짜 화면」이라는 이 포맷의 유일한 가치를 깎는다
- 카드뉴스 4:5 = `1080×1350`, 좌우 안전영역 `--safe-x: 34px`
- 릴스 = `1080×1920` · `FPS 30` (`compose-reel.sh:28` `W, H, FPS = 1080, 1920, 30`)
- 프로필 그리드 크롭 = **3:4** → 릴스 커버 훅 글자는 **중앙 `1080×1440`** 안에 가둔다
- 캡처 뷰포트 = `390×844`, DPR 2 (실측 출력 `780×1688`)
- 색은 `brand/tokens.css` 에 **이미 있는 값만** 쓴다. 새 색 금지
- 새 스크립트의 임시 경로는 **`$$` 로 가르고 `trap` 으로 치운다** (CLAUDE.md 커밋 위생 4)
- **`git add` 는 그 태스크가 만든 파일만.** `-A`·`.`·`-a` 금지

### 🔴 손대지 않는 파일 — 다른 세션이 미커밋으로 들고 있다

`git status` 확인 2026-08-18 04:5x. **이 목록의 파일을 수정하는 단계는 이 계획에 하나도 없다.**

```
brand/reel-frame.css          brand/templates/reel-frame.html   brand/templates/storyboard.html
scripts/check-storyboard.py   scripts/render-reel-frames.sh     scripts/gen-scene.sh
scripts/check-render.py       scripts/check-layer2.py           scripts/make-srt.py
docs/SCORECARD.md             docs/REEL-GRAMMAR.md              docs/LESSONS.md
docs/NEXT.md                  docs/SWIPE-FILE.md                CLAUDE.md
.claude/skills/make-reel/SKILL.md   .claude/agents/reel-designer.md
```

만지려는 파일이 위에 있으면 **멈추고 알린다** (`ListAgents` → `SendMessage`). 고치지 않는다.

## File Structure

| 파일 | 신규/수정 | 책임 |
|---|---|---|
| `docs/decisions/0024-intro-class-pinned-trio.md` | 신규 | `intro` 계급의 **유일한 권위** — 정원·금액·커버 규격 |
| `scripts/check-slides.py` | **수정** (깨끗함, 소관 확인 완료) | 규칙 2 예외 + 정원 3편 강제 |
| `scripts/check-slides.test.sh` | **수정** | 위 두 동작의 회귀 테스트 |
| `brand/templates/phone.html` | 신규 | 폰 프레임 + 캡처 1장. **조판만 한다** |
| `scripts/make-phone-shot.sh` | 신규 | `phone.html` → PNG. **캡처를 자르지 않는다** |
| `scripts/make-phone-shot.test.sh` | 신규 | 크기·비크롭·순백아님 회귀 |
| `scripts/still-clip.sh` | 신규 | PNG → 정지 클립 mp4 (느린 줌) |
| `scripts/still-clip.test.sh` | 신규 | 길이·해상도·fps 회귀 |
| `brand/assets/product/*.png` · `capture-notes.md` | 신규 | 실제 제품 화면 + 재현 노트 |
| `brand/assets/intro/*.png` | 신규 | 폰 목업 합성 결과 |
| `output/drafts/2026-08-18-intro{1,2,3}-*/` | 신규 | 3편의 초안 |

**수정하는 기존 파일은 `check-slides.py` 와 그 테스트 둘뿐이다.** 나머지는 전부 신규 파일이라 다른 세션과 겹치지 않는다.

---

## Task 1: `intro` 계급 — ADR과 기계 강제

`intro` 카드뉴스는 **지금 상태로는 반드시 반려된다.** `check-slides.py` 규칙 2가 `동화책|리틀테일|프로필 링크` 를 마지막 장 밖에서 금지하는데, 튜토리얼은 본문 전체가 그 얘기다. 예외를 코드에 내되 **ADR이 먼저 있어야** 다음 사람이 왜 뚫려 있는지 안다.

**Files:**
- Create: `docs/decisions/0024-intro-class-pinned-trio.md`
- Modify: `scripts/check-slides.py` (규칙 2 부근 · 현재 305-308행)
- Test: `scripts/check-slides.test.sh`

**Interfaces:**
- Produces: 초안 폴더의 `meta.json` 에 `"kind": "intro"` 가 있으면 규칙 2를 건너뛴다. `kind` 가 없거나 다른 값이면 지금과 완전히 같이 동작한다.
- Produces: `output/drafts/*/meta.json` 중 `kind == "intro"` 인 폴더가 **4개 이상이면 반려**한다.

- [ ] **Step 1: ADR 번호를 다시 확인한다**

```bash
ls docs/decisions/ | grep -E '^00[0-9]{2}-' | sort | tail -3
```

`0023` 은 **이미 다른 세션이 가져갔다**(`0023-f3-rotation-waiver-once.md`, 커밋 `39bf5fc` — 이 계획서를 쓰는 도중에 들어왔다). 그래서 `0024` 로 배정돼 있다.

🔴 **그 사이 `0024` 도 누가 가져갔을 수 있다.** 위 명령의 결과가 `0023` 이 아니면 **다음 빈 번호**로 가고, 이 계획서와 스펙의 `ADR-0024` 를 전부 같이 고친다. 이 레포는 번호 충돌이 **이미 두 번** 났다(`0018→0022`, `0023→0024`).

- [ ] **Step 2: ADR을 쓴다**

`docs/decisions/_template.md` 형식을 따른다. 반드시 담을 것:

| 절 | 내용 |
|---|---|
| Context | 프로필에 「여긴 뭐 하는 데야」에 답하는 자리가 없다. `FUNNEL.md`·`ACCOUNTS.md` 의 「고정」은 전부 **고정 댓글**이고 고정 게시물은 없다 |
| Decision 1 | `intro` 계급 신설. **정원 3편.** 절대룰 2 본문은 고치지 않는다 |
| Decision 2 | 금액 숫자 0개 · CTA 팔로우 1순위 · 해요체 — **절대룰 1·3·5는 예외 없다** |
| Decision 3 | **형식 번호를 주지 않는다.** `F4` 를 만들면 게시 0편 상태에서 F1~F3 표본이 더 흩어진다 — [ADR-0017](../../decisions/_archive/0017-open-landing.md)이 같은 이유로 `F4` 를 이미 기각했다. `SCORECARD` 표본에서 제외한다 |
| Decision 4 | **커버 3종은 한 세트다.** 고정 = 레이아웃·밀리 크기와 각도·글자 크기·번호 뱃지 위치 / 변경 = 색·번호·글자. 색은 ①`--bg-peach` ②`--bg-sky` ③`--bg-lilac` (전부 `tokens.css` 기존 값) |
| Decision 5 | 릴스 커버 훅 글자는 **중앙 `1080×1440`** 안. 3:4 그리드 크롭에서 위아래 240px씩 날아간다 (`EXTERNAL-FACTS.md` 확인 2026-08-15 · 만료 2027-02-15) |
| Consequences | **성과를 못 잰다** (표본 제외). 프로필 방문 대비 팔로우 전환 계측 수단이 지금 없다 |
| Alternatives | 절대룰 2를 무른다 → 기각(어디까지 되는지 아무도 모르게 된다) · `F4` 신설 → 기각(위) · 정원 무제한 → 기각(피드가 카탈로그가 된다) |

- [ ] **Step 3: 실패하는 테스트를 쓴다**

`scripts/check-slides.test.sh` 끝에 붙인다. 이 파일의 기존 픽스처 헬퍼를 그대로 쓰고, 없으면 아래처럼 최소 픽스처를 만든다.

```bash
# ── intro 계급 (ADR-0024) ────────────────────────────────────────────
# 규칙 2(제품 언급 위치)만 뚫린다. 정원은 3편이다.
intro_fixture() {   # $1=kind ("" 면 meta.json 없음)
  local dir; dir="$(mktemp -d)/drafts/2026-08-18-intro-t"; mkdir -p "$dir"
  cat > "$dir/slides.json" <<'JSON'
[{"type":"hook","headline":"두 줄 훅이에요","punch":"이렇게 해요","sub":"저는 그랬어요."},
 {"type":"note","body":"동화책을 아이가 만들어요"},
 {"type":"cta","body":"팔로우 해주세요"}]
JSON
  [ -n "$1" ] && printf '{"kind":"%s"}\n' "$1" > "$dir/meta.json"
  echo "$dir"
}

D="$(intro_fixture intro)"
if python3 "$ROOT/scripts/check-slides.py" "$D" 2>&1 | grep -q "2 제품위치"; then
  bad "intro 인데 규칙 2가 여전히 걸린다"
else ok "intro 는 규칙 2를 건너뛴다"; fi

D="$(intro_fixture "")"
if python3 "$ROOT/scripts/check-slides.py" "$D" 2>&1 | grep -q "2 제품위치"; then
  ok "kind 없으면 규칙 2가 그대로 걸린다"
else bad "예외가 전편에 새고 있다"; fi

# 정원 4편이면 반려
D="$(intro_fixture intro)"; P="$(dirname "$D")"
for i in a b c; do mkdir -p "$P/2026-08-18-intro-$i"; printf '{"kind":"intro"}\n' > "$P/2026-08-18-intro-$i/meta.json"; done
if python3 "$ROOT/scripts/check-slides.py" "$D" 2>&1 | grep -q "정원"; then
  ok "intro 4편이면 반려한다"
else bad "정원 3편이 강제되지 않는다"; fi
```

- [ ] **Step 4: 테스트를 돌려 실패를 확인한다**

Run: `bash scripts/check-slides.test.sh 2>&1 | tail -20`
Expected: 위 3건 중 최소 2건이 ❌ (예외가 아직 없고 정원 검사도 없다)

- [ ] **Step 5: `check-slides.py` 를 고친다**

`slides = json.load(...)` 바로 아래에 `kind` 를 읽는다:

```python
    # `intro` 계급 — 프로필 상단 고정 3칸. ADR-0024.
    # meta.json 이 명시적으로 선언해야 하고, 없으면 지금까지와 완전히 같이 동작한다.
    kind = ""
    mj = os.path.join(folder, "meta.json")
    if os.path.exists(mj):
        try:
            kind = (json.load(open(mj, encoding="utf-8")).get("kind") or "").strip()
        except (json.JSONDecodeError, OSError, AttributeError):
            kind = ""   # 깨진 meta 는 예외를 주지 않는다 — 못 읽으면 정규 편으로 본다
```

규칙 2를 통째로 `if` 안에 넣는다 (현재 305-308행):

```python
    # 2. 제품 언급은 마지막 cta에만 (절대룰 2)
    #    🔴 예외는 `intro` 하나뿐이다 — 프로필 고정 3칸은 제품 설명이 본문이다(ADR-0024).
    #    나머지 규칙(1 해요체·3 가격·4 타입…)은 intro 도 그대로 받는다.
    if kind != "intro":
        for n, k, v, _ in fields:
            if re.search(r"(동화책|리틀테일|프로필 링크)", v) and n != len(slides):
                fails.append(f"2 제품위치: {n}장 {k} — 마지막 장이 아닌데 제품을 말함")
```

정원 검사를 그 아래에 붙인다:

```python
    # 2-1. intro 정원 3편 (ADR-0024). 예외 계급이 예외로 남는 유일한 방어선이다.
    if kind == "intro":
        import glob
        sibs = glob.glob(os.path.join(os.path.dirname(os.path.abspath(folder)), "*", "meta.json"))
        n_intro = 0
        for p in sibs:
            try:
                if (json.load(open(p, encoding="utf-8")).get("kind") or "") == "intro":
                    n_intro += 1
            except (json.JSONDecodeError, OSError, AttributeError):
                pass
        if n_intro > 3:
            fails.append(f"2-1 정원: intro 가 {n_intro}편 — 정원은 3편입니다 (ADR-0024)")
```

- [ ] **Step 6: 테스트를 돌려 통과를 확인한다**

Run: `bash scripts/check-slides.test.sh 2>&1 | tail -20`
Expected: 새 3건 전부 ✅ · **기존 케이스도 전부 ✅** (기존이 하나라도 깨지면 예외가 새고 있는 것이다)

- [ ] **Step 7: 커밋**

```bash
git add docs/decisions/0024-intro-class-pinned-trio.md scripts/check-slides.py scripts/check-slides.test.sh
git commit -m "feat(intro): 절대룰 2 예외를 «계급»으로 가른다 — 정원 3편을 기계가 센다"
```

---

## Task 2: 폰 목업 생성기

캡처 PNG 한 장을 브랜드 폰 프레임에 앉혀 카드뉴스/릴스 규격 PNG로 굽는다. 새 이미지 자산을 만들지 않는다 — 프레임은 CSS로 그린다.

**Files:**
- Create: `brand/templates/phone.html`
- Create: `scripts/make-phone-shot.sh`
- Test: `scripts/make-phone-shot.test.sh`

**Interfaces:**
- Produces: `bash scripts/make-phone-shot.sh <capture.png> <out.png> [W] [H] [BG]`
  - `W`·`H` 기본 `1080 1350` (카드뉴스). 릴스는 `1080 1920`.
  - `BG` 기본 `--bg-cream`. 받는 값은 `tokens.css` 의 배경 토큰 이름(`bg-cream|bg-peach|bg-sky|bg-lilac|bg-butter`)
  - 출력은 **정확히 `W×H`**. 캡처는 **비율을 지켜 축소만** 하고 절대 자르지 않는다.
  - 성공 시 exit 0, 캡처 파일이 없으면 exit 1

- [ ] **Step 1: 실패하는 테스트를 쓴다**

`scripts/make-phone-shot.test.sh`:

```bash
#!/usr/bin/env bash
# make-phone-shot.sh 회귀 테스트
#
# 세 가지만 본다: ①정확한 크기 ②캡처를 안 자름 ③순백이 아님(렌더 실패 감지).
# ③이 있는 이유 — 이 레포는 템플릿 경로가 어긋나 «순백 7장»이 나간 사고가 있다.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SCRIPT="$ROOT/scripts/make-phone-shot.sh"
PASS=0; FAIL=0
ok()  { PASS=$((PASS+1)); echo "  ✅ $1"; }
bad() { FAIL=$((FAIL+1)); echo "  ❌ $1"; }

WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT

# 알록달록한 가짜 캡처(390x844 비율)를 ffmpeg 로 만든다 — 순백 감지가 의미를 가지려면 색이 있어야 한다.
ffmpeg -nostdin -y -f lavfi -i "testsrc=size=780x1688:rate=1" -frames:v 1 "$WORK/cap.png" >/dev/null 2>&1
ffmpeg -nostdin -y -f lavfi -i "testsrc=size=1600x400:rate=1"  -frames:v 1 "$WORK/wide.png" >/dev/null 2>&1

dims() { python3 -c "
import struct,sys
d=open(sys.argv[1],'rb').read(33)
print(struct.unpack('>II', d[16:24])[0], struct.unpack('>II', d[16:24])[1])
" "$1"; }

# ① 크기
bash "$SCRIPT" "$WORK/cap.png" "$WORK/out45.png" 1080 1350 bg-cream >/dev/null 2>&1
[ "$(dims "$WORK/out45.png")" = "1080 1350" ] && ok "4:5 크기 1080x1350" || bad "4:5 크기: $(dims "$WORK/out45.png" 2>/dev/null)"

bash "$SCRIPT" "$WORK/cap.png" "$WORK/out916.png" 1080 1920 bg-sky >/dev/null 2>&1
[ "$(dims "$WORK/out916.png")" = "1080 1920" ] && ok "9:16 크기 1080x1920" || bad "9:16 크기: $(dims "$WORK/out916.png" 2>/dev/null)"

# ② 크롭 금지 — 극단적으로 넓은 캡처도 통째로 들어가야 하므로 실패 없이 나와야 한다
if bash "$SCRIPT" "$WORK/wide.png" "$WORK/outw.png" 1080 1350 bg-cream >/dev/null 2>&1 \
   && [ "$(dims "$WORK/outw.png")" = "1080 1350" ]; then
  ok "가로로 긴 캡처도 자르지 않고 담는다"
else bad "가로로 긴 캡처에서 깨진다 (크롭하거나 실패)"; fi

# ③ 순백 아님 — 평균 휘도가 250 이상이면 렌더가 안 된 것이다
yavg() { ffmpeg -nostdin -i "$1" -vf "signalstats,metadata=print:key=lavfi.signalstats.YAVG" \
         -f null - 2>&1 | grep -o 'YAVG=[0-9.]*' | head -1 | cut -d= -f2; }
Y="$(yavg "$WORK/out45.png")"
awk -v y="${Y:-255}" 'BEGIN{exit !(y<250 && y>5)}' \
  && ok "렌더됨 (YAVG=$Y)" || bad "순백/순흑 — 렌더 실패 의심 (YAVG=$Y)"

# ④ 없는 캡처는 조용히 통과하면 안 된다
bash "$SCRIPT" "$WORK/nope.png" "$WORK/x.png" >/dev/null 2>&1 \
  && bad "없는 캡처인데 exit 0" || ok "없는 캡처는 exit≠0"

echo "  — 통과 $PASS · 실패 $FAIL"
[ "$FAIL" -eq 0 ]
```

- [ ] **Step 2: 테스트를 돌려 실패를 확인한다**

Run: `bash scripts/make-phone-shot.test.sh`
Expected: FAIL — `make-phone-shot.sh: No such file or directory`

- [ ] **Step 3: 템플릿을 쓴다**

`brand/templates/phone.html`:

```html
<!doctype html>
<meta charset="utf-8">
<!-- 폰 목업 — 캡처 1장을 브랜드 프레임에 앉힌다. 조판만 하고 판정은 안 한다.
     🔴 화면 위에 글자를 얹지 않는다 (ADR-0024): 실제 UI 인지 우리 글자인지 안 갈린다.
     🔴 캡처는 비율을 지켜 축소만 한다: 잘린 UI 는 «진짜 화면»이 아니다. -->
<link rel="stylesheet" href="../tokens.css">
<style>
  html, body { margin: 0; padding: 0; }
  body {
    width: __W__px; height: __H__px;
    background: var(--__BG__);
    display: flex; align-items: center; justify-content: center;
    font-family: var(--font-kr);
  }
  .phone {
    /* 프레임 높이는 캔버스의 84%. 폭은 캡처 비율이 정한다. */
    height: calc(__H__px * 0.84);
    max-width: calc(__W__px - var(--safe-x) * 2 - 80px);
    aspect-ratio: __AR__;
    box-sizing: border-box;
    padding: 18px;
    border-radius: 56px;
    background: var(--ink-900);
    box-shadow: 0 24px 60px hsl(28 16% 20% / .22);
    display: flex;
  }
  .phone img {
    width: 100%; height: 100%;
    object-fit: contain;      /* 🔴 cover 금지 — cover 는 자른다 */
    border-radius: 40px;
    background: #fff;
  }
</style>
<div class="phone"><img src="__SHOT__" alt=""></div>
```

- [ ] **Step 4: 스크립트를 쓴다**

`scripts/make-phone-shot.sh`:

```bash
#!/usr/bin/env bash
# 캡처 PNG 한 장 → 폰 목업 PNG (카드뉴스 4:5 · 릴스 9:16)
#
# 사용:  make-phone-shot.sh <capture.png> <out.png> [W] [H] [BG토큰]
# 예:    make-phone-shot.sh brand/assets/product/chat.png brand/assets/intro/chat-45.png 1080 1350 bg-cream
#
# 🔴 임시 경로는 $$ 로 가른다 — 두 세션이 동시에 돌면 고정 이름이 서로를 지운다
#    (CLAUDE.md 커밋 위생 4).
set -euo pipefail

SHOT="${1:?캡처 PNG 경로가 필요해요}"
OUT="${2:?출력 PNG 경로가 필요해요}"
W="${3:-1080}"; H="${4:-1350}"; BG="${5:-bg-cream}"

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TPL="$ROOT/brand/templates/phone.html"
CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"

[ -f "$SHOT" ]   || { echo "❌ 캡처가 없어요: $SHOT"; exit 1; }
[ -f "$TPL" ]    || { echo "❌ 템플릿이 없어요: $TPL"; exit 1; }
[ -x "$CHROME" ] || { echo "❌ Chrome 이 없어요: $CHROME"; exit 1; }

WORK="/tmp/lt-phone-$$"
cleanup() { rm -rf "$WORK"; }
trap cleanup EXIT
mkdir -p "$WORK"

# 캡처의 가로세로비를 읽어 프레임 비율로 넘긴다 — 프레임이 캡처를 따라가야 안 잘린다.
read -r CW CH < <(python3 -c "
import struct,sys
d=open(sys.argv[1],'rb').read(33)
w,h=struct.unpack('>II', d[16:24])
print(w,h)
" "$SHOT")
AR="$(python3 -c "print(f'{$CW}/{$CH}')")"

# 템플릿을 치환한다. 캡처는 file:// 절대경로로 건다(상대경로는 --headless 에서 자주 빈다).
SHOT_ABS="$(cd "$(dirname "$SHOT")" && pwd)/$(basename "$SHOT")"
sed -e "s|__W__|$W|g" -e "s|__H__|$H|g" -e "s|__BG__|$BG|g" \
    -e "s|__AR__|$AR|g" -e "s|__SHOT__|file://$SHOT_ABS|g" \
    "$TPL" > "$WORK/phone.html"
# tokens.css 는 템플릿이 ../tokens.css 로 찾는다 — 작업 디렉터리에 같은 구조를 만든다.
mkdir -p "$WORK/templates" && mv "$WORK/phone.html" "$WORK/templates/phone.html"
cp "$ROOT/brand/tokens.css" "$WORK/tokens.css"

mkdir -p "$(dirname "$OUT")"
# macOS 엔 timeout 이 없다. Chrome 이 캡처 후 안 죽는 경우가 있어 perl alarm 으로 감싼다.
perl -e 'alarm 40; exec @ARGV' "$CHROME" --headless=new --no-sandbox --disable-gpu \
  --hide-scrollbars --force-device-scale-factor=1 \
  --window-size="$W,$H" --user-data-dir="$WORK/profile" \
  --allow-file-access-from-files \
  --screenshot="$OUT" "file://$WORK/templates/phone.html" >/dev/null 2>&1 || true

[ -s "$OUT" ] || { echo "❌ 렌더 실패: $OUT 이 비었어요"; exit 1; }
echo "✅ $OUT (${W}x${H}, 캡처 ${CW}x${CH})"
```

- [ ] **Step 5: 테스트를 돌려 통과를 확인한다**

Run: `chmod +x scripts/make-phone-shot.sh && bash scripts/make-phone-shot.test.sh`
Expected: 5건 전부 ✅

③이 실패하면 순백이 나온 것이다 — `tokens.css` 복사 경로나 `file://` 캡처 경로를 먼저 의심한다.

- [ ] **Step 6: 커밋**

```bash
git add brand/templates/phone.html scripts/make-phone-shot.sh scripts/make-phone-shot.test.sh
git commit -m "feat(intro): 폰 목업 생성기 — 캡처를 자르지 않고 브랜드 프레임에 앉힌다"
```

---

## Task 3: 제품 화면 캡처

**Files:**
- Create: `brand/assets/product/*.png` (9샷)
- Create: `brand/assets/product/capture-notes.md`

**Interfaces:**
- Produces: 스펙 §5 샷 리스트의 파일명 그대로 — `hero.png` `hero-build.png` `hero-name.png` `choice.png` `choice-after.png` `book.png` `wordplay.png` `chat.png` `preview.png`

- [ ] **Step 1: 브라우저를 모바일 뷰포트로 맞춘다**

`https://littletale.co.kr` · 뷰포트 `390×844` (출력은 DPR 2로 `780×1688`).

- [ ] **Step 2: 무인증 8샷을 찍는다**

`hero` `hero-build` `hero-name` `choice` `choice-after` `book` `wordplay` 는 랜딩 한 장에서 스크롤·타이핑·클릭으로 전부 나온다. `hero-name` 은 이름에 **`밀리`** 를 넣고 종류는 **`어린이`** 를 고른다 (계정 캐스팅과 맞춘다).

- [ ] **Step 3: `preview` 샷을 시도한다**

`/preview/:id` 또는 `/s/:token` 은 무인증이지만 **유효한 값이 아직 없다.** 못 구하면 `book.png` 로 대체하고 그 사실을 노트에 적는다. 편 구성은 안 바뀐다.

- [ ] **Step 4: 🔴 사람에게 로그인을 요청하고 `chat` 샷을 찍는다**

제품이 챗 진입 전 로그인 게이트를 걸어 뒀다 (2026-07-31 도입 · 2026-08-02 유지 확정). **비밀번호는 대신 입력하지 않는다** — 사용자가 브라우저에서 직접 로그인한 뒤 그 탭에서 캡처만 이어받는다. 질문 1개를 진행해 **아이가 답을 고르는 화면**을 잡는다(빈 채팅은 아무것도 설명하지 못한다).

- [ ] **Step 5: 재현 노트를 쓴다**

`brand/assets/product/capture-notes.md` — 샷마다 표 한 줄:

| 샷 | URL | 뷰포트 | 조작 | 캡처일 | 로그인 |
|---|---|---|---|---|---|

맨 위에 한 줄 적는다: *"스크립트가 없는 이유와, 스크립트로 옮기는 법은 스펙 §5에 있어요."*

- [ ] **Step 6: 커밋**

```bash
git add brand/assets/product/
git commit -m "assets(intro): 제품 화면 9샷 + 재현 노트 — 채팅만 사람이 1회 로그인"
```

---

## Task 4: 카드뉴스 ② 「어떻게」

스펙 §9는 릴스①을 먼저 만들라고 했다. **순서를 바꾼다** — 릴스 파이프라인 파일(`render-reel-frames.sh`·`reel-frame.css`·`check-storyboard.py`)이 지금 전부 다른 세션의 미커밋 상태다. 카드뉴스 경로는 깨끗하다. 스펙이 릴스①을 앞세운 이유는 *"자산 부족을 일찍 드러낸다"* 인데, 카드뉴스도 9샷 중 6샷을 쓰므로 그 목적은 그대로 달성된다.

**Files:**
- Create: `output/drafts/2026-08-18-intro2-어떻게/{meta.json,slides.json}` → `slide-0..7.png`
- Create: `brand/assets/intro/*.png` (폰 목업 6장)

**Interfaces:**
- Consumes: Task 2의 `make-phone-shot.sh` · Task 3의 `brand/assets/product/*.png`
- Consumes: Task 1의 `meta.json` `kind` 규약
- Produces: 슬라이드 8장. `slides.json` 각 원소는 기존 스키마 그대로 — `type` `img` `kicker` `headline` `punch` `sub` `imgPos` `hook_type`

- [ ] **Step 1: 폰 목업 6장을 굽는다**

```bash
mkdir -p brand/assets/intro
for s in hero-name chat choice-after book wordplay; do
  bash scripts/make-phone-shot.sh "brand/assets/product/$s.png" "brand/assets/intro/$s-45.png" 1080 1350 bg-cream
done
```

- [ ] **Step 2: `meta.json` 을 쓴다**

```json
{ "kind": "intro", "pin": 2, "axis": "어떻게" }
```

- [ ] **Step 3: `slides.json` 8장을 쓴다**

`cardnews-writer` 가 카피를 쓴다. 장 구성은 스펙 §8 표 그대로 고정한다:

| 장 | type | 내용 | img |
|---|---|---|---|
| 1 | `hook` | 커버 ② (`--bg-sky`) | 밀리 일러스트 |
| 2 | `note` | 스텝1 — 주인공을 정해요 | `intro/hero-name-45.png` |
| 3 | `script` | 스텝2 — 밀리가 묻고 **아이가** 대답해요 | `intro/chat-45.png` |
| 4 | `compare` | 스텝3 — 갈림길에서 아이가 골라요 | `intro/choice-after-45.png` |
| 5 | `note` | 스텝4 — 얼굴이 안 변해요 | `intro/book-45.png` |
| 6 | `list` | 스텝5 — 책 뒤에 낱말놀이 4장 | `intro/wordplay-45.png` |
| 7 | `note` | **무료 경계** — 표지랑 앞부분은 무료로 봐요 | 밀리 일러스트 |
| 8 | `cta` | 팔로우 | 밀리 일러스트 |

이 배치는 두 규칙을 이미 만족한다 — 검사 전에 확인한 것이다:
- **규칙 4 (연속 중복 금지):** `hook·note·script·compare·note·list·note·cta` — 이웃한 같은 타입이 없다
- **규칙 4-2 (무거운 폼 편당 1회):** `HEAVY_TYPES = ("script","comic","quote","compare","fork")` (`check-slides.py:47`) 중 `script` 1회 · `compare` 1회뿐이다

🔴 카피 사정으로 타입을 바꾸면 **위 두 줄을 다시 계산한다.** `scene` 이라는 타입은 이 레포에 없다 — 실재하는 타입은 `hook script note quote compare comic list cta stat fork big checklist` 다.

- [ ] **Step 4: 계약 검사를 돌린다**

Run: `python3 scripts/check-slides.py output/drafts/2026-08-18-intro2-어떻게`
Expected: 실패 0. 「3 가격(경고): 7장 — «무료»」 경고는 **의도한 것**이다(스펙 §2-1).

「2 제품위치」가 뜨면 `meta.json` 의 `kind` 가 안 읽힌 것이다.

- [ ] **Step 5: 렌더하고 눈으로 본다**

Run: `bash scripts/rerender-cardnews.sh output/drafts/2026-08-18-intro2-어떻게`
Expected: `slide-0.png` ~ `slide-7.png` 8장. **순백 장이 하나도 없어야 한다.**

폰 목업 장은 폰이 잘리지 않았는지, 화면 위에 우리 글자가 얹히지 않았는지 확인한다.

- [ ] **Step 6: 사람 승인 게이트**

렌더된 8장을 사용자에게 **파일로 보낸다.** 말로 설명하지 않는다.

- [ ] **Step 7: 커밋**

```bash
git add brand/assets/intro/ output/drafts/2026-08-18-intro2-어떻게/
git commit -m "feat(intro): 카드뉴스 ② «어떻게» — 실제 화면 5스텝 + 무료 경계 한 장"
```

---

## Task 5: 정지 클립 생성기

릴스는 컷마다 `clips/v-{n}.mp4` 가 있어야 한다 (`compose-reel.sh:70-74` — 없으면 반려). 폰 목업 컷은 Kling 으로 애니메이션할 대상이 아니므로, PNG를 그대로 클립으로 굽는다. **`compose-reel.sh` 는 고치지 않는다** — 늘 받던 입력을 그대로 준다.

**Files:**
- Create: `scripts/still-clip.sh`
- Test: `scripts/still-clip.test.sh`

**Interfaces:**
- Produces: `bash scripts/still-clip.sh <image.png> <seconds> <out.mp4>` → `1080×1920` · `30fps` · `yuv420p` · 무음
- 느린 줌 1.00 → 1.06 (정지 화면이 릴스에서 죽어 보이지 않게)

- [ ] **Step 1: 실패하는 테스트를 쓴다**

`scripts/still-clip.test.sh`:

```bash
#!/usr/bin/env bash
# still-clip.sh 회귀 테스트 — compose-reel.sh 가 받아들이는 규격인지만 본다.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SCRIPT="$ROOT/scripts/still-clip.sh"
PASS=0; FAIL=0
ok()  { PASS=$((PASS+1)); echo "  ✅ $1"; }
bad() { FAIL=$((FAIL+1)); echo "  ❌ $1"; }
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT

ffmpeg -nostdin -y -f lavfi -i "testsrc=size=1080x1920:rate=1" -frames:v 1 "$WORK/in.png" >/dev/null 2>&1
bash "$SCRIPT" "$WORK/in.png" 3 "$WORK/v.mp4" >/dev/null 2>&1

probe() { ffprobe -v error -select_streams v -show_entries "$1" -of csv=p=0 "$WORK/v.mp4"; }

[ "$(probe stream=width,height)" = "1080,1920" ] && ok "1080x1920" || bad "해상도: $(probe stream=width,height)"
[ "$(probe stream=r_frame_rate)" = "30/1" ]      && ok "30fps"     || bad "fps: $(probe stream=r_frame_rate)"
[ "$(probe stream=pix_fmt)" = "yuv420p" ]        && ok "yuv420p"   || bad "pix_fmt: $(probe stream=pix_fmt)"

D="$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$WORK/v.mp4")"
awk -v d="${D:-0}" 'BEGIN{exit !(d>2.8 && d<3.3)}' && ok "길이 3초 (=$D)" || bad "길이가 어긋난다: $D"

[ -z "$(ffprobe -v error -select_streams a -show_entries stream=index -of csv=p=0 "$WORK/v.mp4")" ] \
  && ok "무음" || bad "오디오 트랙이 붙었다 — compose-reel 이 음성을 따로 얹는다"

echo "  — 통과 $PASS · 실패 $FAIL"
[ "$FAIL" -eq 0 ]
```

- [ ] **Step 2: 테스트를 돌려 실패를 확인한다**

Run: `bash scripts/still-clip.test.sh`
Expected: FAIL — 스크립트가 없다

- [ ] **Step 3: 스크립트를 쓴다**

`scripts/still-clip.sh`:

```bash
#!/usr/bin/env bash
# 정지 PNG → 릴스 클립 mp4 (느린 줌)
#
# 사용:  still-clip.sh <image.png> <seconds> <out.mp4>
# 왜:    compose-reel.sh 는 컷마다 clips/v-{n}.mp4 를 요구한다(:70-74). 폰 목업 컷은
#        Kling 으로 움직일 대상이 아니라서, 여기서 규격에 맞는 클립을 굽는다.
#        🔴 compose-reel.sh 는 고치지 않는다 — 늘 받던 입력을 그대로 준다.
set -euo pipefail

IMG="${1:?이미지 경로가 필요해요}"
SEC="${2:?초가 필요해요}"
OUT="${3:?출력 경로가 필요해요}"
W=1080; H=1920; FPS=30      # compose-reel.sh:28 과 같은 값

[ -f "$IMG" ] || { echo "❌ 이미지가 없어요: $IMG"; exit 1; }
mkdir -p "$(dirname "$OUT")"

FRAMES="$(python3 -c "print(int(round($FPS * $SEC)))")"

# zoompan 은 입력을 먼저 키워 둬야 계단이 안 생긴다(2배).
ffmpeg -nostdin -y -loop 1 -framerate "$FPS" -t "$SEC" -i "$IMG" \
  -vf "scale=$((W*2)):$((H*2)):force_original_aspect_ratio=decrease,\
pad=$((W*2)):$((H*2)):(ow-iw)/2:(oh-ih)/2:color=white,\
zoompan=z='1+0.06*on/$FRAMES':x='iw/2-(iw/zoom/2)':y='ih/2-(ih/zoom/2)':d=1:s=${W}x${H}:fps=$FPS,\
setsar=1,format=yuv420p" \
  -an -c:v libx264 -preset medium -crf 20 -t "$SEC" "$OUT" >/tmp/lt-still-$$.log 2>&1 \
  || { echo "❌ 클립 생성 실패"; tail -12 /tmp/lt-still-$$.log; rm -f /tmp/lt-still-$$.log; exit 1; }
rm -f /tmp/lt-still-$$.log

echo "✅ $OUT (${SEC}초 · ${W}x${H} · ${FPS}fps)"
```

- [ ] **Step 4: 테스트를 돌려 통과를 확인한다**

Run: `chmod +x scripts/still-clip.sh && bash scripts/still-clip.test.sh`
Expected: 5건 전부 ✅

- [ ] **Step 5: 커밋**

```bash
git add scripts/still-clip.sh scripts/still-clip.test.sh
git commit -m "feat(intro): 정지 클립 생성기 — 폰 목업 컷을 compose-reel 규격으로 굽는다"
```

---

## Task 6: 릴스 ① 「무엇」

**Files:**
- Create: `output/drafts/2026-08-18-intro1-무엇/{meta.json,storyboard.json}` → `reel.mp4`
- Create: `brand/assets/intro/*-916.png` (폰 목업 9:16)

**Interfaces:**
- Consumes: Task 2 `make-phone-shot.sh` · Task 5 `still-clip.sh` · Task 3 캡처
- Produces: `reel.mp4` — `1080×1920` · 무음 (음원은 기존 규약대로 별도)

- [ ] **Step 1: 9:16 폰 목업을 굽는다**

```bash
for s in hero chat choice-after book; do
  bash scripts/make-phone-shot.sh "brand/assets/product/$s.png" "brand/assets/intro/$s-916.png" 1080 1920 bg-cream
done
```

- [ ] **Step 2: `meta.json` + `storyboard.json` 을 쓴다**

```json
{ "kind": "intro", "pin": 1, "axis": "무엇" }
```

`reel-writer` 가 대본을 쓴다. 고정 조건:
- 화자는 **밀리 하나** (전 형식 공통)
- 폰 목업 컷과 밀리 컷을 번갈아 — 폰만 이어지면 광고가 된다
- 착지 = 팔로우
- 커버 훅 글자는 **중앙 `1080×1440`** 안 (Global Constraints)

🔴 `check-storyboard.py` 는 **다른 세션의 미커밋 파일이다.** `meta.kind` 를 계약에 넣지 않는다 — 릴스 쪽 `kind` 는 `meta.json` 이 들고만 있고 계약 검사는 지금 스키마 그대로 통과해야 한다. 통과가 안 되면 **고치지 말고 알린다.**

- [ ] **Step 3: 폰 목업 컷의 클립을 굽는다**

컷 번호는 `storyboard.json` 이 정한 것을 쓴다. 예 — 2번 컷이 폰 목업이고 3.5초면:

```bash
bash scripts/still-clip.sh brand/assets/intro/chat-916.png 3.5 \
  output/drafts/2026-08-18-intro1-무엇/clips/v-2.mp4
```

밀리 컷은 기존 경로(장면 생성 → 클립)를 그대로 탄다.

- [ ] **Step 4: 합성한다**

Run: `bash scripts/compose-reel.sh output/drafts/2026-08-18-intro1-무엇`
Expected: `reel.mp4` · `1080×1920` · 길이가 스토리보드 합과 일치

「컷N: clips/v-N.mp4 없음」이 뜨면 Step 3에서 빠뜨린 컷이다.

- [ ] **Step 5: 사람 승인 게이트**

`reel.mp4` 를 **파일로 보낸다.**

- [ ] **Step 6: 커밋**

```bash
git add brand/assets/intro/ output/drafts/2026-08-18-intro1-무엇/
git commit -m "feat(intro): 릴스 ① «무엇» — 밀리가 실제 화면으로 데모를 보여준다"
```

---

## Task 7: 릴스 ③ 「왜」

**Files:**
- Create: `output/drafts/2026-08-18-intro3-왜/{meta.json,storyboard.json}` → `reel.mp4`

**Interfaces:**
- Consumes: Task 5 `still-clip.sh` · Task 3 캡처 · Task 6에서 구운 `*-916.png`
- Produces: `reel.mp4` — 창업자 **목소리만**, 얼굴 없음

- [ ] **Step 1: `meta.json` 을 쓴다**

```json
{ "kind": "intro", "pin": 3, "axis": "왜" }
```

- [ ] **Step 2: 대본을 쓴다**

착지는 North Star — *"동화를 읽는 아이에서, 동화를 만드는 아이로."*

🔴 **제품 기능을 세지 않는다.** 기능을 나열하면 릴스①과 같은 편이 된다. 이 편이 답하는 건 *"왜 만들었나"* 하나다.

- [ ] **Step 3: 나레이션을 넣는다**

창업자 목소리는 **사람이 녹음한다** — 이 레포의 자동화 경계에 한 줄 추가된다. 녹음 파일을 받아 기존 음성 경로에 얹는다. 받기 전까지 이 태스크는 **막힌 상태**이고, 그 사실을 사용자에게 알린다.

- [ ] **Step 4: 합성하고 승인 게이트**

Run: `bash scripts/compose-reel.sh output/drafts/2026-08-18-intro3-왜`
그리고 `reel.mp4` 를 **파일로 보낸다.**

- [ ] **Step 5: 🔴 커버 3종을 «세트로» 검수한다**

여기가 3편이 다 모이는 **유일한 지점**이다. 각 편은 자기 커버만 보고 지나가므로, 세트가 깨진 건 지금 아니면 안 잡힌다 (스펙 §7).

세 커버를 그리드 크기로 잘라 가로로 붙인다 — 인스타 프로필에서 보이는 그대로:

```bash
# 3:4 크롭 + 가로 3연 → 프로필 상단이 실제로 어떻게 보이는지
ffmpeg -nostdin -y \
  -i output/drafts/2026-08-18-intro1-무엇/cover.png \
  -i output/drafts/2026-08-18-intro2-어떻게/slide-0.png \
  -i output/drafts/2026-08-18-intro3-왜/cover.png \
  -filter_complex "[0:v]crop=iw:iw*4/3:0:(ih-iw*4/3)/2,scale=360:480[a];\
[1:v]crop=iw*3/4:ih:(iw-iw*3/4)/2:0,scale=360:480[b];\
[2:v]crop=iw:iw*4/3:0:(ih-iw*4/3)/2,scale=360:480[c];\
[a][b][c]hstack=inputs=3" /tmp/lt-pinset-$$.png
```

세 가지를 본다:
1. **고정이 고정인가** — 레이아웃·밀리 크기와 각도·글자 크기·번호 뱃지 위치가 셋 다 같은가
2. **변경만 변경인가** — 색(`--bg-peach`/`--bg-sky`/`--bg-lilac`)과 번호 ①②③, 글자만 다른가
3. **글자가 안 잘렸는가** — 릴스 커버(①③)의 훅이 중앙 `1080×1440` 안에 있었는지 이 크롭이 증명한다

하나라도 어긋나면 **그 편으로 돌아가 커버를 다시 굽는다.** 붙인 이미지도 사용자에게 파일로 보낸다.

- [ ] **Step 6: 커밋**

```bash
git add output/drafts/2026-08-18-intro3-왜/
git commit -m "feat(intro): 릴스 ③ «왜» — 창업자 목소리, 얼굴 없음"
```

---

## 완료 조건

- [ ] `bash scripts/check-slides.test.sh` 전건 통과 (기존 케이스 포함)
- [ ] `bash scripts/make-phone-shot.test.sh` 전건 통과
- [ ] `bash scripts/still-clip.test.sh` 전건 통과
- [ ] `python3 scripts/check-slides.py output/drafts/2026-08-18-intro2-어떻게` 실패 0
- [ ] 커버 3종 세트 검수 통과 (Task 7 Step 5)
- [ ] 3편 전부 사용자 승인 완료
- [ ] 손대지 않기로 한 파일 목록이 여전히 `M` 인 채로 남아 있다 (`git status`)
