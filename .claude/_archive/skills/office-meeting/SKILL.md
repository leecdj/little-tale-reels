---
name: office-meeting
description: 리틀테일 제작국의 «회의»를 연다 — 주간 편성회의(기본) · 아침 스탠드업 · 월간 회고. CEO 가 없어도 직원들이 모여 원장을 읽고, 다음 주 주제 3안을 세우고, 심판 둘이 상반된 브리프로 토론하고, 회의록·CEO 보고서·결정 요청(JSON)을 office/ 에 남기고 슬랙 DM 으로 보고한다. 루틴(예약 세션)이 «office-meeting weekly» 로 부른다. 사람이 「회의 열어줘」「주간 미팅」「스탠드업」이라고 해도 이 스킬.
---

# office-meeting — CEO 없이 여는 회의

> [ADR-0347](../../../../docs/decisions/0347-company-v2-web-office-characters-and-autonomous-meetings.md) · 설계 [`docs/OFFICE.md`](../../../docs/OFFICE.md) · 데이터 계약 [`office/README.md`](../../../office/README.md).
> 🔴 **결정은 CEO 것이다.** 회의는 추천까지만 낸다. 🔴 **점수화 금지**(ADR-0114 · 표본 20편까지).
> 🔴 **토론은 연출된 것이다** — 심판 둘에 상반된 브리프를 준다. 자발적 잡담을 만들지 않는다.

## 인자
`weekly`(기본 · 주간 편성회의) · `standup`(아침) · `retro`(월간). 직원 이름은 `office/staff.json` 에서 읽는다 — 회의록은 **직원 이름**으로 쓴다(에이전트 id 가 아니라).

## 0. 준비 (모든 회의 공통)
```
git fetch origin && git switch -c office/YYYY-MM-DD-<회의> origin/main     # 🔴 ./scripts/branch-start.sh 가 있으면 그걸로
python3 scripts/rank-performance.py > /tmp/rank.txt
python3 scripts/recent-reels.py    > /tmp/recent.txt
python3 scripts/score-rules.py     > /tmp/rules.txt
ls office/decisions/ ; python3 - <<'PY'
import json,glob
for f in sorted(glob.glob("office/decisions/*.json")):
    d=json.load(open(f,encoding="utf-8"))
    if d.get("chosen") is None: print("🔴 미결:", d["id"], "—", d["question"])
PY
```
🔴 **미결 결정이 있으면 그 일은 멈춰 있다** — 이번 회의 보고서 맨 위에 「지난주 미결」로 다시 올린다.

## 1. weekly — 주간 편성회의 (월 09:00 KST)

| 순서 | 누가 (staff.json 이름) | 무엇 |
|---|---|---|
| ① 원장 | **조민혁**(performance-analyst) | `Agent(performance-analyst)` → 지난주 원장 변화 · 변수 하나 · 원장에 없는 편(캡처 요청) |
| ② 주제 | **강이서**(performance-planner) | `Agent(performance-planner)` → 원장이 지지하는 다음 주제 3안 + 버릴 것 1 + 판정 불가 |
| ③ 구성 | **백도윤**(reel-strategist) | 3안 중 **추천 1안**에 구성 3안(짧게 — 로그라인·훅 유형·되감기 자리) |
| ④ 🔴 토론 | **송미르**(reel-referee 브리프 「이 안이 부모에게 새로 아는 것 한 줄을 주나」) vs **임도경**(follow-reason-referee 브리프 「이 안이 부모에게 오늘 저녁 무엇을 주나」) | 같은 추천안을 **상반된 두 브리프**로 각각 판정. 둘 다 `Agent` 로 따로 돌린다 — 서로의 답을 보여주지 않는다 |
| ⑤ 촬영 | **류한결**(cinematographer) | 추천안에 «어디서 다가가고 어디서 세우나» 두 줄 |
| ⑥ 합의 | 오케스트레이터 | ④의 둘이 같은 결론이면 «합의», 다르면 **«미합의 — CEO 결정»**으로 올린다. 억지로 합치지 않는다 |

## 2. 산출 셋 (+ 슬랙)

**회의록** `office/minutes/YYYY-MM-DD-weekly.md`
```markdown
# 주간 편성회의 — YYYY-MM-DD
참석: 조민혁 · 강이서 · 백도윤 · 배우람 · 임도경 · 류한결   (CEO 부재)
## 지난주 미결
## ① 원장 (조민혁)  …직원 이름으로, 그 직원의 산출을 요약이 아니라 «발언»으로
## ② 주제 3안 (강이서)
## ③ 구성 (백도윤)
## ④ 토론 — 배우람 vs 임도경   ← 두 목소리를 나란히. 인용으로
## ⑤ 촬영 (류한결)
## ⑥ 합의 / 미합의
```
**CEO 보고서** `office/reports/YYYY-MM-DD-weekly.md` — **한 장**. 결론 3줄 → 근거(원장 수치) → 🔴 **결정 요청 목록**(아래 JSON 과 같은 id) → 이번 주 직원들이 CEO 없이 진행할 것.
**결정 요청** `office/decisions/YYYY-MM-DD-<id>.json` — 계약은 `office/README.md`. 🔴 `recommended` 는 적되 `chosen` 은 **null** 로 둔다. 결정이 필요 없는 회의면 파일을 안 만든다 — 억지로 결정거리를 만들지 않는다.

**슬랙 DM** — 채널 `U0BQMSX5Y3V`(CEO 본인 DM). 형식:
```
*🏢 YYYY-MM-DD (요일) 주간 편성회의 — CEO 보고*
*결론* … 3줄
*결정 요청 (N건)*
1. <question> — 추천: <recommended> · 근거 한 줄
*이번 주 진행* … 2줄
회의록·보고서: office/minutes/… · office/reports/…  (브랜치 <이름>)
```
🔴 결정 요청이 0건이면 그 구간을 뺀다. 조용한 주는 짧게.

## 3. 끝 — 커밋 · 푸시 · PR
```
git add office/minutes/<파일> office/reports/<파일> office/decisions/<파일들>    # 🔴 파일 단위 · -A 금지
git commit -- <같은 경로들> -m "회의: YYYY-MM-DD weekly — 결정 요청 N건"
./scripts/branch-finish.sh --no-merge      # 🔴 회의 산출물은 사람이 볼 것이 남아 있다 — 머지는 CEO 결정 뒤
```
🔴 원격 세션엔 `gh` 가 없을 수 있다(2026-09-07 실측). 그러면 push 뒤 GitHub MCP `create_pull_request`(base `main`)로 PR 을 연다. 그것도 없으면 push 까지만 하고 보고서에 「PR 은 사람이 열어야 한다 — 브랜치 <이름>」을 적는다. 어느 길이든 **머지는 안 한다.**
🔴 CEO 가 채팅·웹에서 `chosen` 을 주면 **그 세션**이 JSON 을 채워 커밋하고, 되돌리기 어려운 결정은 ADR 로 승격한다.

## 4. standup · retro
- `standup` — ①만. 조민혁 혼자. `minutes/…-standup.md` 짧게 + DM 한 줄. 결정 요청은 «캡처 요청»뿐.
- `retro` — 조민혁 + 송미르(reel-referee) + `score-rules`. 규칙 승격·기각 후보를 결정 요청으로.

## 🔴 하지 않는 것
- 대본을 쓰지 않는다(회의는 «무엇을»까지). 제작은 CEO 가 게이트 ⓪을 택1한 뒤 `make-reel`.
- 수치를 지어내지 않는다 — 원장에 없으면 «없음». `approx` 는 «어림»으로.
- 실존 인물·프로그램을 부르지 않는다. 직원은 캐릭터다.
