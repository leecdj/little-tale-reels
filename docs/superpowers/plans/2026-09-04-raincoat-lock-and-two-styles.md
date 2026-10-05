# 우비 상시 고정 + 화풍 2종 + 턴어라운드 시트 — 구현 계획

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 밀리를 모든 컷에서 노란 우비·빨간 장화로 고정하고, 화풍을 `2d`·`3d` 둘로 좁히고, 각 화풍의 턴어라운드 캐릭터 시트를 연다.

**Architecture:** 「비 올 때만 우비」 doctrine 이 두 파일 **다섯 자리**에 박혀 있다 — 그걸 걷고(A), 반대편 모순을 잡을 새 규칙 S88 을 심고, 화풍 사전을 좁히되 재고 9+7편을 날짜 문턱으로 지킨다(B). 시트(C)는 유일하게 실측이 없는 자리라 **A 직후, B 앞에** 둔다 — 실패하면 설계가 바뀌기 때문이다.

**Tech Stack:** Python 3 (프레임워크 없음 · 실행 기반 `*.test.sh`) · bash 3.2 (macOS 기본) · Gemini 이미지 생성(`gen-scene.sh`)

**Spec:** [docs/superpowers/specs/2026-09-04-raincoat-lock-and-two-styles-design.md](../specs/2026-09-04-raincoat-lock-and-two-styles-design.md)
**Decision:** [ADR-0273](../../decisions/_archive/0273-the-raincoat-is-the-signature-and-styles-narrow-to-two.md)

## Global Constraints

- 받은 번호를 쓴다: ADR **0273** · 규칙 **S88**. 🔴 다시 세지 않는다 — 더 큰 번호가 생겨도 버리지 않는다 ([ADR-0193](../../decisions/0193-rule-numbers-are-claimed-not-counted.md)).
- 규칙 머리글은 정확히 `# ── S88. <제목> ── (2026-09-04 신설 · ADR-0273) ──` — 제목이 없으면 `check-harness` **C8** 이 「남의 번호를 밟은 새 규칙」과 구분하지 못한다.
- `git add` 는 **내가 만진 파일만.** `-A` · `.` · `commit -a` 금지 (여러 세션이 동시에 작업한다).
- 새 소급 문턱은 `RETIRE_CUTOFF = date(2026, 9, 4)` · `S88_CUTOFF = date(2026, 9, 4)`.
- 전수 검사를 새로 쓰면 `git ls-files` 를 루프에 직접 쓰지 않는다 — `scripts/_repo_files.py` 를 쓴다 (편 폴더가 전부 한글이다).
- 스크립트는 **bash 3.2** 에서 돈다: `mapfile -d` · `declare -A` 없다.
- 각 태스크 끝에 커밋한다. 커밋 메시지는 한국어 제목 + 본문.

---

## File Structure

| 파일 | 책임 | 태스크 |
|---|---|---|
| `scripts/check-prompts.py` | 프롬프트 ↔ 장면 정합 검사 | 1 |
| `scripts/check-prompts.test.sh` | 위의 짝 시험 | 1 |
| `scripts/scene-prompt.py` | 장면 프롬프트 조립 (의상 권위) | 2 |
| `scripts/scene-prompt.test.sh` | 위의 짝 시험 | 2 |
| `scripts/check-storyboard.py` | 대본 계약 (S88 · S70 · CASTS) | 3, 5 |
| `scripts/check-storyboard.test.sh` | 위의 짝 시험 | 3, 5 |
| `scripts/pick-cast.py` | 화풍 룰렛 | 5 |
| `scripts/pick-cast.test.sh` | **신규** — 비율 시험 | 5 |
| `brand/assets/character/sheets/{2d,3d}/*.png` | **신규** — 턴어라운드 시트 | 4, 8 |
| `scripts/gen-scenes.sh` | 배역 → 시트 선택 (`sheet_of()`) | 9 |
| `brand/assets/cta/R5-3d.png` | **신규** — 없으면 `use-cta.sh` 가 죽는다 | 6 |
| `brand/assets/style-anchors/2d.png` | 선 굵기 재조정 | 6 |
| `docs/DESIGN-STANDARD.md` · `brand/assets/character/README.md` | 문서 정합 | 7 |

---

# A. 우비 상시 고정

## Task 1: `check-prompts.py` — 「비 올 때만」을 강제하던 규칙 둘을 지운다

🔴 **이 태스크가 먼저다.** `check-prompts.py:115` 가 `scene-prompt.py` 의 `_RAIN` 을 `_sibling()` 으로 **가져다 쓴다.** Task 2 를 먼저 하면 이 파일이 import 시점에 죽는다.

**Files:**
- Modify: `scripts/check-prompts.py` (51-56, 69, 111-115, 190-201, 236-244)
- Test: `scripts/check-prompts.test.sh`

**Interfaces:**
- Consumes: 없음 (첫 태스크)
- Produces: `check-prompts.py` 가 `scene-prompt._RAIN` 을 더 이상 참조하지 않는다 → Task 2 가 `_RAIN` 을 지울 수 있다.

- [x] **Step 1: 지금 시험이 통과하는지 먼저 본다 (기준선)**

```bash
./scripts/check-prompts.test.sh
```

Expected: PASS. 🔴 안 통과하면 **여기서 멈추고 보고한다** — 남이 깨 둔 걸 내가 고치면 이력이 섞인다.

- [x] **Step 2: P2 를 지운다**

`scripts/check-prompts.py` 190-201행의 블록 전체를 삭제한다:

```python
        # ── P2. 비 없는 장면의 우비·장화 ────────────────────────────────
        # 🔴 CAST 블록이 「NO raincoat and NO rain boots unless the scene actually has
        #    rain」 이다. scene 에 우비를 쓰면 **프롬프트가 자기와 싸운다.**
        #    실측: 위험한물건 컷0 을 두 번 버렸다. 서명은 얼굴·머리지 옷이 아니다.
        wear = [w for w in RAIN_ONLY if w in scene]
        _dry = scene
        for w in RAIN_ONLY:                  # 의상 낱말을 지운 뒤에 비를 찾는다
            _dry = _dry.replace(w, "")
        if wear and not any(r in _dry for r in RAIN_WORDS):
            err.append(f"P2 컷{n} 장면에 {wear} 가 있는데 비·눈이 없다 — 같은 프롬프트의 "
                       f"CAST 블록이 「비가 올 때만」이라고 금지한다. 캐스팅 서명은 "
                       f"**얼굴·머리**다(brand/assets/character/README.md). 평상복으로 써라")
```

그 자리에 묘비를 남긴다 (다음 사람이 「P2 가 왜 없지」로 다시 만들지 않도록):

```python
        # ── P2. (폐지) 비 없는 장면의 우비·장화 ── (2026-09-04 · ADR-0273)
        # 🔴 전제가 죽었다. 우비는 날씨가 아니라 **서명**이고 모든 컷에 있다.
        #    되살리지 마라 — 되살리면 COSTUME_LOCK 과 다시 반대말을 한다.
```

- [x] **Step 3: P8 ③ 을 지운다**

236-244행의 `③ 비 없는 장면에 우비·장화 강제` 블록만 삭제한다. 🔴 **①②는 남긴다** — 유령 어른·「어른은 앞쪽 조각으로」는 이 결정과 무관하다.

```python
            # ③ 비 없는 장면에 우비·장화 강제
            if COAT_LOCK in txt and not any(r in scene_motion for r in _RAIN_GEN):
                err.append(f"P8 컷{n} {tag} 그림 — 비가 없는데 프롬프트가 COSTUME LOCK"
                           f"(「언제나 노란 우비·빨간 장화」)을 건다. 같은 프롬프트의 CAST "
                           f"서명은 「NO raincoat unless the scene actually has rain」이라 "
                           f"**프롬프트가 자기와 싸운다**(P2 의 거울상 · ADR-0145)")
```

- [x] **Step 4: 죽은 상수 넷을 지운다**

Step 2·3 이 유일한 사용처였다. 지우기 전에 확인한다:

```bash
grep -n "RAIN_ONLY\|RAIN_WORDS\|COAT_LOCK\|_RAIN_GEN" scripts/check-prompts.py
```

Expected: 정의부만 남고 사용처 0. 그러면 지운다 — `RAIN_ONLY`(51) · `RAIN_WORDS`(55-56) 와 각자의 주석 · `COAT_LOCK`(69) · `_RAIN_GEN`(115).

🔴 **`_SP` 는 남긴다** — `_SP.EN` 과 `_SP.face_here()` 를 P9 가 쓴다.

- [x] **Step 5: `_RAIN` 참조가 끊겼는지 확인**

```bash
grep -n "_RAIN" scripts/check-prompts.py
```

Expected: 출력 없음. 있으면 Step 4 를 덜 한 것이다.

- [x] **Step 6: 시험에서 P2·P8③ 케이스를 지운다**

```bash
grep -n "P2\|P8" scripts/check-prompts.test.sh
```

P2 를 기대하는 케이스와 P8 ③(우비/COSTUME LOCK) 케이스를 지운다. 🔴 P8 ①② 케이스는 남긴다.

- [x] **Step 7: 시험 실행**

```bash
./scripts/check-prompts.test.sh
```

Expected: PASS.

- [x] **Step 8: 커밋**

```bash
git add scripts/check-prompts.py scripts/check-prompts.test.sh
git commit -m "우비는 서명이다 — P2·P8③ 을 걷는다 (ADR-0273)"
```

---

## Task 2: `scene-prompt.py` — 의상 권위를 `COSTUME_LOCK` 하나로

**Files:**
- Modify: `scripts/scene-prompt.py` (213-219, 768, 771-790, 1023-1025, 1144-1148)
- Test: `scripts/scene-prompt.test.sh`

**Interfaces:**
- Consumes: Task 1 (`check-prompts.py` 가 `_RAIN` 참조를 끊었다)
- Produces: 어떤 장면이든 프롬프트에 `COSTUME LOCK` 이 있고 `NO raincoat` 가 없다. Task 4 의 시트 검수가 이걸 전제한다.

- [x] **Step 1: 기준선 — 비 없는 장면이 지금 우비를 벗기는지 눈으로 확인**

```bash
python3 scripts/scene-prompt.py "output/drafts/2026-09-02-내가하려고했는데" --show 1 2>/dev/null | grep -c "NO raincoat"
```

Expected: 1 이상 (지금은 벗긴다). 이게 0 이면 이미 누가 고쳤다는 뜻이니 멈추고 확인한다.

- [x] **Step 2: `_fit_milli()` 의 비 분기를 삭제**

771-790행. 삭제할 부분:

```python
    if not any(w in scene for w in _RAIN):
        head, sep, _tail = sig.partition(", wearing ")
        if sep:
            sig = (head + ", wearing clothes that fit THIS scene — ordinary everyday clothes in the "
                   "soft pastel palette, whatever the SCENE line implies for the place and weather. "
                   "\U0001F534 NO raincoat and NO rain boots unless the scene actually has rain. "
                   "Her hair, face and drawing style are the signature — the clothing is not.")
```

바뀐 함수 전체:

```python
def _fit_milli(sig, scene):
    """밀리 서명을 이 컷에 맞춘다 — **나이만** 장면에서 온다.

    🔴 옷은 장면에서 안 온다 (2026-09-04 · ADR-0273). 우비는 날씨가 아니라 서명이라
       모든 컷에 있다. 의상의 유일한 권위는 `COSTUME_LOCK` 이다 — 여기서 서명을
       건드리면 그 둘이 다시 반대말을 한다(ADR-0145 가 푼 바로 그 사고).
    """
    m = re.search(r"(네|다섯|여섯|일곱|여덟|아홉|열)\s*살", scene)
    age = _AGE_KO.get(m.group(1)) if m else None
    if age:
        sig = re.sub(r"a \d+-year-old girl", "a %d-year-old girl" % age, sig)
        sig += (" \U0001F534 SHE IS %d IN THIS CUT — take the age from this line only. Age shows "
                "ONLY in height and body proportion: a %d-year-old stands taller and is less "
                "top-heavy than a five-year-old. Face shape, hair colour, hair length and drawing "
                "style stay IDENTICAL — it must read as the SAME child, older." % (age, age))
    return sig
```

- [x] **Step 3: `COSTUME_SCENE` 삭제하고 분기를 없앤다**

213-219행의 `COSTUME_SCENE = (...)` 와 그 위 주석(207-212)을 삭제하고, 다음 묘비를 남긴다:

```python
# 🔴 **의상 잠금은 조건이 없다** (2026-09-04 · ADR-0273).
#    옛 `COSTUME_SCENE`(「비가 없으니 우비를 벗어라」)은 지웠다. 두 상수를 남기고 조건으로
#    고르면 ADR-0145 가 푼 「프롬프트가 자기와 싸운다」가 그대로 재발한다 — 한 쪽만 둔다.
```

1023-1025행:

```python
        _scene_txt = str(c.get("scene", "")) + str(c.get("motion", ""))
        _rainy = any(w in _scene_txt for w in _RAIN)
        if not _prop_cut and _shot != "insert":
            frame += "\n" + FACE_LOCK + "\n" + (COSTUME_LOCK if _rainy else COSTUME_SCENE)
```

→

```python
        if not _prop_cut and _shot != "insert":
            frame += "\n" + FACE_LOCK + "\n" + COSTUME_LOCK
```

- [x] **Step 4: `LEGS and BOOTS` 되돌리기를 삭제**

1144-1148행. 🔴 **스펙에 없던 다섯 번째 자리다** — 비가 없으면 FRAME 의 「Her LEGS and BOOTS」를 「LEGS and FEET」로 바꾼다. 장화가 상시가 되면 이 치환은 **장화를 지운다.**

```python
        # 🔴 FRAME 도 장화를 전제한다 — 「Her LEGS and BOOTS are fully drawn」. 비가 없으면
        #    그 줄이 **없는 장화를 그리라는 말**이 된다(부부싸움 cut2-a: 맨발에 신발).
        #    부모가 주인공인 갈래는 위에서 이미 «SHOES» 로 바뀌었으니 여기 안 걸린다.
        if not _rainy:
            frame = frame.replace("Her LEGS and BOOTS", "Her LEGS and FEET")
```

이 4줄을 통째로 삭제한다. 🔴 **1124행의 부모 갈래 치환(`"%s LEGS and SHOES"`)은 남긴다** — 그건 어른 얘기라 비와 무관하다.

- [x] **Step 5: `_RAIN` 을 지운다 (마지막)**

```bash
grep -rn "_RAIN" scripts/
```

Expected: `scripts/scene-prompt.py:768` 정의부 **하나만**. 그러면 768행을 삭제한다. 다른 게 남아 있으면 지우지 말고 그 참조를 먼저 처리한다.

- [x] **Step 6: 비 없는 장면이 이제 우비를 입는지 확인**

```bash
python3 scripts/scene-prompt.py "output/drafts/2026-09-02-내가하려고했는데" --show 1 2>/dev/null | grep -c "NO raincoat"
```

Expected: `0`

```bash
python3 scripts/scene-prompt.py "output/drafts/2026-09-02-내가하려고했는데" --show 1 2>/dev/null | grep -c "COSTUME LOCK"
```

Expected: `1` 이상

```bash
python3 scripts/scene-prompt.py "output/drafts/2026-09-02-내가하려고했는데" --show 1 2>/dev/null | grep -c "LEGS and FEET"
```

Expected: `0`

- [x] **Step 7: 시험 둘 다 실행**

```bash
./scripts/scene-prompt.test.sh && ./scripts/check-prompts.test.sh
```

Expected: 둘 다 PASS. 🔴 `check-prompts.test.sh` 를 같이 도는 이유 — Task 1 이 끊은 참조가 실제로 끊겼는지는 **두 파일을 같이 돌려야** 보인다.

- [x] **Step 8: 커밋**

```bash
git add scripts/scene-prompt.py scripts/scene-prompt.test.sh
git commit -m "밀리는 언제나 우비다 — 의상 권위를 COSTUME_LOCK 하나로 (ADR-0273)"
```

---

## Task 3: 새 규칙 S88 — 대본이 우비와 싸우면 반려한다

**Files:**
- Modify: `scripts/check-storyboard.py` (상수부 ~109 부근, 규칙부 S70 뒤)
- Test: `scripts/check-storyboard.test.sh`

**Interfaces:**
- Consumes: Task 2 (그림 쪽이 잠겼다)
- Produces: `S88` 이 반려 목록에 `   - S88` 꼴로 찍힌다. Task 5 의 시험이 같은 `cnt` 헬퍼를 쓴다.

- [x] **Step 1: 실패하는 시험을 먼저 쓴다**

`scripts/check-storyboard.test.sh` 의 S86 블록 뒤에 붙인다:

```bash
# ── S88 대본이 우비와 싸우면 잡는다 (ADR-0273)
t "S88 자막의 «잠옷» 을 잡는다" \
  "$(cnt 'S88' "$(mk s88_vo "cuts[2]['vo']=['잠옷 입고 누웠어요']" 2026-09-05)")" "^1$"
t "S88 장면의 «목욕» 을 잡는다" \
  "$(cnt 'S88' "$(mk s88_scene "cuts[2]['scene']='목욕 시간'" 2026-09-05)")" "^1$"
t "S88 «잠자리» 는 안 잡는다 (우비 입고 자는 게 확정이다)" \
  "$(cnt 'S88' "$(mk s88_bed "cuts[2]['scene']='잠자리'" 2026-09-05)")" "^0$"
t "S88 «신발 벗고» 는 안 잡는다 (우비와 무관하다)" \
  "$(cnt 'S88' "$(mk s88_off "cuts[2]['motion']='신발 벗고 들어온다'" 2026-09-05)")" "^0$"
t "S88 멀쩡한 편은 안 잡는다" \
  "$(cnt 'S88' "$(mk s88_ok "" 2026-09-05)")" "^0$"
t "S88 신설일 이전 편은 조용하다 (소급 안 한다)" \
  "$(cnt 'S88' "$(mk s88_old "cuts[2]['vo']=['잠옷 입고 누웠어요']" 2026-09-01)")" "^0$"
t "S88 신설일 이후 편은 반려 목록에 들어간다" \
  "$(cnt '   - S88' "$(mk s88_new "cuts[2]['vo']=['잠옷 입고 누웠어요']" 2026-09-05)")" "^1$"
```

- [x] **Step 2: 시험이 실패하는지 확인**

```bash
./scripts/check-storyboard.test.sh 2>&1 | grep S88
```

Expected: `✗ S88 ...` 가 여러 줄. 규칙이 없으니 전부 0 이 나온다.

- [x] **Step 3: 문턱 상수를 추가**

`scripts/check-storyboard.py` 의 `STYLE_CUTOFF` (100행) 아래에 넣는다:

```python
# 🔴 우비 상시 고정(S88 · ADR-0273) 신설일. 소급하지 않는다 — 재고 대본의 「잠옷」은
#    «그 시절 규칙»의 기록이고, 그 편들의 그림은 이미 잠옷으로 구워져 있다.
S88_CUTOFF = date(2026, 9, 4)
# 🔴 우비와 동시에 성립할 수 없는 낱말. 오검출이 나오면 **줄이는 쪽으로** 고친다.
#    «벗고» 는 일부러 뺐다 — 「양말 벗고」·「신발 벗고」가 우비와 무관하게 흔하다.
#    «잠자리»·«밤» 도 뺐다 — 우비 입고 자는 것이 ADR-0273 의 확정 사항이다.
COAT_CLASH = ("잠옷", "목욕", "욕조", "수영", "물놀이", "갈아입", "속옷", "기저귀")
```

- [x] **Step 4: 규칙 본문을 S70 블록 바로 뒤에 심는다**

🔴 머리글 형식이 정확해야 `check-harness` C8 이 통과한다:

```python
    # ── S88. 대본이 우비와 싸우나 ── (2026-09-04 신설 · ADR-0273) ──
    # 🔴 왜 필요한가: ADR-0273 이 그림 쪽 의상을 `COSTUME_LOCK` 하나로 잠갔다. 그러면
    #    **반대편 모순**이 열린다 — 그림은 우비인데 자막이 「잠옷 입고」면 한 편 안에서
    #    어긋난다. 그림 쪽은 잠겼으니 대본 쪽을 여기서 잡는다.
    # 🔴 반려(err)다. 이 결함은 사람이 보면 바로 보이는데 **그림이 구워진 뒤에** 보인다 —
    #    비용이 대본 단계와 렌더 단계로 갈린다.
    if (_episode_date(folder) or S88_CUTOFF) >= S88_CUTOFF:
        for c in cuts:
            n = c.get("n")
            txt = " ".join([str(c.get("scene", "")), str(c.get("motion", "")),
                            " ".join(c.get("vo") or [])])
            hit = [w for w in COAT_CLASH if w in txt]
            if hit:
                err.append(f"S88 컷{n} 대본에 {hit} 가 있는데 밀리는 **모든 컷에서 노란 "
                           f"우비·빨간 장화**다(ADR-0273). 그림은 우비로 구워지므로 "
                           f"대본만 잠옷이면 한 편 안에서 배우가 갈린다. 장면을 "
                           f"바꾸거나 그 낱말을 빼라")
```

🔴 `cuts` · `err` · `_episode_date` 는 이 함수 안에 이미 있는 이름이다. 없으면 S70 블록 주변을 읽어 같은 이름을 쓴다.

- [x] **Step 5: 시험 통과 확인**

```bash
./scripts/check-storyboard.test.sh 2>&1 | grep S88
```

Expected: 모든 S88 줄이 `✓`.

- [x] **Step 6: 전체 시험 + 하네스**

```bash
./scripts/check-storyboard.test.sh && python3 scripts/check-harness.py
```

Expected: `✅ 전부 통과` + `✅ 하네스 계약 통과`. 🔴 C8 이 실패하면 머리글 형식이 틀린 것이다.

- [x] **Step 7: 커밋**

```bash
git add scripts/check-storyboard.py scripts/check-storyboard.test.sh
git commit -m "S88 — 대본이 우비와 싸우면 반려한다 (ADR-0273)"
```

---

# C. 턴어라운드 시트

> **실행 기록 (2026-09-04):** Task 1–3 완료. 계획에서 달라진 점 셋 —
> ① 검증 명령에 `--show 1` 이 빠져 있어 실제 편의 `*.prompt.txt` 를 12개 **썼다가 지웠다**
>   (git 은 안 더럽혔다 · 원래 없던 파일이었다). 계획을 고쳤다.
> ② 옛 독트린 시험은 **지우지 않고 뒤집었다** — `check-prompts` 1건 · `scene-prompt` 6건.
>   그냥 지우면 누가 되살려도 아무도 모른다.
> ③ S88 시험을 5건이 아니라 **8건**으로 썼다(대조군 3건 추가).

## Task 4: 밀리 2D 시트 한 판 — 실측이 없는 유일한 자리

🔴 **이 태스크는 사람 승인 게이트다.** 한 판 굽고 사람이 본 뒤에만 나머지로 간다. 지금 `gen-scene.sh` 의 프롬프트는 시트에서 「신원만」 가져오게 짜여 있어 **한 인물 한 포즈를 전제한다.** 여러 뷰가 깔린 판을 물리면 모델이 군중으로 읽을 수 있다.

**Files:**
- Create: `brand/assets/character/sheets/2d/milli.png`
- Create: `brand/assets/character/sheets/2d/milli.prompt.txt`

**Interfaces:**
- Consumes: Task 2 (프롬프트가 우비를 안 벗긴다)
- Produces: 시트 규격이 선다 — Task 8 의 나머지 5판이 같은 구도를 따른다.

- [x] **Step 1: 폴더를 만든다**

```bash
mkdir -p brand/assets/character/sheets/2d brand/assets/character/sheets/3d
```

- [x] **Step 2: 시트 프롬프트를 쓴다**

`brand/assets/character/sheets/2d/milli.prompt.txt` 에 저장한다. 🔴 서명 문장은 `brand/assets/character/README.md` 의 **영문 서명 정본**에서 가져온다 — 옛 편에서 복사하지 않는다.

```
A CHARACTER TURNAROUND MODEL SHEET of ONE single child, drawn in flat cartoon
style with UNIFORM THIN dark outlines, soft pastel palette, plain off-white
background, no shadows on the ground.

WHO: Milli, a 6-year-old girl with SHORT CURLY AUBURN hair (not long, not
straight, hair must not pass her ears), wearing a yellow raincoat and red rain
boots with BARE LEGS between the coat hem and the boots — never leggings, never
tights, never trousers.

LAYOUT — this is ONE character shown from four angles, NOT four different
children. Draw her FOUR times in a single row, evenly spaced, all at the SAME
height and the SAME scale, standing in a neutral A-pose:
  1. FRONT view
  2. THREE-QUARTER view (turned 45 degrees to her left)
  3. PROFILE view (turned 90 degrees, facing right)
  4. BACK view (seen from directly behind — we see the back of the raincoat
     hood and the back of her curly hair)

BELOW that row, draw a second row of FOUR head-and-shoulders portraits of the
SAME girl, front-facing, showing four expressions in this order:
  HAPPY (eyes curved, open smile) · ANGRY (eyebrows down and together, mouth a
  tight line) · SAD (eyebrows up in the middle, mouth turned down) ·
  SURPRISED (eyes wide and round, mouth a small open circle)

🔴 It is the SAME child in all eight drawings — identical face shape, identical
eye size and spacing, identical hair colour and curl size, identical yellow
raincoat and red boots. Do NOT vary her age, height or clothing between views.
🔴 No text, no labels, no numbers, no arrows anywhere in the image.
```

- [x] **Step 3: 한 판 굽는다**

```bash
./scripts/gen-scene.sh brand/assets/character/sheets/2d/milli.png \
  "$(cat brand/assets/character/sheets/2d/milli.prompt.txt)" \
  brand/assets/character/milli-cut.png 16:9 scene
```

🔴 `.env` 에 API 키가 있어야 한다. 없으면 컷마다 `❌` 만 찍히고 `✅ 0 장` 으로 끝난다 — 이 워크트리는 `_link-worktree.sh` 로 이어져 있어야 정상이다.

- [x] **Step 4: 사람이 본다 — 판정 셋**

파일을 사용자에게 보낸다(`SendUserFile`). 판정 기준:

1. 여덟 그림이 **같은 아이**로 읽히나
2. 우비·장화·머리색이 뷰마다 같나
3. 🔴 뒷모습이 실제로 **뒤에서 본 것**인가 (모델이 뒤를 앞으로 그리는 실패가 흔하다)

- [x] **Step 5: 시트를 참조로 물려 실제 컷을 한 장 굽는다 — 유일하게 실측이 없는 자리**

```bash
./scripts/gen-scene.sh /tmp/sheet-probe.png \
  "Milli stands in a kitchen doorway looking up at her mother, morning light" \
  brand/assets/character/sheets/2d/milli.png 9:16 scene
```

**판정:** 결과에 아이가 **한 명만** 나오나?

- ✅ 한 명 → Task 8 로 간다 (나머지 5판)
- ❌ 여럿 → 🔴 **설계 대안으로 간다**: 뷰별 파일(`milli-front.png`·`milli-back.png` …)로 쪼개고 컷마다 각도에 맞는 한 장을 고른다. 참조 2장 상한 안에 들어간다. 이 경우 **ADR-0273 §⑤ 를 고쳐 적는다.**

- [x] **Step 6: 커밋 (승인 후에만)**

```bash
git add brand/assets/character/sheets/2d/milli.png brand/assets/character/sheets/2d/milli.prompt.txt
git commit -m "밀리 2D 턴어라운드 시트 — 4뷰 + 표정 4종 (ADR-0273)"
```

---

# B. 화풍 2종

## Task 5: 룰렛과 S70 — 사전을 좁히되 재고를 지킨다

**Files:**
- Modify: `scripts/pick-cast.py` (21, 47-54)
- Modify: `scripts/check-storyboard.py` (109 부근, S70 판정부 2372-2377)
- Create: `scripts/pick-cast.test.sh`
- Test: `scripts/check-storyboard.test.sh`

**Interfaces:**
- Consumes: Task 3 (`check-storyboard.py` 를 이미 만졌다 — 같은 파일이니 순서가 있다)
- Produces: `pick-cast.py` 가 `2d`·`3d` 만 낸다. `meta.cast` 가 `flat`·`paint` 인 재고 편은 여전히 통과한다.

- [x] **Step 1: `pick-cast.py` 를 고친다**

21행:

```python
CASTS = ("flat", "3d", "paint")
```

→

```python
# 🔴 화풍은 둘이다 (2026-09-04 · ADR-0273). `flat`·`paint` 는 **은퇴**다 —
#    재고 9편·7편이 있어 프롬프트·앵커·CTA 는 남기고 룰렛에서만 뺐다(옛 2d 와 같은 처리).
CASTS = ("2d", "3d")
# 🔴 2D 가 기본이고 3D 는 **3편에 1편**이다(사용자 확정). 해시가 떨어지는 자리를
#    2:1 로 만든다 — `CASTS` 로 나누면 1:1 이 된다.
WEIGHTS = ("2d", "2d", "3d")
```

47-54행의 `main()`:

```python
    i = int(hashlib.md5(slug.encode("utf-8")).hexdigest(), 16) % len(CASTS)
    pick = CASTS[i]
    prev = prev_cast()
    if pick == prev:
        pick = CASTS[(i + 1) % len(CASTS)]
        print(f"{pick}   (해시는 {prev} 였지만 직전 편과 같아 한 칸 밀었다)")
    else:
        print(pick)
```

→

```python
    i = int(hashlib.md5(slug.encode("utf-8")).hexdigest(), 16) % len(WEIGHTS)
    pick = WEIGHTS[i]
    prev = prev_cast()
    # 🔴 밀기는 **3d 가 연속될 때만** 이다 (2026-09-04 · ADR-0273). 화풍이 둘이라
    #    옛 「직전과 같으면 무조건 민다」는 **강제 교대**가 되어 3편에 1편이 아니라
    #    2편에 1편이 나온다 — 사용자가 정한 비율이 조용히 틀어진다.
    #    2d 는 기본이라 연속돼도 정상이다.
    if pick == prev == "3d":
        pick = "2d"
        print("2d   (해시는 3d 였지만 직전 편도 3d 라 기본으로 되돌렸다)")
    else:
        print(pick)
```

🔴 `prev_cast()` 안의 `if c in CASTS` 는 그대로 둔다 — 재고의 `flat`·`paint` 를 「직전 편」으로 안 세게 되는데, 그게 맞다(은퇴한 화풍은 비율 계산에서 빠진다).

- [x] **Step 2: `pick-cast.test.sh` 를 만든다**

```bash
#!/usr/bin/env bash
# pick-cast.py 동작 검증 — 화풍이 둘로 준 뒤 «3편에 1편» 이 실제로 나오는지 본다.
# 🔴 왜 생겼나 (2026-09-04 · ADR-0273): 옛 「직전과 같으면 한 칸 민다」가 2종에서는
#    강제 교대가 되어 2편에 1편을 낸다. 그 회귀를 잡을 자리가 없었다.
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
t() { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi; }

# 값은 2d·3d 둘뿐이다
OUT="$(for i in $(seq 1 40); do python3 scripts/pick-cast.py "슬러그$i" | awk '{print $1}'; done)"
t "2d·3d 외의 값이 안 나온다" "$(echo "$OUT" | grep -cvE '^(2d|3d)$')" "^0$"

# 비율 — 40개 중 3d 가 8~19개 (기대 13개 · 해시 편차와 «직전» 밀기를 감안한 폭)
N3="$(echo "$OUT" | grep -c '^3d$')"
t "3d 가 3편에 1편꼴이다 (40개 중 8~19개, 받음: $N3)" \
  "$([ "$N3" -ge 8 ] && [ "$N3" -le 19 ] && echo ok || echo "no($N3)")" "^ok$"

[ $FAIL -eq 0 ] && echo "✅ 전부 통과" || { echo "❌ 실패 있음"; exit 1; }
```

```bash
chmod +x scripts/pick-cast.test.sh
```

- [x] **Step 3: 비율 시험 실행**

```bash
./scripts/pick-cast.test.sh
```

Expected: `✅ 전부 통과`. 🔴 실패하면 Step 1 의 밀기 조건(`pick == prev == "3d"`)을 확인한다 — 여기가 틀리면 교대가 된다.

- [x] **Step 4: S70 재고 보호 — 실패하는 시험을 먼저 쓴다**

`scripts/check-storyboard.test.sh` 의 S88 블록 뒤에 붙인다:

```bash
# ── S70 화풍 사전이 둘로 줄었다 · 재고는 지킨다 (ADR-0273)
t "S70 새 편의 2d 를 받는다" \
  "$(cnt 'S70' "$(mk s70_2d "meta['cast']='2d'" 2026-09-05)")" "^0$"
t "S70 새 편의 3d 를 받는다" \
  "$(cnt 'S70' "$(mk s70_3d "meta['cast']='3d'" 2026-09-05)")" "^0$"
t "S70 새 편의 flat 을 반려한다" \
  "$(cnt 'S70' "$(mk s70_flat_new "meta['cast']='flat'" 2026-09-05)")" "^1$"
t "S70 새 편의 paint 를 반려한다" \
  "$(cnt 'S70' "$(mk s70_paint_new "meta['cast']='paint'" 2026-09-05)")" "^1$"
t "S70 은퇴 전 편의 flat 은 통과시킨다 (재고 재렌더)" \
  "$(cnt 'S70' "$(mk s70_flat_old "meta['cast']='flat'" 2026-09-02)")" "^0$"
t "S70 은퇴 전 편의 paint 는 통과시킨다 (재고 재렌더)" \
  "$(cnt 'S70' "$(mk s70_paint_old "meta['cast']='paint'" 2026-09-02)")" "^0$"
```

- [x] **Step 5: 시험이 실패하는지 확인**

```bash
./scripts/check-storyboard.test.sh 2>&1 | grep "S70"
```

Expected: `S70 새 편의 2d 를 받는다` 가 `✗` (아직 `2d` 가 사전에 없다), `flat`·`paint` 반려 둘도 `✗`.

- [x] **Step 6: `check-storyboard.py` 를 고친다**

109행:

```python
CASTS = ("flat", "3d", "paint")   # 🔴 clay 폐기 (2026-09-03 · ADR-0209) — 재고 0편이라 소급할 게 없다
```

→

```python
# 🔴 화풍은 둘이다 (2026-09-04 · ADR-0273). `pick-cast.py` 의 `CASTS` 와 **같은 값**이어야
#    한다 — 갈리면 룰렛이 준 값을 게이트가 반려한다.
CASTS = ("2d", "3d")
# 🔴 은퇴한 화풍. 지운 게 아니다 — `flat` 9편 · `paint` 7편의 **재고 재렌더**가 있어서
#    프롬프트·앵커·CTA 를 남겼다. clay 를 사전까지 지운 이유는 재고가 0편이라서다(ADR-0209).
LEGACY_CASTS = ("flat", "paint")
# 🔴 은퇴 신설일. `STYLE_CUTOFF`(08-28)로는 **재고를 못 덮는다** — flat 편이 09-01·09-02 라
#    이미 그 문턱을 지난다. 그냥 빼면 그 편들의 재렌더가 반려된다.
RETIRE_CUTOFF = date(2026, 9, 4)
```

S70 판정부(2372-2377):

```python
    _style_new = (_episode_date(folder) or STYLE_CUTOFF) >= STYLE_CUTOFF
    _cast_val = str(meta.get("cast") or "").strip()
    if _style_new and _cast_val not in CASTS:
```

→

```python
    _ep_date = _episode_date(folder)
    _style_new = (_ep_date or STYLE_CUTOFF) >= STYLE_CUTOFF
    # 🔴 은퇴 전 편은 옛 사전도 받는다 (ADR-0273) — 재고 재렌더를 막지 않는다.
    _allowed = CASTS if (_ep_date or RETIRE_CUTOFF) >= RETIRE_CUTOFF else CASTS + LEGACY_CASTS
    _cast_val = str(meta.get("cast") or "").strip()
    if _style_new and _cast_val not in _allowed:
```

그리고 바로 아래 오류 문구의 `{'·'.join(CASTS)}` 를 `{'·'.join(_allowed)}` 로 바꾼다 — 안 그러면 재고 편에게 「2d·3d 중 하나」라고 **틀린 안내**를 한다.

- [x] **Step 7: 시험 통과 확인**

```bash
./scripts/check-storyboard.test.sh 2>&1 | grep -E "S70|S88"
```

Expected: 전부 `✓`.

- [x] **Step 8: 진짜 재고 편으로 확인 — 제일 비싼 회귀**

```bash
python3 scripts/check-storyboard.py "output/drafts/2026-09-02-내가하려고했는데" 2>&1 | grep -c "S70"
```

Expected: `0` (이 편은 `flat` 이고 09-02 라 통과해야 한다).

🔴 **이 확인을 빼먹으면 안 된다** — 픽스처는 통과하는데 진짜 재고가 막히는 일이 이 레포에서 실제로 났다.

- [x] **Step 9: 커밋**

```bash
git add scripts/pick-cast.py scripts/pick-cast.test.sh scripts/check-storyboard.py scripts/check-storyboard.test.sh
git commit -m "화풍은 2D·3D 둘이다 — 재고는 날짜 문턱으로 지킨다 (ADR-0273)"
```

---

## Task 6: 준비 에셋 둘 — 없으면 첫 3D 편이 죽는다

**Files:**
- Create: `brand/assets/cta/R5-3d.png`
- Modify: `brand/assets/style-anchors/2d.png`

**Interfaces:**
- Consumes: Task 5 (룰렛이 `3d` 를 낸다)
- Produces: `use-cta.sh` 가 R1~R5 전부에서 `3d` 를 찾을 수 있다.

- [x] **Step 1: 지금 비어 있는 걸 확인**

```bash
ls brand/assets/cta/ | grep "^R5"
```

Expected: `R5.png` 하나만 (그건 옛 `2d` 이름이다). `R5-3d.png` 이 없다.

- [x] **Step 2: `R5.png` 이 무엇을 그린 건지 먼저 본다**

🔴 `R5` 는 소스 프롬프트가 없다(`R5.prompt.txt` 가 없는 유일한 변형이다). 실물을 봐야 3D 판을 같은 장면으로 만들 수 있다.

실측 확인됨 — **밀리와 토리의 뒷모습**이 노을 지는 골목을 나란히 걸어간다. 밀리는 노란 우비·빨간 장화, 토리는 초록 집업 후드·베이지 반바지·주황 운동화. 둘 다 **뒤에서** 본 전신이고 화면 위쪽은 노을로 비어 있다.

- [x] **Step 3: `R5-3d.png` 을 굽는다**

`brand/assets/cta/R5-3d.prompt.txt` 에 저장한다. 규격은 `R4-3d.prompt.txt` 와 같은 꼴이다(스타일 잠금 → 한국어 장면 → CAST → 참조 줄):

```
🔴 MATCH THE RENDERING STYLE OF THE ATTACHED CHARACTER SHEETS EXACTLY. From those
sheets take BOTH the identity AND the rendering technique — the volumetric 3D
geometry, the skin shading, the fabric thickness, the lighting and the floor
shadow. Render the street and every prop in that same 3D technique, never as a
flat drawing behind a 3D figure. STYLE LOCK (identical in every cut of every
episode): Pixar-quality 3D animation render — real volumetric geometry, soft
subsurface-scattering skin, fabric with visible weave and thickness, individually
shaded hair, cinematic soft key light with a warm rim light, gentle contact
shadows on the ground. NO outlines and NO cel-shading. Soft pastel palette.
COLOUR LOCK: Milli's curly bob is LIGHT AUBURN #E07850 (pale orange-apricot) —
NEVER dark brown; Tori's spiky hair is DARK BROWN #603830. The two children's
hair colours must stay clearly different.

노을 지는 좁은 골목. 밀리와 토리가 **뒤에서 보이는 전신**으로 나란히 걸어간다 — 둘 다
카메라를 등지고 골목 끝의 해를 향한다. 돌바닥, 양옆으로 낮은 집과 화분. 어느 편에도
붙일 수 있는 **일반적인 장면**이다 — 특정 사건·소품을 그리지 않는다. 화면 위 25% 는
노을로 비운다(글자가 얹힌다).

CAST (fixed actors — draw them EXACTLY like this):
· Milli, a 6-year-old girl with SHORT CURLY AUBURN hair, wearing a YELLOW RAINCOAT
  and RED RAIN BOOTS with BARE LEGS between the coat hem and the boots
· Tori, a 7-year-old boy with SPIKY DARK-BROWN hair, wearing a GREEN ZIP-UP HOODIE,
  BEIGE SHORTS and ORANGE SNEAKERS
· Both children are seen from BEHIND — we see the backs of their heads, the back of
  the raincoat hood and the back of the hoodie. Do NOT turn either face to camera.
· Every person has EXACTLY two arms, two hands, two legs and two feet, all connected.

--- 참조: brand/assets/character/3d/milli.png,brand/assets/character/3d/tori.png · 비율: 9:16 · 배경: scene
```

🔴 **참조를 반드시 붙인다.** 프롬프트로 3D 를 지정하면 진다 — ADR-0050 실측: 참조 없이 **1/8**, 2D 참조 **0/4**.

- [x] **Step 4: `use-cta.sh` 가 찾는지 확인**

```bash
ls brand/assets/cta/R5-3d.png && echo OK
```

Expected: `OK`

- [x] **Step 5: `2d` 앵커를 다시 굽는다**

2026-08-27 반려 사유가 앵커의 **굵고 어두운 선**이었다. 시트(`milli-cut.png`)의 선은 이미 부드러운 갈색이므로 **시트를 참조로 붙여** 선 굵기를 그쪽으로 끌어온다.

`brand/assets/style-anchors/2d.prompt.txt` 에 저장한다:

```
🔴 MATCH THE LINE WEIGHT AND COLOUR OF THE ATTACHED CHARACTER SHEET EXACTLY. The
outlines in this drawing must be THIN and WARM DARK-BROWN — the same weight as the
sheet's. Do NOT use heavy black outlines.

STYLE LOCK: flat cartoon illustration, THIN warm dark-brown outlines of even
weight, flat fills with at most one soft shade per surface, soft pastel palette,
no gradients, no texture, no 3D shading.

밤의 아이 방. 밀리가 침대 가장자리에 걸터앉아 문 쪽을 본다 — 문틈으로 복도의 따뜻한
불빛이 들어온다. 창밖은 짙은 남보라 밤하늘에 초승달. 방은 어둡지만 무섭지 않다.

CAST (fixed actor — draw exactly like this):
· Milli, a 6-year-old girl with SHORT CURLY AUBURN hair (not long, not straight,
  hair must not pass her ears), wearing a YELLOW RAINCOAT and RED RAIN BOOTS with
  BARE LEGS between the coat hem and the boots

--- 참조: brand/assets/character/milli-cut.png · 비율: 9:16 · 배경: scene
```

🔴 **재고 `2d` 편 2건(`잘크는신호`·`거짓말`)은 이 앵커로 다시 굽지 않는다** — 승인된 편의 배우가 바뀐다(ADR-0118 이 앵커를 고치는 대신 은퇴시킨 바로 그 이유).

- [x] **Step 6: 사람이 본다**

옛 앵커와 새 앵커를 **둘 다** `SendUserFile` 로 보낸다(나란히 봐야 선 굵기 차이가 보인다). 판정: 선이 `milli-cut.png` 만큼 부드러운가, 우비·장화·머리색이 그대로인가.

- [x] **Step 7: 커밋 (승인 후)**

```bash
git add brand/assets/cta/R5-3d.png brand/assets/style-anchors/2d.png
git commit -m "R5-3d CTA 와 부드러워진 2d 앵커 (ADR-0273)"
```

---

## Task 7: 문서 정합 — 지금은 README 가 옳고 코드가 틀렸다

**Files:**
- Modify: `docs/DESIGN-STANDARD.md` (§6)
- Modify: `brand/assets/character/README.md` (「화풍 = 3D」 절)

- [x] **Step 1: `DESIGN-STANDARD.md` §6 화풍 표를 고친다**

```bash
grep -n "화풍" docs/DESIGN-STANDARD.md | head
```

표를 이 값으로 맞춘다:

| 명령어 | `meta.cast` | 상태 |
|---|---|---|
| «2d» | `2d` | 새 편 기본 |
| «3D» | `3d` | 3편에 1편 |
| «플랫» | `flat` | 은퇴 — 재고 재렌더 전용 |
| «그림책» | `paint` | 은퇴 — 재고 재렌더 전용 |
| «클레이» | `clay` | 폐기 (ADR-0209) |

- [x] **Step 2: `brand/assets/character/README.md` 의 「화풍 = 3D」 절을 고친다**

🔴 **캐스팅 규칙 본문은 그대로 둔다** — 「노란 우비 + 빨간 장화는 시그니처다. 실내 장면이라도 갈아입히지 않는다」는 **원래 옳았고**, 이 작업이 코드를 그쪽으로 되돌린 것이다. 고칠 것은 화풍 절의 「정본은 `3d/` 다」 한 줄이다:

```markdown
## 🔴 화풍 = 2D 기본 · 3D 3편에 1편 (2026-09-04 · ADR-0273)

`2d/`(외곽선 플랫)가 새 편의 기본이고 `3d/` 는 3편에 1편이다. 편마다 `meta.cast` 가
정본이고 값은 `pick-cast.py` 가 준다. 턴어라운드 시트는 `sheets/{2d,3d}/` 에 있다.
```

- [x] **Step 3: 인용 검사 + 하네스**

```bash
python3 scripts/check-adr-citations.py 2>&1 | tail -3 && python3 scripts/check-harness.py 2>&1 | tail -2
```

Expected: `✅ 하드 실패 없음` + `✅ 하네스 계약 통과`

- [x] **Step 4: 커밋**

```bash
git add docs/DESIGN-STANDARD.md brand/assets/character/README.md
git commit -m "문서를 코드와 맞춘다 — 화풍 2종·우비 상시 (ADR-0273)"
```

---

## Task 8: 나머지 시트 5판 — Task 4 가 ✅ 일 때만

🔴 **Task 4 Step 5 가 ❌ 였으면 이 태스크를 하지 말고 설계 대안(뷰별 파일)으로 간다.**

**Files:**
- Create: `brand/assets/character/sheets/2d/{mom,dad}.png`
- Create: `brand/assets/character/sheets/3d/{milli,mom,dad}.png`

- [x] **Step 1: 2D 엄마·아빠**

Task 4 Step 2 의 프롬프트에서 `WHO:` 만 바꾼다. 서명은 `brand/assets/character/README.md` 정본에서 가져온다:

```
엄마  Mom with SHOULDER-LENGTH WAVY BROWN hair (reaching her shoulders, not a
      short bob) wearing a YELLOW CARDIGAN over a MINT DRESS, and PALE YELLOW
      FLAT SHOES — an adult never wears Milli's red rain boots
아빠  Dad with SHORT DARK BROWN side-parted hair and a warm friendly face,
      wearing ROUND GLASSES with thin brown rims, a LIGHT BLUE KNIT SWEATER,
      NAVY trousers and BROWN LOAFERS
```

참조는 각각 `brand/assets/character/mom-cut.png` · `dad-cut.png`.

- [x] **Step 2: 3D 세 판**

같은 레이아웃, 화풍만 3D. 🔴 **프롬프트로 3D 를 지정하면 진다** (ADR-0050 실측: 2D 참조 4/4 실패 · 참조 없음 1/8). 기존 3D 시트를 참조로 붙이고 이 문형을 쓴다:

```
Render a DIFFERENT character in the EXACT SAME 3D rendering style as the
attached reference. From the reference take ONLY the rendering technique — the
materials, the lighting, the surface finish. Do NOT copy the person.
WHO TO DRAW: <위 서명>
```

참조: `brand/assets/character/3d/milli.png` · `3d/mom.png` · `3d/dad.png`.

- [x] **Step 3: 다섯 판을 사람이 본다**

`SendUserFile` 로 다섯 장을 한 번에 보낸다. 판정은 Task 4 Step 4 와 같다 + **여섯 판이 서로 같은 배우로 읽히나**.

- [x] **Step 4: 커밋 (승인 후)**

```bash
git add brand/assets/character/sheets/
git commit -m "턴어라운드 시트 6판 완성 — 밀리·엄마·아빠 × 2D·3D (ADR-0273)"
```

---

## Task 9: 시트를 실제로 쓰게 배선한다 — 안 하면 6판이 죽은 에셋이다

🔴 **Task 8 이 끝난 뒤에 한다.** 여섯 판이 다 있어야 `sheet_of()` 가 반쪽으로 안 돈다.

**Files:**
- Modify: `scripts/gen-scenes.sh` (78-98 — `sheet_of()`)

**Interfaces:**
- Consumes: Task 4·8 (`sheets/{2d,3d}/{milli,mom,dad}.png` 여섯 판)
- Produces: 밀리·엄마·아빠 컷이 턴어라운드 시트를 참조로 받는다. 토리·오냐·선생님은 옛 시트를 계속 쓴다.

- [x] **Step 1: 지금 배선을 읽는다**

```bash
sed -n '78,98p' scripts/gen-scenes.sh
```

`CAST2D` 가 `cast in ("2d","paint")` 로 2D/3D 를 가르고, `SHEET_2D`/`SHEET_3D` 표에서 배역별 파일을 고른다.

- [x] **Step 2: 턴어라운드 우선 층을 얹는다**

🔴 **`CAST2D` 의 뜻을 바꾸지 않는다.** `flat` 은 은퇴했지만 재고 9편이 3D 시트를 쓰고 있고, 여기를 건드리면 그 편들의 배우가 바뀐다.

`sheet_of()` 를 이렇게 고친다:

```python
# 🔴 턴어라운드 시트가 있으면 그걸 먼저 쓴다 (2026-09-04 · ADR-0273). 정면 1포즈
#    시트로는 모델이 뒷모습·측면을 그릴 근거가 없어 배우가 흔들렸다.
#    🔴 «있으면»이다 — 토리·오냐·선생님은 턴어라운드가 없어서 옛 시트로 떨어진다.
SHEET_TURN = {"밀리": "milli.png", "엄마": "mom.png", "아빠": "dad.png"}
def sheet_of(w):
    """턴어라운드 > 3D > 2D. 없는 배우는 None."""
    _dir = "2d" if CAST2D else "3d"
    if w in SHEET_TURN:
        _rel = os.path.join("sheets", _dir, SHEET_TURN[w])
        if os.path.exists(os.path.join(ROOT, "brand/assets/character", _rel)):
            return _rel, ("2D" if CAST2D else "3D")
    # 🔴 편이 meta.cast:"2d" 를 들면 2D 시트를 쓴다 (2026-08-25 · 잘크는신호 — 2D 로
    #    승인된 편의 부분 재생성이 3D 배우를 데려왔다). 기본은 3D(ADR-0050).
    if CAST2D:
        pass
    elif w in SHEET_3D and os.path.exists(os.path.join(ROOT, "brand/assets/character", SHEET_3D[w])):
        return SHEET_3D[w], "3D"
    if w in SHEET_2D and os.path.exists(os.path.join(ROOT, "brand/assets/character", SHEET_2D[w])):
        return SHEET_2D[w], "2D"
    return None, None
```

- [x] **Step 3: 새 편이 턴어라운드를 집는지 확인**

```bash
python3 - <<'PY'
import subprocess, sys
out = subprocess.run(["bash", "-c",
  "grep -n 'sheets/' scripts/gen-scenes.sh"], capture_output=True, text=True)
print(out.stdout or "❌ sheets/ 참조가 없다")
PY
```

Expected: `SHEET_TURN` 과 `os.path.join("sheets", ...)` 두 줄이 보인다.

- [x] **Step 4: 재고 편이 안 깨지는지 확인 — 제일 중요한 회귀**

`flat` 재고 편으로 장면 생성을 **드라이런**한다(실제로 굽지 않는다 — API 비용이 든다). `gen-scenes.sh` 가 시트를 고르는 지점까지만 돌려 어떤 파일을 집는지 본다:

```bash
grep -n "sheet_of\|SHEET_TURN\|SHEET_3D" scripts/gen-scenes.sh | head
```

판정: 토리·오냐·선생님은 `SHEET_TURN` 에 **없으므로** 옛 경로로 떨어져야 한다. 🔴 `SHEET_TURN` 에 여섯 배역을 다 넣으면 없는 파일을 집어 `None` 이 나오고 그 배우가 시트 없이 구워진다.

- [x] **Step 5: 커밋**

```bash
git add scripts/gen-scenes.sh
git commit -m "장면 생성이 턴어라운드 시트를 먼저 집는다 (ADR-0273)"
```

---

> **실행 기록 2 (2026-09-04):** Task 4~9 완료. 계획에서 달라진 점 넷 —
> ① **Task 5 의 밀기 규칙을 없앴다.** 계획은 「3d 가 연속될 때만 민다」였는데, 새 짝 시험이
>   그것도 비율을 깬다는 걸 잡았다(`prev_cast()` 가 재고의 3d 를 찾아 슬러그 60개 전부 2d).
>   가중치만으로 «3편에 1편»이 정확히 나온다 — 실측 19/60.
> ② **Task 9 의 갈래를 `CAST2D` 가 아니라 «명시된 2d·3d»로 좁혔다.** `CAST2D` 는 `paint` 도
>   참이라 재고 편이 새 시트로 넘어간다 — 승인된 편의 참조가 바뀐다.
> ③ 🔴 **계획에 없던 결함을 잡았다 — 격자 시트가 «구도»로 샌다.** 앵커 1차가 같은 장면을
>   두 칸으로 그렸다. Task 9 로 모든 새 편이 격자 시트를 받으므로 앵커만의 문제가 아니다.
>   `gen-scene.sh` REFNOTE 에 방지선 + `gen-scene.test.sh` 로 묶었다.
> ④ 엄마 2D 시트를 한 번 버렸다 — 배치 지시의 낱말(FRONT·HAPPY)이 **라벨로 그려졌다.**

## Task 10: 게이트 통과 후 도착

- [ ] **Step 1: 전체 게이트**

```bash
./scripts/premerge-check.sh
```

Expected: 통과. 🔴 실패하면 그 자리를 고치고 다시 돈다 — **게이트가 유일한 심판이다** (CI 도 사람 리뷰어도 없다).

- [ ] **Step 2: 도착**

```bash
./scripts/branch-finish.sh
```

🔴 **«끝» = main 도착이다.** 로컬 커밋도 열린 PR 도 끝이 아니다. `branch-finish.sh` 가 push → PR → 게이트 → 머지까지 간다.

- [ ] **Step 3: 다른 세션에 알린다**

이 작업은 공용 하네스(`scene-prompt.py`·`check-prompts.py`·`check-storyboard.py`·`pick-cast.py`)를 바꿨다. `ListAgents` → `SendMessage` 로 알린다: **「밀리는 이제 모든 컷에서 우비다. 화풍은 2d·3d 둘. 재고 flat·paint 편은 09-04 이전이라 계속 통과한다.」**

---

## 검증 요약

| 무엇 | 명령 | 기대 |
|---|---|---|
| A 가 먹었나 | `python3 scripts/scene-prompt.py "output/drafts/2026-09-02-내가하려고했는데" --show 1 \| grep -c "NO raincoat"` | `0` |
| 장화가 남았나 | 같은 출력에 `grep -c "LEGS and FEET"` | `0` |
| S88 | `./scripts/check-storyboard.test.sh` | `✅ 전부 통과` |
| 비율 | `./scripts/pick-cast.test.sh` | `✅ 전부 통과` |
| 🔴 재고 | `python3 scripts/check-storyboard.py "output/drafts/2026-09-02-내가하려고했는데" \| grep -c S70` | `0` |
| 하네스 | `python3 scripts/check-harness.py` | `✅ 하네스 계약 통과` |
| 전체 | `./scripts/premerge-check.sh` | 통과 |

## 안 하는 것

- 재고 편의 우비 소급 재생성 · `flat`·`paint` 편의 재예약
- 재고 `2d` 편 2건을 새 앵커로 재렌더 (승인된 편의 배우가 바뀐다)
- 토리·오냐·선생님의 턴어라운드 시트
- `CASTS` 를 한 곳으로 합치는 리팩터링

## 미리 아는 대가

- **잠자리 편에서 밀리가 우비를 입고 잔다.** 사용자 확정(「예외 없음」)대로 간다 — 첫 잠자리 편은 눈으로 확인한다.
- 예약된 `flat`·`paint` 편이 남아 있으면 그대로 나가서 피드가 한동안 네 화풍처럼 보인다.
