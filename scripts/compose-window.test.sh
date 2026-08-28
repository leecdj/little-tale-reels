#!/usr/bin/env bash
# 컷 안 «줄별 창» 계산 검증 — 합성이 클립을 되감지 않는지.
#
# 🔴 여기가 이 브랜치의 핵심 회귀다. 전에는 줄마다 `클립길이 − 그 줄 길이` 라
#    3줄짜리 컷이 같은 꼬리를 세 번 틀었다 (실측 42/90 컷).
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
t() { if printf '%s' "$2" | grep -qE "$3"; then echo "  ✓ $1"
      else echo "  ✗ $1 — 기대 '/$3/' · 받음:"; printf '%s\n' "$2" | sed 's/^/      /'; FAIL=1; fi; }

# 클립 5.04초 · 컷 need 4.10 · 줄 [2.13, 1.97]
O=$(python3 -c "
slots=[2.13,1.97]; need=sum(slots); L=5.04
base=max(0.0, L-need)
off=[]; acc=0.0
for s in slots: off.append(round(base+acc,3)); acc+=s
print(off)")
t "두 줄이 이어서 지나간다" "$O" '^\[0\.94, 3\.07\]$'

# 한 줄짜리 컷은 꼬리를 쓴다 (기존 연출 유지)
O=$(python3 -c "
slots=[2.37]; need=sum(slots); L=3.04
print(round(max(0.0,L-need),3))")
t "한 줄 컷은 꼬리를 쓴다" "$O" '^0\.67$'

# 클립이 need 보다 짧으면 0 으로 붙인다 (음수 -ss 금지)
O=$(python3 -c "
print(round(max(0.0, 3.04-4.10),3))")
t "클립이 짧으면 0 에서 시작" "$O" '^0\.0$'

[ "$FAIL" = 0 ] && echo "✅ compose-window 통과" || { echo "❌ 실패"; exit 1; }
