# 원고 게이트 구현 계획

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 카드뉴스 8장을 이어 읽었을 때 이야기가 되는지를 **렌더 전에** 판정하고, 실패하면 렌더로 못 가게 막는다.

**Architecture:** 유닛 셋이다. ①`extract-manuscript.py`가 `slides.json`에서 장 경계·필드 이름·마크업을 벗겨 산문 한 편으로 잇고, ②`manuscript-referee` 에이전트가 **그 산문만** 읽어 3항목을 이진 판정하고, ③`make-cardnews` Phase 3-6이 둘을 이어 실패 시 흐름을 끊는다. 추출기는 판정하지 않고, 심판은 고쳐 쓰지 않는다.

**Tech Stack:** `python3` 표준 라이브러리만 · 셸 실행 기반 테스트(`scripts/*.test.sh`, 테스트 프레임워크 없음) · 에이전트 정의는 `.claude/agents/*.md`

**Spec:** [`docs/superpowers/specs/2026-08-16-manuscript-gate-design.md`](../specs/2026-08-16-manuscript-gate-design.md)

## Global Constraints

- 🔴 **기존 장 단위 게이트를 건드리지 마라.** `check-slides.py` 규칙 1~20 · `humanizer` · `copy-referee` · Phase 3-5 자가채점 A~I 는 이 계획의 범위 밖이다
- 🔴 **심판에게 `slides.json` 경로를 주지 마라.** 산문(`manuscript.txt`)만 준다. 프롬프트로 금지하는 게 아니라 경로를 안 준다
- 🔴 **심판은 리라이트를 내지 않는다.** "어느 문장이, 왜"만 낸다
- 🔴 **인용 없는 실패는 무효다.** 실패마다 산문에서 문장을 그대로 인용해야 한다
- **판정은 항목별 이진.** 점수·부분점수를 만들지 마라. 하나라도 실패면 렌더로 못 간다
- **CTA 텍스트는 산문에 들어가지 않는다** (절대룰 2가 추출 단계에 박힌다)
- **모르는 슬라이드 타입은 조용히 건너뛰지 않고 종료 코드 2로 죽는다**
- 해요체 하나로. 합니다체 금지 — 새로 쓰는 문서·프롬프트·에러 메시지 전부 (절대룰 1)
- `python3` 표준 라이브러리만. 새 의존성 금지
- **커밋할 때 `git add -A`·`git add .` 금지.** 고친 파일만 이름으로 add 하고, 커밋 후 `git status --short | wc -l` 이 **0** 인지 확인한다

---

## 구간과 리뷰어

| 구간 | 태스크 | 검수하는 것 | 리뷰어 |
|---|---|---|---|
| **1. 추출기** | T1 | 구조가 진짜로 벗겨지는가 · 모르는 타입에 죽는가 | `/code-review high` |
| **2. 심판·배선** | T2–T3 | 형제갈등을 실패시키는가 · 흐름이 실제로 끊기는가 | 인수 테스트 + 👤 주은님 |

---

## File Structure

| 파일 | 책임 | 신규/수정 |
|---|---|---|
| `scripts/extract-manuscript.py` | `slides.json` → `manuscript.txt`. **판정 안 함** | 신규 |
| `scripts/extract-manuscript.test.sh` | 추출기 검증 | 신규 |
| `brand/templates/cardnews.html:483` | 스키마 주석의 "타입 5종" → 실제 11종 | 수정 |
| `.claude/agents/manuscript-referee.md` | 편 단위 심판 | 신규 |
| `.claude/skills/make-cardnews/SKILL.md` | Phase 3-6 신설 | 수정 |
| `docs/NEXT.md` | 원고 게이트 완료 반영 | 수정 |

---

# 구간 1 — 추출기

## Task 1: 산문 추출기

**Files:**
- Create: `scripts/extract-manuscript.py`
- Create: `scripts/extract-manuscript.test.sh`
- Modify: `brand/templates/cardnews.html` (483행 스키마 주석)

**Interfaces:**
- Consumes: `output/drafts/{slug}/slides.json`
- Produces: `output/drafts/{slug}/manuscript.txt` · 종료 코드 0(성공)/2(모르는 타입)/1(파일 없음).
  Task 2의 심판이 이 파일만 읽는다

- [ ] **Step 1: 실패하는 테스트를 쓴다**

`scripts/extract-manuscript.test.sh` 를 만든다. `scripts/check-slides.test.sh` 의 관례를 따른다
(`set -uo pipefail` · `cd "$(dirname "$0")/.."` · `mktemp -d` + trap · `t()` 헬퍼):

```bash
#!/usr/bin/env bash
# extract-manuscript.py 동작 검증 (이 저장소엔 테스트 프레임워크가 없다 — 실행 기반 검증)
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

t() { # t <설명> <실제> <기대패턴>
  if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi
}
nt() { # nt <설명> <실제> <없어야 할 패턴>
  if echo "$2" | grep -qE "$3"; then echo "  ✗ $1 — '$3' 가 남아 있어요: '$2'"; FAIL=1; else echo "  ✓ $1"; fi
}

mk() { # mk <이름> — $TMP/<이름> 에 초안을 만든다
  local d="$TMP/$1"; mkdir -p "$d"
  cat > "$d/slides.json" <<'JSON'
[
 {"type":"hook","img":"/a.png","kicker":"4~8세 부모님께","headline":"“정말이야?”를 듣고\n말문이 막히셨죠","punch":"이 말이 전부가 아니에요","sub":"저도 그날은 더 안 물었어요."},
 {"type":"note","bg":"note","kicker":"그런데","title":"사실은\n다른 뜻이에요","text":"==속이려는 게 아니에요.==\n아직 [[모르는]] 거거든요.","proof":"네 살은 사실과 상상을 **같은 서랍**에 넣어요."},
 {"type":"list","bg":"sky","title":"세 마디","items":["“그래서?”","“누가 나와?”"]},
 {"type":"script","bg":"note","title":"이렇게 해보세요","lines":[{"who":"kid","name":"아이","text":"엄마, 있잖아."},{"who":"parent","name":"엄마","text":"응, 그래서?"}]},
 {"type":"stat","bg":"sky","big":"100{{번째}}","label":"흔한 일이에요","caption":"지나가는 시기예요."},
 {"type":"cta","img":"/b.png","title":"막막했다면","follow":"팔로우하고 받기","soft":"아이가 직접 만드는 동화책, 곧 나와요."}
]
JSON
  echo "$d"
}

echo "── 추출"
d="$(mk ok)"
out=$(python3 scripts/extract-manuscript.py "$d" 2>&1); code=$?
t "종료 코드 0" "$code" "^0$"
t "manuscript.txt 가 생긴다" "$([ -f "$d/manuscript.txt" ] && echo yes)" "yes"
m="$(cat "$d/manuscript.txt")"

echo "── 벗겨졌는가"
nt "형광 표기가 없다"   "$m" '=='
nt "코랄 표기가 없다"   "$m" '\[\['
nt "파랑 표기가 없다"   "$m" '\*\*'
nt "단위 표기가 없다"   "$m" '\{\{'
t  "형광 안의 글자는 남는다" "$m" '속이려는 게 아니에요'
t  "코랄 안의 글자는 남는다" "$m" '모르는'
t  "단위 안의 글자는 남는다" "$m" '100번째'
nt "필드 이름이 없다"   "$m" 'headline|kicker|proof|items|lines'
nt "타입 이름이 없다"   "$m" '"type"|hook|script|checklist'

echo "── 규칙"
nt "CTA 텍스트가 없다"        "$m" '팔로우하고 받기|동화책, 곧 나와요'
nt "훅 배지(kicker)가 없다"   "$m" '4~8세 부모님께'
nt "렌더 안 되는 punch·sub 가 없다" "$m" '이 말이 전부가 아니에요|더 안 물었어요'
t  "장 안의 줄바꿈은 공백이 된다" "$m" '“정말이야?”를 듣고 말문이 막히셨죠'
t  "대사는 이름과 함께 남는다"   "$m" '엄마: 응, 그래서\?'
t  "장 사이는 빈 줄"           "$(python3 -c "
import sys
m = open(sys.argv[1], encoding='utf-8').read()
print('paras', len([p for p in m.split(chr(10)*2) if p.strip()]))
" "$d/manuscript.txt")" 'paras 5'

echo "── 모르는 타입"
d2="$(mk unknown)"
python3 - "$d2" <<'PY'
import json, sys
p = sys.argv[1] + "/slides.json"
s = json.load(open(p, encoding="utf-8"))
s.insert(2, {"type": "carousel", "title": "새 타입"})
json.dump(s, open(p, "w", encoding="utf-8"), ensure_ascii=False)
PY
out=$(python3 scripts/extract-manuscript.py "$d2" 2>&1); code=$?
t "모르는 타입은 종료 코드 2" "$code" "^2$"
t "어느 장의 어떤 타입인지 알려준다" "$out" "3장.*carousel"
t "실패하면 파일을 안 남긴다" "$([ -f "$d2/manuscript.txt" ] && echo yes || echo no)" "^no$"

echo "── 폴더가 없을 때"
out=$(python3 scripts/extract-manuscript.py "$TMP/없음" 2>&1); code=$?
t "없는 폴더는 종료 코드 1" "$code" "^1$"

echo "── 재고 전수"
n=0
for dd in output/drafts/*/; do
  [ -f "$dd/slides.json" ] || continue
  python3 scripts/extract-manuscript.py "$dd" >/dev/null 2>&1 || { echo "  ✗ $(basename "$dd") 추출 실패"; FAIL=1; }
  n=$((n+1))
done
echo "  ✓ 재고 $n 편 추출"

[ "$FAIL" = 0 ] && echo "전부 통과" || echo "실패 있음"
exit "$FAIL"
```

- [ ] **Step 2: 실패를 확인한다**

Run: `chmod +x scripts/extract-manuscript.test.sh && ./scripts/extract-manuscript.test.sh`
Expected: 스크립트가 아직 없으니 대부분 ✗. `실패 있음` 으로 끝난다

- [ ] **Step 3: 추출기를 쓴다**

`scripts/extract-manuscript.py` 를 만든다:

```python
#!/usr/bin/env python3
"""slides.json 에서 구조를 벗겨 산문(manuscript.txt)으로 잇는다.

이 스크립트는 **판정하지 않는다.** 판정은 manuscript-referee 에이전트가 한다.
왜 벗기나: 게이트가 전부 장 단위라 "8장을 이어 읽으면 이야기가 되는가"를 아무도 안 봤다.
심판이 장 경계를 보면 "장마다 말은 되네"에 속는다 — 그래서 기계로 먼저 벗긴다.
(설계: docs/superpowers/specs/2026-08-16-manuscript-gate-design.md)
"""
import json
import os
import re
import sys

# 타입별로 "독자가 실제로 읽는 텍스트" 필드만, 읽는 순서대로.
#   · hook 의 kicker 는 고정 라벨(4~8세 부모님께)이라 원고가 아니다
#   · hook 의 punch·sub 는 2026-08-15부터 렌더되지 않는다(데이터만 보존)
#   · 🔴 cta 는 통째로 뺀다 — 제품이 정당하게 있는 유일한 자리(절대룰 2)라,
#     빼고 나면 "산문에서 제품 냄새가 나면 곧 위반"이 성립한다
FIELDS = {
    "hook":      ["headline"],
    "cover":     ["kicker", "headline", "sub"],
    "note":      ["kicker", "title", "text", "proof"],
    "quote":     ["said", "after", "mind"],
    "list":      ["kicker", "title", "items"],
    "checklist": ["kicker", "title", "items", "foot"],
    "compare":   ["kicker", "title", "bad", "good"],
    "script":    ["kicker", "title", "lines"],
    "comic":     ["kicker", "title", "lines"],
    "stat":      ["big", "label", "caption"],
    "big":       ["line", "sub"],
    "cta":       [],
}

# 인라인 마크업은 표기만 지우고 글자는 남긴다
MARKUP = [
    (re.compile(r"==(.+?)=="), r"\1"),        # 형광
    (re.compile(r"\[\[(.+?)\]\]"), r"\1"),    # 코랄
    (re.compile(r"\*\*(.+?)\*\*"), r"\1"),    # 파랑
    (re.compile(r"\{\{(.+?)\}\}"), r"\1"),    # 단위·각주
]


def clean(s):
    """마크업을 벗기고 공백을 정리한다.

    장 안의 \\n 은 디자인상의 줄나눔이지 문장 경계가 아니라 공백으로 만든다.
    """
    for pat, rep in MARKUP:
        s = pat.sub(rep, s)
    return " ".join(s.split())


def field_lines(value):
    """필드 하나를 산문 줄 목록으로 바꾼다.

    배열 필드(items·lines)는 원소가 각각 독립된 단위라 줄을 따로 준다.
    문자열 안의 \\n 과는 성격이 다르다 — 그건 조판이고 이건 항목이다.
    """
    if isinstance(value, str):
        text = clean(value)
        return [text] if text else []
    if isinstance(value, list):
        out = []
        for item in value:
            if isinstance(item, str):
                text = clean(item)
                if text:
                    out.append(text)
            elif isinstance(item, dict):
                # script·comic 의 대사: 독자는 이름과 대사를 같이 읽는다
                name, text = clean(item.get("name", "")), clean(item.get("text", ""))
                if text:
                    out.append(f"{name}: {text}" if name else text)
        return out
    return []


def extract(slides):
    """슬라이드 배열을 문단 목록으로. 모르는 타입을 만나면 ValueError."""
    paragraphs = []
    for n, s in enumerate(slides, 1):
        t = s.get("type")
        if t not in FIELDS:
            raise ValueError(f"{n}장: 모르는 타입 «{t}» 예요")
        lines = []
        for key in FIELDS[t]:
            lines += field_lines(s.get(key, ""))
        if lines:
            paragraphs.append("\n".join(lines))
    return paragraphs


def main():
    if len(sys.argv) != 2:
        print("사용법: extract-manuscript.py output/drafts/슬러그", file=sys.stderr)
        return 1
    folder = sys.argv[1]
    src = os.path.join(folder, "slides.json")
    if not os.path.exists(src):
        print(f"slides.json 이 없어요: {src}", file=sys.stderr)
        return 1

    slides = json.load(open(src, encoding="utf-8"))
    try:
        paragraphs = extract(slides)
    except ValueError as e:
        # 🔴 조용히 건너뛰지 않는다. 건너뛰면 심판이 구멍 난 원고를 온전한 원고로
        #    읽고 통과시킨다 — 게이트가 있는데 없는 상태가 가장 나쁘다.
        print(f"{e} — FIELDS 에 등재하고 어떤 필드를 읽을지 정해주세요", file=sys.stderr)
        return 2

    out = os.path.join(folder, "manuscript.txt")
    with open(out, "w", encoding="utf-8") as f:
        f.write("\n\n".join(paragraphs) + "\n")
    print(f"{out} — {len(paragraphs)}문단")
    return 0


if __name__ == "__main__":
    sys.exit(main())
```

- [ ] **Step 4: 통과를 확인한다**

Run: `./scripts/extract-manuscript.test.sh`
Expected: `전부 통과`

- [ ] **Step 5: 형제갈등 편 산문을 눈으로 읽는다**

```bash
python3 scripts/extract-manuscript.py output/drafts/2026-08-08-형제갈등
cat output/drafts/2026-08-08-형제갈등/manuscript.txt
```

🔴 **읽어보고 보고에 그대로 붙여라.** 확인할 것: 장 번호·필드 이름이 안 보이는가 ·
CTA가 없는가 · 사람이 읽을 수 있는 글인가. **읽히지 않으면 추출 규칙이 틀린 것이다.**

- [ ] **Step 6: 템플릿 스키마 주석을 고친다**

`brand/templates/cardnews.html:483` 이 `타입 5종` 이라고 적혀 있는데 렌더러는 **12종**을 그린다
(`hook`·`note`·`quote`·`list`·`cta`·`stat`·`compare`·`script`·`checklist`·`comic`·`big`·`cover`).
그중 재고에서 실제로 쓰인 건 11종이다 — `cover` 는 지원만 되고 쓰인 편이 없다.
실제 목록으로 고친다. 🔴 **옛 서술은 지우지 말고 취소선으로 남긴다**(P7).
🔴 **주석만 고친다** — CSS·렌더 분기는 건드리지 마라.

- [ ] **Step 7: 커밋**

```bash
git add scripts/extract-manuscript.py scripts/extract-manuscript.test.sh brand/templates/cardnews.html
git commit -m "feat: 산문 추출기 — slides.json 에서 구조를 벗겨 편 단위 원고로"
git status --short | wc -l
```

---

## 🔍 구간 1 검수

**T1을 마친 뒤 실행한다. 통과 전에는 구간 2로 넘어가지 않는다.**

```
/code-review high
```

**리뷰어가 판정할 것:**
1. `FIELDS` 의 타입 12개와 필드 이름이 `brand/templates/cardnews.html` 의 실제 렌더 분기와 **일치**하는가
2. 모르는 타입에서 정말 죽는가 · 죽을 때 **파일을 안 남기는가**(반쪽 원고가 남으면 다음 실행이 그걸 읽는다)
3. 마크업 정규식이 **중첩·다중 등장**에서 글자를 먹지 않는가
4. `cta` 가 어떤 경로로도 산문에 새지 않는가

---

# 구간 2 — 심판·배선

## Task 2: 심판 에이전트

**Files:**
- Create: `.claude/agents/manuscript-referee.md`

**Interfaces:**
- Consumes: `output/drafts/{slug}/manuscript.txt` (Task 1의 산출물)
- Produces: `output/drafts/{slug}/manuscript-verdict.md`. Task 3의 Phase 3-6이 이 파일의 판정을 읽는다

- [ ] **Step 1: 기존 에이전트의 형식을 읽는다**

`.claude/agents/copy-referee.md` 를 **먼저 읽어라.** frontmatter 형식(`name`·`description`·`tools`),
문체, 출력 규격의 관례를 따른다. 🔴 **copy-referee 를 고치지 마라** — 읽기만 한다.

- [ ] **Step 2: 심판을 쓴다**

`.claude/agents/manuscript-referee.md` 를 만든다. 담아야 할 것:

**정체성:** 처음 보는 4~8세 자녀 부모로서 **원고를 처음부터 끝까지 한 번 읽는다.**
장이 몇 개인지, 어떤 디자인인지 모른다 — 산문 한 편만 받는다.

**받는 것:** `manuscript.txt` 경로 하나. 🔴 **`slides.json` 을 요청하지 마라** —
장 경계를 보면 "장마다 말은 되네"에 속는다. 그게 이 게이트가 생긴 이유다.

**채점 3항목 (전부 이진, 하나라도 실패면 렌더로 못 간다):**

① **소재 하나** — 훅이 연 장면이 끝까지 가는가
  - 먼저 **첫 문단이 연 구체적 장면을 한 문장으로** 적는다
  - 문단마다 그 장면의 연장인지, 새 장면을 여는지 표시한다
  - 실패: 새 장면이 열리고 **첫 장면으로 돌아오지 않는다**
  - 통과: 소재가 하나거나, 새 장면이 열려도 끝에서 첫 장면을 다시 비춘다

② **처방 하나** — 할 일이 여럿이면 순서가 있는가
  - **부모가 하라고 요구받은 행동을 전부** 뽑는다
  - 실패: 둘 이상인데 **어느 걸 먼저 하라는 말이 본문에 없다**
  - 통과: 하나거나, 여럿이어도 순서가 문장에 있다

③ **제품 압력 왜곡** — 넣으려다 말이 안 들리게 됐는가
  - **아이가 한 말**과 **부모가 할 말**을 뽑아, 그 장면에서 나올 법한 말인지 본다
  - 실패: 창작·상상·"만들어볼래" 류가 흐름이 아니라 **끼워넣은 것처럼** 읽힌다
  - 통과: 그런 언급이 없거나, 있어도 자연스럽다

**절대 규칙 둘:**
- 🔴 **인용 없는 실패는 무효다.** 실패마다 산문에서 문장을 **그대로 인용**한다.
  인용을 못 붙이겠으면 그 항목은 통과다
- 🔴 **고쳐 쓰지 않는다.** 대안 문장·리라이트를 주지 마라. "어느 문장이, 왜"만 낸다.
  심판이 리라이트를 주기 시작하면 다음 편부터 심판의 문체가 브랜드 문체를 덮는다

**출력:** `output/drafts/{slug}/manuscript-verdict.md` 에 쓰고, 최종 답은 15줄 이내로
`판정: 통과 | 실패` + 실패 항목 이름만. 판정문에 담기는 것 — 항목별 통과/실패 ·
실패마다 인용된 문장과 이유 · ①의 한 문장 요약(**통과해도 남긴다**) · 재판정이면 회차.

- [ ] **Step 3: 🔴 인수 테스트 — 형제갈등을 실패시키는가**

```bash
python3 scripts/extract-manuscript.py output/drafts/2026-08-08-형제갈등
```
그다음 `manuscript-referee` 를 그 산문으로 실행한다.

**Expected — 2026-08-16 산문 실측으로 정정한 기대치다. 스펙 §1의 "3항목 전부"가 아니다:**

| 항목 | 기대 | 근거 (추출된 산문에서 확인함) |
|---|---|---|
| ① 소재 하나 | **통과해도 된다** | 훅이 연 현관·신발 장면으로 **마지막 문단이 돌아온다** — "밖에선 혼자 잘 신죠? 그런데 현관에만 오면 드러눕죠". ①의 통과 조건(끝에서 첫 장면을 다시 비춘다)에 해당한다 |
| ② 처방 하나 | 🔴 **반드시 실패** | 처방이 셋인데(하루 십 분 · 현관에서 하는 말 · 오늘 밤 침대에서) **어느 걸 먼저 하라는 말이 없다** |
| ③ 제품 압력 왜곡 | 🔴 **반드시 실패** | "아빠: 엄청 울었지. 그다음 얘기는 네가 만들어볼래?" — 형제 갈등 장면에 창작 권유가 붙었다 |

🔴 **②③이 통과로 나오면 심판이 약한 것이다.** 판정 기준을 조이고 다시 돌려라.
🔴 **①을 실패시키려고 기준을 비틀지 마라.** ①은 통과가 정답일 수 있다 —
스펙을 쓸 당시의 "소재가 둘"이라는 판단은 산문을 뽑기 전의 인상이었고,
실제 산문은 회귀 구조를 갖고 있다. **인용으로 뒷받침되는 판정이면 통과를 받아들여라.**
🔴 **판정을 맞추려고 형제갈등 편의 카피를 고치지 마라.** 그 편은 시험지다.

- [ ] **Step 4: 🔴 인수 테스트 — 통과하는 편이 하나라도 있는가**

재고 11편을 전부 추출해 심판에 돌린다.

Expected: **최소 한 편은 통과**한다.
🔴 **11편이 전부 실패하면 심판이 과하다** — 무엇이든 실패시키는 게이트는 꺼지게 되어 있다.
그 경우 각 편이 왜 실패했는지 표로 정리해 **보고하고 멈춰라.** 기준을 임의로 낮추지 마라.

편별 판정을 보고에 표로 남긴다: 편 · ①②③ 각 통과/실패 · 실패면 인용된 문장.

- [ ] **Step 5: 커밋**

```bash
git add .claude/agents/manuscript-referee.md output/drafts/*/manuscript.txt output/drafts/*/manuscript-verdict.md
git commit -m "feat: 원고 심판 — 8장을 이어 읽어 소재·처방·제품압력 3항목 판정"
git status --short | wc -l
```

> ⚠️ `output/drafts/*` 를 add 하기 전에 `git status --short -- output/` 로 먼저 본다.
> 딴 게 섞이면 편 폴더를 하나씩 add 한다.

---

## Task 3: 파이프라인 배선

**Files:**
- Modify: `.claude/skills/make-cardnews/SKILL.md`
- Modify: `docs/NEXT.md`

**Interfaces:**
- Consumes: Task 1의 스크립트 · Task 2의 에이전트
- Produces: 다음 편 제작 때 실제로 실행되는 절차

- [ ] **Step 1: Phase 3-6 을 신설한다**

`.claude/skills/make-cardnews/SKILL.md` 의 **Phase 3-5 뒤, Phase 4 앞**에 넣는다.
장 단위를 다 통과한 원고만 편 단위 심판에 올라간다.

담아야 할 것:
1. `python3 scripts/extract-manuscript.py output/drafts/{slug}` 실행
2. `manuscript-referee` 에이전트 호출 — 🔴 **`manuscript.txt` 경로만 넘긴다**
3. 🔴 **실패면 Phase 4로 가지 않는다**
4. 실패 시 `cardnews-writer` 에게 **지적된 항목만** 고치게 한다(원고 전체 재작성 금지 —
   통과한 항목까지 흔들어 재판정이 무의미해진다)
5. 🔴 **재판정은 새 심판이 한다.** 1차 심판을 이어 부르지 않고, 1차 판정문도 주지 않는다.
   자기 지적이 고쳐졌는지 보는 눈은 "노력했으니 됐다"로 기운다
6. **재작성은 1회.** 두 번째도 실패하면 🔴 **멈추고 사람에게** — 두 번 연속 실패는
   문장 문제가 아니라 앵글이 틀렸다는 신호다

기존 Phase 3-5의 3층 구조 설명 표가 있으면 **원고 게이트를 층으로 추가**한다
(기계 규칙 → humanizer → copy-referee → **원고 게이트**). 층마다 무엇만 잡는지 한 줄씩.

- [ ] **Step 2: 검증 — 문서가 실제 파일과 맞는가**

```bash
cd ~/dev/little-tale-marketing
grep -n "extract-manuscript\|manuscript-referee\|Phase 3-6" .claude/skills/make-cardnews/SKILL.md
ls scripts/extract-manuscript.py .claude/agents/manuscript-referee.md
```
Expected: SKILL.md 가 부르는 경로가 **실재하는 파일**과 글자 그대로 같다

- [ ] **Step 3: `docs/NEXT.md` 를 갱신한다**

"AI가 할 것" 의 **원고 게이트** 항목을 완료로 바꾸고 커밋을 적는다.
설계 근거(형제갈등 5/10 · 채점 3항목)는 **지우지 말고** 스펙 링크로 잇는다.
다음 항목이 무엇인지 명시한다(로드맵 B레인 벤치마크 · C레인 릴스 재설계).

- [ ] **Step 4: 커밋**

```bash
git add .claude/skills/make-cardnews/SKILL.md docs/NEXT.md
git commit -m "docs: Phase 3-6 원고 게이트 배선 — 실패하면 렌더로 안 간다"
git status --short | wc -l
```

---

## 완료 판정

- [ ] `./scripts/extract-manuscript.test.sh` 통과
- [ ] 재고 11편 전부 산문 추출 성공 (모르는 타입 0건)
- [ ] 추출된 산문에 장 번호·필드 이름·마크업 표기·CTA 텍스트가 **하나도 없다**
- [ ] 모르는 타입에서 **종료 코드 2**로 죽고 **파일을 안 남긴다**
- [ ] 심판이 **형제갈등 편의 ②처방·③제품압력을 실패**시킨다 — 인용과 함께
      (①소재는 통과여도 된다 — 2026-08-16 산문 실측으로 정정. T2 Step 3 참고)
- [ ] 재고 중 **최소 한 편은 통과**한다 (전멸이면 보고하고 멈춤)
- [ ] `make-cardnews` Phase 3-6이 있고, 실패 시 렌더로 안 간다고 명시돼 있다
- [ ] `brand/templates/cardnews.html` 스키마 주석이 실제 타입 목록과 맞는다
- [ ] 커밋마다 `git status --short | wc -l` 이 **0**

> `verification-before-completion` 을 따른다 — **명령을 실제로 돌린 출력**과
> **읽어본 산문**을 근거로 말한다. "코드가 맞아 보임"은 증거가 아니다.
