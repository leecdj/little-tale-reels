#!/usr/bin/env bash
# Little Tale — 이미 큐에 있는 Buffer 게시물의 «캡션 + 첫 댓글»만 갱신한다 (ADR-0038)
#
# 사용법:
#   ./scripts/sync-buffer.sh <post_id> <폴더>            # 갱신하고 되읽어 대조
#   ./scripts/sync-buffer.sh <post_id> <폴더> --dry-run  # 안 보내고 차이만 보여준다
#   ./scripts/sync-buffer.sh --all                       # queued.log 전부, 차이 있는 것만
#
# 🔴 왜 `publish-buffer.sh` 가 아니라 이건가: 저건 **새 게시물을 만든다**. 이미 예약된 편의
#    문안만 고치려고 다시 올리면 큐에 두 개가 생긴다.
#
# 🔴 **에셋을 반드시 같이 보낸다.** `editPost` 는 입력을 병합하지 않고 **갈아끼운다** —
#    2026-08-20 에 사용자가 Buffer UI 에서 캡션만 저장했더니 릴스 2편의 비디오가 둘 다
#    `assets: []` 이 됐다. 그래서 여기서는 지금 붙어 있는 에셋 URL 을 먼저 읽어서 되돌려 보낸다.
#    metadata 도 같다 — `type` 을 안 보내면 "Instagram posts require a type" 으로 거절된다.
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

sync_one() { # sync_one <post_id> <폴더> <dry:0|1>
  local pid="$1" dir="$2" dry="$3" slug; slug="$(basename "$dir")"
  [ -d "$dir" ] || { echo "❌ 폴더 없음: $dir"; return 1; }
  [ -f "$dir/caption.txt" ] || { echo "❌ caption.txt 없음: $dir"; return 1; }

  local cap com; cap="$(cat "$dir/caption.txt")"
  com=""; [ -s "$dir/comment.txt" ] && com="$(cat "$dir/comment.txt")"

  # ── 현재 상태 — 에셋 URL 과 인스타 type 을 그대로 되돌려 보내려고 읽는다 ──────
  local cur
  cur="$(gql "query { post(input:{id:\"$pid\"}) {
      text
      metadata { ... on InstagramPostMetadata { type shouldShareToFeed firstComment } }
      assets { __typename ... on ImageAsset { source } ... on VideoAsset { source } }
    } }")"
  local msg; msg="$(printf '%s' "$cur" | jq -r '.errors[0].message // empty')"
  [ -z "$msg" ] || { echo "❌ $slug 조회 실패: $msg"; return 1; }

  local n_assets kind ig_type
  n_assets="$(printf '%s' "$cur" | jq '.data.post.assets | length')"
  kind="$(printf '%s' "$cur" | jq -r '.data.post.assets[0].__typename // "NONE"')"
  ig_type="$(printf '%s' "$cur" | jq -r '.data.post.metadata.type // empty')"
  [ -n "$ig_type" ] || { echo "❌ $slug 인스타 type 을 못 읽었습니다"; return 1; }
  [ "$n_assets" -gt 0 ] || {
    echo "❌ $slug 에 에셋이 0개입니다 — 갱신하면 빈 채로 굳습니다."
    echo "   먼저 미디어를 복구하세요 (upload-r2.py → editPost assets)."; return 1; }

  # 차이 없으면 건너뛴다 — mtime 이 아니라 **내용**으로 본다 (파일이 늘 더 새롭다)
  local cur_cap cur_com
  cur_cap="$(printf '%s' "$cur" | jq -r '.data.post.text // ""')"
  cur_com="$(printf '%s' "$cur" | jq -r '.data.post.metadata.firstComment // ""')"
  if [ "$cur_cap" = "$cap" ] && [ "$cur_com" = "$com" ]; then
    echo "⏭  $slug — 이미 같습니다"; return 0
  fi

  echo "▶ $slug · $kind ${n_assets}개 · type=$ig_type"
  [ "$cur_cap" = "$cap" ] || echo "   캡션 ${#cur_cap}자 → ${#cap}자"
  [ "$cur_com" = "$com" ] || echo "   첫댓글 ${#cur_com}자 → ${#com}자"
  [ "$dry" -eq 0 ] || { echo "   (dry-run — 안 보냅니다)"; return 0; }

  # ── 에셋 되돌리기 ────────────────────────────────────────────────────────────
  local assets=""
  if [ "$kind" = "VideoAsset" ]; then
    local u; u="$(printf '%s' "$cur" | jq -r '.data.post.assets[0].source')"
    assets="{ video: { url: $(q "$u"), metadata: { thumbnailOffset: ${BUFFER_THUMBNAIL_MS:-0} } } }"
  else
    while IFS= read -r u; do
      [ -n "$assets" ] && assets="$assets, "
      assets="$assets{ image: { url: $(q "$u") } }"
    done < <(printf '%s' "$cur" | jq -r '.data.post.assets[].source')
  fi

  local fc=""; [ -n "$com" ] && fc="
        firstComment: $(q "$com")"
  local share; share="$(printf '%s' "$cur" | jq -r '.data.post.metadata.shouldShareToFeed // true')"

  local res
  res="$(gql "mutation {
    editPost(input: {
      id: $(q "$pid")
      text: $(q "$cap")
      metadata: { instagram: { type: $ig_type, shouldShareToFeed: $share$fc } }
      assets: [$assets]
    }) {
      ... on PostActionSuccess { post { id text assets { __typename }
          metadata { ... on InstagramPostMetadata { firstComment } } } }
      ... on MutationError { message }
    } }")"
  msg="$(printf '%s' "$res" | jq -r '.errors[0].message // .data.editPost.message // empty')"
  [ -z "$msg" ] || { echo "   ❌ 거절: $msg"; return 1; }

  # ── 되읽어 대조 — «보냈다»가 아니라 «올라간 문자열»을 본다 ────────────────────
  local got_cap got_com got_n
  got_cap="$(printf '%s' "$res" | jq -r '.data.editPost.post.text // ""')"
  got_com="$(printf '%s' "$res" | jq -r '.data.editPost.post.metadata.firstComment // ""')"
  got_n="$(printf '%s' "$res" | jq '.data.editPost.post.assets | length')"
  local ok=1
  [ "$got_cap" = "$cap" ] || { echo "   ❌ 캡션이 다르게 저장됐습니다"; ok=0; }
  [ "$got_com" = "$com" ] || { echo "   ❌ 첫 댓글이 다르게 저장됐습니다"; ok=0; }
  [ "$got_n" = "$n_assets" ] || { echo "   ❌ 에셋이 ${n_assets}개 → ${got_n}개"; ok=0; }
  [ "$ok" -eq 1 ] && echo "   ✅ 반영 확인 (캡션·첫댓글·에셋 ${got_n}개)" || return 1
}

if [ "${1:-}" = "--all" ]; then
  DRY=0; [ "${2:-}" = "--dry-run" ] && DRY=1
  fail=0
  while IFS=$'\t' read -r _d slug _kind pid _at; do
    # 🔴 `|| true` 가 있어야 한다 — 셋 중 둘은 늘 없으므로 `ls` 가 실패하고,
    #    `pipefail` 때문에 파이프 전체가 실패로 잡혀 `set -e` 가 여기서 조용히 죽는다.
    dir="$(ls -d "$ROOT"/output/drafts/"$slug" "$ROOT"/output/approved/"$slug" \
              "$ROOT"/output/_archive/"$slug" 2>/dev/null | head -1 || true)"
    [ -n "$dir" ] || { echo "❌ $slug 폴더를 못 찾았습니다"; fail=$((fail+1)); continue; }
    sync_one "$pid" "$dir" "$DRY" || fail=$((fail+1))
  done < "$ROOT/output/queued.log"
  echo; [ "$fail" -eq 0 ] && echo "✅ 전부 반영" || { echo "❌ 실패 $fail 건"; exit 1; }
else
  PID="${1:?post_id 가 필요합니다}"; DIR="${2:?폴더가 필요합니다}"
  DRY=0; [ "${3:-}" = "--dry-run" ] && DRY=1
  sync_one "$PID" "$DIR" "$DRY"
fi
