# 보류 — 2026-09-07 (시스템 · 미제작 · 되감기 «이전» 판)

**사유: 대본 단계라 아직 못 굽는다 — 결함이 아니라 «자리»다.**

- [ADR-0177](../../../docs/decisions/0177-episodes-merge-automatically-and-ship-check-is-hard.md) —
  편 폴더가 걸린 브랜치는 `ship-check` 가 **하드**다. 대본만 있는 편은 `frames/`·`voice/`·`scenes/`
  가 없어 main 에 못 간다. 편은 **다 굽고 나서** main 에 도착한다.
- 이 세션(원격 컨테이너)엔 API 키·Higgsfield CLI 가 없어 그림·클립·음성을 못 굽는다.
- 회사 v2([ADR-0347](../../../docs/decisions/0347-company-v2-web-office-characters-and-autonomous-meetings.md) D5)가
  **main 을 먼저** 요구해서, 편을 보류로 옮기고 하네스만 보냈다. 삭제가 아니다 — 대본·심판·촬영 목록은 전부 그대로다.

## 상태 (무엇이 돼 있나)

친구 축 속마음 릴스(F1 · 9컷). `storyboard.json` · `referee.md` · `actscript.md` · `copydesk-spec.json`.

🔴 **되감기 포맷([ADR-0343](../../../docs/decisions/0343-rewind-format-and-the-teacher-voice.md)) 이전에 쓴 판이다** —
정지·0.5초 되감기·하단 흉상 카드(선생님 정리형)가 없다. 게이트 ①-A 에서 사용자가 이 편을 고른 기록도 없다.

## 재개 조건

되감기 판으로 **다시 짠다**(`2026-09-15-그말이안나와` 가 본이다). 그 전엔 꺼내지 않는다.

## 재개

```
git mv output/held/2026-09-17-먼저미안하다고 output/drafts/2026-09-17-먼저미안하다고
```
