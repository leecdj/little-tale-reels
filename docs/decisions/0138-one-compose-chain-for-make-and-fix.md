---
adr: 0138
status: accepted
date: 2026-08-29
topic: pipeline
supersedes:
superseded-by:
---

# 0138. 합성 체인은 한 벌이다 — «만들 때»와 «고칠 때»가 같은 스크립트를 부른다

- 날짜: 2026-08-29
- 상태: 채택
- 관련: ADR-0129(clipTail·전환음·프레임 동기), ADR-0117(BGM 폐지·전환음), ADR-0097(커버 머리 0.4초),
  ADR-0065(막대 차오름), ADR-0032(슬로모·tpad 폐지), ADR-0016(합성 산출물 3종)

## 배경

`scripts/recompose-reel.sh`(텍스트 수정 루프)의 ⑦ 단계가 **`scripts/compose-reel.sh`(v1)**
를 불렀다. 그런데 편은 전부 **`scripts/compose-reel-v2.sh`** 로 굽는다 —
make-reel Phase 5 가 그렇게 적혀 있고, 목소리 믹스·컷 전환음·연구 카드 입 모션·
막대 차오름·썸네일 띠가 전부 v2 에만 있다. 커버(`prepend-cover.sh`)는 v1 쪽 체인에
**아예 없었다.**

실측(2026-08-29): `output/drafts/2026-08-28-또읽어줘` 컷9 는 `cuts[].clipTail` 로
클립 꼬리만 쓴다 — 시작 그림이 «낮 우비+빨간 장화», 끝 그림이 «밤 잠옷»이라 Kling 이
그 사이에서 옷을 갈아입히기 때문이다(ADR-0129). **`clipTail` 을 아는 건 v2 뿐이다.**
그래서 make-reel Phase 7-1 이 시키는 대로 `recompose-reel.sh` 를 돌리면 v1 이 그 필드를
무시하고 **장화 구간이 다시 화면에 나온다.** 이번엔 사람이 알고 v2 체인을 손으로 돌려
피했다.

🔴 **아무것도 안 터진다.** 계약(check-storyboard)·픽셀 게이트(check-render)·실물 게이트
(ship-check)를 전부 통과하고, 스크립트는 `exit 0` 으로 끝난다. CLAUDE.md §9 의
「렌더가 아는 타입과 검사기가 아는 타입이 갈려 검사기가 헛돌았다」와 같은 병이고,
이번에는 갈린 둘이 **«렌더» 자신**이었다.

## 결정

### 1. 재합성도 Phase 5 와 같은 두 줄로 굽는다

```bash
./scripts/compose-reel-v2.sh output/drafts/{슬러그}
./scripts/prepend-cover.sh   output/drafts/{슬러그}
```

커버는 조건부가 아니다 — `cover.png` 가 없으면 **실패로 끝낸다**(경고로 지나가지 않는다).
커버가 곧 그리드 썸네일이고, 합성기는 `reel.mp4` 를 통째로 새로 쓰므로 이 단계가 빠지면
**글자를 한 번 고칠 때마다 커버가 조용히 사라진다.**

### 2. v1 은 `scripts/_archive/` 로 치운다 — 조건 분기를 만들지 않는다

v1 이 남을 이유가 있는지 실측으로 봤다. **없다.**

| 경로 | 합성기 | 입력 |
|---|---|---|
| 자막·목소리 편 | `compose-reel-v2.sh` → `prepend-cover.sh` | `storyboard.json` |
| 무자막 편 (충전완료·여권사진·엄마앞에서) | `compose-silent-reel.sh` | **`cuts.json`** (다른 포맷) |

무음 편은 자막 0줄·대사 0줄이라 `storyboard.json` 경로가 통째로 성립하지 않는다 —
v1 이 맡던 자리가 아니다. 재고 12편의 `storyboard.json` 은 **전부** 목소리 편이다.
그래서 «무음이면 v1» 같은 분기를 만들 자리가 없다.

대신 `recompose-reel.sh` 에 **조기 관문**을 뒀다: `voice/` 가 없으면 아무것도 굽기 전에
멈추고 두 갈래를 말한다(목소리 편 → `gen-voice.sh` · 무음 편 → `compose-silent-reel.sh`).
옛 코드의 「voice/ 없음 — 무음 편으로 간다」는 v2 아래서 **거짓말**이다(합성기가 한참 뒤에
「조각 없음」으로 죽는다).

🔴 **«안 부르기»로는 부족해서 치웠다.** v1 은 죽은 코드가 아니라 **살아서 조용히 틀린
코드**였다. 경로에 있는 한 다음 사람이 또 부른다.

### 3. 배선을 기계에 적는다 — `check-harness.py` ⑤

CLAUDE.md §9 의 규율 그대로다. 규칙만 적으면 재발한다.

| 무엇 | 잡는 사고 |
|---|---|
| ⓐ 대본을 굽는 합성기는 **하나** | 둘이면 아는 필드 집합이 갈린다 — 한쪽만 아는 필드가 조용히 무시된다 |
| ⓑ 부르는 자리(`recompose-reel.sh` · make-reel SKILL.md)가 **같은 체인**을 부른다 | «만들 때»와 «고칠 때»의 산출물이 갈린다 |
| ⓒ «합성 때만» 듣는 대본 필드를 담당 스크립트가 **실제로 읽는다** | 대본에 적어도 아무 일도 안 일어나는 필드 (`coverSec` 이 그랬다) |

ⓒ 의 표(`COMPOSE_CHAIN["fields"]`)가 이 ADR 이 만드는 «두 합성기가 아는 필드 집합»의
단일 권위다. 지금 여덟이다:
`clipTail` · `lineClip` · `shiftY` · `push` · `thumbBand` · `sfx` (합성기),
`coverSec` · `bgmFrom` (커버).
**합성에만 듣는 필드를 새로 심으면 여기 적는다** — 안 적으면 다음 사람이 합성기를 바꿀 때
무엇이 사라지는지 알 길이 없다.

## 결과

- 좋음: 텍스트 수정 루프가 Phase 5 와 같은 산출물을 낸다. `clipTail`·전환음·입 모션·
  막대·썸네일 띠·커버가 재합성 뒤에도 살아 있다.
- 좋음: 사고를 **재현하는** 테스트가 붙었다 — `check-harness.test.sh`(⑤ 네 가지) ·
  `recompose-reel.test.sh`(체인 순서 · 조기 관문 · 커버 관문).
- 나쁨: v1 이 들고 있던 상수 사본 둘(`CLIP_SEC`·`LAND_STILL`)이 `check-constants.test.sh`
  에서 빠졌다. 대신 v2 가 든 사본을 넣었다 — `GAP`(fit-to-voice 와 같아야 한다) ·
  `landSec` 폴백 2.5(계약 `LAND_STILL` 과 같아야 한다). 사본 수는 줄었지만
  **v2 를 안 보던 자리를 보게 됐다.**
- 나쁨: `ship-check.sh` 의 더킹 가드(ADR-0076)가 v1 을 보고 있었다. v1 을 옮기기만 했다면
  grep 이 빈손으로 끝나 **가드가 조용히 통과**했을 것이다 — 같이 v2 로 옮겼다.
  (CLAUDE.md §8 「안전한 척만 하는 가드는 없는 가드보다 나쁘다」의 새 사례.)
- 알고 있는 구멍: ⓒ 는 «담당 스크립트가 그 이름을 읽는가»만 본다. **필드를 옳게 쓰는지는**
  안 본다. 그건 산출물을 보는 게이트(ship-check·사람)의 몫이다.
