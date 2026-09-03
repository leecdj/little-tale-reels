#!/usr/bin/env bash
# 브랜드 워드마크 게이트 — 시각 마크는 **영문 `Little Tale`** 하나다 (ADR-0030)
#
# 왜 생겼나 (2026-08-18 사용자 발견):
#   카드뉴스는 좌상단 알약에 `Little Tale · 동화를 만드는 아이`(영문)를 쓰는데
#   릴스 커버는 `리틀테일`(한글)이었다. **한 계정 안에서 마크가 둘이었다** —
#   피드에 섞여 보이면 다른 계정처럼 읽힌다.
#
# 🔴 문서에만 적으면 다음 템플릿 수정 때 또 갈라진다. `ship-check.sh` 머리말과 같은 이치다:
#    «지시로 「확인하라」를 적어두면 안 본다 — 기계가 봐야 한다.»
#
# 🔴 왜 grep 인가 (단일 상수 파일을 안 만든 이유):
#    `reel-frame.html` 은 `_sb.json` 을 fetch 하는 정적 파일이라 상수를 주입하려면 층을
#    새로 만들어야 하고, 그 층이 또 하나의 «고정 이름»이 된다(CLAUDE.md 커밋 위생 4).
#    검사 범위가 `brand/templates/` 하나로 딱 떨어지므로 grep 이 정확히 같은 일을 한다.
#
# 🔴 이 검사가 **안 보는 것** — 일부러 뺐다:
#    · 해시태그 `#리틀테일` (`output/*/reach.json`) — 한글 유지가 맞다. 영문은 한국어
#      검색량이 없어 라벨 기능이 죽는다.
#    · CTA 약속 문구 `매일 밤 한 장, 리틀테일.` (`brand/voice.md`) — 한국어 문장 안이라
#      별도 판단이 필요하다. 아직 미정.
#    둘 다 `brand/templates/` 밖이라 경로만으로 갈린다.
#
# 사용법: ./scripts/check-brand.sh
# 종료 코드: 0 = 통과 · 1 = 실패
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; cd "$ROOT"

WORDMARK="Little Tale"
DIR="brand/templates"
FAIL=0

echo "══ 브랜드 워드마크 점검 — $DIR"

# ── ① 시각 마크 자리에 한글이 있으면 실패 ─────────────────────────────────
# `_versions/` 는 판본 백업이라 뺀다 — 지나간 판본을 고칠 이유가 없고, 고치면 백업이 아니게 된다.
if HITS="$(grep -rn --exclude-dir=_versions '리틀테일' "$DIR" 2>/dev/null)"; then
  echo "   ❌ 시각 마크에 한글 「리틀테일」이 있습니다 — 영문 «$WORDMARK» 이어야 해요 (ADR-0030):"
  printf '%s\n' "$HITS" | sed 's/^/      /'
  FAIL=1
else
  echo "   ✓ 한글 마크 없음"
fi

# ── ② 릴스 커버에 영문 마크가 실제로 있나 ─────────────────────────────────
# 🔴 ① 만으로는 부족하다 — 누가 그 줄을 «지워»도 ① 은 통과한다. 마크가 사라진 커버는
#    브랜드가 없는 커버다. 그래서 있어야 할 것이 있는지도 본다.
COVER="$DIR/reel-frame.html"
if [ ! -f "$COVER" ]; then
  echo "   ❌ $COVER 가 없습니다"; FAIL=1
elif grep -q "class=\"b\">$WORDMARK<" "$COVER"; then
  echo "   ✓ 릴스 커버 마크 = $WORDMARK"
else
  echo "   ❌ 릴스 커버에 «$WORDMARK» 마크가 없습니다 — $COVER 의 <div class=\"b\">"
  FAIL=1
fi

# ── ③ 검토용 보드도 같은 마크여야 한다 ────────────────────────────────────
# 커버 렌더(reel-frame)와 검토 보드(storyboard)가 갈리면 «보고 승인한 것»과
# «나가는 것»이 달라진다. 2026-08-18 에 실제로 갈려 있었다.
# 🔴 2026-09-03 — 이 검사가 «낡아서» 통과 못 하는 자리가 생겼다.
#   ADR-0228 이 보드를 「커버를 **실물 경로**로 그린다」로 바꿨다. 그래서 보드는
#   더 이상 마크를 제 손으로 안 찍고 `<img src=cover>` 로 실물을 띄운다 —
#   보드 HTML 에 문자열이 없는 게 **정상**이고, grep 은 영원히 실패한다.
#   검사의 뜻(「보고 승인한 것 = 나가는 것」)은 그때 **더 강해졌다**: 예전엔
#   보드가 마크를 따로 찍어서 실물과 갈릴 수 있었고, 지금은 실물 그 자체다.
#   → 보드가 실물을 그리면 §②(커버 검사)가 이미 그 자리를 본 것이므로 여기서 통과시킨다.
#     제 손으로 찍는 옛 보드는 예전대로 문자열을 요구한다.
BOARD="$DIR/storyboard.html"
if [ -f "$BOARD" ]; then
  if grep -q "class=\"b\">$WORDMARK<" "$BOARD"; then
    echo "   ✓ 검토 보드 마크 = $WORDMARK"
  elif grep -q 'covfree' "$BOARD" && grep -q '<img src="\${cSrc}"' "$BOARD"; then
    echo "   ✓ 검토 보드가 커버를 «실물»로 그린다 — 마크는 §② 에서 봤다 (ADR-0228)"
  else
    echo "   ❌ 검토 보드가 커버와 다른 마크입니다 — $BOARD 의 <div class=\"b\">"
    FAIL=1
  fi
fi

echo
if [ "$FAIL" = 0 ]; then echo "✅ 워드마크 통과"; else echo "❌ 워드마크 실패 — 위를 고치세요"; fi
exit "$FAIL"
