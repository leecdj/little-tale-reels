#!/usr/bin/env bash
# Little Tale 마케팅 — 발행 배선 자격증명 점검 (ADR-0025)
#
# 사용법: ./scripts/check-keys.sh
#
# 무엇을 보나: .env 의 R2 5종 + Buffer 1종이 «실제로 통하는지»를 한 번에 확인한다.
#   ① 6개가 채워졌나            ② R2 에 실제로 올라가나
#   ③ 그 URL 이 «공개»로 열리나  ④ Buffer 키로 채널이 보이나
#
# 🔴 ③ 이 핵심이다. 버킷을 공개로 안 켜두면 업로드는 성공하고 «발행만» 조용히 실패한다 —
#    Buffer 는 예약 시점이 아니라 발행 시점에 URL 을 가지러 오므로, 그 실패는
#    하루 뒤 큐에서야 드러난다 (docs/EXTERNAL-FACTS.md).
#
# 🔴 값은 절대 출력하지 않는다. 있다/없다와 마지막 4글자만 보여준다.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; cd "$ROOT"

# .env 는 «비어 있는 값만» 채운다 — 셸에서 준 값이 이긴다 (publish-buffer.sh 와 같은 규율)
if [ -f .env ]; then
  while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in ''|'#'*) continue ;; esac
    case "$line" in *=*) ;; *) continue ;; esac
    k="${line%%=*}"; v="${line#*=}"
    case "$k" in ''|*[!A-Za-z0-9_]*) continue ;; esac
    v="${v%\"}"; v="${v#\"}"; v="${v%\'}"; v="${v#\'}"
    [ -n "${!k:-}" ] || export "$k=$v"
  done < .env
fi

FAIL=0
mask(){ [ -n "${1:-}" ] && printf '…%s' "$(printf '%s' "$1" | tail -c 4)" || printf '(비어 있음)'; }

echo "① 자격증명 6개"
for k in R2_ACCOUNT_ID R2_ACCESS_KEY_ID R2_SECRET_ACCESS_KEY R2_BUCKET R2_PUBLIC_BASE BUFFER_API_KEY; do
  v="${!k:-}"
  if [ -n "$v" ]; then printf '  ✅ %-22s %s\n' "$k" "$(mask "$v")"
  else                 printf '  ❌ %-22s 비어 있음\n' "$k"; FAIL=1; fi
done
# 🔴 «다 있어야 아무것도 안 본다» 로 짜면 안 된다. R2 만 늦게 붙이는 «부분 설정» 상태가
#    실제로 있고(2026-08-19), 그때 Buffer 키가 통하는지를 못 보면 확인할 방법이 없어진다.
#    있는 것은 있는 만큼 눌러 보고, 없는 것만 건너뛴다.
R2_OK=1
for k in R2_ACCOUNT_ID R2_ACCESS_KEY_ID R2_SECRET_ACCESS_KEY R2_BUCKET R2_PUBLIC_BASE; do
  [ -n "${!k:-}" ] || R2_OK=0
done

echo
if [ "$R2_OK" -eq 0 ]; then
  echo "② R2 업로드 + ③ 공개 확인 — 건너뜀 (R2 값이 아직 없습니다)"
  echo "   ⓘ 이미 Buffer 에 손으로 올린 편에는 R2 가 필요 없습니다."
  echo "     스크립트로 «새 편»을 꽂을 때부터 필요해요."
else
echo "② R2 업로드 + ③ 공개 확인"
TMPF="$(mktemp -t ltcheck).txt"; printf 'little-tale key check\n' > "$TMPF"
trap 'rm -f "$TMPF"' EXIT
if OUT="$(python3 scripts/upload-r2.py _keycheck "$TMPF" 2>&1)"; then
  echo "  ✅ 올라갔고 공개로 열립니다"
  echo "     $(printf '%s' "$OUT" | tail -1 | cut -f2)"
else
  echo "$OUT" | sed 's/^/  /'
  FAIL=1
fi
fi

echo
echo "④ Buffer 채널"
if [ -z "${BUFFER_API_KEY:-}" ]; then
  echo "  건너뜀 — BUFFER_API_KEY 가 아직 없습니다"
else
RES="$(curl -sS -X POST https://api.buffer.com \
  -H "Content-Type: application/json" -H "Authorization: Bearer $BUFFER_API_KEY" \
  --data '{"query":"query GetOrganizations { account { organizations { id } } }"}' 2>&1)"
ORG="$(printf '%s' "$RES" | jq -r '.data.account.organizations[0].id // empty' 2>/dev/null)"
if [ -z "$ORG" ]; then
  echo "  ❌ 조직 조회 실패: $(printf '%s' "$RES" | jq -r '.errors[0].message // .' 2>/dev/null | head -1)"
  echo "     → 키가 맞는지 확인하세요 (publish.buffer.com/settings/api)"
  FAIL=1
else
  CH="$(curl -sS -X POST https://api.buffer.com \
    -H "Content-Type: application/json" -H "Authorization: Bearer $BUFFER_API_KEY" \
    --data "$(jq -n --arg o "$ORG" '{query:("query GetChannels { channels(input: { organizationId: \"" + $o + "\" }) { id name displayName service } }")}')" 2>&1)"
  N="$(printf '%s' "$CH" | jq -r '.data.channels | length // 0' 2>/dev/null || echo 0)"
  if [ "${N:-0}" -gt 0 ]; then
    echo "  ✅ 연결된 채널 ${N}개"
    printf '%s' "$CH" | jq -r '.data.channels[] | "     · \(.service)  \(.displayName // .name)  → \(.id)"' 2>/dev/null
    printf '%s' "$CH" | jq -e '[.data.channels[] | select(.service|ascii_downcase|test("instagram"))] | length > 0' >/dev/null 2>&1 \
      && echo "  ✅ 인스타 채널이 있습니다 — publish-buffer.sh 가 자동으로 찾습니다" \
      || { echo "  ⚠️  인스타 채널이 없습니다 — buffer.com 에서 인스타를 연결하세요"; FAIL=1; }
  else
    echo "  ⚠️  연결된 채널이 없습니다 — buffer.com 에서 인스타를 연결하세요"; FAIL=1
  fi
fi
fi

echo
if [ "$FAIL" -eq 0 ]; then
  echo "✅ 전부 통과 — 이제 발행할 수 있습니다:"
  echo "   ./scripts/publish-buffer.sh output/drafts/2026-08-16-미워 --dry-run"
else
  echo "❌ 위의 ❌ 를 먼저 해결하세요."
fi
exit "$FAIL"
