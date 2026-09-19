# HOOK-P1-003 — 첫 컷 계약을 F1·F2 로 연다 (`S96` 은 보관된 SC 전용이라 아무 편에도 안 걸린다)

> 출처: `docs/audits/2026-09-19-hook-retention.md` §5

## 무엇이 문제인가

`scripts/check-storyboard.py:2029` 의 `S96` 마지막 조항 —

```python
            if str(_sc[0].get("shot") or "") == "close":
                err.append(f"S96 첫 장면 컷(컷{_sc[0].get('n')})이 클로즈업이다 — 첫 컷은 "
                           f"**마스터**다(C5). 어떤 방이고 누가 어디 있는지를 먼저 준다")
```

이 블록 전체가 `:2004` 의 가드 안에 있다:

```python
    if str(meta.get("format") or "").strip().upper() == "SC" \
            and (_episode_date(folder) or _S96_CUT) >= _S96_CUT:
```

**SC 트랙은 2026-09-07 에 보관됐다**([ADR-0348](../../decisions/0348-production-sprint-and-the-system-diet.md)).
즉 이 규칙은 **아무 편에도 안 걸린다.** 그리고 F1~F3 에는 첫 컷 규칙이 **0개**다.

실측 결과:

| | `물먹고싶어` N | `잘그렸네` N (체류 71%) |
|---|---|---|
| `cuts[0].shot` | `two` | **`close`** |
| `cuts[0].cam.move` | `static` | **`dolly-out`** |
| `cuts[0].face` | 「입이 말한다 … 음절대로 벌어지고 닫힌다」 | 「🔴 **입은 붙어 있다** — 나레이션 컷이다」 |
| `cuts[0].emotion` | `불안` | `전개` |

**얼굴이 작아지면서 입이 닫혀 있는 첫 컷**이 게이트를 통과했다.

## 하는 일

### ① 규칙 번호를 받는다

```bash
./scripts/rule-claim.sh S
```

### ② `S96` 은 **건드리지 않는다.** 새 규칙을 F1·F2 로 연다

같은 번호를 재사용하면 `check-harness` **C8** 이 「남의 번호를 밟은 새 규칙」으로 잡는다.
그리고 S96 의 근거(「롱숏은 희극, 클로즈업은 비극」)는 **감정극에서는 반대**다 —
그대로 이식하면 안 된다.

`scripts/check-storyboard.py` — `S96` 블록 **다음에** 넣는다:

```python
    # ── SNN. 첫 컷은 «멀어지지» 않는다 ── (2026-09-19 신설 · ADR-NNNN · F1·F2 전용)
    # 🔴 S96(첫 컷은 마스터다)은 SC 전용이고 SC 는 보관됐다(ADR-0348) — 감정극에는
    #    첫 컷 규칙이 하나도 없었다. 다만 S96 을 그대로 옮기지 않는다:
    #    감정극은 «가깝게»가 맞다(S96 주석 자신이 그렇게 적었다).
    # 🔴 막는 것은 «크기»가 아니라 **방향**이다 — 엄지가 판단하는 0.8초에 얼굴이
    #    작아지는 컷. 실측: 잘그렸네 cuts[0] = close + dolly-out → 도달 N (체류는 71%)
    #    vs 물먹고싶어 cuts[0] = two + static → 도달 N.
    # 🔴 🔺 경고다. 표본 2편이다.
    if str((meta or {}).get("format") or "").upper() in ("F1", "F2"):
        _sc0 = next((c for c in cuts if c.get("kind") == "scene"), None)
        if _sc0:
            _cam0 = _sc0.get("cam") if isinstance(_sc0.get("cam"), dict) else {}
            _mv = str(_cam0.get("move") or "")
            if str(_sc0.get("shot") or "") == "close" and _mv in ("dolly-out", "zoom-out", "pull-back"):
                print(f"   🔺 SNN 첫 장면 컷(컷{_sc0.get('n')})이 클로즈업인데 카메라가 "
                      f"«물러난다»({_mv}) — 엄지가 판단하는 0.8초에 얼굴이 작아집니다. "
                      f"다가가는 클로즈업(dolly-in)이나 투샷으로 여세요 "
                      f"(실측: 잘그렸네 N vs 물먹고싶어 N)")
            # 둘째 조항 — 첫 컷에 «사건»이 있나. 기계는 동사 유무까지만 본다.
            #   check-storyboard.py:13 이 이미 인정한 구멍이다:
            #   「훅에서 "사건이 일어나는가" — sec·motion 유무는 재지만 그 장면이 사건인지는 못 본다」
            if not str(_sc0.get("motion") or "").strip():
                print(f"   🔺 SNN 첫 장면 컷(컷{_sc0.get('n')})의 `motion` 이 비어 있습니다 — "
                      f"첫 0.8초에 «누가 무엇을 하는지»가 화면에 없으면 사건은 자막에만 있습니다")
```

### ③ 짝 시험 — `scripts/check-storyboard.test.sh`

```bash
# SNN — 첫 컷이 멀어지는 클로즈업이면 🔺
#   ⓐ shot=close + cam.move=dolly-in  → 🔺 안 뜬다
#   ⓑ shot=close + cam.move=dolly-out → 🔺 뜬다
#   ⓒ format=SC 면 이 규칙이 안 돈다 (S96 이 본다)
```

### ④ 재고 회귀 — 돌려보고 적는다

```bash
for d in output/drafts/2026-09-*; do python3 scripts/check-storyboard.py "$d" 2>&1 | grep -c "SNN"; done
```

🔴 **재고 편의 storyboard.json 을 고치지 않는다** — ADR-0439 D5 가 실측으로 배운 함정이다
(소급 라벨을 붙였더니 `ship-check` 가 산출물 없는 8편에 대해 돌아 149건 실패).

## 건드리는 다른 규칙

- `S96` — **한 글자도 안 고친다.** SC 가 되살아나면 그대로 돈다
- `docs/CINEMATOGRAPHY.md` · [ADR-0345](../../decisions/0345-a-directing-department-inner-voice-approaches-the-face.md)
  「속마음 = 얼굴로 다가감」 — **충돌하지 않는다.** 이 규칙이 막는 건 «물러나는» 첫 컷이다
- `cinematographer` 에이전트(Phase 3-7)가 `cam.move` 를 정한다 — 그쪽 프롬프트에 같은 한 줄

## 난이도 · 효과

**M** (규칙 1 + 시험 3 + 재고 회귀) / 「사건 없는 얼굴」로 여는 경로가 닫힌다
