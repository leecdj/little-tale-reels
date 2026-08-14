#!/usr/bin/env bash
# log-post.sh 동작 검증 (저장소 관례: 실행 기반, 프레임워크 없음)
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

t() { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi }

mkdir -p "$TMP/approved/2026-08-07-테스트편"
echo '{"type":"cardnews"}' > "$TMP/approved/2026-08-07-테스트편/meta.json"
mkdir -p "$TMP/approved/2026-08-07-안올린편"
echo '{"type":"reel"}' > "$TMP/approved/2026-08-07-안올린편/meta.json"
: > "$TMP/posted.log"

echo "── log-post.sh"
out=$(LT_OUTPUT_DIR="$TMP" ./scripts/log-post.sh 2026-08-07-테스트편 2026-08-15 2>&1)
t "기록이 남는다" "$(cat "$TMP/posted.log")" "2026-08-15.*2026-08-07-테스트편.*cardnews"

out=$(LT_OUTPUT_DIR="$TMP" ./scripts/log-post.sh 2026-08-07-테스트편 2026-08-15 2>&1)
t "같은 편을 두 번 기록하지 않는다" "$(wc -l < "$TMP/posted.log" | tr -d ' ')" "^1$"

out=$(LT_OUTPUT_DIR="$TMP" ./scripts/log-post.sh --list-unposted 2>&1)
t "미게시분만 나온다" "$out" "안올린편"
t "게시분은 안 나온다" "$(echo "$out" | grep -c 테스트편)" "^0$"

out=$(LT_OUTPUT_DIR="$TMP" ./scripts/log-post.sh 없는편 2026-08-15 2>&1); rc=$?
t "없는 슬러그는 실패한다" "$rc" "^[1-9]"

[ $FAIL -eq 0 ] && echo "전부 통과" || echo "실패 있음"
exit $FAIL
