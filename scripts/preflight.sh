#!/usr/bin/env bash
# Little Tale 마케팅 — «이 기계에서 무엇이 되나» 한 화면 (읽기 전용)
#
# 사용법:
#   ./scripts/preflight.sh              # 연결 · 도구 · 키를 한 번에
#   ./scripts/preflight.sh --hosts      # 외부 연결만 (빠름)
#
# 🔴 왜 생겼나 (2026-08-19): 맥이 아닌 곳(웹·원격 세션, 폰에서 띄운 세션)에서 파이프라인을
#    돌리려다 **막힌 것을 하나씩 따로 발견하느라** 턴을 다 썼다. ffmpeg 없음 → 알고 보니
#    boto3도 없음 → 알고 보니 Buffer 가 차단 → 알고 보니 텔레그램도 차단 → .env 도 없음.
#    각각은 1초면 아는 사실인데 순서대로 얻어맞았다. 그래서 **한 번에 다 본다.**
#
# 🔴 값은 절대 출력하지 않는다. 키는 «있다/없다»만 본다 (check-keys.sh 와 같은 규율).
#    check-keys.sh 와 겹치지 않는다 — 저건 «키가 실제로 통하나»(눌러본다), 이건
#    «이 기계에서 애초에 닿기는 하나»(연결·도구). 키 없이도 돌아간다.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; cd "$ROOT"

HOSTS_ONLY=0
[ "${1:-}" = "--hosts" ] && HOSTS_ONLY=1

# .env 는 «비어 있는 값만» 채운다 — 셸에서 준 값이 이긴다 (publish-buffer.sh 와 같은 규율)
if [ -f .env ] && [ -z "${LT_IGNORE_ENV_FILE:-}" ]; then
  while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in ''|'#'*) continue ;; esac
    case "$line" in *=*) ;; *) continue ;; esac
    k="${line%%=*}"; v="${line#*=}"
    case "$k" in ''|*[!A-Za-z0-9_]*) continue ;; esac
    v="${v%\"}"; v="${v#\"}"; v="${v%\'}"; v="${v#\'}"
    [ -n "${!k:-}" ] || export "$k=$v"
  done < .env
fi

MAKE_BAD=0; SHIP_BAD=0

# probe <호스트> <용도> <만들기|내보내기>
probe() {
  local host="$1" why="$2" side="$3" code
  code="$(curl -sS --max-time 12 -o /dev/null -w '%{http_code}' "https://$host/" 2>/dev/null)"
  if [ "$code" = "000" ]; then
    printf '    ❌ %-38s %s\n' "$host" "$why"
    [ "$side" = "만들기" ] && MAKE_BAD=$((MAKE_BAD+1)) || SHIP_BAD=$((SHIP_BAD+1))
  else
    printf '    ✅ %-38s %s\n' "$host" "$why"
  fi
}

echo "▶ 이 기계에서 무엇이 되나 · $(date +%F) · $(uname -s)"
echo
echo "① 외부 연결"
echo "  ── 만드는 쪽 ──"
probe generativelanguage.googleapis.com "장면 이미지 · TTS · Veo 클립"  만들기
probe www.googleapis.com                "YouTube 실지표 수집"           만들기
probe fonts.googleapis.com              "브랜드 폰트(고운돋움·주아)"    만들기
probe pypi.org                          "ffmpeg·boto3 설치처"           만들기
echo "  ── 내보내는 쪽 ──"
probe api.buffer.com                    "Buffer 큐 적재"                내보내기
probe mcp.buffer.com                    "Buffer MCP(채널·큐 조회)"      내보내기
probe api.telegram.org                  "폰 인계"                       내보내기
# R2 는 계정마다 도메인이 달라 .env 에서 꺼낸다. 없으면 그 사실만 알린다.
if [ -n "${R2_PUBLIC_BASE:-}" ]; then
  R2H="${R2_PUBLIC_BASE#*://}"; R2H="${R2H%%/*}"
  probe "$R2H"                          "R2 공개 URL(발행 시점에 여기를 가지러 온다)" 내보내기
else
  echo "    ⚠️  R2_PUBLIC_BASE 가 없어 R2 공개 도메인은 못 봤습니다"
fi
if [ -n "${R2_ACCOUNT_ID:-}" ]; then
  probe "${R2_ACCOUNT_ID}.r2.cloudflarestorage.com" "R2 업로드" 내보내기
fi

if [ "$HOSTS_ONLY" -eq 1 ]; then
  echo
  [ "$SHIP_BAD" -eq 0 ] && echo "내보내기 경로 열림" || echo "내보내기 경로 ${SHIP_BAD}곳 막힘"
  exit 0
fi

echo
echo "② 도구"
tool() { # tool <명령> <용도>
  if command -v "$1" >/dev/null 2>&1; then printf '    ✅ %-12s %s\n' "$1" "$2"
  else printf '    ❌ %-12s %s\n' "$1" "$2"; return 1; fi
}
TOOL_BAD=0
tool python3 "전부"                     || TOOL_BAD=1
tool jq      "Buffer 페이로드 · 원장"   || TOOL_BAD=1
tool curl    "API 호출"                 || TOOL_BAD=1
tool ffmpeg  "릴스 합성"                || TOOL_BAD=1
tool ffprobe "길이·해상도 검사"         || TOOL_BAD=1
if python3 -c "import boto3" >/dev/null 2>&1; then printf '    ✅ %-12s %s\n' "boto3" "R2 업로드"
else printf '    ❌ %-12s %s\n' "boto3" "R2 업로드"; TOOL_BAD=1; fi
# 렌더용 브라우저 — 이름도 자리도 여럿이라 하나라도 있으면 통과.
# 🔴 Playwright 자리는 **버전이 박힘 폴더**다(`chromium-1194/`). 고정 경로로 찾으면
#    「분명히 있는데 없다고 나온다」가 된다 — 2026-08-19 에 실제로 그러했다.
BROWSER=""
for b in chromium chromium-browser google-chrome; do
  command -v "$b" >/dev/null 2>&1 && { BROWSER="$(command -v "$b")"; break; }
done
if [ -z "$BROWSER" ]; then
  for b in "${CHROME:-}" "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" /opt/pw-browsers/chromium \
           "${PLAYWRIGHT_BROWSERS_PATH:-/opt/pw-browsers}"/chromium-*/chrome-linux/chrome \
           "${PLAYWRIGHT_BROWSERS_PATH:-/opt/pw-browsers}"/chromium_headless_shell-*/chrome-linux/headless_shell; do
    [ -x "$b" ] && { BROWSER="$b"; break; }
  done
fi
[ -n "$BROWSER" ] && printf '    ✅ %-12s %s\n' "브라우저" "카드뉴스 렌더" \
                  || { printf '    ❌ %-12s %s\n' "브라우저" "카드뉴스 렌더"; TOOL_BAD=1; }

echo
echo "③ 키 (있다/없다만 — 값은 안 찍습니다)"
KEY_BAD=0
key() { # key <이름> <용도>
  if [ -n "${!1:-}" ]; then printf '    ✅ %-22s %s\n' "$1" "$2"
  else printf '    ❌ %-22s %s\n' "$1" "$2"; KEY_BAD=$((KEY_BAD+1)); fi
}
key GEMINI_API_KEY      "장면·TTS·Veo"
key BUFFER_API_KEY      "큐 적재"
key R2_ACCOUNT_ID       "R2"
key R2_ACCESS_KEY_ID    "R2"
key R2_SECRET_ACCESS_KEY "R2"
key R2_BUCKET           "R2"
key R2_PUBLIC_BASE      "R2 공개 도메인"
key TELEGRAM_BOT_TOKEN  "폰 인계"
key TELEGRAM_CHAT_ID    "폰 인계"

echo
echo "────────────────────────────────────────"
if [ "$MAKE_BAD" -eq 0 ] && [ "$TOOL_BAD" -eq 0 ]; then
  echo "🟢 만들기: 가능 (대본 → 장면 → 클립 → 합성)"
else
  echo "🔴 만들기: 불가"
  [ "$TOOL_BAD" -ne 0 ] && echo "   도구가 빠졌습니다 → ./scripts/setup-cloud.sh"
  [ "$MAKE_BAD" -ne 0 ] && echo "   호스트가 막혔습니다 → 환경 egress 정책을 여세요"
fi
if [ "$SHIP_BAD" -eq 0 ] && [ "$KEY_BAD" -eq 0 ]; then
  echo "🟢 내보내기: 가능 (R2 → Buffer → 폰)"
else
  echo "🔴 내보내기: 불가"
  [ "$SHIP_BAD" -ne 0 ] && echo "   호스트 ${SHIP_BAD}곳이 막혔습니다 — 이건 **조직 egress 정책**이라"
  [ "$SHIP_BAD" -ne 0 ] && echo "   코드로 못 푼니다. 환경 설정에서 여세요(우회 금지)."
  [ "$KEY_BAD" -ne 0 ] && echo "   키 ${KEY_BAD}개가 없습니다 — .env 또는 환경변수로 넣으세요."
fi
echo
echo "키가 «실제로 통하는지»는 여기서 안 봅니다 → ./scripts/check-keys.sh"
