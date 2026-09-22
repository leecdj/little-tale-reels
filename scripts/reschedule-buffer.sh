#!/usr/bin/env bash
# Little Tale — 이미 큐에 있는 Buffer 예약본의 «시각만» 옮긴다.
#
# 사용법:
#   ./scripts/reschedule-buffer.sh <post_id> <ISO8601 UTC>
#   ./scripts/reschedule-buffer.sh <post_id> <ISO8601 UTC> --dry-run
#
# 🔴 왜 따로 있나 (2026-09-22 신설): `sync-buffer.sh` 는 «폴더가 진실»이라 문안과
#    에셋을 폴더 것으로 덮는다. 자리만 옮기고 싶을 때 그걸 쓰면 사람이 Buffer 화면에서
#    손본 문구가 조용히 되돌아간다. 여기는 **지금 올라가 있는 것을 그대로 되실어** 보내고
#    `dueAt` 한 칸만 바꾼다.
#
# 🔴 `editPost` 는 병합이 아니라 **교체**다 — text·assets·metadata 를 같이 안 보내면
#    지워진다(2026-08-20 실측: 캡션만 고쳤다가 영상 2편이 날아갔다). 그래서 먼저 읽는다.
#
# 🔴 `mode: customScheduled` 를 같이 줘야 `dueAt` 이 먹는다. 안 주면 Buffer 가 큐 규칙으로
#    자리를 정하고 **보낸 시각을 조용히 무시한다** — 2026-09-22 에 그렇게 두 번 헛돌았다
#    (거절도 경고도 없이 응답의 dueAt 이 옛 값이었다). `publish-buffer.sh` 389줄과 같은 처리다.
#
# 🔴 옮긴 뒤의 값은 «그 순간의 값»이지 약속이 아니다. 사람이 Buffer 화면에서 다시
#    옮기거나 발행할 수 있다(2026-09-21 실측). 이 스크립트는 보낸 직후 한 번만 되읽고,
#    그 뒤를 감시하지 않는다.
set -euo pipefail

PID="${1:-}"; AT="${2:-}"; MODE="${3:-}"
[ -n "$PID" ] && [ -n "$AT" ] || { sed -n '3,8p' "$0"; exit 2; }

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
API="https://api.buffer.com"
if [ -f "$ROOT/.env" ]; then
  while IFS= read -r line; do
    case "$line" in BUFFER_API_KEY=*) export BUFFER_API_KEY="${line#BUFFER_API_KEY=}";; esac
  done < "$ROOT/.env"
fi
[ -n "${BUFFER_API_KEY:-}" ] || { echo "❌ .env 에 BUFFER_API_KEY 가 없습니다"; exit 2; }

gql() {
  curl -sS -X POST "$API" -H "Content-Type: application/json" \
    -H "Authorization: Bearer $BUFFER_API_KEY" --data "$(jq -n --arg q "$1" '{query:$q}')"
}
q() { printf '%s' "$1" | jq -Rs .; }

cur="$(gql "query { post(input:{id:\"$PID\"}) {
    text status dueAt
    metadata { ... on InstagramPostMetadata { type shouldShareToFeed firstComment } }
    assets { __typename ... on ImageAsset { source } ... on VideoAsset { source } }
  } }")"
err="$(printf '%s' "$cur" | jq -r '.errors[0].message // empty')"
[ -z "$err" ] || { echo "❌ 조회 실패: $err"; exit 1; }

status="$(printf '%s' "$cur" | jq -r '.data.post.status // ""')"
was="$(printf '%s' "$cur" | jq -r '.data.post.dueAt // ""')"
if [ "$status" != "scheduled" ]; then
  echo "🔴 예약본이 아닙니다 (status=$status) — 자리를 옮길 수 없습니다."
  exit 1
fi

cap="$(printf '%s' "$cur" | jq -r '.data.post.text // ""')"
com="$(printf '%s' "$cur" | jq -r '.data.post.metadata.firstComment // ""')"
igt="$(printf '%s' "$cur" | jq -r '.data.post.metadata.type // empty')"
shr="$(printf '%s' "$cur" | jq -r '.data.post.metadata.shouldShareToFeed // false')"
kind="$(printf '%s' "$cur" | jq -r '.data.post.assets[0].__typename // "NONE"')"
n="$(printf '%s' "$cur" | jq '.data.post.assets | length')"
[ "$n" -gt 0 ] || { echo "🔴 에셋이 0개입니다 — 보내면 빈 채로 굳습니다."; exit 1; }
[ -n "$igt" ] || { echo "🔴 인스타 type 을 못 읽었습니다"; exit 1; }

# 되실을 에셋 — 읽은 그대로
if [ "$kind" = "VideoAsset" ]; then
  assets="$(printf '%s' "$cur" | jq -r '[.data.post.assets[] | "{ video: { url: \(.source|tojson) } }"] | join(", ")')"
else
  assets="$(printf '%s' "$cur" | jq -r '[.data.post.assets[] | "{ image: { url: \(.source|tojson) } }"] | join(", ")')"
fi
fc=""; [ -z "$com" ] || fc=", firstComment: $(q "$com")"

echo "▶ $PID · $kind $n개"
echo "   $was  →  $AT"
[ "$MODE" != "--dry-run" ] || { echo "   (dry-run — 안 보냅니다)"; exit 0; }

res="$(gql "mutation { editPost(input: {
    id: $(q "$PID")
    mode: customScheduled
    dueAt: $(q "$AT")
    text: $(q "$cap")
    metadata: { instagram: { type: $igt, shouldShareToFeed: $shr$fc } }
    assets: [$assets]
  }) {
    ... on PostActionSuccess { post { id status dueAt assets { __typename } } }
    ... on MutationError { message }
  } }")"
msg="$(printf '%s' "$res" | jq -r '.errors[0].message // .data.editPost.message // empty')"
[ -z "$msg" ] || { echo "   ❌ 거절: $msg"; exit 1; }

got_due="$(printf '%s' "$res" | jq -r '.data.editPost.post.dueAt // ""')"
got_n="$(printf '%s' "$res" | jq '.data.editPost.post.assets | length')"
got_st="$(printf '%s' "$res" | jq -r '.data.editPost.post.status // ""')"
[ "$got_n" = "$n" ] || { echo "   ❌ 에셋이 ${n}개여야 하는데 ${got_n}개입니다"; exit 1; }
[ "$got_due" = "$AT" ] || { echo "   ⚠️  Buffer 가 다른 시각을 잡았습니다: $got_due"; }
echo "   ✅ 옮겼습니다 · status=$got_st · dueAt=$got_due · 에셋 ${got_n}개"
