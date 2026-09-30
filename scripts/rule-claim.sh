#!/usr/bin/env bash
# 검사 규칙 번호를 하나 받는다 — 새 규칙을 **심기 전에** 부르는 자리.
#
# 🔴 왜 생겼나: 규칙 번호를 손으로 세다가 2026-09-02 에 `S73`·`S74` 가 각각 **두 규칙**이
#   됐다(다른 브랜치가 같은 번호를 따로 심고 둘 다 머지됐다). 8월엔 `S61` 이 같은 병을
#   앓았고 **넉 달 가까이 아무도 못 봤다** — 시험이 번호를 grep 으로 재니 남의 시험이
#   내 증거가 됐기 때문이다. 근거·처방 전체는 ADR-0193.
#
# 쓰는 법:
#   ./scripts/rule-claim.sh S              # 대본 계약(check-storyboard.py) 규칙 하나
#   ./scripts/rule-claim.sh S -n 2         # 둘
#   ./scripts/rule-claim.sh R11            # 픽셀 규칙(check-render.py)
#   ./scripts/rule-claim.sh --list         # 지금 예약된 번호 보기
#   ./scripts/rule-claim.sh --backfill     # 🆕 실물에 있는데 예약이 없는 번호를 메운다
#                                          #    (`--backfill --dry-run` 이면 보기만)
#
# 접두어 ↔ 검사기 표는 `scripts/_rule_number.sh` 의 `lt_rule_file` 에 있다.
set -uo pipefail
cd "$(git rev-parse --show-toplevel)" || exit 1
. "$(git rev-parse --show-toplevel)/scripts/_rule_number.sh"

NS=""; N=1; OWNER=""; LIST=0; BACKFILL=0; DRY=""
while [ $# -gt 0 ]; do
  case "$1" in
    -n) N="${2:-1}"; shift 2 ;;
    --owner) OWNER="${2:-}"; shift 2 ;;
    --list) LIST=1; shift ;;
    --backfill) BACKFILL=1; shift ;;
    --dry-run) DRY="--dry-run"; shift ;;
    -h|--help) sed -n '1,22p' "$0"; exit 0 ;;
    -*) echo "❌ 모르는 인자: $1"; exit 1 ;;
    *) NS="$1"; shift ;;
  esac
done

# 🔴 메우기 — 예약 원장이 실물보다 뒤처지면 발급기가 남의 번호를 내준다 (ADR-0562).
#    `check-harness` **C19** 가 그 뒤처짐을 재고, 걸리면 여기로 보낸다.
if [ "$BACKFILL" = "1" ]; then
  lt_rule_backfill "$DRY"; exit $?
fi

if [ "$LIST" = "1" ]; then
  RESV="$(lt_rule_resv_dir)"
  echo '▶ 로컬 예약 (.git/rule-reserved · 워크트리 공유 · 커밋 안 됨)'
  ls "$RESV" 2>/dev/null | tail -20 | while read -r k; do
    printf '   %-8s %s\n' "$k" "$(cat "$RESV/$k" 2>/dev/null | tr '\t' ' ')"
  done
  echo '▶ 원격 예약 (refs/rule-claims/*)'
  git ls-remote origin 'refs/rule-claims/*' 2>/dev/null \
    | sed -n 's#.*refs/rule-claims/\([A-Z0-9]*\)/0*\([0-9]*\).*#   \1\2#p' | tail -20
  exit 0
fi

[ -n "$NS" ] || { echo "❌ 접두어를 주세요 — 예: ./scripts/rule-claim.sh S"; exit 1; }
FILE="$(lt_rule_file "$NS")"
[ -n "$FILE" ] || {
  echo "❌ 모르는 접두어 «$NS»."
  echo "   아는 접두어: S(대본) · P(프롬프트) · R11·R(렌더) · A·B·Q(캡션) · K(클립) · C(하네스)"
  echo "   새 검사기면 \`scripts/_rule_number.sh\` 의 lt_rule_file 에 한 줄 적으세요."
  exit 1; }

case "$N" in ''|*[!0-9]*) echo "❌ -n 은 숫자여야 합니다: $N"; exit 1 ;; esac
[ "$N" -ge 1 ] || { echo "❌ -n 은 1 이상이어야 합니다"; exit 1; }
[ -n "$OWNER" ] || OWNER="$(git rev-parse --abbrev-ref HEAD 2>/dev/null || echo unknown)"

GOT=""; i=0
while [ "$i" -lt "$N" ]; do
  num="$(lt_rule_claim "$NS" "$OWNER")" || { echo "❌ 번호를 못 받았습니다"; exit 1; }
  GOT="$GOT ${NS}${num}"
  i=$((i + 1))
done

echo "✅ 받았습니다:$GOT   (주인: $OWNER · 파일: $FILE)"
echo
echo "   🔴 이 번호는 **계속 당신 것**입니다. 더 큰 번호가 생겨도 버리지 마세요 —"
echo "      필요한 건 «최댓값»이 아니라 «유일성»입니다."
echo "   🔴 머리글을 \`# ── ${NS}NN. <제목> ── (신설일 · ADR-NNNN)\` 로 다세요."
echo "      제목이 있어야 check-harness C8 이 «같은 규칙의 둘째 강제 자리»와"
echo "      «남의 번호를 밟은 새 규칙»을 가릅니다."
