#!/usr/bin/env bash
# pick-cast.py 검증 — 화풍이 둘로 준 뒤 «3편에 1편» 이 실제로 나오는지.
#
# 🔴 왜 생겼나 (2026-09-04 · ADR-0273): 옛 「직전과 같으면 한 칸 민다」가 2종에서는
#    **강제 교대**가 되어 2편에 1편을 낸다. 사용자가 정한 비율이 조용히 틀어지는데
#    아무것도 안 터진다 — 그래서 기계로 잡는다.
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
t() { if [ "$2" = "ok" ]; then echo "  ✓ $1"; else echo "  ✗ $1 — $2"; FAIL=1; fi; }

OUT="$(for i in $(seq 1 60); do python3 scripts/pick-cast.py "시험슬러그$i" | awk '{print $1}'; done)"

echo "▶ 화풍 사전은 둘이다 (ADR-0273)"
BAD="$(echo "$OUT" | grep -cvE '^(2d|3d)$')"
t "2d·3d 외의 값이 안 나온다" "$([ "$BAD" = 0 ] && echo ok || echo "다른 값 ${BAD}건")"

echo "▶ 2D 가 기본이고 3D 는 3편에 1편"
N3="$(echo "$OUT" | grep -c '^3d$')"
# 60개 기대 20 — 해시 편차와 «직전» 되돌림을 감안해 12~28 을 통과로 본다.
t "3d 가 60개 중 14~26 개다 — 기대 20 (받음 $N3)" \
  "$([ "$N3" -ge 14 ] && [ "$N3" -le 26 ] && echo ok || echo "$N3 개")"
t "2d 가 3d 보다 많다 (기본이다)" \
  "$([ "$((60 - N3))" -gt "$N3" ] && echo ok || echo "2d $((60-N3)) ≤ 3d $N3")"

echo "▶ 같은 슬러그는 같은 값 (해시라 재현된다)"
A="$(python3 scripts/pick-cast.py 재현시험 | awk '{print $1}')"
B="$(python3 scripts/pick-cast.py 재현시험 | awk '{print $1}')"
t "두 번 불러도 같다 ($A)" "$([ "$A" = "$B" ] && echo ok || echo "$A vs $B")"

echo "▶ check-storyboard 와 사전이 같다 — 갈리면 룰렛이 준 값을 게이트가 반려한다"
# 🔴 두 파일 다 **정규식으로 CASTS 줄을 읽는다** — 한쪽만 파싱하면 그 쪽 형식이 바뀔 때
#    조용히 빈 문자열끼리 같아져 통과한다.
casts_of() { python3 -c "
import re,io,sys
s=io.open(sys.argv[1],encoding='utf-8').read()
m=re.search(r'^CASTS = \((.*?)\)', s, re.M)
print('' if not m else ','.join(x.strip().strip('\'\"') for x in m.group(1).split(',') if x.strip()))
" "$1"; }
P="$(casts_of scripts/pick-cast.py)"
C="$(casts_of scripts/check-storyboard.py)"
t "둘 다 값을 읽어냈다" "$([ -n "$P" ] && [ -n "$C" ] && echo ok || echo "pick='$P' check='$C'")"
t "pick-cast CASTS == check-storyboard CASTS ($P)" "$([ "$P" = "$C" ] && echo ok || echo "pick=$P check=$C")"

[ $FAIL -eq 0 ] && echo "✅ 전부 통과" || { echo "❌ 실패 있음"; exit 1; }
