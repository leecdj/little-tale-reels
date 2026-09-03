# 하네스 결합 계약 구현 계획

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** `check-harness.py` 가 «파일을 쓰는 쪽 ↔ 읽는 쪽» 말고도 **결합이 갈라지는 나머지 갈래**를 보게 한다 — 한 결정을 나눠 가진 자리 · 캐시 무효화 · 파생물 재파생.

**Architecture:** 새 스크립트를 만들지 않는다. `check-harness.py` 에 계약을 더하고, 각 계약은 **등록표 + 순회**라는 기존 모양(`COMPOSE_CHAIN`·`STANDALONE_CHECKERS`)을 그대로 따른다. 판정은 소스에서 하고 픽셀·런타임으로 안 내려간다.

**Tech Stack:** Python 3 (표준 라이브러리만) · bash 3.2 호환 시험(`scripts/check-harness.test.sh`)

**Spec:** https://claude.ai/code/artifact/3f51fc92-21cd-48f8-822f-6d91e81321cf — 2026-09-03 하루치 실측 11건과 네 갈래 분류.

## 🔴 이 계획은 설계 중에 한 번 뒤집혔다

초안은 Phase 1 을 «안 불리는 검사기(B갈래)»로 시작했다. 동료 세션이 **이미 심었다고 알려 왔다** — `C9` / ADR-0241, 그쪽 브랜치 `claude/reels-part-2-production-4ca980`. 읽어 보니 내 초안보다 낫다:

- `STANDALONE_CHECKERS` 허용목록에 **«왜 손으로 부르는가»를 이유와 함께** 적게 한다. 이유 없는 허용목록은 그냥 «다 통과»가 된다
- 내가 밟았을 함정을 이미 고쳤다 — 첫 판이 `.md` 를 같이 뒤져서 **문서에 이름만 적힌 것을 «배선»으로 셌고**, 그래서 `check-css.py`·`check-profile.py` 가 거짓 통과했다. 만들자마자 자기가 고치려던 병에 걸렸던 것이다

**그래서 B갈래는 이 계획에서 뺐다.** 중복 구현이 제일 비싸다(CLAUDE.md §5). 남은 것은 C갈래와 A갈래다.

## Global Constraints

- **bash 3.2 에서 돈다** — `mapfile -d`·`declare -A`·빈 배열 확장(`"${A[@]}"` under `set -u`) 금지 (CLAUDE.md §11)
- **전수 순회는 한글 경로 안전하게** — `git ls-files` 를 루프에 그대로 쓰면 한글 경로를 건너뛰고 「0건 ✓」로 거짓 보고한다. 편 폴더가 전부 한글이라 이 병이 **항상** 난다 (CLAUDE.md §9). `-z`(NUL)로 받고 `$(...)` 에 담지 않는다
- **규칙 번호는 받는다** — `./scripts/rule-claim.sh C` (ADR-0193). 🔴 지금 `C1`~`C9` 가 쓰인다 (`C9` 는 동료 세션 것)
- **머리글 형식** — `# ── CNN. <제목> ── (신설일 · ADR-NNNN)`. 제목이 있어야 `C8` 이 «같은 규칙의 둘째 자리»와 «남의 번호를 밟은 새 규칙»을 가른다
- **검사기를 바꾸면 짝 시험을 같이 바꾼다** — `scripts/check-harness.test.sh` (`premerge-check` 가 요구한다)
- **경고와 반려를 가른다** — 사람이 판단할 여지가 있으면 경고다. 헛도는 게이트는 없는 게이트보다 나쁘다
- **없는 ADR 번호를 커밋 메시지에 인용하지 않는다** — `check-adr-citations.py` 가 하드 실패시킨다

## 선행 조건

🔴 **동료 세션의 브랜치가 main 에 닿은 뒤 시작한다.** `C9`(게이트 배선)·`.anchor.src`·`CUT_RECIPE` 가 전부 거기 있고, 이 계획은 그 위에 얹는다. 먼저 시작하면 같은 파일에서 충돌한다.

```bash
git fetch origin && git log --oneline -1 origin/main
git show origin/main:scripts/check-harness.py | grep -c "check_gate_wiring"   # 1 이어야 시작
```

## 이 계획이 하지 않는 것

**D갈래(「한 이름에 건 판정」)를 일반 검사로 만들지 않는다.** `_adults = 밀리가 아니면 전부` 같은 줄은 **쓸 때는 참말**이고 캐스트가 늘어야 거짓이 된다. 「이 상수가 저 표와 같은 목록인가」는 사람만 아는 연결이다. 동료 세션도 같은 결론이다.

🔺 **다만 D 를 «찾는» 법은 Phase 3 에서 한 번 시험한다** — 동료 세션 제안: 주석에 「~면 ~된다」로 **실패 조건을 적어 두고 그 조건을 재는 코드가 없는** 자리. 실측 근거가 있다: `fit-to-voice.py` 는 「실측이 0 에 가까우면 두 조각이 이어 들린다」를 적어 두고 아무것도 안 했고, `gate-clips.sh` 는 「«확인하라»로 적힌 규칙은 두 번 안 지켜졌다」를 적어 두고 **세 번째를 당했다.**

---

## Phase 1 — 한 결정을 나눠 가진 자리 (C갈래)

### Task 1: 짝 등록표와 검사

**실측 근거:** 자막 줄바꿈이 실물(`reel-frame.html` → `brCap`)과 미리보기(`storyboard.html` → 브라우저 자동 줄바꿈) 두 곳에서 따로 정해졌다. **사용자가 승인 화면에서 본 것이 나갈 것과 달랐다.** 같은 파일 머리글이 2026-08-21 에 같은 사고를 이미 적어 뒀는데 새 함수가 실물에만 들어갔다 — **주석은 강제하지 못한다** (ADR-0221).

**Files:**
- Modify: `scripts/check-harness.py` — `PAIRED_DECISIONS` 표 + `check_paired_decisions()` + `main()` 절 추가
- Modify: `scripts/check-harness.test.sh`

**Interfaces:**
- Produces: `check_paired_decisions(root, fails, notes, rows=None) -> None` — `fails` 에 쓴다(**반려**). `rows` 는 시험 주입용

- [ ] **Step 1: 규칙 번호를 받는다**

```bash
./scripts/rule-claim.sh C
```

아래 `C10` 은 예상값이다. **받은 번호를 쓴다.**

- [ ] **Step 2: 실패하는 시험을 쓴다**

`scripts/check-harness.test.sh` 의 마지막 판정 줄 **앞에** 붙인다:

```bash
echo "▶ C10 — 한 결정을 나눠 가진 자리"
OUT="$(python3 - <<'PY'
import importlib.util, os, tempfile
spec = importlib.util.spec_from_file_location("ch", "scripts/check-harness.py")
ch = importlib.util.module_from_spec(spec); spec.loader.exec_module(ch)
d = tempfile.mkdtemp()
os.makedirs(os.path.join(d, "brand", "templates"))
def w(rel, body): open(os.path.join(d, rel), "w", encoding="utf-8").write(body)
w("brand/shared.js", "function brCap(s){return s}\n")
w("brand/templates/a.html", "<script>brCap(esc(t))</script>\n")
w("brand/templates/b.html", "<script>esc(t)</script>\n")
rows = [{"what": "시험용", "owner": "brand/shared.js", "symbol": "function brCap",
         "consumers": ["brand/templates/a.html", "brand/templates/b.html"],
         "call": "brCap(", "why": "시험"}]
fails, notes = [], []
ch.check_paired_decisions(d, fails, notes, rows=rows)
print("FAILS", len(fails)); print("\n".join(fails))
PY
)"
t "C10 짝을 잃은 소비자를 짚는다" "$OUT" "b\.html"
t "C10 반려로 올라간다"          "$OUT" "FAILS 1"
if echo "$OUT" | grep -q "a\.html"; then
  echo "  ✗ C10 멀쩡한 소비자를 짚었다"; FAIL=1
else
  echo "  ✓ C10 멀쩡한 소비자는 안 짚는다"
fi
```

- [ ] **Step 3: 시험이 실패하는지 본다**

```bash
bash scripts/check-harness.test.sh 2>&1 | tail -6
```

기대: `AttributeError: module 'ch' has no attribute 'check_paired_decisions'`.

- [ ] **Step 4: 최소 구현을 쓴다**

`scripts/check-harness.py` 의 `check_gate_wiring()` 정의 **뒤에** 붙인다:

```python
# ── C10. 한 결정을 나눠 가진 자리 ── (2026-09-03 신설 · ADR-????) ────────────
# 🔴 ⑥(합성 경로 계약)과 같은 모양이다 — «등록된 자리끼리 같은가»를 본다. 다만 ⑥은
#    합성 체인 하나만 알고, 결합은 그 자리 말고도 갈라진다.
# 🔴 실측(2026-09-03): 자막 줄바꿈이 실물(`reel-frame.html` → brCap)과 승인
#    미리보기(`storyboard.html` → 브라우저 자동 줄바꿈) 두 곳에서 따로 정해졌다.
#    같은 대사가 실물에서는 「엄마가 보면 / 내 놀이가 아니게 돼」인데 승인 화면에서는
#    「…아니게 / 돼」로 한 어절을 흘렸다 — **사용자가 승인한 것과 나갈 것이 달랐다.**
#    그리고 `reel-frame.js` 머리글이 2026-08-21 에 **같은 사고를 이미 적어 뒀다.**
#    그 뒤 새 함수가 실물에만 들어갔다 — 주석은 규칙을 강제하지 못한다.
# 🔴 **사람이 등록해야 하므로 완전하지 않다.** 등록 안 된 짝은 여전히 갈린다.
#    완전한 척하지 않는 것이 이 설계의 값이다 — 헛도는 게이트가 없는 게이트보다 나쁘다.
PAIRED_DECISIONS = [
    {"what": "자막 줄바꿈",
     "owner": "brand/reel-frame.js", "symbol": "function brCap",
     "consumers": ["brand/templates/reel-frame.html",
                   "brand/templates/storyboard.html"],
     "call": "brCap(",
     "why": "미리보기가 브라우저 자동 줄바꿈에 맡겨 승인 화면과 산출물이 갈렸다 (ADR-0221)"},
]


def check_paired_decisions(root, fails, notes, rows=None):
    """한 결정을 나눠 가진 자리가 **같은 것을 부르는가**."""
    for row in (PAIRED_DECISIONS if rows is None else rows):
        op = os.path.join(root, row["owner"])
        if not os.path.exists(op):
            fails.append("C10 %s — 주인 파일이 없다: %s" % (row["what"], row["owner"]))
            continue
        if row["symbol"] not in open(op, encoding="utf-8", errors="ignore").read():
            fails.append("C10 %s — 주인이 «%s» 를 잃었다 (%s). %s"
                         % (row["what"], row["symbol"], row["owner"], row["why"]))
            continue
        missing = []
        for c in row["consumers"]:
            cp = os.path.join(root, c)
            if not os.path.exists(cp):
                missing.append(c + " (파일 없음)")
            elif row["call"] not in open(cp, encoding="utf-8", errors="ignore").read():
                missing.append(c)
        if missing:
            fails.append("C10 %s — 이 자리가 «%s» 를 안 부른다: %s. 한 결정을 두 곳이 "
                         "따로 내리면 **승인한 것과 나가는 것이 갈린다.** %s"
                         % (row["what"], row["call"], " · ".join(missing), row["why"]))
        else:
            notes.append("   ✓ C10 %s — 주인 1 · 소비자 %d 가 같은 것을 탄다"
                         % (row["what"], len(row["consumers"])))
```

`main()` 에서 `check_gate_wiring` 절 **뒤에** 붙인다:

```python
    print("▶ ⑨ 짝 계약 — 한 결정을 나눠 가진 자리가 같은 것을 부르나")
    check_paired_decisions(root, fails, notes)
    print("\n".join(notes)); notes.clear()
```

- [ ] **Step 5: 시험과 레포가 둘 다 통과하는지 본다**

```bash
bash scripts/check-harness.test.sh 2>&1 | tail -8
python3 scripts/check-harness.py 2>&1 | grep -A3 "⑨"
```

기대: 시험 3건 ✓ · 지금 레포는 `✓ C10 자막 줄바꿈 — 주인 1 · 소비자 2`.

- [ ] **Step 6: 🔴 회귀 확인 — 실제 사고를 재현한다**

```bash
cp brand/templates/storyboard.html /tmp/sb-backup.html
sed -i '' 's/brCap(esc(capText))/esc(capText)/g' brand/templates/storyboard.html
python3 scripts/check-harness.py 2>&1 | grep "C10"
cp /tmp/sb-backup.html brand/templates/storyboard.html
python3 scripts/check-harness.py 2>&1 | grep "C10"
```

기대: 되돌리기 **전**에 반려가 뜨고, **후**에 `✓` 로 돌아온다. **이 단계가 이 계약의 존재 이유다** — 안 뜨면 헛도는 게이트라 심을 값이 없다.

- [ ] **Step 7: 커밋**

```bash
git add scripts/check-harness.py scripts/check-harness.test.sh
git commit -m "한 결정을 나눠 가진 자리를 등록표로 묶는다 (C10)" -- scripts/check-harness.py scripts/check-harness.test.sh
```

**성공 기준**
1. 시험 3건 통과 (짚는다 · 반려로 올라간다 · 멀쩡한 건 안 짚는다)
2. **Step 6 에서 반려가 실제로 떴다가 되돌리면 사라진다**
3. 지금 레포는 통과한다 (오탐 0)

---

### Task 2: 등록표에 자리를 더 채운다

**Files:**
- Modify: `scripts/check-harness.py` — `PAIRED_DECISIONS`

- [ ] **Step 1: 후보를 찾는다**

「같아야 한다」를 **주석으로만** 적어 둔 자리를 센다:

```bash
grep -rn "같은 함수\|같아야 한다\|같은 규칙\|한 벌\|원본은\|정본은\|복사본" \
  brand/*.js brand/templates/*.html scripts/*.sh scripts/*.py 2>/dev/null | head -25
```

- [ ] **Step 2: 등록 조건 셋으로 거른다**

하나라도 아니면 **넣지 않는다** — 헛도는 게이트가 된다.

1. 주인이 한 곳에 있다 (함수·상수·파일)
2. 소비자가 둘 이상이고 **파일로 특정된다**
3. 소비자가 주인을 부르는지를 **문자열 하나로** 판정할 수 있다

- [ ] **Step 3: 넣고 항목마다 회귀 확인한다**

Task 1 Step 6 과 같은 방식. 부르는 자리를 지웠을 때 반려가 안 뜨면 **그 항목은 뺀다.**

- [ ] **Step 4: 커밋**

```bash
git commit -m "짝 등록표에 자리를 더 채운다" -- scripts/check-harness.py
```

**성공 기준**
1. 넣은 항목마다 회귀 확인이 통과했다
2. 지금 레포는 여전히 통과한다
3. 🔴 **못 넣은 후보를 이유와 함께 적었다** (`PAIRED_DECISIONS` 위 주석) — 다음 사람이 같은 후보를 다시 검토하지 않게

---

## Phase 2 — 파생물이 옛것이 되는 자리 (A갈래)

🔴 **A갈래는 두 모양이다.** 동료 세션이 실측으로 갈라 줬다 — 같은 갈래로 묶으면 처방이 안 맞는다.

| 모양 | 무엇이 낡나 | 무효화 방식 | 실물 |
|---|---|---|---|
| **A-1 캐시** | 입력이 바뀌었는데 산출물이 그대로 | 지문을 **키에 섞는다** | `CUT_RECIPE` (음성 줄 파일) |
| **A-2 재파생** | 원본이 다시 만들어졌는데 파생물이 그대로 | 원본이 새것이면 **따라 만든다** | `.anchor.src` (편 화풍 앵커) |

**A-2 가 더 고약하다** — 앵커는 캐시가 아니라 **참조 입력**이라 「낡았나」를 물을 자리조차 없었다. 게다가 프롬프트 규약이 「앵커가 글로 쓴 지시를 이긴다」라 **틀린 앵커가 옳은 지시를 이겼다.** 같은 그림을 세 번 반려당하고서야 드러났다(과금 3회).

### Task 3: A-1 — 등록된 캐시의 키가 «만드는 법»을 담는가

**실측 근거:** 음성 줄 파일의 캐시 키가 TTS 호출 조건만 담고 «어떻게 자르는가»를 안 담았다. 자르기 코드를 고치고 **두 번 돌렸는데 줄 파일이 한 번도 안 다시 써졌다** — 코드는 새것, 산출물은 옛것, 로그는 초록.

**Files:**
- Modify: `scripts/check-harness.py` — `CACHE_KEYS` 표 + `check_cache_keys()` + `main()` 절
- Modify: `scripts/check-harness.test.sh`

**Interfaces:**
- Produces: `check_cache_keys(root, fails, notes, rows=None) -> None` — `fails` 에 쓴다(**반려**)

- [ ] **Step 1: 규칙 번호를 받는다**

```bash
./scripts/rule-claim.sh C
```

- [ ] **Step 2: 실패하는 시험을 쓴다**

```bash
echo "▶ C11 — 캐시 키가 만드는 법을 담나"
OUT="$(python3 - <<'PY'
import importlib.util, os, tempfile
spec = importlib.util.spec_from_file_location("ch", "scripts/check-harness.py")
ch = importlib.util.module_from_spec(spec); spec.loader.exec_module(ch)
d = tempfile.mkdtemp(); os.makedirs(os.path.join(d, "scripts"))
def w(rel, body): open(os.path.join(d, rel), "w", encoding="utf-8").write(body)
w("scripts/gen-good.py", 'KEY = "ONETAKE|%s|%s|%s" % (voice, CUT_RECIPE, take)\n')
w("scripts/gen-bad.py",  'KEY = "ONETAKE|%s|0|%s" % (voice, take)\n')
rows = [{"what": "좋은 것", "producer": "scripts/gen-good.py", "recipe": "CUT_RECIPE", "why": ""},
        {"what": "나쁜 것", "producer": "scripts/gen-bad.py",  "recipe": "CUT_RECIPE", "why": ""}]
fails, notes = [], []
ch.check_cache_keys(d, fails, notes, rows=rows)
print("FAILS", len(fails)); print("\n".join(fails))
PY
)"
t "C11 지문 없는 캐시를 짚는다" "$OUT" "나쁜 것"
t "C11 하나만 반려한다"        "$OUT" "FAILS 1"
```

- [ ] **Step 3: 시험이 실패하는지 본다**

```bash
bash scripts/check-harness.test.sh 2>&1 | tail -6
```

- [ ] **Step 4: 최소 구현을 쓴다**

```python
# ── C11. 캐시 키가 «만드는 법»을 담나 ── (2026-09-03 신설 · ADR-????) ────────
# 🔴 실측(2026-09-03): 음성 줄 파일의 캐시 키가 TTS 호출 조건(보이스·속도·take)만
#    담고 «어떻게 자르는가»를 안 담았다. 자르기 코드를 고치고 **두 번 돌렸는데 줄
#    파일이 한 번도 안 다시 써졌다** — 코드는 새것, 산출물은 옛것, 로그는 초록.
# 🔴 규칙 한 줄로 압축하면 — **캐시하는 것은 만드는 법도 같이 해싱한다.**
# 🔴 이 검사는 «지문 이름이 만드는 쪽에 나오나»만 본다. 지문이 **옳은가**는 못 본다 —
#    그건 사람이 본다. 그래도 «아예 없는» 자리는 이걸로 다시 안 생긴다.
# 🔴 **A-2(재파생)는 여기가 아니다** — C12 를 보라. 원본이 다시 만들어지는 자리는
#    무효화가 아니라 «따라 만들기»라 처방이 다르다.
CACHE_KEYS = [
    {"what": "음성 줄 파일", "producer": "scripts/gen-voice-onetake.py",
     "recipe": "CUT_RECIPE",
     "why": "자르기를 고쳐도 줄 파일이 안 다시 써졌다 (2026-09-03 실측 · ADR-0244)"},
]


def check_cache_keys(root, fails, notes, rows=None):
    for row in (CACHE_KEYS if rows is None else rows):
        p = os.path.join(root, row["producer"])
        if not os.path.exists(p):
            fails.append("C11 %s — 만드는 쪽이 없다: %s" % (row["what"], row["producer"]))
            continue
        txt = open(p, encoding="utf-8", errors="ignore").read()
        if row["recipe"] not in txt:
            fails.append("C11 %s — 캐시 키에 «%s»(만드는 법의 지문)가 없다: %s. "
                         "만드는 법을 고쳐도 캐시가 안 깨져 **코드는 새것, 산출물은 "
                         "옛것, 로그는 초록**이 된다. %s"
                         % (row["what"], row["recipe"], row["producer"], row["why"]))
        else:
            notes.append("   ✓ C11 %s — 키가 «%s» 를 담는다" % (row["what"], row["recipe"]))
```

`main()` 에 붙인다:

```python
    print("▶ ⑩ 캐시 계약 — 캐시 키가 «만드는 법»을 담나")
    check_cache_keys(root, fails, notes)
    print("\n".join(notes)); notes.clear()
```

- [ ] **Step 5: 시험과 레포가 둘 다 통과하는지 본다**

```bash
bash scripts/check-harness.test.sh 2>&1 | tail -8
python3 scripts/check-harness.py 2>&1 | grep -A3 "⑩"
```

기대: `✓ C11 음성 줄 파일` — 동료 세션이 `CUT_RECIPE` 를 이미 심었다. 🔴 **실패하면 그건 발견이다** (그쪽 브랜치가 main 에 안 닿았거나 이름이 다르다).

- [ ] **Step 6: 커밋**

```bash
git add scripts/check-harness.py scripts/check-harness.test.sh
git commit -m "캐시 키가 만드는 법을 담는지 본다 (C11)" -- scripts/check-harness.py scripts/check-harness.test.sh
```

**성공 기준**
1. 시험 2건 통과
2. `gen-voice-onetake.py` 가 `✓` 를 낸다
3. 지금 레포 exit 0

---

### Task 4: A-2 — 파생물의 원본이 더 새것인가

**실측 근거:** `scenes/.anchor.png` 가 폐기된 판으로 박제됐고, 프롬프트 규약이 「앵커가 글로 쓴 지시를 이긴다」라 **틀린 앵커가 옳은 지시를 이겼다.** 동료 세션이 `.anchor.src`(앵커 출처)를 심어 **그 컷을 다시 구우면 앵커도 따라가게** 했다. 이 Task 는 그 배선이 **살아 있는지**를 계약으로 잡는다.

🔺 동료 세션 지적: `warn-stale-file.py` 가 `origin/main` 대비로 이미 이 질문을 한다 — 없는 것은 **레포 안 버전**이다.

**Files:**
- Modify: `scripts/check-harness.py` — `DERIVED_FILES` 표 + `check_derived_freshness()` + `main()` 절
- Modify: `scripts/check-harness.test.sh`

**Interfaces:**
- Produces: `check_derived_freshness(root, fails, notes, rows=None) -> None` — `notes` 에 쓴다(**경고**)

🔴 **왜 경고인가:** 이 검사는 편 폴더의 파일 시각을 본다. 편은 만들다 만 상태가 정상이라(그림은 있고 클립은 없다) 반려로 두면 제작 중인 편이 매번 막힌다. 목록만 내고 판단은 사람이 한다.

- [ ] **Step 1: 규칙 번호를 받는다**

```bash
./scripts/rule-claim.sh C
```

- [ ] **Step 2: 배선이 실제로 어떻게 생겼는지 읽는다**

```bash
grep -rn "anchor" scripts/gen-scenes.sh scripts/scene-prompt.py | head -20
```

🔴 **읽고 나서 아래 구현을 그 모양에 맞춘다.** `.anchor.src` 가 무엇을 담는지(경로? 해시? 컷 번호?)에 따라 판정이 달라진다. 지금 계획은 «경로를 담는다»를 가정한다 — 다르면 Step 4 를 고친다.

- [ ] **Step 3: 실패하는 시험을 쓴다**

```bash
echo "▶ C12 — 파생물의 원본이 더 새것인가"
OUT="$(python3 - <<'PY'
import importlib.util, os, tempfile, time
spec = importlib.util.spec_from_file_location("ch", "scripts/check-harness.py")
ch = importlib.util.module_from_spec(spec); spec.loader.exec_module(ch)
d = tempfile.mkdtemp(); os.makedirs(os.path.join(d, "scenes"))
def w(rel, body): open(os.path.join(d, rel), "w", encoding="utf-8").write(body)
w("scenes/cut3.png", "원본")
w("scenes/.anchor.png", "파생")
w("scenes/.anchor.src", "scenes/cut3.png")
os.utime(os.path.join(d, "scenes/.anchor.png"), (1, 1))      # 파생이 옛것
fails, notes = [], []
ch.check_derived_freshness(d, fails, notes,
    rows=[{"what": "편 화풍 앵커", "derived": "scenes/.anchor.png",
           "src_ref": "scenes/.anchor.src", "why": "시험"}])
print("FAILS", len(fails)); print("\n".join(notes))
PY
)"
t "C12 낡은 파생물을 짚는다" "$OUT" "앵커"
t "C12 경고다 (반려 아님)"   "$OUT" "FAILS 0"
```

- [ ] **Step 4: 최소 구현을 쓴다**

```python
# ── C12. 파생물의 원본이 더 새것인가 ── (2026-09-03 신설 · ADR-????) ─────────
# 🔴 A-1(캐시 무효화)과 **다른 모양**이다. 캐시는 «입력이 바뀌면 안 쓴다»인데,
#    이건 «원본이 다시 만들어지면 **따라 만든다**»다. 앵커는 캐시가 아니라 **참조
#    입력**이라 「낡았나」를 물을 자리조차 없었다.
# 🔴 실측(2026-09-03): `scenes/.anchor.png` 가 폐기된 판으로 박제됐고, 프롬프트
#    규약이 「앵커가 글로 쓴 지시를 이긴다」라 **틀린 앵커가 옳은 지시를 이겼다.**
#    같은 그림을 세 번 반려당하고서야 드러났다(과금 3회).
# 🔴 **경고다.** 편은 만들다 만 상태가 정상이라(그림은 있고 클립은 없다) 반려로 두면
#    제작 중인 편이 매번 막힌다. `warn-stale-file.py` 가 `origin/main` 대비로 하는
#    같은 질문의 **레포 안 버전**이다.
DERIVED_FILES = [
    {"what": "편 화풍 앵커", "derived": "scenes/.anchor.png",
     "src_ref": "scenes/.anchor.src",
     "why": "앵커가 글로 쓴 지시를 이기므로 낡으면 새 자물쇠가 안 걸린다 (2026-09-03)"},
]


def check_derived_freshness(root, fails, notes, rows=None):
    """편 폴더마다 «파생물보다 원본이 더 새것인가»를 본다 — 경고 전용."""
    rows = DERIVED_FILES if rows is None else rows
    # rows 가 주입된 시험에서는 root 자체를 편 폴더로 본다
    folders = [root] if rows is not DERIVED_FILES else _episode_folders(root)
    stale = []
    for folder in folders:
        for row in rows:
            dp = os.path.join(folder, row["derived"])
            sp = os.path.join(folder, row["src_ref"])
            if not (os.path.exists(dp) and os.path.exists(sp)):
                continue
            src_rel = open(sp, encoding="utf-8", errors="ignore").read().strip()
            if not src_rel:
                continue
            op = os.path.join(folder, os.path.basename(src_rel)) \
                if not os.path.isabs(src_rel) else src_rel
            if not os.path.exists(op):
                op = os.path.join(folder, src_rel)
            if not os.path.exists(op):
                continue
            if os.path.getmtime(op) > os.path.getmtime(dp) + 1:
                stale.append("%s · %s (원본 %s 가 더 새것)"
                             % (os.path.basename(folder), row["what"],
                                os.path.basename(op)))
    if stale:
        notes.append("   🔺 C12 원본보다 낡은 파생물 %d건 — %s. 원본을 다시 구웠으면 "
                     "파생물도 따라가야 한다 (틀린 참조가 옳은 지시를 이긴다)"
                     % (len(stale), " · ".join(stale[:5])))
    else:
        notes.append("   ✓ C12 파생물이 원본보다 낡은 자리 없음")
```

🔴 `_episode_folders(root)` 가 없으면 만든다:

```python
def _episode_folders(root):
    out = []
    for base in ("output/drafts", "output/approved"):
        d = os.path.join(root, base)
        if not os.path.isdir(d):
            continue
        for name in sorted(os.listdir(d)):
            p = os.path.join(d, name)
            if os.path.isdir(p) and os.path.exists(os.path.join(p, "storyboard.json")):
                out.append(p)
    return out
```

`main()` 에 붙인다:

```python
    print("▶ ⑪ 파생 계약 — 파생물의 원본이 더 새것인가")
    check_derived_freshness(root, fails, notes)
    print("\n".join(notes)); notes.clear()
```

- [ ] **Step 5: 시험과 레포가 둘 다 통과하는지 본다**

```bash
bash scripts/check-harness.test.sh 2>&1 | tail -8
python3 scripts/check-harness.py 2>&1 | grep -A3 "⑪"
```

- [ ] **Step 6: 커밋**

```bash
git add scripts/check-harness.py scripts/check-harness.test.sh
git commit -m "파생물이 원본보다 낡은 자리를 짚는다 (C12)" -- scripts/check-harness.py scripts/check-harness.test.sh
```

**성공 기준**
1. 시험 2건 통과 (짚는다 · 경고다)
2. 지금 레포에 돌려서 나온 목록을 **눈으로 확인했다** — 오탐이 많으면 그 자체가 발견이다(편은 만들다 만 상태가 정상이므로)
3. exit 0 (경고라 반려로 안 올라간다)

---

## Phase 3 — D 를 «찾는» 법 (탐색 · 1회)

### Task 5: 주석이 아는데 기계가 안 재는 자리를 훑는다

**동료 세션 제안 · 실측 근거 둘:**
- `fit-to-voice.py` 는 「실측이 0 에 가까우면 두 조각이 이어 들린다」를 적어 두고 **아무것도 안 했다**
- `gate-clips.sh` 는 「«확인하라»로 적힌 규칙은 두 번 안 지켜졌다」를 적어 두고 **세 번째를 당했다**

즉 D 중 일부는 「몰라서」가 아니라 **「알면서 기계로 안 옮겨서」**다.

🔴 **이 Task 는 검사기를 만들지 않는다.** 한 번 훑어 목록을 내고, 그 목록이 쓸 만한지로 다음을 판단한다. 자동화는 결과를 보고 결정한다.

**Files:**
- Create: `docs/superpowers/plans/2026-09-03-harness-coupling-findings.md` (목록)

- [ ] **Step 1: 실패 조건이 적힌 주석을 뽑는다**

```bash
grep -rn "면 .*된다\|면 .*난다\|하면 .*깨진다\|안 지켜졌\|또 났다\|다시 났다" \
  scripts/*.py scripts/*.sh brand/*.js 2>/dev/null | head -40
```

- [ ] **Step 2: 항목마다 이진 판정한다**

각 줄에 대해: **그 조건을 재는 코드가 이 레포 어딘가에 있나?** 있으면 지나가고, 없으면 목록에 넣는다. 근거(파일:줄)를 같이 적는다.

- [ ] **Step 3: 목록을 문서로 남긴다**

`docs/superpowers/plans/2026-09-03-harness-coupling-findings.md` 에:
표 하나 — `자리 | 주석이 아는 실패 조건 | 재는 코드 | 심을 값어치`.
「심을 값어치」는 **실제로 난 적이 있나**로 판정한다 — 안 난 조건까지 기계로 옮기면 게이트가 불어난다.

- [ ] **Step 4: 커밋하고 판단을 받는다**

```bash
git add docs/superpowers/plans/2026-09-03-harness-coupling-findings.md
git commit -m "주석이 아는데 기계가 안 재는 자리를 훑는다" -- docs/superpowers/plans/2026-09-03-harness-coupling-findings.md
```

목록을 사용자에게 올리고 **어느 것을 심을지 판단을 받는다.**

**성공 기준**
1. 목록에 항목마다 «재는 코드 있음/없음»이 파일:줄 근거와 함께 있다
2. 「심을 값어치」가 **실제로 난 적이 있나**로 판정돼 있다 — 추측이 아니라
3. 🔴 목록이 비었거나 전부 쓸모없으면 **그것도 결과다** — 이 접근을 접는다고 적는다

---

## Phase 4 — 문서와 공유

### Task 6: ADR 을 쓰고 전 세션에 알린다

**Files:**
- Create: `docs/decisions/NNNN-<slug>.md`
- Modify: `scripts/check-harness.py` — 주석의 `ADR-????` 를 받은 번호로

- [ ] **Step 1: ADR 번호를 받는다**

```bash
./scripts/adr-claim.sh
```

- [ ] **Step 2: ADR 을 쓴다**

담을 것:
ⓐ 하루 11건 실측과 네 갈래
ⓑ **「그물이 성긴 게 아니라 한 종류였다」**
ⓒ C10·C11·C12 가 각각 무엇을 보나
ⓓ **A갈래가 두 모양(무효화 · 재파생)이라는 것** — 이게 이 ADR 의 제일 새로운 내용이다
ⓔ D갈래를 왜 일반 검사로 안 만드나
ⓕ 남는 것 — 등록표는 사람이 채우므로 완전하지 않다

- [ ] **Step 3: 코드 주석의 번호를 채운다**

```bash
grep -rn "ADR-????" scripts/check-harness.py
```

전부 바꾼다. 🔴 안 바꾸면 `check-adr-citations.py` 가 하드 실패한다.

- [ ] **Step 4: 게이트를 전부 돌린다**

```bash
bash scripts/check-harness.test.sh 2>&1 | tail -4
python3 scripts/check-harness.py 2>&1 | tail -4
python3 scripts/check-adr-citations.py 2>&1 | tail -3
```

- [ ] **Step 5: 커밋하고 알린다**

```bash
git add docs/decisions/NNNN-*.md scripts/check-harness.py
git commit -m "결합이 갈라지는 갈래를 계약으로 세운다 (ADR-NNNN)" -- docs/decisions/NNNN-*.md scripts/check-harness.py
```

`ListAgents` → `SendMessage`. 알릴 것: 새 계약 셋이 무엇을 반려하나 · 등록표에 자기 자리를 넣는 법 · **A갈래 두 모양의 구분** · D갈래는 개별로 심는다는 결론.

**성공 기준**
1. `check-harness` · 짝 시험 · `check-adr-citations` 셋 다 통과
2. ADR 에 «이 결정이 못 하는 것»이 적혀 있다
3. 활동 중인 세션 전부에 전달됐다

---

## Self-Review

**1. 스펙 덮개** — 보고서 제안 2(④ 거울상)는 **동료 세션이 이미 구현**해 계획에서 뺐다(머리말에 근거를 적었다). 제안 3(짝 등록표)=Phase 1. 제안 1(캐시 지문)=Phase 2, 다만 **A-1/A-2 두 모양으로 갈랐다** — 이건 동료 세션의 실측이 스펙보다 앞선 부분이라 계획이 스펙을 갱신한다. 제안 4(D갈래 안 함)=「이 계획이 하지 않는 것」 + Phase 3 이 «찾는 법»만 1회 시험.

**2. 자리표시자** — `ADR-????` 가 의도적으로 남고 Task 6 Step 3 이 채운다. `C10`~`C12` 는 예상값이고 각 Task Step 1 이 실제 번호를 받는다(머리말 Global Constraints 에 명시).

**3. 타입 일관성** — 검사 함수 셋이 전부 `(root, fails, notes, rows=None)` 이다. `rows` 는 시험 주입용이고 `check_derived_freshness` 만 «주입이면 root 를 편 폴더로 본다»는 분기가 추가로 있다 — Task 4 Step 4 코드에 그렇게 적혀 있다.

**🔺 실행자가 알아야 할 것**

- **선행 조건을 먼저 확인한다** — 동료 세션 브랜치가 main 에 닿기 전에 시작하면 같은 파일에서 충돌한다
- Task 4 Step 2 는 **읽고 나서 구현을 맞춘다.** `.anchor.src` 의 실제 내용에 따라 판정이 달라진다 — 계획의 가정(경로를 담는다)이 틀리면 Step 4 를 고친다
- `PAIRED_DECISIONS`·`CACHE_KEYS`·`DERIVED_FILES` 는 사람이 채운다. **완전하지 않다는 것이 이 설계의 값이다** — 완전한 척하는 검사가 헛도는 게이트가 된다
- Phase 3 은 **결과가 비어도 성공이다.** 접는다는 결론도 결론이다
