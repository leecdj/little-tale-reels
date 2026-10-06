---
adr: 0186
status: accepted
date: 2026-09-02
topic: reel
supersedes:
superseded-by:
builds-on: 0185 (발행 규격) · 0170 (끝 = main 도착)
---

# ADR-0186: 버퍼 적재가 «승인»이다 — 그러면 머지까지 한 몸으로 간다

## Context

사용자 확정 (2026-09-02 16:55):

> «버퍼에 올렸다는 것은 내가 승인을 했다는 뜻이니까, 항상 버퍼에 올리면 little tale
> 마케팅영상 폴더에 영상을 올리고 push PR merge까지 진행하는 거야.»

같은 지시에 **발행 규격**(일요일 제외 20:00 · 캡션 한 줄 · 채널 명시)도 함께 왔는데,
그건 [ADR-0185](_archive/0185-publishing-cadence-caption-line-and-explicit-channel.md)가
**먼저 심었다.** 이 ADR 은 그 위에 남는 조각 하나만 다룬다.

🔴 **중복 구현이 실제로 났다.** 두 세션이 같은 지시를 받아 캡션 한 줄·일요일 제외를
각각 구현했고, 병합에서 `_caption_shape.py`·`make-caption.py` 가 충돌했다.
CLAUDE.md §커밋 위생 5(«먼저 심은 쪽을 살린다»)대로 **0185 판을 택하고 내 것을 버렸다.**
버린 것: 같은 뜻의 한 줄 조립·부름표 벗기기. 살린 것은 이 문서의 D1 하나다.

## Decision

### D1. 버퍼 적재 = 승인 신호. 적재하면 그 뒤 셋이 자동으로 이어진다

| # | 무엇 | 어디 |
|---|---|---|
| 1 | 보관함 복사 | 이미 `publish-buffer.sh` 안에 있다 |
| 2 | push + PR | `branch-finish.sh` |
| 3 | **머지** | ~~`branch-finish.sh --merge-content`~~ → **`branch-finish.sh`** (아래 정정) |

🔴 [ADR-0170](_archive/0170-finish-means-arrival-not-a-pull-request.md)이 `output/drafts/` 를
**기본 정지**로 둔 이유가 «사용자 승인을 기계가 볼 수 없다»였다. 이 ADR 이 그 신호를
정의한다 — **버퍼에 올렸으면 `--merge-content` 를 붙이고, 안 올렸으면 안 붙인다.**

> 🔴 **2026-09-03 정정 — 위 문단의 `--merge-content` 는 죽었다.**
> 이 ADR 은 [ADR-0177](0177-episodes-merge-automatically-and-ship-check-is-hard.md) 을
> 모르고 쓰였다(같은 날 · 번호는 «받는» 것이라 번호 순서 ≠ 시간 순서). 0177 이 «편 산출물
> 기본 정지»를 걷었으므로 **플래그는 받기만 하고 아무 일도 안 한다.** 이 ADR 의 결정
> 자체(**버퍼 적재 = 승인 신호이고, 올렸으면 머지까지 한 몸**)는 그대로 살아 있다 —
> 달라진 건 «그 신호를 플래그로 기계에 알린다»는 **수단뿐**이고, 지금은 그냥
> `branch-finish.sh` 다. 사람이 더 볼 게 남았으면 `--no-merge`.

## Consequences

- 좋음: 사람이 기다리는 지점이 셋(게이트 ② · 버퍼 · 마무리) → **하나**로 준다.
- 좋음: «승인했는데 안 머지된 브랜치»가 안 생긴다 (CLAUDE.md §7 이 세던 빚).
- 나쁨(수용): 버퍼 적재가 되돌리기 어려운 쪽으로 무거워졌다 — 적재 전에 게이트 ②를 더 본다.
- 🔴 **슬롯은 `next-slot.py`(ADR-0185)로 고른다.** 이 세션은 그걸 모르고 손으로
  2026-09-05 20:00 을 잡았는데 **같은 슬롯을 다른 편이 이미 먹고 있었다.**
  손으로 세지 않는다.
