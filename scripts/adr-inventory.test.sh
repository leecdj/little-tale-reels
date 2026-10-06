#!/usr/bin/env bash
# 재고는 판정하지 않는다 — auto-keep 과 read 둘뿐이고, 0266 은 read 다 (인용 0 ≠ 죽음).
set -u
cd "$(git rev-parse --show-toplevel)" || exit 1
FAIL=0
t() { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi; }
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT

OUT="$(python3 scripts/adr-inventory.py --out "$TMP/inv.tsv" --summary 2>&1)"; RC=$?
t "exit 0" "$RC" "^0$"
N_ADR="$(ls docs/decisions/[0-9]*.md | wc -l | tr -d ' ')"
N_ROWS="$(awk -F'\t' 'NR>1 && $1=="adr"' "$TMP/inv.tsv" | wc -l | tr -d ' ')"
t "활성 ADR 수 = adr 행 수 ($N_ADR)" "$N_ROWS" "^${N_ADR}$"
t "provisional 어휘는 둘뿐" "$(awk -F'\t' 'NR>1{print $NF}' "$TMP/inv.tsv" | sort -u | tr '\n' ' ')" "^auto-keep read $"
t "0266 은 read — 아무도 번호로 안 불러도 자동 보관 칸은 없다" "$(awk -F'\t' '$2=="0266"{print $NF}' "$TMP/inv.tsv")" "^read$"
t "0035 는 auto-keep — 커널이 가리킨다" "$(awk -F'\t' '$2=="0035"{print $NF}' "$TMP/inv.tsv")" "^auto-keep$"
t "빈 id 없음" "$(awk -F'\t' 'NR>1 && $2==""' "$TMP/inv.tsv" | wc -l | tr -d ' ')" "^0$"
t "doc 행 있음" "$(awk -F'\t' '$1=="doc"' "$TMP/inv.tsv" | wc -l | tr -d ' ')" "^[1-9][0-9]*$"
t "audit 행 있음" "$(awk -F'\t' '$1=="audit"' "$TMP/inv.tsv" | wc -l | tr -d ' ')" "^[1-9][0-9]*$"
# 🔴 이 줄이 바로 그 함정이다 — **이 시험 파일 자신이** `PERSONA.md` 를 이름으로 부른다.
#    커밋 전엔 untracked 라 git ls-files 에 없어서 통과했고, 커밋하자 «코드가 부르는
#    문서»로 세어져 auto-keep 이 됐다. 시험은 계약이 아니라 **예시**다 — 안 센다.
t "PERSONA.md 는 read (인용 0)" "$(awk -F'\t' '$2=="PERSONA.md"{print $NF}' "$TMP/inv.tsv")" "^read$"
t "PERSONA.md 를 코드가 부른다고 안 센다 (시험 파일은 층이 아니다)" "$(awk -F'\t' '$2=="PERSONA.md"{print $10}' "$TMP/inv.tsv")" "^0$"
# I7 — 문서 이름 맞추기가 «경계 없는 부분문자열»이면 CTA-VARIANTS 가 REEL-CTA-VARIANTS 의
#      인용을 가로챈다. 실측: by_skill 3 인데 글자까지 맞는 인용은 하나였다.
t "I7: CTA-VARIANTS.md 가 REEL-CTA-VARIANTS 의 인용을 안 가로챈다" "$(awk -F'\t' '$2=="CTA-VARIANTS.md"{print $9+$10}' "$TMP/inv.tsv")" "^[01]$"
# I6 — 네 번째 자기참조: 이 다이어트 묶음의 산출물이 «문서가 부른다»로 세어지면,
#      그 자의 대표 예시인 0266 의 신호(only_archived)가 뒤집힌다.
t "I6: 다이어트 묶음이 인용자로 안 세어진다 (0266 의 by_doc)" "$(awk -F'\t' '$2=="0266"{print $11}' "$TMP/inv.tsv")" "^0$"
t "요약이 세 종류를 찍는다" "$OUT" "^adr .*auto-keep"
[ "$FAIL" = 0 ] && echo "✅ adr-inventory" || { echo "❌ adr-inventory"; exit 1; }
