#!/usr/bin/env bash
# PR 을 «사람 없이» 머지해도 되는지 판정하고, 되면 자동 머지를 건다.
#
# 🔴 왜 이렇게 가르나 (2026-08-25 사용자 확정):
#   자동화가 맞는 쪽 — 그날 PR 5개가 머지됐고 충돌 해소·검증은 전부 기계가 할 수 있는
#   일이었다. 사람이 버튼을 누르려고 기다리는 동안 브랜치가 낡고, 낡으면 그 위에서
#   갈라진 사람이 같은 값을 다시 치른다(§커밋 위생 6).
#
#   🔴 자동화가 위험한 쪽 — **커버가 12KB 백지로 나갔는데 어떤 게이트도 못 잡았다.**
#      `f-cover` 는 R11-1(불투명)만 받아서 백지여도 통과시킨다. 그런데 커버는
#      「영상 첫 1초 + 피드 그리드 썸네일」이라 사람에게는 제일 크게 보인다.
#      사람이 **굽고 눈으로 봐서** 찾았다. 자동 머지였으면 그대로 나갔다.
#      그날 사고 셋이 전부 그 구역에서 났다.
#
#   👉 그래서 **화면에 나가는 것은 사람이 본다.** CLAUDE.md 자동화 경계가 이미 그은
#      선과 같다 — 「최종 승인·게시는 사람」.
#
# 자동 머지 조건 (하나라도 어긋나면 안 건다):
#   ① 바뀐 파일이 전부 «하네스 구역» — scripts/ · .claude/ · docs/ · *.test.sh
#   ② 산출물 구역을 하나도 안 건드림 — output/ · brand/ · data/
#   ③ 다른 열린 레인과 겹치는 파일이 없음 (lane.sh)
#   ④ 계약 검사 통과 (check-harness.py)
#   ⑤ PR 이 OPEN · mergeable
#
# 쓰는 법:
#   ./scripts/auto-merge.sh            # 이 브랜치의 PR 을 판정 (안 되면 이유를 말한다)
#   ./scripts/auto-merge.sh --all      # 열린 PR 전부 판정
#   ./scripts/auto-merge.sh --dry      # 판정만, 머지는 안 건다
set -uo pipefail
export LC_ALL="${LC_ALL:-en_US.UTF-8}" LANG="${LANG:-en_US.UTF-8}"
cd "$(git rev-parse --show-toplevel)" || exit 1

DRY=0; ALL=0
for a in "$@"; do
  case "$a" in --dry) DRY=1 ;; --all) ALL=1 ;; esac
done

# 🔴 구역은 **접두사로** 가른다. 애매하면 «사람»쪽이다 — 자동화는 확신할 때만 한다.
HARNESS_RE='^(scripts/|\.claude/|docs/|CLAUDE\.md$|\.gitignore$)'
HUMAN_RE='^(output/|brand/|data/)'

judge() { # judge <PR번호> — 통과면 0, 아니면 이유를 찍고 1
  local pr="$1" br files bad_h bad_l
  br="$(gh pr view "$pr" --json headRefName --jq .headRefName 2>/dev/null)"
  [ -n "$br" ] || { echo "  #$pr 🔴 브랜치를 못 읽었다"; return 1; }

  local state mergeable i
  state="$(gh pr view "$pr" --json state --jq .state 2>/dev/null)"
  [ "$state" = "OPEN" ] || { echo "  #$pr 🔺 $state — 자동 머지 대상 아님"; return 1; }

  # 🔴 `UNKNOWN` 은 «충돌»이 아니라 «아직 계산 중»이다 (2026-08-25 첫 실전에서 드러났다).
  #    GitHub 은 push 직후 병합 가능성을 비동기로 계산하고, 그동안 UNKNOWN 을 준다.
  #    첫 판은 그걸 «충돌»로 읽고 **멀쩡한 PR 셋을 다 물렸다.** 사람이 다시 부르니 통과했다 —
  #    즉 자동화가 «사람이 한 번 더 부르는 것»에 기대고 있었다. 그러면 자동이 아니다.
  #    👉 UNKNOWN 이면 짧게 다시 묻는다. 그래도 모르면 **모른다고 말하고 멈춘다**
  #       (모르는 걸 «문제 없음»으로 읽지 않는다 — 오늘 그 형태로 두 번 데였다).
  for i in 1 2 3 4 5; do
    mergeable="$(gh pr view "$pr" --json mergeable --jq .mergeable 2>/dev/null)"
    [ "$mergeable" != "UNKNOWN" ] && break
    sleep 3
  done
  case "$mergeable" in
    MERGEABLE) ;;
    UNKNOWN) echo "  #$pr 🔺 mergeable 을 15초 안에 못 읽었다 — GitHub 이 아직 계산 중입니다. 잠시 뒤 다시 부르세요"; return 1 ;;
    *) echo "  #$pr 🔴 mergeable=$mergeable — 충돌부터 푼다"; return 1 ;;
  esac

  files="$(gh pr diff "$pr" --name-only 2>/dev/null)"
  [ -n "$files" ] || { echo "  #$pr 🔴 바뀐 파일을 못 읽었다"; return 1; }

  # ② 산출물 구역을 건드리면 사람이 본다
  bad_h="$(printf '%s\n' "$files" | grep -E "$HUMAN_RE" | head -3)"
  if [ -n "$bad_h" ]; then
    echo "  #$pr 👤 **사람 승인** — 화면에 나가는 구역을 만진다:"
    printf '       %s\n' $bad_h
    echo "       (2026-08-25: 커버 12KB 백지를 어떤 게이트도 못 잡았다. 사람이 굽고 봐서 찾았다)"
    return 1
  fi
  # ① 하네스 구역 밖이면 판단 보류 — 애매하면 사람이다
  bad_h="$(printf '%s\n' "$files" | grep -vE "$HARNESS_RE" | head -3)"
  if [ -n "$bad_h" ]; then
    echo "  #$pr 👤 **사람 승인** — 하네스 구역 밖 파일이 있다(애매하면 사람이다):"
    printf '       %s\n' $bad_h
    return 1
  fi

  # ③ 다른 레인과 겹치면 먼저 이야기한다
  if [ -x scripts/lane.sh ]; then
    bad_l="$(printf '%s\n' "$files" | LANE_SELF="$br" xargs ./scripts/lane.sh check 2>&1 >/dev/null | head -2 || true)"
    if [ -n "$bad_l" ]; then
      echo "  #$pr 🔺 다른 레인과 겹친다 — 자동 머지 보류:"
      printf '       %s\n' "$bad_l"
      return 1
    fi
  fi

  # ④ 하네스 계약
  if [ -x scripts/check-harness.py ] || [ -f scripts/check-harness.py ]; then
    python3 scripts/check-harness.py >/dev/null 2>&1 \
      || { echo "  #$pr 🔴 check-harness.py 실패 — 계약부터 맞춘다"; return 1; }
  fi

  echo "  #$pr ✅ 자동 머지 가능 — 하네스 구역만 · 레인 겹침 0 · 계약 통과"
  return 0
}

merge_it() {
  local pr="$1"
  [ "$DRY" = "1" ] && { echo "     [dry] gh pr merge $pr --auto --merge"; return 0; }
  gh pr merge "$pr" --auto --merge 2>&1 | sed 's/^/     /'
  echo "     ⏳ 자동 머지 예약 — 게이트가 초록이 되는 즉시 들어갑니다"
}

if [ "$ALL" = "1" ]; then
  PRS="$(gh pr list --state open --json number --jq '.[].number' 2>/dev/null)"
else
  PRS="$(gh pr list --head "$(git rev-parse --abbrev-ref HEAD)" --state open \
         --json number --jq '.[].number' 2>/dev/null)"
fi
[ -n "$PRS" ] || { echo "판정할 열린 PR 이 없습니다"; exit 0; }

echo "▶ 자동 머지 판정"
for pr in $PRS; do judge "$pr" && merge_it "$pr"; done
