# 릴스 영문화 파이프라인 — 구현 계획

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 사용자가 지정한 한국어 릴스 한 편을, 그림·클립·음악을 **한 장도 다시 만들지 않고**, 미국 부모용 영어판으로 다시 내어 Buffer 영문 채널에 적재한다.

**Architecture:** 그림에 글자가 없으므로(`scene-prompt.py:67`) 언어는 **텍스트 레이어에만** 있다. 그래서 `output/en/{ko-슬러그}/` 를 만들고 언어 무관 자산은 심볼릭 링크로 잇는다 — 기존 렌더·합성 스크립트가 인자만 바꿔서 그대로 돈다. 언어의 단일 진실은 `storyboard.meta.lang` 하나이고, 검사기는 **포크하지 않고** `_locale_ko.py` / `_locale_en.py` 표를 갈아끼운다.

**Tech Stack:** Python 3 (표준 라이브러리만) · bash · Chrome 헤드리스 렌더 · Gemini TTS · ffmpeg · Buffer GraphQL API

**Spec:** `docs/superpowers/specs/2026-08-29-en-localization-design.md`

## Global Constraints

전부 스펙에서 그대로 옮긴 값이다. **모든 태스크의 요구사항에 이게 암묵적으로 포함된다.**

- **영어 종류 = 미국 영어.** kindergarten · preschool · diaper · mom · daycare.
- **음성 = 영어 TTS 를 새로 굽는다.** 자막만 가는 판은 안 만든다.
- **언어의 단일 진실 = `storyboard.meta.lang`** (`"ko"` | `"en"`). 없으면 `ko`. `--lang` 플래그는 덮어쓰기용이고 기본값은 항상 `meta.lang`.
- **산출물 위치 = `output/en/{ko-슬러그}/`.** 폴더 이름은 원본과 1:1.
- **영문 서체 = Quicksand** (`brand/tokens.css:24-31` 에 이미 있다). 새 폰트를 들이지 않는다.
- **검사기를 포크하지 않는다.** `check-storyboard.py` · `check-comment.py` · `make-caption.py` · `make-srt.py` 는 `--lang` 으로 표만 갈아끼운다.
- 🔴 **한국어 경로 회귀 0.** 모든 태스크는 기존 편에 대한 검사 결과가 **한 글자도 안 바뀌었음**을 증명해야 한다.
- 🔴 **실측 없이 상수를 쓰지 않는다** (절대룰 7). 안 잰 값은 `None` 으로 두고 소비자가 **큰 소리로** 실패한다.
- 🔴 **다음 두 파일을 건드리지 않는다** — 다른 세션이 미커밋 상태로 만지는 중이다 (CLAUDE.md §2):
  `brand/reel-frame.css` · `brand/templates/reel-frame.html`
- 🔴 **커밋 위생**: `git add -A` · `git add .` · `git commit -a` 금지. 자기가 만진 파일만 `git add`.
- 🔴 **«끝» = `./scripts/branch-finish.sh`.** 로컬 커밋은 끝이 아니다.
- 테스트 관례: 이 레포엔 테스트 프레임워크가 없다. `scripts/<이름>.test.sh` 로 **실행 기반 검증**을 쓰고 `./scripts/run-tests.sh <필터>` 로 돌린다. 형식은 `scripts/make-srt.test.sh` 를 그대로 따른다.
- 작업 위치: 워크트리 `.claude/worktrees/en-localization` · 브랜치 `feat/en-localization`.

## 사람이 답해야 진행되는 것 (블로킹)

| # | 무엇 | 막는 태스크 |
|---|------|-----------|
| ~~U2~~ | ✅ **확정 (2026-08-31 사용자)** — 두 줄: `Turning what's on your kid's mind into stories.` / `One insight every night.` (포지셔닝 → 약속) | 해제됨 |
| ~~U3~~ | ✅ **확정 (2026-08-31 사용자)** — 밀리=**Millie** · 엄마=**Mom** · 아빠=**Dad**. 미국 영어 결정과 일관된다(mum 아님). | 해제됨 |
| ~~U4~~ | ✅ **확정 (2026-08-31 청음)** — child=**Leda** · parent=**Vindemiatrix** · teacher=**Erinome** | 해제됨 |
| U1 | 영문 계정 핸들 · 프로필 링크 | T13 (자리표시자로 진행 가능) |

**Phase 1(T1~T8)은 U1~U5 없이 전부 진행된다.** Phase 2 시작 전에 묻는다.

---

# Phase 1 — 기반 (한국어 회귀 0)

### Task 1: 로케일 로더 — `meta.lang` 이 언어를 정한다

**Files:**
- Create: `scripts/_locale_loader.py`
- Create: `scripts/_locale_ko.py`
- Create: `scripts/_locale_en.py`
- Test: `scripts/_locale.test.sh`

**Interfaces:**
- Consumes: 없음 (첫 태스크)
- Produces — 🔴 **파일 이름은 `_locale_loader.py` 다.** `_locale` 은 CPython **빌트인 C 모듈**이라
  (`import _locale` → `<module '_locale' (built-in)>`) `BuiltinImporter` 가 `PathFinder` 를 항상
  이기고 `scripts/_locale.py` 는 **영원히 안 실린다.** 쓰는 쪽은 전부
  `import _locale_loader as _locale` 로 별칭을 준다 — 아래 이름은 그대로 쓴다:
  - `_locale.resolve(meta: dict|None, override: str|None = None) -> str` — `"ko"` | `"en"`. 모르는 값이면 `ValueError("모르는 언어: …")`.
  - `_locale.load(lang: str) -> module` — `_locale_ko` 또는 `_locale_en` 모듈.
  - `_locale.for_storyboard(sb: dict, override=None) -> (str, module)` — 대본 dict 하나로 둘 다 준다.
  - 각 로케일 모듈은 `NAME` 을 들고, **두 모듈의 대문자 이름 집합이 항상 같다.**

- [ ] **Step 1: 실패하는 테스트를 쓴다**

`scripts/_locale.test.sh`:

```bash
#!/usr/bin/env bash
# _locale.py — 언어의 단일 진실은 storyboard.meta.lang 이다 (설계 §5-3)
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
t() { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi; }
py() { python3 -c "
import sys; sys.path.insert(0, 'scripts')
import _locale_loader as _locale
$1" 2>&1; }

echo "▶ _locale.py"
t "meta 가 비면 ko"          "$(py 'print(_locale.resolve({}))')"                  "^ko$"
t "meta 가 None 이어도 ko"    "$(py 'print(_locale.resolve(None))')"                "^ko$"
t "lang 없는 meta 도 ko"      "$(py 'print(_locale.resolve({"format":"F3"}))')"     "^ko$"
t "meta.lang=en 이면 en"      "$(py 'print(_locale.resolve({"lang":"en"}))')"       "^en$"
t "override 가 meta 를 이긴다" "$(py 'print(_locale.resolve({"lang":"ko"}, "en"))')" "^en$"
t "모르는 언어는 거절"        "$(py 'print(_locale.resolve({"lang":"jp"}))')"       "모르는 언어"
t "모르는 override 도 거절"   "$(py 'print(_locale.resolve({}, "fr"))')"            "모르는 언어"
t "ko 모듈이 실린다"          "$(py 'print(_locale.load("ko").NAME)')"              "^ko$"
t "en 모듈이 실린다"          "$(py 'print(_locale.load("en").NAME)')"              "^en$"
t "대본 하나로 둘 다 준다"     "$(py 'l,m=_locale.for_storyboard({"meta":{"lang":"en"}}); print(l, m.NAME)')" "^en en$"
t "meta 없는 대본도 ko"       "$(py 'l,m=_locale.for_storyboard({"cuts":[]}); print(l, m.NAME)')"            "^ko ko$"

# 🔴 이 레포의 대표 사고를 막는 검사다 — 한쪽 표에만 이름이 있으면 검사기가
#    «실패»가 아니라 **헛돈다** (CLAUDE.md §9 ③).
t "두 로케일의 이름 집합이 같다" "$(py '
ko, en = _locale.load("ko"), _locale.load("en")
k = {n for n in dir(ko) if n.isupper()}
e = {n for n in dir(en) if n.isupper()}
print("같음" if k == e else f"다름 ko만={sorted(k-e)} en만={sorted(e-k)}")')" "^같음$"

[ "$FAIL" -eq 0 ] && echo "✅ _locale" || echo "❌ _locale"
exit "$FAIL"
```

- [ ] **Step 2: 실패를 확인한다**

```bash
chmod +x scripts/_locale.test.sh && ./scripts/run-tests.sh _locale
```

기대: `ModuleNotFoundError: No module named '_locale'` 로 전 항목 ✗.

- [ ] **Step 3: 최소 구현**

`scripts/_locale_loader.py`:

```python
#!/usr/bin/env python3
"""언어별 상수·어휘의 단일 진입점.

🔴 왜 있나 (설계 §5-3): `--lang` 플래그를 여섯 스크립트에 손으로 넘기면 언젠가
   하나가 어긋난다. 그리고 어긋나도 **안 터진다** — 영문 대본을 한국어 규칙으로
   검사하면 «실패»가 아니라 헛돈다(CLAUDE.md §9 ③).
   그래서 권위는 `storyboard.meta.lang` **하나**다.

🔴 검사기를 포크하지 않는 이유도 같다. 포크하면 규칙이 조용히 갈린다.
   규칙 본체는 공유하고 **표만** 갈아끼운다.
"""
import importlib
import os
import sys

LANGS = ("ko", "en")
DEFAULT = "ko"          # 기존 편은 meta.lang 이 없다 — 마이그레이션 0건

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))


def resolve(meta, override=None):
    """meta.lang → 언어 코드. `override`(플래그)가 있으면 그게 이긴다."""
    lang = override or (meta or {}).get("lang") or DEFAULT
    if lang not in LANGS:
        raise ValueError(f"모르는 언어: {lang} (아는 것: {', '.join(LANGS)})")
    return lang


def load(lang):
    """언어별 표 모듈."""
    if lang not in LANGS:
        raise ValueError(f"모르는 언어: {lang} (아는 것: {', '.join(LANGS)})")
    return importlib.import_module(f"_locale_{lang}")


def for_storyboard(sb, override=None):
    """대본 dict 하나로 (언어코드, 표 모듈) 을 준다."""
    lang = resolve((sb or {}).get("meta"), override)
    return lang, load(lang)
```

`scripts/_locale_ko.py`:

```python
#!/usr/bin/env python3
"""한국어 표. 🔴 값은 전부 «지금 돌고 있는 것»에서 그대로 옮긴다 — 회귀 0."""
NAME = "ko"
```

`scripts/_locale_en.py`:

```python
#!/usr/bin/env python3
"""미국 영어 표.

🔴 안 잰 값은 `None` 으로 둔다 (절대룰 7). 소비자가 큰 소리로 실패해야 하고,
   «그럴듯한 기본값»으로 조용히 통과하면 안 된다.
"""
NAME = "en"
```

- [ ] **Step 4: 통과를 확인한다**

```bash
./scripts/run-tests.sh _locale
```

기대: `✅ _locale` · 12개 ✓.

- [ ] **Step 5: 커밋**

```bash
git add scripts/_locale_loader.py scripts/_locale_ko.py scripts/_locale_en.py scripts/_locale.test.sh
git commit -m "언어의 진실은 플래그가 아니라 meta.lang 이다 — 로케일 로더"
```

---

### Task 2: 언어별 상수를 로케일로 옮긴다 (ko 회귀 0)

**Files:**
- Modify: `scripts/_locale_ko.py` · `scripts/_locale_en.py`
- Modify: `scripts/check-storyboard.py:61` (`CAP_WIDTH_MAX`) · `:113` (`VOICE_SPEED`) · `:129-136` (`SPEECH_CAL`) · `:145-155` (`ORDINAL_RE`·`_ORD_LIST`·`ordinal_word`) · `:164` (`CAP_W_SPACE`·`CAP_W_LATIN`) · `:692` (`cap_width`) · `:719` (`hapnida`) · `:2700` (`main`)
- Test: `scripts/_locale.test.sh` (항목 추가) · `scripts/check-storyboard-regress.sh` (신규)

**Interfaces:**
- Consumes: `_locale.for_storyboard`, `_locale.load` (Task 1)
- Produces — **두 로케일이 반드시 같이 드는 이름:**
  - `CAP_W_SPACE: float` · `CAP_W_LATIN: float` — 폭 단위 가중치
  - `CAP_WIDTH_MAX: float|None` — 픽셀 실측 폭 상한 (en 은 T6 전까지 `None`)
  - `VOICE_SPEED: float` — atempo 배수
  - `SPEECH_CAL: dict[float, tuple[float, float]]` — 속도 → (기울기, 상수항) 실측 회귀
  - `ORDINAL_RE: re.Pattern` · `ORDINAL_WORDS: list[str]` · `ordinal_word(kind, rank) -> str`
  - `style_violations(text: str) -> list[str]` — 어투 위반. ko = 합니다체, en = 금지 오프너 · `You should` · 축약 안 한 형태
  - `cap_width(text: str) -> float` 는 `check-storyboard.py` 에 남되 **가중치를 로케일에서 받는다**

- [ ] **Step 1: 회귀 baseline 을 뜬다 (코드 수정 전)**

🔴 Step 2 의 검사 스크립트를 **먼저 쓰고**(그 안의 `--record` 모드), 코드를 고치기 **전에** 기준을 뜬다:

```bash
chmod +x scripts/check-storyboard-regress.sh
./scripts/check-storyboard-regress.sh --record .superpowers/sdd/2026-08-29-en-localization/cs-baseline.txt
```

기준 파일 경로를 리포트에 적는다. **편 0개면 스크립트가 스스로 실패한다** — 편을 못 찾은 기준은 기준이 아니다(CLAUDE.md §9 ②).

- [ ] **Step 2: 실패하는 테스트를 쓴다**

`scripts/check-storyboard-regress.sh`:

```bash
#!/usr/bin/env bash
# 🔴 로케일 분리가 한국어 편의 판정을 **한 글자도** 안 바꿨는지 본다.
#
# 🔴 **이름에 `.test.sh` 를 안 붙인다 — `run-tests.sh` 가 집으면 안 된다.**
#    이건 자족 테스트가 아니라 «전후 비교 도구»라, 기준 파일 없이 전수에서 돌면
#    항상 rc=0 으로 건너뛴다. 그러면 사람이 그 ✓ 를 «회귀 확인함»으로 읽는다 —
#    이 레포의 대표 사고인 «가만히 통과하는 게이트»다 (CLAUDE.md §9 ②).
#
# 🔴 `git worktree add` 를 쓰지 않는다 (CLAUDE.md §8). 생짜 worktree add 는 훅이 막고,
#    레포 밖에 파면 이 레포의 settings.json·훅이 통째로 격리된다. 그리고 «기준 출력»만
#    있으면 워크트리가 애초에 필요 없다.
#
#   기록:  ./scripts/check-storyboard-regress.sh --record <파일>   ← 코드 고치기 «전»
#   비교:  ./scripts/check-storyboard-regress.sh --compare <파일>  ← 고친 «뒤»
#   인자 없음(=run-tests.sh 전수): 기준이 없으므로 건너뛴다고 «말하고» 0 으로 끝낸다.
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0

run_all() {
  local d
  for d in output/drafts/*/ output/approved/*/; do
    [ -f "$d/storyboard.json" ] || continue
    echo "=== $(basename "$d")"
    python3 scripts/check-storyboard.py "$d" 2>&1
  done
}

MODE="${1:-}"; REF="${2:-}"
case "$MODE" in
  --record)
    [ -n "$REF" ] || { echo "❌ --record 에는 파일 경로가 필요합니다"; exit 2; }
    run_all > "$REF"
    N="$(grep -c '^=== ' "$REF" || true)"
    # 🔴 «0건 통과»를 못 하게 한다 — 편을 못 찾은 기준은 기준이 아니다 (CLAUDE.md §9 ②)
    [ "${N:-0}" -ge 1 ] || { echo "❌ 편을 하나도 못 찾았다 — 기준이 헛돌았다"; exit 1; }
    echo "✅ 기준 $N 편 기록: $REF"; exit 0 ;;
  --compare)
    [ -f "$REF" ] || { echo "❌ 기준 파일이 없습니다: $REF"; exit 2; } ;;
  "")
    echo "⏭ 기준 파일이 없어 건너뜁니다 — 코드 고치기 전에 --record 로 뜨세요"; exit 0 ;;
  *) echo "❌ 모르는 옵션: $MODE"; exit 2 ;;
esac

echo "▶ check-storyboard 한국어 회귀"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
run_all > "$TMP/after.txt"
N="$(grep -c '^=== ' "$REF" || true)"
if [ "${N:-0}" -lt 1 ]; then echo "  ✗ 기준에 편이 0개다 — 검사가 헛돌았다"; FAIL=1; fi
if diff -u "$REF" "$TMP/after.txt" > "$TMP/d.txt"; then
  echo "  ✓ $N 편 판정이 동일하다"
else
  echo "  ✗ 판정이 달라졌다:"; head -40 "$TMP/d.txt"; FAIL=1
fi

[ "$FAIL" -eq 0 ] && echo "✅ 한국어 회귀 0" || echo "❌ 한국어 회귀 발생"
exit "$FAIL"
```

`scripts/_locale.test.sh` 끝에 추가:

```bash
echo "▶ 로케일 표"
t "ko 폭 상한 27.0"        "$(py 'print(_locale.load("ko").CAP_WIDTH_MAX)')"        "^27\.0$"
t "ko 라틴 가중치 0.55"     "$(py 'print(_locale.load("ko").CAP_W_LATIN)')"          "^0\.55$"
t "ko 속도 1.25"           "$(py 'print(_locale.load("ko").VOICE_SPEED)')"          "^1\.25$"
t "ko 서수 «첫째»"          "$(py 'print(_locale.load("ko").ordinal_word("list", 1))')" "^첫째$"
t "ko 서수 «3위»"           "$(py 'print(_locale.load("ko").ordinal_word("rank", 3))')" "^3위$"
t "ko 합니다체를 잡는다"     "$(py 'print(_locale.load("ko").style_violations("아이가 웃습니다"))')" "웃습니다"
t "ko 해요체는 통과"        "$(py 'print(_locale.load("ko").style_violations("아이가 웃어요"))')"   "^\[\]$"
# 🔴 en 폭은 아직 «안 잰 값»이다 — 그럴듯한 기본값으로 조용히 통과하면 안 된다
t "en 폭 상한은 아직 None"  "$(py 'print(_locale.load("en").CAP_WIDTH_MAX)')"        "^None$"
t "en 라벨 폭도 아직 None"  "$(py 'print(_locale.load("en").LABEL_WIDTH_MAX)')"      "^None$"
t "en 서수 «First»"        "$(py 'print(_locale.load("en").ordinal_word("list", 1))')" "^First$"
t "en 서수 «#3»"           "$(py 'print(_locale.load("en").ordinal_word("rank", 3))')" "^#3$"
t "en 금지 오프너를 잡는다"  "$(py 'print(_locale.load("en").style_violations("As a parent, you know this"))')" "As a parent,"
t "en 훈계형을 잡는다"      "$(py 'print(_locale.load("en").style_violations("You should stay calm"))')"       "You should"
t "en 축약 안 한 형태를 잡는다" "$(py 'print(_locale.load("en").style_violations("It is not a big deal"))')"   "It is"
t "en 정상 문장은 통과"     "$(py 'print(_locale.load("en").style_violations("She is not being difficult."))')" "^\[\]$"
```

- [ ] **Step 3: 실패를 확인한다**

```bash
chmod +x scripts/check-storyboard-regress.sh
./scripts/run-tests.sh _locale        # 새 항목 ✗ (AttributeError)
```

기대: `CAP_WIDTH_MAX` 등이 없어 새 항목 전부 ✗. 기존 12개는 ✓.

- [ ] **Step 4: 표를 채운다 — ko 는 «지금 값 그대로»**

`scripts/_locale_ko.py` 에 추가 (값은 `check-storyboard.py` 에서 **복사**한다, 다시 정하지 않는다):

```python
import re

CAP_W_SPACE, CAP_W_LATIN = 0.35, 0.55
CAP_WIDTH_MAX = 27.0
VOICE_SPEED = 1.25
SPEECH_CAL = {                  # SPEED: (기울기, 상수항) — 실측 회귀
    1.3: (0.1097, 0.2914),
    1.6: (0.0799, 0.2550),
}
ORDINAL_RE = re.compile(r"^(\d+위|첫째|둘째|셋째|넷째|다섯째)[,·]?\s")
ORDINAL_WORDS = ["첫째", "둘째", "셋째", "넷째", "다섯째"]


def ordinal_word(kind, rank):
    if kind == "rank":
        return f"{rank}위"
    return ORDINAL_WORDS[min(max(int(rank or 1) - 1, 0), len(ORDINAL_WORDS) - 1)]


def style_violations(text):
    """합니다체를 찾는다 (절대룰 1 · ADR-0001).

    받침 ㅂ + 니다 로 판정한다 — `합니다|습니다|입니다` 셋만 보면
    갑니다·나옵니다·모릅니다를 통째로 놓친다."""
    return [m.group(0) for m in re.finditer(r"([가-힣])니다", text or "")
            if (ord(m.group(1)) - 0xAC00) % 28 == 17]
```

`scripts/_locale_en.py` 에 추가:

```python
import re

# 🔴 라틴 전용이라 «한글 한 자» 단위가 그대로는 안 맞는다. 서체도 Gowun Dodum →
#    Quicksand 로 바뀐다. T6 캘리브레이션이 이 셋을 실측으로 채운다.
CAP_W_SPACE, CAP_W_LATIN = 0.35, 0.55   # 🔴 잠정 — T6 가 덮어쓴다
CAP_WIDTH_MAX = None                    # 🔴 안 쟀다. 소비자가 큰 소리로 실패한다
VOICE_SPEED = 1.25                      # 🔴 잠정 — T12 가 청음·실측으로 확정한다
SPEECH_CAL = {}                         # 🔴 영어 회귀 없음. T12 가 첫 편을 굽고 채운다

ORDINAL_RE = re.compile(r"^(#\d+|First|Second|Third|Fourth|Fifth)[,.]?\s")
ORDINAL_WORDS = ["First", "Second", "Third", "Fourth", "Fifth"]

# docs/EN-VOICE.md 가 권위다. 여기는 그 기계 강제분이다.
# 🔴 **소문자다.** 대문자로 두면 Task 1 의 «두 로케일의 이름 집합이 같다» 검사가 깨진다 —
# 이 셋은 en 전용 개념이고, ko 에 빈 껍데기를 심는 건 표를 거짓말하게 만든다.
_forbidden_openers = ("As a parent,", "In today's world,", "It's important to", "Studies show")
_forbidden_phrases = ("You should",)
# 축약을 안 하면 즉시 stiff 하다 — 영어 어투 규격의 1번
_uncontracted = ("It is ", "you are ", "do not ", "does not ", "did not ",
                 "cannot ", "will not ", "they are ", "that is ")


def ordinal_word(kind, rank):
    if kind == "rank":
        return f"#{rank}"
    return ORDINAL_WORDS[min(max(int(rank or 1) - 1, 0), len(ORDINAL_WORDS) - 1)]


def style_violations(text):
    t = text or ""
    hits = [p for p in _forbidden_openers if t.startswith(p)]
    hits += [p for p in _forbidden_phrases if p in t]
    hits += [p.strip() for p in _uncontracted if p in t or t.startswith(p.capitalize())]
    return hits
```

- [ ] **Step 5: `check-storyboard.py` 를 표에서 읽게 바꾼다**

`check-storyboard.py` 안:
1. `CAP_W_SPACE`·`CAP_W_LATIN`·`CAP_WIDTH_MAX`·`VOICE_SPEED`·`SPEECH_CAL`·`ORDINAL_RE`·`_ORD_LIST`·`ordinal_word`·`hapnida` 의 **정의를 지우고**, 대신 `check(folder, lang=None)` 안에서 `LC = _locale.load(lang)` 로 받는다.
2. 모듈 최상위에서 쓰이던 파생값(`CAP_WIDTH_VOICED`)은 **함수 안**으로 내린다:
   ```python
   def voiced_cap_width(LC):
       """자막 폭 상한을 회귀에서 파생한다. 🔴 안 잰 속도면 큰 소리로 실패한다."""
       if not LC.SPEECH_CAL:
           raise SystemExit(f"❌ {LC.NAME} 음성 회귀가 비어 있다 — 첫 편을 굽고 "
                            f"_locale_{LC.NAME}.py 의 SPEECH_CAL 에 실측을 넣어라 (계획 T12)")
       if LC.VOICE_SPEED in LC.SPEECH_CAL:
           a, b = LC.SPEECH_CAL[LC.VOICE_SPEED]
       else:
           near = min(LC.SPEECH_CAL, key=lambda k: abs(k - LC.VOICE_SPEED))
           a0, b = LC.SPEECH_CAL[near]
           a = a0 * near / LC.VOICE_SPEED
           sys.stderr.write(f"⚠️ SPEED {LC.VOICE_SPEED} 는 실측이 없다 — {near} 에서 어림한다\n")
       return round((CAP_SLOT_SEC - b) / a, 1)
   ```
3. `cap_width(text)` → `cap_width(text, LC)`. 호출부 전부 갱신.
4. 폭 상한을 쓰는 자리에서 `LC.CAP_WIDTH_MAX is None` 이면:
   ```python
   raise SystemExit(f"❌ {LC.NAME} 자막 폭 상한이 안 잰 값(None)이다 — 계획 T6 을 먼저 돌려라")
   ```
5. `main()` 에 플래그 추가:
   ```python
   ap.add_argument("--lang", choices=["ko", "en"], default=None,
                   help="기본값은 storyboard.meta.lang (없으면 ko)")
   ...
   err, info = check(a.folder, a.lang)
   ```
6. `check()` 는 대본을 읽은 직후 `lang = _locale.resolve(sb.get("meta"), lang_override)` 로 언어를 정한다.

- [ ] **Step 6: 통과와 회귀 0 을 확인한다**

```bash
./scripts/run-tests.sh _locale
./scripts/check-storyboard-regress.sh --compare .superpowers/sdd/2026-08-29-en-localization/cs-baseline.txt
```

기대: `✅ _locale` (26개 ✓) · `✅ 한국어 회귀 0` (편 수 ≥ 1).

- [ ] **Step 7: 커밋**

```bash
git add scripts/_locale_ko.py scripts/_locale_en.py \
        scripts/check-storyboard.py scripts/_locale.test.sh \
        scripts/check-storyboard-regress.sh
git commit -m "검사기를 포크하지 않고 표만 갈아끼운다 — 언어 상수 분리"
```

---

### Task 3: `derive-en.sh` — 영문 폴더를 판다

**Files:**
- Create: `scripts/derive-en.sh`
- Test: `scripts/derive-en.test.sh`

**Interfaces:**
- Consumes: 없음
- Produces: `output/en/{ko-슬러그}/` 에
  - `scenes` · `clips` · `bgm.mp3` · `ambience.mp3` — 원본으로 가는 **상대 심볼릭 링크**
  - `source.json` — `{"ko_folder": str, "derived_at": str, "clips_sha": str, "en_title": null}`
  - `storyboard.json` — 원본의 **구조만** 복사하고 텍스트 필드를 비운 뼈대 (`meta.lang = "en"`)

- [ ] **Step 1: 실패하는 테스트를 쓴다**

`scripts/derive-en.test.sh`:

```bash
#!/usr/bin/env bash
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
t() { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi; }

# 한글 슬러그로 만든다 — 이 레포는 편 폴더가 전부 한글이다 (CLAUDE.md §9)
KO="$TMP/output/drafts/2026-01-01-테스트편"
mkdir -p "$KO/scenes" "$KO/clips"
: > "$KO/scenes/cut0.png"; : > "$KO/clips/v-0.mp4"
printf 'bgm' > "$KO/bgm.mp3"; printf 'amb' > "$KO/ambience.mp3"
python3 - "$KO" <<'PY'
import json, sys
json.dump({"meta": {"title": "말썽인 줄 알았던//행동", "format": "F3", "speaker": "parent",
                    "insight": "성장일 수 있어요", "voiced": True},
           "cuts": [{"n": 0, "kind": "scene", "seg": "H", "sec": 4.0, "vo": ["가", "나"],
                     "scene": "저녁 거실", "img": "cut0.png"}],
           "cta": {"sec": 5, "img": "cta.png"}},
          open(sys.argv[1] + "/storyboard.json", "w", encoding="utf-8"), ensure_ascii=False)
PY

echo "▶ derive-en.sh"
OUT="$(LT_OUTPUT_ROOT="$TMP/output" ./scripts/derive-en.sh "$KO" 2>&1)"
EN="$TMP/output/en/2026-01-01-테스트편"

t "폴더를 만든다"            "$([ -d "$EN" ] && echo ok)"                       "^ok$"
t "scenes 가 심볼릭 링크다"   "$([ -L "$EN/scenes" ] && echo ok)"                "^ok$"
t "clips 가 심볼릭 링크다"    "$([ -L "$EN/clips" ] && echo ok)"                 "^ok$"
t "링크가 원본을 가리킨다"    "$(cat "$EN/scenes/cut0.png" >/dev/null 2>&1 && echo ok)" "^ok$"
t "bgm 이 이어진다"          "$(cat "$EN/bgm.mp3")"                             "^bgm$"
t "ambience 가 이어진다"      "$(cat "$EN/ambience.mp3")"                        "^amb$"
# 🔴 상대 링크여야 한다 — 절대 경로면 레포를 옮기거나 워크트리에서 깨진다
t "상대 링크다"              "$(readlink "$EN/scenes")"                          "^\.\./\.\./drafts/"

t "source.json 이 원본을 적는다" "$(python3 -c "import json;print(json.load(open('$EN/source.json'))['ko_folder'])")" "테스트편"
t "clips 지문을 남긴다"       "$(python3 -c "import json;print(len(json.load(open('$EN/source.json'))['clips_sha']))")" "^[0-9]+$"

t "대본의 lang 이 en"        "$(python3 -c "import json;print(json.load(open('$EN/storyboard.json'))['meta']['lang'])")" "^en$"
t "컷 수가 같다"             "$(python3 -c "import json;print(len(json.load(open('$EN/storyboard.json'))['cuts']))")"    "^1$"
# 🔴 뼈대다 — 한국어 문장이 한 줄도 넘어오면 안 된다 (Pass B 가 한국어를 보면 직역이 된다)
t "한국어가 한 글자도 없다"   "$(grep -c '[가-힣]' "$EN/storyboard.json")"        "^0$"
t "구조 필드는 남는다"        "$(python3 -c "import json;c=json.load(open('$EN/storyboard.json'))['cuts'][0];print(c['seg'], c['kind'], len(c['vo']))")" "^H scene 2$"

t "같은 폴더에 두 번 돌리면 거절" "$(LT_OUTPUT_ROOT="$TMP/output" ./scripts/derive-en.sh "$KO" 2>&1)" "이미 있습니다"
t "--force 면 다시 판다"      "$(LT_OUTPUT_ROOT="$TMP/output" ./scripts/derive-en.sh "$KO" --force 2>&1)" "✅"
t "없는 폴더는 거절"          "$(LT_OUTPUT_ROOT="$TMP/output" ./scripts/derive-en.sh "$TMP/없음" 2>&1)"   "폴더가 없습니다"

# 🔴 **실제 편으로도 돈다.** 인공 픽스처만 보면 «가만히 통과하는 게이트»가 된다 —
#    브리프의 첫 픽스처엔 emotion·pillar 필드가 아예 없어서, 통과가 «한국어가 안 샌다»를
#    전혀 증명하지 못했다(실제 편에선 27자가 샜다). 편 이름을 박지 않고 **찾는다** —
#    편은 사라진다. 하나도 못 찾으면 건너뛰지 말고 **실패**한다 (CLAUDE.md §9 ②).
REAL="$(ls -d output/drafts/*/ 2>/dev/null | while read -r d; do
          [ -f "$d/storyboard.json" ] && echo "$d" && break; done)"
if [ -n "$REAL" ]; then
  LT_OUTPUT_ROOT="$TMP/real" ./scripts/derive-en.sh "$REAL" >/dev/null 2>&1
  RS="$TMP/real/en/$(basename "$REAL")/storyboard.json"
  t "실제 편에도 한국어가 0"  "$(grep -c '[가-힣]' "$RS" 2>&1)"  "^0$"
else
  echo "  ✗ output/drafts 에서 편을 하나도 못 찾았다 — 검사가 헛돌았다"; FAIL=1
fi

[ "$FAIL" -eq 0 ] && echo "✅ derive-en" || echo "❌ derive-en"
exit "$FAIL"
```

- [ ] **Step 2: 실패를 확인한다**

```bash
chmod +x scripts/derive-en.test.sh && ./scripts/run-tests.sh derive-en
```

기대: `No such file or directory` 로 전 항목 ✗.

- [ ] **Step 3: 구현**

`scripts/derive-en.sh` — 요점:
- `LT_OUTPUT_ROOT` 기본값은 `$ROOT/output` (테스트가 갈아끼운다).
- 링크는 `ln -s ../../drafts/<슬러그>/<이름>` 으로 **상대**로 만든다.
- `clips_sha` = `find <clips> -type f | LC_ALL=C sort | xargs shasum | shasum | cut -c1-12`.
- 뼈대 대본은 파이썬으로 만든다 — **텍스트 필드를 지우고 구조만 남긴다**:
  - 지운다: `meta.title` · `insight` · `ask` · `concept` · `sideWhy` · `note` · `take` · 컷의 `vo`(길이만 유지해 빈 문자열) · `label` · `scene` · `motion` · `face` · `overlay.text` · `cta` 의 문구
  - 남긴다: `n` · `kind` · `seg` · `sec` · `rank` · `img` · `voSec` · `meta.format` · `speaker` · `voiced` · `listKind` · `landing` · `hookFormula`
  - 넣는다: `meta.lang = "en"` (그게 전부다)
  - 🔴 **`emotion` · `pillar` · `refExtra` · `meta.source` 는 남기지 않는다.** 처음엔 남기라고
    적었는데 **실제 데이터에서 전부 한국어였다** — 최근 8편 전수: `emotion` 8/8 한국어
    (`좌절`·`전개`·`관계`), `pillar` 8/8 한국어(`P1 발달·이해`), `refExtra` 는 한글 슬러그가
    든 경로를 통째로 박는다. 실제 편으로 돌리면 `grep -c '[가-힣]'` 가 0 이 아니라 **27** 이다.
    · `pillar` — 영문판이 어차피 다시 정하는 편성 메타
    · `refExtra` — 한국어 폴더로 가는 경로라 영문 쪽엔 무의미(T4 가 `scene_png` 를 따로 준다)
    · `emotion` — 기계가 쓰지만 **영문판에서 다시 정해야 하는 값**이다. 원본 감정을 물려주면
      한국어가 새는 동시에 영문 작가가 바꿀 수 있는 박자를 미리 못 박는다 → **T10 의 Pass B 가
      `brand/acting-map.json` 의 열거값에서 골라 채운다.**
    · `meta.source` — 슬러그가 한글이라 넣는 순간 불변식이 깨진다. 원본 추적은 `source.json` 몫.
- `set -euo pipefail` · halt 가드 · 실행 중 편집 방어는 **넣지 않는다** (짧고 렌더를 안 한다).

- [ ] **Step 4: 통과를 확인한다**

```bash
./scripts/run-tests.sh derive-en
```

기대: `✅ derive-en` · 18개 ✓.

- [ ] **Step 5: 커밋**

```bash
git add scripts/derive-en.sh scripts/derive-en.test.sh
git commit -m "영문 폴더는 원본을 링크로 업는다 — derive-en.sh"
```

---

### Task 4: `en-brief.py` — 슬롯 예산을 기계가 뽑는다

**Files:**
- Create: `scripts/en-brief.py`
- Test: `scripts/en-brief.test.sh`

**Interfaces:**
- Consumes: `output/en/{슬러그}/storyboard.json` (뼈대, Task 3) + `source.json` 의 `ko_folder`
- Produces: `output/en/{슬러그}/brief.skeleton.json`
  ```json
  {"lang": "en", "format": "F3", "speaker": "parent", "voiced": true,
   "total_sec_max": 50.0,
   "cuts": [{"n": 0, "seg": "H", "kind": "scene", "sec": 4.0,
             "lines": [{"i": 0, "sec_budget": 1.13, "width_max": null},
                       {"i": 1, "sec_budget": 2.87, "width_max": null}],
             "scene_png": "scenes/cut0.png", "clip_sec_max": 5.0}]}
  ```
  🔴 **한국어 문장이 한 줄도 안 들어간다.**

- [ ] **Step 1: 실패하는 테스트를 쓴다**

`scripts/en-brief.test.sh` (Task 3 테스트와 같은 픽스처 생성 함수를 복사해 쓴다 — 태스크를 순서 없이 읽을 수 있어야 한다):

```bash
#!/usr/bin/env bash
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
t() { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi; }

EN="$TMP/output/en/2026-01-01-테스트편"; mkdir -p "$EN/scenes"
: > "$EN/scenes/cut0.png"
python3 - "$EN" <<'PY'
import json, sys
json.dump({"meta": {"lang": "en", "format": "F3", "speaker": "parent", "voiced": True},
           "cuts": [{"n": 0, "kind": "scene", "seg": "H", "sec": 4.0, "vo": ["", ""],
                     "voSec": [1.13, 2.87], "img": "cut0.png"},
                    {"n": 1, "kind": "rcard", "seg": "B", "sec": 3.0, "vo": [""]}],
           "cta": {"sec": 5, "img": "cta.png"}},
          open(sys.argv[1] + "/storyboard.json", "w", encoding="utf-8"), ensure_ascii=False)
json.dump({"ko_folder": "output/drafts/2026-01-01-테스트편"},
          open(sys.argv[1] + "/source.json", "w", encoding="utf-8"), ensure_ascii=False)
PY

echo "▶ en-brief.py"
OUT="$(python3 scripts/en-brief.py "$EN" 2>&1)"
B="$EN/brief.skeleton.json"
j() { python3 -c "import json;b=json.load(open('$B'));print($1)"; }

t "파일이 생긴다"        "$([ -f "$B" ] && echo ok)"                  "^ok$"
t "언어가 en"           "$(j "b['lang']")"                           "^en$"
t "컷 수가 같다"         "$(j "len(b['cuts'])")"                      "^2$"
t "줄마다 초 예산"       "$(j "b['cuts'][0]['lines'][1]['sec_budget']")" "^2\.87$"
t "voSec 없으면 균등분할" "$(j "b['cuts'][1]['lines'][0]['sec_budget']")" "^3\.0$"
t "장면 그림 경로"       "$(j "b['cuts'][0]['scene_png']")"            "scenes/cut0.png"
# 🔴 클립 5초 상한 — 이걸 브리프가 안 들면 작가가 5초 넘는 줄을 쓴다 (설계 §2-3)
t "장면 컷에 5초 상한"    "$(j "b['cuts'][0]['clip_sec_max']")"         "^5\.0$"
t "연구 카드엔 클립 상한 없음" "$(j "b['cuts'][1].get('clip_sec_max')")" "^None$"
# 🔴 브리프에 한국어가 한 글자라도 들어가면 Pass B 가 오염된다
t "한국어가 한 글자도 없다" "$(grep -c '[가-힣]' "$B")"                 "^0$"
t "brief 없는 폴더는 거절" "$(python3 scripts/en-brief.py "$TMP/없음" 2>&1)" "storyboard.json 없음"

[ "$FAIL" -eq 0 ] && echo "✅ en-brief" || echo "❌ en-brief"
exit "$FAIL"
```

- [ ] **Step 2: 실패 확인** — `chmod +x scripts/en-brief.test.sh && ./scripts/run-tests.sh en-brief` · 기대: 전 항목 ✗.

- [ ] **Step 3: 구현** — `sec_budget` 은 `voSec[i]` 가 있으면 그 값, 없으면 `sec / len(vo)`. `clip_sec_max` 는 `kind == "scene"` 일 때만 `5.0`. `width_max` 는 `_locale_en.CAP_WIDTH_MAX` (T6 전까지 `null`).

- [ ] **Step 4: 통과 확인** — `./scripts/run-tests.sh en-brief` · 기대 `✅ en-brief` (11개 ✓).

- [ ] **Step 5: 커밋**

```bash
git add scripts/en-brief.py scripts/en-brief.test.sh
git commit -m "브리프에 한국어를 한 글자도 안 넣는다 — en-brief.py"
```

---

### Task 5: 조판 — 공유 템플릿을 **안 건드리고** 영문 CSS 를 얹는다

**Files:**
- Create: `brand/reel-frame-en.css`
- Modify: `scripts/render-reel-frames.sh:208` (뷰 복사 직후) · `:241` (CSSH 지문)
- Test: `scripts/render-reel-frames.en.test.sh`
- 🔴 **건드리지 않음**: `brand/reel-frame.css` · `brand/templates/reel-frame.html` (다른 세션 작업 중)

**왜 이렇게 되나:** `render-reel-frames.sh:208` 이 템플릿을 `brand/$RUN/_rfview.html` 로 **복사**한다. 그 복사본만 고치면 원본 템플릿은 그대로다. 충돌 0.

**Interfaces:**
- Consumes: `_locale.resolve` (Task 1)
- Produces: 렌더 뷰의 `<html lang="en">` + `<link rel="stylesheet" href="../reel-frame-en.css">`

- [ ] **Step 1: 실패하는 테스트를 쓴다**

`scripts/render-reel-frames.en.test.sh`:

```bash
#!/usr/bin/env bash
# 🔴 Chrome 을 띄우지 않는다 — 뷰 조립까지만 본다 (렌더 전수는 느리다).
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
t() { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi; }

echo "▶ 영문 뷰 조립"
mk() { python3 - "$TMP/$1.json" "$2" <<'PY'
import json, sys
json.dump({"meta": ({"lang": sys.argv[2]} if sys.argv[2] != "none" else {}), "cuts": [], "cta": {}},
          open(sys.argv[1], "w", encoding="utf-8"), ensure_ascii=False)
PY
}
view() { cp brand/templates/reel-frame.html "$TMP/v.html"
         python3 scripts/_apply_lang.py "$TMP/v.html" "$TMP/$1.json" >/dev/null 2>&1
         cat "$TMP/v.html"; }

mk en en; mk ko ko; mk plain none
t "영문이면 lang=en"        "$(view en    | head -3)" 'lang="en"'
t "영문이면 en css 를 문다"  "$(view en)"              'reel-frame-en\.css'
t "한국어는 lang=ko 그대로"  "$(view ko    | head -3)" 'lang="ko"'
t "한국어엔 en css 가 없다"  "$(view ko    | grep -c 'reel-frame-en')" "^0$"
t "lang 없으면 한국어 취급"  "$(view plain | head -3)" 'lang="ko"'

# 🔴 지문에 새 CSS 가 들어가야 한다 — 안 들어가면 «영문 CSS 를 고쳐도 캐시가 옛 프레임을 준다»
t "CSSH 지문이 en css 를 본다" "$(grep -A1 '^CSSH=' scripts/render-reel-frames.sh)" "reel-frame-en\.css"
# 🔴 공유 파일은 이 태스크가 만지지 않는다 (CLAUDE.md §2)
t "공유 템플릿을 안 만졌다"  "$(git diff --name-only HEAD -- brand/templates/reel-frame.html brand/reel-frame.css | wc -l | tr -d ' ')" "^0$"

t "영문 CSS 가 keep-all 을 푼다" "$(grep -c 'word-break: *normal' brand/reel-frame-en.css)" "^[1-9]"
t "영문 CSS 가 Quicksand 를 쓴다" "$(grep -c 'Quicksand' brand/reel-frame-en.css)"          "^[1-9]"

[ "$FAIL" -eq 0 ] && echo "✅ 영문 뷰" || echo "❌ 영문 뷰"
exit "$FAIL"
```

- [ ] **Step 2: 실패 확인** — `chmod +x scripts/render-reel-frames.en.test.sh && ./scripts/run-tests.sh render-reel-frames.en` · 기대: `_apply_lang.py` 없음으로 ✗.

- [ ] **Step 3: 구현**

`scripts/_apply_lang.py` (신규 · 뷰 복사본을 제자리에서 고친다):

```python
#!/usr/bin/env python3
"""렌더 뷰 사본의 언어를 대본에 맞춘다.

🔴 **공유 템플릿을 안 고친다.** render-reel-frames.sh 가 템플릿을 brand/$RUN/_rfview.html
   로 복사하므로, 그 사본만 고치면 원본은 그대로다 (CLAUDE.md §2 — 다른 세션이
   템플릿을 만지고 있다).
"""
import json, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _locale_loader as _locale                           # noqa: E402

view, sb_path = sys.argv[1], sys.argv[2]
lang = _locale.resolve(json.load(open(sb_path, encoding="utf-8")).get("meta"))
if lang == "ko":
    sys.exit(0)                                            # 회귀 0 — 한국어는 손대지 않는다
html = open(view, encoding="utf-8").read()
assert '<html lang="ko">' in html, "템플릿의 lang 앵커를 못 찾았다"
html = html.replace('<html lang="ko">', f'<html lang="{lang}">', 1)
link = f'<link rel="stylesheet" href="../reel-frame-{lang}.css">'
anchor = '<link rel="stylesheet" href="../reel-frame.css">'
assert anchor in html, "reel-frame.css 링크 앵커를 못 찾았다"
html = html.replace(anchor, anchor + "\n" + link, 1)       # 뒤에 얹어 덮어쓰게 한다
open(view, "w", encoding="utf-8").write(html)
print(f"✓ 뷰 언어 {lang}")
```

`scripts/render-reel-frames.sh:209` 뒤에 한 줄:

```bash
python3 scripts/_apply_lang.py "brand/$RUN/_rfview.html" "brand/$RUN/_sb.json"
```

`scripts/render-reel-frames.sh:241` 의 `cat` 목록에 `brand/reel-frame-en.css` 를 추가.

`brand/reel-frame-en.css` — 덧대는 규칙만:

```css
/* 영문 릴스 프레임 — reel-frame.css 뒤에 얹힌다. 한국어 규칙은 손대지 않는다.
   🔴 `word-break: keep-all` 은 영어에서 **틀린 규칙**이다 — 한글은 낱말 중간을 안 끊는
      규칙이지만 영어는 단어 «사이»에서 끊어야 한다. 안 풀면 긴 문장이 한 줄로 넘친다.
   🔴 서체는 Quicksand — brand/tokens.css 에 이미 있는 브랜드 라틴이다. 새 폰트를
      들이면 두 계정이 같은 브랜드로 안 읽힌다. */
html[lang="en"] .cap, html[lang="en"] .ttl, html[lang="en"] .blk .ln,
html[lang="en"] .frame.k .q, html[lang="en"] .lst li {
  font-family: "Quicksand", ui-sans-serif, system-ui, sans-serif;
  word-break: normal;
  overflow-wrap: break-word;
  hyphens: none;
  letter-spacing: 0;
}
/* 글자 크기는 T6 캘리브레이션이 실측으로 채운다 — 여기 추측값을 넣지 않는다. */
```

- [ ] **Step 4: 통과 확인** — `./scripts/run-tests.sh render-reel-frames.en` · 기대 `✅ 영문 뷰` (9개 ✓). 이어서 한국어 회귀: `./scripts/run-tests.sh render-reel-frames` (기존 테스트가 있으면) + `./scripts/check-storyboard-regress.sh --compare .superpowers/sdd/2026-08-29-en-localization/cs-baseline.txt`.

- [ ] **Step 5: 커밋**

```bash
git add brand/reel-frame-en.css scripts/_apply_lang.py \
        scripts/render-reel-frames.sh scripts/render-reel-frames.en.test.sh
git commit -m "영문 조판은 뷰 사본에만 얹는다 — 공유 템플릿 무충돌"
```

---

### Task 6: 자막 폭 캘리브레이션 — 🔴 실측

**Files:**
- Create: `scripts/calibrate-en-width.sh`
- Modify: `scripts/_locale_en.py` (`CAP_W_LATIN` · `CAP_W_SPACE` · `CAP_WIDTH_MAX`)
- Modify: `brand/reel-frame-en.css` (글자 크기)

**Interfaces:**
- Consumes: Task 5 의 영문 뷰 조립
- Produces: `_locale_en.CAP_WIDTH_MAX: float` (더 이상 `None` 이 아니다)

**왜 실측인가:** `CAP_WIDTH_MAX=27.0` 은 **Gowun Dodum/Jua 의 라틴 비율**(`CAP_W_LATIN=0.55`) 기준 픽셀 실측이다. 서체가 Quicksand 로 바뀌면 무효다. 추측하면 절대룰 7 위반이고, 넘치는 자막은 픽셀 게이트가 잡기 전에 이미 나간다.

🔴 **잴 것이 넷이다.** T2 리뷰가 찾았다 — `CAP_WIDTH_MAX` 만 «`None` 이면 큰 소리로 실패»
대접을 받았고, 같은 성격의 한국어 픽셀 실측 셋이 공유 코드에 그냥 박혀 있었다:
`LABEL_WIDTH_MAX`(항목 호명 라벨) · `BADGE_WIDTH_MAX`(리스트 판 배지) ·
`CAP_WIDTH_OLD`(목소리 없는 편의 옛 상한). T2 가 셋도 표에 올리고 en 은 `None` 으로 뒀다.
**하나만 채우면 나머지에서 죽고, «그럴듯한 값»으로 채우면 조용히 틀린다.**

- [ ] **Step 1: 계단 대본을 만든다**

`scripts/calibrate-en-width.sh` — 영어 자막을 **한 글자씩 늘려가며** 컷 24개짜리 대본을 만들고 (`meta.lang="en"`, `voiced:false`) `render-reel-frames.sh` 로 한 번 렌더한다.

문장 계단: `"She is not being difficult."` 부터 시작해 단어를 붙여 24단계. 각 컷의 실제 글자 폭을 `_locale_en.cap_width` 로 같이 기록한다.

- [ ] **Step 2: 렌더하고 «두 줄이 되는 지점»을 픽셀로 찾는다**

```bash
./scripts/calibrate-en-width.sh /tmp/en-cal
python3 scripts/check-render.py --reel /tmp/en-cal
```

각 프레임에서 자막 블록의 높이를 재어, **한 줄 → 두 줄로 넘어가는 첫 단계**를 찾는다. 그 직전 단계의 폭이 상한이다.

- [ ] **Step 3: 값을 표에 적는다**

`scripts/_locale_en.py`:

```python
# 🔴 2026-08-29 실측 (계획 T6). Quicksand 600 · 1080px 폭 · 계단 대본 24단계.
#    «한 줄 → 두 줄» 전이 직전 단계의 폭이다. 서체나 글자 크기를 바꾸면 다시 잰다.
CAP_W_SPACE, CAP_W_LATIN = <실측>, <실측>
CAP_WIDTH_MAX = <실측>
LABEL_WIDTH_MAX = <실측>      # 항목 호명 라벨
BADGE_WIDTH_MAX = <실측>      # 리스트 판 배지
CAP_WIDTH_OLD = <실측>        # 목소리 없는 편의 옛 상한
```

🔴 `<실측>` 자리에 **잰 숫자를 쓴다.** 안 재고 넘어가면 T7 이후가 전부 조용히 틀린다.

- [ ] **Step 4: 확인**

```bash
./scripts/run-tests.sh _locale
```

`"en 폭 상한은 아직 None"` 항목을 실측값 검사로 **바꾼다** (`^[0-9]+\.[0-9]$`). 통과해야 한다.

- [ ] **Step 5: 커밋**

```bash
git add scripts/calibrate-en-width.sh scripts/_locale_en.py \
        brand/reel-frame-en.css scripts/_locale.test.sh
git commit -m "영문 자막 폭은 재서 넣는다 — Quicksand 계단 실측"
```

---

### Task 7: Buffer 언어 가드 — 🔴 조용히 틀릴 자리를 막는다

**Files:**
- Modify: `scripts/publish-buffer.sh:30` (인자) · `:64-66` (채널 결정) · `:168-184` (자동조회)
- Test: `scripts/publish-buffer.lang.test.sh`

**Interfaces:**
- Consumes: `_locale.resolve` (Task 1) · `source.json` (Task 3)
- Produces: `.env` 의 `BUFFER_CHANNEL_ID_EN` · 폴더↔`meta.lang` 이중 대조 가드 (🔴 CLI 플래그는 **안 만든다** — 언어의 단일 진실은 `meta.lang` 이고, 손잡이를 열면 사람이 어긋남을 만들 수 있게 된다. 그 어긋남을 막는 게 이 태스크다)

**막는 사고:** `publish-buffer.sh:176` 이 채널 자동조회에서 **첫 인스타그램 채널**을 집는다. 계정이 둘이 되면 영문 편이 한국 계정 큐에 꽂히고 **에러가 안 난다.**

- [ ] **Step 1: 실패하는 테스트를 쓴다**

`scripts/publish-buffer.lang.test.sh` (전부 `--dry-run` · 네트워크 없음):

```bash
#!/usr/bin/env bash
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
t() { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi; }

mkdir -p "$TMP/output/en/편" "$TMP/output/drafts/편"
mkc() { python3 - "$1" "$2" <<'PY'
import json, sys
json.dump({"meta": {"lang": sys.argv[2]}, "cuts": [], "cta": {}},
          open(sys.argv[1] + "/storyboard.json", "w", encoding="utf-8"), ensure_ascii=False)
PY
  printf 'caption' > "$1/caption.txt"; : > "$1/reel.mp4"; }
mkc "$TMP/output/en/편" en
mkc "$TMP/output/drafts/편" ko

run() { LT_IGNORE_ENV_FILE=1 "$@" 2>&1; }
echo "▶ publish-buffer 언어 가드"

t "영문 폴더인데 EN 채널이 없으면 거절" \
  "$(run ./scripts/publish-buffer.sh "$TMP/output/en/편" --dry-run)" "BUFFER_CHANNEL_ID_EN"
t "영문 폴더 + EN 채널이면 그 채널을 쓴다" \
  "$(BUFFER_CHANNEL_ID_EN=ch_en run ./scripts/publish-buffer.sh "$TMP/output/en/편" --dry-run)" "ch_en"
# 🔴 폴더와 meta.lang 이 어긋나면 «영문 폴더에 든 한국어 대본»이다 — 둘 중 하나만 보면 못 잡는다
mkc "$TMP/output/en/편" ko
t "폴더는 en 인데 대본이 ko 면 거절" \
  "$(BUFFER_CHANNEL_ID_EN=ch_en run ./scripts/publish-buffer.sh "$TMP/output/en/편" --dry-run)" "언어가 어긋"
mkc "$TMP/output/drafts/편" en
t "폴더는 ko 인데 대본이 en 이면 거절" \
  "$(BUFFER_CHANNEL_ID=ch_ko run ./scripts/publish-buffer.sh "$TMP/output/drafts/편" --dry-run)" "언어가 어긋"
# 🔴 한국어 경로는 회귀 0 — 지금 동작 그대로다
mkc "$TMP/output/drafts/편" ko
t "한국어 폴더는 지금 그대로 돈다" \
  "$(BUFFER_CHANNEL_ID=ch_ko run ./scripts/publish-buffer.sh "$TMP/output/drafts/편" --dry-run)" "ch_ko"
t "dry-run 이 언어를 찍는다" \
  "$(BUFFER_CHANNEL_ID=ch_ko run ./scripts/publish-buffer.sh "$TMP/output/drafts/편" --dry-run)" "언어 ko"

[ "$FAIL" -eq 0 ] && echo "✅ buffer 언어 가드" || echo "❌ buffer 언어 가드"
exit "$FAIL"
```

- [ ] **Step 2: 실패 확인** — `chmod +x scripts/publish-buffer.lang.test.sh && ./scripts/run-tests.sh publish-buffer.lang`.

- [ ] **Step 3: 구현**

`publish-buffer.sh` 에서, `DIR` 확정 직후:

```bash
# 🔴 언어는 폴더와 대본이 **둘 다** 말해야 한다. 하나만 보면 «영문 폴더에 든 한국어
#    대본»을 못 잡는다. 그리고 못 잡으면 영문 편이 한국 계정 큐에 꽂히고 에러가 안 난다.
SB_LANG="$(python3 -c "
import json,os,sys; sys.path.insert(0,'$ROOT/scripts'); import _locale_loader as _locale
p=os.path.join('$DIR','storyboard.json')
print(_locale.resolve(json.load(open(p,encoding='utf-8')).get('meta')) if os.path.exists(p) else 'ko')")"
case "$DIR" in */output/en/*|output/en/*) DIR_LANG=en ;; *) DIR_LANG=ko ;; esac
if [ "$SB_LANG" != "$DIR_LANG" ]; then
  echo "❌ 언어가 어긋납니다 — 폴더=$DIR_LANG · 대본 meta.lang=$SB_LANG"
  echo "   둘이 같아야 합니다. 대본을 고치거나 폴더를 옮기세요."
  exit 1
fi
LANG_CODE="${LANG_OVERRIDE:-$SB_LANG}"
# 🔴 `source.json` 을 읽어 «어느 편의 영문판인가»를 사람이 보는 자리에 찍는다.
#    T8 의 CONTRACTS 가 이 스크립트를 source.json 의 «읽는 쪽»으로 선언한다 — 실제로
#    안 읽으면 그 계약이 거짓이 되고 check-harness 가 «죽은 산출물»로 잡는다.
if [ -f "$DIR/source.json" ]; then
  echo "  · 원본 $(python3 -c "import json;print(json.load(open('$DIR/source.json'))['ko_folder'])")"
fi
if [ "$LANG_CODE" = "en" ]; then
  CHANNEL_ID="${CHANNEL_ID:-${BUFFER_CHANNEL_ID_EN:-}}"
  if [ -z "$CHANNEL_ID" ]; then
    echo "❌ 영문 편인데 BUFFER_CHANNEL_ID_EN 이 없습니다."
    echo "   🔴 자동조회로 폴백하지 않습니다 — 자동조회는 «첫 인스타 채널»을 집어서"
    echo "      영문 편이 한국 계정 큐에 꽂히고 **에러가 안 납니다.**"
    echo "   → .env 에 BUFFER_CHANNEL_ID_EN 을 넣거나 --channel 로 주세요."
    exit 1
  fi
fi
```

자동조회 블록(`:168`)의 조건을 `[ "$LANG_CODE" = "ko" ]` 로 좁힌다. dry-run 출력에 `언어 $LANG_CODE · 채널 $CHANNEL_ID` 를 찍는다.

- [ ] **Step 4: 통과 확인** — `./scripts/run-tests.sh publish-buffer` (기존 `publish-buffer.test.sh` 도 같이 돌아 회귀 0 을 본다).

- [ ] **Step 5: 커밋**

```bash
git add scripts/publish-buffer.sh scripts/publish-buffer.lang.test.sh
git commit -m "«첫 인스타 채널» 폴백은 영문에서 사고다 — Buffer 언어 가드"
```

---

### Task 8: 캡션·SRT 로케일 + 파일 계약 등록

**Files:**
- Modify: `scripts/check-comment.py` · `scripts/make-caption.py` · `scripts/make-srt.py` (`--lang`)
- Modify: `scripts/_locale_ko.py` · `scripts/_locale_en.py` (캡션 표)
- Modify: `scripts/check-harness.py` (`CONTRACTS` 3줄 추가)
- Test: `scripts/_locale.test.sh` (항목 추가)

**Interfaces:**
- Consumes: Task 1·2 의 로케일
- Produces — 두 로케일이 같이 드는 이름 추가:
  - `EMOJI_RANGE_MIN: int` · `EMOJI_RANGE_MAX: int` — 고백부 이모지 개수
  - `READER_ADDRESS: tuple[str, ...]` — A3 독자 호명 형태
  - `ASK_SPLIT: tuple[str, ...]` — B5 «보기» 구분자
  - `HASHTAGS_ALLOWED: bool` — 둘 다 `False` (스펙 §8)

- [ ] **Step 1: 테스트 항목을 추가한다**

`scripts/_locale.test.sh` 끝에:

```bash
echo "▶ 캡션 로케일"
t "ko 이모지 범위 2~4"     "$(py 'l=_locale.load("ko");print(l.EMOJI_RANGE_MIN, l.EMOJI_RANGE_MAX)')" "^2 4$"
t "en 이모지 범위 2~4"     "$(py 'l=_locale.load("en");print(l.EMOJI_RANGE_MIN, l.EMOJI_RANGE_MAX)')" "^2 4$"
t "ko 해시태그 금지"       "$(py 'print(_locale.load("ko").HASHTAGS_ALLOWED)')" "^False$"
t "en 해시태그도 금지"     "$(py 'print(_locale.load("en").HASHTAGS_ALLOWED)')" "^False$"
t "en 독자 호명이 있다"    "$(py 'print(len(_locale.load("en").READER_ADDRESS) > 0)')" "^True$"

echo "▶ 파일 계약"
t "source.json 이 표에 있다"        "$(grep -c 'source.json' scripts/check-harness.py)"        "^[1-9]"
```

- [ ] **Step 2: 실패 확인** — `./scripts/run-tests.sh _locale` · 기대: 8개 새 항목 ✗.

- [ ] **Step 3: 구현**

로케일에 위 이름을 넣는다. ko 값은 `check-comment.py` 에서 **복사**한다 (다시 정하지 않는다). en 값:

```python
EMOJI_RANGE_MIN, EMOJI_RANGE_MAX = 2, 4
READER_ADDRESS = ("do you", "have you", "does your", "how do you", "what do you")
ASK_SPLIT = (", or ", "? Or ", " or do you ")
HASHTAGS_ALLOWED = False        # 🔴 한국 규칙을 물려받는다. 뒤집으려면 실측 근거로 ADR (스펙 §8)
```

세 스크립트에 `--lang` 을 붙이고 기본값은 `meta.lang` (`check-comment.py` 는 같은 폴더의 `storyboard.json` 을 본다).

`check-harness.py` `CONTRACTS` 에 3줄:

```python
    {"art": "source.json", "writers": ["derive-en.sh"],
     "readers": ["publish-buffer.sh"],
     "why": "영문판이 어느 한국어 편에서 나왔나. 쓰는 쪽이 사라지면 영문 편의 출처를 "
            "잃고, 원본이 바뀌었는지도 못 본다."},
```

🔴 **`brief.skeleton.json`·`brief.en.md` 는 여기서 등록하지 않는다 — T10 으로 미룬다.**
`check_file_contracts` 는 `writers`/`readers` 이름을 `scripts/<이름>` **파일**로 찾는다
(`check-harness.py:177`·`:180`). 그 둘의 상대는 스크립트가 아니라 **에이전트**(`en-brief`·
`en-writer`)라, 지금 적으면 Phase 1 의 `check-harness.py` 가 「읽는 스크립트가 없어졌다」로
**하드 실패**한다. 계약의 취지는 에이전트에도 그대로 적용되므로 표에서 빼는 게 아니라
**에이전트가 생기는 T10 에서** `.claude/agents/<이름>.md` 도 찾도록 확장하며 같이 등록한다.

- [ ] **Step 4: 통과 확인**

```bash
./scripts/run-tests.sh _locale
python3 scripts/check-harness.py
./scripts/check-storyboard-regress.sh --compare .superpowers/sdd/2026-08-29-en-localization/cs-baseline.txt
```

- [ ] **Step 5: 커밋**

```bash
git add scripts/_locale_ko.py scripts/_locale_en.py scripts/check-comment.py \
        scripts/make-caption.py scripts/make-srt.py scripts/check-harness.py \
        scripts/_locale.test.sh
git commit -m "캡션 문법도 표로 가른다 + 새 중간 산출물 3종을 계약에 올린다"
```

---

### Task 8-끝: Phase 1 전수 확인 + PR

- [ ] **Step 1: 전수 테스트**

```bash
./scripts/run-tests.sh
```

기대: 전 항목 통과. **«0건 통과»가 나오면 실패다.**

- [ ] **Step 2: 한국어 회귀 0 을 다시 증명한다**

```bash
./scripts/check-storyboard-regress.sh --compare .superpowers/sdd/2026-08-29-en-localization/cs-baseline.txt
python3 scripts/check-harness.py
```

- [ ] **Step 3: PR**

```bash
./scripts/branch-finish.sh
```

🔴 로컬 커밋은 끝이 아니다 (절대룰 8).

---

# Phase 2 — 작문·파일럿

> ✅ U2·U3·U4 모두 2026-08-31 확정. **Phase 2 를 막는 사용자 결정은 없다.** U1(핸들·링크)만 남았고 그건 파일럿을 안 막는다(서명 한 줄이 자리표시자로 남는다).

### Task 8-b: 🔴 영문 자막 크기 — 게이트 상수를 언어별로 가른다 (T6 실측이 드러낸 것)

**Files:**
- Modify: `scripts/check-render.py` (`CAP_H1` · `CAP_BOTTOM`)
- Modify: `brand/reel-frame-en.css` (`.cap` 글자 크기)
- Create: `docs/decisions/XXXX-en-caption-size.md` (번호는 `git log --all` 로 센다)
- Re-run: `scripts/calibrate-en-width.sh` → `scripts/_locale_en.py` 세 상수 갱신

**왜 생겼나 (T6 실측 · 2026-08-31):** 폭을 재고 나니 **현재 크기(7.4cqw)에서 영문 한 줄
예산이 ≈20자**다. 계획이 예시로 쓴 `"She is not being difficult."`(27자)조차 한 줄에 안 들어간다.
그리고 더 중요한 것 — **영문 프레임은 지금 이미 픽셀 게이트에서 경고를 낸다**: 자막 상자가
111px 인데 `CAP_H1` 규격은 91±12 다. 원인은 `check-render.py` 에 **언어 구분이 한 줄도 없다는
것**이다(`grep -c lang` = 0. 유일한 갈래는 프레임 종류별 `rcard_frames` 뿐).

🔴 **처음엔 「크기를 못 내린다」로 적었는데 거꾸로였다.** 상자 높이는 `F×1.25 + 12.42px` 이고
(`.ci` 패딩·그림자는 cqw 라 폰트와 무관) 6.0cqw 면 93.4px 로 **규격 안에 들어온다.**
`CAP_BOTTOM` 도 1557.7 로 안쪽이고, 두 줄은 여전히 `CAP_H_MAX`=145 가 막고, 예시 문장이
723.8px 로 **들어간다.** 줄이는 건 규격에서 멀어지는 게 아니라 가까워지는 방향이다.

**순서 (이 순서를 지켜야 한다):**
- [ ] ① `check-render.py` 의 `CAP_H1`·`CAP_BOTTOM` 을 언어별로 가른다. 🔴 `CAP_H_MAX`=145 는
      **공유로 둔다** — 두 줄 자막은 언어와 무관하게 계속 막아야 한다. (영문이 오늘 경고를 내고
      `CAP_BOTTOM` 여유가 2px 뿐이라 크기를 안 바꿔도 어차피 필요한 일이다.)
- [ ] ② 영문 `.cap` 글자 크기를 **ADR 로** 정한다 (≈6.0cqw 가 실측이 가리키는 값).
      브랜드 표면이라 되돌리기가 비싸므로 결정으로 남긴다.
- [ ] ③ `./scripts/calibrate-en-width.sh` 를 **다시 돌려** `CAP_WIDTH_MAX`·`LABEL_WIDTH_MAX`·
      `BADGE_WIDTH_MAX` 를 새로 채운다. 크기를 바꾸면 옛 값은 무효다 — 스크립트가 이미 그 계약을 적어 뒀다.
- [ ] ④ `./scripts/run-tests.sh _locale` · `render-reel-frames.en` · 회귀 `--compare` 로 ko 회귀 0 확인

---

### Task 9: `docs/EN-VOICE.md` — 영문 어투의 유일한 권위

**Files:**
- Create: `docs/EN-VOICE.md`
- Modify: `CLAUDE.md` (지식 배선 표에 한 줄)

**Blocked on:** 없음 (U3 는 2026-08-31 확정 — Millie / Mom / Dad)

- [ ] **Step 1: 문서를 쓴다** — 스펙 §5-1 의 축을 본문으로 펴고, 각 규칙마다 **통과 예 / 반려 예**를 한 쌍씩 붙인다. 기계 강제분은 `_locale_en.py` 의 `style_violations` 를 가리킨다(중복 정의 금지 — 문서가 값을 또 적으면 갈린다).
- [ ] **Step 2: 기계와 문서가 안 갈렸는지 본다**

```bash
python3 -c "
import sys; sys.path.insert(0,'scripts'); import _locale_loader as _locale
en = _locale.load('en')
doc = open('docs/EN-VOICE.md', encoding='utf-8').read()
missing = [p for p in en._forbidden_openers + en._forbidden_phrases if p not in doc]
print('❌ 문서에 없는 규칙:', missing) if missing else print('✓ 문서와 기계가 같다')"
```

- [ ] **Step 3: `CLAUDE.md` 지식 배선 표에 한 줄** — 「영문 어투 규격 | `docs/EN-VOICE.md` | 영문 대본·캡션을 쓸 때마다」
- [ ] **Step 4: 커밋**

```bash
git add docs/EN-VOICE.md CLAUDE.md
git commit -m "해요체의 빈자리를 문서로 메운다 — EN-VOICE"
```

---

### Task 10: 에이전트 3종 — 직역을 «못 하게» 만든다

**Files:**
- Create: `.claude/agents/en-brief.md` · `.claude/agents/en-writer.md` · `.claude/agents/en-referee.md`

**Blocked on:** 없음 (U2·U3 모두 2026-08-31 확정)

**Interfaces:**
- `en-brief`: 입력 = 한국어 `storyboard.json` + `brief.skeleton.json` → 출력 = `brief.en.md`
- `en-writer`: 입력 = `brief.en.md` + `scenes/*.png` + `docs/EN-VOICE.md` → 출력 = 영문 `storyboard.json`. **한국어 원본 접근 금지**
- `en-referee`: 입력 = 영문 `storyboard.json` 만 → 출력 = 이진 판정 + 인용

- [ ] **Step 1: `en-brief` 를 쓴다** — 규율: 컷마다 «이 줄이 **하는 일**»만 영어로 적는다(`hook declaration` / `item call` / `reversal` / `landing`). **문장을 옮기지 않는다.** 전제가 미국 부모에게 안 서면(한글 떼기·유치원 적응·한국 나이) **멈추고 보고한다.**
- [ ] **Step 1-b: `en-writer` 가 `emotion` 을 채운다는 걸 못 박는다** — T3 이 스켈레톤에서
  `emotion` 을 뺐다(원본 값이 한국어라 샜고, 영문판은 박자를 다시 정해야 한다). Pass B 는
  컷마다 `emotion` 을 **`brand/acting-map.json` 의 열거값에서 골라** 넣는다. 안 넣으면
  음성·연기 기계가 기본값으로 떨어지고 그건 조용히 밋밋해진다.

- [ ] **Step 2: `en-writer` 를 쓴다** — 🔴 **금지 목록에 한국어 원본 경로를 명시**한다: `output/drafts/**`, `_storyboard.pre-rewrite.json`, `texts.edit.txt`. 슬롯 예산(줄 수·초·5초 상한·폭)을 지킨다. 다 쓴 뒤 `humanizer` 스킬로 자기 원고를 한 번 돌린다(Pass C).
- [ ] **Step 3: `en-referee` 를 쓴다** — 스펙 §4 의 4문. 인용 없는 실패는 무효, 리라이트 금지. 🔴 **역번역 대조를 쓰지 말라고 명시**한다 — 직역일수록 잘 맞아서 신호가 뒤집힌다.
- [ ] **Step 4: 격리가 실제로 걸리는지 본다** — `en-writer` 를 픽스처로 한 번 돌리고, 그 세션의 도구 호출 로그에 `output/drafts/` 읽기가 **0건**인지 확인한다.
- [ ] **Step 5: 브리프 두 파일을 계약에 올린다** (T8 에서 미뤄 온 것)

`scripts/check-harness.py` 의 `check_file_contracts` 가 이름을 **스크립트 또는 에이전트**로
찾게 넓힌다 (지금은 `os.path.join(root, "scripts", name)` 하나만 본다):

```python
def _actor_path(root, name):
    """쓰는/읽는 쪽은 스크립트일 수도, 에이전트일 수도 있다.

    🔴 계약의 취지(쓰는 쪽이 사라지면 읽는 쪽이 조용히 깨진다)는 에이전트에도 그대로
       적용된다 — brief.en.md 를 쓰는 쪽이 사라지면 en-writer 가 한국어 원본을 보게 되고,
       보면 직역이 된다. 그런데 옛 판은 scripts/ 아래 파일만 찾아서 에이전트 이름을 적으면
       «없어졌다»로 하드 실패했다."""
    for p in (os.path.join(root, "scripts", name),
              os.path.join(root, ".claude", "agents", f"{name}.md")):
        if os.path.exists(p):
            return p
    return None
```

`CONTRACTS` 에 두 줄 추가:

```python
    {"art": "brief.skeleton.json", "writers": ["en-brief.py"],
     "readers": ["en-brief"],
     "why": "영문 작가에게 주는 «슬롯 예산». 여기가 클립 5초 상한을 들고 있어서, "
            "빠지면 작가가 5초 넘는 줄을 쓰고 합성에서야 드러난다."},
    {"art": "brief.en.md", "writers": ["en-brief"], "readers": ["en-writer"],
     "why": "한국어를 읽는 마지막 산출물. 이게 없으면 en-writer 가 한국어 원본을 "
            "보게 되고, 보면 직역이 된다 (설계 §4)."},
```

확인: `python3 scripts/check-harness.py` 가 통과해야 한다.

- [ ] **Step 6: 커밋**

```bash
git add .claude/agents/en-brief.md .claude/agents/en-writer.md .claude/agents/en-referee.md \
        scripts/check-harness.py
git commit -m "작가와 심판이 한국어를 아예 안 본다 — 영문 3패스 에이전트"
```

---

### Task 11: `acting-map.en.json` + 음성 배선

**Files:**
- Create: `brand/acting-map.en.json`
- Modify: `scripts/gen-voice-onetake.py:73` (`SPEED`) · 페르소나 로드부

**Blocked on:** 없음 (U4 는 2026-08-31 확정 — child=Leda · parent=Vindemiatrix · teacher=Erinome)

- [ ] **Step 1: 청음 후보를 굽는다** — 같은 문장 하나를 Gemini TTS 영어 보이스 여러 개로 굽고 사용자에게 **파일로 보낸다**(승인 게이트는 말로 설명하면 성립하지 않는다).
- [ ] **Step 2: 확정된 보이스로 `brand/acting-map.en.json` 을 쓴다** — `personas` 를 **영어로** 쓴다. 🔴 한국어 스타일 프롬프트를 영어 TTS 에 주면 톤이 안 붙는다.
- [ ] **Step 3: `gen-voice-onetake.py` 가 `meta.lang` 으로 맵을 고르게 한다**

```python
_map = "acting-map.en.json" if lang == "en" else "acting-map.json"
```

- [ ] **Step 4: 한국어 회귀 0 확인** — `./scripts/run-tests.sh gen-voice` (있으면) + 한국어 편 한 줄을 굽고 mp3 길이가 이전과 같은지 본다.
- [ ] **Step 5: 커밋**

```bash
git add brand/acting-map.en.json scripts/gen-voice-onetake.py
git commit -m "영어 TTS 에 한국어 지시를 주지 않는다 — acting-map.en"
```

---

### Task 12: 음성 회귀 캘리브레이션 — 🔴 실측

**Files:**
- Modify: `scripts/_locale_en.py` (`VOICE_SPEED` · `SPEECH_CAL`)

**왜 실측인가:** `check-storyboard.py:118-128` 이 못 박아 뒀다 — 「**비율 환산은 틀렸다.** 쓰는 속도에서 **직접 잰 값**만 쓴다」. 2026-08-23 에 환산을 믿었다가 예측 25.3초 vs 실측 31.7초였다.

- [ ] **Step 1: 파일럿 편의 영어 음성을 굽는다** (Task 13 Step 4 와 같은 실행 — 여기서 mp3 를 얻는다)
- [ ] **Step 2: 회귀를 잰다**

```bash
python3 - <<'PY'
import glob, json, subprocess, sys
rows = []
sb = json.load(open("output/en/<슬러그>/storyboard.json", encoding="utf-8"))
sys.path.insert(0, "scripts"); import _locale_loader as _locale
LC = _locale.load("en")
for n, cut in enumerate(sb["cuts"]):
    for i, line in enumerate(cut.get("vo") or []):
        f = f"output/en/<슬러그>/voice/v-{cut['n']}-{i}.mp3"
        d = float(subprocess.run(["ffprobe","-v","0","-show_entries","format=duration",
                                  "-of","csv=p=0", f], capture_output=True, text=True).stdout)
        rows.append((sum(LC.CAP_W_LATIN if not c.isspace() else LC.CAP_W_SPACE for c in line), d))
n = len(rows); sx = sum(r[0] for r in rows); sy = sum(r[1] for r in rows)
sxx = sum(r[0]**2 for r in rows); sxy = sum(r[0]*r[1] for r in rows)
a = (n*sxy - sx*sy) / (n*sxx - sx*sx); b = (sy - a*sx) / n
err = [abs(a*x + b - y) for x, y in rows]
print(f"{n}줄 · 기울기 {a:.4f} · 상수항 {b:.4f} · 평균오차 {sum(err)/n:.2f}초 · 최대 {max(err):.2f}초")
PY
```

- [ ] **Step 3: 표에 적는다**

```python
VOICE_SPEED = <확정 속도>
SPEECH_CAL = {
    <속도>: (<기울기>, <상수항>),   # 2026-08-XX · <줄 수>줄 · 평균오차 <값>초
}
```

평균오차가 0.3초를 넘으면 **적지 말고** 줄을 더 모아 다시 잰다.

- [ ] **Step 4: 확인** — `python3 scripts/check-storyboard.py output/en/<슬러그>` 가 「음성 회귀가 비어 있다」로 안 죽고 통과해야 한다.
- [ ] **Step 5: 커밋**

```bash
git add scripts/_locale_en.py
git commit -m "영어 음성 회귀를 첫 편에서 재서 넣는다"
```

---

### Task 13: 파일럿 1편 완주

**Files:** `output/en/<슬러그>/` 일체

**Blocked on:** U1(파일럿을 안 막음) · Task 12 (U2·U3·U4 확정 · Task 6 완료)

**편 선정:** 🔴 **정지 그림 + 켄번즈 편**에서 고른다 (후보: `output/drafts/2026-08-25-잘크는신호`). Kling 클립 편은 한 줄이 5초를 못 넘어서, 첫 편에서 «번역 품질»과 «타이밍 초과» 두 문제를 동시에 만난다.

- [ ] **Step 1: 파생** — `./scripts/derive-en.sh output/drafts/<슬러그>` → `python3 scripts/en-brief.py output/en/<슬러그>`
- [ ] **Step 2: Pass A** — `en-brief` 에이전트 → `brief.en.md`. **사람이 한 번 읽는다**: 한국어 문장이 새어 들어왔는지, 전제가 미국 부모에게 서는지.
- [ ] **Step 3: Pass B+C** — `en-writer` → 영문 `storyboard.json` → `humanizer`
- [ ] **Step 4: 게이트**

```bash
python3 scripts/check-storyboard.py output/en/<슬러그>
```

이어서 `en-referee` 이진 판정. 🔴 심판이 반려하면 **T6·T12 상수를 의심하기 전에 원고를 고친다** — 게이트가 사용자 원고를 반려하면 틀린 건 게이트지만, 여기 원고는 AI 가 썼다.

- [ ] **Step 5: 렌더·음성·합성**

```bash
./scripts/render-reel-frames.sh output/en/<슬러그>
python3 scripts/gen-voice-onetake.py output/en/<슬러그>
python3 scripts/fit-to-voice.py output/en/<슬러그>
./scripts/compose-reel-v2.sh output/en/<슬러그>
python3 scripts/make-srt.py output/en/<슬러그>
python3 scripts/check-render.py --reel output/en/<슬러그>
```

- [ ] **Step 6: 🔴 완성본을 확대·전수로 본다** — 썸네일·표본 검수는 이 레포에서 세 번 결함을 놓쳤다. 프레임을 **전부** 원본 해상도로 본다. 자막 넘침 · 잘린 단어 · Quicksand 가 아닌 글자 · 음성-자막 어긋남을 찾는다.
- [ ] **Step 7: 캡션·첫 댓글**

```bash
python3 scripts/make-caption.py output/en/<슬러그>
python3 scripts/check-comment.py output/en/<슬러그>
```

- [ ] **Step 8: 사용자 승인 게이트** — `reel.mp4` · `cover.png` · `caption.txt` 를 **파일로 보낸다.** 말로 설명하지 않는다.
- [ ] **Step 9: Buffer dry-run 으로 채널을 눈으로 본다**

```bash
./scripts/publish-buffer.sh output/en/<슬러그> --dry-run
```

출력의 `언어 en · 채널 <ID>` 가 **영문 계정 ID 인지 사람이 확인한다.**

- [ ] **Step 10: 승인 후 적재** — `./scripts/publish-buffer.sh output/en/<슬러그>`

---

### Task 14: 마무리

- [ ] **Step 1: 전수 테스트** — `./scripts/run-tests.sh`
- [ ] **Step 2: 하네스 계약** — `python3 scripts/check-harness.py`
- [ ] **Step 3: ADR-0137 을 쓴다** — 스펙 §12 의 셋(폴더 위치 · `--lang` 분기 · Quicksand). 🔴 **번호를 반드시 `git log --all` 로 다시 센다.** branch-start.sh 가 알려준 0137 은 그 뒤 다른 세션이 가져갔다 — 지역 발급 번호는 겹친다(CLAUDE.md §6).
- [ ] **Step 4: `docs/LESSONS.md` 에 배운 것을 적는다** — 특히 실측이 예상과 어긋난 자리(T6 폭 · T12 회귀).
- [ ] **Step 5: PR** — `./scripts/branch-finish.sh`

---

## 자가검토 결과

**스펙 대조** — 전 절이 태스크에 매핑된다:
§1 범위→T3·T10 · §2 재사용→T3 · §3-1 폴더→T3 · §3-2 흐름→T13 · §4 3패스→T10 ·
§5-1 EN-VOICE→T9 · §5-2 `--lang`→T2·T8 · §5-3 `meta.lang`→T1 · §6-1 keep-all→T5 ·
§6-2 Quicksand→T5 · §6-3 폭 실측→T6 · §6-4 충돌 회피→T5 · §7-1 acting-map→T11 ·
§7-2 속도 실측→T12 · §7-3 청음→T11(U4) · §8 캡션→T8 · §9 Buffer→T7 ·
§10-1 CONTRACTS→T8 · §10-2 검증→T13·T14 · §10-3 파일럿 선정→T13 · §11 미결→블로킹 표 ·
§12 ADR→T14.

**이름 일관성** — `resolve` · `load` · `for_storyboard` · `style_violations` · `ordinal_word` ·
`cap_width(text, LC)` · `CAP_WIDTH_MAX` · `SPEECH_CAL` · `LANG_CODE` · `SB_LANG` · `DIR_LANG`
이 태스크를 가로질러 같은 철자로 쓰인다.

**남은 자리표시자** — T6 의 `<실측>`, T12 의 `<기울기>`·`<상수항>`, T13 의 `<슬러그>` 넷은
**의도된 것**이다. 실측 전에 숫자를 적는 것이 절대룰 7 위반이고, 각 자리에 «안 재고
넘어가면 무엇이 조용히 틀리는가»를 같이 적어 뒀다.
