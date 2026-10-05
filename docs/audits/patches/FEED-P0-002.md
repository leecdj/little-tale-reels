# FEED-P0-002 — 예약이 «확인한 뒤에도» 어긋난다

> 출처: `docs/audits/2026-09-19-feed-cohesion.md` · **승인 대기** — 감사는 고치지 않았다.

## 사실 (먼저 이것만)

| 편 | `next-slot.py` 가 고르고 Buffer 가 **확인해 준** dueAt | 실제 `sentAt` | 차이 |
|---|---|---|---|
| **때릴때** (적재 커밋 `e1a23d4d`) | `2026-09-22T11:00:00.000Z` · `status scheduled` | `2026-09-19T13:41+09:00` | **−78시간 19분** |
| 동생한테양보해 | 09-10 20:00 KST | 09-03 19:08 | −168.9h |
| 몰라만해 | 09-23 20:00 KST | 09-18 21:07 | −118.9h |
| 부부싸움 | 09-04 20:00 KST | 09-08 20:04 | **+96.1h** |

전수 대조(`output/queued.log` 5열 ↔ `data/insights/*.json` `attempts[].posted_at`):
**40판 중 슬롯 ±1시간은 3판.**

🔴 2026-09-16 에 넣은 「적재 5초 뒤 다시 묻기」(`publish-buffer.sh:445-452`)는
**«Buffer 가 3분 뒤 슬롯을 옮기는»** 문제를 잡았다. 지금 문제는 그 한 칸 더 뒤다 —
**며칠 뒤에 또 옮긴다.** 한 번 물어서 끝나는 문제가 아니다.

## ① 먼저 관측한다 (비용 0 · 살아 있는 실험이 이미 큐에 있다)

지금 큐에 `status: scheduled` 인 인스타 게시물이 셋 있다:

| post id | dueAt | 편 |
|---|---|---|
| `6aac19dfb6e4f6f2e079f456` | `2026-09-21T11:00:00.000Z` | 오분만 |
| `6aac1a03bc12197e8dfd34e4` | `2026-09-24T11:00:00.000Z` | 안아파 |
| `6aaac1c93f55f5d7b2dd5148` | `2026-09-29T11:00:00.000Z` | 엄마앞에서 |

**하루 한 번** 셋의 `dueAt`·`status`·`sentAt` 을 적는다.

```bash
# mcp__buffer__list_posts org=BUFFER_ORG_ID
#   channelIds=["BUFFER_CHANNEL_IG_KR"] status=["scheduled","sent"] first=20
```

판정:
- **09-21 20:00 KST 이전에 `sentAt` 이 찍히면** → 드리프트는 구조적이다 → ②로 간다.
- **셋 다 제 시각에 나가면** → 드리프트는 «여러 편을 한 세션에 몰아 올린 판»에서만 난다
  → ②-a 만 하면 된다.

🔴 **이 관측 없이 큐 구조를 바꾸지 마라.** 원인을 모르는 채 고치면 «없는 문제를 고치다
있는 연결을 깨뜨리는» 그 자리다(`CLAUDE.md` 원격 절).

## ② 대응

### 2-a. 한 번에 한 편만 적재한다 (추천 · 규칙 변경 없음)

실측에서 하루 5편이 나간 세 날(08-26 · **09-06 일요일** · 09-18)은 전부
**여러 편을 한 세션에 올린 뒤**였다. 다음 편은 **직전 편이 실제로 나간 것을 확인한 뒤** 올린다.

`publish-buffer.sh` 에 가드 한 겹:

```bash
# 🔴 큐에 «아직 안 나간 릴스»가 2편 이상이면 멈춘다.
#    붙어 나간 판은 전부 여러 편을 한 번에 올린 뒤에 생겼다(2026-09-19 감사).
PENDING="$(gql 'query{posts(input:{organizationId:"'"$ORG"'",
  filter:{channelIds:["'"$CHANNEL_ID"'"],status:[scheduled,sending]},first:100}){
  edges{node{id}}}}' | jq '[.data.posts.edges[]] | length')"
if [ "${PENDING:-0}" -ge 2 ] && [ -z "${LT_ALLOW_STACK:-}" ]; then
  echo "❌ 아직 안 나간 예약이 ${PENDING}건 있습니다 — 한 편씩 올립니다."
  echo "   일부러 쌓으려면 LT_ALLOW_STACK=1 을 주세요."
  exit 1
fi
```

### 2-b. 원장에 «실제 발행 시각»을 되먹인다

`queued.log` 는 지금 **예약 시각**만 들고 있고, 그게 거의 항상 틀린다.
`collect-ig-metrics.py` 는 이미 Buffer `sentAt` 을 읽는다(`:95` `FIELDS` · `:197`).

**6열을 더한다** — `<적재일>\t<슬러그>\t<종류>\t<post_id>\t<dueAt>\t<sentAt|->`

- `collect-ig-metrics.py` 가 원장을 갱신할 때 같은 `post_id` 줄의 6열을 채운다.
- `next-slot.py:read_queue()` 는 **6열이 있으면 그것을**, 없으면 5열을 쓴다 —
  즉 «어느 날이 실제로 찼나»를 예약이 아니라 **사실**로 센다.

🔴 **형식을 바꾸면 5열만 읽는 옛 줄이 섞인다.** `next-slot.py` 의 기존 주석이
*"5열(dueAt)이 없으면 그 줄은 «자리를 모르는 줄»이라 무시한다"* 로 이미 그 길을 열어 뒀다 —
6열도 같은 규칙(없으면 5열 폴백)으로 넣는다.

### 2-c. 문서에 한 줄

`CLAUDE.md` 의 *"예약 시각을 말하기 전에 Buffer 에 확인한다 — 우리 로그는 증인이 아니다"*
아래에:

> 🔴 **확인한 값도 증인이 아니다** (2026-09-19 실측). 「때릴때」는 적재 뒤 확인에서
> `2026-09-22T11:00Z · scheduled` 를 받았는데 **09-19 13:41 에 나갔다**(78시간 일찍).
> 「언제 나갔나」의 유일한 증인은 **`data/insights/*.json` 의 `posted_at`(Buffer `sentAt`)** 이다.

## 이 변경이 건드리는 다른 규칙

- [ADR-0185](../../decisions/_archive/0185-publishing-cadence-caption-line-and-explicit-channel.md) — 뒤집지 않는다. **처음으로 시행되게** 하는 것이다.
- [ADR-0263](../../decisions/) Buffer 전수 페이지네이션 — 2-a 의 `first:100` 이 같은 함정에 안 빠지게 한다.
- `scripts/next-slot.py` 의 `MAX_REELS_PER_WEEK = 2` — 지금은 릴스 단일 트랙이라 이 상수의 뜻이 달라졌다. 2-b 를 하면서 같이 본다(이 감사는 안 건드린다).
- `docs/LESSONS.md` §2 — 관측 결과가 나오면 그쪽에 한 줄.
