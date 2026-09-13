---
adr: 0380
status: rejected
date: 2026-09-13
topic: reel
supersedes:
superseded-by:
---

# ADR-0380: (기각) 릴스 TTS 엔진을 Typecast 로 — 청음에서 «꽥꽥거린다»로 되돌렸다

## Context

속마음 극장 4편의 아이 목소리를 사용자가 세 번 「이상하다」고 했다. 파이프라인 쪽 병(클릭·경계·
후처리 배속)은 ADR-0376 까지로 다 잡혔는데도 그랬다. 남은 것은 **음색**이다 — Gemini TTS 30종에
아이가 없다. Zephyr 는 어른이고(음역 실측 216~276Hz), 페르소나로도 피치 리샘플로도 아이가 안 됐다.

후보 셋을 같은 대사로 견줬다(2026-09-13):

| | 아이 음색 | 줄별 연기 | 속도 | 한국어 | 우리 이력 |
|---|---|---|---|---|---|
| Gemini | 없음 | 지시문(편 단위) | 지시 + ±10% | 목소리마다 편차 | 현행 |
| Typecast | **있음** — 제품 앱의 밀리(Lindsay · 2026-07-16 6후보 청음 확정) | smart 감정(문맥) | **네이티브 tempo** | 가장 자연 | ADR-0039 가 «줄단위가 끊겨 들린다»로 기각 |
| ElevenLabs v3 | 설명문으로 설계 | 오디오 태그 | 네이티브 0.7~1.2 | 좋음 | 사용자 「안 할 거야」 |

ADR-0039 의 기각 사유는 **Gemini 의 병**이었다 — 호출마다 낭독이 리롤되어 «컷마다 딴 사람». Typecast 는
배우와 seed 가 고정이라 줄마다 같은 사람이고, 문맥(previous/next_text)이 억양을 잇는다. 스모크(그말이안나와
사본)에서 원테이크 모드는 아이의 짧은 줄을 STT 가 잘못 들어(「삽을 줬어」→「잡아줬어」) 4회 다 버렸고,
줄단위 모드는 한 번에 통과했다 — 잘못 읽은 게 아니라 잘못 들은 것이었다.

사용자 확정: 「그렇게 해」(셋 다 Typecast) · 빠르기는 「지금보다 느려지나」에 1.3 으로 답했다(1.15 는 지금보다
10~15% 느리다).

## 🔴 결과 — 같은 날 14:47 기각 (사용자 청음)

4편을 Typecast(줄단위 · tempo 1.3)로 굽고 소리친밤·그말이안나와를 들려드리자: 「목소리가 기존보다 더
안 좋아졌어 · 엄마랑 선생님 발음도 이상하고 높낮이 톤도 이상 · 아이도 꽥꽥거려 · 목소리는 그냥 다 기본 거
유지하자」. **Gemini 로 되돌렸다**(engine.default = gemini · 4편 재절단·재합성). 배선은 남긴다.

내 잘못 하나가 분명하다: 승인된 표본은 **원테이크 · tempo 1.15**(샘플 b·e)였는데, 내보낸 것은 **줄단위 ·
tempo 1.3** — 변수 둘을 한꺼번에 바꿨다. 줄단위는 줄마다 문장을 닫는 억양(「높낮이 톤이 이상」)을 만들고,
1.3 은 Typecast 가 내부에서 시간을 늘여 음색이 «꽥» 해진다(추정 · 안 쟀다). 승인된 표본과 다른 것을 내보내면
승인이 아니다 — 다음엔 표본 그대로 한 편만 먼저 굽는다.

## Decision (기각됨 — 아래는 시험 당시의 설계)

1. **`brand/acting-map.json` `engine.default = "typecast"`.** 배우는 제품 `personas.ts` 와 같다 —
   아이 Lindsay · 엄마 Leehyun · 아빠 · 선생님 Yuri. 릴스를 본 부모가 앱을 열면 같은 목소리가 난다.
2. **줄마다 굽는다** (`engine.typecast.mode = lines` · `gen-voice-onetake.bake_lines_typecast`). 경계 자르기·
   STT 분할·군더더기 제거는 이 경로에 **없다**. 다듬기(머리 20ms·꼬리 60ms)·페이드·클릭 게이트·음량 정규화·
   원장 형식은 Gemini 경로와 같다.
3. **속도는 `engine.typecast.tempo` 가 권위다 — 1.3, 후처리 0.** `autoTempo=false`: pace.target 으로 tempo 를
   올리지 않는다. 클립 예산에 안 들어갈 때만 tempo 를 올려 다시 굽는다(atempo 가 아니다).
4. **키는 마케팅 전용 `TYPECAST_API_KEY`.** 제품 키로 폴백하지 않는다(제품 크레딧이 마르면 결제 고객의
   읽어주기가 멈춘다 · `docs/COST.md`). 1자 = 1크레딧.
5. Gemini 경로는 `VOICE_ENGINE=gemini` 로 그대로 산다(되돌릴 길 · 사람 녹음 `--takes` 도 그 경로).

## Consequences

- 좋음: 아이가 아이 목소리다. 편 사이 속도가 같다(고정 배우 · 고정 tempo). 하루에 세 번 잡던 «경계·군더더기»
  자리가 구조적으로 없다.
- 좋음: 브랜드 연속 — 앱과 같은 배우.
- 나쁨(수용): 유료다(편당 ~300자 ≈ 300크레딧). 인용 줄의 연기(고함·속삭임)는 smart 감정에 맡긴다 — 줄별
  `emotion_preset` 덮어쓰기는 다음 편에서 필요하면 `cuts[].say`-류로 연다.
- 나쁨(수용): 이미 산 클립은 옛 1.4배 음성에 맞춰진 것이라 tempo 1.3 에서 0.1~0.5초 넘칠 수 있다 —
  그 컷만 tempo 가 올라간다(로그에 남는다).
- 회귀표: `speech-rate.py` 에 `tc:Lindsay`·`tc:Leehyun`·`tc:Yuri` 행을 4편 실측으로 채운다(키는 1.0 띠 →
  `key_speed` 가 1.3 을 그대로 두므로 키 1.3).

## Alternatives

- **Gemini 유지 + 페르소나 강화** — 음역이 지시로 안 움직인다(ADR-0129 실측). 기각.
- **ElevenLabs v3** — 사용자 「안 할 거야」. 도구(`scripts/try-eleven.py`)만 남긴다.
- **Typecast 원테이크** — 아이 짧은 줄에서 STT 오청으로 4회 실패. 실험용(`mode: onetake`)으로만 남긴다.

## 🔁 후기 — 같은 날 저녁, «아이만» 되살렸다 (2026-09-13 · 이 ADR 의 status 는 rejected 그대로)

기각된 것은 «셋 다 Typecast · 줄단위 · tempo 1.3»이다. 아이 음색 문제(Gemini 에 아이가 없다)는 남아 있어서 사용자가
Typecast 아이 4후보(Azzi·Hayul·Chaelin·Millie)를 직접 골라 주었고 **Hayul** 로 확정했다. 방식은 승인된 표본 그대로
원테이크 1.15 에 두 가지를 더했다 — ①자막 조각이 아니라 **문장**을 넘긴다 ②감정은 smart 가 아니라 **프리셋 sad ×0.6**
③줄 자리는 STT 가 아니라 **엔진 낱말 타임스탬프**(`/with-timestamps`). 근거·실측은 `docs/LESSONS.md` §2
「자막 조각을 TTS 에 넘기면」. 배선: `brand/acting-map.json engine.speakers.child` · `engine.typecast.preset` ·
`gen-voice-onetake.tc_sentences / synth_typecast_ts`. 엄마·아빠·선생님은 Gemini(pro) 그대로다.
