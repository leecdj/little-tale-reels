# CINEMATOGRAPHY — 촬영 문법 (컷마다 카메라·빛을 «필드»로 정한다)

> 신설 2026-09-06 · 사용자 지시 「더 영화같이 모션도 쓰고 줌인 줌아웃 빛 연출 카메라 비추는 정도 등
> **구조적으로 진짜 영화 촬영처럼 한 컷 한 컷 신중히** 영상미 있게」 · [ADR-0344](decisions/0344-cinematography-fields-and-the-native-audio-experiment.md).
> 🔴 **기본은 여전히 «잠금»이다.** 2026-09-01 실측(`data/trends/2026-09-01-motion-measured.md`)에서
> 카메라를 풀어 두면 **드리프트 · 프레임 출입 · 시선이 카메라로 옴**이 났다. 그래서 카메라는
> «삭제»가 아니라 **컷마다 켜는 필드**로 연다 — 켠 컷만 움직이고, 안 켠 컷은 옛 문장 그대로다.
> 기계: `clip-prompt.py`(조립) · `check-clip-prompts.py` **K84**(검사).

## 0. 왜 필드인가 — 같은 실측이 두 가지를 말했다

| 실측(2026-09-01) | 뜻 |
|---|---|
| Kling 클립 변화중앙 **0.07** · 켄번즈(0원) **0.35** · 레퍼런스 중앙 **0.15** | 🔴 **우리 영상은 너무 안 움직인다** — 사용자 방향이 맞다 |
| 풀어 두면 드리프트·프레임 이탈·카메라 응시 | 🔴 **아무 데나 움직이면 망가진다** — 잠금이 생긴 이유 |

👉 둘 다 참이다. 답은 **«어디서 어떻게 움직일지를 대본이 적는 것»**이다. 카메라도 `motion` 처럼 작가의 결정이다.

## 1. 필드 — `cuts[].cam` · `cuts[].light`

```json
{ "n": 3, "shot": "wide",
  "cam":   { "move": "dolly-in", "angle": "low", "note": "두 걸음 뒤의 밀리에게 천천히 다가간다 — 끝 프레임에서 밀리 어깨가 화면 1/3" },
  "light": "창가 역광 · 늦은 오후" }
```

| 필드 | 값 | 없으면 |
|---|---|---|
| `shot` (있던 것) | `wide` · `two` · `close` · `insert` — **크기** | (있어야 한다 · S67) |
| `cam.move` | 아래 §2 어휘 중 하나 — **움직임** | `static` = 잠금(지금과 같다) |
| `cam.angle` | `eye` · `low` · `high` — **높이** | `eye` (아이 눈높이 · 지금과 같다) |
| `cam.note` | 한국어 한 줄 — **어디서 어디로**. `move` 가 `static` 이 아니면 **필수** | — |
| `light` | 한 줄 · 20자 안 — 이 컷의 **빛 수식** | `meta.lighting`(편 공통) 그대로 |
| 🆕 `flashback` | `true` — 이 컷은 «그때»다(회상). 프롬프트에 기억의 톤이 얹힌다 | `false` |

🔴 **한 컷 한 움직임.** 「dolly-in 하다가 pan」은 없다 — 컷을 나눈다(대사와 같다 · S95).
🔴 **`cam.note` 가 없는 움직임은 반려**(K84). 「어디로」가 없으면 모델이 표류한다 — 잠금이 생긴 그 사고다.

## 2. 어휘 — 영상 모델이 알아듣는 것만 (리서치 2026-09-06 · 원문 미열람)

| `cam.move` | 영어(프롬프트에 그대로) | 언제 |
|---|---|---|
| `static` | locked off | **기본.** 대사 컷 · 정리(흉상) 컷 · 🔴 되감기 «정지» 컷 |
| `dolly-in` | slow dolly in, camera physically moves closer | 속마음이 커지는 자리 · 되감기 뒤 아이 시점 |
| `dolly-out` | slow dolly out, camera physically pulls back | 착지 · 인물이 작아 보여야 할 때(두 걸음 뒤) |
| `zoom-in` / `zoom-out` | slow optical zoom in/out, camera stays put | 렌즈만. dolly 보다 «보는 사람이 다가간다»는 느낌이 약하다 — 🔴 SC(시트콤)에서는 금지(S96 · ADR-0337) |
| `pan-left` / `pan-right` | slow pan left/right, camera pivots on its base | 무대를 훑을 때 · 두 사람 사이 |
| `tilt-up` / `tilt-down` | slow tilt up/down | 위를 올려다볼 때 · 손에서 얼굴로 |
| `track` | tracking shot, camera follows the subject at constant distance | 걷는 컷 |
| `crane-up` / `crane-down` | slow crane up/down | 오프닝 마스터 · 착지 |
| `handheld` | subtle handheld sway, no drift | 긴장 컷 — 🔴 «subtle» 없이 쓰면 표류다 |

🔴 **안 쓰는 것** — `dolly-zoom`(현기증 · 모델이 안정적으로 못 한다) · `whip-pan` · `shake` · `orbit`(360). 리서치 가이드가 권해도 우리 화풍(플랫/3D 카툰)과 9:16 에서 검증이 없다.

## 3. 빛 — 편의 광원은 하나, 컷은 «수식»만

- `meta.lighting` 이 편 공통 광원이다(있던 것 · 「부엌 천장등 하나 · 창밖 옅은 남색」).
- `light` 는 그 위에 **한 컷의 수식**만 얹는다: 「창가 역광」·「스탠드 하나만」·「문틈 빛」.
- 🔴 **광원을 바꾸지 않는다.** 「낮→밤」·「실내→실외」는 `light` 가 아니라 **다른 무대**다.
- 코미디(SC)는 **밝게** 간다(REEL-SITCOM §7). 속마음 편은 「한 단 어둡게」까지.

## 3-5. 🆕 연출 문법 — 대사 · 속마음 · 회상 ([ADR-0345](decisions/0345-a-directing-department-inner-voice-approaches-the-face.md) · [`PRODUCTION.md`](PRODUCTION.md) §2)

| 컷 | 입 | 카메라 | 기계 |
|---|---|---|---|
| **대사** (voWho · 인용) | 움직인다 | **선다** 또는 wide/two 에서 pan·track. 🔴 close 접근 금지 | `mouth_owner` · K85 |
| **속마음** (둘 다 없음) | 닫힌다 | 🔴 **얼굴로 다가간다** — `dolly-in` 기본 파생(2026-09-07 이후 편) | K3 · K85 |
| **회상** (`flashback: true`) | 인용으로 · voWho 없이 | `static` 또는 느린 `dolly-out` | K85 |

🔴 파생이 기본이고 대본의 `cam` 이 이긴다. 속마음 컷을 세우려면 `cam.note` 에 왜인지 — 말없이 끄면 반려.

## 4. 어디에 무엇을 — 되감기 포맷의 기본 배치 (ADR-0343 골격에 댄 것)

| 컷 | `shot` | `cam.move` | 왜 |
|---|---|---|---|
| 관찰 (훅) | two | `static` 또는 `dolly-in` 아주 느리게 | 거울형은 «안 고친다» — 카메라도 조용히 |
| 이름표 | two/close | `static` | 부모의 문장이 서는 자리 |
| 되감기 «정지» | wide | 🔴 **`static` 강제** | 정지 + 자막 교체가 장치다 — 움직이면 되감기가 아니다 |
| 아이 시점 | close/wide | `dolly-in` · `tilt-up`(또래를 올려다본다) | 속마음이 커지는 자리 · **여기가 영상미의 자리다** |
| 착지 | wide | `dolly-out` 또는 `crane-up` | 관계를 넓게 |
| 정리 (흉상 카드) | — | `static` | 카드다 |
| 오늘 | wide | `static` | 마지막은 조용히 |

## 5. 🔴 하지 않는 것

- **`motion` 을 카메라로 대신하지 않는다.** 인물이 안 움직이는데 카메라만 움직이면 «켄번즈»다(0원으로 되는 걸 7.5크레딧 주고 산다).
- **시선은 여전히 카메라로 안 온다** · **프레임 출입 없음** · **글자 없음** — 잠금의 세 조항은 `cam.move` 와 무관하게 늘 붙는다.
- **한 편에 움직이는 컷은 절반 이하** — 전부 움직이면 아무것도 안 움직인 것과 같다(관찰 대상 · 규칙 아님).

## 6. 배선

| 무엇 | 어디 |
|---|---|
| 필드 → 영어 프롬프트 | `scripts/clip-prompt.py` `CAM_EN`·`ANGLE_EN` — `cam.move` 가 있을 때만 잠금 문장을 바꾼다 |
| 어휘·note 필수·SC 줌 금지·정지 컷 static | `scripts/check-clip-prompts.py` **K84** |
| 실측 | 굽고 나서 `data/trends/2026-09-01-motion-measured.md` 의 잣대(변화중앙)로 **같은 컷 static vs move** 를 잰다 — 규칙은 그 뒤에 조인다 |
