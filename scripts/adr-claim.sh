#!/usr/bin/env bash
# ADR 번호를 하나 받는다 — **브랜치 도중에** 쓰는 자리.
#
# 🔴 왜 생겼나 (2026-09-02 실측 — 하루에 두 번 났다):
#   `branch-start.sh` 는 브랜치를 딸 때 번호를 하나 준다. 그런데 한 브랜치가 ADR 을 **둘
#   이상** 쓰는 일은 흔하고, 그때 받을 자리가 **없었다.** 그래서 사람이 `git log --all` 을
#   손으로 세고, 손 발급에는 예약이 안 붙는다.
#     · 세션 A 가 손으로 0169 를 골랐다 → 세션 B 도 branch-start 로 0169 를 받았다. 겹침.
#     · 🔴 그걸 고치던 세션이 0170 으로 옮기면서 **예약 장부를 안 봤다** — 0170 은 이미
#       다른 브랜치가 03:42 에 잡아 둔 번호였다. 한 시간 만에 같은 병이 재발했다.
#   **막기만 하고 길을 안 내면 사람은 생짜 명령으로 돌아간다** (CLAUDE.md §커밋 위생 8).
#   그래서 길을 냈다.
#
# 🔴 받은 번호는 **계속 당신 것**이다. 나중에 더 큰 번호가 생겨도 버리지 마라 —
#   필요한 건 «최댓값»이 아니라 «유일성»이다. 버리고 다시 세는 것이 사고의 시작이었다.
#
# 쓰는 법:
#   ./scripts/adr-claim.sh                      # 한 개
#   ./scripts/adr-claim.sh -n 3                 # 세 개 (한 브랜치가 여러 편 쓸 때)
#   ./scripts/adr-claim.sh --owner feat/무엇    # 주인 이름을 적는다 (기본: 지금 브랜치)
#   ./scripts/adr-claim.sh --list               # 지금 예약된 번호 보기
set -uo pipefail
cd "$(git rev-parse --show-toplevel)" || exit 1
. "$(git rev-parse --show-toplevel)/scripts/_adr_number.sh"

N=1; OWNER=""; LIST=0
while [ $# -gt 0 ]; do
  case "$1" in
    -n) N="${2:-1}"; shift 2 ;;
    --owner) OWNER="${2:-}"; shift 2 ;;
    --list) LIST=1; shift ;;
    -h|--help) sed -n '1,30p' "$0"; exit 0 ;;
    *) echo "❌ 모르는 인자: $1"; exit 1 ;;
  esac
done

RESV="$(lt_adr_resv_dir)"

if [ "$LIST" = "1" ]; then
  # 🔴 큰따옴표 안의 백틱은 «명령»으로 실행된다 — 여기서 실제로 터졌다. 홑따옴표로 쓴다.
  echo '▶ 로컬 예약 (.git/adr-reserved · 워크트리 공유 · 커밋 안 됨)'
  ls "$RESV" 2>/dev/null | tail -10 | while read -r n; do
    printf '   %s  %s\n' "$n" "$(cat "$RESV/$n" 2>/dev/null | tr '\t' ' ')"
  done
  echo "▶ 원격 예약 (refs/adr-claims/*)"
  git ls-remote origin 'refs/adr-claims/*' 2>/dev/null \
    | sed -n 's#.*refs/adr-claims/\([0-9]\{4\}\).*#   \1#p' | tail -10
  echo "▶ 실제로 쓰인 번호"
  ls docs/decisions/ 2>/dev/null | sed -n 's#^\([0-9]\{4\}\)-.*#   \1#p' | tail -5
  exit 0
fi

[ -n "$OWNER" ] || OWNER="$(git rev-parse --abbrev-ref HEAD 2>/dev/null || echo unknown)"

case "$N" in ''|*[!0-9]*) echo "❌ -n 은 숫자여야 합니다: $N"; exit 1 ;; esac
[ "$N" -ge 1 ] || { echo "❌ -n 은 1 이상이어야 합니다"; exit 1; }

GOT=""
i=0
while [ "$i" -lt "$N" ]; do
  num="$(lt_adr_claim "$OWNER")" || { echo "❌ 번호를 못 받았습니다"; exit 1; }
  GOT="$GOT $num"
  i=$((i + 1))
done

echo "✅ 받았습니다:$GOT   (주인: $OWNER)"
echo
echo "   🔴 이 번호는 **계속 당신 것**입니다. 나중에 더 큰 번호가 생겨도 버리지 마세요 —"
echo "      필요한 건 «최댓값»이 아니라 «유일성»입니다."
echo "   🔴 파일명·frontmatter \`adr:\`·H1 을 **셋 다** 이 번호로 맞추세요."
echo "      (셋이 갈리면 check-harness C7 이 잡습니다 — 2026-09-02 에 실제로 났습니다)"
