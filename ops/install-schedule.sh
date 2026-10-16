#!/usr/bin/env bash
# 리틀테일 운영실 — 시계 셋을 launchd 에 건다 (macOS)
#
#   morning    07:00  python3 ops/room.py morning                       수집 → 성과 탭 → 브리핑 → episodes.json
#   preflight  18:30  python3 scripts/reconcile-buffer.py --preflight --notify         오늘 19:00 에 정확히 1편인가 · 같은 편 둘인가
#   postflight 19:30  python3 scripts/reconcile-buffer.py --postflight --write-posted --notify   나갔나 · 예정 없던 발행 · posted.log
#
# 왜 launchd 인가: 클로드 예약 작업은 «앱이 열려 있을 때만» 돈다. launchd 는 앱과 무관하게 돌고, 맥이 자고 있었으면
# **깨어날 때** 밀린 것을 한 번 돌려준다. 그래서 이게 등뼈다(ADR-0481 교훈 1).
# 🔴 왜 셋인가 (2026-10-16 · 설계서 §3-3): 아침 수집만으론 「뭐가 나갔고 뭐가 남았는지」를 못 본다 — EP.34 가 예약일
#    하루 전에 두 번 나간 날, 18:30 에 「같은 편 둘」을, 14:15 에 「예정 없던 발행」을 말할 자가 없었다.
#
#   ./ops/install-schedule.sh                         morning 07:00 설치 (옛 호출 그대로)
#   ./ops/install-schedule.sh 8 30                    morning 08:30
#   ./ops/install-schedule.sh --job preflight         preflight 18:30
#   ./ops/install-schedule.sh --job all               셋 다 기본 시각으로
#   ./ops/install-schedule.sh --job all --repo ~/dev/little-tale-marketing   # 🔴 워크트리에서 돌릴 때 — plist 는 영구 자리를 가리켜야 한다
#   ./ops/install-schedule.sh --status                셋 다 상태
#   ./ops/install-schedule.sh --remove [--job X]      제거 (기본 셋 다)
#   ./ops/install-schedule.sh --print-plist --job X   설치 안 하고 plist 본문만 (짝 시험)
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PREFIX="com.littletale.opsroom"
LOGDIR="$HOME/Library/Logs/littletale"
JOBS="morning preflight postflight"

JOB=""; MODE="install"; HOUR=""; MIN=""
while [ $# -gt 0 ]; do
  case "$1" in
    --job) JOB="${2:?--job 에는 morning|preflight|postflight|all 이 필요합니다}"; shift 2 ;;
    --repo) REPO="$(cd "${2:?--repo 에는 레포 경로가 필요합니다}" 2>/dev/null && pwd || echo "$2")"; shift 2 ;;
    --status) MODE="status"; shift ;;
    --remove) MODE="remove"; shift ;;
    --print-plist) MODE="print"; shift ;;
    -*) echo "❌ 모르는 옵션: $1" >&2; exit 2 ;;
    *) if [ -z "$HOUR" ]; then HOUR="$1"; elif [ -z "$MIN" ]; then MIN="$1"; else echo "❌ 인자가 많습니다: $1" >&2; exit 2; fi; shift ;;
  esac
done
# --job 이 없으면: 설치·print 는 morning(옛 호출 호환), 상태·제거는 셋 다
if [ -z "$JOB" ]; then case "$MODE" in status|remove) JOB="all" ;; *) JOB="morning" ;; esac; fi
case "$JOB" in morning|preflight|postflight|all) ;; *) echo "❌ 모르는 job: $JOB (morning|preflight|postflight|all)" >&2; exit 2 ;; esac

# 🔴 launchd 는 로그인 셸의 PATH 를 안 물려받는다 — python3 절대경로를 박고, PATH 도 plist 에 적는다
#    (리뷰 I7 · 2026-10-16: `send-telegram.sh` 가 jq 로 응답을 읽는데 launchd 기본 PATH 엔 jq 가 없어 매번
#    「전송 실패」로 기록될 자리였다 — 진짜 끊김을 가리는 거짓 실패).
PY="$(command -v python3 || true)"
[ -x "$PY" ] || { echo "❌ python3 를 못 찾았습니다" >&2; exit 1; }
JQ_DIR="$(dirname "$(command -v jq 2>/dev/null || echo /usr/bin/jq)")"
LAUNCHD_PATH="$(dirname "$PY"):${JQ_DIR}:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin"

job_default_time() { case "$1" in morning) echo "7 0" ;; preflight) echo "18 30" ;; postflight) echo "19 30" ;; esac; }
job_args() { # launchd ProgramArguments 의 <string> 들 (python3 다음)
  case "$1" in
    morning)    printf '%s\n' "$REPO/ops/room.py" "morning" ;;
    preflight)  printf '%s\n' "$REPO/scripts/reconcile-buffer.py" "--preflight" "--notify" ;;
    postflight) printf '%s\n' "$REPO/scripts/reconcile-buffer.py" "--postflight" "--write-posted" "--notify" ;;
  esac
}
job_log() { case "$1" in morning) echo "$LOGDIR/opsroom.log" ;; *) echo "$LOGDIR/opsroom-$1.log" ;; esac; }

emit_plist() { # emit_plist <job> <hour> <min>
  local job="$1" hour="$2" min="$3" args="" a
  while IFS= read -r a; do args="$args
    <string>$a</string>"; done < <(job_args "$job")
  cat <<PLISTEOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>${PREFIX}.${job}</string>
  <key>ProgramArguments</key>
  <array>
    <string>${PY}</string>${args}
  </array>
  <key>WorkingDirectory</key><string>${REPO}</string>
  <key>EnvironmentVariables</key>
  <dict>
    <key>PATH</key><string>${LAUNCHD_PATH}</string>
  </dict>
  <key>StartCalendarInterval</key>
  <dict>
    <key>Hour</key><integer>${hour}</integer>
    <key>Minute</key><integer>${min}</integer>
  </dict>
  <key>StandardOutPath</key><string>$(job_log "$job")</string>
  <key>StandardErrorPath</key><string>$(job_log "$job")</string>
  <key>RunAtLoad</key><false/>
</dict>
</plist>
PLISTEOF
}

status_one() {
  local job="$1" label="${PREFIX}.$1" plist="$HOME/Library/LaunchAgents/${PREFIX}.$1.plist"
  printf '▶ %-10s ' "$job"
  if launchctl list 2>/dev/null | grep -q "$label"; then
    local hm; hm="$(grep -A4 StartCalendarInterval "$plist" 2>/dev/null | grep -oE '<integer>[0-9]+' | tr -d '<integer>' | paste -sd: - || true)"
    printf '✅ 걸려 있음 · %s · 마지막 종료 %s\n' "${hm:-?}" "$(launchctl list "$label" 2>/dev/null | grep LastExitStatus | grep -oE '[0-9-]+;' | tr -d ';' || echo '?')"
    tail -2 "$(job_log "$job")" 2>/dev/null | sed 's/^/     /' || true
  else
    echo "❌ 안 걸려 있음 — ./ops/install-schedule.sh --job $job"
  fi
}

install_one() { # install_one <job> [hour] [min]
  local job="$1" hour="${2:-}" min="${3:-}" plist="$HOME/Library/LaunchAgents/${PREFIX}.$1.plist"
  if [ -z "$hour" ]; then set -- $(job_default_time "$job"); hour="$1"; min="$2"; fi
  mkdir -p "$HOME/Library/LaunchAgents" "$LOGDIR"
  emit_plist "$job" "$hour" "$min" > "$plist"
  launchctl bootout "gui/$(id -u)/${PREFIX}.${job}" 2>/dev/null || true
  launchctl bootstrap "gui/$(id -u)" "$plist" 2>/dev/null || launchctl load "$plist"
  printf '✅ %-10s 매일 %02d:%02d — %s\n' "$job" "$hour" "$min" "$(job_args "$job" | tr '\n' ' ')"
}

targets() { if [ "$JOB" = all ]; then echo "$JOBS"; else echo "$JOB"; fi; }

case "$MODE" in
  print)
    [ "$JOB" = all ] && { echo "❌ --print-plist 는 job 하나만" >&2; exit 2; }
    if [ -z "$HOUR" ]; then set -- $(job_default_time "$JOB"); HOUR="$1"; MIN="$2"; fi
    emit_plist "$JOB" "$HOUR" "${MIN:-0}"; exit 0 ;;
  status)
    echo "▶ 운영실 시계 ($REPO)"
    for j in $(targets); do status_one "$j"; done; exit 0 ;;
  remove)
    for j in $(targets); do
      launchctl bootout "gui/$(id -u)/${PREFIX}.$j" 2>/dev/null || launchctl unload "$HOME/Library/LaunchAgents/${PREFIX}.$j.plist" 2>/dev/null || true
      rm -f "$HOME/Library/LaunchAgents/${PREFIX}.$j.plist"; echo "🗑  $j 제거"
    done; exit 0 ;;
esac

# install
for j in $(targets); do
  if [ "$JOB" = all ]; then install_one "$j"; else install_one "$j" "$HOUR" "${MIN:-0}"; fi
done
case "$REPO" in
  */.claude/worktrees/*)
    echo
    echo "🔴 지금 **워크트리** 경로에 걸렸습니다: $REPO"
    echo "   워크트리는 정리되면 사라지고, 그러면 시계가 조용히 멈춥니다."
    echo "   영구 자리를 가리키세요: ./ops/install-schedule.sh --job all --repo ~/dev/little-tale-marketing" ;;
esac
echo "   로그: $LOGDIR/opsroom*.log"
echo
echo "🔴 맥이 자고 있으면 그 시각엔 안 돌고 **깨어날 때** 한 번 돕니다 (launchd 기본 동작)."
echo "   맥이 하루 종일 꺼져 있으면 그날은 건너뜁니다 — 그땐 다음 아침에 이틀치가 함께 반영됩니다."
