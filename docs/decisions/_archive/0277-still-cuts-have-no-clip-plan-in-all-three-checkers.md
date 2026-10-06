---
adr: 0277
status: archived
date: 2026-09-04
topic: reel
supersedes:
superseded-by:
archived: 2026-10-06
archived-why: incident
lives-in: scripts/check-storyboard.py
---

# ADR-0277 — 정지 컷에 클립 계획은 없다, 그리고 그 사실을 **세 곳이 같이** 알아야 한다

## Context

`cuts[].still` 인 컷은 Kling 으로 굽지 않는다 — `stills-to-clips.sh` 가 켄번즈로 만든다.
그래서 클립 계획(`clips/.clip-plan.json`)에 그 컷의 항목이 **없는 것이 정상**이다.

이 사실을 아는 곳이 셋이어야 하는데 **둘만 알고 있었다:**

| 어디 | 언제 배웠나 |
|---|---|
| `check-clip-motion.py` **K77** | 2026-09-01 |
| `plan-clips.py` `scene_cuts()` | 2026-09-02 |
| `check-storyboard.py` **S38** | ❌ **몰랐다** |

실측(2026-09-04 · 「깜깜한방」 2D 재제작): `plan-clips.py` 가 계획을 **옳게** 만들었는데
— 정지 컷 둘(컷3·컷7)을 뺀 3클립 계획 — S38 이 그 둘을 보고 「클립 계획이 없다」로
반려했다. **계획을 다시 돌려도 같은 결과가 나온다.** S38 이 요구하는 항목을 `plan-clips`
가 만들지 않기 때문이다.

👉 **정지 컷이 있는 편은 게이트를 지날 수 없었다.** 조용히 틀리는 게 아니라 아예 막혔는데,
안내문이 「`plan-clips.py` 를 먼저 돌려라」라서 **시키는 대로 해도 안 풀리는** 자리였다.

## Decision

`check-storyboard.py` S38 의 컷 순회에서 `cuts[].still` 을 `rcard` 와 **같이** 건너뛴다.

```python
for c in cuts:
    if c.get("rcard"):   # 연구 컷은 클립이 없다
        continue
    if c.get("still"):   # 정지 컷도 클립이 없다 — 켄번즈로 만든다
        continue
```

🔴 **소급 조항이 필요 없다.** 이건 규칙을 넓히는 게 아니라 **원래 봤어야 할 것을 안 보게**
하는 수정이다. 옛 편이 새로 걸릴 일이 없다.

## Consequences

- 짝 시험 둘을 심었다 — 정지 컷은 안 잡고, **정지가 아닌 컷은 여전히 잡는다**(대조군).
  대조군이 없으면 「0건」이 «고쳐져서 0»인지 «규칙이 헛돌아서 0»인지 못 가른다.
- 🔴 **같은 사실을 세 파일이 각자 안다** — `still` 을 무시하는 자리가 또 생기면 같은 병이
  난다. 네 번째가 생기는 날 «정지 컷 판정»을 한 곳으로 합친다
  ([ADR-0116](0116-style-roulette-and-promise-word.md) 이 `CASTS` 에 세워 둔 약속과 같은 꼴이다).
- 이 결함이 **오늘 처음 드러난 이유**: `plan-clips` 가 still 을 뺀 것이 2026-09-02 인데,
  그 뒤로 정지 컷이 있는 편을 새로 구운 적이 없었다. 재고 편은 `PLAN_CUTOFF`(08-29) 이후라
  면제도 안 됐다 — 다시 구우려는 순간 걸렸다.
