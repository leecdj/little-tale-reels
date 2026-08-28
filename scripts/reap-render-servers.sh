#!/usr/bin/env bash
# reap-render-servers.sh — 렌더가 남긴 «고아 HTTP 서버»를 세고, 원하면 치운다.
#
# 🔴 왜 있나 (2026-08-27 실측). 릴스 렌더가 통째로 멈춰 있었다:
#    `render-reel-frames.sh` 는 4600~4899 에서 빈 포트를 찾는데 **300개 중 299개**를
#    죽은 `python3 -m http.server` 가 잡고 있었다. 전부 PPID 1(고아)이고 오래된 건
#    2026-08-19 것이었다 — 한 주 동안 샌 것이다.
#    원인: 그 스크립트의 `trap cleanup EXIT` 은 **SIGKILL 을 못 받는다.** 세션이
#    강제로 끝나면 정리가 안 돌고 서버만 남는다. trap 을 더 촘촘히 걸어도 이 구멍은
#    안 막힌다 — 그래서 «치우는 쪽»을 따로 둔다.
#
# 🔴 렌더 스크립트가 이걸 **자동으로 부르지 않는다.** 이 레포는 청소용 `pkill` 이
#    남의 Chrome 을 렌더 도중에 죽인 사고를 겪었다(CLAUDE.md §4 · 세션이 여럿이다).
#    죽이는 건 사람이 판단한다. 렌더는 대신 포트를 커널에서 받아 **그냥 살아남는다.**
#
# 안전장치: PPID 가 1(부모가 죽은 고아)이고 `http.server <4600~4899>` 인 것만 고른다.
#    돌고 있는 렌더의 서버는 부모가 그 스크립트라 PPID 가 1 이 아니다 — 안 걸린다.
#
# 사용법:
#   scripts/reap-render-servers.sh --count    몇 개나 새고 있나 (기본)
#   scripts/reap-render-servers.sh --list     PID·포트·시작시각
#   scripts/reap-render-servers.sh --kill     고아만 정리
set -euo pipefail
MODE="${1:---count}"

# 포트를 잡고 있는 PID → 그중 «고아 http.server» 만 «PID 포트» 로 낸다
rows() {
  lsof -nP -iTCP -sTCP:LISTEN 2>/dev/null \
    | awk '$9 ~ /:4[6-8][0-9][0-9]$/ {sub(/.*:/,"",$9); print $2, $9}' | sort -un | while read -r p port; do
      [ -n "$p" ] || continue
      read -r ppid cmd <<<"$(ps -o ppid=,command= -p "$p" 2>/dev/null || true)"
      [ "${ppid:-0}" = "1" ] || continue
      case "$cmd" in *"http.server"*) echo "$p $port" ;; esac
    done
}
pids() { rows | awk '{print $1}'; }

case "$MODE" in
  --count) pids | wc -l | tr -d ' ' ;;
  --list)
    n=0
    while read -r p port; do
      [ -n "$p" ] || continue
      printf '%-8s %-6s %s\n' "$p" "$port" "$(ps -o lstart= -p "$p" 2>/dev/null || true)"
      n=$((n+1))
    done < <(rows)
    echo "— 고아 $n 개" ;;
  --kill)
    LIST=$(pids)
    if [ -z "$LIST" ]; then echo "✅ 고아 없음"; exit 0; fi
    echo "$LIST" | xargs kill 2>/dev/null || true
    sleep 1
    LEFT=$(pids | wc -l | tr -d ' ')
    echo "✅ 정리했습니다 — 남은 고아 $LEFT 개"
    [ "$LEFT" = "0" ] || echo "   (안 죽은 건 kill -9 가 필요할 수 있습니다: scripts/reap-render-servers.sh --list)" ;;
  *) echo "사용법: $0 [--count|--list|--kill]"; exit 1 ;;
esac
