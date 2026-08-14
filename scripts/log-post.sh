#!/usr/bin/env bash
# 게시 기록 — 수동 게시도 남긴다.
#   사람이 앱에서 올린 게시가 어디에도 안 남아 상태 문서가 현실과 어긋났다 (2026-08-15).
#   기록이 없으면 "게시 0건"으로 오판한다. 실제로 두 번 났다.
#   스키마(4열): 날짜(YYYY-MM-DD) \t 슬러그 \t 타입 \t 게시ID(수동 게시는 빈칸) — publish-instagram.sh와 통일 (R15).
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

# 슬러그는 basename으로 정규화한다 — 탭 완성이 붙인 trailing slash(`슬러그/`)를 그대로
# 쓰면 중복 항목이 생기고, daily-run.sh의 게시 완료 체크(`\t$SLUG\t`)가 못 찾아 같은 편을
# 다시 게시한다 (R16).
slug="$(basename "${1:?사용법: log-post.sh <슬러그> [YYYY-MM-DD] | --list-unposted}")"
date_str="${2:-$(date +%F)}"
dir="$OUT/approved/$slug"
meta="$dir/meta.json"
[ -f "$meta" ] || { echo "❌ 승인본이 없습니다: $meta" >&2; exit 1; }

# 완료 판정 — slide-0.png · slides.json · caption.txt 3종 전부 있어야 한다.
# meta.json만 보면 PNG만 있고 caption.txt가 없는 미완성본을 완료로 오판한다 (LESSONS.md §2).
for f in slide-0.png slides.json caption.txt; do
  [ -f "$dir/$f" ] || { echo "❌ 미완성 승인본입니다 ($f 없음): $dir" >&2; exit 1; }
done

if grep -q "	$slug	" "$LOG"; then
  echo "이미 기록돼 있습니다: $slug"
  exit 0
fi

type_str="$(jq -r '.type // "unknown"' "$meta")"
printf '%s\t%s\t%s\t%s\n' "$date_str" "$slug" "$type_str" "" >> "$LOG"
echo "✅ 기록: $date_str $slug ($type_str)"
