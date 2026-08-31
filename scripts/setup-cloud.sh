#!/usr/bin/env bash
# Little Tale 마케팅 — 맥이 아닌 세션(웹·원격·폰에서 띄운 세션)에 합성 도구를 붙인다
#
# 사용법:
#   ./scripts/setup-cloud.sh          # 없는 것만 설치하고 PATH 에 심는다
#   ./scripts/setup-cloud.sh --check  # 설치는 안 하고 상태만
#
# 🔴 왜 이 방법인가 (2026-08-19 실측): 원격 컨테이너에는 ffmpeg 도 boto3 도 없다. 그런데
#    apt·brew 는 못 쓰고(패키지 저장소가 egress 정책에 막힌다) **pypi 는 열려 있다.**
#    그래서 `imageio-ffmpeg`(정적 ffmpeg 를 통째로 담은 휠)로 받는다 — 7.0.2 정적 빌드가
#    붙는 것을 이 저장소에서 실제로 확인했다.
#
# 🔴 심볼릭 링크가 핵심이다. 우리 스크립트들(`compose-reel-v2.sh`·`ship-check.sh`·
#    `analyze-reel.sh`)은 ffmpeg·ffprobe 를 **이름으로** 부른다. 휠 안에만 있으면
#    「설치했는데 왜 안 되지」가 된다.
#
# 맥에서는 할 일이 없다 — 이미 다 있으면 그냥 통과한다.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; cd "$ROOT"

CHECK_ONLY=0
[ "${1:-}" = "--check" ] && CHECK_ONLY=1

BIN="${LT_BIN_DIR:-$HOME/.local/bin}"

have() { command -v "$1" >/dev/null 2>&1; }
say()  { printf '  %s\n' "$1"; }

echo "▶ 합성 도구 준비 · $(uname -s)"

# 🔴 ffmpeg 과 ffprobe 를 **따로** 본다. 묶어서 보면 ffprobe 를 못 구하는 기계(아래 참조)에서
#    「ffmpeg 은 있는데 ffprobe 가 없다 → 다시 설치」를 매번 반복하고 **영영 수렴하지 않는다.**
#    ffprobe 는 이 경로로 못 오는 것이므로 «설치할 것»이 아니라 «알릴 것»이다.
NEED_FF=0; NEED_BOTO=0; HAVE_PROBE=0
have ffmpeg  || NEED_FF=1
have ffprobe && HAVE_PROBE=1
python3 -c "import boto3" >/dev/null 2>&1 || NEED_BOTO=1

probe_note() {
  [ "$HAVE_PROBE" -eq 1 ] && return 0
  say "⚠️  ffprobe 가 없습니다 — 길이·해상도 검사(ship-check.sh·analyze-reel.sh)는 맥에서 하세요"
}

if [ "$NEED_FF" -eq 0 ] && [ "$NEED_BOTO" -eq 0 ]; then
  say "✅ 이미 다 있습니다 (ffmpeg · boto3)"
  probe_note
  exit 0
fi

if [ "$CHECK_ONLY" -eq 1 ]; then
  [ "$NEED_FF" -eq 1 ]   && say "❌ ffmpeg/ffprobe 없음"
  [ "$NEED_BOTO" -eq 1 ] && say "❌ boto3 없음"
  say "→ ./scripts/setup-cloud.sh 로 설치하세요"
  exit 1
fi

PKGS=""
[ "$NEED_FF" -eq 1 ]   && PKGS="$PKGS imageio-ffmpeg"
[ "$NEED_BOTO" -eq 1 ] && PKGS="$PKGS boto3"
say "설치: $PKGS"
# shellcheck disable=SC2086
if ! python3 -m pip install --quiet $PKGS 2>&1 | tail -3; then
  say "❌ pip 설치 실패 — pypi 가 막혀 있으면 이 방법은 못 씁니다."
  exit 1
fi

if [ "$NEED_FF" -eq 1 ]; then
  FF="$(python3 -c 'import imageio_ffmpeg; print(imageio_ffmpeg.get_ffmpeg_exe())' 2>/dev/null)"
  if [ -z "$FF" ] || [ ! -x "$FF" ]; then
    say "❌ imageio-ffmpeg 는 깔렸는데 실행 파일을 못 찾았습니다"
    exit 1
  fi
  mkdir -p "$BIN"
  ln -sf "$FF" "$BIN/ffmpeg"
  # 🔴 imageio-ffmpeg 휠에는 ffprobe 가 **없다.** 대안(`static-ffmpeg`)도 이 환경에서는 못 쓴다 —
  #    설치는 되는데 바이너리를 github raw 에서 받아오고 그게 403 이다(2026-08-19 실측).
  #    ffmpeg 출력으로 길이를 «비슷하게» 만들어내는 흉내는 내지 않는다 — 검사 도구가
  #    틀린 숫자를 주면 확인이 거짓말을 한다(upload-r2.py verify() 와 같은 교훈).
  #    그래서 여기서는 «없다»고 정직하게 알리고 만다.
  if [ -x "${FF%/*}/ffprobe" ]; then ln -sf "${FF%/*}/ffprobe" "$BIN/ffprobe"; HAVE_PROBE=1; fi
  say "✅ ffmpeg → $BIN/ffmpeg"
  probe_note
fi

[ "$NEED_BOTO" -eq 0 ] || say "✅ boto3 $(python3 -c 'import boto3;print(boto3.__version__)' 2>/dev/null)"

case ":$PATH:" in
  *":$BIN:"*) ;;
  *) say "⚠️  PATH 에 $BIN 이 없습니다. 이 셸에서:  export PATH=\"$BIN:\$PATH\"" ;;
esac

echo
say "확인: ./scripts/preflight.sh"
