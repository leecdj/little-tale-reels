#!/usr/bin/env bash
# 위험한 파이프라인을 «전 세션에» 멈춘다 — 손 통지에 기대지 않는다.
#
# 🔴 왜 있나 (2026-08-25 실측):
#   병합 하나가 `gen-voice-onetake.py` 의 «쓰는 쪽»을 지웠고, 그래서 `fit-to-voice.py` 가
#   예외를 먹고 상수로 떨어졌다 — **안 터지고 조용히 틀린 음성**이 나오는 상태였다.
#   그때 「음성 굽기 멈춰라」를 세 세션에 **손으로** 보냈다. 두 가지가 위험했다:
#     · 한 곳이라도 못 받으면 그 세션이 틀린 산출물을 만든다 (받는 타이밍이 운이었다)
#     · **세션 이름이 바뀌어 통지가 실제로 한 번 실패했다** (`-1c` → 없는 이름)
#   재개 알림도 손이었다. 사람이 라우터면 사람이 단일 장애점이다.
#
# 🔴 그래서 «신호»를 파일로 둔다. 세션 목록이 어떻게 바뀌든 파일은 거기 있다.
#
# 쓰는 법:
#   ./scripts/halt.sh set voice "gen-voice 가 .gaps.json 을 안 쓴다 — 조용히 틀린 음성"
#   ./scripts/halt.sh status
#   ./scripts/halt.sh clear voice
#   ./scripts/halt.sh check voice     # 스크립트가 부른다 — 멈춰 있으면 exit 3
#
# 스크립트에 다는 법 (맨 위 3줄):
#   HALT="$(dirname "$0")/halt.sh"
#   [ -x "$HALT" ] && "$HALT" check voice || true
#   # ↑ 멈춰 있으면 여기서 죽는다
set -uo pipefail
# 🔴 **공통 git 디렉터리**에 둔다 — 워크트리마다 체크아웃이 갈리므로 레포 안에 두면
#    격리된 워크트리가 정지 신호를 못 본다. CLAUDE.md §커밋 위생 8 이 「격리하면 강제도
#    같이 격리된다」고 적어둔 그 함정이다. `--git-common-dir` 는 워크트리 전부가 공유한다.
#    그리고 커밋되지 않는다 — 정지는 «지금 상태»지 레포 내용이 아니다.
D="$(git rev-parse --git-common-dir 2>/dev/null || echo .git)/halt"
ME="${CLAUDE_SESSION_NAME:-${USER:-unknown}}"
mkdir -p "$D"

case "${1:-status}" in
  set)
    [ $# -ge 2 ] || { echo "❌ 무엇을 멈출지 대라 (예: voice · render · publish)"; exit 1; }
    printf '%s\t%s\t%s\n' "$ME" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "${3:-사유 없음}" > "$D/$2"
    echo "🔴 «$2» 정지. 이 레포의 모든 세션에 걸립니다."
    echo "   $(cat "$D/$2")"
    echo "   해제: ./scripts/halt.sh clear $2"
    ;;

  clear)
    [ $# -ge 2 ] || { echo "❌ 무엇을 풀지 대라"; exit 1; }
    if [ -f "$D/$2" ]; then
      # 🔴 해제도 기록한다 — 2026-08-25 에 「재개하세요」가 손 통지였고, 누가 언제
      #    풀었는지가 아무 데도 안 남았다.
      mkdir -p "$D/_log"
      printf '%s\t해제\t%s\t(설정: %s)\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$ME" \
        "$(cat "$D/$2")" >> "$D/_log/$2.log"
      rm -f "$D/$2"; echo "✅ «$2» 해제. 기록: .claude/halt/_log/$2.log"
    else
      echo "🔺 «$2» 는 멈춰 있지 않습니다"
    fi
    ;;

  check)
    [ $# -ge 2 ] || exit 0
    if [ -f "$D/$2" ]; then
      echo "🔴 «$2» 가 정지 상태입니다 — 지금 돌리면 조용히 틀린 산출물이 나올 수 있습니다." >&2
      echo "   $(cat "$D/$2")" >&2
      echo "   풀렸는지 확인: ./scripts/halt.sh status" >&2
      exit 3
    fi
    ;;

  status)
    n=0
    for f in "$D"/*; do
      [ -f "$f" ] || continue
      echo "🔴 $(basename "$f")  $(cat "$f")"; n=$((n+1))
    done
    [ "$n" = "0" ] && echo "정지된 것 없음"
    ;;

  *) echo "쓰는 법: $0 {set|clear|check|status} <이름> [사유]"; exit 1 ;;
esac
