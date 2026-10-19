#!/usr/bin/env bash
# install-schedule.sh 짝 시험 — 설치하지 않고(--print-plist) plist 본문만 본다.
#
# 🔴 왜 (2026-10-16): 시계가 셋이 됐다(07:00 수집 · 18:30 발행 전 점검 · 19:30 발행 후 확인 · 설계서 §3-3).
#    라벨·시각·명령이 하나라도 어긋나면 launchd 는 **조용히** 다른 걸 돌린다 — 아침 작업이 10-06 부터 안 돈 걸
#    열흘 동안 아무도 몰랐던 자리다. 그래서 설치 전에 본문을 잰다.
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
t()  { if echo "$2" | grep -qF "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 없음: '$3'"; FAIL=1; fi; }
te() { if [ "$2" = "$3" ]; then echo "  ✓ $1"; else echo "  ✗ $1 — 종료코드 기대 $3 실제 $2"; FAIL=1; fi; }

P="$(./ops/install-schedule.sh --print-plist --job preflight 2>&1)"; RC=$?
te "preflight · 종료 0" "$RC" "0"
t  "preflight 라벨" "$P" "com.littletale.opsroom.preflight"
t  "preflight 18시" "$P" "<integer>18</integer>"
t  "preflight 30분" "$P" "<integer>30</integer>"
t  "preflight 명령 — 대조기" "$P" "reconcile-buffer.py"
t  "preflight 모드" "$P" "<string>--preflight</string>"
t  "preflight 알림" "$P" "<string>--notify</string>"
t  "preflight 로그 파일" "$P" "opsroom-preflight.log"
# 🔴 리뷰 I7 — launchd 는 로그인 셸 PATH 를 안 물려받는다. jq(send-telegram.sh)·python3 가 있는 자리를 plist 에 박는다
t  "PATH 환경변수를 plist 에 박는다" "$P" "<key>EnvironmentVariables</key>"
t  "PATH 에 기본 경로가 있다" "$P" "/usr/bin:/bin"

P="$(./ops/install-schedule.sh --print-plist --job postflight 2>&1)"
t  "postflight 라벨" "$P" "com.littletale.opsroom.postflight"
t  "postflight 19시" "$P" "<integer>19</integer>"
t  "postflight posted.log 복원" "$P" "<string>--write-posted</string>"

P="$(./ops/install-schedule.sh --print-plist --job morning 2>&1)"
t  "morning 라벨 (옛 이름 그대로 — 오늘 설치한 plist 를 덮는다)" "$P" "com.littletale.opsroom.morning"
t  "morning 7시" "$P" "<integer>7</integer>"
t  "morning 명령 — room.py" "$P" "ops/room.py"
t  "morning 인자" "$P" "<string>morning</string>"

P="$(./ops/install-schedule.sh --print-plist 2>&1)"
t  "기본은 morning (옛 호출 호환)" "$P" "com.littletale.opsroom.morning"
P="$(./ops/install-schedule.sh --print-plist --job morning 8 30 2>&1)"
t  "시각 인자 (8 30)" "$P" "<integer>8</integer>"
P="$(./ops/install-schedule.sh --print-plist --job preflight --repo /tmp/영구자리 2>&1)"
t  "--repo 로 경로를 바꾼다 (워크트리에서 본 체크아웃을 가리킬 때)" "$P" "/tmp/영구자리/scripts/reconcile-buffer.py"
# P3 Task 1 (2026-10-19 · 설계서 §3-9 D1): 시계 셋을 러너 워크트리 cockpit-main 에 건다 — morning 의 실행 파일과 WorkingDirectory 둘 다 --repo 를 따라야 한다
P="$(./ops/install-schedule.sh --print-plist --job morning --repo /tmp/cockpit-main 2>&1)"
t  "--repo · morning 실행 파일" "$P" "<string>/tmp/cockpit-main/ops/room.py</string>"
t  "--repo · WorkingDirectory 도 같은 자리" "$P" "<key>WorkingDirectory</key><string>/tmp/cockpit-main</string>"
./ops/install-schedule.sh --print-plist --job bogus >/dev/null 2>&1; RC=$?
te "모르는 job 은 종료 2" "$RC" "2"

[ "$FAIL" -eq 0 ] && echo "PASS" || { echo "FAIL"; exit 1; }
