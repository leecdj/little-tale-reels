#!/bin/bash
# Claude Code on the web(원격 컨테이너) 전용 셋업 — 맥에서는 아무 일도 안 한다.
# 왜: 폰에서 세션을 열면 컨테이너가 매번 새로 뜬다. ffmpeg·Pillow·numpy·yt-dlp 가 없어
#     렌더·검사·합성이 하나도 안 돌았다(2026-09-13 실측). 여기서 깔고, 키는 환경변수에서
#     `.env` 로 옮겨 적는다(스크립트들이 `.env` 파일을 읽는다 · gen-scene.sh 등).
set -euo pipefail
if [ "${CLAUDE_CODE_REMOTE:-}" != "true" ]; then exit 0; fi
cd "${CLAUDE_PROJECT_DIR:-.}"

# ① 시스템 도구 — ffmpeg 에 ffprobe 가 딸려 온다 (번들 ffmpeg 는 lavfi·libx264 가 없어 못 쓴다)
if ! command -v ffprobe >/dev/null 2>&1; then
  (apt-get install -y -q ffmpeg >/tmp/lt-apt.log 2>&1 && echo "✓ ffmpeg/ffprobe") \
    || echo "⚠️  apt ffmpeg 실패 — /tmp/lt-apt.log"
fi
# ② 파이썬 — 검사기 11개가 Pillow·numpy 를 쓴다 · S68 폰트 읽기엔 fontTools 불필요(순수 파이썬)
# 🔴 boto3 를 더한다 (2026-09-16). 없으면 **R2 업로드가 죽고 Buffer 적재가 통째로 막힌다** —
#    실측: `publish-buffer.sh` 가 「boto3 를 가진 파이썬을 못 찾았습니다」로 0/1 을 냈다.
python3 -m pip install -q --ignore-installed packaging pillow numpy brotli yt-dlp boto3 >/tmp/lt-pip.log 2>&1 \
  && echo "✓ pillow numpy brotli yt-dlp boto3" || echo "⚠️  pip 실패 — /tmp/lt-pip.log"
# ③ 렌더·클립 도구 경로 — 스크립트가 환경변수를 먼저 본다
[ -x /opt/pw-browsers/chromium ] && echo 'export CHROME=/opt/pw-browsers/chromium' >> "$CLAUDE_ENV_FILE"
command -v higgsfield >/dev/null 2>&1 && echo "export HIGGSFIELD_BIN=$(command -v higgsfield)" >> "$CLAUDE_ENV_FILE"
# ④ 키 — 환경변수에 있으면 .env 로 옮겨 적는다 (있는 것만 · 없으면 그 줄은 안 쓴다 · 커밋 안 됨: gitignore)
if [ ! -f .env ]; then
  for k in GEMINI_API_KEY R2_ACCOUNT_ID R2_ACCESS_KEY_ID R2_SECRET_ACCESS_KEY R2_BUCKET R2_PUBLIC_BASE BUFFER_API_KEY; do
    v="${!k:-}"; [ -n "$v" ] && printf '%s=%s\n' "$k" "$v" >> .env
  done
  [ -f .env ] && echo "✓ .env ← 환경변수 $(grep -c = .env)개" || echo "ⓘ 키 환경변수 없음 — 음성·그림·게시는 못 굽는다 (docs/USER-TASKS.md «폰에서 굽기»)"
fi
# ⑤ 🔴 «이 세션에서 어디까지 되나» 를 **열면 보이게** 한다 (2026-09-16 신설).
#    왜: 사람은 앱에서 쓰고 터미널이 없다. 「이 명령을 돌려 보세요」는 칠 자리가 없다는 뜻이다.
#    막힌 게 없으면 한 줄, 있으면 그 줄만 찍는다(망 검사 5초 상한).
[ -x ./scripts/check-remote-ready.sh ] && ./scripts/check-remote-ready.sh --brief || true
echo "✓ 원격 셋업 끝"
