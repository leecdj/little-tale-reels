#!/usr/bin/env bash
# 리틀테일 운영실 — 매일 아침 자동 실행 설치 (macOS launchd)
#
# 왜 launchd 인가: 클로드 예약 작업은 «앱이 열려 있을 때만» 돈다. 사장님이 앱을 안 켠
# 아침엔 브리핑이 안 생긴다. launchd 는 앱과 무관하게 돌고, 맥이 자고 있었으면
# **깨어날 때** 밀린 것을 한 번 돌려준다. 그래서 이게 등뼈이고, 클로드 예약 작업은
# 그 위에 판단 한 겹을 얹는 보조다.
#
#   ./ops/install-schedule.sh          설치 (기본 07:00)
#   ./ops/install-schedule.sh 8 30     08:30 으로
#   ./ops/install-schedule.sh --status 상태만 보기
#   ./ops/install-schedule.sh --remove 제거
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LABEL="com.littletale.opsroom.morning"
PLIST="$HOME/Library/LaunchAgents/${LABEL}.plist"
LOGDIR="$HOME/Library/Logs/littletale"

case "${1:-}" in
  --status)
    echo "▶ 운영실 아침 작업"
    if launchctl list | grep -q "$LABEL"; then
      echo "   ✅ 걸려 있습니다"
      launchctl list "$LABEL" 2>/dev/null | grep -E '"(PID|LastExitStatus)"' | sed 's/^/     /'
      [ -f "$PLIST" ] && grep -A4 StartCalendarInterval "$PLIST" | grep -E "Hour|Minute" -A1 | grep integer | sed 's/.*>\(.*\)<.*/     시각 \1/'
      echo "   최근 로그:"
      tail -6 "$LOGDIR/opsroom.log" 2>/dev/null | sed 's/^/     /' || echo "     (아직 없음)"
    else
      echo "   ❌ 안 걸려 있습니다 — ./ops/install-schedule.sh 로 설치"
    fi
    exit 0 ;;
  --remove)
    launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || launchctl unload "$PLIST" 2>/dev/null || true
    rm -f "$PLIST"
    echo "✅ 제거했습니다"
    exit 0 ;;
esac

HOUR="${1:-7}"; MIN="${2:-0}"
mkdir -p "$HOME/Library/LaunchAgents" "$LOGDIR"

# 🔴 launchd 는 로그인 셸의 PATH 를 안 물려받는다. python3 절대경로를 박는다.
PY="$(command -v python3)"
[ -x "$PY" ] || { echo "❌ python3 를 못 찾았습니다"; exit 1; }

cat > "$PLIST" <<PLISTEOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>${LABEL}</string>
  <key>ProgramArguments</key>
  <array>
    <string>${PY}</string>
    <string>${REPO}/ops/room.py</string>
    <string>morning</string>
  </array>
  <key>WorkingDirectory</key><string>${REPO}</string>
  <key>StartCalendarInterval</key>
  <dict>
    <key>Hour</key><integer>${HOUR}</integer>
    <key>Minute</key><integer>${MIN}</integer>
  </dict>
  <key>StandardOutPath</key><string>${LOGDIR}/opsroom.log</string>
  <key>StandardErrorPath</key><string>${LOGDIR}/opsroom.log</string>
  <key>RunAtLoad</key><false/>
</dict>
</plist>
PLISTEOF

launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
launchctl bootstrap "gui/$(id -u)" "$PLIST" 2>/dev/null || launchctl load "$PLIST"

printf '✅ 매일 %02d:%02d 에 운영실이 스스로 돕니다\n' "$HOUR" "$MIN"
case "$REPO" in
  */.claude/worktrees/*)
    echo
    echo "🔴 지금 **워크트리** 경로에 걸렸습니다: $REPO"
    echo "   워크트리는 정리되면 사라지고, 그러면 아침 작업이 조용히 멈춥니다."
    echo "   본 체크아웃이 main 에 서면 거기서 다시 설치하세요 — 그게 영구 자리입니다."
    ;;
esac
echo "   ① 인스타 지표 수집 (Buffer)  ② 성과 탭 갱신  ③ 브리핑 작성"
echo "   로그: $LOGDIR/opsroom.log"
echo
echo "🔴 맥이 자고 있으면 그 시각엔 안 돌고 **깨어날 때** 한 번 돕니다 (launchd 기본 동작)."
echo "   맥이 하루 종일 꺼져 있으면 그날은 건너뜁니다 — 그땐 다음 아침에 이틀치가 함께 반영됩니다."
