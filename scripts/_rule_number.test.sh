#!/usr/bin/env bash
# _rule_number.sh 동작 검증 — **이미 쓰이는 번호를 안 내주는가.**
#
# 🔴 이 시험이 증명해야 하는 것은 하나다 (2026-09-30 실측 · ADR-0562):
#    `./scripts/rule-claim.sh C` 를 두 번 불렀더니 **C13·C14** 가 나왔는데
#    둘 다 `docs/SCORECARD.md` 가 이미 쓰는 번호였다. ADR-0193 이 막으려던 사고를
#    **ADR-0193 을 구현한 도구가 스스로** 만들고 있었다.
#
# 🔴 그래서 여기서는 «실물»을 **독립 구현**으로 다시 센다 — `_rule_number.sh` 의
#    정규식을 빌려 쓰면 그 정규식이 틀렸을 때 양쪽이 같이 틀리고 시험은 초록이다.
#    (그게 ADR-0193 이 말한 「남의 시험이 내 규칙의 증거가 된다」의 시험판이다.)
#
# 🔴 고치기 전 판으로 돌려 **정말 빨간지** 보는 법:
#      git show <고치기전>:scripts/_rule_number.sh > /tmp/old.sh
#      LT_RULE_NUMBER_SH=/tmp/old.sh bash scripts/_rule_number.test.sh
#    2026-09-30 실측: C(18>14) · K(97>3) · R(40>11) 셋이 빨갛다.
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
t() { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi; }
ok() { if [ "$2" = "1" ]; then echo "  ✓ $1"; else echo "  ✗ $1 — $3"; FAIL=1; fi; }

. "${LT_RULE_NUMBER_SH:-scripts/_rule_number.sh}"

NSLIST="S P R11 R C A B Q K E"

# ── 실물 최댓값을 **독립 구현**으로 센다 ───────────────────────────
#   ⓐ 코드: 검사기 머리글  `# ── S77. 제목`     (scripts 아래 전부 · _archive 포함)
#   ⓑ 문서: 원장 정의 행   `| **C12** | …`      (docs 아래 전부)
#   🔴 ⓑ 는 표의 **첫 칸**만 본다. 본문 인용을 세면 아무 토큰이 번호를 태운다.
real_max() {                             # $1=접두어
  local ns="$1" a b
  a=$(grep -rhoE "^[[:space:]]*#[[:space:]]*──[[:space:]]*${ns}-?[0-9]{1,3}[.-]" \
        --include='*.py' scripts 2>/dev/null \
      | grep -oE "${ns}-?[0-9]{1,3}" | sed "s/^${ns}-\{0,1\}//" | sort -n | tail -1)
  b=$(grep -rhoE "^\|[[:space:]]*\*{0,2}\`?${ns}-?[0-9]{1,3}\`?\*{0,2}[[:space:]]*\|" \
        --include='*.md' docs 2>/dev/null \
      | grep -oE "${ns}-?[0-9]{1,3}" | sed "s/^${ns}-\{0,1\}//" | sort -n | tail -1)
  echo $(( ${a:-0} > ${b:-0} ? ${a:-0} : ${b:-0} ))
}

echo "▶ 이 시험이 헛돌지 않는가 — 실물을 정말 읽었나"
SEEN=0
for ns in $NSLIST; do [ "$(real_max "$ns")" -gt 0 ] && SEEN=$((SEEN + 1)); done
ok "접두어 $SEEN/10 에서 실물 번호를 읽었다" \
   "$([ "$SEEN" -ge 8 ] && echo 1 || echo 0)" \
   "$SEEN 개밖에 못 읽었다 — 머리글·표 표기가 바뀌었는지 real_max 를 보라"
C_REAL="$(real_max C)"
ok "C 의 실물 최댓값이 18 이상이다 (SCORECARD 이식 규칙 원장)" \
   "$([ "$C_REAL" -ge 18 ] && echo 1 || echo 0)" \
   "C 실물=$C_REAL — 원장이 줄었으면 아래 판정이 무의미해진다"

echo "▶ 🔴 발급기는 «실물»에 못 미치면 안 된다 (ADR-0562)"
for ns in $NSLIST; do
  R="$(real_max "$ns")"; K="$(lt_rule_known_max "$ns")"
  ok "$ns: 발급 최댓값 $K ≥ 실물 $R" \
     "$([ "$K" -ge "$R" ] && echo 1 || echo 0)" \
     "🔴 ${ns}$((K + 1)) 부터 내주는데 ${ns}${R} 까지 이미 쓰인다 — 다음 발급이 남의 번호다"
done

echo "▶ 되돌아본 사고 — C13·C14 를 다시 내주지 않는가"
t "C 다음 번호가 19 이상" "$(( $(lt_rule_known_max C) + 1 ))" "^(19|[2-9][0-9]|[0-9]{3})$"

echo "▶ 예약 장부는 여전히 산다"
RESV="$(lt_rule_resv_dir)"; mkdir -p "$RESV"
BEFORE="$(lt_rule_known_max S)"
printf 'test\t%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" > "$RESV/S-996"
t "로컬 예약을 센다 (커밋 전이어도)" "$(lt_rule_known_max S)" "^996$"
rm -f "$RESV/S-996"
t "예약을 지우면 되돌아온다"         "$(lt_rule_known_max S)" "^$BEFORE$"
t "원격 예약도 본다"                 "$(cat scripts/_rule_number.sh)" "refs/rule-claims"
t "모든 브랜치 끝을 본다"            "$(cat scripts/_rule_number.sh)" "for-each-ref"
t "모르는 접두어는 거부한다"         "$(lt_rule_claim ZZ test 2>&1)" "모르는 접두어"

echo "▶ 뽑개 — 문서 정의 행은 세고 본문 인용은 안 센다"
t "표 첫 칸 «| **C18** |» 을 센다"   "$(printf '| **C18** | HYPOTHESIS |\n' | lt_rule_nums_in C)" "^18$"
t "표 첫 칸 «| K97 |» 을 센다"       "$(printf '| K97 | 어떤 교훈 |\n' | lt_rule_nums_in K)" "^97$"
t "본문 인용 «C12·C14 는» 은 안 센다" "$(printf 'C12·C14 는 팔로우를 키운다\n' | lt_rule_nums_in C | tr -d '\n')" "^$"
t "머리글 «# ── S121.» 을 센다"      "$(printf '# ── S121. 제목 ──\n' | lt_rule_nums_in S)" "^121$"

[ "$FAIL" = "0" ] && echo "✅ 규칙 번호 발급 계약 통과" || echo "❌ 실패"
exit "$FAIL"
