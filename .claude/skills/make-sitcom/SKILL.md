---
name: make-sitcom
description: 「밀리네 집」 가족 시트콤 릴스를 만들 때 반드시 사용. "시트콤 만들어줘", "밀리네 집", "다음 화", "n화 만들자", "가족 드라마 에피소드", "시리즈 다음 편" 등 시트콤 트랙 제작·재실행·부분수정 요청이면 이 스킬로. 쇼러너(로그라인 3안) → 작가(대본) → 개그 닥터·바이블 지킴이(심판) → 사람 승인 → 그림·클립·합성까지 조율한다. 🔴 속마음 릴스(make-reel)·브리프 카드뉴스(make-brief)와 다른 트랙이므로 혼동하지 말 것.
---

# make-sitcom — 「밀리네 집」 제작 오케스트레이터

시트콤은 **속마음 릴스의 코믹판이 아니다.** 인물이 고정이고 사건이 매번 다르며,
팔로우는 «새 정보»가 아니라 **«다음 편»**이 만든다.

## 먼저 읽는다 (순서대로)

1. 🔴 [`docs/SERIES-BIBLE.md`](../../../docs/SERIES-BIBLE.md) — **세계관의 유일한 권위.**
   캐릭터 want·fear·결함, 관계 조합표, 반복 장치 6종, 금지선. 🔴 **유행어를 만들지 않는다**(사용자 2026-09-06)
2. [`docs/REEL-SITCOM.md`](../../../docs/REEL-SITCOM.md) — 비트 시트(`S52`) · 개그 장치 · 대사 작법(`S55`)
3. [ADR-0336](../../../docs/decisions/0336-the-track-turns-into-a-family-sitcom-series.md) — 왜 이 트랙인가 · 무엇을 갈음했나
4. 🔴 [ADR-0337](../../../docs/decisions/0337-dialogue-driven-and-shot-wide.md) — **대사극 · 카메라**
5. [`docs/WRITERS-ROOM.md`](../../../docs/WRITERS-ROOM.md) — 작업 순서(펀치업 패스가 여기 있다)

## 🔴 대본을 쓰기 전에 — 뼈대 넷 (ADR-0337)

1. **대사극이다.** 인물이 **서로에게** 말한다 — 속마음 내레이션으로 굴리지 않는다.
2. **대사 줄마다 `cuts[].voWho`**(`child` 밀리 · `sibling` 토리 · `parent` 엄마 · `dad` 아빠).
3. 🔴 **한 컷에 말하는 사람은 하나** — 둘이 말하면 **컷을 나눈다**(입은 컷당 하나뿐이다).
4. 🔴 **마지막 한 줄은 밀리가 하지 않는다** — 토리·엄마·아빠가 닫는다.

## 🔴 카메라 — 멀리서 찍는다 (계약 `S96` · [`REEL-SITCOM.md`](../../../docs/REEL-SITCOM.md) §7)

줌 금지 · 첫 컷은 **마스터(wide)** · 클로즈업은 장면 컷의 **1/3 이내** · 와이드 **최소 2컷** ·
🔴 세로에서 «멀리»는 폭이 아니라 **깊이**(전경/후경)다.
`cuts[].shot` 을 **모든 장면 컷에** 적는다.

계약 `S95`·`S96` 이 위 둘을 기계로 본다. 어기면 렌더까지 못 간다.

## 파이프라인 — 사람 승인 게이트 3개

```
로그라인 3안 (sitcom-showrunner)        → 👤 게이트 ⓪ 택1
storyboard.json (sitcom-writer)
   → 계약 (check-storyboard.py)
   → 심판 둘 (gag-doctor · bible-keeper) ← 여기까지 비용 0원
   → 👤 게이트 ①-A 대본 승인 (Artifact)
   → 스토리보드 PNG                      → 👤 게이트 ①-B
   → 장면·클립·합성 (reel-designer)
   → 👤 게이트 ② 영상 승인
   → CapCut 음원 → 버퍼 적재(= 발행 승인)
```

## Phase 0 — 컨텍스트

- `python3 scripts/rank-performance.py` — 실측(트랙을 가로질러 본다)
- `python3 scripts/recent-reels.py` — 최근 3편. 🔴 **직전 편의 «닫는 꼴»과 러닝 개그를 확인**한다
- 시즌 아크 어디쯤인지 확인 (바이블 §9)

## Phase 1 — 쇼러너 (게이트 ⓪)

```
Agent(subagent_type="sitcom-showrunner", model="opus")  →  concepts.md
```
- 로그라인 **3안**을 그대로 사용자에게 보여주고 택1을 받는다. 추천만 밀지 않는다.
- 🔴 3안의 **방아쇠가 서로 달라야** 한다(엄마의 미안함 / 아빠의 허락 / 토리의 따라 하기 / 밖에서 온 것).

## Phase 2 — 작가

```
Agent(subagent_type="sitcom-writer", model="opus")  →  storyboard.json
python3 scripts/check-storyboard.py output/drafts/{슬러그}
```
- `meta.format: "SC"` · `speaker: "child"` · `series: "밀리네 집"` · `gag` · `running` · `closer`
- 컷마다 `beat` (setup→trigger→esc→turn→tag→button · `S52`)
- 길이 **45초 상한**(`S47`) · 자막 한 줄 **14자**(`S93`)
- 🔴 `meta.noResearch` 에 「SC 트랙은 연구를 안 쓴다 (ADR-0336 D1)」를 적는다 — 트랙 기본값이다

## Phase 2-5 — 심판 둘 (비용 0원 지점)

```
Agent(subagent_type="gag-doctor")    →  gag.md     ← 어디서 웃나
Agent(subagent_type="bible-keeper")  →  bible.md   ← 그 인물이 맞나
```
🔴 **둘을 같이 돌린다.** 재작은 `gag-doctor` 의 **G1·G3 동시 실패**(웃을 자리도 반전도 없다)
또는 `bible-keeper` 의 **B4·B5**(금지선·성장) 위반일 때만. 나머지는 소견으로 게이트에 올린다.

## 게이트 ①-A — 대본 승인

[`docs/APPROVAL-ARTIFACT.md`](../../../docs/APPROVAL-ARTIFACT.md) 표준. ②판단 재료에 반드시:

- **자막 전문**(순서대로) + 컷마다 **누가 소리 내나** 표시
- **웃음 지도**(gag.md 의 표) · **바이블 판정**(bible.md 종합)
- **비트 시트**(setup~button 이 어느 컷인지) · 쓰는 **러닝 개그** · **닫는 꼴**
- `python3 scripts/plan-clips.py {폴더} --predict` — 그림 + 클립 + 합계

🔴 **교정 책상을 같이 낸다**([ADR-0078](../../../docs/decisions/0078-script-final-cut-belongs-to-user.md)) —
대본의 최종 수정권은 사용자다.

## Phase 3~5 — 그림·클립·합성

기존 릴스 파이프라인 그대로다. `reel-designer` 가 맡고, 순서는 **음성 → fit-to-voice →
plan-clips → 그림 → 클립 → 합성**이다(make-reel 삽질방지 ⑪).
🔴 **대사 컷마다 립싱크가 붙는다** — 그 컷의 `voWho` 가 입 주인을 정한다. 내레이션 줄만 `INNER` 템플릿으로 입이 닫힌다.
🔴 **동생 토리는 참조 시트가 없다** — 만들기 전에는 `gen-scenes.sh` 가 멈춘다(캐스트 README).

## 🔴 시리즈로 굴리기 — 편이 아니라 시즌을 본다

| 무엇 | 어디 |
|---|---|
| 러닝 개그가 편을 가로질러 서는가 | `bible-keeper` B3 + 사람 |
| 닫는 꼴이 돌아가는가(폭로·반전·마감시한·침입) | 쇼러너가 직전 편을 보고 고른다 |
| 시즌 아크(미안함 → 시간 → 약속) | 바이블 §9 |
| 인물이 안 변했는가 | `bible-keeper` B1·B5 |

🔴 **파일럿 3편은 판정 대상이다**(ADR-0336 반증) — 완주·공유·팔로우를 속마음 편과 나란히 본다.
판정선은 1위 편의 절반이다. 그 아래면 트랙을 되돌린다.

## 에러 핸들링

- 바이블에 없는 인물이 필요하다 → **멈추고 사람에게** 묻는다(참조 시트가 선행 조건이다)
- `S95` 반려 → 대사 줄에 `voWho` 가 없거나, **한 컷에 화자가 둘**이다(컷을 나눈다)
- `S96` 반려 → 줌 지시가 있거나 클로즈업이 많다. **컷을 나눠서** 크기를 바꾼다
- `S52` 반려(비트가 없다/순서가 틀렸다) → 쇼러너의 비트 시트로 돌아간다. 대본에서 때우지 않는다
- 개그 닥터가 「웃을 자리 0」 → **그림으로 웃기려 하지 않는다.** 자막이 혼자 서야 한다
