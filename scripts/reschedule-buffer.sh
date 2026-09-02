#!/usr/bin/env bash
# reschedule-buffer.sh — 큐에 있는 Buffer 게시물의 **예약 시각만** 옮긴다
#
# 🔴 왜 생겼나 (2026-09-02 실측): 슬롯을 **손으로** 골랐다가 겹쳤다.
#    `next-slot.py`(ADR-0185)가 있는 줄 모르고 큐 로그를 눈으로 세서 9/5 20:00 을 잡았는데
#    그 자리를 다른 편이 이미 먹고 있었다 — 같은 시각에 셋이 예약된 상태가 됐다.
#    그때 «시각만 고치는 길»이 파이프라인에 없었다: `publish-buffer.sh` 는 새로 만들고
#    `sync-buffer.sh` 는 **문안·미디어만** 고친다. 사람이 Buffer UI 로 끌어 옮기는 수밖에
#    없었고, 그건 «기계가 만든 사고를 사람이 손으로 치우는» 자리다.
#
# 사용법:
#   ./scripts/reschedule-buffer.sh <post_id> --at 2026-09-09T11:00:00.000Z
#   ./scripts/reschedule-buffer.sh <post_id> --at <시각> --dry-run
#
# 🔴 **보냈다가 아니라 «올라간 것»을 본다** (sync-buffer.sh 와 같은 규율). 보낸 뒤 되읽어
#    `dueAt` 이 실제로 그 값인지 대조하고, 다르면 실패로 죽는다.
# 🔴 **`editPost` 는 «준 것만 남기는» 뮤테이션이 아니다** — 2026-08-20 에 사용자가 UI 에서
#    캡션만 저장했더니 비디오가 통째로 날아갔다(sync-buffer.sh 머리말). 그래서 여기서도
#    지금 붙어 있는 text·assets·metadata 를 **먼저 읽어 그대로 되돌려 보낸다.**
#    시각만 바꾸는데 왜 전부 보내나 — 안 보내면 지워지기 때문이다.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
API="https://api.buffer.com"

if [ -f "$ROOT/.env" ] && [ -z "${LT_IGNORE_ENV_FILE:-}" ]; then
  while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in ''|'#'*) continue ;; esac
    case "$line" in *=*) ;; *) continue ;; esac
    k="${line%%=*}"; v="${line#*=}"
    case "$k" in ''|*[!A-Za-z0-9_]*) continue ;; esac
    v="${v%\"}"; v="${v#\"}"; v="${v%\'}"; v="${v#\'}"
    [ -n "${!k:-}" ] || export "$k=$v"
  done < "$ROOT/.env"
fi
[ -n "${BUFFER_API_KEY:-}" ] || { echo "❌ .env 에 BUFFER_API_KEY 가 없습니다"; exit 2; }

gql() {
  curl -sS -X POST "$API" -H "Content-Type: application/json" \
    -H "Authorization: Bearer $BUFFER_API_KEY" \
    --data "$(jq -n --arg q "$1" '{query:$q}')"
}
q() { printf '%s' "$1" | jq -Rs .; }

PID="${1:-}"; shift || true
AT=""; DRY=0
while [ $# -gt 0 ]; do
  case "$1" in
    --at) AT="${2:?--at 뒤에 시각이 필요합니다}"; shift 2 ;;
    --dry-run) DRY=1; shift ;;
    *) echo "❌ 모르는 인자: $1"; exit 2 ;;
  esac
done
[ -n "$PID" ] || { echo "❌ post_id 가 필요합니다 — ./scripts/reschedule-buffer.sh <post_id> --at <시각>"; exit 2; }
[ -n "$AT" ]  || { echo "❌ --at <ISO8601 UTC> 가 필요합니다 (예: 2026-09-09T11:00:00.000Z)"; exit 2; }
# 🔴 시각 모양을 **여기서** 막는다 — Buffer 가 이상한 값을 조용히 먹으면 큐가 틀어진다
case "$AT" in
  [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]T[0-9][0-9]:[0-9][0-9]:[0-9][0-9].[0-9][0-9][0-9]Z) ;;
  *) echo "❌ --at 은 2026-09-09T11:00:00.000Z 꼴이어야 합니다: $AT"; exit 2 ;;
esac

cur="$(gql "query { post(input:{id:$(q "$PID")}) {
  id text dueAt
  assets { __typename ... on ImageAsset { source } ... on VideoAsset { source } }
  metadata { ... on InstagramPostMetadata { type shouldShareToFeed firstComment } }
} }")"
err="$(printf '%s' "$cur" | jq -r '.errors[0].message // empty')"
[ -z "$err" ] || { echo "❌ 조회 실패: $err"; exit 1; }
was="$(printf '%s' "$cur" | jq -r '.data.post.dueAt // "-"')"
txt="$(printf '%s' "$cur" | jq -r '.data.post.text // ""')"
[ "$was" != "-" ] || { echo "❌ post $PID 를 못 찾았거나 예약 시각이 없습니다"; exit 1; }

echo "▶ $PID"
echo "   전: $was"
echo "   후: $AT"
printf '   문안 첫 줄: %s\n' "$(printf '%s' "$txt" | head -1)"
[ "$DRY" = 0 ] || { echo "── dry-run · 보내지 않았습니다"; exit 0; }

# 🔴 지금 붙어 있는 것을 **그대로 되돌려 보낸다** (안 보내면 지워진다 — 머리말 참고)
ig_type="$(printf '%s' "$cur" | jq -r '.data.post.metadata.type // "reel"')"
share="$(printf '%s' "$cur" | jq -r '.data.post.metadata.shouldShareToFeed // true')"
fc="$(printf '%s' "$cur" | jq -r '.data.post.metadata.firstComment // empty')"
fc_arg=""; [ -z "$fc" ] || fc_arg="
        firstComment: $(q "$fc")"
assets="$(printf '%s' "$cur" | jq -r '
  [.data.post.assets[]? |
    if .__typename == "VideoAsset" then "{ video: { url: \"" + .source + "\" } }"
    else "{ image: { url: \"" + .source + "\" } }" end] | join(", ")')"

res="$(gql "mutation {
  editPost(input: {
    id: $(q "$PID")
    text: $(q "$txt")
    dueAt: $(q "$AT")
    metadata: { instagram: { type: $ig_type, shouldShareToFeed: $share$fc_arg } }
    assets: [$assets]
  }) {
    ... on PostActionSuccess { post { id dueAt assets { __typename } } }
    ... on MutationError { message }
  } }")"
msg="$(printf '%s' "$res" | jq -r '.errors[0].message // .data.editPost.message // empty')"
[ -z "$msg" ] || { echo "❌ 거절: $msg"; exit 1; }

# 🔴 되읽어 대조 — «보냈다»가 아니라 «올라간 값»을 본다
got="$(printf '%s' "$res" | jq -r '.data.editPost.post.dueAt // ""')"
n_as="$(printf '%s' "$res" | jq '.data.editPost.post.assets | length')"
if [ "$got" != "$AT" ]; then
  echo "❌ 올라간 시각이 다릅니다 — 보낸 값 $AT · 저장된 값 ${got:-없음}"; exit 1
fi
[ "$n_as" -gt 0 ] || { echo "❌ 에셋이 0개가 됐습니다 — 미디어가 날아갔습니다"; exit 1; }
echo "   ✓ 저장 확인: $got · 에셋 ${n_as}개"

# 큐 로그의 그 줄도 같이 고친다 — 로그가 틀리면 next-slot.py 가 틀린 답을 준다
LOG="$ROOT/output/queued.log"
if [ -f "$LOG" ] && grep -q "$PID" "$LOG"; then
  python3 - "$LOG" "$PID" "$AT" <<'PY'
import sys
log, pid, at = sys.argv[1], sys.argv[2], sys.argv[3]
out = []
for line in open(log, encoding="utf-8"):
    f = line.rstrip("\n").split("\t")
    if len(f) >= 5 and f[3] == pid:
        f[4] = at
        line = "\t".join(f) + "\n"
    out.append(line)
open(log, "w", encoding="utf-8").writelines(out)
print("   ✓ output/queued.log 갱신")
PY
fi
echo "✅ 예약을 옮겼습니다 — https://publish.buffer.com/ 에서 확인하세요"
