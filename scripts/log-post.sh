#!/usr/bin/env bash
# 게시 기록 — 수동 게시도 남긴다.
#   사람이 앱에서 올린 게시가 어디에도 안 남아 상태 문서가 현실과 어긋났다 (2026-08-15).
#   기록이 없으면 "게시 0건"으로 오판한다. 실제로 두 번 났다.
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="${LT_OUTPUT_DIR:-output}"
LOG="$OUT/posted.log"
touch "$LOG"

if [ "${1:-}" = "--list-unposted" ]; then
  for d in "$OUT"/approved/*/; do
    [ -d "$d" ] || continue
    slug="$(basename "$d")"
    [ "$slug" = "README.md" ] && continue
    grep -q "	$slug	" "$LOG" || echo "$slug"
  done
  exit 0
fi

slug="${1:?사용법: log-post.sh <슬러그> [YYYY-MM-DD] | --list-unposted}"
date_str="${2:-$(date +%F)}"
meta="$OUT/approved/$slug/meta.json"
[ -f "$meta" ] || { echo "❌ 승인본이 없습니다: $meta" >&2; exit 1; }

if grep -q "	$slug	" "$LOG"; then
  echo "이미 기록돼 있습니다: $slug"
  exit 0
fi

type_str="$(jq -r '.type // "unknown"' "$meta")"
printf '%s\t%s\t%s\n' "$date_str" "$slug" "$type_str" >> "$LOG"
echo "✅ 기록: $date_str $slug ($type_str)"
