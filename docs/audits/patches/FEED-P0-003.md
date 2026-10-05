# FEED-P0-003 — 피드의 «세대»를 하나로 합친다

> 출처: `docs/audits/2026-09-19-feed-cohesion.md` · **승인 대기** — 감사는 고치지 않았다.
> `docs/USER-TASKS.md` **U19** 의 확장판이다. U19 는 「둘이 섞인다」고 적었는데 **지금은 여섯이다.**

## ① 사람이 하는 일 — 게시 편 캡션 꼬리 통일 (인스타 앱 · 편당 15초)

**목표 문안 (v5 · `scripts/check-comment.py:670` `V5_SIG1` 이 새 편에 강제하는 것과 같다)**

```
—
🎬 Little Tale (@littletale_official) | 속마음 극장
아이의 속마음을 들려주는 공간
```

🔴 **Buffer 화면에서 고치지 마라 — 영상이 사라진다** (`editPost` 가 교체 · EXTERNAL-FACTS 2026-08-20 실측).
인스타 앱 → 게시물 → `⋯` → **수정** → 꼬리만 교체.

| 발행 | 편 | 지금 꼬리 첫 줄 | 「프로필 링크」줄 |
|---|---|---|---|
| 09-19 | `2026-09-29-때릴때` | **확인 불가**(대본이 main 에 없다) | ? |
| 09-19 | `2026-09-15-그말이안나와` | 리틀테일 (@littletale_official) | 🔺 있음 |
| 09-18 | `2026-09-25-몰라만해` | ✅ 이미 v5 | — |
| 09-18 | `2026-09-24-잘그렸네` | ✅ 이미 v5 | — |
| 09-18 | `2026-09-16-동생만좋아하잖아` | 리틀테일 (@littletale_official) | 🔺 있음 |
| 09-18 | `2026-09-05-소리친밤` | 리틀테일 (@littletale_official) | 🔺 있음 |
| 09-16 | `2026-09-20-왜폰만봐` | ✅ 이미 v5 | — |
| 09-14 | `2026-09-18-물먹고싶어` | ✅ 이미 v5 | — |
| 09-14 | `2026-09-05-남의집아이` | 리틀테일 (@littletale_official) | 🔺 있음 |
| 09-08 | `2026-09-02-자라고하면` | 리틀테일 (@littletale_official) | 🔺 있음 |
| 09-06 | `2026-09-04-번아웃` | 리틀테일 (@littletale_official) | 🔺 있음 |
| 09-05 | `2026-09-02-내가하려고했는데` | 리틀테일 (@littletale_official) | 🔺 있음 |
| 09-04 | `2026-09-01-깜깜한방` | 리틀테일 (@littletale_official) | 🔺 있음 |
| 09-03 | `2026-09-02-동생한테양보해` | 리틀테일 (@littletale_official) | 🔺 있음 |
| 09-02 | `2026-09-02-친구랑싸웠대` | 리틀테일 (@littletale_official) | 🔺 있음 |
| 09-01 | `2026-08-29-부부싸움` | 매일 밤 한 **편**, 리틀테일 (@…) | — |
| 08-30 | `2026-08-28-또읽어줘` | 매일 밤 한 **편**, 리틀테일 (@…) | — |
| 08-29 | `2026-08-28-안가면안돼` | 매일 밤 한 **편**, 리틀테일 (@…) | — |
| 08-28 | `2026-08-25-잘크는신호` | 매일 밤 한 **장**, 리틀테일 (@…) | — |
| 08-27 | `2026-08-26-위험한물건` | 매일 밤 한 **장**, 리틀테일 (@…) | — |
| 08-26 | `2026-08-24-친구가안놀아준대` | 동화를 읽는 아이에서, | 🔺 있음 |
| 08-26 | `2026-08-25-울컥하는순간` | 매일 밤 한 장, 리틀테일. | 🔺 있음 |
| 08-26 | `2026-08-17-거짓말` | 매일 밤 한 장, 리틀테일. | 🔺 있음 |
| 08-22 | `2026-08-18-깜깜한방` | 매일 밤 한 장, 리틀테일. | 🔺 있음 |
| 08-21 | `2026-08-16-미워` | 매일 밤 한 장, 리틀테일. | 🔺 있음 |

**고칠 것 21편** (v5 인 4편 + 확인 불가 1편 제외).

**순서** — 위에서부터. 첫 화면 9칸(위 5줄)만 고쳐도 **첫 인상이 통일된다.**
9칸 중 고칠 것은 4편(그말이안나와 · 동생만좋아하잖아 · 소리친밤 · 남의집아이)뿐이다.
🔴 **이 4편만 고치는 것이 이 패치의 최소 단위다** — 30분이 아니라 1분이다.

### 같이 지우는 줄 — 「프로필 링크에서 먼저 알려드려요」

```
아이가 직접 만드는 동화책, 곧 나와요.
프로필 링크에서 먼저 알려드려요.      ← 이 줄을 지운다
```

`brand/profile.json` 의 `link.state` 가 `"미확정"`·`url` 이 `null` 이라 **가리킬 데가 없다**
(링크를 비우는 것 자체는 [ADR-0156](../../decisions/_archive/0156-positioning-canon-and-profile-shopfront.md) D6 결정 — 뒤집지 않는다).
해당 편 **15편**(위 표 🔺). 현행 v5 캡션에는 이 줄이 **이미 없다** — 규칙은 맞고 옛 편만 남았다.

## ② Buffer draft 5건 삭제 (카드뉴스)

`6a8f0c36` · `6a85e180` · `6a8f5c4e` · `6a85e171` · `6a85e127`
→ 전부 카드뉴스이고 트랙은 보관됐다([ADR-0348](../../decisions/0348-production-sprint-and-the-system-diet.md) · 중단 [ADR-0152](../../decisions/_archive/0152-cardnews-track-paused.md)).
캡션도 옛 세대다. 자세한 목록은 `FEED-P0-001.md` ①.

## ③ 커버 마크(①·④)는 **소급하지 않는다** — 그 대신

게시된 릴스의 커버는 바꿀 수 없다(커버는 영상 머리 0.4초 프레임이고, Buffer 는 커스텀
썸네일을 거절한다 — EXTERNAL-FACTS 2026-08-26 실측). 그래서:

- 마크 없는 16편은 **그대로 둔다.** 내리지 않는다 — 도달 이력이 사라진다.
- 대신 **핀 3칸**으로 그리드 맨 위를 덮어 세대 경계를 시야 밖으로 민다 → `FEED-P0-005`.
- 새 편은 이미 `meta.series` 가 강제되고 있다(`check-render.py` R11-17: *"`meta.series` 가
  있으면 프로그램명 + 채널명이 거기 서야 한다"*). **앞으로는 안 생긴다.**

## 확인

```bash
# 게시 편 캡션 꼬리 종류 세기 (1이 되어야 한다)
python3 - <<'PY'
import json,glob,os
ins={}
for p in glob.glob('data/insights/*.json'):
    b=os.path.basename(p)
    if b.startswith('_'): continue
    d=json.load(open(p))
    if d.get('posted_at') and d.get('status') in ('live','live?'): ins[d['slug']]=d
sig=set()
for slug in ins:
    for base in ('output/drafts','output/held','output/approved'):
        f=f'{base}/{slug}/caption.txt'
        if os.path.exists(f): break
    else: continue
    L=[l.strip() for l in open(f,encoding='utf-8')]
    i=[k for k,l in enumerate(L) if l.startswith('—')]
    if i: sig.add(next((x for x in L[i[-1]+1:] if x), ''))
print(len(sig), sig)
PY
```

🔴 **주의**: 위 검사는 **레포의 `caption.txt`** 를 본다. 인스타 앱에서 고친 것은 레포에
안 들어온다 — 손보고 나면 해당 `caption.txt` 도 같이 맞춰야 이 검사가 뜻을 갖는다.
(그 편집은 이 감사 범위 밖이다 — DOCTRINE §8.)

## 이 변경이 건드리는 다른 규칙

- `docs/USER-TASKS.md` **U19** — 이 패치가 그것의 확장이다. 끝나면 U19 를 닫는다.
- [ADR-0206](../../decisions/0206-caption-what-we-do-line-is-one-source.md) 「캡션 «무엇을 하는 곳» 한 줄은 하나」 — 이 패치가 그 결정의 미완 부분이다.
- [ADR-0156](../../decisions/_archive/0156-positioning-canon-and-profile-shopfront.md) D6 「링크는 비운다」 — 뒤집지 않는다. **비운 채로 가리키는 것**만 고친다.
- `scripts/check-comment.py` `V5_SIG1` — 새 편에는 이미 걸려 있다. 바꾸지 않는다.
