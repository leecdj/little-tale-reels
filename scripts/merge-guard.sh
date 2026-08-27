#!/usr/bin/env bash
# 진행 중인 병합에 «주인»을 적는다 — 남의 판정을 대신 커밋하는 사고를 막는다.
#
# 🔴 왜 있나 (2026-08-25 실측):
#   세션 하나가 `origin/main` 병합 충돌 35 hunk 를 하나씩 판정하던 중 컨텍스트 요약으로
#   한 번 끊겼다. 그 사이 다른 세션이 `.git/MERGE_HEAD` 를 보고 **「주인 없이 한 시간 떠
#   있던 병합」**이라 판단해 인수해 커밋했다. 판정 12개 중 11개는 살았지만 하나가 반대로
#   갈렸고, 거기서 셋이 깨졌다(쓰는 쪽 소실 · 속도 뒤집힘 · 죽은 데이터).
#
#   🔴 인수한 쪽이 틀린 게 아니다. **`.git/MERGE_HEAD` 에는 주인이 안 적힌다.**
#      한 시간 조용하면 누구라도 버려진 걸로 본다. 정보가 없던 게 원인이다.
#
# 🔴 왜 «거부»가 아니라 «경고»인가 (2026-08-25 · 두 세션 합의):
#   세션은 죽고 이름은 바뀐다(그날 하루에만 두 번). 강제로 막으면 **주인이 죽은 병합을
#   아무도 못 치우는** 반대 사고가 난다. 그래서 기본은 알림이고, 인수는 명시적으로 한다.
#
# 🔴 왜 `claim` 이 «갓 연 병합»만 받나 (2026-08-27 · 두 번째 사고):
#   §10 은 「주인 없는 병합을 인수하지 마라」를 적었는데, `claim` 은 주인만 없으면 **뭐든
#   그냥 받아 줬다.** 그래서 남이 연 병합을 「아까 내 `git merge` 가 실패하면서 남긴
#   잔해겠지」로 믿고 claim 한 세션이 나왔다. 두 세션이 같은 병합 위에 섰다.
#   🔴 **그 믿음은 처음부터 성립하지 않는다** — 실패한 `git merge` 는 상태를 안 남긴다.
#   「local changes would be overwritten」로 죽으면 `MERGE_HEAD` 가 아예 안 생긴다
#   (`scripts/merge-guard.test.sh` 가 그걸 먼저 못 박는다). 그러니 지금 떠 있는 병합은
#   **내가 방금 연 것**이거나 **남의 것**이고, 그 둘은 «나이»로 갈린다.
#   → 주인이 없고 병합이 `MERGE_CLAIM_WINDOW` 초(기본 120)보다 오래됐으면 claim 을
#     거부하고 `takeover` 로 보낸다. takeover 는 이전 주인을 기록에 남기고 «물어보라»고
#     말한다 — 인수 자체를 막지 않는 이유는 위와 같다(주인이 죽은 병합).
#
# 쓰는 법:
#   ./scripts/merge-guard.sh claim [이름]   # 병합 «시작 직후» — 주인 등록
#   ./scripts/merge-guard.sh status         # 진행 중 병합 · 주인 · 경과
#   ./scripts/merge-guard.sh takeover [이름] # 명시적 인수 (앞 주인을 기록에 남긴다)
#   ./scripts/merge-guard.sh release        # 병합 끝났으면 치운다
set -uo pipefail
cd "$(git rev-parse --show-toplevel)" || exit 1

GITDIR="$(git rev-parse --git-dir)"
OWNER_F="$GITDIR/MERGE_OWNER"
ME="${CLAUDE_SESSION_NAME:-${USER:-unknown}}@$(hostname -s 2>/dev/null || echo host)"

merging() { [ -f "$GITDIR/MERGE_HEAD" ]; }

# 이 병합이 몇 초 전에 시작됐나. 잴 수 없으면 0(=방금)으로 본다 — 못 재는 것으로
# 사람을 막지 않는다(이건 위생 가드지 보안 경계가 아니다).
CLAIM_WINDOW="${MERGE_CLAIM_WINDOW:-120}"
merge_age() {
  local t
  t="$(stat -f %m "$GITDIR/MERGE_HEAD" 2>/dev/null \
       || stat -c %Y "$GITDIR/MERGE_HEAD" 2>/dev/null || echo 0)"
  [ "$t" -gt 0 ] 2>/dev/null || { echo 0; return; }
  echo $(( $(date -u +%s) - t ))
}

case "${1:-status}" in
  claim)
    merging || { echo "🔺 진행 중인 병합이 없습니다 — 적을 게 없습니다"; exit 0; }
    if [ -f "$OWNER_F" ]; then
      echo "🔺 이미 주인이 있습니다: $(head -1 "$OWNER_F")"
      echo "   인수하려면: ./scripts/merge-guard.sh takeover"
      exit 1
    fi
    aged="$(merge_age)"
    if [ "$aged" -gt "$CLAIM_WINDOW" ]; then
      echo "🔴 이 병합은 **${aged}초 전에 시작됐습니다** — 방금 연 것이 아닙니다."
      echo "   claim 은 «내가 지금 연 병합»에만 씁니다(창 ${CLAIM_WINDOW}초)."
      echo "   🔴 «아까 내 merge 가 실패하면서 남긴 것»은 있을 수 없습니다 —"
      echo "      실패한 merge 는 MERGE_HEAD 를 안 남깁니다. 즉 남의 병합입니다."
      echo "   → 먼저 물어보세요 (ListAgents → SendMessage)."
      echo "   → 주인이 죽은 게 확인되면: ./scripts/merge-guard.sh takeover"
      exit 1
    fi
    printf '%s\t%s\n' "${2:-$ME}" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" > "$OWNER_F"
    echo "✅ 병합 주인 등록: $(head -1 "$OWNER_F")"
    ;;

  status)
    if ! merging; then echo "진행 중인 병합 없음"; exit 0; fi
    if [ ! -f "$OWNER_F" ]; then
      echo "🔴 병합이 진행 중인데 **주인이 없습니다.**"
      echo "   → 당신이 시작했다면: ./scripts/merge-guard.sh claim"
      echo "   → 아니라면 다른 세션에 먼저 물어보세요 (ListAgents → SendMessage)."
      echo "      2026-08-25 에 «주인 없어 보이는 병합»을 인수해 판정 하나가 뒤집혔습니다."
      exit 2
    fi
    who="$(cut -f1 "$OWNER_F")"; when="$(cut -f2 "$OWNER_F")"
    mins=$(( ( $(date -u +%s) - $(date -u -j -f %Y-%m-%dT%H:%M:%SZ "$when" +%s 2>/dev/null \
              || date -u -d "$when" +%s 2>/dev/null || echo 0) ) / 60 ))
    echo "진행 중인 병합 · 주인=$who · ${mins}분 경과"
    [ "$who" = "$ME" ] || echo "🔴 당신($ME)은 이 병합의 주인이 아닙니다 — 커밋 전에 물어보세요"
    ;;

  takeover)
    merging || { echo "🔺 진행 중인 병합이 없습니다"; exit 0; }
    prev="$( [ -f "$OWNER_F" ] && head -1 "$OWNER_F" || echo '(없음)')"
    printf '%s\t%s\t인수(이전: %s)\n' "${2:-$ME}" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$prev" > "$OWNER_F"
    echo "✅ 인수했습니다. 이전 주인: $prev"
    echo "🔴 이전 주인이 살아 있으면 알려 주세요 — 판정이 갈리면 그쪽 것이 먼저입니다"
    ;;

  release)
    rm -f "$OWNER_F"; echo "✅ 주인 기록을 지웠습니다"
    ;;

  *) echo "쓰는 법: $0 {claim|status|takeover|release}"; exit 1 ;;
esac
