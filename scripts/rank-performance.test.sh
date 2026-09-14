#!/usr/bin/env bash
# rank-performance.py 짝 시험 — 정렬·범위(공개/삭제/전부)·«모름»표시만 본다.
#
# 🔴 히어독을 명령 치환 안에 넣지 않는다 (bash 3.2 · collect-ig-metrics.test.sh 머리말 참조).
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/lt-rank-test-$$-XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
PASS=0; FAIL=0
t() { if [ "$2" = "$3" ]; then PASS=$((PASS+1)); else FAIL=$((FAIL+1)); echo "❌ $1: 기대 [$3] 실제 [$2]"; fi; }

# 가짜 레포 한 채 — 스크립트는 자기 위치의 부모에서 data/insights 를 읽는다
mkdir -p "$WORK/scripts" "$WORK/data/insights"
cp "$HERE/rank-performance.py" "$WORK/scripts/"
w() { printf '%s' "$2" > "$WORK/data/insights/$1.json"; }
w big  '{"slug":"big","status":"live","views":5000,"reach":4000,"sends":4,"saves":20,"follows":30,"speaker":"parent","format":"F1","hook_formula":"never-knew","duration_sec":31.1}'
w small '{"slug":"small","status":"live","views":300,"reach":280,"sends":0,"saves":0,"speaker":"child","format":"F3","hook_formula":"myth-deny","duration_sec":42.1}'
w dead  '{"slug":"dead","status":"gone","views":1795,"reach":1705,"sends":3,"saves":4,"speaker":"child","format":"F3"}'
w plain '{"slug":"plain","views":10,"reach":9}'
# 🔴 `_` 로 시작하는 파일은 편이 아니다 — 계정 단위 실측(_account.json)이 섞이면 안 된다
w _account '{"snapshots":[{"period":"30d","profile_visits":130}]}'

OUT="$(python3 "$WORK/scripts/rank-performance.py")"
ALL="$(python3 "$WORK/scripts/rank-performance.py" --all)"
GONE="$(python3 "$WORK/scripts/rank-performance.py" --gone)"

rows() { grep -cE "[ ]$1\$"; }     # 그 슬러그로 끝나는 표 줄 수

t "기본은 공개 편 둘"       "$(echo "$OUT"  | grep -cE ' (big|small)$')" "2"
t "지워진 편은 기본에서 빠진다" "$(echo "$OUT"  | rows 'dead ⚰')" "0"
t "정렬은 조회 내림차순"     "$(echo "$OUT"  | awk '/ (big|small)$/{print $NF}' | head -1)" "big"
t "--all 은 지워진 판도"    "$(echo "$ALL"  | rows 'dead ⚰')" "1"
t "--all 은 네 편 다"       "$(echo "$ALL"  | grep -cE ' (big|small|dead ⚰|plain ⚰)$')" "4"
t "--gone 은 지워진 편만"   "$(echo "$GONE" | rows 'dead ⚰')" "1"
t "--gone 에 공개 편 없음"  "$(echo "$GONE" | grep -cE ' (big|small)$')" "0"
t "팔로우 없으면 «—»"       "$(echo "$OUT"  | awk '/ small$/{print $5}')" "—"
t "상태 칸 없는 옛 원장도 찍는다" "$(echo "$ALL" | rows 'plain ⚰')" "1"
t "_로 시작하는 파일은 편이 아니다" "$(echo "$ALL" | grep -c '_account')" "0"
t "«모름»이 0 이 아니라고 적는다" "$(echo "$OUT" | grep -c '빈칸은 «0» 이 아니라 «모름»')" "1"

echo "rank-performance.test.sh — 통과 $PASS · 실패 $FAIL"
[ "$FAIL" = 0 ]
