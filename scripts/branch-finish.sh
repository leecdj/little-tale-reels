#!/usr/bin/env bash
# 🔴 브랜치를 끝낸다 — **「끝」의 정의가 여기다.**
#
# 왜 생겼나 (2026-08-25 실측):
# 「끝났다」가 **로컬 커밋**으로 정의돼 있었다. 그래서:
#   · 두 브랜치 **36커밋**이 로컬에만 있었고 (`feat/url-reverse-continue` 25 ·
#     `feat/reel-research-landing` 11 — 후자는 원격에 브랜치조차 없었다)
#   · 열린 PR 이 **0개**, 마지막 머지가 8/23 인데 그 뒤 이틀치가 통째로 로컬
#   · 그래서 **다른 세션이 알 방법이 없었다.** 안 밀린 것은 fetch 해도 안 보인다.
#   · 결과: 같은 결정을 두 번 하고 ADR 번호가 넷 겹쳤다.
#
# 🔴 사용자 질문이 정확했다: «내가 업데이트한 걸 다른 세션에서 모르는 것인가»
#    → 그렇다. 밀지 않으면 모른다. 그래서 «끝 = push + PR» 로 정의를 옮긴다.
#
# 쓰는 법:
#   ./scripts/branch-finish.sh                        # push + PR (제목은 마지막 커밋)
#   ./scripts/branch-finish.sh --title "제목" --body-file b.md
#   ./scripts/branch-finish.sh --draft                # 아직 이르면 draft 로
#   ./scripts/branch-finish.sh --push-only            # PR 은 나중에
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

TITLE=""; BODY_FILE=""; DRAFT=""; PUSH_ONLY=0
while [ $# -gt 0 ]; do
  case "$1" in
    --title) TITLE="${2:-}"; shift 2 ;;
    --body-file) BODY_FILE="${2:-}"; shift 2 ;;
    --draft) DRAFT="--draft"; shift ;;
    --push-only) PUSH_ONLY=1; shift ;;
    *) echo "❌ 모르는 인자: $1"; exit 1 ;;
  esac
done

BR="$(git rev-parse --abbrev-ref HEAD)"
if [ "$BR" = "main" ] || [ "$BR" = "HEAD" ]; then
  echo "❌ 지금 브랜치가 $BR 입니다 — main 에 직접 올리지 않습니다"; exit 1
fi

# ── ① 안 커밋된 것부터 ──────────────────────────────────────────────
if [ -n "$(git status --porcelain)" ]; then
  echo "🔺 커밋 안 된 변경이 있습니다:"
  git status --short | head -12
  echo "   🔴 이대로 밀면 **이 변경은 안 올라갑니다.** 커밋하고 다시 부르세요."
  echo "      (자기가 만진 파일만 add 합니다 — CLAUDE.md §커밋 위생 1)"
  exit 1
fi

echo "▶ origin 을 당깁니다"
git fetch origin --prune

# ── ② base 가 낡았나 ────────────────────────────────────────────────
BEHIND="$(git rev-list --count HEAD..origin/main)"
if [ "$BEHIND" -gt 0 ]; then
  echo "🔺 origin/main 이 $BEHIND 커밋 앞서 있습니다 — PR 은 열리지만 그만큼 낡은 자리에서 갈라졌습니다."
  echo "   (하루 안에 닫으면 이 숫자가 안 커집니다 — CLAUDE.md §커밋 위생 6)"
fi

# ── ③ 게시물이 걸린 브랜치면 ship-check 를 요구한다 ─────────────────
# 🔴 대본을 만졌는데 ship-check 를 안 돌린 채 PR 을 여는 것이 «낡은 산출물» 사고의 입구다.
CHANGED="$(git diff --name-only origin/main...HEAD || true)"
if echo "$CHANGED" | grep -q '^output/drafts/.*/storyboard\.json$'; then
  for d in $(echo "$CHANGED" | sed -n 's#^\(output/drafts/[^/]*\)/.*#\1#p' | sort -u); do
    [ -f "$d/storyboard.json" ] || continue
    echo "▶ ship-check: $d"
    if ! ./scripts/ship-check.sh "$d" >/tmp/lt-ship-$$.log 2>&1; then
      echo "❌ ship-check 실패 — $d"
      grep -E "❌" /tmp/lt-ship-$$.log | head -8
      echo "   전체 로그: /tmp/lt-ship-$$.log"
      exit 1
    fi
    echo "   ✅ 통과"
  done
fi

# ── ④ 민다 ─────────────────────────────────────────────────────────
echo "▶ push"
git push -u origin "$BR"
AHEAD_REMOTE="$(git rev-list --count "origin/$BR..HEAD" 2>/dev/null || echo 0)"
if [ "$AHEAD_REMOTE" != "0" ]; then
  echo "❌ push 후에도 안 밀린 커밋이 $AHEAD_REMOTE 개입니다"; exit 1
fi
echo "   ✅ origin/$BR 에 도달 확인"

if [ "$PUSH_ONLY" = "1" ]; then
  echo "🔺 --push-only — PR 은 안 열었습니다. **아직 «끝»이 아닙니다.**"
  exit 0
fi

# ── ⑤ PR ───────────────────────────────────────────────────────────
EXIST="$(gh pr list --head "$BR" --state open --json number --jq '.[0].number' 2>/dev/null || true)"
if [ -n "$EXIST" ]; then
  echo "✅ 이미 열린 PR #$EXIST — 커밋만 추가됐습니다"
  gh pr view "$EXIST" --json url --jq .url
  exit 0
fi

[ -n "$TITLE" ] || TITLE="$(git log -1 --pretty=%s)"
if [ -n "$BODY_FILE" ]; then
  gh pr create --base main --head "$BR" --title "$TITLE" --body-file "$BODY_FILE" $DRAFT
else
  gh pr create --base main --head "$BR" --title "$TITLE" \
    --body "$(git log origin/main..HEAD --pretty='- %s')

🤖 Generated with [Claude Code](https://claude.com/claude-code)" $DRAFT
fi
echo
echo "✅ 끝났습니다 — push + PR 까지가 «끝»입니다 (사람이 머지합니다)"
