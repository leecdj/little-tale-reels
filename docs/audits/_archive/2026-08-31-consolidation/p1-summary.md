# P1 종합 — 전수 감사 결과와 P2 실행안 (승인 게이트)

- 2026-09-01 · 브랜치 `feat/system-consolidation` · 상세는 이 폴더의 클러스터 리포트 7편
- 커버리지: **docs 44/44 + CLAUDE.md + ADR 104/104 + 검사기 24/24 + CSS 계약 전수** — 누락 0

## 한눈에

| 클러스터 | 발견 | 🔴 | 리포트 |
|---|---:|---:|---|
| 릴스 문서 11종 | 32 | 12 | p1-reel.md |
| 캡션·훅·내용 9종 | 21 | 8 | p1-caption.md |
| 디자인·브랜드 6종 + CSS | 22 | 6 | p1-design.md |
| 프로세스 12종 + CLAUDE.md | 29 | 6 | p1-process.md |
| 지식·판정 8종 | 27 | 9 | p1-knowledge.md |
| ADR 104편 생사 | 갈음 무표기 5 + 부분 8 + 사문화 1 | — | p1-adr.md |
| 게이트 24종 | 계약쌍 24(빚 1) · 주인 없는 규칙 7 | 1 | p1-gates.md |
| 기계 스캔 | 체인 25 · frontmatter 없음 11 · 링크 27 · 만료 오타 1 | — | p1-mechanical.md |

**합계 발견 ~140건 · 🔴 42건.**

## 병인은 다섯 (개별 증상이 아니라 이것을 고친다)

1. **8월 말 결정(ADR-0114~0145)이 문서에 안 내려왔다.** 릴스 정본 3종(GRAMMAR·
   SCRIPT·CTA-VARIANTS)이 8/27 이전에 멈췄고 — 지금 문서대로 쓰면 **기계가 반려**한다
   (자막 2종·길이 38/50·coverSec·rpeek). F3-GOLDEN 도 ADR-0119 에 뒤집힌 예고 컷을
   가르친다.
2. **폐지 4건이 미전파.** 첫 댓글 폐지(0087)·승인 버튼 폐지(0029)·해시태그 자리(0031)·
   크롤링 허용(0045)을 옛 문서 2~4곳이 반대로 가르치고, 그중엔 기계 게이트와 정반대인
   곳(ACCOUNTS 해시태그)도 있다. **CLAUDE.md 커널 자체도 2건 낡았다**
   («우리 답은 첫 댓글» ↔ 0087 · «주제 순위 = rank-questions» ↔ 0114).
3. **문구·숫자 사본 병.** CTA soft·promise·자막 폭·장수 같은 값이 산문에 복제돼
   세 번째로 낡은 곳까지 있다. 처방 = 사본 삭제, 기계 상수(`SOFT_HISTORY` 등) 포인터로.
4. **갈음 표기 부재.** 통째 갈음 무표기 5편(0010·0037·0058·0076·0080읽는화면) ·
   조항 갈음 무표기 8편 · 사문화 1편(0023) · frontmatter 없음 11 · 체인 표기 불일치 25 ·
   파일명 번호 충돌 2쌍(0038·0080) · `adr:` 오기 4건.
5. **주인 없는 규칙 7건 + 규정 공백.** R11-13(제목 띠)은 값 분쟁(399↔481)의 당사자인데
   문서 주인이 없다. 토론형 «우리 답»은 0087 이후 착지 자리가 규정 공백이다.

## P2 실행안 — 승인 후 착수 (패키지별 가부 판정 가능)

| 패키지 | 내용 | 위험 |
|---|---|---|
| **A 기계 정규화** | ADR frontmatter 전수 정규화(체인 25·누락 11·오기 4·무표기 갈음 5+8+1 표기·충돌 2쌍 개번) + 깨진 링크 27 + EXTERNAL-FACTS 표 수리·만료 오타 + 체인 검사를 check-harness 에 편입 | 낮음 (표기만) |
| **B 폐지 전파** | 0087·0029·0031·0045 구판 서술 일괄 교체(문서 ~10곳) + CLAUDE.md 커널 2건 정정 | 낮음 |
| **C 릴스 정본 재작성** | GRAMMAR 개정(자막·길이·연구·효과음) · SCRIPT 필드 사전 갱신 · REEL.md 축소 통합 · **PSYCHOLOGY 폐기**(리다이렉트) · CTA-VARIANTS 죽은 절 삭제 · ACTING 원테이크 절 · MOTION-KIT/VIDEO 갱신 · SITCOM 보류 표기 | 중 (정본 수술) |
| **D 지식·프로세스** | FUNNEL·PRODUCT-BRIEF(+1P)·LESSONS·SCORECARD 산문 갱신 · NEXT·ACCOUNTS·COST·USER-TASKS 실물 정합 · **SYSTEM-MAP·SETUP-ROADMAP·CALENDAR 아카이브** · BRAND §3·4 → DESIGN-STANDARD 흡수 · CTA-VARIANTS 동결 표기 · confirm.sh 유령 처리(안내 3곳 정정) | 중 |
| **E 게이트 빚** | check-poster `_archive/` 보관 · 짝 시험 추가(cardnews-reel G1~G6 · comment B5·B7 · storyboard 8규칙) · harness C3~C6 라벨 · SPECS 에 MIN_SLOT·DEAD 등재 | 낮음 |

## 사용자 결정 필요 (P2 가 아니라 판정 사항)

1. **TTL_BAND_BOTTOM 399↔481** — ⓐ 상수를 481 로 ⓑ 481 + 정수리 재조정 ⓒ CSS 를 16.1 로 환원
   (check-render.py:216-218 의 3길 · R11-13 주인 ADR 겸)
2. **토론형 «우리 답» 착지 자리** — 캡션 고백부 흡수 vs 게시 후 일반 댓글 vs 토론형 보류
3. **카드뉴스 중단을 ADR 로 명문화** — 0116 에 스쳐간 결정의 승격 여부
4. **ADR-0067 D2(promise=다음 편 예고)** — 구현할지 기각할지 (시리즈명 미결과 연동)
5. REEL-SITCOM 루프 권장 vs GRAMMAR 루프 보류 정렬 (경미 — P2 에서 보류 표기로 무마 가능)
6. Meta Ads vs 오가닉 (PRODUCT-BRIEF §13-A · 26일째 미결 — 이번 범위 밖으로 둘 수도)
