# HOOK-P1-006 — `meta.hookOpen` 칸을 연다 (막지 않는다 · 기록만 한다)

> 출처: `docs/audits/2026-09-19-hook-retention.md` §5

## 실측

첫 컷 자막(`cuts[0].vo[0]`)이 따옴표 **대사**로 시작하는지로 39편을 갈랐다.

| 여는 방식 | n | 도달 중앙값 | 평균 |
|---|---|---|---|
| **대사로 연다** | 9 | **N** | 2,368 |
| 서술로 연다 | 23 | **265** | 932 |

🔴 **반대 증거 — 도달 상위 4편 중 3편이 서술로 열었다**
(친구가안놀아준대 N · 안가면안돼 N · 또읽어줘 N).
대사 여는 법은 **바닥을 올리지만 천장을 만들지 않는다.** 그래서 **막지 않는다.**

## 하는 일

### ① `storyboard.json` `meta` 에 칸 하나

```jsonc
{ "meta": { "hookOpen": "dialogue" } }   // "dialogue" | "narration"
```

### ② `scripts/check-storyboard.py` — 있으면 값 검사, 없으면 🔺 (S103 과 같은 결)

```python
    # ── SNN. 훅을 «대사»로 열었나 «서술»로 열었나를 적는다 ── (2026-09-19 신설)
    # 🔴 막지 않는다 — 도달 상위 4편 중 3편이 서술로 열었다. 판정용 라벨이다.
    #    지금은 사람이 첫 줄을 하나씩 읽어 갈라야 한다 (ADR-0439 가 stance 로 겪은 자리).
    _ho = str((meta or {}).get("hookOpen") or "")
    if _ho and _ho not in ("dialogue", "narration"):
        err.append(f"SNN meta.hookOpen={_ho!r} — 'dialogue' 또는 'narration' 이어야 한다")
    if not _ho:
        print("   🔺 SNN meta.hookOpen 이 없습니다 — 'dialogue'(따옴표 대사로 연다) 또는 "
              "'narration'(서술로 연다). 15편에서 판정합니다 (docs/SCORECARD.md)")
```

번호는 `./scripts/rule-claim.sh S` 로 **받는다.**

### ③ `scripts/collect-ig-metrics.py` — 원장으로 나른다

`stance` 와 같은 길(ADR-0439 D5):

```python
            "hook_open": m.get("hookOpen"),
```

merge 쪽도 같이: `"hook_open": lab.get("hookOpen") or old.get("hook_open"),`

### ④ `scripts/rank-performance.py` — 열 하나

훅문형 열 옆에 `대사/서술` 한 글자.

### ⑤ `docs/SCORECARD.md` — 판정 대상 등재

| 규칙 | 가설 | 합격선 | 표본 | 재판정 |
|---|---|---|---|---|
| (받은 번호) | 대사로 여는 편이 서술로 여는 편보다 도달 중앙값이 높다 | 중앙값 ≥ 1.5배 | 9 | **15** |
| | 기각 조건 | 15편에서 배수가 1.2 미만이면 버린다 | | |

## 건드리는 다른 규칙

- `meta.hookFormula`(S58 🔺)와 겹치지 않는다 — 문형은 «무엇을 말하나», 이건 «누구 입으로 여나»
- `docs/HOOK-BANK.md` — 은행의 각 slug 는 둘 다로 쓸 수 있다. 은행을 고치지 않는다

## 난이도 · 효과

**S** / 사람이 첫 줄을 하나씩 읽어 가르는 일이 사라진다
