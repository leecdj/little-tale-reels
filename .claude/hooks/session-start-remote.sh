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
# ③ 렌더 도구 경로 — 스크립트가 환경변수를 먼저 본다
[ -x /opt/pw-browsers/chromium ] && echo 'export CHROME=/opt/pw-browsers/chromium' >> "$CLAUDE_ENV_FILE"
# ③-b 🔴 Higgsfield CLI — **npm 패키지다** (2026-09-16 확인).
#    맥에서 `/opt/homebrew/bin/higgsfield` 에 있길래 brew 인 줄 알았는데 `brew info higgsfield` 는
#    「그런 formula 없다」였다. brew 로 깐 **node 의 전역 bin** 이 거기였을 뿐이다.
#    `npm view higgsfield` 가 404 였던 것도 이름이 **스코프**라서다: `@higgsfield/cli`.
#    이게 있어야 Kling 클립과 **오디오 구동 립싱크**(우리 TTS 를 입에 맞추는 유일한 길)가 된다.
if ! command -v higgsfield >/dev/null 2>&1; then
  # 🔴 **npm 이 «끝나기»를 기다리면 안 된다 — 기다릴 대상은 파일이다** (2026-09-16 실측).
  #    옛 판은 `timeout 150 npm i -g ...` 이었다. 그런데 실측은 이랬다:
  #      · 08:27:30 실행  · 08:28:28 패키지가 들어왔다(**1분**)  · 09:28:34 npm 종료(**정확히 1시간**)
  #    종료 코드는 0 이었다 — 즉 «실패»가 아니라 레지스트리 쪽 무언가를 1시간 기다린 것이다.
  #    150초 상한이면 **이미 쓸 수 있는 CLI 를 두고 「설치 실패」라고 거짓 보고**하고,
  #    npm 을 postinstall 도중에 죽일 위험까지 있다.
  #    👉 그래서 뒤에서 돌리고 **바이너리가 나타나는지**만 본다.
  ( nohup npm i -g --silent @higgsfield/cli >/tmp/lt-npm.log 2>&1 & ) >/dev/null 2>&1
  _n=0
  while [ "$_n" -lt 90 ]; do
    ./scripts/_resolve-higgsfield.sh >/dev/null 2>&1 && break
    sleep 3; _n=$((_n+3))
  done
  if ./scripts/_resolve-higgsfield.sh >/dev/null 2>&1; then
    echo "✓ higgsfield CLI (${_n}초 · npm 은 뒤에서 마무리한다)"
  else
    echo "⚠️  higgsfield CLI 가 아직 안 깔렸습니다 — 뒤에서 계속 받는 중 (/tmp/lt-npm.log)"
  fi
fi
HFBIN="$(./scripts/_resolve-higgsfield.sh 2>/dev/null || true)"
[ -n "$HFBIN" ] && echo "export HIGGSFIELD_BIN=$HFBIN" >> "$CLAUDE_ENV_FILE"
# ③-c 🔴 Higgsfield **로그인** — CLI 가 깔린 것과 토큰이 있는 것은 다른 칸이다.
#    이 CLI 는 브라우저 OAuth 로만 로그인한다 — 원격 컨테이너엔 브라우저가 없다.
#    그래서 맥에서 한 번 로그인한 자격 파일을 환경변수로 받아 **여기서 파일로 되돌린다.**
#    (경로는 CLI 가 `HIGGSFIELD_CREDENTIALS_PATH` 로 바꿀 수 있지만 기본 자리에 그냥 쓴다.)
# 🔴 **CLI 가 읽는 자리는 `~/.config/higgsfield/` 다** (2026-09-20 · strace 실측).
#    옛 판은 `~/.higgsfield-cli/` 에 썼다. **CLI 는 거기를 한 번도 안 연다** —
#    `strace -e openat higgsfield auth token` 이 여는 것은
#      /root/.config/higgsfield/credentials.json
#      /root/.config/higgsfield/config.json
#    뿐이다(Go `os.UserConfigDir()`). 그래서 **토큰을 넣어도 로그인이 안 됐고**,
#    아무것도 실패하지 않은 채로 「자격 파일이 있다」만 참이었다(CLAUDE.md §9 의 그 자리).
#    🔴 맥에서 그 파일을 뜨는 경로도 다르다 — macOS 의 `UserConfigDir()` 는
#       `~/Library/Application Support` 라서 **`~/Library/Application Support/higgsfield/credentials.json`** 이다.
#       `docs/USER-TASKS.md` P3 이 적어 둔 `~/.higgsfield-cli/credentials.json` 은 틀렸다.
#    👉 새 자리에 쓰고, 옛 자리에도 같이 둔다(옛 문서·다른 세션이 그 경로를 본다).
if [ -n "${HIGGSFIELD_CREDENTIALS_JSON:-}" ]; then
  for _hd in "$HOME/.config/higgsfield" "$HOME/.higgsfield-cli"; do
    [ -f "$_hd/credentials.json" ] && continue
    mkdir -p "$_hd" && chmod 700 "$_hd"
    printf '%s' "$HIGGSFIELD_CREDENTIALS_JSON" > "$_hd/credentials.json"
    chmod 600 "$_hd/credentials.json"
    # 워크스페이스는 별도 칸이다 — 없으면 `account status` 가 「No workspace selected」로 죽는다.
    [ -n "${HIGGSFIELD_WORKSPACE_ID:-}" ] \
      && printf '{"workspace_id":"%s"}\n' "$HIGGSFIELD_WORKSPACE_ID" > "$_hd/config.json"
  done
  echo "✓ higgsfield 로그인 ← 환경변수 (~/.config/higgsfield · CLI 가 읽는 자리)"
fi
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
