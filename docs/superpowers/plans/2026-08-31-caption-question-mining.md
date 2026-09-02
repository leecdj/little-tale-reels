# 캡션 착지 질문 «맘카페 실측 단일 열린 질문» 구현 계획

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 캡션의 마지막 질문을 «우리가 지어낸 두 갈래»에서 «맘카페에서 이미 갈리고 있는 단일 열린 질문»으로 바꾸고, 그 근거를 기계가 검사할 수 있게 파일로 남긴다.

**Architecture:** `data/naver` 코퍼스(지식iN·맘카페·블로그 8,012행)에서 편 키워드로 후보 질문을 채굴해 `caption-question.json` 에 근거와 함께 남긴다(`mine-questions.py`). 캡션 쓰는 쪽이 후보 하나를 해요체 한 줄로 다듬어 `chosen.line` 에 적고, `check-comment.py` 가 「캡션의 착지 질문 = `chosen.line`」과 「갈림 꼴이 아닌가」를 본다. 공통 필터는 `rank-questions.py` 에서 `_parent_questions.py` 로 빼서 둘이 나눠 쓴다.

**Tech Stack:** Python 3 (표준 라이브러리만 — 형태소 분석기·외부 패키지 없음) · bash 테스트(`*.test.sh`) · 네이버 검색 오픈 API(`collect-naver.sh`)

**Spec:** [`docs/superpowers/specs/2026-08-31-caption-question-mining-design.md`](../specs/2026-08-31-caption-question-mining-design.md)

## Global Constraints

- **워크트리에서 작업한다.** 모든 경로는 `.claude/worktrees/caption-question-mining/` 기준. 🔴 Edit/Write 에 워크트리 루트를 안 붙이면 본 레포에 쓴다.
- **자기가 만진 파일만 `git add`.** `git add -A` · `git add .` · `git commit -a` 금지 (CLAUDE.md §커밋 위생 1 · `settings.json` deny).
- **새 의존성 없음.** 표준 라이브러리만. 형태소 분석기를 쓰지 않는다.
- **한글 경로에서 돈다.** `for f in $(git ls-files)` 를 쓰지 않는다 — 이 레포는 편 폴더가 전부 한글이라 그 병이 «가끔»이 아니라 **항상**이다. `scripts/_repo_files.py` 를 쓰거나 절대경로로 돈다.
- **종료코드**: `0` 성공 · `2` 입력·환경 오류(코퍼스 없음 · API 키 없음). 🔴 `3` 은 쓰지 않는다 — `halt.sh:62` 가 «정지 신호»에 쓴다.
- **ADR 번호 0144.** `branch-start.sh` 가 `git log --all` 로 세서 준 번호다.
- **소급 면제일** `Q_DATE = "2026-08-31"`.
- 산출물 문구는 **해요체 하나**(절대룰 1). 스크립트 출력·주석은 이 레포의 한다체를 따른다.

---

## 🔴 스펙에서 고친 것 (구현 전 읽을 것)

코드를 읽고 스펙 §8-1 이 두 군데 틀린 걸 확인했다. 이 계획이 맞고 스펙은 이 계획에 맞춰 고쳐졌다.

| 스펙이 말한 것 | 실제 | 그래서 |
|---|---|---|
| 「`CHOICE` 정규식 + B5 «보기» 경고를 폐기한다」 | `CHOICE` 는 `check_comment()`(첫 댓글) 안에서만 쓰인다 — `check-comment.py:253,271`. **캡션은 «보기»를 요구한 적이 없다** | `CHOICE` 를 **지우지 않는다.** 첫 댓글 쪽은 그대로 두고, 캡션 쪽에서 **극성을 뒤집어 재사용**한다 — 요구 → **금지**(Q3) |
| 「A2 물음표 1~2개 → 정확히 1개면 두 갈래가 잡힌다」 | 실제 두 갈래는 두 줄이라 물음표 2개지만, 「A하시나요, B하시나요?」처럼 **한 줄에 쉼표로 가른 갈림은 1개**다 | 물음표 1개 규칙만으로는 못 잡는다. **Q3(`CHOICE` 금지)이 그 자리를 메운다.** 둘 다 넣는다 |

그리고 **A2 물음표 규칙에 날짜 게이트를 건다.** 기존 표본 13개는 전부 묻는 물음표가 1개라 안 깨지지만, 날짜 없는 폴더까지 새 규칙을 걸면 임시 폴더가 반려된다.

---

## 파일 구조

| 파일 | 책임 |
|---|---|
| `scripts/_parent_questions.py` **(신설)** | 「이 문장이 4~8세 부모의 질문인가」 판정만. 맥락·광고·나이·질문 어미·주제 사전 |
| `scripts/mine-questions.py` **(신설)** | 편 하나 → 후보 5개. 코퍼스 찾기·키워드·점수·수집 폴백·채택 기록 |
| `scripts/rank-questions.py` **(수정)** | 겉보기 동작 **불변**. 필터를 `_parent_questions` 에서 import 만 한다 |
| `scripts/check-comment.py` **(수정)** | Q1·Q2·Q3 신설 · A2 물음표 날짜 게이트 |
| `scripts/mine-questions.test.sh` **(신설)** | T2~T8·T13 |
| `scripts/check-comment.test.sh` **(수정)** | T9~T12 |
| `scripts/rank-questions.test.sh` **(신설)** | T0 골든 — 리팩터링이 순위를 안 바꾼다 |
| `tests/fixtures/caption/2026-09-01-*` **(신설)** | Q 규칙 표본. 🔴 날짜가 **있어야** 한다 — Q 규칙은 날짜 없는 폴더를 면제하므로 날짜 없는 표본으로는 시험이 헛돈다 |
| `docs/CAPTION-COMMENT.md` **(수정)** | 두 갈래 → 단일 열린형 |
| `docs/decisions/0144-caption-question-from-mom-cafe.md` **(신설)** | 결정 |
| `scripts/check-harness.py` **(수정)** | `CONTRACTS` 등록 |
| `scripts/ship-check.sh` **(수정)** | 캡션 게이트 배선 |
| `.claude/skills/make-reel/SKILL.md` · `make-cardnews/SKILL.md` **(수정)** | 명령 한 줄 |

---

## Task 1: 공통 필터를 `_parent_questions.py` 로 뺀다

**Files:**
- Create: `scripts/_parent_questions.py`
- Create: `scripts/rank-questions.test.sh`
- Modify: `scripts/rank-questions.py` (상수·함수 정의부를 import 로 교체)

**Interfaces:**
- Produces: `CTX` `CTX_FALSE` `AD` `AGE_OUT` `AGE_RE` `MONTH_RE` `AGE_MIN` `AGE_MAX` `Q_END` `Q_MARK` `TOPICS` (상수) · `in_context(t: str) -> bool` · `is_ad(t: str) -> bool` · `age_out_of_range(t: str) -> bool` · `looks_like_question(t: str) -> bool` · `topic_of(t: str) -> str | None`
- Consumes: 없음

- [ ] **Step 1: 리팩터링 전 골든을 뜬다**

🔴 순서가 중요하다. **고치기 전에** 현재 출력을 박아 둔다. 안 그러면 「같은 출력인가」를 잴 기준이 없다.

```bash
cd .claude/worktrees/caption-question-mining
mkdir -p tests/golden
python3 scripts/rank-questions.py --top 40 --min 1 > tests/golden/rank-questions.txt 2>&1
wc -l tests/golden/rank-questions.txt      # 0줄이면 코퍼스가 안 보이는 것 — 아래 주의를 읽는다
```

🔴 **워크트리에는 `data/naver` 가 없다**(gitignore). 골든이 「읽을 자료가 없습니다」 한 줄로 나오면 시험이 헛돈다. 본 체크아웃에서 뜬다:

```bash
cd ~/dev/little-tale-marketing
python3 scripts/rank-questions.py --top 40 --min 1 \
  > .claude/worktrees/caption-question-mining/tests/golden/rank-questions.txt 2>&1
grep -c "회  " .claude/worktrees/caption-question-mining/tests/golden/rank-questions.txt   # ≥ 10 이어야 한다
```

- [ ] **Step 2: 골든 시험을 쓴다 (아직 실패한다)**

Create `scripts/rank-questions.test.sh`:

```bash
#!/usr/bin/env bash
# rank-questions.py 가 «같은 입력에 같은 출력»인지 본다 — 필터를 _parent_questions.py 로
# 빼는 리팩터링(2026-08-31)이 주제 순위를 바꾸지 않았음을 고정한다.
#
# 🔴 골든은 **본 체크아웃**에서 떠야 한다. data/naver 는 gitignore 라 워크트리엔 없고,
#    코퍼스가 0이면 이 시험은 «둘 다 빈손»으로 통과해 버린다 (조용히 헛도는 게이트).
set -uo pipefail
cd "$(dirname "$0")/.."
G=tests/golden/rank-questions.txt
[ -f "$G" ] || { echo "❌ 골든이 없습니다: $G"; exit 1; }
if ! grep -q "회  " "$G"; then
  echo "❌ 골든에 주제 줄이 없습니다 — 코퍼스가 안 보이는 곳에서 떴습니다"; exit 1
fi
OUT="$(python3 scripts/rank-questions.py --top 40 --min 1 2>&1)"
if ! printf '%s' "$OUT" | grep -q "회  "; then
  echo "⏭  코퍼스가 없어 건너뜁니다 (본 체크아웃에서 돌리세요)"; exit 0
fi
if diff -u "$G" <(printf '%s\n' "$OUT") > /tmp/rankdiff.$$ 2>&1; then
  echo "  ✓ 리팩터링 전후 출력이 같습니다"; rm -f /tmp/rankdiff.$$; exit 0
fi
echo "  ✗ 출력이 달라졌습니다 — 리팩터링이 순위를 바꿨습니다"
sed 's/^/      /' /tmp/rankdiff.$$; rm -f /tmp/rankdiff.$$; exit 1
```

```bash
chmod +x scripts/rank-questions.test.sh
```

- [ ] **Step 3: 시험이 지금은 통과하는지 본다 (기준선)**

Run: `bash scripts/rank-questions.test.sh` (본 체크아웃에서)
Expected: `✓ 리팩터링 전후 출력이 같습니다` — 아직 아무것도 안 고쳤으니 당연히 같아야 한다. 여기서 실패하면 골든 뜨는 방법이 틀린 것이다.

- [ ] **Step 4: `_parent_questions.py` 를 만든다**

`rank-questions.py` 의 **상수와 함수를 그대로 옮긴다.** 값을 «개선»하지 않는다 — 이 태스크의 성공 기준은 「같은 출력」이다.

옮길 것: `Q_END` · `Q_MARK` · `CTX` · `CTX_FALSE` · `AD` · `AGE_OUT` · `AGE_RE` · `MONTH_RE` · `AGE_MIN` · `AGE_MAX` · `TOPICS` · `looks_like_question()` · `in_context()` · `is_ad()` · `age_out_of_range()` · `topic_of()`

머리말에 왜 생겼는지를 적는다:

```python
#!/usr/bin/env python3
"""«이 문장이 4~8세 부모의 질문인가»를 판정한다 — rank-questions.py 와 mine-questions.py 가 나눠 쓴다.

🔴 왜 생겼나 (2026-08-31):
`mine-questions.py`(편별 캡션 질문 채굴)가 `rank-questions.py` 와 **같은 자로** 걸러야 하는데,
사전을 두 벌 두면 2026-08-18 에 겪은 「사전이 못 덮는 게 조용히 버려진다」가 두 배가 된다.
그때 사전 13종이 질문 712개 중 160개(23%)만 덮고 552개를 소리 없이 버렸다.

🔴 여기 있는 값은 **실측으로 좁혀진 것**이다. 고치기 전에 주석을 읽는다:
  · 「떼」가 아니라 「떼쓰」 — 「한글 떼기」·「기저귀 떼기」가 육아 떼쓰기로 들어왔다
  · CTX_FALSE — 「아이폰」의 «아이»가 미디어 주제 1위를 차지했다
  · AGE 는 «명시된 것만» 버린다 — 나이 언급이 없으면 통과다
"""
```

- [ ] **Step 5: `rank-questions.py` 가 import 하게 고친다**

옮긴 정의를 지우고 **명시 import** 로 바꾼다 (`import *` 금지 — 무엇을 쓰는지가 보여야 한다). 하이픈이 있는 파일명이라 `rank-questions.py` 자신은 import 될 수 없지만, `_parent_questions.py` 는 밑줄이라 정상 import 된다.

```python
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _parent_questions import (          # noqa: E402
    AGE_MAX, AGE_MIN, TOPICS,
    age_out_of_range, in_context, is_ad, looks_like_question, topic_of,
)
```

원래 정의가 있던 자리에는 한 줄만 남긴다:

```python
# 🔴 필터·사전은 `_parent_questions.py` 로 옮겼다 (2026-08-31) — mine-questions.py 와 나눠 쓴다.
#    값을 고치려면 거기서 고친다. 두 벌이 되는 순간 한쪽만 고치는 사고가 난다.
```

- [ ] **Step 6: 골든 시험을 돌린다**

Run: `bash scripts/rank-questions.test.sh` (본 체크아웃에서)
Expected: `✓ 리팩터링 전후 출력이 같습니다`
🔴 다르면 **옮기다 값을 바꾼 것이다.** diff 를 읽고 원래 값으로 되돌린다. 「개선」이면 별건으로 뺀다.

- [ ] **Step 7: 커밋**

```bash
git add scripts/_parent_questions.py scripts/rank-questions.py scripts/rank-questions.test.sh tests/golden/rank-questions.txt
git commit -m "부모 질문 판정을 한 벌로 모은다 — _parent_questions.py

사전을 두 벌 두면 한쪽만 고치는 사고가 난다. 2026-08-18 에 사전 13종이
질문 712개 중 160개만 덮고 552개를 조용히 버렸던 것과 같은 계열이다.

겉보기 동작은 안 바뀐다 — 골든으로 고정했다(rank-questions.test.sh).

Co-Authored-By: Claude Opus 5 <noreply@anthropic.com>"
```

---

## Task 2: 채굴기 — 코퍼스·키워드·필터·점수

**Files:**
- Create: `scripts/mine-questions.py`
- Create: `scripts/mine-questions.test.sh`
- Create: `tests/fixtures/mine/` (표본 편 폴더 · 표본 코퍼스)

**Interfaces:**
- Consumes: `_parent_questions` 의 `in_context` `is_ad` `age_out_of_range` `TOPICS`
- Produces: `corpus_root() -> str` · `keywords(folder: str) -> list[str]` · `mine(folder: str, root: str) -> dict` (§7 의 JSON 구조를 그대로 담은 dict) · CLI `mine-questions.py <편폴더>`

- [ ] **Step 1: 표본을 만든다**

```bash
cd .claude/worktrees/caption-question-mining
mkdir -p tests/fixtures/mine/편-storyboard있음 tests/fixtures/mine/편-storyboard없음 tests/fixtures/mine/corpus/data/naver
```

`tests/fixtures/mine/편-storyboard있음/storyboard.json`:

```json
{
  "meta": {
    "title": "아직 글자 못 읽는 아이//==그냥 둬도 될까요?==",
    "insight": "못 읽는 게 아니라 그림으로 읽고 있었어요",
    "concept": "못 읽는 밀리가 그림만 보고 책에 없는 이야기를 지어낸다",
    "ask": "아이가 책을 어떻게 읽어주나요?",
    "pillar": "P3 읽기·문해력"
  },
  "cuts": []
}
```

`tests/fixtures/mine/편-storyboard없음/caption.txt`:

```
어제 남편이 현관에 들어서는데 가방을 내려놓지도 못하고 서 있었어요.

#아빠육아 #퇴근길 #육아동지 #부모마음 #리틀테일
```

`tests/fixtures/mine/corpus/data/naver/2026-08-18-cafe-한글-언제-시작.json`:

```json
[
  {"title": "6세 한글공부 다들 어떻게 하고 계신지 궁금해서요", "description": ""},
  {"title": "5세 아이 그림책 어떻게 읽어주시나요", "description": ""},
  {"title": "6세 아이 책 어떤 순서로 보여주시나요", "description": ""},
  {"title": "6세 한글 이렇게 알려줘도 되나요?", "description": ""},
  {"title": "아이 한글 언제부터 시작하셨어요?", "description": ""},
  {"title": "탈모약 진료 처방전 비용 이렇게 내는 게 맞나요?", "description": ""},
  {"title": "한글 교재 협찬받아 써봤어요 체험단 후기", "description": ""},
  {"title": "초3 아이 한글 받아쓰기 어떻게 시키시나요?", "description": ""},
  {"title": "아이가 한글을 못 읽는데 정상인가요? 병원 가야 하나요?", "description": ""}
]
```

`tests/fixtures/mine/corpus/data/naver/2026-08-18-kin-책-끝까지-읽어줘야-하나요.json`:

```json
[
  {"title": "아이 책 끝까지 읽어줘야 하나요", "description": "6세 아이인데 중간에 딴짓을 해요"},
  {"title": "그림책 어떤 걸 보여주시나요", "description": ""}
]
```

- [ ] **Step 2: 시험을 쓴다 (실패한다)**

Create `scripts/mine-questions.test.sh`:

```bash
#!/usr/bin/env bash
# mine-questions.py — 답을 아는 표본에 대 본다.
# 🔴 검사기와 마찬가지로 이 채굴기도 «조용히 0건»이 제일 위험하다. 그래서 «몇 개 나오나»가
#    아니라 «무엇이 나오고 무엇이 안 나오나»를 못 박는다.
set -uo pipefail
cd "$(dirname "$0")/.."
FIX="tests/fixtures/mine"
CORPUS="$FIX/corpus"
PASS=0; FAIL=0
ok(){ echo "  ✓ $1"; PASS=$((PASS+1)); }
ng(){ echo "  ✗ $1"; FAIL=$((FAIL+1)); }
J(){ python3 -c "import json,sys;print(json.load(open(sys.argv[1],encoding='utf-8'))$1)" "$2"; }

TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT     # 🔴 고정 이름을 안 쓴다 (CLAUDE.md §4)

echo "── 키워드"
cp -R "$FIX/편-storyboard있음" "$TMP/2026-09-01-한글편"
python3 scripts/mine-questions.py "$TMP/2026-09-01-한글편" --corpus-root "$CORPUS" >/dev/null 2>&1
Q="$TMP/2026-09-01-한글편/caption-question.json"
[ -f "$Q" ] && ok "caption-question.json 이 생겼다" || ng "caption-question.json 이 없다"
if J "['keywords']" "$Q" | grep -q "글자"; then ok "storyboard 에서 «글자» 를 뽑았다"
else ng "storyboard 키워드 실패: $(J "['keywords']" "$Q")"; fi

cp -R "$FIX/편-storyboard없음" "$TMP/2026-09-01-퇴근편"
python3 scripts/mine-questions.py "$TMP/2026-09-01-퇴근편" --corpus-root "$CORPUS" >/dev/null 2>&1
if [ -f "$TMP/2026-09-01-퇴근편/caption-question.json" ]; then
  ok "storyboard 없는 편도 돈다 (해시태그·slug 로)"
else ng "storyboard 없는 편에서 죽었다"; fi

echo "── 버리는 것"
T="$(J "[c['text'] for c in json.load(open(sys.argv[1],encoding='utf-8'))['candidates']]" "$Q" 2>/dev/null || python3 - "$Q" <<'PY'
import json,sys
print([c["text"] for c in json.load(open(sys.argv[1],encoding="utf-8"))["candidates"]])
PY
)"
case "$T" in
  *탈모약*) ng "육아 무관(탈모약)이 후보에 남았다" ;;
  *)        ok "육아 무관을 버렸다" ;;
esac
case "$T" in
  *협찬*|*체험단*) ng "광고가 후보에 남았다" ;;
  *)               ok "광고를 버렸다" ;;
esac
case "$T" in
  *초3*) ng "4~8세 밖(초3)이 후보에 남았다" ;;
  *)     ok "나이 밖을 버렸다" ;;
esac
case "$T" in
  *정상인가요*|*병원*) ng "임상·진단이 후보에 남았다 (절대룰 7)" ;;
  *)                   ok "임상·진단을 버렸다" ;;
esac
case "$T" in
  *"되나요"*) ng "닫힌형(«되나요»)이 후보에 남았다" ;;
  *)          ok "닫힌형을 버렸다" ;;
esac

echo "── 점수 순서"
TOP="$(python3 - "$Q" <<'PY'
import json,sys
c=json.load(open(sys.argv[1],encoding="utf-8"))["candidates"]
print(c[0]["text"] if c else "")
PY
)"
case "$TOP" in
  *"다들 어떻게 하고 계신지"*) ok "cafe·열린형·«다들»이 1위다 ($TOP)" ;;
  *) ng "1위가 «$TOP» 이다 — cafe 열린형 «다들» 이어야 한다" ;;
esac

echo "── 환경 오류는 조용히 넘어가지 않는다"
python3 scripts/mine-questions.py "$TMP/2026-09-01-한글편" --corpus-root "$TMP/없는곳" >/dev/null 2>&1
[ $? -eq 2 ] && ok "코퍼스 없음 → 종료코드 2" || ng "코퍼스가 없는데 2 가 아니다"

echo "── 한글 경로"
mkdir -p "$TMP/한글 경로/2026-09-01-띄어쓰기편"
cp "$FIX/편-storyboard있음/storyboard.json" "$TMP/한글 경로/2026-09-01-띄어쓰기편/"
python3 scripts/mine-questions.py "$TMP/한글 경로/2026-09-01-띄어쓰기편" --corpus-root "$CORPUS" >/dev/null 2>&1
[ -f "$TMP/한글 경로/2026-09-01-띄어쓰기편/caption-question.json" ] \
  && ok "한글·공백 경로에서 돈다" || ng "한글·공백 경로에서 죽었다"

echo; echo "합격 $PASS · 실패 $FAIL"
[ "$FAIL" -eq 0 ]
```

```bash
chmod +x scripts/mine-questions.test.sh
```

- [ ] **Step 3: 시험이 실패하는지 본다**

Run: `bash scripts/mine-questions.test.sh`
Expected: FAIL — `mine-questions.py` 가 아직 없다

- [ ] **Step 4: `mine-questions.py` 를 쓴다**

```python
#!/usr/bin/env python3
"""편 하나 → 캡션 착지에 쓸 «맘카페 실측 질문» 후보 5개 (ADR-0144).

왜 있나 (2026-08-31):
캡션은 두 갈래로 닫고 있었다 —「그냥 또 읽어주시나요, 짚어가며 가르치시나요?」.
갈림을 우리가 만들어 주니 부모가 고를 수는 있어도 자기 말을 꺼낼 자리가 좁다.
맘카페에는 **이미 갈려 있는 질문**이 있다. 그걸 가져온다.

이 스크립트가 하지 않는 것:
  · 문장을 다듬지 않는다 — 후보만 낸다. 해요체로 다듬는 건 캡션 쓰는 쪽 일이다(사용자 확정).
  · 사실 판정을 하지 않는다 — 여기서 나온 건 «무엇을 궁금해하나»(수요)일 뿐이다.

사용법:
  mine-questions.py <편폴더>                          # 후보 뽑기
  mine-questions.py <편폴더> --adopt 0 --line "…"     # 채택 기록
  mine-questions.py <편폴더> --adopt-off-corpus "이유" --line "…"
  mine-questions.py <편폴더> --corpus-root <경로>     # 시험용

종료 코드: 0 = 성공 · 2 = 코퍼스·키 없음 (🔴 3 은 halt.sh 의 «정지 신호»다)
"""
import argparse
import glob
import json
import os
import re
import subprocess
import sys
from collections import Counter

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _parent_questions import (                                          # noqa: E402
    age_out_of_range, in_context, is_ad, looks_like_question, TOPICS,
)

TOP_N = 5
MIN_CANDIDATES = 3          # 이보다 적으면 «부족»
MIN_TOP_SCORE = 6           # 1위가 이보다 낮으면 «부족»

# ── 열린형 ────────────────────────────────────────────────────────────────────
# 🔴 «표지»(버리는 자)와 «어미»(점수 주는 자)는 다르다. 표지는 넓고 어미는 좁다.
#    「어떤 책 보여주세요?」는 후보로 남지만 +3 은 못 받는다.
OPEN_MARK = ("어떻게", "언제", "어디까지", "어떤", "무엇", "뭘")
OPEN_SCORE = re.compile(r"어떻게\s*(하세요|하시나요|하고\s*계|하시는지|해야|하나요|시키)")
DEGREE = re.compile(r"언제\s*(부터)?|어디까지")
PEER = re.compile(r"다들|남들|보통\s")

# 🔴 임상은 «재되 만들지는 않는» 영역이다 (절대룰 7 — 근거 없이 들어갈 자리가 아니다).
CLINICAL = re.compile(r"정상인가요|정상인지|ADHD|틱|자폐|치료|진단|병원|한의원|증후군|처방")

SRC_WEIGHT = {"cafe": 2, "kin": 1, "blog": 0}

# 조사·어미는 **한 번만** 벗긴다. 형태소 분석기를 쓰지 않는다(새 의존성 없음).
JOSA = ("에서", "으로", "에게", "까지", "부터", "이나", "라도", "해요", "했어요",
        "하다", "은", "는", "이", "가", "을", "를", "에", "로", "도", "의", "와", "과", "만")
# 🔴 활용 어미로 끝나는 토큰은 검색어가 못 된다 — 「읽어주나요」·「있었어요」·「지어낸다」.
#    안 버리면 **길다는 이유로 명사를 밀어내고** 상위를 차지한다.
TAIL = ("요", "다", "죠", "까", "며", "고", "서", "면", "는", "은")
# 코퍼스 전체가 육아라 이 말들은 변별력이 없다 — 검색어로 쓰면 전부가 걸린다.
# 🔴 부사·연결어도 버린다. 「어떻게」는 **열린형 표지로는 신호**지만 «검색어»로는 노이즈다 —
#    코퍼스 절반에 들어 있어서 `hits` 점수를 통째로 부풀린다. 역할이 다르면 취급도 다르다.
STOP = {"아이", "아기", "엄마", "아빠", "우리", "그냥", "정말", "오늘", "어제", "이제",
        "때문", "사람", "생각", "이야기", "리틀테일", "육아", "부모",
        "어떻게", "아니라", "아직", "다시", "너무", "자꾸", "계속", "진짜"}
MARKUP = ("[[", "]]", "==")


def corpus_root() -> str:
    """`data/naver` 가 있는 **본 체크아웃**을 찾는다.

    🔴 `data/naver` 는 gitignore 다(.gitignore:39). 그래서 `git worktree add` 가 안
    가져오고, 워크트리에서는 코퍼스가 **0개**다. 이대로 두면 워크트리마다
    「후보 0 → 자동 수집」이 돌아 API 를 헛되이 때리고, 사람은 «수요가 없다»로 읽는다.
    `.env` 가 안 따라와서 「❌만 찍고 ✅ 0장」으로 끝났던 것과 같은 병이다(CLAUDE.md §8).

    `_link-env.sh` 의 `lt_main_checkout()` 과 **같은 손잡이**를 쓴다 —
    `--git-common-dir` 는 워크트리 전부가 공유하고, 그 부모가 본 체크아웃이다.
    """
    try:
        r = subprocess.run(["git", "rev-parse", "--git-common-dir"],
                           capture_output=True, text=True, check=True)
    except (OSError, subprocess.CalledProcessError):
        sys.exit("❌ git 저장소가 아닙니다 — 코퍼스를 찾을 수 없습니다")
    cmn = r.stdout.strip()
    if not os.path.isabs(cmn):
        cmn = os.path.join(os.getcwd(), cmn)
    return os.path.dirname(os.path.abspath(cmn))


def _plain(s) -> str:
    out = str(s or "")
    for m in MARKUP:
        out = out.replace(m, " ")
    return out.replace("//", " ")


def keywords(folder: str) -> list[str]:
    """편에서 검색어를 뽑는다. storyboard 가 없는 편(무자막 릴스)도 돌아야 한다."""
    src: list[str] = []
    sb_p = os.path.join(folder, "storyboard.json")
    if os.path.exists(sb_p):
        try:
            meta = (json.load(open(sb_p, encoding="utf-8")).get("meta") or {})
            src += [meta.get(k) for k in ("title", "insight", "concept", "ask", "pillar")]
        except (OSError, ValueError):
            pass
    cap_p = os.path.join(folder, "caption.txt")
    if os.path.exists(cap_p):
        src += [t.lstrip("#") for t in
                re.findall(r"#[^\s#]+", open(cap_p, encoding="utf-8").read())]
    src.append(re.sub(r"^\d{4}-\d{2}-\d{2}-", "", os.path.basename(folder.rstrip("/"))))

    words: list[str] = []
    for w in re.findall(r"[가-힣]{2,}", " ".join(_plain(s) for s in src)):
        for j in JOSA:
            if len(w) > 2 and w.endswith(j):
                w = w[: -len(j)]
                break
        if len(w) < 2 or w in STOP or w.endswith(TAIL):
            continue
        words.append(w)
    # 🔴 **빈도 먼저, 길이 나중.** 여러 칸(title·insight·concept·ask)에 거듭 나온 말이
    #    그 편의 주제다. 길이만 보면 활용형이 명사를 이긴다(그래서 TAIL 로 한 번 걸렀다).
    freq = Counter(words)
    return sorted(freq, key=lambda x: (-freq[x], -len(x), x))[:6]


def expand(kws: list[str]) -> list[str]:
    """`TOPICS` 묶음에 걸리면 그 묶음의 동의어까지 검색어로 쓴다."""
    out = list(kws)
    for words in TOPICS.values():
        if any(any(k in w or w in k for w in words) for k in kws):
            out += [w for w in words if w not in out]
    return out


def _source_of(path: str) -> str:
    b = os.path.basename(path)
    return "kin" if "-kin-" in b else ("cafe" if "-cafe-" in b else "blog")


def score(text: str, src: str, hits: int, repeat: int) -> tuple[int, list[str]]:
    s, why = 0, []
    if OPEN_SCORE.search(text):
        s += 3; why.append("열린형+3")
    if DEGREE.search(text):
        s += 3; why.append("시점·정도+3")
    if PEER.search(text):
        s += 2; why.append("또래비교+2")
    w = SRC_WEIGHT.get(src, 0)
    if w:
        s += w; why.append(f"{src}+{w}")
    r = min(3, max(0, repeat - 1))
    if r:
        s += r; why.append(f"반복+{r}")
    h = min(3, hits)
    if h:
        s += h; why.append(f"키워드{hits}+{h}")
    return s, why


def mine(folder: str, root: str) -> dict:
    kws = keywords(folder)
    search = expand(kws)
    files = sorted(glob.glob(os.path.join(root, "data", "naver", "*.json")))
    dropped = {"context": 0, "ad": 0, "age": 0, "closed": 0, "clinical": 0,
               "length": 0, "notq": 0}
    rows, seen, where = [], {}, {}
    n_rows = 0
    for p in files:
        src = _source_of(p)
        try:
            data = json.load(open(p, encoding="utf-8"))
        except (OSError, ValueError):
            continue
        for row in data:
            for f in ("title", "description"):
                t = re.sub(r"<[^>]+>", "", str(row.get(f) or "")).strip()
                t = re.sub(r"\s+", " ", t)
                if not t:
                    continue
                n_rows += 1
                if not (6 <= len(t) <= 60):
                    dropped["length"] += 1; continue
                # 🔴 «질문처럼 생겼나». 지식iN 은 건너뛴다 — 구조적으로 전부 질문인데
                #    제목이 「…는데요」 사연형이라 어미 검사가 진짜 질문을 버린다.
                #    `rank-questions.py` 의 `always_question` 예외와 같은 자리다(실측).
                if src != "kin" and not looks_like_question(t):
                    dropped["notq"] += 1; continue
                if not in_context(t):
                    dropped["context"] += 1; continue
                if is_ad(t):
                    dropped["ad"] += 1; continue
                if age_out_of_range(t):
                    dropped["age"] += 1; continue
                if CLINICAL.search(t):
                    dropped["clinical"] += 1; continue
                if not any(m in t for m in OPEN_MARK):
                    dropped["closed"] += 1; continue
                key = re.sub(r"[^가-힣]", "", t)[:16]
                if not key:
                    continue
                where.setdefault(key, set()).add(os.path.basename(p))
                if key in seen:
                    continue
                seen[key] = True
                hits = sum(1 for k in search if k in t)
                rows.append({"text": t, "source": src,
                             "file": os.path.relpath(p, root), "_key": key, "_hits": hits})

    cands = []
    for r in rows:
        if r["_hits"] == 0:
            continue                       # 편과 무관한 질문은 후보가 아니다
        rep = len(where.get(r["_key"], ()))
        sc, why = score(r["text"], r["source"], r["_hits"], rep)
        cands.append({"text": r["text"], "source": r["source"], "file": r["file"],
                      "score": sc, "why": why, "repeat": rep})
    cands.sort(key=lambda c: (-c["score"], -SRC_WEIGHT.get(c["source"], 0), len(c["text"])))
    return {
        "version": 1,
        "keywords": kws,
        "corpus": {"root": root, "files": len(files), "rows": n_rows,
                   "kept": len(cands), "dropped": dropped},
        "collected": False,
        "candidates": cands[:TOP_N],
        "chosen": None,
    }
```

CLI 부분(`main()`)은 Task 3·4 에서 채운다. 지금은 최소로 둔다:

```python
def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("folder")
    ap.add_argument("--corpus-root", help="시험용 — 본 체크아웃 대신 이 경로를 읽는다")
    # 🔴 여기서 미리 받는다. Task 3 이 수집 폴백을 넣을 때 **다시 추가하지 않는다** —
    #    argparse 는 같은 플래그를 두 번 받으면 예외를 던진다.
    ap.add_argument("--no-collect", action="store_true",
                    help="후보가 부족해도 수집하지 않는다 (오프라인·시험용)")
    a = ap.parse_args()

    folder = a.folder.rstrip("/")
    if not os.path.isdir(folder):
        print(f"❌ 편 폴더가 없습니다: {folder}")
        return 2
    root = a.corpus_root or corpus_root()
    if not os.path.isdir(os.path.join(root, "data", "naver")):
        print(f"❌ 코퍼스가 없습니다: {root}/data/naver")
        print("   → 본 체크아웃에서 돌리거나 `bash scripts/collect-naver.sh` 로 먼저 모으세요")
        return 2

    out = mine(folder, root)
    p = os.path.join(folder, "caption-question.json")
    json.dump(out, open(p, "w", encoding="utf-8"), ensure_ascii=False, indent=2)
    print(f"▶ 키워드 {' · '.join(out['keywords'])}")
    print(f"   {out['corpus']['rows']}행 중 후보 {out['corpus']['kept']}개 "
          f"· 버림 {out['corpus']['dropped']}")
    for i, c in enumerate(out["candidates"]):
        print(f"  [{i}] {c['score']:2}점 ({c['source']}) {c['text']}")
        print(f"       {' · '.join(c['why'])}")
    print(f"✅ {p}")
    print("   👤 후보 하나를 해요체 한 줄로 다듬어 캡션에 넣고, "
          "`--adopt <번호> --line \"<그 줄>\"` 로 기록하세요")
    return 0


if __name__ == "__main__":
    sys.exit(main())
```

```bash
chmod +x scripts/mine-questions.py
```

- [ ] **Step 5: 시험을 돌린다**

Run: `bash scripts/mine-questions.test.sh`
Expected: 키워드·버리는 것·점수 순서·한글 경로 = PASS. 「코퍼스 없음 → 종료코드 2」도 PASS.

- [ ] **Step 6: 실제 편으로 눈으로 본다**

🔴 시험만 보고 넘어가지 않는다. 표본은 내가 만든 것이라 내 오해까지 같이 담긴다.

```bash
cd ~/dev/little-tale-marketing     # 코퍼스가 있는 곳
python3 .claude/worktrees/caption-question-mining/scripts/mine-questions.py \
        "output/drafts/2026-08-26-아직글을못읽어요"
```

Expected: 후보에 「6세 한글공부 다들 어떻게 하고 계신지…」류가 뜬다. 육아 무관·광고·임상이 안 보인다.
🔴 후보가 0~2개면 Task 3(수집 폴백)이 필요한 상태다 — 그대로 다음 태스크로 간다.

- [ ] **Step 7: 커밋**

```bash
git add scripts/mine-questions.py scripts/mine-questions.test.sh tests/fixtures/mine
git commit -m "편 하나 → 맘카페 실측 질문 후보 5개 (ADR-0144)

data/naver 8,012행에서 편 키워드로 훑어 토론성 점수 상위 5개를 근거와 함께 낸다.

코퍼스는 --git-common-dir 로 본 체크아웃에서 읽는다. data/naver 가 gitignore 라
워크트리엔 0개고, 그대로 두면 워크트리마다 자동 수집이 돌아 API 를 헛되이 때린다.
.env 가 안 따라와서 「❌만 찍고 ✅ 0장」으로 끝났던 것과 같은 병이다.

Co-Authored-By: Claude Opus 5 <noreply@anthropic.com>"
```

---

## Task 3: 부족하면 수집한다 · 키 없으면 멈춘다

**Files:**
- Modify: `scripts/mine-questions.py` (`main()`)
- Modify: `scripts/mine-questions.test.sh`

**Interfaces:**
- Consumes: Task 2 의 `mine()` `corpus_root()`
- Produces: `enough(out: dict) -> bool` · `collect(root, kws) -> bool` · CLI 플래그 `--no-collect`

- [ ] **Step 1: 시험을 더한다 (실패한다)**

`scripts/mine-questions.test.sh` 끝의 `echo; echo "합격…"` **앞에** 붙인다:

```bash
echo "── 부족하면 수집한다"
mkdir -p "$TMP/빈코퍼스/data/naver"
cp -R "$FIX/편-storyboard있음" "$TMP/2026-09-01-빈편"
cat > "$TMP/fake-collect.sh" <<'EOF'
#!/usr/bin/env bash
echo "COLLECT_CALLED $*" >> "$LT_COLLECT_LOG"
EOF
chmod +x "$TMP/fake-collect.sh"
LT_COLLECT_LOG="$TMP/collect.log" LT_COLLECT_SH="$TMP/fake-collect.sh" \
  python3 scripts/mine-questions.py "$TMP/2026-09-01-빈편" \
          --corpus-root "$TMP/빈코퍼스" >/dev/null 2>&1
if [ -f "$TMP/collect.log" ]; then ok "후보가 부족하니 수집을 불렀다"
else ng "후보가 0인데 수집을 안 불렀다"; fi
# 🔴 재귀 금지 — 수집해도 여전히 0이면 **한 번만** 부른다
N="$(grep -c COLLECT_CALLED "$TMP/collect.log" 2>/dev/null || echo 0)"
[ "$N" -le 2 ] && ok "수집을 한 번만 불렀다 (kin+cafe = 2회)" \
               || ng "수집을 $N 회 불렀다 — 재귀하고 있다"

echo "── 키가 없으면 조용히 0건이 아니다"
LT_COLLECT_LOG="$TMP/c2.log" LT_COLLECT_SH="/bin/false" \
  python3 scripts/mine-questions.py "$TMP/2026-09-01-빈편" \
          --corpus-root "$TMP/빈코퍼스" >/dev/null 2>&1
[ $? -eq 2 ] && ok "수집이 실패하면 종료코드 2" || ng "수집 실패인데 0 으로 끝났다"

echo "── --no-collect 는 수집을 안 부른다"
LT_COLLECT_LOG="$TMP/c3.log" LT_COLLECT_SH="$TMP/fake-collect.sh" \
  python3 scripts/mine-questions.py "$TMP/2026-09-01-빈편" \
          --corpus-root "$TMP/빈코퍼스" --no-collect >/dev/null 2>&1
[ ! -f "$TMP/c3.log" ] && ok "--no-collect 가 먹는다" || ng "--no-collect 인데 수집했다"
```

- [ ] **Step 2: 실패를 확인한다**

Run: `bash scripts/mine-questions.test.sh`
Expected: 「후보가 0인데 수집을 안 불렀다」 등 새 항목이 FAIL

- [ ] **Step 3: 구현한다**

`mine-questions.py` 에 더한다:

```python
def enough(out: dict) -> bool:
    c = out["candidates"]
    return len(c) >= MIN_CANDIDATES and c[0]["score"] >= MIN_TOP_SCORE


def collect(root: str, kws: list[str]) -> bool:
    """부족할 때만 부른다. 🔴 한 번만 — 재귀하지 않는다.

    🔴 키가 없거나 수집이 실패하면 **조용히 넘어가지 않는다.** CLAUDE.md §8 의
    실측 사고가 「키 없음과 모델 거부가 구분이 안 돼 ❌만 찍고 ✅ 0장으로 끝난 것」이다.
    """
    sh = os.environ.get("LT_COLLECT_SH") or os.path.join(root, "scripts", "collect-naver.sh")
    if not os.path.exists(sh) and sh != "/bin/false":
        print(f"❌ 수집기가 없습니다: {sh}")
        return False
    ok = True
    for kind in ("kin", "cafe"):
        r = subprocess.run(["bash", sh, "--keywords", *kws[:3], "--type", kind],
                           cwd=root, capture_output=True, text=True)
        if r.returncode != 0:
            print(f"❌ 수집 실패 ({kind}) — {(r.stderr or r.stdout).strip()[:200]}")
            print("   → NAVER_CLIENT_ID / NAVER_CLIENT_SECRET 가 .env 에 있는지 보세요.")
            print("     워크트리라면 `.env` 링크가 끊겼을 수 있습니다 (CLAUDE.md §8).")
            ok = False
    return ok
```

`main()` 의 `out = mine(folder, root)` 다음에 넣는다:

```python
    if not enough(out) and not a.no_collect:
        print(f"🔎 후보가 부족합니다 (후보 {len(out['candidates'])}개 · "
              f"1위 {out['candidates'][0]['score'] if out['candidates'] else 0}점) — 수집합니다")
        if not collect(root, out["keywords"]):
            return 2                      # 🔴 «조용히 0건»으로 끝내지 않는다
        out = mine(folder, root)          # 🔴 한 번만 — 재귀하지 않는다
        out["collected"] = True
```

🔴 **`--no-collect` 는 Task 2 에서 이미 받았다. 다시 추가하지 않는다** — `argparse` 는
같은 플래그를 두 번 받으면 `ArgumentError` 를 던진다. 여기서는 **쓰기만** 한다.

- [ ] **Step 4: 시험을 돌린다**

Run: `bash scripts/mine-questions.test.sh`
Expected: 전부 PASS

- [ ] **Step 5: 커밋**

```bash
git add scripts/mine-questions.py scripts/mine-questions.test.sh
git commit -m "후보가 부족하면 수집하고, 수집이 실패하면 멈춘다

키 없음과 «수요 없음»이 구분되지 않으면 사람이 잘못 읽는다.
CLAUDE.md §8 이 겪은 「❌만 찍고 ✅ 0장」과 같은 자리다.

Co-Authored-By: Claude Opus 5 <noreply@anthropic.com>"
```

---

## Task 4: 채택을 기계로 적는다 — `--adopt`

**Files:**
- Modify: `scripts/mine-questions.py`
- Modify: `scripts/mine-questions.test.sh`

**Interfaces:**
- Consumes: `caption-question.json` (Task 2)
- Produces: CLI `--adopt <index>` · `--adopt-off-corpus <이유>` · `--line <문장>` → `chosen` 을 채운다

- [ ] **Step 1: 시험을 더한다**

```bash
echo "── 채택"
cp -R "$FIX/편-storyboard있음" "$TMP/2026-09-01-채택편"
printf '어제 밤에 책을 폈어요.\n\n부모님들은 아이가 글자를 못 읽을 때 어떻게 하세요?\n' \
  > "$TMP/2026-09-01-채택편/caption.txt"
python3 scripts/mine-questions.py "$TMP/2026-09-01-채택편" --corpus-root "$CORPUS" >/dev/null 2>&1
python3 scripts/mine-questions.py "$TMP/2026-09-01-채택편" --adopt 0 \
        --line "부모님들은 아이가 글자를 못 읽을 때 어떻게 하세요?" >/dev/null 2>&1
[ $? -eq 0 ] && ok "캡션에 있는 줄은 채택된다" || ng "정상 채택이 거부됐다"

python3 scripts/mine-questions.py "$TMP/2026-09-01-채택편" --adopt 0 \
        --line "캡션에 없는 문장이에요?" >/dev/null 2>&1
[ $? -eq 2 ] && ok "캡션에 없는 줄은 거부된다" || ng "캡션에 없는 줄이 통과했다"

python3 scripts/mine-questions.py "$TMP/2026-09-01-채택편" \
        --adopt-off-corpus "사용자 리라이트" \
        --line "부모님들은 아이가 글자를 못 읽을 때 어떻게 하세요?" >/dev/null 2>&1
if [ $? -eq 0 ] && python3 - "$TMP/2026-09-01-채택편/caption-question.json" <<'PY'
import json,sys
c=json.load(open(sys.argv[1],encoding="utf-8"))["chosen"]
sys.exit(0 if c and c["index"] is None and c.get("offCorpus") else 1)
PY
then ok "탈출구(offCorpus)가 기록된다"; else ng "offCorpus 가 기록 안 됐다"; fi
```

- [ ] **Step 2: 실패를 확인한다**

Run: `bash scripts/mine-questions.test.sh` → 새 항목 FAIL

- [ ] **Step 3: 구현한다**

`argparse` 에 더한다:

```python
    ap.add_argument("--adopt", type=int, metavar="N", help="후보 N 번을 채택한다")
    ap.add_argument("--adopt-off-corpus", metavar="이유",
                    help="후보 밖에서 쓴 질문을 채택한다 — 이유를 남긴다")
    ap.add_argument("--line", help="캡션에 실제로 들어간 질문 한 줄")
```

`main()` 맨 앞(코퍼스 확인 **전**)에 채택 분기를 둔다 — 채택은 코퍼스를 안 읽는다:

```python
    if a.adopt is not None or a.adopt_off_corpus:
        return adopt(folder, a)
```

그리고:

```python
def adopt(folder: str, a) -> int:
    """채택을 기계로 적는다 — 사람이 JSON 을 손으로 고치게 하지 않는다.

    🔴 `--line` 이 `caption.txt` 안에 **실제로 있는지** 확인하고 쓴다. 손으로 적는
    계약은 낡는다 — 캡션을 고치고 여기를 안 고치면 게이트가 «맞다»고 거짓말한다.
    """
    p = os.path.join(folder, "caption-question.json")
    if not os.path.exists(p):
        print(f"❌ {p} 가 없습니다 — 먼저 후보를 뽑으세요")
        return 2
    if not a.line:
        print("❌ --line 이 필요합니다 — 캡션에 실제로 넣은 질문 한 줄")
        return 2
    cap_p = os.path.join(folder, "caption.txt")
    if not os.path.exists(cap_p):
        print(f"❌ {cap_p} 가 없습니다 — 캡션을 먼저 쓰세요")
        return 2
    cap = open(cap_p, encoding="utf-8").read()
    if a.line.strip() not in cap:
        print(f"❌ 그 줄이 캡션에 없습니다: «{a.line.strip()[:40]}»")
        print("   → 캡션에 실제로 들어간 문장을 글자까지 그대로 주세요")
        return 2
    d = json.load(open(p, encoding="utf-8"))
    if a.adopt_off_corpus:
        d["chosen"] = {"index": None, "offCorpus": a.adopt_off_corpus,
                       "line": a.line.strip()}
    else:
        if not (0 <= a.adopt < len(d.get("candidates") or [])):
            print(f"❌ 후보 번호가 범위 밖입니다: {a.adopt}")
            return 2
        d["chosen"] = {"index": a.adopt, "line": a.line.strip()}
    json.dump(d, open(p, "w", encoding="utf-8"), ensure_ascii=False, indent=2)
    print(f"✅ 채택 기록: {p}")
    return 0
```

- [ ] **Step 4: 시험을 돌린다**

Run: `bash scripts/mine-questions.test.sh` → 전부 PASS

- [ ] **Step 5: 커밋**

```bash
git add scripts/mine-questions.py scripts/mine-questions.test.sh
git commit -m "채택을 기계로 적는다 — --adopt 가 캡션과 대조한다

손으로 적는 계약은 낡는다. 캡션을 고치고 근거 파일을 안 고치면
게이트가 «맞다»고 거짓말한다.

Co-Authored-By: Claude Opus 5 <noreply@anthropic.com>"
```

---

## Task 5: 게이트 — Q1·Q2·Q3 + A2 날짜 게이트

**Files:**
- Modify: `scripts/check-comment.py` (`_q_required` 신설 · `check_caption_question` 신설 · A2 물음표 블록 `:362-370` · `main()` `:695` 부근)
- Modify: `scripts/check-comment.test.sh`
- Create: `tests/fixtures/caption/2026-09-01-pass-질문근거있음/` · `2026-09-01-fail-근거없음/` · `2026-09-01-fail-두갈래/` · `2026-09-01-pass-탈출구/`

**Interfaces:**
- Consumes: `caption-question.json` (Task 2·4)
- Produces: `_q_required(name: str) -> bool` · `check_caption_question(text: str, folder: str) -> tuple[list[str], list[str]]`

- [ ] **Step 1: 표본을 만든다**

🔴 **폴더 이름에 날짜가 있어야 한다.** Q 규칙은 날짜 없는 폴더를 면제하므로, 날짜 없는 표본으로는 시험이 **헛돈다**(CLAUDE.md §9 의 「검사기가 실패가 아니라 헛돈다」).

네 표본 모두 캡션 뼈대는 같게 두고 **질문 줄과 근거 파일만** 다르게 한다. 공통 캡션:

```
어젯밤에 아이가 그림책을 펴더니 글자는 건너뛰고 그림만 짚었어요.

솔직히 그동안은 그게 읽는 척인 줄 알았어요.

캐나다에서 아이 168명을 5년 동안 지켜본 연구가 있어요.
책을 읽어주면 뜻을 배우고, 글자를 가르치면 읽기만 가능했대요. (Sénéchal·LeFevre, Child Development, 2002)

{질문줄}

—
매일 밤 한 장, 리틀테일 (@littletale_official)
해외 아동발달 연구를 기반으로, 아이 말을 부모 말로 통역해요.

동화를 읽는 아이에서,
동화를 만드는 아이로.
Little Tale, 곧 만나요. 🌙

#육아 #한글떼기 #문해력 #그림책 #리틀테일
```

| 표본 | `{질문줄}` | `caption-question.json` |
|---|---|---|
| `2026-09-01-pass-질문근거있음` | `부모님들은 아이가 글자를 못 읽을 때 어떻게 하세요?` | `chosen = {"index":0,"line":"<그 줄>"}` |
| `2026-09-01-fail-근거없음` | 같음 | **파일 없음** |
| `2026-09-01-fail-두갈래` | `부모님들은 그냥 또 읽어주시나요, 짚어가며 가르치시나요?` | `chosen` 이 그 줄로 채워져 있음 |
| `2026-09-01-pass-탈출구` | `부모님들은 아이가 글자를 못 읽을 때 어떻게 하세요?` | `chosen = {"index":null,"offCorpus":"사용자 리라이트","line":"<그 줄>"}` |

🔴 표본마다 **고백 문장을 조금씩 다르게** 쓴다 — `cross_check()` 가 편 사이 중복(14자 이상)을 잡으므로, 네 표본을 같이 돌리면 전부 중복으로 반려된다. 첫 문단의 사물(그림책 / 학습지 / 스케치북 / 동화책)만 바꿔도 된다.

`candidates` 는 한 개면 된다:

```json
{"version":1,"keywords":["한글"],"corpus":{"root":".","files":1,"rows":7,"kept":1,
 "dropped":{"context":0,"ad":0,"age":0,"closed":0,"clinical":0,"length":0}},
 "collected":false,
 "candidates":[{"text":"6세 한글공부 다들 어떻게 하고 계신지 궁금해서요","source":"cafe",
 "file":"data/naver/x.json","score":9,"why":["열린형+3","또래비교+2","cafe+2","키워드2+2"],
 "repeat":2}],
 "chosen":{"index":0,"line":"부모님들은 아이가 글자를 못 읽을 때 어떻게 하세요?"}}
```

- [ ] **Step 2: 시험을 더한다 (실패한다)**

`scripts/check-comment.test.sh` 의 `echo "── 불합격이어야 하는 것"` 블록 뒤에 붙인다:

```bash
echo "── 착지 질문 근거 (ADR-0144 · Q_DATE 2026-08-31)"
run pass - "$FIX/2026-09-01-pass-질문근거있음"
run pass - "$FIX/2026-09-01-pass-탈출구"
run fail "Q1 caption-question.json 이 없다" "$FIX/2026-09-01-fail-근거없음"
run fail "Q3 착지 질문이 아직 «두 갈래»다" "$FIX/2026-09-01-fail-두갈래"
# 🔴 소급 면제 — 날짜 없는 옛 표본은 Q 규칙을 안 받는다. 이게 깨지면 기존 편이 전부 반려된다.
run pass - "$FIX/pass-고백캡션"
```

- [ ] **Step 3: 실패를 확인한다**

Run: `bash scripts/check-comment.test.sh`
Expected: `2026-09-01-fail-근거없음` 과 `2026-09-01-fail-두갈래` 가 **pass 로 판정** → FAIL 로 뜬다

- [ ] **Step 4: 구현한다**

`check-comment.py` 의 `_a7_required` 아래(`:171` 부근)에 더한다:

```python
# ── Q · 착지 질문 (2026-08-31 · ADR-0144) ─────────────────────────────────────
# 캡션은 두 갈래로 닫고 있었다 —「그냥 또 읽어주시나요, 짚어가며 가르치시나요?」.
# 갈림을 우리가 만들어 주면 부모가 고를 수는 있어도 자기 말을 꺼낼 자리가 좁다.
# 맘카페에는 **이미 갈려 있는 질문**이 있고, 그걸 가져온 근거가 caption-question.json 이다.
Q_DATE = "2026-08-31"


def _q_required(name: str) -> bool:
    """🔴 `_a7_required` 와 **반대로** 판정한다 — 날짜가 없으면 «면제»다.

    A7 은 캡션 본문만 보면 되지만 Q1 은 **옆에 파일이 있어야** 성립하고, 그 파일은
    파이프라인(`mine-questions.py`)만 만든다. 날짜 없는 표본·임시 폴더까지 조르면
    정상 폴더가 반려된다. 실제 편은 전부 `YYYY-MM-DD-` 로 시작하므로 손실이 없다.
    """
    m = re.match(r"(\d{4}-\d{2}-\d{2})", name)
    return bool(m) and m.group(1) >= Q_DATE


def _last_question(hook: str) -> str:
    """훅부의 **마지막 질문 줄**. 착지가 거기다."""
    qs = [l.strip() for l in hook.splitlines() if "?" in l]
    return qs[-1] if qs else ""


def check_caption_question(text: str, folder: str) -> tuple[list[str], list[str]]:
    """착지 질문이 «맘카페 실측 단일 열린 질문»인가 (ADR-0144)."""
    err: list[str] = []
    warn: list[str] = []
    name = os.path.basename(folder.rstrip("/"))
    if not _q_required(name):
        return (err, warn)

    hook = SEPARATOR.split(text.strip(), maxsplit=1)[0].strip()
    qline = _last_question(hook)

    # Q3 — 갈림 꼴 금지. 🔴 `CHOICE` 를 **극성만 뒤집어** 쓴다: 첫 댓글에서는 «있어야»
    #      하던 것이(B5 보기) 캡션 착지에서는 «없어야» 한다. 정규식을 새로 짜지 않는다 —
    #      「A하시나요, B하시나요」를 알아보는 자는 이미 실측으로 넷까지 늘려 놨다.
    if qline and CHOICE.search(qline):
        err.append("Q3 착지 질문이 아직 «두 갈래»다 — 갈림을 우리가 만들지 않는다. "
                   "맘카페에서 이미 갈리는 질문 하나로 닫는다 (ADR-0144). "
                   f"«{qline[:36]}»")

    p = os.path.join(folder, "caption-question.json")
    if not os.path.exists(p):
        err.append("Q1 caption-question.json 이 없다 — 착지 질문의 근거가 없다. "
                   "`python3 scripts/mine-questions.py <편폴더>` 로 후보를 뽑고 "
                   "`--adopt` 로 기록한다 (ADR-0144)")
        return (err, warn)
    try:
        d = json.loads(open(p, encoding="utf-8").read())
    except (OSError, ValueError) as e:
        err.append(f"Q1 caption-question.json 을 읽을 수 없다 — {e}")
        return (err, warn)

    chosen = d.get("chosen")
    if not chosen or not chosen.get("line"):
        err.append("Q1 caption-question.json 의 `chosen` 이 비었다 — 후보만 뽑고 "
                   "고르지 않았다. `--adopt <번호> --line \"<그 줄>\"`")
        return (err, warn)

    line = str(chosen["line"]).strip()
    if line not in text:
        err.append(f"Q1 `chosen.line` 이 캡션에 없다 — 캡션을 고치고 근거를 안 고쳤다. "
                   f"«{line[:36]}»")

    if chosen.get("index") is None:
        why = chosen.get("offCorpus") or "이유 없음"
        warn.append(f"Q1 후보 밖에서 쓴 질문이다 ({why}) — 통과시키되 기록으로 남긴다. "
                    f"자주 뜨면 채굴 쪽(키워드·점수)이 편을 못 따라가고 있다는 뜻이다")

    if line and not any(m in line for m in ("어떻게", "언제", "어디까지", "어떤", "무엇", "뭘")):
        warn.append(f"Q2 착지 질문이 열린형이 아니다 — 「어떻게/언제」로 물어야 답이 "
                    f"「네」로 안 닫힌다. «{line[:36]}»")
    return (err, warn)
```

A2 물음표 블록(`:362-370`)을 날짜로 가른다:

```python
        # 물음표 — 「묻는」 것만 센다 (따옴표 안의 인용은 장면이다)
        # 🔴 2026-08-31 (ADR-0144): 착지가 **단일 열린 질문**이 되면서 1~2개 → 1개다.
        #    옛 편·날짜 없는 표본은 그대로 1~2개로 본다 (소급 면제).
        n_ask = _asking_marks(hook)
        cap_ask = 1 if _q_required(name) else 2
        if n_ask == 0:
            err.append("A2 캡션이 질문으로 착지하지 않는다 — 훅부는 "
                       "「부모님들은 ~ 어떻게 하세요?」로 닫는다")
        elif n_ask > cap_ask:
            err.append(f"A2 묻는 물음표가 {n_ask}개 — {cap_ask}개다. "
                       f"묻는 게 둘이면 어디에 답할지 몰라서 아무도 답을 안 단다")
```

`main()` 의 `e2, w2 = check_caption_research(_cap, d)` 다음에 한 줄 더한다:

```python
            e3, w3 = check_caption_question(_cap, d)
            e += e3
            w += w3
```

- [ ] **Step 5: 시험을 돌린다**

Run: `bash scripts/check-comment.test.sh`
Expected: 전부 PASS — 특히 `pass-고백캡션`(날짜 없음)이 계속 통과해야 한다

- [ ] **Step 6: 커밋**

```bash
git add scripts/check-comment.py scripts/check-comment.test.sh tests/fixtures/caption
git commit -m "착지 질문은 근거가 있어야 하고 갈림이 아니어야 한다 (ADR-0144)

Q1 근거 파일 · Q2 열린형(경고) · Q3 갈림 꼴 금지 · A2 물음표 1개.

CHOICE 정규식을 지우지 않고 **극성만 뒤집어** 쓴다 — 첫 댓글에서 «있어야»
하던 것이 캡션 착지에서는 «없어야» 한다. 「A하시나요, B하시나요」를 알아보는
자는 이미 실측으로 넷까지 늘려 놨다.

Q 규칙은 날짜 없는 폴더를 면제한다 — A7 과 반대다. Q1 은 옆에 파일이
있어야 성립하는데 그 파일은 파이프라인만 만든다.

Co-Authored-By: Claude Opus 5 <noreply@anthropic.com>"
```

---

## Task 6: 문서 · ADR-0144 · 계약 표 · 스킬 배선

**Files:**
- Modify: `docs/CAPTION-COMMENT.md` (`:30` · `:36` 부근 · `:121` · `:504` · §5 G3 · §8)
- Create: `docs/decisions/0144-caption-question-from-mom-cafe.md`
- Modify: `scripts/check-harness.py` (`CONTRACTS`)
- Modify: `.claude/skills/make-reel/SKILL.md` (Phase 6-5) · `.claude/skills/make-cardnews/SKILL.md`

**Interfaces:**
- Consumes: Task 2·5 의 파일명과 명령
- Produces: 문서 권위 — 이후 캡션 작업은 여기를 읽는다

- [ ] **Step 1: `docs/CAPTION-COMMENT.md` 를 고친다**

| 자리 | 지금 | 바꿈 |
|---|---|---|
| `:30` | `<질문 한 줄 — 두 갈래 · 물음표 1~2개>` | `<질문 한 줄 — 열린형 · 물음표 1개 · 맘카페 실측>` |
| `:36` 부근 | 「갈림을 **물음표로 갈라 써도 된다** —「바로 아니라고 하시나요? 먼저 이유를 물어보시나요?」」 | 삭제하고 아래 문단으로 교체 |
| `:121` | 「🔴 **캡션 질문과 착지 질문의 갈림이 같아야 한다.**」 문단 | 삭제 |
| `:504` | 체크리스트 「물음표 1~2개」 | 「물음표 1개 · `caption-question.json` 있음」 |

`:36` 자리에 넣을 문단:

```markdown
- 🔴 **갈림을 우리가 만들지 않는다** (2026-08-31 · [ADR-0144](../../decisions/0144-caption-question-from-mom-cafe.md)).
  옛 규격은 두 갈래였다 —「그냥 또 읽어주시나요, 짚어가며 가르치시나요?」. 부모가 고를 수는
  있어도 **자기 말을 꺼낼 자리가 좁다.** 이제는 맘카페에서 **이미 갈리고 있는** 질문 하나로 닫는다.
  근거는 `caption-question.json` 에 남고 `check-comment.py` 가 본다(Q1·Q3).
  후보는 `python3 scripts/mine-questions.py <편폴더>` 가 낸다.
- **열린형으로 묻는다** —「어떻게」·「언제」·「어디까지」. 「~해도 되나요?」는 답이 한 글자로
  닫혀서 «못 한 말»이 안 나온다 (G5 가 투표를 폐지한 것과 같은 계열이다).
```

§5 G3 의 «왜» 칸을 고친다:

```markdown
| G3 | **「궁금해요」로 닫기** | 질문이 아니라 인사다. 🔴 옛 근거였던 「보기를 깔아야 답이 온다」는 폐기 — **맘카페에서 실제로 갈리는 질문**이어야 답이 온다 (ADR-0144) |
```

§8 배선 표에 두 줄 더한다:

```markdown
| **착지 질문의 근거** | [ADR-0144](../../decisions/0144-caption-question-from-mom-cafe.md) — 후보는 `scripts/mine-questions.py`, 계약은 `output/drafts/{slug}/caption-question.json`, 검사는 `check-comment.py` Q1~Q3 |
| 원천 코퍼스 | `data/naver/` (지식iN·맘카페·블로그 · `collect-naver.sh` 가 모은다) — 🔴 gitignore 라 워크트리엔 없다. 채굴기가 `--git-common-dir` 로 본 체크아웃을 읽는다 |
```

- [ ] **Step 2: ADR-0144 를 쓴다**

Create `docs/decisions/0144-caption-question-from-mom-cafe.md`. 이 레포의 다른 ADR 형식을 따른다(`ls docs/decisions/ | tail -3` 로 최근 것을 보고 맞춘다). 담을 것:

- **맥락** — 캡션 착지가 두 갈래였다. 실측 5편 전부 같은 꼴. 갈림을 우리가 만들어 주니 부모가 자기 말을 꺼낼 자리가 좁다. 원천(`data/naver` 128파일·8,012행)과 `rank-questions.py` 는 이미 있었고, 없던 건 그걸 «편»에 붙이는 조각이다.
- **결정** — ① 캡션 착지는 **단일 열린 질문** ② 그 질문은 **맘카페 실측**에서 온다 ③ 근거를 `caption-question.json` 에 남기고 기계가 본다 ④ 다듬는 건 사람·AI (반자동 — 사용자 확정)
- **갈음** — ADR-0074 의 캡션 골격 중 «두 갈래 · 물음표 1~2개» 조항. 「캡션 질문과 착지 질문의 갈림이 같아야 한다」는 **대상이 없어져서** 함께 폐기(최근 storyboard 4편에 `choices` 0개).
- **안 바꾸는 것** — 착지 카드 문법(`check-storyboard.py` `CHOICES_N=2`) · 토론형 카드뉴스의 `fork`(ADR-0022) · 첫 댓글 B5 «보기»(옛 편에만 있다)
- **되돌리는 조건** — 댓글 수가 두 갈래 시절보다 낮게 유지되면. 판정 일정과 표본은 `docs/SCORECARD.md` 규격을 따른다.

- [ ] **Step 3: `CONTRACTS` 에 등록한다**

`scripts/check-harness.py` 의 `CONTRACTS` 리스트에 더한다:

```python
    {
        "art": "caption-question.json",
        "writers": ["mine-questions.py"],
        "readers": ["check-comment.py"],
        "why": "캡션 착지 질문의 근거 — 맘카페 실측 후보와 채택 기록 (ADR-0144). "
               "쓰는 쪽이 사라지면 게이트(Q1)가 «실패»가 아니라 **모든 편을 반려**하고, "
               "읽는 쪽이 사라지면 근거 없는 질문이 조용히 통과한다.",
    },
```

- [ ] **Step 4: 스킬에 명령 한 줄을 넣는다**

`.claude/skills/make-reel/SKILL.md` Phase 6-5 의 코드 블록을 고친다:

```bash
python3 scripts/make-srt.py         output/drafts/{slug}
python3 scripts/mine-questions.py   output/drafts/{slug}    # ← 착지 질문 후보 (ADR-0144)
python3 scripts/make-caption.py     output/drafts/{slug}
```

그 아래 표에 행을 더한다:

```markdown
| `caption-question.json` | 착지 질문 후보 + 채택 근거 | 🔴 후보 하나를 **해요체 한 줄로 다듬어** 캡션에 넣고 `--adopt <번호> --line "<그 줄>"` 로 기록한다 (ADR-0144) |
```

`.claude/skills/make-cardnews/SKILL.md` 의 캡션 국면(`caption.txt` 를 만들라고 적힌 자리 · `:439` 부근)에도 같은 명령과 한 줄 설명을 넣는다.

- [ ] **Step 5: 하네스 검사를 돌린다**

Run: `python3 scripts/check-harness.py`
Expected: `caption-question.json` 이 표에 있고 쓰는 쪽·읽는 쪽이 다 잡힌다. 「표에 없다」 경고가 안 뜬다.

- [ ] **Step 6: 커밋**

```bash
git add docs/CAPTION-COMMENT.md docs/decisions/0144-caption-question-from-mom-cafe.md \
        scripts/check-harness.py .claude/skills/make-reel/SKILL.md \
        .claude/skills/make-cardnews/SKILL.md
git commit -m "ADR-0144 — 갈림은 우리가 만들지 않는다

캡션 착지는 단일 열린 질문이고, 그 질문은 맘카페 실측에서 온다.
ADR-0074 의 «두 갈래» 조항을 갈음한다. 「착지 질문과 갈림이 같아야 한다」는
대상이 없어져서 함께 폐기한다 — 최근 storyboard 4편에 choices 가 0개다.

Co-Authored-By: Claude Opus 5 <noreply@anthropic.com>"
```

---

## Task 7: 전수 회귀 · `ship-check.sh` 배선

**Files:**
- Modify: `scripts/ship-check.sh`
- Create: `docs/audits/2026-08-31-caption-gate-baseline.md` (전수 결과가 0건이 아닐 때만)

**Interfaces:**
- Consumes: Task 5 의 게이트
- Produces: 인계 전 한 명령이 캡션을 본다

- [ ] **Step 1: 기존 편 전수로 피해를 잰다**

🔴 **강도를 정하기 전에 센다.** 「깨끗하겠지」로 하드 게이트를 붙이면 큐가 멈춘다.
🔴 편 폴더가 전부 한글이라 `for f in $(...)` 를 쓰지 않는다 — glob 을 파이썬이 푼다.

```bash
cd ~/dev/little-tale-marketing     # 실제 편이 있는 곳
python3 .claude/worktrees/caption-question-mining/scripts/check-comment.py \
        'output/drafts/*' 2>&1 | tee /tmp/capgate.$$.txt | tail -3
grep -c '^❌' /tmp/capgate.$$.txt
```

Expected: 실패 편 수가 숫자로 나온다. 이 숫자가 다음 단계를 가른다.

- [ ] **Step 2: 결과에 따라 강도를 정한다**

**실패 0편이면** — 하드 게이트로 붙인다. `scripts/ship-check.sh` 의 `check-deleted.py` 블록(`:587` 부근) 옆에 같은 꼴로 넣는다:

```bash
# ── 캡션·착지 질문 (ADR-0144) ────────────────────────────────────────────────
# 🔴 2026-08-31 까지 이 게이트는 **인계 전 한 명령에 없었다.** 캡션 규격이 스킬 문서에만
#    적혀 있어서, 규칙은 있는데 기계가 한 줄도 없는 상태였다 (CLAUDE.md §6·§8 이 두 번
#    경고한 바로 그 모양이다).
if OUT="$(python3 "$ROOT/scripts/check-comment.py" "$DIR" 2>&1)"; then
  :
else
  bad "캡션 규격 위반"
  printf '%s\n' "$OUT" | sed 's/^/      /'
fi
```

**실패가 있으면** — `--warn-only` 로 붙이고 남은 위반을 보고서로 낸다. `bad` 대신:

```bash
if ! OUT="$(python3 "$ROOT/scripts/check-comment.py" --warn-only "$DIR" 2>&1)"; then
  echo "   🔺 캡션 규격 경고 — 고치는 건 별건입니다 (docs/audits/2026-08-31-caption-gate-baseline.md)"
  printf '%s\n' "$OUT" | sed 's/^/      /'
fi
```

그리고 `docs/audits/2026-08-31-caption-gate-baseline.md` 에 **편 이름과 위반 이유만** 적는다(고치지 않는다 — 감사는 파일을 고치지 않는다, PRINCIPLES P8).

- [ ] **Step 3: 실제 편 하나로 끝까지 돌려본다**

```bash
cd ~/dev/little-tale-marketing
D="output/drafts/2026-08-26-아직글을못읽어요"
python3 .claude/worktrees/caption-question-mining/scripts/mine-questions.py "$D"
# 후보를 눈으로 보고 하나를 골라 캡션의 마지막 질문 줄을 그 결로 고친 뒤:
python3 .claude/worktrees/caption-question-mining/scripts/mine-questions.py "$D" \
        --adopt <번호> --line "<캡션에 넣은 그 줄>"
python3 .claude/worktrees/caption-question-mining/scripts/check-comment.py "$D"
```

Expected: `✅`. 🔴 이 편은 08-26 이라 Q 규칙 면제 대상이다 — **면제인데도 근거 파일이 있으면 검사한다**(「소급 면제는 면제지 강제가 아니다」). 검사가 도는지 확인하려면 표본을 09-01 이름으로 복사해 한 번 더 돌린다.

- [ ] **Step 4: 시험 전부를 돌린다**

```bash
cd .claude/worktrees/caption-question-mining
bash scripts/rank-questions.test.sh      # 본 체크아웃에서 돌려야 뜻이 있다
bash scripts/mine-questions.test.sh
bash scripts/check-comment.test.sh
python3 scripts/check-harness.py
```

Expected: 전부 통과. 🔴 하나라도 «건너뜁니다»로 끝나면 그 시험은 **헛돈 것**이다 — 왜 건너뛰었는지 보고 고친다.

- [ ] **Step 5: 커밋하고 끝낸다**

```bash
git add scripts/ship-check.sh
[ -f docs/audits/2026-08-31-caption-gate-baseline.md ] && git add docs/audits/2026-08-31-caption-gate-baseline.md
git commit -m "인계 전 한 명령이 캡션을 본다

ship-check.sh 가 check-comment.py 를 안 불렀다(실측 0회). 캡션 규격이
스킬 문서에만 있어서 규칙에 기계가 한 줄도 없는 상태였다 — CLAUDE.md
§6·§8 이 두 번 경고한 모양 그대로다.

Co-Authored-By: Claude Opus 5 <noreply@anthropic.com>"

./scripts/branch-finish.sh      # 🔴 로컬 커밋은 «끝»이 아니다 (절대룰 8)
```

---

## 자가검토 결과

**스펙 대조** — §5 → Task 1 · §6 → Task 2·3 · §6-7 → Task 4 · §7 → Task 2·4 · §8 → Task 5 · §8-4·8-5 → Task 6 · §9 → Task 6·7 · §11 T0~T14 → 아래 표. 빠진 절 없음.

| 스펙 T | 어느 태스크 |
|---|---|
| T0 | Task 1 Step 2·6 |
| T1 | Task 1 (옮긴 함수가 그대로 도는지는 T0 골든이 덮는다) |
| T2·T3·T4·T13 | Task 2 Step 2 |
| T5·T6 | Task 3 Step 1 |
| T7 | Task 2 Step 2 (「코퍼스 없음 → 종료코드 2」) |
| T8 | Task 4 Step 1 |
| T9 | Task 5 Step 2 (`fail-두갈래`) |
| T10 | Task 5 Step 2 (`fail-근거없음`) |
| T11 | Task 5 Step 2 (`pass-탈출구`) |
| T12 | Task 5 Step 2 (`pass-고백캡션` — 날짜 없음) |
| T14 | Task 7 Step 1 |

**이름 일치** — `corpus_root()` `keywords()` `expand()` `score()` `mine()` `enough()` `collect()` `adopt()` `_q_required()` `_last_question()` `check_caption_question()` 이 정의된 태스크와 쓰이는 태스크에서 같은 철자다. 상수 `TOP_N` `MIN_CANDIDATES` `MIN_TOP_SCORE` `Q_DATE` `SRC_WEIGHT` `OPEN_MARK` `OPEN_SCORE` `DEGREE` `PEER` `CLINICAL` 동일.

**빈칸 없음** — 「적절히 처리」·「TBD」·「Task N 과 비슷하게」 없음. 코드가 필요한 자리는 코드로 적었다.
