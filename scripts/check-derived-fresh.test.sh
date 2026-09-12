#!/usr/bin/env bash
# check-derived-fresh.py (ship-check ③-8 · ADR-0297) 짝 시험
#
# 🔴 회귀로 못박는 것: 「내거만지지마」 2026-09-05 — 컷0 그림을 20:30 에 고쳤는데
#    clips/cut0.mp4 는 18:07, frames/f-cover.png 는 19:36 이었다. 완성본과 인스타
#    커버에 **옛 얼굴**이 들어갔고 층2 표에는 «고쳤다»고 적혀 있었다.
#
# 🔴 대조군을 같이 둔다 — 없으면 「0건」이 «규칙이 옳아서»인지 «헛돌아서»인지 못 가른다
#    (CLAUDE.md §9 · S61 이 그 병으로 열흘 넘게 안 들켰다).
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/lt-cdf-XXXX")"
trap 'rm -rf "$TMP"' EXIT
FAIL=0

t() { # t <이름> <실제> <기대정규식>
  if printf '%s' "$2" | grep -qE "$3"; then echo "  ✓ $1"
  else echo "  ✗ $1"; echo "     기대: $3"; echo "     실제: $2"; FAIL=1; fi
}

# mk <이름> — 그림·클립·프레임·완성본이 «올바른 순서»로 놓인 편을 만든다.
# 시각은 touch -t 로 못박는다(초 단위 tolerance 를 넘기려고 분 단위로 벌린다).
mk() {
  local d="$TMP/$1"; mkdir -p "$d/scenes" "$d/clips" "$d/frames"
  : > "$d/scenes/cut0.png";  touch -t 202609050900 "$d/scenes/cut0.png"
  : > "$d/scenes/cut1.png";  touch -t 202609050900 "$d/scenes/cut1.png"
  : > "$d/clips/cut0.mp4";   touch -t 202609051000 "$d/clips/cut0.mp4"
  : > "$d/clips/cut1.mp4";   touch -t 202609051000 "$d/clips/cut1.mp4"
  : > "$d/frames/f-cover.png"; touch -t 202609051100 "$d/frames/f-cover.png"
  # 🔴 검사 ③ 이 보는 것은 **커버**다 (2026-09-08 정정) — 자막 프레임은 장면 그림에서
  #    파생되지 않고, 렌더러가 «바뀐 것만» 구워서 mtime 이 안 움직인다.
  : > "$d/cover.png";        touch -t 202609051100 "$d/cover.png"
  : > "$d/reel.mp4";         touch -t 202609051200 "$d/reel.mp4"
  echo "$d"
}
run() { python3 "$ROOT/scripts/check-derived-fresh.py" "$1" 2>&1; }

echo "▶ 파생이 그림보다 낡았나 (ship-check ③-8)"

# ── 대조군 ①: 순서가 맞으면 조용하다 ─────────────────────────────────
d="$(mk ok)"
t "순서가 맞으면 통과한다" "$(run "$d")" "✅ 파생 사슬 최신"

# ── 회귀: 「내거만지지마」 그대로 — 그림만 새것 ──────────────────────
d="$(mk stale_clip)"; touch -t 202609051300 "$d/scenes/cut0.png"
out="$(run "$d")"
t "그림이 클립보다 새로우면 반려한다"      "$out" "cut0: 그림이 클립보다 새롭다"
t "  같이 «완성본도 낡았다»를 말한다"       "$out" "완성본이 재료보다 낡았다"
# 🔴 BSD grep 은 부정 전방탐색이 없다 — «없어야 한다»는 건수를 센다
t "  안 건드린 컷1 은 이름이 안 나온다"     "$(printf '%s' "$out" | grep -c 'cut1: 그림')" "^0$"

# ── 커버 자리: 커버만 낡은 편 ───────────────────────────────────────
# 🔴 2026-09-08 정정 — 예전엔 «자막 프레임»의 mtime 을 봤는데 그건 틀린 자였다:
#    자막 프레임은 투명 오버레이라 장면 그림에서 파생되지 않고, 렌더러가 바뀐 것만
#    구워서 시키는 대로 다시 렌더해도 mtime 이 안 움직인다 — 실측으로 «고칠 수 없는
#    실패»가 남았고 정작 cover.png 는 멀쩡했다. 이제 커버를 직접 본다.
d="$(mk stale_frame)"
touch -t 202609051130 "$d/scenes/cut0.png"   # 커버(11:00)보다 새롭고 완성본(12:00)보다 낡다
touch -t 202609051200 "$d/clips/cut0.mp4"    # 클립은 최신 — 커버 축만 남긴다
t "커버가 그림보다 낡으면 말한다" \
  "$(run "$d")" "커버가 그림보다 낡았다"

# ── 굽고 나서 안 옮긴 자리 (.raw.mp4 → .mp4) ────────────────────────
d="$(mk stale_raw)"
: > "$d/clips/cut0.raw.mp4"; touch -t 202609051130 "$d/clips/cut0.raw.mp4"
t "구운 클립을 합성 입력으로 안 옮기면 반려한다" \
  "$(run "$d")" "구운 클립\(.raw.mp4\)이 합성 입력"

# ── 대조군 ②: 그림이 없으면 아예 안 본다 ────────────────────────────
d="$TMP/noscene"; mkdir -p "$d/clips"; : > "$d/clips/cut0.mp4"
t "그림이 없는 편은 «볼 것 없음»이다" "$(run "$d")" "볼 것이 없다"

# ── 대조군 ③: 같은 초에 떨어진 파일은 «낡았다»가 아니다 ─────────────
d="$(mk sametime)"; touch -t 202609051000 "$d/scenes/cut0.png"
t "그림과 클립이 같은 시각이면 통과한다 (초 단위 흔들림)" \
  "$(run "$d")" "✅ 파생 사슬 최신"

# ── 종료 코드 ───────────────────────────────────────────────────────
d="$(mk rc_ok)";    run "$d" >/dev/null; t "통과는 exit 0" "$?" "^0$"
d="$(mk rc_bad)"; touch -t 202609051300 "$d/scenes/cut0.png"
run "$d" >/dev/null; t "반려는 exit 1" "$?" "^1$"

[ $FAIL -eq 0 ] && echo "✅ 전부 통과" || { echo "❌ 실패 있음"; exit 1; }
