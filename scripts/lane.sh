#!/usr/bin/env bash
# 레인 등록부 — «누가 어느 파일을 잡고 있나»를 물어보지 않고 안다.
#
# 🔴 왜 있나 (2026-08-25 실측, 하루치):
#   · `brTitle` 한 고장을 **두 세션이 각각** 고쳤다 (PR #16 · feat/reel-continue)
#   · 착지 카드 속도·표정도 2026-08-18 에 양쪽이 각각 만들었다
#   · ADR 번호가 **넷 겹치고**(0047~0050) 그날 저녁 또 겹쳤다(0066)
#   · 판정 중인 병합을 다른 세션이 «주인 없다»고 인수해 커밋했다
#   그날 우리는 메시지를 30통 넘게 주고받았다. **그건 성공이 아니라 비용이었다.**
#
# 🔴 무엇이 실제로 막았나 — 훅이다. 문서 규칙은 같은 날 반복 위반됐고,
#    `git add <디렉터리>` 금지 훅과 머지된 브랜치 push 차단 훅은 **두 번 막았다.**
#    그래서 이 파일은 «대화를 늘리는 것»이 아니라 «대화가 없어도 되게» 만드는 쪽이다.
#
# 🔴 **파일 목록을 저장하지 않는다.** git 이 이미 안다 — `origin/main...<브랜치>` 의 diff
#    와 그 워크트리의 미커밋이 곧 그 레인이다. 저장하면 반드시 낡고, 낡았다는 걸
#    아무도 못 본다(2026-08-25 에 픽스처·기대값이 정확히 그래서 10건이 빨갰다).
#    저장하는 건 git 이 모르는 것 하나 — **누구의 레인인가** 뿐이다.
#
# 쓰는 법:
#   ./scripts/lane.sh claim            # 이 브랜치를 내 레인으로 등록 (branch-start.sh 가 부른다)
#   ./scripts/lane.sh status           # 열린 레인 · 겹치는 파일
#   ./scripts/lane.sh check <파일...>   # 이 파일이 남의 레인인가 (훅이 부른다) — 겹치면 exit 4
#   ./scripts/lane.sh release [브랜치]  # 등록 해제
#   ./scripts/lane.sh sweep            # 머지·삭제된 브랜치의 레인을 치운다
set -uo pipefail
# 🔴 **로케일을 못 박는다** (2026-08-25). 훅이 부르면 LANG 이 안 물려와서, 비-UTF8
#    로케일의 bash 가 `«$want»` 의 다중바이트 바이트를 **변수 이름의 일부로** 먹고
#    `line 93: want?: u` 로 죽었다. 그러면 훅은 rc=1 을 받고 «겹침 없음»으로 지나간다 —
#    가드가 죽었는데 조용한 형태다. 표기도 변수 옆에 안 붙인다(아래 `check`).
export LC_ALL="${LC_ALL:-en_US.UTF-8}" LANG="${LANG:-en_US.UTF-8}"
cd "$(git rev-parse --show-toplevel)" || exit 1

D="$(git rev-parse --git-common-dir)/lanes"     # 🔴 워크트리 전부가 공유한다
mkdir -p "$D"
ME="${CLAUDE_SESSION_NAME:-${USER:-unknown}}"
BR="$(git rev-parse --abbrev-ref HEAD)"
slug() { printf '%s' "$1" | tr '/' '_'; }

# 한 브랜치의 «잡고 있는 파일» — 커밋된 것(main 대비) + 그 워크트리의 미커밋
files_of() {
  local br="$1" wt
  git -c core.quotepath=false diff --name-only "origin/main...$br" 2>/dev/null
  wt="$(git worktree list --porcelain | awk -v b="refs/heads/$br" '
        /^worktree /{w=$2} /^branch /{if($2==b) print w}')"
  [ -n "$wt" ] && git -C "$wt" -c core.quotepath=false status --porcelain \
                  | grep -vE '^\?\?' | sed -E 's/^.{3}//' | tr -d '"'
}

case "${1:-status}" in
  claim)
    [ "$BR" = "main" ] && { echo "🔺 main 은 레인이 아닙니다"; exit 0; }
    printf '%s\t%s\n' "$ME" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" > "$D/$(slug "$BR")"
    echo "✅ 레인 등록: $BR ← $ME"
    # 등록하는 순간 겹침을 알린다 — 오늘 brTitle 중복 구현은 이 한 줄로 막혔다
    "$0" status --overlap-only
    ;;

  release)
    rm -f "$D/$(slug "${2:-$BR}")" && echo "✅ 레인 해제: ${2:-$BR}"
    ;;

  sweep)
    n=0
    for f in "$D"/*; do
      [ -f "$f" ] || continue
      br="$(basename "$f" | tr '_' '/')"
      # 🔴 «main 의 조상인가»만 보면 **갓 딴 브랜치**(커밋 0개)가 같이 쓸린다 —
      #    그건 머지된 게 아니라 아직 시작 안 한 것이다. 「일이 있었고 그게 들어갔다」로 좁힌다.
      if ! git show-ref --verify --quiet "refs/heads/$br"; then
        rm -f "$f"; echo "  치움: $br (브랜치가 없어졌다)"; n=$((n+1)); continue
      fi
      ahead="$(git rev-list --count "origin/main..$br" 2>/dev/null || echo 0)"
      if [ "$ahead" = "0" ]; then
        merged="$(gh pr list --head "$br" --state merged --json number --jq '.[0].number' 2>/dev/null || true)"
        if [ -n "$merged" ]; then
          rm -f "$f"; echo "  치움: $br (PR #$merged 머지됨)"; n=$((n+1))
        fi
      fi
    done
    [ "$n" = "0" ] && echo "치울 레인 없음"
    ;;

  check)
    shift
    [ $# -gt 0 ] || exit 0
    hit=0
    for f in "$D"/*; do
      [ -f "$f" ] || continue
      br="$(basename "$f" | tr '_' '/')"
      # 🔴 «자기»는 현재 브랜치만이 아니다 — 남의 PR 을 대신 판정할 때는 그 PR 의
      #    브랜치가 자기다. `LANE_SELF` 로 넘긴다(auto-merge.sh 가 쓴다).
      #    안 그러면 PR 이 **자기 자신과 겹친다**고 나온다(첫 판이 그랬다).
      [ "$br" = "$BR" ] && continue
      [ "$br" = "${LANE_SELF:-}" ] && continue
      who="$(cut -f1 "$f")"
      [ "${who%%@*}" = "${ME%%@*}" ] && continue      # 내 다른 워크트리는 남이 아니다
      owned="$(files_of "$br")"
      for want in "$@"; do
        want="${want#./}"
        if printf '%s\n' "$owned" | grep -qxF "$want"; then
          printf '🔺 "%s" 는 **%s** 이 잡고 있습니다 (주인 %s)\n' "$want" "$br" "$who" >&2
          hit=1
        fi
      done
    done
    [ "$hit" = "1" ] && {
      echo "   같은 파일을 두 곳에서 고치면 둘 중 하나는 버려집니다 —" >&2
      echo "   2026-08-25 에 \`brTitle\` 한 고장을 두 세션이 각각 고쳤습니다." >&2
      echo "   ./scripts/lane.sh status 로 확인하고, 필요하면 그 세션에 먼저 물으세요." >&2
      exit 4
    }
    exit 0
    ;;

  status)
    only="${2:-}"
    lanes=()
    for f in "$D"/*; do [ -f "$f" ] && lanes+=("$(basename "$f" | tr '_' '/')"); done
    [ "${#lanes[@]}" = "0" ] && { [ "$only" = "" ] && echo "열린 레인 없음"; exit 0; }
    if [ "$only" = "" ]; then
      echo "▶ 열린 레인"
      for br in "${lanes[@]}"; do
        w="$(cut -f1 "$D/$(slug "$br")")"; a="$(cut -f2 "$D/$(slug "$br")")"
        pr="$(gh pr list --head "$br" --state open --json number --jq '.[0].number' 2>/dev/null || true)"
        printf '  %-38s %-22s %s%s\n' "$br" "$w" "$a" "${pr:+  · PR #$pr}"
      done
    fi
    # 겹침 — 두 레인이 같은 파일을 잡고 있으면 그게 다음 사고다
    ov=0
    for i in "${!lanes[@]}"; do
      for j in "${!lanes[@]}"; do
        [ "$i" -lt "$j" ] || continue
        common="$(comm -12 <(files_of "${lanes[$i]}" | sort -u) \
                           <(files_of "${lanes[$j]}" | sort -u) 2>/dev/null | head -6)"
        [ -z "$common" ] && continue
        ov=1
        echo "🔺 겹침: ${lanes[$i]} ↔ ${lanes[$j]}"
        printf '     %s\n' $common
      done
    done
    [ "$ov" = "0" ] && [ "$only" = "" ] && echo "  겹치는 파일 없음 ✓"
    exit 0
    ;;

  *) echo "쓰는 법: $0 {claim|status|check <파일...>|release|sweep}"; exit 1 ;;
esac
