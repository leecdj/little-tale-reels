# HOOK-P0-002 — 끝 두 컷에 «아이 변호»와 «부모가 쓸 한 문장»이 **둘 다** 있어야 한다

> 출처: `docs/audits/2026-09-19-hook-retention.md` §4
> 🔴 **막지 않는다 — 🔺 경고다.** 표본 8편이고, ADR-0439 가 D2 를 하드로 안 건 것과 같은 규율.

## 실측 (8편 · 겹치지 않는다)

| 칸 | 편 | 팔/도달 중앙값 |
|---|---|---|
| 변호 ✅ + 한 문장 ✅ | 몰라만해 0.65 · 친구랑싸웠대 0.34 · 그말이안나와 0.30 | **0.34%** |
| 변호 ✅ + 한 문장 ❌ | 왜폰만봐 0.22 · 물먹고싶어 0.17 | **0.195%** |
| 변호 ❌ + 한 문장 ✅ | 소리친밤 0.15(부모를 변호) · 잘그렸네 0.11 · 내가하려고했는데 0.06 | **0.11%** |

근거 경로: 각 편 `output/{drafts,held}/<슬러그>/storyboard.json` `cuts[-2:].vo`

## 하는 일

### ① 규칙 번호를 **받는다**

```bash
./scripts/rule-claim.sh S
```

🔴 세지 않는다 — CLAUDE.md §커밋 위생 6 · [ADR-0193](../../decisions/0193-rule-numbers-are-claimed-not-counted.md).
아래 `SNN` 을 받은 번호로 바꾼다.

### ② `scripts/check-storyboard.py` — `S103` 블록(`:4823`) 앞에 넣는다

**Before** (`:4823` 근처)

```python
    # ── S103. 편마다 «무엇을 시험했나»를 적는다 ── (2026-09-15 신설 · Content OS Phase 1)
```

**After**

```python
    # ── SNN. 착지는 «아이를 변호»하고 «부모가 쓸 한 문장»을 준다 ── (2026-09-19 신설 · ADR-NNNN)
    # 🔴 실측 8편(2026-09-19 캡처)에서 팔/도달이 이 둘의 AND 로 단조 분리됐다:
    #      둘 다 0.34% · 변호만 0.195% · 한 문장만 0.11%.
    #    ADR-0439 D2 는 «제목»의 stance 를 봤고 이건 «끝 두 컷»을 본다 — 다른 자리다.
    # 🔴 막지 않는다(🔺). 표본 8편이다 — 15편에서 재판정한다(docs/SCORECARD.md).
    #    하드로 올리는 조건: 두 칸의 팔/도달 중앙값 차가 15편에서도 2배 이상.
    if str((meta or {}).get("stance") or "") == "defend-child" and len(cuts) >= 2:
        _tail = cuts[-2:]
        _tail_txt = " ".join(cap_text(x) for c in _tail for x in cap_lines(c))
        # ⓐ 아이를 변호하는 문장 — 「~게 아니라 ~다」/「사실은 ~다」 꼴
        _defend = any(k in _tail_txt for k in
                      ("게 아니라", "것이 아니라", "게 아니야", "아니에요", "아니라,", "사실은", "사실 "))
        # ⓑ 부모가 그대로 쓸 문장 — 대체·권유
        _usable = any(k in _tail_txt for k in
                      ("대신", "면 돼요", "하면 돼요", "해 주세요", "해 보세요", "물어보세요"))
        if not (_defend and _usable):
            _miss = ("아이를 변호하는 줄" if not _defend else "") + \
                    (" · " if not _defend and not _usable else "") + \
                    ("부모가 쓸 한 문장" if not _usable else "")
            print(f"   🔺 SNN 끝 두 컷에 {_miss} 이(가) 없습니다 — "
                  f"팔로우는 «아이 변호»와 «오늘 밤 쓸 한 문장»의 AND 입니다 "
                  f"(실측 8편: 둘 다 0.34% · 하나만 0.11~0.20%). "
                  f"막지 않습니다 — 표본 8편입니다")

    # ── S103. 편마다 «무엇을 시험했나»를 적는다 ── (2026-09-15 신설 · Content OS Phase 1)
```

### ③ 짝 시험 — `scripts/check-storyboard.test.sh` 에 케이스 둘

`premerge-check.sh` ⓕ 가 「`scripts/X.py` 를 만졌으면 `scripts/X.test.sh` 를 돌린다」이므로
**시험을 같이 고치지 않으면 게이트가 헛돈다**(CLAUDE.md §커밋 위생 11).

```bash
# SNN — 끝 두 컷의 변호 + 한 문장
#   ⓐ 둘 다 있으면 🔺 가 안 뜬다 (몰라만해 골격)
#   ⓑ 「대신 ~면 돼요」만 있고 변호가 없으면 🔺 가 뜬다 (잘그렸네 골격)
#   🔴 ⓑ 는 «err» 가 아니라 «stdout 🔺» 를 본다 — 막는 규칙이 아니다
```

### ④ 대본 쪽 — `make-reel` Phase 2-5 (`reel-referee`) 체크리스트 한 줄

`.claude/skills/make-reel/SKILL.md` §Phase 2-5 에:

```markdown
- 🔴 **끝 두 컷을 따로 읽는다** — ⓐ아이가 왜 그랬는지를 아이 편에서 말하는 줄이 있나
  ⓑ부모가 오늘 밤 그대로 쓸 문장이 있나. **하나만 있으면 팔로우가 반토막이다**
  (실측 8편 · `docs/audits/2026-09-19-hook-retention.md` HOOK-P0-002).
```

## 건드리는 다른 규칙

- `S34`(제목이 건 약속 ↔ `meta.payoff`) — 겹치지 않는다. S34 는 **훅↔페이오프**, 이건 **끝 두 컷**이다
- `S101`(속마음극장에는 선생님이 항상 선다) — 선생님 줄이 ⓑ를 겸할 수 있다. 그 편은 자동 통과다
- `meta.noResearch` 편(물먹고싶어·왜폰만봐·소리친밤·그말이안나와)은 **면제하지 않는다** —
  실측상 이 편들이 정확히 ⓑ를 빠뜨린 무리다
- `docs/SCORECARD.md` 에 판정 대상으로 등재한다: **표본 8 · 재판정 15 · 기각 조건 = 두 칸 중앙값 차 < 1.3배**

## 난이도 · 효과

**S** (규칙 1 + 시험 2 + 스킬 한 줄) / 같은 도달에서 팔/도달 중앙값 0.195% → 0.34% (**1.7배**)
