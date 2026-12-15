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
w big  '{"slug":"big","status":"live","views":5000,"reach":4000,"sends":4,"saves":20,"follows":30,"profile_visits":200,"speaker":"parent","format":"F1","stance":"correct-parent","hook_formula":"never-knew","duration_sec":31.1,"avg_watch_sec":15.55}'
# 🔴 **캡처(hand)가 기계보다 나중이면 캡처가 표에 선다** (ADR-0439 기계 2).
#    최상위는 Buffer 06:30 값(도달 N)이고 hand 는 20:50 캡처(도달 N · 팔로우 N)다.
#    옛 판은 `measured_at`(= 수집기를 돌린 시각 · 늘 최신)으로 견줘 **캡처가 언제나 졌고**,
#    팔로우만 캡처에서 가져와 팔/도달이 10배 부풀었다.
w handy '{"slug":"handy","status":"live","views":120,"reach":100,"sends":1,"saves":1,"speaker":"child","format":"F1","stance":"defend-child","duration_sec":20,"measured_at":"2026-09-19T20:56+09:00","attempts":[{"metrics_at":"2026-09-19T06:30+09:00"}],"hand":{"views":1200,"reach":1000,"sends":9,"saves":7,"avg_watch_sec":10,"follows":5,"measured_at":"2026-09-19T20:50+09:00"}}'
# 🔴 **방문은 캡처(20:50)인데 도달은 Buffer(06:30)인 짝** — 2026-09-19 에 팔/도달이 6~26배
#    부풀었던 그 자리다. 방문 쪽도 같은 자를 대야 한다(2026-10-12 신설).
w small '{"slug":"small","status":"live","views":300,"reach":280,"sends":0,"saves":0,"speaker":"child","format":"F3","hook_formula":"myth-deny","duration_sec":42.1,"hand":{"profile_visits":50,"measured_at":"2026-09-19T20:50+09:00"}}'
w dead  '{"slug":"dead","status":"gone","views":1795,"reach":1705,"sends":3,"saves":4,"speaker":"child","format":"F3"}'
# 🔴 방문은 있는데 **도달이 없는** 자리 — 0 으로 나누면 터진다 (2026-10-12 신설)
w plain '{"slug":"plain","views":10,"profile_visits":3}'
# 🔴 `_` 로 시작하는 파일은 편이 아니다 — 계정 단위 실측(_account.json)이 섞이면 안 된다
w _account '{"snapshots":[{"period":"30d","profile_visits":130}]}'
# 🔴 변수별 중앙값(--by · 2026-10-16 · Content OS G5) — payoff_wording 5편(표본 참) · hook 2편(«모름») · 변수 없는 편은 (없음)
for i in 1 2 3 4 5; do r=$((i*1000)); [ "$i" -eq 3 ] && r=3140
  w "v$i" "{\"slug\":\"v$i\",\"status\":\"live\",\"views\":$((r+100)),\"reach\":$r,\"sends\":10,\"saves\":5,\"test_variable\":\"payoff_wording\",\"format\":\"F2\"}"
done
w h1 '{"slug":"h1","status":"live","views":900,"reach":800,"sends":2,"saves":1,"test_variable":"hook","format":"F1"}'
w h2 '{"slug":"h2","status":"live","views":700,"reach":600,"sends":1,"saves":0,"test_variable":"hook","format":"F1"}'

OUT="$(python3 "$WORK/scripts/rank-performance.py")"
ALL="$(python3 "$WORK/scripts/rank-performance.py" --all)"
GONE="$(python3 "$WORK/scripts/rank-performance.py" --gone)"

rows() { grep -cE "[ ]$1\$"; }     # 그 슬러그로 끝나는 표 줄 수

t "기본은 공개 편 셋"       "$(echo "$OUT"  | grep -cE ' (big|small|handy)$')" "3"
t "지워진 편은 기본에서 빠진다" "$(echo "$OUT"  | rows 'dead ⚰')" "0"
t "정렬은 조회 내림차순"     "$(echo "$OUT"  | awk '/ (big|small)$/{print $NF}' | head -1)" "big"
t "--all 은 지워진 판도"    "$(echo "$ALL"  | rows 'dead ⚰')" "1"
t "--all 은 다섯 편 다"     "$(echo "$ALL"  | grep -cE ' (big|small|handy|dead ⚰|plain ⚰)$')" "5"
t "--gone 은 지워진 편만"   "$(echo "$GONE" | rows 'dead ⚰')" "1"
t "--gone 에 공개 편 없음"  "$(echo "$GONE" | grep -cE ' (big|small|handy)$')" "0"
# 🔴 칸 위치로 읽는다 — 관문 셋을 세우며 칸이 늘었다(ADR-0439 D1). 지금 순서:
#    $1조회 $2도달 $3공유 $4공유율 $5저장 $6체류 $7평균 $8팔로우 $9팔/도달
# 🔴 2026-10-12: 방문 칸 둘이 앞에 끼면서 팔로우가 $8 → $10 으로 밀렸다. 옛 위치($8)는
#    새 방문 칸을 가리켰고 **둘 다 «—» 라 시험이 조용히 통과**했다 — 헛도는 게이트다.
t "팔로우 없으면 «—»"       "$(echo "$OUT"  | awk '/ small$/{print $10}')" "—"
t "세 관문 머리글이 선다"    "$(echo "$OUT"  | grep -c '①도달.*②체류.*③팔로우')" "1"
t "체류는 평균÷길이다"       "$(echo "$OUT"  | awk '/ big$/{print $6}')" "50%"
t "캡처가 나중이면 캡처가 선다"  "$(echo "$OUT"  | awk '/ handy$/{print $2}')" "1000"
t "팔/도달은 같은 시각끼리"     "$(echo "$OUT"  | awk '/ handy$/{print $11}')" "0.50%"
t "제목이 드는 편이 표에 선다"  "$(echo "$OUT"  | awk '/ handy$/{print $12}')" "아이"
t "상태 칸 없는 옛 원장도 찍는다" "$(echo "$ALL" | rows 'plain ⚰')" "1"

# --by <칸> — 변수별 중앙값 (표본 5 미만은 모름 · 칸이 비면 (없음))
BY="$(python3 "$WORK/scripts/rank-performance.py" --by test_variable)"
t "변수별 — payoff_wording n=5 · 도달 중앙 3,140" "$(echo "$BY" | awk '/^ *payoff_wording/{print $2, $3}')" "5 3,140"
t "변수별 — hook n=2 는 «모름»"                  "$(echo "$BY" | awk '/^ *hook /{print $2, $3}')" "2 모름"
t "변수별 — 변수 없는 편은 (없음) 한 묶음"        "$(echo "$BY" | grep -c '(없음)')" "1"
t "변수별 — 편별 표는 안 찍는다"                  "$(echo "$BY" | grep -cE ' (big|small|handy)$')" "0"
RC=0; python3 "$WORK/scripts/rank-performance.py" --by bogus >/dev/null 2>&1 || RC=$?
t "--by 모르는 칸은 종료 2" "$RC" "2"
t "_로 시작하는 파일은 편이 아니다" "$(echo "$ALL" | grep -c '_account')" "0"
t "«모름»이 0 이 아니라고 적는다" "$(echo "$OUT" | grep -c '빈칸은 «0» 이 아니라 «모름»')" "1"
# 🔴 **프로필 방문은 릴스와 제품 사이의 유일한 다리다** (2026-10-12 · 설계서 §6).
#    캡션엔 링크를 못 걸어 «릴스별 클릭»은 못 잰다 — 쇠사슬을 둘로 끊어 여기서 앞 토막을 잰다.
#    칸이 **안 보이면 아무도 안 채운다**(실측: 63편 중 0건).
t "방문 칸 머리글이 선다"      "$(echo "$OUT" | grep -c '방문.*방/도달')" "1"
t "방문은 그 편 값이 선다"     "$(echo "$OUT" | awk '/ big$/{print $8}')" "200"
t "방/도달은 방문÷도달"        "$(echo "$OUT" | awk '/ big$/{print $9}')" "5.00%"
t "방문이 없으면 «모름»"       "$(echo "$OUT" | awk '/ handy$/{print $8}')" "—"
t "도달이 없으면 비율은 «모름»" "$(echo "$ALL" | awk '/ plain ⚰$/{print $9}')" "—"
# 🔴 방문은 캡처인데 도달이 Buffer 면 **나누지 않는다** — 팔/도달이 쓰는 그 자다
t "섞인 시각의 방/도달은 «모름»"  "$(echo "$OUT" | awk '/ small$/{print $9}')" "—"
t "그래도 방문 수는 찍는다"       "$(echo "$OUT" | awk '/ small$/{print $8}')" "50"

echo "rank-performance.test.sh — 통과 $PASS · 실패 $FAIL"
[ "$FAIL" = 0 ]
