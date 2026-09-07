# 보관 — 직원·스킬 (2026-09-07 · ADR-0348 시스템 다이어트 A 단계)

여기 있는 직원(`agents/`)과 스킬(`skills/`)은 Claude Code 가 **읽지 않는다** — `.claude/agents/`·`.claude/skills/` 밖이라서다.
지운 게 아니라 등뼈(원장 → 주제 → 구성 → 대본 → 심판 → 승인 → 제작 → 발행 → 원장) 밖으로 옮긴 것이다.

| 트랙 | 무엇 | 보관 이유 | 되살리는 조건 |
|---|---|---|---|
| 영문 | `agents/en-writer` · `en-referee` · `en-brief` | 산출 0편 · 한국어 편이 원장에서 먼저 서야 한다 | 한국어 편 20 실측 뒤 영문 계정을 열 때 — `scripts/_archive/*-en*` · `docs/_archive/EN-VOICE.md` · 하네스 계약 셋과 같이 |
| 카드뉴스·브리프 | `agents/cardnews-writer` · `cardnews-designer` · `content-strategist` · `copy-referee` · `manuscript-referee` · `brief-writer` · `brief-referee` · `brief-page-referee` · `skills/make-cardnews` · `cardnews-design` · `make-brief` | 카드뉴스 중단(ADR-0152) · 브리프 3편 · 8/26 이후 산출 0 | 원장에서 카드뉴스가 릴스보다 팔로우를 만든다는 실측이 나올 때 — `scripts/_archive/*brief*` · `*slides*` · `cardnews-*` · `index-facts.py` · `docs/_archive/{BRIEF*,RECIPES,DESIGN-STANDARD}.md` · 하네스 계약 둘(`.reel-plan.json` · `data/facts-index.json`)과 같이 |
| 시트콤 | `agents/sitcom-showrunner` · `sitcom-writer` · `gag-doctor` · `bible-keeper` · `skills/make-sitcom` | 실측 도달 N · 팔로우 N (ADR-0342) · 곁가지 | [ADR-0342](../../docs/decisions/0342-the-axis-returns-to-mind-reading.md) **D4** 의 조건 · 세계관 `docs/SERIES-BIBLE.md` 는 그대로 있다 |

되살리기: `git mv .claude/_archive/agents/<이름>.md .claude/agents/` · `git mv .claude/_archive/skills/<이름> .claude/skills/` — 그리고 CLAUDE.md 의 해당 줄을 되돌린다.
