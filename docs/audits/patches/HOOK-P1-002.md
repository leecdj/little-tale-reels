# HOOK-P1-002 — 다음 2편을 «앱에서 직접 발행»으로 — 반증되지 않은 마지막 변수

> 출처: `docs/audits/2026-09-19-hook-retention.md` §5
> 🔴 **「도달이 오른다」는 주장이 아니다.** 반증되지 않은 유일한 변수를 **한 번에 하나씩** 재는 제안이다.

## 반증된 것 (원장 전수)

| 가설 | 반증 |
|---|---|
| 짧고 답이 빠르다 | `왜폰만봐` 2컷 10.5s · 답 2.5s → 도달 **N**. 12.5s 이하 5편 중앙값 **270** |
| 공유가 밀었다 | 공유율 0.45%는 **3위** (또읽어줘 0.62% → N) |
| 시청 시간이 밀었다 | `잘그렸네` 가 절대(15.0s vs 3.0s)·상대(71% vs 25%) 둘 다 앞서고 도달은 1/7.6 |
| 게시 간격 | 간격별 도달 중앙값 <6h 245 · 6~18h 319 · 18~30h 390 · >30h 456 — **길수록 낮다** |

그리고 배수 자체가 과장돼 있다 — 원장 2위는 `친구가안놀아준대` **N**, 배수 **2.59**.

## 반증되지 않은 것 — 게시 경로

`data/insights/2026-09-18-물먹고싶어.json` `posted_note` 가 직접 적었다:

> 🔴 **Buffer 를 안 거치고 사장님이 인스타 앱에서 직접 올렸다** (2026-09-14 밤).

원장 39편 중 **이 한 편만** 그렇다(나머지는 `output/queued.log` 에 버퍼 id 가 있다 —
`친구가안놀아준대` 도 line 51 `6a8e703f…`).

딸려 오는 것 셋:
- ⓐ 캡션을 앱에서 직접 썼다 (그래서 한 달간 원장 매핑이 빗나갔다 — ADR-0439 기계 결함 #1)
- ⓑ **인스타 음원 라이브러리를 붙일 수 있는 유일한 경로**
  (`EXTERNAL-FACTS.md` 「Buffer 는 게시물에 음원을 못 붙인다 (API 제약)」)
- ⓒ 22:09 게시 — 원장에서 22시 이후는 이 편과 `친구가안놀아준대`(22:42) 둘뿐이고 그 둘이 도달 N·2위
  🔴 **ⓒ는 약하다** — `친구가안놀아준대` 의 `posted_at` 은 원장 자신이 「미확인」이라 적었고
  큐에 네 번 올랐다(`output/queued.log:34,43,48,51`)

## 하는 일

### ① 다음 2편 — 승인은 Buffer, **발행만** 손으로

1. 평소대로 `publish-buffer.sh` 로 적재한다 → **이것이 승인이다**
   ([ADR-0186](../../decisions/_archive/0186-buffer-upload-is-the-approval.md) 그대로)
2. 예약 시각 **전에** Buffer 에서 그 게시물을 지우고, 사장님이 앱에서 같은 영상·같은 캡션으로 올린다
3. 🔴 지우는 것은 **사람 몫**이다(`EXTERNAL-FACTS` — `editPost` 는 채널을 못 바꾸고 예약 삭제도 사람 몫)

### ② 원장에 칸 둘 — `data/insights/<슬러그>.json`

```jsonc
{
  "publish_path": "app",        // "app" | "buffer"
  "audio": "ig-library"         // "ig-library" | "none"
}
```

`scripts/log-insight.py` 에 인자 둘:

```python
    ap.add_argument("--publish-path", choices=("app", "buffer"), default=None,
                    help="게시 경로 — 앱 직접 발행인지 Buffer API 인지 (HOOK-P1-002)")
    ap.add_argument("--audio", choices=("ig-library", "none"), default=None,
                    help="인스타 음원 라이브러리를 붙였는지 — 앱 경로에서만 가능하다")
```

🔴 **소급 라벨은 원장에만 적는다. 대본은 안 만진다** — ADR-0439 D5 가 실측으로 배운 그 함정이다.
소급 대상은 `2026-09-18-물먹고싶어` 한 편:

```bash
python3 scripts/log-insight.py 2026-09-18-물먹고싶어 --publish-path app
```

### ③ 판정

2편이 서면 `publish_path` 로 갈라 도달 중앙값을 본다. 표본 3편(기존 1 + 신규 2)이라
**배수를 만들지 않는다**(insights README — 「표본 5편 미만 지표는 배수를 만들지 않는다」).
방향만 보고, 같은 방향이면 2편을 더 산다.

## 건드리는 다른 규칙

- [ADR-0186](../../decisions/_archive/0186-buffer-upload-is-the-approval.md) 「버퍼 적재가 승인이다」 —
  **그대로 선다.** 승인 신호는 Buffer 적재이고, 바뀌는 것은 «발행 손»뿐이다
- [ADR-0185](../../decisions/_archive/0185-publishing-cadence-caption-line-and-explicit-channel.md) D1
  「일요일 제외 20:00」 — **지킨다.** 앱에서도 같은 시각에 올린다(변수를 하나만 바꾼다)
- `CLAUDE.md` 자동화 경계 「게시 = 사람 필요」 — 원래 사람 칸이다. 넓히지 않는다

## 난이도 · 효과

**S** (사람 손 2분 × 2편 + 원장 칸 2개) / 계정 최고 편의 원인이 재현 가능해지거나, 마지막 가설이 반증된다
