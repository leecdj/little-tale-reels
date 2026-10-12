# 계획 A — 간판·CTA 문구·측정 노출 구현 계획

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 릴스 1순위 행동이 «제품 유입»으로 바뀐 것을 간판·꼬리 문구·성과 표에 반영하고, 그 셋이 다시 어긋나지 않게 기계를 심는다.

**Architecture:** 세 자리를 각각 **이미 있는 장치**로 고친다. 간판은 `check-profile.py` 에 규칙 하나(`N9`)를 더하고 `brand/profile.json` 을 실물에 맞춘다. 꼬리 문구는 `SOFT_HISTORY` 에 **날짜 행**을 얹어 재고 41편이 자기 날짜 값으로 계속 통과하게 한다. 측정은 칸을 새로 만들지 않는다 — `profile_visits` 는 이미 있고 `rank-performance.py` 가 안 찍을 뿐이라 **표에 세우기만** 한다.

**Tech Stack:** Python 3 (표준 라이브러리만) · bash 짝 시험(`*.test.sh`) · JSON 정본 파일

**Spec:** `docs/superpowers/specs/2026-10-12-reel-concept-values-through-story-design.md`

## Global Constraints

- **해요체 하나. 합니다체 금지.** CTA·간판도 예외 없다 (`CLAUDE.md` 절대룰 1).
- **가격·할인 프로모 언급 금지** (절대룰 5). `check-profile.py` 의 `MONEY` 정규식은 `\d[\d,]*\s*원|할인|세일|특가|프로모|무료체험` 이다 — 「무료로」는 안 걸린다(실측 확인).
- **간판 치수:** 이름칸 ≤ 30자 · 소개글 **정확히 4줄** · 한 줄 ≤ 30자 · 전체 ≤ 150자 (`NAME_MAX`·`BIO_LINES`·`BIO_LINE_MAX`·`BIO_MAX`).
- **새 문구는 «날짜 행»으로만 넣는다.** 상수를 덮어쓰지 않는다 — 나간 41편이 자기 날짜 값으로 통과해야 한다.
- **자기가 만진 파일만 `git add`.** `git add -A` · `git add .` · `git commit -a` 금지(`settings.json` deny).
- **`brand/profile.json` 은 실물의 사본이 아니다.** 인스타 앱에 옮겨 적는 것은 사람 몫이고, 옮긴 뒤 `applied` 를 갱신한다(P8).
- **이 계획은 `docs/DIRECTION.md` 를 건드리지 않는다.** 그 문서는 사장님만 고친다.

## Review Focus

1. **행동 칸이 이모지·서명만일 때** — 「👇 by Little Tale 리틀테일」처럼 동사가 없으면 반려해야 한다. 실제로 그 상태로 실물에 올라가 있었다. → Task 1
2. **전환일 «이전» 슬러그 편이 새 문구로 반려되는 회귀** — 날짜 행의 존재 이유가 그것이다. 양방향으로 못 박는다. → Task 3
3. **`profile_visits` 가 63편 전부 `null` 일 때** — 표가 깨지지 않고 「—」로 서야 한다. 지금 실제 상태가 이것이다. → Task 4
4. **`profile_visits` 는 있는데 `reach` 가 없을 때** — 방문/도달 비율에서 0으로 나누면 터진다. → Task 4
5. **소개글이 4줄이 아닐 때 `bio_roles` 짝** — 줄을 지우고 역할을 안 지우면 조용히 어긋난다. 이미 `N2` 가 보지만 Task 1 이 줄 수를 만지므로 회귀를 박는다. → Task 1

---

## Task 1: 간판 «행동 칸» 기계 (`N9`)

소개글 넷째 줄은 역할이 **«행동 하나»**다(`ADR-0157` D3). 실물이 그 자리를 서명으로 채운 채
올라가 있었고 기계가 못 잡았다. 해요체 종결로 끝나는지 본다.

**Files:**
- Modify: `scripts/check-profile.py` (규칙 추가)
- Test: `scripts/check-profile.test.sh` (표본 추가)

**Interfaces:**
- Consumes: 없음 (첫 과업)
- Produces: `check-profile.py` 가 `N9` 로 반려하는 동작. Task 2 가 이 검사기를 통과해야 한다.

- [ ] **Step 1: 떨어져야 하는 표본을 짝 시험에 박는다**

`scripts/check-profile.test.sh` 에서 `variant` 정의 **뒤**, 기존 표본들 사이에 넣는다.

```bash
# ── N9. 소개글 마지막 줄은 «행동»이다 (2026-10-12 신설) ──────────────────
# 🔴 실물이 이 자리를 「👇 by Little Tale 리틀테일」(서명)로 채운 채 올라가 있었다.
#    눌러야 할 이유가 한 줄도 없는 간판이 그래서 생겼다. 동사가 있어야 한다.
variant "N9 행동 칸이 서명이면 반려" fail "N9" \
  'd["bio"][3] = "👇 by Little Tale 리틀테일"'
variant "N9 행동 칸이 이모지뿐이면 반려" fail "N9" \
  'd["bio"][3] = "👇"'
variant "N9 해요체로 끝나면 통과" pass "-" \
  'd["bio"][3] = "무료로 만들어 보세요 👇"'
# 🔴 Task 1 이 줄 수를 만지므로 bio_roles 짝 회귀를 같이 박는다 (Review Focus 5)
variant "N2 줄을 지우고 역할을 안 지우면 반려" fail "N2" \
  'd["bio"] = d["bio"][:3]'
```

- [ ] **Step 2: 돌려서 떨어지는 것을 본다**

Run: `./scripts/check-profile.test.sh`
Expected: `N9 행동 칸이 서명이면 반려` 와 `N9 행동 칸이 이모지뿐이면 반려` 가 **✗** (아직 규칙이 없어서 pass 로 판정된다)

- [ ] **Step 3: 규칙을 심는다**

`scripts/check-profile.py` 의 `check()` 안, `bio_roles` 짝 검사(`N2`) **바로 뒤**에 넣는다.

```python
    # ── N9. 소개글 마지막 줄은 «행동»이다 ── (2026-10-12 신설)
    #
    # 🔴 네 줄의 역할은 누구·무엇을 얻나·왜 여기·**행동 하나**다(ADR-0157 D3).
    #    2026-10-12 실측에서 실물의 넷째 줄이 「👇 by Little Tale 리틀테일」이었다 —
    #    **서명이지 행동이 아니다.** 링크는 걸려 있는데 누르라는 말이 없는 간판이
    #    그렇게 섰다. 이 레포의 대표 사고는 «실패»가 아니라 «헛돎»이라(CLAUDE.md §9)
    #    역할 이름만 있고 그 역할을 안 지키는 자리를 기계가 본다.
    # 🔴 자는 **해요체 종결**이다 — 절대룰 1 이 이미 해요체 하나로 못 박았으므로
    #    새 규격을 만드는 게 아니라 그 룰을 이 칸에 대는 것이다.
    #    이모지와 공백은 떼고 본다(「…보세요 👇」가 정상 꼴이다).
    if len(bio) == BIO_LINES:
        _last = re.sub(r"[^\w가-힣.!?]+$", "", (bio[-1] or "").strip())
        if not re.search(r"(세요|해요|어요|아요|예요|에요|요)[.!?]?$", _last):
            fails.append(
                f"N9 소개글 마지막 줄이 «행동»이 아니다: {bio[-1]!r} — 이 칸의 역할은 "
                f"«행동 하나»다(ADR-0157 D3). 서명·해시태그·이모지만 두면 방문자가 "
                f"누를 이유를 못 받는다. 해요체로 무엇을 하라고 적어라")
```

- [ ] **Step 4: 돌려서 통과를 본다**

Run: `./scripts/check-profile.test.sh`
Expected: 전부 **✓** · 마지막 줄이 `✅` 로 끝난다

- [ ] **Step 5: 커밋**

```bash
git add scripts/check-profile.py scripts/check-profile.test.sh
git commit -m "간판 «행동 칸»을 기계가 본다 (N9)

소개글 넷째 줄의 역할은 «행동 하나»인데(ADR-0157 D3), 2026-10-12 실측에서 실물이
그 자리를 「👇 by Little Tale 리틀테일」 서명으로 채운 채 올라가 있었다. 링크는 걸려
있는데 누르라는 말이 없는 간판이 그렇게 섰다. 자는 해요체 종결 — 절대룰 1 을 이 칸에
대는 것이지 새 규격이 아니다.

Co-Authored-By: Claude Opus 5 <noreply@anthropic.com>"
```

---

## Task 2: 간판 문안 — 실물과 맞추고 빈 두 칸을 채운다

**Files:**
- Modify: `brand/profile.json`

**Interfaces:**
- Consumes: Task 1 의 `N9` (이 문안이 그 규칙을 통과해야 한다)
- Produces: 없음 (데이터)

- [ ] **Step 1: 지금 값과 실물을 나란히 찍어 둔다**

Run:
```bash
python3 -c "
import json
d=json.load(open('brand/profile.json',encoding='utf-8'))
print('name :', d['name'])
for i,l in enumerate(d['bio'],1): print(f'bio{i} :', l)
"
```
Expected: `name` 이 `리틀테일 · 아이 말 읽는 법` · `bio2` 에 「여섯 살 밀리가 보여주는」이 있다

실물(2026-10-12 인스타 공개 페이지 실측)은 이렇다. 이 둘이 갈려 있는 것이 이 과업의 이유다.

```
이름 : Little Tale 리틀테일 · 속마음 동화
bio1 : 아이의 마음을 이해하고,
bio2 : 전하고 싶은 가치를 동화로 들려주세요 🌱
bio3 : 아이가 주인공이 되는 맞춤 동화 🎁
bio4 : 👇 by Little Tale 리틀테일
```

- [ ] **Step 2: 문안을 바꾼다**

`brand/profile.json` 의 `name` · `bio` · `bio_roles` 를 아래로 바꾼다. 다른 칸은 안 건드린다.

```json
  "name": "Little Tale 리틀테일 · 속마음 동화",
  "bio": [
    "「왜 그러는지 모르겠어」 싶은 4~8세 아이 부모",
    "아이 마음을 읽고, 전하고 싶은 가치를 동화로 🌱",
    "아이 이름과 사진으로 주인공이 되는 맞춤 동화",
    "무료로 만들어 보세요 👇"
  ],
  "bio_roles": [
    "누구",
    "무엇을 얻나",
    "왜 여기",
    "행동 하나"
  ],
```

그리고 `bio_why_2` 바로 뒤에 왜 바뀌었는지를 적는 칸을 더한다.

```json
  "bio_why_2026_10_12": "🔴 축이 «발견»에서 «발견 + 전달»로 넓어졌다 — 랜딩 히어로가 「잔소리 대신, 아이가 주인공인 동화로 들려주세요」로 바뀌었고 릴스 1순위 행동이 팔로우에서 제품 유입으로 갔다(설계서 2026-10-12). 사장님이 실물을 먼저 바꾸셨고 이 파일이 안 따라가 있었다. 실물의 2·3줄을 살리고 비어 있던 «누구»와 «행동» 두 칸을 채웠다. 🔺 **밀리 이름이 빠졌다** — ADR-0442 가 실측으로 넣은 줄이다(캡션 47개에 밀리 0회 · 화면에선 181회 연기 지시). 되살릴지는 설계서 §9-2 에서 사장님이 정한다. 🔺 **이름칸은 실물을 그대로 적었다** — 「속마음 동화」(시리즈명)가 검색어로 맞는지는 설계서 §9-1 에서 정한다.",
```

- [ ] **Step 3: 검사기를 돌린다**

Run: `python3 scripts/check-profile.py`
Expected: `✅ 간판 검사 통과` · 치수가 이렇게 찍힌다 — 1줄 27자 · 2줄 27자 · 3줄 25자 · 4줄 13자 · 전체 95/150 · 이름칸 25/30

- [ ] **Step 4: 짝 시험이 안 깨졌는지 본다**

Run: `./scripts/check-profile.test.sh`
Expected: 전부 **✓** (표본들이 `brand/profile.json` 을 바탕으로 변형을 만들기 때문에 정본이 바뀌면 같이 돈다)

- [ ] **Step 5: 커밋**

```bash
git add brand/profile.json
git commit -m "간판 — 실물과 맞추고 비어 있던 «누구»·«행동» 두 칸을 채운다

사장님이 실물을 먼저 바꾸셨고 이 파일이 안 따라가 있었다(이름칸·소개 4줄 전부).
실물의 2·3줄은 살리고, 네 역할 중 비어 있던 둘을 채운다 — 4~8세 부모를 부르지 않고
있었고, 행동 칸이 「👇 by Little Tale 리틀테일」 서명이라 누를 이유가 없었다.

🔺 열린 것 둘은 설계서 §9 에 있다: 이름칸을 「속마음 동화」로 둘지, 밀리 이름(ADR-0442)을
되살릴지. 둘 다 사장님이 정한다.
🔴 실물에 옮겨 적는 것은 사람 몫이고(P8), 옮긴 뒤 applied 를 갱신한다.

Co-Authored-By: Claude Opus 5 <noreply@anthropic.com>"
```

---

## Task 3: CTA 꼬리 문구 — 과장을 걷고 날짜 행으로 넣는다

현행 「우리 아이 **속마음도** 동화로 들어 보고 싶다면」은 **제품이 아이 감정을 알아낸다**고
말한다. 제품은 그러지 않는다 — 부모가 주제를 고르고 아이가 대화로 이야기를 만든다.
절대룰 7(팩트 추측 금지)에 걸린다.

**Files:**
- Modify: `brand/reel-defaults.json` (`cta.soft` 정본)
- Modify: `scripts/check-storyboard.py` (`SOFT_HISTORY` 맨 위에 날짜 행)
- Test: `scripts/check-storyboard.test.sh`

**Interfaces:**
- Consumes: 없음
- Produces: 슬러그 날짜 ≥ 2026-10-28 인 편이 새 문구를 요구받는다. `S16` 이 본다.

- [ ] **Step 1: 양방향 표본을 짝 시험에 박는다**

`scripts/check-storyboard.test.sh` 의 `NOWSOFT` 정의 **뒤**, 기존 `soft16` 표본들 바로 아래에 넣는다.

```bash
# ── 🔴 2026-10-28 전환 — 「속마음도 동화로 들어 보고 싶다면」은 과장이라 걷었다 ──
#    제품은 아이 감정을 분석하지 않는다(절대룰 7). 양방향으로 못 박는다 —
#    전환일 이전 편이 **옛 문구로 통과**해야 재고 41편이 안 깨진다.
LAUNCHSOFT='우리 아이 속마음도 동화로 들어 보고 싶다면,//[[프로필 링크]]에서 무료로 만들어 보세요'
VALUESOFT='우리 아이가 주인공인 동화,//[[프로필 링크]]에서 무료로 만들어 보세요'
t "10-28 이전 편은 런칭 문구로 통과한다"   "$(soft16 "$(mk soft_1007 "cta['soft']='$LAUNCHSOFT'" 2026-10-12)")" "^0$"
t "10-28 이후 편은 새 문구를 요구한다"     "$(soft16 "$(mk soft_1028 "cta['soft']='$VALUESOFT'"  2026-10-28)")" "^0$"
t "10-28 이후 편이 옛 문구를 쓰면 반려"    "$(soft16 "$(mk soft_old28 "cta['soft']='$LAUNCHSOFT'" 2026-10-28)")" "^1$"
```

- [ ] **Step 2: 돌려서 떨어지는 것을 본다**

Run: `./scripts/check-storyboard.test.sh 2>&1 | grep -E "10-28|✗"`
Expected: `10-28 이후 편은 새 문구를 요구한다` 와 `10-28 이후 편이 옛 문구를 쓰면 반려` 가 **✗**

- [ ] **Step 3: 날짜 행을 얹는다**

`scripts/check-storyboard.py` 의 `SOFT_HISTORY = [` 바로 다음 줄(= 표의 **맨 위**)에 넣는다.
기존 행은 **한 줄도 지우지 않는다.**

```python
    # 🔴 **「속마음도 동화로 들어 보고 싶다면」은 과장이었다** (2026-10-12 · 설계서
    #    「속마음을 1막으로」 §2-1). 그 줄은 **제품이 아이 감정을 알아낸다**고 말하는데,
    #    제품은 그러지 않는다 — 부모가 주제를 고르고 아이가 대화로 이야기를 만든다.
    #    절대룰 7(팩트 추측 금지)에 걸리는 자리라 걷는다.
    #    🔴 시행일을 **앞날(2026-10-28)** 로 둔다 — 이 표의 날짜는 «오늘»이 아니라
    #    **편 슬러그**로 고르므로, 이미 나간 10-26·10-27·10-11 편은 자기 날짜의
    #    런칭 문구로 계속 통과한다. 다음 편(카시트 10-28 · 혼나면서 10-29)부터 새 문구다.
    (date(2026, 10, 28),
     "우리 아이가 주인공인 동화,//[[프로필 링크]]에서 무료로 만들어 보세요"),
```

- [ ] **Step 4: 정본 파일도 같이 옮긴다**

🔴 `S123` 이 「정본 칸과 대본이 같은가」를 보므로 둘이 같이 움직여야 한다.
`brand/reel-defaults.json` 의 `cta.soft` 를 바꾼다.

```json
    "soft": "우리 아이가 주인공인 동화,//[[프로필 링크]]에서 무료로 만들어 보세요"
```

- [ ] **Step 5: 돌려서 통과를 본다**

Run: `./scripts/check-storyboard.test.sh 2>&1 | tail -3`
Expected: `✅ 전부 통과`

- [ ] **Step 6: 나간 편이 안 깨졌는지 전수로 본다**

Run:
```bash
for d in output/drafts/2026-10-26-나사랑해시트 output/drafts/2026-10-27-정리하라면 output/drafts/2026-10-11-아빠한테웃기; do
  echo "── $d"; python3 scripts/check-storyboard.py "$d" 2>&1 | grep -E "S16|계약 통과|계약 검사 실패" | head -3
done
```
Expected: 셋 다 `계약 통과` · `S16` 줄이 안 나온다

- [ ] **Step 7: 커밋**

```bash
git add scripts/check-storyboard.py scripts/check-storyboard.test.sh brand/reel-defaults.json
git commit -m "CTA 꼬리줄에서 과장을 걷는다 — 「속마음도 들어 보고 싶다면」 (2026-10-28 전환)

그 줄은 제품이 아이 감정을 알아낸다고 말하는데 제품은 그러지 않는다. 부모가 주제를
고르고 아이가 대화로 이야기를 만든다. 절대룰 7 에 걸리는 자리라 걷는다. 사장님이 외부에서
받아 온 추천안이 먼저 짚었고 설계서 §2-1 이 그대로 받았다.

날짜 행으로 넣어 시행일을 앞날(10-28)에 둔다 — 이 표는 «오늘»이 아니라 편 슬러그로
고르므로 이미 나간 10-26·10-27·10-11 편은 자기 날짜 값으로 계속 통과한다.
정본(brand/reel-defaults.json)도 같이 옮긴다 — S123 이 둘을 견준다.

Co-Authored-By: Claude Opus 5 <noreply@anthropic.com>"
```

---

## Task 4: 프로필 방문을 성과 표에 세운다

🔴 **칸을 새로 만들지 않는다.** `data/insights/<슬러그>.json` 에 `profile_visits` 가 이미 있고
`log-insight.py --visits N` 이 쓴다. 문제는 **63편 중 0건이 채워져 있고**
`rank-performance.py` 가 그 칸을 **표에 안 찍는다**는 것이다. 안 보이는 칸은 아무도 안 채운다.

**Files:**
- Modify: `scripts/rank-performance.py` (표에 두 칸 추가)
- Modify: `docs/USER-TASKS.md` (캡처로 받을 칸에 추가)

**Interfaces:**
- Consumes: 없음
- Produces: 없음 (표시)

- [ ] **Step 1: 지금 상태를 못 박는다**

Run:
```bash
python3 -c "
import json, glob, os
n = sum(1 for p in glob.glob('data/insights/*.json')
        if not os.path.basename(p).startswith('_')
        and json.load(open(p, encoding='utf-8')).get('profile_visits') is not None)
print('profile_visits 채워진 편:', n)
"
```
Expected: `profile_visits 채워진 편: 0`

- [ ] **Step 2: 표에 두 칸을 더한다**

`scripts/rank-performance.py` 의 머리줄에서 `팔로우`·`팔/도달` **앞**에 넣는다.

```python
    print(f"{'조회':>6} {'도달':>6} {'공유':>4} {'공유율':>6} {'저장':>4} "
          f"{'체류':>5} {'평균':>5} "
          f"{'방문':>5} {'방/도달':>7} "
          f"{'팔로우':>5} {'팔/도달':>7}  "
          f"{'편':<7}{'형식':<4}{'무대':<12}{'훅문형':<13}{'길이':>6}  슬러그")
```

그리고 줄을 찍는 자리에서 `_sd`(공유) 계산 **뒤**에 넣는다.

```python
        # 🔴 **프로필 방문은 릴스와 제품 사이의 유일한 다리다** (2026-10-12 · 설계서 §6).
        #    캡션에는 링크를 못 걸어서 «릴스별 클릭»은 끝내 못 잰다. 대신 쇠사슬을 둘로
        #    끊어 «릴스 → 프로필»(여기)과 «프로필 → 링크»(바이오 꼬리표)를 따로 잰다.
        #    🔴 빈칸은 «0» 이 아니라 «모름»이다 — Buffer 가 안 주는 값이고 손 캡처만 있다.
        _pv = num(m.get("profile_visits"))
        vr = f"{_pv/_rc*100:6.2f}%" if (_rc and _pv is not None) else f"{'—':>7}"
```

마지막으로 그 줄을 출력하는 `print(...)` 안에서 **팔로우 칸 바로 앞**에 한 줄을 끼운다.
🔴 앵커는 이 줄이다(실측 확인 · `cell("follows", …)` 같은 것은 **없다**):

```python
              f"{str(_fo) if _fo is not None else '—':>5} {r2}  "
```

그 **위**에 넣는다. 팔로우 칸과 같은 꼴로 쓴다 — `cell()` 은 `m` 의 칸을 바로 찍는 헬퍼라
여기서는 안 쓴다(빈칸을 «모름»으로 두는 모양을 팔로우 칸이 이미 정해 뒀다).

```python
              f"{str(_pv) if _pv is not None else '—':>5} {vr} "
```

- [ ] **Step 3: 돌려서 칸이 서는지 본다**

Run: `python3 scripts/rank-performance.py 2>&1 | head -6`
Expected: 머리줄에 `방문` 과 `방/도달` 이 보이고, 모든 줄의 그 두 칸이 `—` 다(아직 0건이라서).
🔴 **한 줄도 터지지 않아야 한다** — 63편 전부 `None` 인 상태가 지금 실제 상태다(Review Focus 3·4).

- [ ] **Step 4: 도달이 없는 편에서도 안 터지는지 본다**

Run:
```bash
python3 - <<'PY'
import json, subprocess, tempfile, os, shutil
src = "data/insights/2026-10-22-나못해.json"
bak = src + ".bak"
shutil.copy(src, bak)
d = json.load(open(src, encoding="utf-8"))
d["profile_visits"] = 31          # 방문은 있는데
d["reach"] = None                 # 도달이 없다 — 0으로 나누면 터지는 자리
json.dump(d, open(src, "w", encoding="utf-8"), ensure_ascii=False, indent=2)
r = subprocess.run(["python3", "scripts/rank-performance.py"], capture_output=True, text=True)
shutil.move(bak, src)
print("종료코드:", r.returncode)
print("나못해 줄:", [l for l in r.stdout.splitlines() if "나못해" in l])
PY
```
Expected: `종료코드: 0` · 나못해 줄의 `방/도달` 이 `—` 다 (0으로 안 나눈다)

- [ ] **Step 5: 캡처로 받을 칸에 적는다**

🔴 **새 항목을 만들지 않는다** — `docs/USER-TASKS.md` 의 **U17** 이 이미 그 캡처를 받는다
(「편마다 «참여» 탭 … 계정 «프로필 활동»(프로필 방문 수·현재 팔로워 수)」). 빠진 것은
**편 단위 방문 수를 원장에 적는 손**이다. U17 의 «왜» 칸 끝에 한 줄만 덧댄다.

```markdown
<br>🆕 **2026-10-12 — 편 단위 «프로필 방문»도 같이 적는다.** 릴스 1순위 행동이 제품 유입으로 바뀌었는데(설계서 2026-10-12) 지금 63편 중 **0건**이 채워져 있다. `./scripts/log-insight.py <슬러그> --visits N --follows N` 🔴 **팔로우와 «같이»** 적는다 — 한 칸만 떼어 적으면 분자와 분모의 시각이 달라져 팔/도달이 **6~26배** 부풀었던 적이 있다(2026-09-19 실측)
```

- [ ] **Step 6: 커밋**

```bash
git add scripts/rank-performance.py docs/USER-TASKS.md
git commit -m "프로필 방문을 성과 표에 세운다 — 칸은 이미 있었고 안 보였을 뿐이다

릴스 1순위 행동이 제품 유입으로 바뀌었는데 릴스가 유입을 만들었는지 못 재고 있었다.
캡션에 링크를 못 걸어서 «릴스별 클릭»은 끝내 못 잰다 — 대신 쇠사슬을 둘로 끊어
«릴스 → 프로필»과 «프로필 → 링크»를 따로 잰다.

🔴 신설이 아니다. data/insights 에 profile_visits 가 이미 있고 log-insight.py --visits 가
쓴다. 진짜 문제는 63편 중 0건이 채워져 있고 rank-performance 가 그 칸을 안 찍는다는
것이었다 — 안 보이는 칸은 아무도 안 채운다.

Co-Authored-By: Claude Opus 5 <noreply@anthropic.com>"
```

---

## 끝낸 뒤

- [ ] `python3 scripts/check-harness.py` — 하네스 계약
- [ ] `./scripts/premerge-check.sh` — 합친 상태에서 잰다
- [ ] `./scripts/branch-finish.sh` — push → PR → 게이트 → 머지

🔴 **이 계획이 안 하는 것:** R2 ⑤막 · R3 실사 라인 · 고정 게시물 · ADR 넷.
ADR 은 계획 B 에서 쓴다 — 절대룰 2·3 을 실제로 갈아야 하는 시점이 R2/R3 을 만들 때다.
지금은 문구와 표만 바꾸므로 커널 룰을 아직 안 건드린다.
