# FEED-P0-001 — 큐가 `draft` 로 굳는 것을 막는다

> 출처: `docs/audits/2026-09-19-feed-cohesion.md` · **승인 대기** — 감사는 고치지 않았다.

## ① 사람이 지금 하는 일 (5분 · Buffer 화면)

Buffer → littletale_official 채널의 **draft 9건**을 판정한다.
(2026-09-19T21:41+09:N 조회 기준. 조회 명령은 아래 §확인.)

| post id | dueAt(KST) | 무엇 | 하기 |
|---|---|---|---|
| `6aad1ad662784c860c8bc34e` | 09-19 20:00 | 밥먹다일어나 릴스 (v5 캡션) | **scheduled 로 · 자리는 09-22 로 다시 잡는다**(09-19 슬롯은 지났다) |
| `6a8e997956fac50bffc041c9` | **09-20 20:00 (일요일)** | 못하면어떡해 릴스 (옛 캡션) | 캡션이 옛 세대다 → **삭제 또는 캡션 교체 후 평일 슬롯** |
| `6a8e6dac99f3f7567bc48736` | 08-29 20:00 | 내사람 릴스 (옛 캡션) | **삭제** — 3주 지난 자리 |
| `6a8f02d0b206d9196023ca3b` | 08-31 20:00 | 배터리/방전 (캡컷판) | **삭제** |
| `6a8f0c3633bdae0f299c5d25` | 09-03 20:00 | 내사람 **카드뉴스** 8장 | **삭제** — 트랙 보관 (ADR-0348) |
| `6a85e180761907b7e110dd0e` | 09-04 20:00 | 주인공되기 **카드뉴스** | **삭제** |
| `6a8f5c4eb8f69537ed4a0e04` | 09-06 20:00 | 내일이면 **카드뉴스** | **삭제** |
| `6a85e17106f82e36946df57a` | 09-07 20:00 | 읽어주는법 **카드뉴스** | **삭제** |
| `6a85e1279282d17835610412` | 09-09 20:00 | 반복읽기 **카드뉴스** | **삭제** |

🔴 **왜 삭제인가**: 카드뉴스 트랙은 보관됐고(ADR-0348 · 중단 ADR-0152), 이 5건은
옛 캡션 서명(`매일 밤 한 장, 리틀테일 (@littletale_official)`)을 그대로 들고 있다.
큐가 비어 보일 때 누군가 «있네» 하고 올리면 **옛 세대가 그리드 첫 칸에 선다**
(FEED-P0-003 ④).

🔴 **Buffer 화면에서 캡션만 고치지 마라** — `editPost` 가 교체라서 **영상이 사라진다**
(`docs/EXTERNAL-FACTS.md` 2026-08-20 실측).

## ② 기계 — `scripts/publish-buffer.sh`

### 2-a. 적재 결과에서 `status` 를 읽는다

**Before** (`scripts/publish-buffer.sh:401` 근처 · createPost 셀렉션)

```graphql
... on PostActionSuccess { post { id text dueAt } }
```

**After**

```graphql
... on PostActionSuccess { post { id text dueAt status } }
```

### 2-b. 재확인 쿼리도 `status` 를 받고, `draft` 면 소리 내어 실패로 알린다

**Before** (`scripts/publish-buffer.sh:446-452`)

```bash
CONF="$(gql 'query{post(input:{id:"'"$POST_ID"'"}){id dueAt}}' 2>/dev/null || true)"
CDUE="$(printf '%s' "$CONF" | jq -r '.data.post.dueAt // empty' 2>/dev/null || true)"
if [ -n "$CDUE" ] && [ "$CDUE" != "$DUE" ]; then
  echo "   🔺 Buffer 가 적재 «뒤에» 슬롯을 옮겼습니다: $DUE → $CDUE (원장에는 확인한 값을 적습니다)"
  DUE="$CDUE"
elif [ -z "$CDUE" ]; then
  echo "   🔺 예약 시각을 다시 확인하지 못했습니다 — 원장 값이 실제와 다를 수 있습니다"
fi
```

**After**

```bash
CONF="$(gql 'query{post(input:{id:"'"$POST_ID"'"}){id dueAt status}}' 2>/dev/null || true)"
CDUE="$(printf '%s' "$CONF" | jq -r '.data.post.dueAt // empty' 2>/dev/null || true)"
CSTAT="$(printf '%s' "$CONF" | jq -r '.data.post.status // empty' 2>/dev/null || true)"
if [ -n "$CDUE" ] && [ "$CDUE" != "$DUE" ]; then
  echo "   🔺 Buffer 가 적재 «뒤에» 슬롯을 옮겼습니다: $DUE → $CDUE (원장에는 확인한 값을 적습니다)"
  DUE="$CDUE"
elif [ -z "$CDUE" ]; then
  echo "   🔺 예약 시각을 다시 확인하지 못했습니다 — 원장 값이 실제와 다를 수 있습니다"
fi
# 🔴 «예약됐다»와 «draft 로 남았다»는 겉이 같다 — dueAt 은 양쪽 다 있다.
#    draft 는 시각이 와도 **절대 안 나간다**. 2026-09-19 감사에서 인스타 draft 9건이
#    발견됐고 그중 하나가 «오늘 20:00» 자리였다. 조용히 넘어가면 편이 통째로 사라진다.
if [ -n "$CSTAT" ] && [ "$CSTAT" != "scheduled" ] && [ "$CSTAT" != "sending" ] && [ "$CSTAT" != "sent" ]; then
  echo "   ❌ 이 게시물은 «$CSTAT» 입니다 — 예약이 아닙니다. 시각이 와도 안 나갑니다."
  echo "      Buffer 화면에서 이 게시물을 열어 «예약»으로 올려 주세요: post $POST_ID"
  FAILED_STATUS=1
fi
```

그리고 스크립트 끝에서 `FAILED_STATUS` 가 1이면 **0이 아닌 코드로 끝낸다** —
적재는 이미 됐으니 되돌리지 않지만, 「됐다」고 말하지는 않는다.

### 2-c. 큐 잔량 경고 — `scripts/next-slot.py`

`next-slot.py --from-buffer` 는 이미 Buffer `posts` 를 전수로 읽는다(ADR-0263).
같은 자리에서 **앞으로 7일 안에 «발행일인데 예약이 없는 날»** 을 세어 stderr 로 알린다.

```python
# next-slot.py main() 말미 (자리를 고른 뒤)
# 🔴 자리를 골라 주는 것과 «큐가 살아 있나»는 다른 일이다.
#    2026-09-19 실측: 앞으로 10일 중 발행일 8일인데 예약된 날이 3일이었다.
empty = [d for d in next_publish_days(now, 7) if d not in booked_days]
if len(empty) >= 3:
    print(f"⚠️  앞으로 7일 중 {len(empty)}일이 비어 있습니다: "
          f"{' · '.join(d.strftime('%m-%d(%a)') for d in empty)} — 재고를 채우세요",
          file=sys.stderr)
```

`booked_days` 는 **`status` 가 `scheduled`/`sending` 인 것만** 센다 — draft 는 빈 날이다.

## 확인

```bash
# 사람: Buffer 대기 전수 (이 감사가 쓴 조회)
#   mcp__buffer__list_posts org=BUFFER_ORG_ID
#     status=[draft,needs_approval,scheduled] first=40 sort=[{dueAt,asc}]
# 기계: 다음 적재에서 status 줄이 뜨는지
./scripts/publish-buffer.sh <편폴더>    # → "📅 확정 예약" 위에 status 판정이 붙는다
python3 scripts/next-slot.py --kind reel --from-buffer   # → 빈 날 경고
```

## 이 변경이 건드리는 다른 규칙

- [ADR-0185](../../decisions/_archive/0185-publishing-cadence-caption-line-and-explicit-channel.md) — **지키는 쪽**이다. 뒤집지 않는다.
- [ADR-0186](../../decisions/_archive/0186-buffer-upload-is-the-approval.md) 「버퍼 적재가 승인이다」 — `draft` 는 적재가 **안 된** 상태라 승인도 안 선다. 이 검사가 그 경계를 세운다.
- [ADR-0263](../../decisions/) 커서 페이지네이션 전수 — `booked_days` 도 전수여야 한다.
- `CLAUDE.md` §9 «안 터지고 조용히 틀리는 자리는 기계가 본다» — 이 패치가 그 자리 하나를 덮는다.
