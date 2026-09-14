> 🔴 **회의 루틴은 폐지됐다 (2026-09-14 · CEO)** — 이 폴더는 **지우지 않는다.** 지난 회의록·보고서는
> 기록이고, `decisions/*.json` 은 **계속 결정의 원장**이다(`chosen` 이 채워지면 그 세션이 커밋한다).
> 달라진 것은 «누가 새 파일을 만드나» 하나다: 예약 루틴이 아니라 **사람이 부를 때만**이다.

# office/ — 웹 오피스가 읽는 것 (데이터 계약)

> 신설 2026-09-06 · [ADR-0347](../docs/decisions/0347-company-v2-web-office-characters-and-autonomous-meetings.md).
> 🔴 **진실은 git 이다.** 웹앱은 이 폴더를 읽어 «보이는 사본»을 만든다. 웹앱에서 CEO 가 내린 결정은
> `decisions/*.json` 의 `chosen` 으로 돌아와 커밋된다 — 그 뒤에야 세션이 읽는다.

| 경로 | 누가 쓰나 | 무엇 |
|---|---|---|
| `staff.json` | 사람 | 명부 — 이름·부서·역할·얼굴 묘사·한마디. `agent` 는 `.claude/agents/<id>.md` (직무의 정본) |
| `minutes/YYYY-MM-DD-<회의>.md` | 회의 루틴 | **회의록** — 안건 · 누가 무슨 말을 했나(직원 이름으로) · 토론(상반된 두 목소리) · 합의/미합의 |
| `reports/YYYY-MM-DD-<회의>.md` | 회의 루틴 | **CEO 보고서** — 한 장. 결론 → 근거 → 결정 요청 목록. 슬랙 DM 으로 같은 내용 요약 |
| `decisions/YYYY-MM-DD-<id>.json` | 회의 루틴 → CEO | **결정 요청** — `{id, asked_at, by, question, why, options:[{key,label,gain,lose}], recommended, chosen:null, decided_at:null}` |

## 결정의 왕복
```
회의 루틴 → decisions/*.json (chosen: null) → 웹 오피스 «결정함» → CEO 클릭 → chosen 채워 커밋
                                                                          ↓
                                              다음 세션이 chosen 을 읽고 실행 → ADR 로 승격(되돌리기 어려운 것)
```
🔴 `chosen: null` 인 결정이 있으면 관련 일은 **멈춘다** — 회의 루틴이 다음 주에 다시 올리되, 「지난주 미결」로 표시한다.

## 웹앱이 아직 없을 때
슬랙 DM 이 창이다. 보고서 링크(깃 파일)와 결정 요청 목록이 DM 으로 간다. CEO 는 채팅으로 답하고, 세션이 `chosen` 을 채운다.
