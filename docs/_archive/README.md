# 보관 문서 (2026-09-07 · ADR-0348 시스템 다이어트 A 단계)

등뼈(원장 → 주제 → 구성 → 대본 → 심판 → 승인 → 제작 → 발행 → 원장)가 **읽지 않는** 문서다. 지운 게 아니다 —
스킬·직원·CLAUDE.md 가 더는 가리키지 않으므로 여기 있다. 되살리려면 `git mv docs/_archive/<이름> docs/` 뒤에 가리키는 줄을 되돌린다.

| 문서 | 트랙/이유 |
|---|---|
| `EN-VOICE.md` | 영문 트랙 보관 (산출 0편) |
| `REEL-SITCOM.md` | 시트콤 트랙 보관 (ADR-0342 · 세계관 `docs/SERIES-BIBLE.md` 는 남는다) |
| `BRIEF.md` · `BRIEF-REFS.md` · `BRIEF-TOPICS.md` | 브리프 트랙 보관 |
| `RECIPES.md` · `DESIGN-STANDARD.md` | 카드뉴스 트랙 보관 (ADR-0152) — 감사 명령(`.claude/commands/audit/*`)이 아직 이름을 부르지만 감사는 손으로만 돈다 |
| `BLUEPRINT.md` · `NEXT.md` · `SEASON-1.md` · `REEL-DIAGNOSIS.md` | 옛 계획·진단 — 등뼈의 어느 스킬·직원도 안 읽는다(참조 0) |
| `PITCH-EN.md` · `PRODUCT-BRIEF.md` · `PRODUCT-BRIEF-1P.md` | 제품 소개 원고 — 마케팅 파이프라인이 안 읽는다(제품 원본은 `../wonder-words-ai/docs/PRODUCT.md`) |
| `MOTION-KIT.md` · `REEL-ACTING.md` | 옛 릴스 규격 — REEL-GRAMMAR·REEL-EMOTION 이 갈음(참조 0) |

| `CARDNEWS-STYLES.md` | 옛 카드뉴스 «스타일 2개» 색인 — 지금 도는 것은 세 시리즈이고 정본은 make-cardnews 스킬이다 — 지금은 `.claude/skills/make-cardnews/SKILL.md` (2026-10-06 · ADR-0634) |
| `rule-triage.md` | 규칙 세 단의 2026-10-02 스냅샷 — 정본은 SOFT_RULES 한 곳이고 ADR-0616 이 「낡았다」고 적었다 — 지금은 `scripts/check-storyboard.py` (2026-10-06 · ADR-0634) |
