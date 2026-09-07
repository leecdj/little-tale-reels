# 보류 — 2026-09-07 (시스템 · 미제작)

**사유: 대본 단계라 아직 못 굽는다 — 결함이 아니라 «자리»다.**

- [ADR-0177](../../../docs/decisions/0177-episodes-merge-automatically-and-ship-check-is-hard.md) —
  편 폴더가 걸린 브랜치는 `ship-check` 가 **하드**다. 대본만 있는 편은 `frames/`·`voice/`·`scenes/`
  가 없어 main 에 못 간다. 편은 **다 굽고 나서** main 에 도착한다.
- 이 세션(원격 컨테이너)엔 API 키·Higgsfield CLI 가 없어 그림·클립·음성을 못 굽는다.
- 회사 v2([ADR-0347](../../../docs/decisions/0347-company-v2-web-office-characters-and-autonomous-meetings.md) D5)가
  **main 을 먼저** 요구해서, 편을 보류로 옮기고 하네스만 보냈다. 삭제가 아니다 — 대본·심판·촬영 목록은 전부 그대로다.

## 상태 (무엇이 돼 있나)

되감기 포맷([ADR-0343](../../../docs/decisions/0343-rewind-format-and-the-teacher-voice.md))의 **첫 실물** 후보다. F1 · 12컷.

- `storyboard.json` — 컷0 엄마 대사 · 컷2 이름표 «"우리 딸은 소심해서 그래."» · 컷3 정지+자막 교체 · 컷8~11 선생님 정리형
- `manuscript.md` · `teacher-voice.md` · `referee.md`(6/6 통과) · `shotlist.md`(cam·light · 연출실)
- 🔴 `continuity.md` — 스크립터 판정 **«막힘»**. 굽기 전에 이걸 먼저 푼다:
  ① `cuts[].emotion` 이 한 컷도 없다(`a296c90` 판엔 아홉 컷 다 있었다 · `scene-prompt.py` 가 컷4에서 죽는다)
  ② 컷7 180도 — 토리의 손·밀리의 눈동자가 컷3·4 와 반대
  ③ 컷0·2 흰 접시의 주인이 갈린다  ④ 컷6 「네 아이」가 그림 프롬프트에 안 간다
  ⑤ 컷7 「빠지고」가 들고남 잠금과 싸운다(C2 낱말 목록 밖)  ⑥ `actscript.md`·`copydesk-spec.json` 이 옛 판

## 재개

```
git mv output/held/2026-09-15-그말이안나와 output/drafts/2026-09-15-그말이안나와
```
그 뒤 `continuity.md` ①~⑥ → `make-reel` Phase 2-5(심판 재판정) → 게이트 ①-A → Phase 3-7·3-8 → 그림·클립·음성.
