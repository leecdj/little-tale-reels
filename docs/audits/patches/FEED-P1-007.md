# FEED-P1-007 — 다양성 기계가 «발행 순서»를 보게 한다

> 출처: `docs/audits/2026-09-19-feed-cohesion.md` · **승인 대기** — 감사는 고치지 않았다.

## 지금 무엇이 틀렸나

```bash
$ python3 scripts/recent-reels.py
2026-09-24-잘그렸네 / 2026-09-25-몰라만해 / 2026-09-26-안아파
```

**실제 최근 3편**(원장 `posted_at`)은 **때릴때 · 그말이안나와 · 몰라만해** 다.
**2/3 이 다르고**, 기계가 든 「안아파」는 **아직 게시된 적 없다**(Buffer 09-24 예약).

원인은 한 줄이다 — `scripts/recent-reels.py:48`:

```python
rows.sort(key=lambda r: r[0])   # r[0] = 슬러그(폴더 이름)
```

docstring 이 *"폴더명이 날짜로 시작해 이름순 = 시간순"* 이라고 적었는데,
**슬러그 날짜는 기획일이지 발행일이 아니다.** 실측 표류 최대 **11일**:

| 슬러그 | 실제 발행 |
|---|---|
| `2026-09-18-물먹고싶어` | 09-14 |
| `2026-09-29-때릴때` | 09-19 |
| `2026-09-05-소리친밤` | 09-18 |
| `2026-09-15-그말이안나와` | 09-19 |

그리고 비교 축에 **커버 문구가 없다** (`:36`):

```python
AXES = ("pillar", "theme", "format", "casting", "ask")
```

→ 그래서 「그날의 ==속마음==」이 **두 편에서 글자까지 같은데** 아무도 안 잡았다(FEED-P1-006).

## Before / After

### 1. `AXES` 에 커버 문구와 입장을 더한다

**Before** (`scripts/recent-reels.py:36`)

```python
AXES = ("pillar", "theme", "format", "casting", "ask")
```

**After**

```python
# 🔴 `coverTitle`·`stance` 를 더한다 (2026-09-19 피드 조화 감사 FEED-P1-006).
#    그리드에 서는 건 pillar 가 아니라 **커버 문구**다. 「그날의 ==속마음==」이
#    21시간 간격으로 두 편에 나갔고(그말이안나와·동생만좋아하잖아) 3열 그리드에서
#    세로로 맞붙었는데, 이 기계가 그 축을 안 보고 있었다.
AXES = ("pillar", "theme", "format", "casting", "ask", "coverTitle", "stance")
```

### 2. 발행 순서로 정렬하고, **게시된 편만** 센다

**Before** (`scripts/recent-reels.py:36-49`)

```python
def recent(root=".", n=3):
    """오래된 것부터 정렬한 뒤 뒤에서 n편. 폴더명이 날짜로 시작해 이름순 = 시간순."""
    rows = []
    for base in ("drafts", "approved"):
        pattern = os.path.join(root, "output", base, "*", "storyboard.json")
        for path in glob.glob(pattern):
            try:
                meta = (json.load(open(path, encoding="utf-8")) or {}).get("meta") or {}
            except (OSError, ValueError):
                continue          # 깨진 한 편이 전체를 죽이면 안 된다
            slug = os.path.basename(os.path.dirname(path))
            rows.append((slug, {a: meta.get(a) for a in AXES}))
    rows.sort(key=lambda r: r[0])
    return rows[-n:] if n > 0 else rows
```

**After**

```python
def _posted(root):
    """슬러그 → (발행시각, 게시중인가). 원장이 진실이다.

    🔴 **슬러그 날짜는 기획일이다** (2026-09-19 감사). 옛 판은 폴더 이름순을
       시간순이라고 적어 뒀는데 실측 표류가 최대 11일이었고, 그래서 «최근 3편»의
       2편이 틀렸다. 게다가 **아직 안 나간 편**이 섞여 들었다 — 피드에 없는 편은
       다음 편이 피할 대상이 아니다.
    """
    out = {}
    for p in glob.glob(os.path.join(root, "data", "insights", "*.json")):
        if os.path.basename(p).startswith("_"):
            continue
        try:
            d = json.load(open(p, encoding="utf-8")) or {}
        except (OSError, ValueError):
            continue
        if d.get("posted_at"):
            out[d.get("slug")] = (d["posted_at"], d.get("status") in ("live", "live?"))
    return out


def recent(root=".", n=3, include_unposted=False):
    """게시된 편을 **발행 시각** 순으로 정렬한 뒤 뒤에서 n편."""
    posted = _posted(root)
    rows = []
    for base in ("drafts", "approved", "held"):
        pattern = os.path.join(root, "output", base, "*", "storyboard.json")
        for path in glob.glob(pattern):
            try:
                meta = (json.load(open(path, encoding="utf-8")) or {}).get("meta") or {}
            except (OSError, ValueError):
                continue          # 깨진 한 편이 전체를 죽이면 안 된다
            slug = os.path.basename(os.path.dirname(path))
            at, live = posted.get(slug, (None, False))
            if not include_unposted and not live:
                continue          # 피드에 없는 편은 이력이 아니다
            rows.append((slug, {a: meta.get(a) for a in AXES}, at or ""))
    rows.sort(key=lambda r: r[2])
    return [(s, m) for s, m, _ in (rows[-n:] if n > 0 else rows)]
```

🔴 **`held` 를 더한 이유**: 「왜폰만봐」는 게시됐는데 폴더가 `output/held/` 에 있다.
옛 판은 그 편을 이력에서 통째로 빠뜨렸다.

🔴 **원장에 없는 편은 이제 안 보인다.** 재고를 훑는 옛 쓰임이 필요하면
`--include-unposted` 로 남긴다(기본은 꺼짐).

### 3. 커버 꼬리 겹침 경고

**Before** (`scripts/recent-reels.py:78-83`)

```python
    for ax in ("pillar", "theme", "format"):
        vals = [meta.get(ax) for _, meta in rows if meta.get(ax)]
        if len(vals) > 1 and len(set(vals)) == 1:
            print(f"⚠️  최근 {len(vals)}편의 {ax} 가 전부 '{vals[0]}' 다 — 축을 바꿔라",
                  file=sys.stderr)
```

**After** (위 블록 뒤에 덧붙인다)

```python
    # 🔴 커버 «꼬리»(== == 안 강조 낱말)가 그리드 타일에서 제일 크게 읽힌다.
    #    2026-09-19 실측: 첫 화면 9칸 중 5칸의 강조가 「속마음」이었고 두 칸은 글자까지 같았다.
    import re as _re
    tails = []
    for _, meta in rows:
        m = _re.search(r"==([^=]+)==", str(meta.get("coverTitle") or ""))
        if m:
            tails.append(m.group(1).strip())
    dup = {t for t in tails if tails.count(t) > 1}
    if dup:
        print(f"⚠️  최근 {len(rows)}편의 커버 강조가 겹친다: {' · '.join(sorted(dup))} "
              f"— 그리드에서 같은 게시물로 읽힌다 (FEED-P1-006)", file=sys.stderr)
```

## 확인

```bash
python3 scripts/recent-reels.py
#  기대: 때릴때 · 그말이안나와 · 몰라만해  (원장 posted_at 기준 최근 3편)
#  🔴 때릴때는 대본이 main 에 없어 지금은 안 뜬다 — FEED-P1-010 이 닫히면 뜬다

python3 scripts/recent-reels.py -n 9 --axis coverTitle
#  기대: 첫 화면 9칸의 커버 제목. 「그날의 ==속마음==」 이 두 번 뜨면 경고가 붙는다
```

## 이 변경이 건드리는 다른 규칙

- `.claude/skills/make-reel/SKILL.md:719-732` — 「최근 3편을 먼저 읽는다」가 이 스크립트를 가리킨다. **동작이 바뀌므로 그 문단의 설명도 같이 본다.**
- `scripts/check-storyboard.py` `format_history()` — 이 스크립트의 docstring 이 *"같은 출처를 쓴다"* 고 적어 뒀다. 🔴 **`format_history()` 는 이제 아무 검사도 막지 않으므로**([ADR-0077](../../decisions/)) 출처를 갈라도 기계가 안 깨진다. 다만 docstring 의 그 약속을 고쳐 적어야 다음 사람이 안 헷갈린다.
- [ADR-0077](../../decisions/) S12 형식 로테이션 폐기 — **다시 강제하지 않는다.** 경고만 옳게 낸다.
- `scripts/recent-reels.test.sh` 가 있으면 픽스처에 `data/insights/` 를 같이 넣어야 한다(`--root` 를 이미 받고 있다).
