# P0 기준선 — feat/system-consolidation (base f128044) · 2026-08-31

## check-harness.py
  ✓ check-slides.py ↔ check-slides.test.sh  규칙 단언 27건 전부 검사기에 있다
  ✓ check-storyboard.py ↔ check-storyboard.test.sh  규칙 단언 116건 전부 검사기에 있다
  ✓ make-caption.py ↔ make-caption.test.sh  규칙 단언 1건 전부 검사기에 있다
  ✓ score-rules.py ↔ score-rules.test.sh  규칙 단언 2건 전부 검사기에 있다
  🔺 C5 scripts/check-cardnews-reel.py — 규칙 6개인데 **짝 시험이 아예 없다** (check-cardnews-reel.test.sh): G1, G2, G3, G4, G5, G6. 다른 .test.sh 에 같은 번호가 있어도 그건 이 검사기를 재는 게 아니다
  🔺 C5 scripts/check-poster.py — 규칙 6개인데 **짝 시험이 아예 없다** (check-poster.test.sh): P1, P2, P3, P4, P5, P6. 다른 .test.sh 에 같은 번호가 있어도 그건 이 검사기를 재는 게 아니다
  🔺 C5 scripts/check-comment.py — 규칙 4/19개를 **어느 .test.sh 도 안 잰다**: B2(:385), B3(:405), B5(:410), B7(:429)
  🔺 C5 scripts/check-harness.py — 규칙 4/6개를 **어느 .test.sh 도 안 잰다**: C3(:301), C4(:377), C5(:769), C6(:856)
  🔺 C5 scripts/check-storyboard.py — 규칙 8/68개를 **어느 .test.sh 도 안 잰다**: S26-b(:1552), S27(:2123), S32(:2018), S33(:1571), S49(:1469), S66(:1249), S69(:1810), S70(:1827)
  ✓ 대본 합성기 하나 — compose-reel-v2.sh
  ✓ scripts/recompose-reel.sh  체인 compose-reel-v2.sh → prepend-cover.sh
  ✓ .claude/skills/make-reel/SKILL.md  체인 compose-reel-v2.sh → prepend-cover.sh
  ✓ 합성 전용 필드 8개 전부 읽힌다 — bgmFrom, clipTail, coverSec, lineClip, push, sfx, shiftY, thumbBand

✅ 하네스 계약 통과

## score-rules.py
📋 규칙 원장 — 총 13/15줄 (기준일 2026-08-31)
   배선됨 12 · 미배선 0 · 측정중 1 · 판정완료 0 · 판정불가 2

✅ 원장 정합 — 만료·모순·유령 배선 없음
