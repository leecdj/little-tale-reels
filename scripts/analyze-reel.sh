#!/usr/bin/env bash
# analyze-reel.sh — 릴스 mp4 를 "읽을 수 있는 그림"으로 바꾼다
#
# 왜: 릴스는 스크린샷 한 장으로 분석이 안 된다. 훅은 첫 0.5초에 있고,
#     리듬은 컷 길이에 있고, 자막 위계는 컷마다 다르다.
#     외부 SaaS 는 "예측 리텐션"을 주지만 우리 규격(REEL.md·REEL-PSYCHOLOGY)을 모른다.
#     그래서 프레임을 우리가 뽑고 판정도 우리가 한다.
#     🔴 실제 리텐션은 여기서도 안 나온다 — 그건 계정 소유자의 인사이트에만 있다.
#
# 경계: 이 스크립트는 **파일만** 받는다. 링크를 받아 내려받지 않는다.
#      취득은 scripts/fetch-ref.sh 가 한다 (ADR-0045). 분해기가 URL 을 모르는 편이
#      테스트도 쉽고, 취득 정책이 바뀌어도 여기는 안 바뀐다.
#
# 사용법:
#   ./scripts/analyze-reel.sh <입력.mp4> [출력디렉터리]
#   ./scripts/analyze-reel.sh ~/Desktop/benchmark_a.mp4 data/inbox/reels/benchmark_a
#
# 산출:
#   hook.png   첫 3초를 0.2초 간격으로 5×3 타일 — 훅 0.5초 판정용
#   cuts.png   장면 전환마다 대표 프레임 타일 — 리듬·자막 위계 판정용
#   report.txt 길이·컷 수·컷 길이 분포·무음 구간
set -euo pipefail

SCENE_THRESHOLD="${SCENE_THRESHOLD:-0.30}"   # 장면 전환 민감도 (낮을수록 컷을 많이 잡음)
HOOK_SECONDS="${HOOK_SECONDS:-3}"            # 훅 구간 길이
HOOK_FPS="${HOOK_FPS:-5}"                    # 0.2초 간격
TILE_W="${TILE_W:-270}"                      # 타일 한 칸 가로 px

die() { echo "❌ $*" >&2; exit 1; }

[ $# -ge 1 ] || die "사용법: $0 <입력.mp4> [출력디렉터리]"
IN="$1"
[ -f "$IN" ] || die "입력 파일이 없다: $IN"

command -v ffmpeg  >/dev/null 2>&1 || die "ffmpeg 가 없다 (brew install ffmpeg)"
command -v ffprobe >/dev/null 2>&1 || die "ffprobe 가 없다 (brew install ffmpeg)"

BASE="$(basename "${IN%.*}")"
OUT="${2:-data/inbox/reels/$BASE}"
mkdir -p "$OUT"

DUR="$(ffprobe -v error -show_entries format=duration -of default=nw=1:nk=1 "$IN" 2>/dev/null || echo 0)"
[ "${DUR%%.*}" -gt 0 ] 2>/dev/null || die "영상 길이를 못 읽었다 — mp4 가 맞나: $IN"

SIZE="$(ffprobe -v error -select_streams v:0 -show_entries stream=width,height -of csv=s=x:p=0 "$IN")"

echo "▶ $BASE — ${DUR}s · $SIZE"

# ── 1. 훅 구간: 첫 N초를 0.2초 간격으로 ────────────────────────────────
# 훅은 0.5초 안에 결정된다. 5x3 = 15칸이면 3초가 한 장에 들어온다.
#
# 🔴 drawtext 는 libfreetype 없이 빌드된 ffmpeg 에 아예 없다 (2026-08-16 실측: homebrew 빌드에 없음).
#    "일단 돌려보고 실패하면 폴백"은 매번 실패한 실행을 한 번 버리는 짓이라, 있는지 먼저 본다.
if ffmpeg -hide_banner -filters 2>/dev/null | grep -q '[[:space:]]drawtext[[:space:]]'; then
  STAMP=",drawtext=text='%{eif\:n/${HOOK_FPS}\:d}.%{eif\:mod(n\,${HOOK_FPS})*2\:d}s':x=6:y=6:fontsize=20:fontcolor=white:box=1:boxcolor=black@0.6:boxborderw=4"
  STAMPED="yes"
else
  STAMP=""
  STAMPED="no"
fi

ffmpeg -v error -y -i "$IN" -t "$HOOK_SECONDS" \
  -vf "fps=${HOOK_FPS},scale=${TILE_W}:-2${STAMP},tile=5x3:margin=6:padding=4" \
  -frames:v 1 "$OUT/hook.png"
[ -s "$OUT/hook.png" ] || die "훅 타일 생성 실패"

# ── 2. 장면 전환 경계 ───────────────────────────────────────────────
# showinfo 로 전환 시점을 뽑는다. 첫 컷(0초)은 select 가 안 잡으므로 직접 넣는다.
CUT_TIMES="$(
  ffmpeg -v info -i "$IN" -vf "select='gt(scene,${SCENE_THRESHOLD})',showinfo" -f null - 2>&1 \
    | grep -oE 'pts_time:[0-9.]+' | cut -d: -f2 || true
)"
CUTS="$(printf '0.000\n%s' "$CUT_TIMES" | grep -v '^$' | sort -g -u)"
NCUTS="$(printf '%s\n' "$CUTS" | grep -c . || true)"

# ── 3. 컷별 대표 프레임 타일 ────────────────────────────────────────
ffmpeg -v error -y -i "$IN" \
  -vf "select='eq(n\,0)+gt(scene,${SCENE_THRESHOLD})',scale=${TILE_W}:-2,tile=5x4:margin=6:padding=4" \
  -fps_mode vfr -frames:v 1 "$OUT/cuts.png" 2>/dev/null \
  || ffmpeg -v error -y -i "$IN" \
       -vf "select='eq(n\,0)+gt(scene,${SCENE_THRESHOLD})',scale=${TILE_W}:-2,tile=5x4:margin=6:padding=4" \
       -vsync vfr -frames:v 1 "$OUT/cuts.png"
# -fps_mode 는 ffmpeg 6+ 이름이다. 구버전은 -vsync 를 쓴다(위 폴백).
[ -s "$OUT/cuts.png" ] || die "컷 타일 생성 실패"

# ── 4. 무음 구간 (인스타는 무음 시청이 기본 — ADR-0006) ────────────────
SILENCE="$(
  ffmpeg -v info -i "$IN" -af "silencedetect=noise=-30dB:d=0.4" -f null - 2>&1 \
    | grep -E 'silence_(start|end)' | sed 's/^.*\] //' || true
)"

# ── 5. 리포트 ─────────────────────────────────────────────────────
{
  echo "# 릴스 분석 — $BASE"
  echo
  echo "입력      : $IN"
  echo "길이      : ${DUR}s"
  echo "해상도    : $SIZE"
  echo "컷 수     : $NCUTS (장면 전환 임계 ${SCENE_THRESHOLD})"
  awk -v n="$NCUTS" -v d="$DUR" 'BEGIN{ if (d>0) printf "컷 밀도    : %.3f 컷/초  (초당 시각 변화량)\n", n/d }'
  echo
  echo "  ⚠️ 임계를 낮추면 컷이 는다. **임계 0.30 = 진짜 하드 컷**이고, 여기서 1개가 나오면"
  echo "     크로스페이드·줌팬만으로 이어진 것이다 — 화면이 바뀌는 게 아니라 흐르는 것이다."
  echo "     실측 대조(2026-08-16): 우리 아카이브 2편이 43·50초에 임계 0.30 컷 **1개**였다."
  echo
  echo "## hook.png 읽는 법"
  echo "  5×3 타일, **좌상 → 우하** 순서로 ${HOOK_FPS}fps = 0.2초 간격."
  echo "  1번 칸 = 0.0s · 2번 = 0.2s · 3번 = 0.4s …  **훅은 1~3번 칸에서 끝난다.**"
  if [ "$STAMPED" = "no" ]; then
    echo "  ⚠️ 이 ffmpeg 빌드에 drawtext 가 없어 타임스탬프를 굽지 못했다 — 칸 순서로 읽어라."
  fi
  echo
  echo "## 컷 경계 (초) — 앞 컷이 짧을수록 훅이 빠르다"
  prev=""
  printf '%s\n' "$CUTS" | while read -r t; do
    [ -n "$t" ] || continue
    if [ -n "$prev" ]; then
      awk -v a="$prev" -v b="$t" 'BEGIN{printf "  %7.2f  (앞 컷 %5.2fs)\n", b, b-a}'
    else
      printf '  %7.2f  (첫 컷)\n' "$t"
    fi
    prev="$t"
  done
  echo
  echo "## 무음 구간 — 인스타는 무음 시청이 기본이다 (ADR-0006)"
  if [ -n "$SILENCE" ]; then printf '%s\n' "$SILENCE" | sed 's/^/  /'; else echo "  (감지 없음 또는 오디오 트랙 없음)"; fi
  echo
  echo "## 판정할 것 — 이 리포트가 답을 주지 않는 항목"
  echo "  1. 훅 0.5초에 무엇이 있나        → hook.png 1~3번 칸"
  echo "  2. 자막이 컷마다 같은 상자인가   → cuts.png (T11)"
  echo "  3. 22초 패턴 인터럽트가 있나     → 컷 경계 표"
  echo "  4. 실제 완주율                   → 🔴 여기선 안 나온다. 계정 인사이트에만 있다"
} > "$OUT/report.txt"

echo "✅ $OUT/"
echo "   hook.png   첫 ${HOOK_SECONDS}초 · 0.2초 간격 15칸"
echo "   cuts.png   컷 ${NCUTS}개 대표 프레임"
echo "   report.txt 컷 길이 · 무음 구간"
