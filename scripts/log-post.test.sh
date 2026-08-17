#!/usr/bin/env bash
# log-post.sh 동작 검증 (저장소 관례: 실행 기반, 프레임워크 없음)
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

t() { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi }

# mk_edition <슬러그> <타입> — 완료(slide-0.png · slides.json · caption.txt 3종 전부) 승인본을 만든다
mk_edition() {
  local d="$TMP/approved/$1"
  mkdir -p "$d"
  printf '{"type":"%s"}' "$2" > "$d/meta.json"
  : > "$d/slide-0.png"
  echo '[]' > "$d/slides.json"
  echo '캡션' > "$d/caption.txt"
}

mk_edition 2026-08-07-테스트편 cardnews
mk_edition 2026-08-07-안올린편 reel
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

# R16 — 탭 완성이 붙인 trailing slash(`슬러그/`)도 basename으로 정규화돼 같은 항목으로 잡혀야 한다.
# 위에서 이미 2026-08-07-테스트편이 기록됐으니, slash가 붙어도 "이미 기록됨"으로 처리되고
# 줄 수가 늘지 않아야 한다.
BEFORE_LINES=$(wc -l < "$TMP/posted.log" | tr -d ' ')
out=$(LT_OUTPUT_DIR="$TMP" ./scripts/log-post.sh 2026-08-07-테스트편/ 2026-08-15 2>&1)
t "trailing slash는 이미 기록됨으로 처리된다" "$out" "이미 기록"
t "trailing slash가 중복 줄을 만들지 않는다" "$(wc -l < "$TMP/posted.log" | tr -d ' ')" "^${BEFORE_LINES}\$"

# R15 — 4열 스키마(날짜 · 슬러그 · 타입 · 게시ID). 수동 게시는 게시ID가 빈칸이라
# 필드 자체는 3개(탭 2개)만 채워지지만 구분자는 4열 모양(끝에 탭 하나 더)이어야 한다.
LINE="$(grep "	2026-08-07-테스트편	" "$TMP/posted.log")"
t "4열 모양(필드 3개 + 끝 빈 게시ID)" "$LINE" "^2026-08-15	2026-08-07-테스트편	cardnews	$"

# LESSONS.md §2 — caption.txt가 빠진 폴더는 완료로 치지 않는다 (3종 전부 있어야 한다).
mkdir -p "$TMP/approved/2026-08-07-미완성편"
echo '{"type":"cardnews"}' > "$TMP/approved/2026-08-07-미완성편/meta.json"
: > "$TMP/approved/2026-08-07-미완성편/slide-0.png"
echo '[]' > "$TMP/approved/2026-08-07-미완성편/slides.json"
# caption.txt 는 일부러 빠뜨린다
out=$(LT_OUTPUT_DIR="$TMP" ./scripts/log-post.sh 2026-08-07-미완성편 2026-08-15 2>&1); rc=$?
t "caption.txt 없는 폴더는 실패한다" "$rc" "^[1-9]"
t "caption.txt 없는 폴더는 기록되지 않는다" "$(grep -c 미완성편 "$TMP/posted.log")" "^0$"

[ $FAIL -eq 0 ] && echo "전부 통과" || echo "실패 있음"
exit $FAIL
