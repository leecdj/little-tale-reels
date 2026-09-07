# 보류 — 2026-09-07 (시스템 · 곁가지 트랙)

**사유: 대본 단계라 아직 못 굽는다 — 결함이 아니라 «자리»다.**

- [ADR-0177](../../../docs/decisions/0177-episodes-merge-automatically-and-ship-check-is-hard.md) —
  편 폴더가 걸린 브랜치는 `ship-check` 가 **하드**다. 대본만 있는 편은 `frames/`·`voice/`·`scenes/`
  가 없어 main 에 못 간다. 편은 **다 굽고 나서** main 에 도착한다.
- 이 세션(원격 컨테이너)엔 API 키·Higgsfield CLI 가 없어 그림·클립·음성을 못 굽는다.
- 회사 v2([ADR-0347](../../../docs/decisions/0347-company-v2-web-office-characters-and-autonomous-meetings.md) D5)가
  **main 을 먼저** 요구해서, 편을 보류로 옮기고 하네스만 보냈다. 삭제가 아니다 — 대본·심판·촬영 목록은 전부 그대로다.

## 상태 (무엇이 돼 있나)

「밀리는 못말려」 가족 시트콤(SC · 3d · 11컷). `storyboard.json` 은 계약을 통과했다.

🔴 **트랙 자체가 곁가지가 됐다** — [ADR-0342](../../../docs/decisions/0342-the-axis-returns-to-mind-reading.md).
성과 원장에서 SC 한 편이 도달 N · 팔로우 N 이었고, 사용자 판정은 「팔로우하고 싶은 욕구가 안 생긴다」였다.

## 재개 조건

ADR-0342 **D4** — ① SC 한 편의 도달이 상위 절반에 들거나 ② 팔로우 이유가 편 «안»에 서는 안이 나올 때.
그리고 사용자가 「시트콤 · 다음 화 · 밀리는 못말려」를 **명시**할 때만(`make-sitcom`).

## 재개

```
git mv output/held/2026-09-18-밀리네집1화 output/drafts/2026-09-18-밀리네집1화
```
