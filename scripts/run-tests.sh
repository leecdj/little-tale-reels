#!/usr/bin/env bash
# 🔴 `scripts/*.test.sh` 를 전부 돌린다 — **«전부»가 이 스크립트의 전부다.**
#
# 왜 생겼나 (2026-08-26):
#   테스트가 37개인데 한꺼번에 돌리는 길이 없었다. 그래서 «내가 만진 것»만 돌리게 되고,
#   내가 안 만졌다고 생각한 자리가 깨진 걸 못 봤다. 이 레포는 세션이 여럿이라
#   «내가 안 만진 자리»가 계속 움직인다.
#
# 🔴 이 스크립트가 지켜야 할 것 셋 — 전부 이 레포가 실측으로 배운 것이다:
#   ① **«0건 통과»를 못 하게 한다.** 찾은 게 0개면 실패다. 전수 검사가 조용히
#      아무것도 안 보고 «✅»라고 말하는 게 이 레포의 대표 사고다 (§9 ②).
#   ② **매달리면 죽인다.** macOS 엔 `timeout` 이 없어 파수꾼을 직접 단다.
#      안 그러면 테스트 하나가 러너 전체를 붙들고, 그건 «실패»가 아니라 «안 끝남»이다.
#   ③ **임시 자리는 `$$` 로 가르고 `trap` 으로 치운다** (§커밋 위생 4).
#
# 🔴 병렬이 기본이 아니다. 테스트끼리 «고정 이름»이 겹치면 병렬에서만 깨지는데,
#    그 실패는 코드가 아니라 러너 탓처럼 보여서 사람이 테스트를 못 믿게 된다.
#    겹침을 **일부러** 보고 싶으면 `--jobs N` 으로 켠다 (§4 가 말하는 그 확인법이다).
#
# 쓰는 법:
#   ./scripts/run-tests.sh                 # 전부, 순차
#   ./scripts/run-tests.sh worktree        # 이름에 'worktree' 가 든 것만
#   ./scripts/run-tests.sh --jobs 6        # 병렬 (겹침을 보고 싶을 때)
#   ./scripts/run-tests.sh --timeout 60    # 파수꾼 시간 (기본 420초)
#   ./scripts/run-tests.sh --list          # 뭐가 돌지만 본다
#
# 🔴 실측 (2026-08-26 · 37개 전수):
#   · 33개는 1~7초. **둘이 느리다** — `make-storyboard` 248초(동시 렌더를 두 번 굽는다) ·
#     `make-phone-shot` 121초. 전수 순차가 9~10분이다.
#   · 그래서 파수꾼 기본을 **420초**로 잡았다. 처음에 240초로 뒀다가 248초짜리를
#     «시간 초과»로 죽였다 — **파수꾼이 짧으면 멀쩡한 테스트가 고장으로 보인다.**
#     그 오진은 「테스트가 원래 깨져 있네」로 굳고, 그러면 아무도 안 돌린다.
set -uo pipefail

cd "$(cd "$(dirname "$0")/.." && pwd)"

JOBS=1; TIMEOUT=420; LIST=0; FILTER=""
while [ $# -gt 0 ]; do
  case "$1" in
    --jobs) JOBS="${2:?}"; shift 2 ;;
    --timeout) TIMEOUT="${2:?}"; shift 2 ;;
    --list) LIST=1; shift ;;
    -h|--help) sed -n '/^# 쓰는 법:/,/^set /p' "$0" | sed '$d;s/^# \{0,1\}//'; exit 0 ;;
    -*) echo "❌ 모르는 옵션: $1"; exit 2 ;;
    *) FILTER="$1"; shift ;;
  esac
done
case "$JOBS" in ''|*[!0-9]*) echo "❌ --jobs 는 숫자입니다: $JOBS"; exit 2 ;; esac
case "$TIMEOUT" in ''|*[!0-9]*) echo "❌ --timeout 은 숫자입니다: $TIMEOUT"; exit 2 ;; esac
[ "$JOBS" -lt 1 ] && JOBS=1

# ── 찾기 ────────────────────────────────────────────────────────────
# 🔴 `git ls-files` 를 안 쓴다 — 그러면 **아직 커밋 안 된 새 테스트를 못 본다.**
#    새로 쓴 테스트가 러너에서 조용히 빠지는 건 «0건 통과»와 같은 병이다.
#    (glob 이라 §9 의 한글 경로 함정과도 무관하다 — `scripts/` 는 전부 ASCII 다.)
TESTS=""
for f in scripts/*.test.sh; do
  [ -f "$f" ] || continue
  [ -n "$FILTER" ] && case "$f" in *"$FILTER"*) ;; *) continue ;; esac
  TESTS="$TESTS $f"
done
set -- $TESTS
TOTAL=$#

# 🔴 ① «0건»은 성공이 아니다
if [ "$TOTAL" = "0" ]; then
  if [ -n "$FILTER" ]; then
    echo "❌ '$FILTER' 에 걸리는 테스트가 없습니다 — 이름을 확인하세요"
  else
    echo "❌ scripts/*.test.sh 를 하나도 못 찾았습니다 — 여기서 돌린 게 맞습니까?"
  fi
  exit 1
fi

if [ "$LIST" = "1" ]; then
  for f in "$@"; do echo "$f"; done
  echo "— $TOTAL 개"
  exit 0
fi

WORK="$(mktemp -d "${TMPDIR:-/tmp}/lt-tests.$$.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT INT TERM

# ── 하나 돌리기 (파수꾼 포함) ────────────────────────────────────────
# 🔴 ② macOS 엔 `timeout` 도 `gtimeout` 도 없다. 매달린 테스트를 안 죽이면
#    러너가 «실패»가 아니라 «안 끝남»이 되고, 그건 아무도 못 읽는 결과다.
run_one() {
  local f="$1" log="$2" pid waited=0
  # 🔴 `set -m` 으로 자식을 **자기 프로세스 그룹**에 띄운다. 안 그러면 테스트만 죽고
  #    그 밑의 렌더·ffmpeg 가 **고아로 남아 계속 돈다** — 다음 테스트가 그 부하 위에서
  #    돌게 되고, 그게 또 «시간 초과»를 부른다.
  #    🔴 `pkill <이름>` 은 쓰지 않는다: 2026-08-18 에 청소용 `pkill` 이 **남의 세션
  #    브라우저를 렌더 도중에 죽였다** (§커밋 위생 4). 내 그룹만 짚어서 죽인다.
  set -m
  "./$f" >"$log" 2>&1 &
  pid=$!
  set +m
  while kill -0 "$pid" 2>/dev/null; do
    if [ "$waited" -ge "$TIMEOUT" ]; then
      kill -TERM "-$pid" 2>/dev/null || kill -TERM "$pid" 2>/dev/null
      sleep 2
      kill -KILL "-$pid" 2>/dev/null || kill -KILL "$pid" 2>/dev/null
      echo "⏱  파수꾼이 죽였습니다 — ${TIMEOUT}초를 넘겼습니다" >>"$log"
      return 124
    fi
    sleep 1
    waited=$((waited + 1))
  done
  wait "$pid"
}

slug() { basename "$1" .test.sh; }

started="$(date +%s)"
echo "▶ $TOTAL 개 · $([ "$JOBS" = "1" ] && echo 순차 || echo "병렬 $JOBS") · 파수꾼 ${TIMEOUT}초"
[ "$JOBS" -gt 1 ] && echo "  🔺 병렬입니다 — 여기서만 나는 실패는 «고정 이름 겹침»일 수 있습니다 (§커밋 위생 4)"
echo

# ── 돌리기 ──────────────────────────────────────────────────────────
# bash 3.2 라 `wait -n` 이 없다. 그래서 J 개씩 묶어 던지고 그 묶음을 기다린다.
i=0
for f in "$@"; do
  i=$((i + 1))
  name="$(slug "$f")"
  log="$WORK/$name.log"
  if [ "$JOBS" = "1" ]; then
    printf '  %2d/%d  %-38s ' "$i" "$TOTAL" "$name"
    t0="$(date +%s)"
    run_one "$f" "$log"; rc=$?
    t1="$(date +%s)"
    echo "$rc" > "$WORK/$name.rc"
    case "$rc" in
      0)   printf '✓  %ss\n' "$((t1 - t0))" ;;
      124) printf '⏱  시간 초과\n' ;;
      *)   printf '✗  rc=%s\n' "$rc" ;;
    esac
  else
    ( t0="$(date +%s)"
      run_one "$f" "$log"; rc=$?
      t1="$(date +%s)"
      echo "$rc" > "$WORK/$name.rc"
      case "$rc" in
        0)   printf '  %-38s ✓  %ss\n' "$name" "$((t1 - t0))" ;;
        124) printf '  %-38s ⏱  시간 초과\n' "$name" ;;
        *)   printf '  %-38s ✗  rc=%s\n' "$name" "$rc" ;;
      esac ) &
    # 묶음이 차면 기다린다
    [ $((i % JOBS)) = 0 ] && wait
  fi
done
[ "$JOBS" -gt 1 ] && wait

# ── 결과 ────────────────────────────────────────────────────────────
PASS=0; FAILED=""
for f in "$@"; do
  name="$(slug "$f")"
  rc="$(cat "$WORK/$name.rc" 2>/dev/null || echo 999)"
  if [ "$rc" = "0" ]; then PASS=$((PASS + 1)); else FAILED="$FAILED $name"; fi
done

# 🔴 결과 파일이 없는 테스트는 «통과»가 아니라 «못 봤다»다 — 위 999 가 그걸 실패로 만든다.
elapsed=$(( $(date +%s) - started ))

if [ -n "$FAILED" ]; then
  echo
  echo "════ 실패한 것의 출력 ════"
  for name in $FAILED; do
    echo
    echo "── $name ──"
    if [ -f "$WORK/$name.log" ]; then
      # 통과 줄(✓)은 걷어내고 실패 줄과 그 앞뒤만 남긴다 — 로그가 길면 실패가 묻힌다
      grep -vE '^\s*✓' "$WORK/$name.log" | tail -30
    else
      echo "  (출력이 없습니다 — 러너가 결과를 못 받았습니다)"
    fi
  done
fi

echo
FAILCNT=$((TOTAL - PASS))
if [ "$FAILCNT" = "0" ]; then
  echo "✅ $PASS/$TOTAL 통과 · ${elapsed}초"
  exit 0
fi
echo "❌ $FAILCNT/$TOTAL 실패 · ${elapsed}초 —$FAILED"
echo "   👤 하나만 다시: ./scripts/run-tests.sh $(echo $FAILED | awk '{print $1}')"
exit 1
