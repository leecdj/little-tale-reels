#!/usr/bin/env bash
# ref-subtitles.sh 동작 검증
#
# 🔴 픽스처는 ffmpeg 로 그 자리에서 만든다 — 외부 영상 파일에 의존하면 테스트가 썩는다.
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

t()  { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi; }

command -v ffmpeg >/dev/null 2>&1 || { echo "⏭  ffmpeg 없음 — 건너뜀"; exit 0; }

echo "── 픽스처 생성 (12초 세로 영상)"
ffmpeg -hide_banner -loglevel error -f lavfi -i "testsrc=size=270x480:rate=10:duration=12" \
       -pix_fmt yuv420p "$TMP/short.mp4" -y
# 40초 — 두 페이지(24칸 초과)를 강제한다
ffmpeg -hide_banner -loglevel error -f lavfi -i "testsrc=size=270x480:rate=10:duration=40" \
       -pix_fmt yuv420p "$TMP/long.mp4" -y

echo "── 인자 계약"
OUT="$(./scripts/ref-subtitles.sh 2>&1 || true)"
t "인자 없으면 사용법"     "$OUT" '사용법'
OUT="$(./scripts/ref-subtitles.sh "$TMP/없다.mp4" 2>&1 || true)"
t "없는 파일이면 거절"     "$OUT" '없다'

echo "── 12초 → 10칸(12칸 한 장에 들어감), 한 페이지"
OUT="$(./scripts/ref-subtitles.sh "$TMP/short.mp4" "$TMP/o1" 2>&1)"
t "subs-01.png 생성"       "$(ls "$TMP/o1" 2>/dev/null)" 'subs-01\.png'
t "두 번째 페이지 없음"     "$(ls "$TMP/o1" 2>/dev/null | grep -c 'subs-02' || true)" '^0$'
t "커버리지 한 줄"          "$OUT" 'covered .* of .* in 1 page'

echo "── 40초 → 33칸 안팎, 여러 페이지"
OUT="$(./scripts/ref-subtitles.sh "$TMP/long.mp4" "$TMP/o2" 2>&1)"
t "subs-02.png 생성"       "$(ls "$TMP/o2" 2>/dev/null)" 'subs-02\.png'
t "커버리지 2장 이상"       "$OUT" 'in [2-9][0-9]* page'

echo "── 🔴 타일이 실제로 480px 폭인가 (대사 가독성의 근거)"
t "TILE_W 기본값 480"      "$(grep -E '^TILE_W=' scripts/ref-subtitles.sh)" '480'
if command -v sips >/dev/null 2>&1; then
  W="$(sips -g pixelWidth "$TMP/o1/subs-01.png" 2>/dev/null | tail -1 | tr -dc '0-9')"
  t "subs-01.png 폭 = 480×4열 = 1920" "$W" '^1920$'
fi

echo "── 🔴 고정 이름 금지 (CLAUDE.md §5)"
SRC="$(cat scripts/ref-subtitles.sh)"
t "임시 경로에 \$\$ 를 쓴다" "$SRC" '\$\$'
t "trap 으로 치운다"        "$SRC" 'trap'

echo "── 셸 문법"
t "bash -n 통과"           "$(bash -n scripts/ref-subtitles.sh 2>&1 && echo OK)" 'OK'

echo
[ $FAIL -eq 0 ] && echo "✅ ref-subtitles.sh 전부 통과" || echo "❌ 실패 있음"
exit $FAIL
