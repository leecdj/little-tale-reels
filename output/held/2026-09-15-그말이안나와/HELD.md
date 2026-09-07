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
- `continuity.md` — 스크립터 판정은 **«막힘»**이었고, 2026-09-07 에 작가 레인에서 ①~⑥·⑧·⑩ 을 고쳐
  재검했다(§6 후속): `acting-direction --check` ✓ · `check-clip-prompts` ✓ · `check-scene-sync` ✓ ·
  `scene-prompt.py` 컷0~7 ✓ · `check-storyboard` 는 S38(클립 계획 전)만 남았다.
- 🔴 **게이트 ①-A 상정 (2026-09-07)** — 승인 페이지 https://claude.ai/code/artifact/6d9664ca-414d-4db8-a096-4d117eb0b3c8 ·
  교정 책상 https://claude.ai/code/artifact/644a2175-ac42-47fa-8641-8feb841e2a14
  사용자 선택: **대본 = 워딩 고칠 데 있음(직접 수정)** · **근거 컷 = 뺀다** → 옛 컷10 을 빼고 **11컷 · 30.99초 · 정리 카드 10.37초**로
  다시 잡았다(check-storyboard 는 S38 만 · 연기 지시 17줄 ✓). 책상에서 고친 칸은 세션이 읽어 `storyboard.json` 에 넣고 계약을 다시 잰다.
- **2차 상정 (2026-09-07 오후)** — 사용자가 책상에서 낸 초안을 폭 14·해요체·정리형 꼴에 맞춰 넣었다(컷2·3·7·9·10). 친구 이름 «토리»→«호두»(09-06 개명).
  승인 페이지를 같은 URL 에 2차로 올렸다 — 이제 «이대로 승인»만 남았다.
- ✅ **게이트 ①-A 승인 (2026-09-07 · 사용자 「승인할게」 + 페이지 «이대로 승인» 저장)**. 컷 3 `still: true`(정지 그림 · 0cr).
  촬영 계획서(컷별 그림·클립·음성·입·예상 화면 · 파이프라인 · 감독의 답)를 게시했다 — 링크는 아래 재개 절.
- 아직 남은 것: ~~흉상 카드 렌더(ADR-0343 D5 · 제작실)~~ **✅ 2026-09-07 세웠다**(`.frame.rc.bust` · 합성 `rows[].bg` · 게이트 `bust_frames`) · 어른 조각 잠금 판정식(검사기 레인) ·
  `check-cast`(그림을 구운 뒤).

## 재개

```
git mv output/held/2026-09-15-그말이안나와 output/drafts/2026-09-15-그말이안나와
```
그 뒤 촬영 계획서 순서 그대로(음성 → 자리 → 계획 → 그림 → 관문 → 클립 → 프레임 → 합성 → ship-check). ✅ 흉상 카드 «판 없는 갈래»(ADR-0343 D5)는 2026-09-07 에 섰다 — 렌더·합성·게이트가 다 받는다. 대본은 굽기 직전 상태다.
