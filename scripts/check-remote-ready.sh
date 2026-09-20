#!/usr/bin/env bash
# 🔴 «이 세션에서 릴스를 어디까지 만들 수 있나» — 한 명령으로 답한다.
#
# 왜 생겼나 (2026-09-16 실측): 사장님이 「폰에서든 맥에서든 대사부터 버퍼 적재까지 다 되게」를
#   요구했는데, 세션마다 **무엇이 막혀 있는지 알 길이 없었다.** 한 세션에서 이걸 알아내느라
#   호스트를 하나씩 curl 하고, 키를 찾고, CLI 를 찾았다 — 그 값이 다음 세션에 하나도 안 남았다.
#   👉 그 조사를 스크립트로 굳힌다. 열면 한 줄로 안다.
#
# 사용법: ./scripts/check-remote-ready.sh [--brief]
#   --brief : 세션 시작 훅용. 막힌 것만 짧게 찍는다(초록은 한 줄로 요약 · 망 검사 5초 상한).
# 종료:   0 = 전 구간 가능 · 1 = 막힌 구간 있음
#
# 🔴 사람이 앱(터미널 없음)에서 쓰므로 **세션 시작 훅이 자동으로 --brief 를 찍는다.**
#    2026-09-16: 사장님께 「이 명령을 돌리세요」라고 안내했더니 칠 자리가 없었다 —
#    앱에서는 명령을 안 친다. 물어보게 만들지 말고 **열면 보이게** 한다.
#
# 🔴 값은 출력하지 않는다 — 있다/없다만 본다.
BRIEF=0
[ "${1:-}" = "--brief" ] && BRIEF=1
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; cd "$ROOT"
[ -f .env ] && set -a && . ./.env 2>/dev/null && set +a

ok(){ [ "$BRIEF" = 1 ] || printf '  ✅ %s\n' "$1"; }
no(){ printf '  ❌ %s\n' "$1"; FAIL=1; }
FAIL=0

TMO=12; [ "$BRIEF" = 1 ] && TMO=5
host(){ # host <이름> <호스트>  — 붙나만 본다(HTTP 코드 무관 · 000 이면 못 붙는다)
  # 🔴 `|| [ "$BRIEF" = 1 ] || echo 000` 을 붙이면 안 된다 — curl 이 실패해도 `-w` 는 이미 000 을 찍어서
  #    «000000» 이 되고, 그러면 «막혔다» 판정이 통째로 새어 나간다 (2026-09-16 실측).
  local c; c="$(curl -s -o /dev/null -w '%{http_code}' --max-time "$TMO" "https://$2/" 2>/dev/null)"
  c="${c: -3}"; [ -n "$c" ] || c=000
  if [ "$c" = "000" ]; then no "$1 — $2 에 못 붙는다 (환경 네트워크 허용 목록에 넣어야 한다 · P2)"; else ok "$1 — $2 (HTTP $c)"; fi
}

[ "$BRIEF" = 1 ] || echo "▶ 어디서 도나"
if [ "${CLAUDE_CODE_REMOTE:-}" = "true" ] || [ ! -d /System/Library ]; then
  [ "$BRIEF" = 1 ] || echo "  · 원격 컨테이너 (Claude Code on the web) — 맥이 아니다"
else
  [ "$BRIEF" = 1 ] || echo "  · 맥 (로컬)"
fi

[ "$BRIEF" = 1 ] || echo "▶ 키"
for k in GEMINI_API_KEY BUFFER_API_KEY R2_ACCOUNT_ID R2_ACCESS_KEY_ID R2_SECRET_ACCESS_KEY R2_BUCKET R2_PUBLIC_BASE; do
  [ -n "${!k:-}" ] && ok "$k" || no "$k 없음 — 환경 설정의 환경변수에 넣는다 (docs/USER-TASKS.md P1)"
done

[ "$BRIEF" = 1 ] || echo "▶ 도구"
command -v ffprobe >/dev/null 2>&1 && ok "ffmpeg/ffprobe" || no "ffmpeg 없음"
[ -x "${CHROME:-}" ] || CHROME="$(./scripts/_resolve-chrome.sh 2>/dev/null || true)"
[ -n "${CHROME:-}" ] && [ -x "$CHROME" ] && ok "Chrome (프레임 렌더)" || no "Chrome 없음"
# 🔴 CLI 와 **로그인**은 다른 칸이다 — 깔려만 있고 토큰이 없으면 `generate create` 가 굽기
#    직전에 죽는다. 그러면 그림값까지 다 쓰고 클립에서 멈춘다(제일 비싼 자리에서).
HF="$(./scripts/_resolve-higgsfield.sh 2>/dev/null || true)"
if [ -n "$HF" ] && [ -x "$HF" ]; then
  ok "higgsfield CLI ($HF)"
  # 🔴 **인증이 필요한 진짜 호출로 본다** — `account status` 로 보면 안 된다.
  #    그건 인증보다 워크스페이스를 **먼저** 보고 「No workspace selected」를 내서,
  #    로그인이 아예 없는 컨테이너에서도 «아는 오류»에 안 걸리고 초록으로 샌다
  #    (2026-09-16 실측 — 이 검사기가 한 번 그렇게 거짓 초록을 냈다).
  #    `model list` 는 토큰이 없으면 「Not authenticated.」라고 분명히 답한다.
  # 🔴 토큰 자체는 절대 찍지 않는다(`auth token` 을 부르지 않는다).
  # 🔴 **위 문단은 고친 게 아니라 옮긴 것이었다** (2026-09-19 실측 · ADR-0439 후속).
  #    `model list` 도 인증보다 **워크스페이스를 먼저** 본다 — 자격이 아예 없는 이 컨테이너에서
  #    「Error: No workspace selected.」를 **exit 0** 으로 내고, 아는 오류에 안 걸려
  #    `*)` 기본값이 **「✅ 전 구간 가능」** 을 찍었다. 시작 훅은 `--brief` 라 사장님 화면엔
  #    경고가 한 줄도 안 떴다. 클립은 그림 **뒤에** 구우므로 그림값을 다 태우고 멈춘다.
  #    → 셋을 고쳤다: ⓐ자격 파일을 **먼저** 본다 ⓑ워크스페이스 문구를 «아는 오류»에 넣는다
  #      ⓒ**기본값을 no 로 뒤집는다** — 모르는 출력은 «통과»가 아니라 «모름»이다.
  # 🔴 **자격 파일은 두 자리를 다 본다** (2026-09-20 맥 실측). CLI 1.1.20 은
  #    `~/.config/higgsfield/credentials.json` 에 쓴다 — 이 레포가 그동안 적어 온
  #    `~/.higgsfield-cli/` 는 **맥에 존재하지 않는 폴더**였다. 그래서 사장님이 시트대로
  #    `cat` 을 쳐도 파일이 안 나왔고, 토큰이 원격에 영영 안 갔고, 그 빈자리를 Veo 가
  #    메웠다(2026-09-20 에 그 우회를 걷었다 · ADR-0008 복원). 둘 다 본다 — 판 차이를 모른다.
  HFCRED_XDG="${XDG_CONFIG_HOME:-$HOME/.config}/higgsfield/credentials.json"
  HFCRED_OLD="$HOME/.higgsfield-cli/credentials.json"
  HFCRED="${HIGGSFIELD_CREDENTIALS_PATH:-}"
  if [ -z "$HFCRED" ]; then
    if   [ -s "$HFCRED_XDG" ]; then HFCRED="$HFCRED_XDG"
    else                            HFCRED="$HFCRED_OLD"; fi
  fi
  if [ -z "${HIGGSFIELD_CREDENTIALS_JSON:-}" ] && [ ! -s "$HFCRED" ]; then
    no "higgsfield 로그인 없음 (자격 파일도 환경변수도 없다) — 맥의 ~/.config/higgsfield/credentials.json 을 HIGGSFIELD_CREDENTIALS_JSON 에 넣는다 (P3). 🔴 Veo 로 우회하지 않는다 — 클립은 Kling 하나다"
  else
    HFS="$(timeout "$TMO" "$HF" model list --video 2>&1 | head -3)"
    case "$HFS" in
      *[Nn]ot\ authenticated*|*auth\ login*|*[Uu]nauthor*|*401*|*[Nn]o\ workspace*|*workspace\ set*)
        no "higgsfield 로그인 없음 — 맥에서 받은 토큰을 환경변수 HIGGSFIELD_CREDENTIALS_JSON 에 넣는다 (P3)" ;;
      *[Vv]ideo*|*model*|*kling*|*[Ii][Dd]*)
        ok "higgsfield 로그인" ;;
      *)
        no "higgsfield 상태를 못 읽었다 — 모르는 응답이라 «된다»로 치지 않는다: ${HFS%%$'\n'*}" ;;
    esac
  fi
else
  no "higgsfield CLI 없음 — npm 패키지다: npm i -g @higgsfield/cli (brew formula 가 아니다 · P3)"
fi

# 🔴 **«끝 = main 도착»(절대룰 8)의 마지막 칸을 아무도 안 쟀다** (2026-09-19 실측).
#    `branch-finish.sh` 는 `gh` 로 PR·머지를 하는데 원격 컨테이너엔 `gh` 가 없다.
#    더 나쁜 건 순서다 — 그 스크립트의 «머지된 PR 로 push 금지» 가드가 `|| true` 라
#    **판정 없이 통과**하고, push 는 **성공**하고, 그다음에 127 로 죽는다.
#    위험한 일은 일어나고 가드는 침묵하고 끝은 안 난다.
if command -v gh >/dev/null 2>&1; then
  ok "gh CLI (branch-finish 가 PR·머지까지 간다)"
else
  no "gh 없음 — ./scripts/branch-finish.sh 가 PR 직전에 죽는다. 이 세션은 GitHub MCP 로 PR·머지한다 (push 는 스크립트가 이미 했다)"
fi

[ "$BRIEF" = 1 ] || echo "▶ 망"
host "음성·그림" generativelanguage.googleapis.com   # 🔴 클립은 여기가 아니라 higgsfield 다 (Veo 폐기 · 2026-09-20)
host "클립·립싱크(Higgsfield)" api.higgsfield.ai
host "버퍼 적재"            api.buffer.com
host "벤치마크 취득"        www.instagram.com
[ -n "${R2_ACCOUNT_ID:-}" ] && host "R2 보관" "${R2_ACCOUNT_ID}.r2.cloudflarestorage.com"

echo
if [ "$FAIL" = 0 ]; then
  echo "✅ 전 구간 가능 — 대사부터 버퍼 적재까지 이 세션에서 다 된다"
else
  echo "🔴 막힌 구간이 있다 — 위 ❌ 를 docs/USER-TASKS.md «폰에서 굽기» P1~P3 으로 푼다."
  echo "   P1 환경변수 · P2 네트워크 허용 목록 · P3 higgsfield CLI"
fi
exit "$FAIL"
