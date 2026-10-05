# 원칙 (Principles) — 이 하네스가 지식을 다루는 방식

> **성격:** 라우터 + 이 레포의 적용 사례. **원칙 본문의 권위는 second brain canon에 있다.**
> **원칙은 canon(왜), 사용법(어떻게)은 [`WORKFLOW.md`](WORKFLOW.md), 콘텐츠 규칙은 [`../CLAUDE.md`](../CLAUDE.md) 절대룰.** 셋을 섞지 않는다.
>
> **2026-08-08 이관.** 2026-08-04에 `wonder-words-ai/docs/PRINCIPLES.md`를 손으로 이식했었다.
> 그 결과 같은 원칙이 두 레포에 복제됐고, **그 자체가 P2 위반**이었다.
> P0~P8 본문은 canon으로 올라갔고 여기 남은 것은 **위반 신호와 이 레포의 적용**이다.
> **원칙을 고칠 일이 있으면 canon에서 고친다. 여기 사본을 다시 만들지 않는다.**

경로: `~/dev/second-brain-knowledge/canon/` · 원격: <https://github.com/2ENTP/second-brain-knowledge>

---

## P0 — 정확성은 사람의 규율이 아니라 시스템 구조가 유지한다
→ `canon/ai-native-dev/principle-structure-over-discipline.md`
- **위반 신호:** 이 체계가 옳게 유지되려면 누군가 주기적으로 *기억해서* 해야 하는 수동 동작이 있는가?
- **이 레포의 적용:** "최근 3건과 다른 레시피" 규칙이 지켜지는 건 사람의 기억이 아니라 `SWIPE-FILE.md` 제작 로그를 읽기 때문이다. 로그를 안 읽고 "다르게 만들자"고만 하면 P0 위반이다.

## P1 — 진실이 이미 있는 곳(스크립트·산출물·로그)을 산문으로 복제하지 않는다
→ `canon/ai-native-dev/principle-no-prose-duplication.md`
- **위반 신호:** 스크립트를 읽으면 알 수 있는 사실을 문서가 다시 서술하고 있는가?
- **이 레포의 적용:** 에이전트·스킬 목록을 `CLAUDE.md`에 복제하지 않는다 — `.claude/agents/`, `.claude/skills/`가 진실이다(현행 준수).

## P2 — 하나의 사실·규칙·결정은 한 곳에서만 권위를 가진다
→ `canon/ai-native-dev/principle-single-authority.md`
- **위반 신호:** 한 주제에 대해 "이게 기준"이라 주장하는 문서가 둘 이상인가?
- **🔴 현재 알려진 위반 (2026-09-01 확인):** 카드뉴스 **비주얼 규격의 권위가 둘**이다 —
  `BRAND.md` §3·§4 가 `DESIGN-STANDARD.md` 와 같은 주제를 말하면서 네 곳에서 반대로 가르친다
  (장수 6장 기본 ↔ 8장 기본 · 훅 풀블리드 ↔ 2026-08-15 폐기 · mint 배경 틴트 ↔ 「초록 금지」로 토큰 폐기 ·
  페이지 번호 겹침 근거 ↔ 페이지 번호 자체가 폐기). **전부 BRAND 쪽이 낡았다.**
  처방은 BRAND 의 비주얼 절을 DESIGN-STANDARD 로 흡수하는 것이다(통폐합 감사 p1-design #3·#4·#9·#12).
- **✅ 해소된 위반 (2026-09-01):** ~~`REEL.md §6 음성 규격`이 같은 문서의 「나레이션 없음」과 부딪힌다~~
  → REEL.md 에 「음성 규격」 절은 더 이상 없고(§6 은 2026-08-16 비주얼 규격으로 갱신됨),
  [ADR-0006](decisions/_archive/0006-reel-no-narration-subtitles-only.md) §1 자체를
  [ADR-0033](decisions/_archive/0033-reel-speaker-axis-one-voice-per-episode.md) 이 갈음했다.
  🔴 **이 예시가 낡은 채 「현재」로 떠 있던 것 자체가 P4 위반이었다** — 위반 목록도 자기 지위를 밝혀야 한다.
- **✅ 해소된 위반:** 이 문서 자체가 P0~P7을 wonder-words-ai와 복제하고 있었다. 2026-08-08 canon 이관으로 해소.

## P3 — 항상 참조되는 맥락은 최소만 담고 안정적이다
→ `canon/ai-native-dev/principle-minimal-always-on-context.md`
- **위반 신호:** 늘 참조되는 문서에 자주 바뀌는 상태·이력이 섞여 있는가?
- **이 레포의 적용:** `CLAUDE.md`는 매 세션 로딩되는 커널이다. 여기에 변경이력 24행이 쌓이면 커널이 이력 저장소가 된다 → 2026-08-04 표를 동결하고 [`history/CHANGELOG-2026-08.md`](history/CHANGELOG-2026-08.md)로 이관했다.

## P4 — 모든 문서는 외부 맥락 없이 자신의 지위를 밝힌다
→ `canon/ai-native-dev/principle-self-declaring-status.md`
- **위반 신호:** 어떤 문서가 자신이 현행/이력·기준/참고인지 스스로 밝히지 않아, 밖에서 물어봐야 아는가?
- **이 레포의 적용:** 모든 문서 첫 줄에 `> 성격:` 한 줄. `안정 컨텍스트`(자주 안 바뀜) / `이력`(과거 기록) / `대기줄`(소진되면 비는 것)을 구분해 적는다.

## P5 — 결정은 불변으로 남고, 바뀌면 새 기록이 명시적으로 대체한다
→ `canon/ai-native-dev/principle-immutable-decisions.md`
- **위반 신호:** 지난 결정이 조용히 수정·삭제됐는가? 대체 관계가 기록되는가?
- **이 레포의 적용:** [`decisions/`](decisions/)가 결정의 유일한 권위. 한 번 쓴 ADR은 수정하지 않고, 새 ADR이 `superseded-by`로 대체한다.

## P6 — 모든 산출물은 생애가 끝날 때 운명(보존·은퇴·대체)이 정해진다
→ `canon/ai-native-dev/principle-artifact-fate.md`
- **위반 신호:** 다 쓴 산출물이 아무 표시 없이 "작업 중"인 채 방치돼 있는가?
- **이 레포의 적용:** `output/drafts/` → 승인 → `output/approved/` → 게시 → `output/posted.log`. 폐기된 스크립트는 삭제가 아니라 `scripts/_archive/`로 (예: `gen-illustration.sh`).

## P7 — 가치를 잃은 것은 유지하지 않고 제거한다
→ `canon/ai-native-dev/principle-remove-dead-weight.md`
- **위반 신호:** 현행 기준도 아니고 명시적 이력도 아닌데 그냥 남아 있는 것이 있는가?
- **이 레포의 적용:** 폐기된 접근은 지우지 말고 [`LESSONS.md`](LESSONS.md) **반증·기각 원장**으로 옮긴다. 지우면 6개월 뒤에 똑같은 걸 다시 제안한다.

---

## P8 — 대외 산출물은 되돌리기 비용이 코드와 다르다
→ `canon/content/content-irreversible-public-output.md` *(이 레포에서 신설해 canon으로 올라간 원칙)*

- **위반 신호:**
  - 사람 승인 없이 대외 노출되는 경로가 새로 생겼는가?
  - "빠르니까" 초안 검수를 건너뛰자는 제안이 나왔는가?
  - 감사가 발견한 P0를 **AI가 직접 고쳐서 그대로 나가는** 경로가 있는가? → [`.claude/audit/DOCTRINE.md §8`](../.claude/audit/DOCTRINE.md)이 이걸 금지한다.
- **적용 경계:** 이 원칙은 *노출되는 것*에만 적용된다. 내부 문서·스크립트·초안은 자유롭게 고쳐도 된다.

> **콘텐츠 자체의 규칙**(해요체·광고금지·CTA·복제금지)은 여기 없다 — `CLAUDE.md` 절대룰이 유일한 권위다(P2).

---

> 이 원칙을 *어떻게* 지키는지(문서 배치·작업 순서·강제 지점)는 [`WORKFLOW.md`](WORKFLOW.md), 감사에서의 강제는 [`.claude/audit/DOCTRINE.md`](../.claude/audit/DOCTRINE.md).
>
> **콘텐츠 제작 원칙**(훅·전환·대비·CTA·서사)은 `canon/content/` 에 16건 있다.
> 이 레포가 준 지식이 상당수다 — 원칙을 고칠 일이 있으면 거기서 고친다.
