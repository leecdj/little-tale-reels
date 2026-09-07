# 보류 — 2026-09-07 (시스템 · 미제작 · 되감기 판 작가 초고)

**사유: 대본 단계라 아직 못 굽는다 — 결함이 아니라 «자리»다.**

- [ADR-0177](../../../docs/decisions/0177-episodes-merge-automatically-and-ship-check-is-hard.md) —
  편 폴더가 걸린 브랜치는 `ship-check` 가 **하드**다. 대본만 있는 편은 `frames/`·`voice/`·`scenes/`
  가 없어 main 에 못 간다. 편은 **다 굽고 나서** main 에 도착한다.
- 이 세션(원격 컨테이너)엔 API 키·Higgsfield CLI 가 없어 그림·클립·음성을 못 굽는다.
- 회사 v2([ADR-0347](../../../docs/decisions/0347-company-v2-web-office-characters-and-autonomous-meetings.md) D5)가
  **main 을 먼저** 요구해서, 편을 보류로 옮기고 하네스만 보냈다. 삭제가 아니다 — 대본·심판·촬영 목록은 전부 그대로다.

## 상태 (무엇이 돼 있나)

🔴 **2026-09-07 되감기 판으로 다시 썼다** — 주간 편성회의 결정 A(안 1 대칭판 · 화자 parent · 아이 인용 두 번 · 엄마 대사 한 줄 · 조건 다섯).
`storyboard.json` 11컷 · 37.1초 · `manuscript.md`(작가 자가 심판) · `teacher-voice.md`(선생님 줄 판정). 옛 판은 `_storyboard.pre-rewind.json` · `_pre-rewind/`.
- 계약: `check-storyboard` 는 S38(클립 계획 전)만 · 연기 지시 18줄 ✓ (부모 페르소나 38자로 줄인 뒤).
- ✅ 심판 둘 통과 — `referee.md`(①~⑥ 통과 · 이동성 3/11 소견 · ④ 낙차는 장면 컷5·7 이 든다) · `follow-reason.md`(F1·F2·F3 통과 · 소견 「"왜 안 된대?"」가 화면에 없다).
- ✅ 촬영 감독 — `shotlist.md` · 다가가는 컷 둘(컷1 zoom-in · 컷6 dolly-in) · light 셋 · 컷4 `still` 후보(안 켬 · 제작 계획 칸). K84·K85 초록.
- 🔴 **게이트 ①-A 상정 (2026-09-07)** — 승인 페이지 https://claude.ai/code/artifact/82a19c0f-a776-40e9-ae8e-f065d1eafb24 ·
  교정 책상 https://claude.ai/code/artifact/a7586968-6aae-427a-85f8-75817b5eebe4
  선택 셋: 대본(승인/워딩/보류) · 「"왜 안 된대?"」를 화면에 세울까(심판 소견) · 컷4 정지 그림(0cr).
- 남은 순서: 사용자 선택 → (필요하면 작가 한 줄) → 스크립터(연속성 · 컷6 dolly-in 과 들고남 잠금) → 촬영 계획서 → 맥 굽기.

## 재개 조건

심판·촬영 감독·스크립터를 거쳐 게이트 ①-A 를 통과한 뒤, 맥에서 굽는다(짝 편 「그말이안나와」의 촬영 계획서 순서 그대로).

## 재개

```
git mv output/held/2026-09-16-안된다고했어 output/drafts/2026-09-16-안된다고했어
```
