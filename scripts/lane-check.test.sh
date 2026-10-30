#!/usr/bin/env bash
# lane-check.sh 계약 시험. 계약: docs/lanes/2026-10-30-lane-check/착수.md
# 대상 경로는 LANE_CHECK 로 덮을 수 있다. bash 3.2 호환.
HERE="$(cd "$(dirname "$0")" && pwd)"
TARGET="${LANE_CHECK:-$HERE/lane-check.sh}"

if [ ! -f "$TARGET" ]; then
  echo "대상 없음: $TARGET" >&2
  exit 2
fi

WORK="$(mktemp -d "${TMPDIR:-/tmp}/lane-check-test.XXXXXX")" || exit 2
trap 'rm -rf "$WORK"' EXIT
PASS=0; FAIL=0

ok()  { PASS=$((PASS+1)); echo "  ok   $1"; }
bad() { FAIL=$((FAIL+1)); echo "  FAIL $1"; [ -n "$2" ] && echo "       $2"; return 0; }
# check <이름> <0이면 통과> [실패 시 설명]
check() { if [ "$2" = 0 ]; then ok "$1"; else bad "$1" "$3"; fi; }

G() { git -c core.quotepath=false -c user.name=t -c user.email=t@t -c commit.gpgsign=false "$@"; }

# 새 저장소를 만들고 그 안으로 들어간다. main 에 base 커밋, lane 브랜치에 서 있다.
newrepo() {
  R="$WORK/$1"; mkdir -p "$R"; cd "$R" || exit 2
  G init -q . >/dev/null 2>&1
  G checkout -q -b main 2>/dev/null
  mkdir -p scripts docs
  echo base > scripts/a.sh; echo base > docs/x.md
  G add -A; G commit -qm base
  BASE="$(G rev-parse HEAD)"
  G checkout -q -b lane
}
commitall() { G add -A; G commit -qm "$1"; }

# run <인자...> → OUT ERR RC LAST UNCHANGED (실행 전후 저장소 상태 비교)
run() {
  local before after
  before="$(G status --porcelain=v1 -uall; G rev-parse HEAD; G branch --list | sort)"
  bash "$TARGET" "$@" >"$WORK/out" 2>"$WORK/err"; RC=$?
  OUT="$(cat "$WORK/out")"; ERR="$(cat "$WORK/err")"
  LAST="$(tail -n 1 "$WORK/out")"
  after="$(G status --porcelain=v1 -uall; G rev-parse HEAD; G branch --list | sort)"
  if [ "$before" = "$after" ]; then UNCHANGED=0; else UNCHANGED=1; fi
}
has()   { printf '%s\n' "$1" | grep -qF -- "$2"; }
isrc()  { [ "$RC" = "$1" ]; echo $?; }
islast(){ [ "$LAST" = "$1" ]; echo $?; }
hasd()  { has "$1" "$2"; echo $?; }
hasnot(){ if has "$1" "$2"; then echo 1; else echo 0; fi; }

echo "== 허용 안만 바뀜"
newrepo t1
echo y >> scripts/a.sh; echo z > docs/new.md; commitall c1
run "$BASE" lane scripts/a.sh docs/
check "허용 안만 -> 종료 0" "$(isrc 0)" "rc=$RC err=$ERR"
check "마지막 줄 ✓ 허용 경로만 바뀜 (2개)" "$(islast "✓ 허용 경로만 바뀜 (2개)")" "last=[$LAST]"
check "stderr 비어 있음" "$([ -z "$ERR" ]; echo $?)" "err=$ERR"
check "작업 트리/HEAD/브랜치를 안 바꿈" "$UNCHANGED"

echo "== 허용 밖 있음"
newrepo t2
echo y >> scripts/a.sh; echo z > docs/new.md; echo w > outside.txt; commitall c1
run "$BASE" lane scripts/a.sh docs/
check "허용 밖 -> 종료 1" "$(isrc 1)" "rc=$RC"
check "stderr 에 ✗ outside.txt" "$(hasd "$ERR" "✗ outside.txt")" "err=$ERR"
check "허용 안 파일은 stderr 에 없음" "$(hasnot "$ERR" "scripts/a.sh")" "err=$ERR"
check "마지막 줄 ✗ 허용 밖 1개 / 전체 3개" "$(islast "✗ 허용 밖 1개 / 전체 3개")" "last=[$LAST]"
check "작업 트리/HEAD/브랜치를 안 바꿈" "$UNCHANGED"

echo "== 허용 밖 여러 개"
newrepo t2b
echo 1 > o1; mkdir -p deep; echo 2 > deep/o2; echo 3 > scripts/a.sh; commitall c1
run "$BASE" lane scripts/a.sh
check "종료 1" "$(isrc 1)" "rc=$RC"
check "stderr 에 ✗ o1" "$(hasd "$ERR" "✗ o1")" "err=$ERR"
check "stderr 에 ✗ deep/o2" "$(hasd "$ERR" "✗ deep/o2")" "err=$ERR"
check "마지막 줄 허용 밖 2개 / 전체 3개" "$(islast "✗ 허용 밖 2개 / 전체 3개")" "last=[$LAST]"

echo "== 디렉터리 허용은 끝 / 일 때만, 아래 전부"
newrepo t3
mkdir -p docs/sub/deep; echo a > docs/sub/deep/f.md; echo b > docs/top.md; commitall c1
run "$BASE" lane docs/
check "docs/ 가 깊은 하위까지 허용 -> 0" "$(isrc 0)" "rc=$RC err=$ERR"
check "마지막 줄 (2개)" "$(islast "✓ 허용 경로만 바뀜 (2개)")" "last=[$LAST]"
newrepo t3b
mkdir -p docs2; echo a > docs2/f.md; commitall c1
run "$BASE" lane docs/
check "docs/ 가 docs2/ 를 허용하지 않음 -> 1" "$(isrc 1)" "rc=$RC"

echo "== 파일 허용은 정확히 같은 파일만"
newrepo t4
echo b > scripts/a.sh.bak; commitall c1
run "$BASE" lane scripts/a.sh
check "a.sh 허용이 a.sh.bak 을 막음 -> 1" "$(isrc 1)" "rc=$RC"
check "stderr 에 ✗ scripts/a.sh.bak" "$(hasd "$ERR" "✗ scripts/a.sh.bak")" "err=$ERR"
newrepo t4b
mkdir -p scripts/a.sh.d; echo b > scripts/a.sh.d/x; commitall c1
run "$BASE" lane scripts/a.sh
check "a.sh 허용이 a.sh.d/x 도 막음 -> 1" "$(isrc 1)" "rc=$RC"

echo "== 한글 경로"
newrepo t5
mkdir -p "docs/lanes/한글폴더"; echo a > "docs/lanes/한글폴더/결과 파일.md"; commitall c1
run "$BASE" lane "docs/lanes/한글폴더/"
check "한글 디렉터리 허용 -> 0" "$(isrc 0)" "rc=$RC err=$ERR"
run "$BASE" lane "docs/lanes/한글폴더/결과 파일.md"
check "한글+공백 파일 정확 허용 -> 0" "$(isrc 0)" "rc=$RC err=$ERR"
run "$BASE" lane scripts/a.sh
check "허용 밖 한글 경로 -> 1" "$(isrc 1)" "rc=$RC"
check "stderr 에 한글 그대로" "$(hasd "$ERR" "✗ docs/lanes/한글폴더/결과 파일.md")" "err=$ERR"

echo "== 바뀐 파일 0개"
newrepo t6
run "$BASE" lane scripts/a.sh
check "0개 -> 종료 0" "$(isrc 0)" "rc=$RC err=$ERR"
check "마지막 줄 (0개)" "$(islast "✓ 허용 경로만 바뀜 (0개)")" "last=[$LAST]"

echo "== 사용법 오류"
newrepo t7
run
check "인자 0개 -> 2" "$(isrc 2)" "rc=$RC"
run "$BASE" lane
check "인자 2개 -> 2" "$(isrc 2)" "rc=$RC"
check "사용법 메시지는 stderr" "$([ -n "$ERR" ]; echo $?)"
check "사용법 오류 시 stdout 에 ✓ 없음" "$(hasnot "$OUT" "✓")" "out=$OUT"
run "no-such-commit-xyz" lane scripts/a.sh
check "안 풀리는 기준 -> 2" "$(isrc 2)" "rc=$RC"
check "안 풀리는 기준 메시지 stderr" "$([ -n "$ERR" ]; echo $?)"
run "$BASE" no-such-branch-xyz scripts/a.sh
check "안 풀리는 칸브랜치 -> 2" "$(isrc 2)" "rc=$RC"
TREE="$(G rev-parse 'HEAD^{tree}')"
run "$TREE" lane scripts/a.sh
check "커밋이 아닌 객체(트리) -> 2" "$(isrc 2)" "rc=$RC"

echo "== 세 점 diff: 기준 뒤 main 에만 생긴 파일은 바뀐 파일이 아님"
newrepo t8
echo ok >> scripts/a.sh; commitall lanework
G checkout -q main
echo m > main-only.txt; mkdir -p other; echo m > other/m.md; commitall mainwork
G checkout -q lane
run "$BASE" lane scripts/a.sh
check "기준 뒤 main 쪽 파일 무시 -> 0" "$(isrc 0)" "rc=$RC err=$ERR"
check "마지막 줄 (1개)" "$(islast "✓ 허용 경로만 바뀜 (1개)")" "last=[$LAST]"
run main lane scripts/a.sh
check "기준을 앞서간 main 으로 줘도 merge-base 기준 -> 0" "$(isrc 0)" "rc=$RC err=$ERR"
G checkout -q main
run "$BASE" lane scripts/a.sh
check "다른 브랜치(main)에 서 있어도 -> 0" "$(isrc 0)" "rc=$RC err=$ERR"

echo "== 삭제도 바뀐 파일"
newrepo t9
G rm -q docs/x.md; commitall del
run "$BASE" lane scripts/a.sh
check "삭제된 허용 밖 파일 -> 1" "$(isrc 1)" "rc=$RC"
check "stderr 에 ✗ docs/x.md" "$(hasd "$ERR" "✗ docs/x.md")" "err=$ERR"

echo
if [ "$((PASS+FAIL))" = 0 ]; then
  echo "단언 0개 - 실패로 친다" >&2
  FAIL=1
fi
echo "통과 $PASS · 실패 $FAIL"
if [ "$FAIL" = 0 ]; then exit 0; else exit 1; fi
