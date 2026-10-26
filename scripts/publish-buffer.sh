#!/usr/bin/env bash
# Little Tale 마케팅 — 승인본을 R2 에 올리고 Buffer 큐에 꽂는다 (ADR-0025)
#
# 사용법:
#   ./scripts/publish-buffer.sh output/drafts/2026-08-16-미워              # 큐 다음 자리
#   ./scripts/publish-buffer.sh <폴더> --at 2026-08-19T10:00:00.000Z       # 시각 지정(UTC)
#   ./scripts/publish-buffer.sh <폴더> --dry-run                           # 안 올리고 페이로드만
#   ./scripts/publish-buffer.sh <폴더> --at <ISO> --replace <옛 post_id>   # 재업로드 — 새 글 확인 뒤 옛 글 삭제 (2026-10-16)
#
# 왜 두 단계인가: Buffer API 에는 파일 업로드가 없다. 미디어는 «공개 HTTPS 직링크»여야 하고
# Buffer 는 예약 시점이 아니라 **발행 시점**에 그 URL 을 가지러 온다
# (`docs/EXTERNAL-FACTS.md`). 그래서 R2 업로드(upload-r2.py) → createPost 순서다.
#
# 🔴 이건 «게시»가 아니라 «큐 적재»다. 실제 발행 버튼은 사람이 Buffer 에서 누른다
#    (절대룰: 대외 노출물은 사람 승인 — PRINCIPLES P8).
#
# 전제(.env): BUFFER_API_KEY, R2_* 5종. 채널은 BUFFER_CHANNEL_ID 로 고정하거나 자동 조회.
set -euo pipefail
# 🔴 전 세션 정지 신호 (2026-08-25 · scripts/halt.sh). 「조용히 틀린 산출물」이 나오는
#    상태에서 다른 세션이 이걸 돌리는 걸 막는다. 손 통지는 한 곳만 놓쳐도 뚫린다.
# 🔴 **경로를 `$0` 에서 뽑으면 안 된다** (2026-08-27 실측 — 렌더가 이것 때문에 죽었다).
#    아래 «실행 중 편집 방어»가 자기를 `$TMPDIR` 로 복사해 `exec` 하므로, 두 번째 패스에서는
#    `$0` 가 임시본이고 `dirname "$0"` 는 `$TMPDIR` 다 — `halt.sh` 가 거기 있을 리 없다.
#    그러면 `|| exit 3` 이 물려 **정지 신호와 무관하게 항상 exit 3** 이 된다.
#    CLAUDE.md §8: 「안전한 척만 하는 가드는 없는 가드보다 나쁘다」 — 정확히 그 상태였다.
"${LT_ROOT:-$(cd "$(dirname "$0")/.." && pwd)}/scripts/halt.sh" check publish || exit 3

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
API="https://api.buffer.com"

DIR=""; AT=""; DRY=0; THUMB=""; REPLACE=""
# 🔴 F1 (심판 재현, 2026-08-29): 채널 값을 언어 판정 전에 미리 안 채운다. 예전엔 여기서
#    바로 `CHANNEL_ID="${BUFFER_CHANNEL_ID:-}"` 로 채웠는데, 그러면 아래 en 가드의
#    `${CHANNEL_ID:-${BUFFER_CHANNEL_ID_EN:-}}` 폴백이 «이미 안 비어 있어» 절대 안 뜬다
#    — `BUFFER_CHANNEL_ID`(docs/AUTOMATION.md 가 한국 채널 고정용으로 안내하는 값,
#    즉 실 .env 에 이미 들어있을 값)가 그대로 영문 편에 새 버린다. `--channel` 만
#    별도 변수(CHANNEL_FLAG)로 받아두고, 실제 CHANNEL_ID 는 언어를 정한 뒤
#    "언어에 맞는 출처"에서만 채운다(아래 «채널 출처 구분» 절).
CHANNEL_FLAG=""
while [ $# -gt 0 ]; do
  case "$1" in
    --at) AT="${2:?--at 에는 ISO8601 UTC 가 필요합니다 (예: 2026-08-19T10:00:00.000Z)}"; shift 2 ;;
    # 🔴 --replace <옛 post_id> — 재업로드가 옛 글을 지운다 (2026-10-16 · EP.34 가 큐에 둘이던 자리).
    #    새 글이 «scheduled» 로 굳은 뒤에만 지우고(§4-a), 삭제는 buffer-delete-post.sh 가 한다.
    #    `${2:?}` 는 빈 값만 잡는다 — 다음 옵션(`--dry-run`)을 값으로 먹는 걸 막으려 `-` 로 시작하면 거절한다.
    --replace)
      if [ -z "${2:-}" ] || [ "${2#-}" != "$2" ]; then echo "❌ --replace 에는 옛 post_id 가 필요합니다" >&2; exit 2; fi
      REPLACE="$2"; shift 2 ;;
    --channel) CHANNEL_FLAG="${2:?--channel 에는 채널 ID 가 필요합니다}"; shift 2 ;;
    # 🔴 --thumb 는 **막혔다** (2026-08-26 00:1x 실측). 스키마에 VideoAssetInput.thumbnailUrl
    #    이 «있지만» createPost 가 거절한다: 「social networks do not accept custom video
    #    thumbnail images … set metadata.thumbnailOffset (IG·TikTok·Pinterest only)」.
    #    → 커버는 영상 «속» 프레임이어야 한다. 그래서 커버를 영상 머리 0.4초로 붙이고
    #    BUFFER_THUMBNAIL_MS=200(커버 한가운데)으로 오프셋을 잡는다 (2026-08-26 사용자
    #    확정 「영상 머리에 커버 0.4초」· EXTERNAL-FACTS 그리드 크롭 행).
    --thumb) echo "❌ --thumb 는 폐기됐다 — Buffer 가 thumbnailUrl 을 거절한다 (위 주석). 커버는 영상 머리 0.4초 + BUFFER_THUMBNAIL_MS=200 으로 넣어라"; exit 1 ;;
    --dry-run) DRY=1; shift ;;
    # 🔴 **옛 시대 캡션을 일부러 올릴 때의 문** (2026-10-02 · ADR-0604 D6). «왜»를 반드시
    #    적는다 — 이유 없는 문은 금방 기본값이 된다(`meta.defaultsWaive` 와 같은 관용구).
    --caption-era-waive) CAP_WAIVE="${2:?--caption-era-waive 에는 «왜» 한 줄이 필요합니다}"; shift 2 ;;
    -*) echo "❌ 모르는 옵션: $1"; exit 1 ;;
    *) DIR="$1"; shift ;;
  esac
done
[ -n "$DIR" ] || { echo "❌ 폴더 경로가 필요합니다 (예: output/drafts/2026-08-16-미워)"; exit 1; }
[ -d "$DIR" ] || { echo "❌ 폴더가 없습니다: $DIR"; exit 1; }

# 🔴 F4 후속(심판 지적, 2026-08-29): `LT_FAKE_CHANNELS` 는 시험 전용 손잡이다 —
#    실전(`--dry-run` 없음)에 켜져 있으면 실 채널 조회 대신 가짜 값을 쓰게 되는데,
#    안내 한 줄만으로는 방어선이 못 된다(이 레포가 계속 밟은 «안 터지고 조용히
#    틀리는 문»과 같은 모양이고, 하필 이 태스크가 그걸 막으려고 만든 것이다).
#    그래서 조용히 무시하지 않고 **거절**한다 — 무시하면 사람이 시험한 줄 알고
#    실전을 돌린 셈이 된다. R2·Buffer 어느 쪽에도 아직 네트워크가 안 닿은
#    시점(.env 로드보다도 앞)에 걸어서, 이 거절이 항상 API 호출보다 먼저 난다.
if [ "$DRY" -eq 0 ] && [ -n "${LT_FAKE_CHANNELS:-}" ]; then
  echo "❌ 시험 전용 손잡이(LT_FAKE_CHANNELS)가 실전 실행에 켜져 있습니다."
  echo "   → 셸에서 LT_FAKE_CHANNELS 를 unset 하거나 --dry-run 으로 돌리세요."
  exit 1
fi

# .env 는 «비어 있는 값만» 채운다 — 셸에서 준 값이 이긴다.
# (`set -a; . .env` 는 반대로 셸 값을 덮어써서 테스트·일회성 오버라이드가 불가능했다.
#  upload-r2.py 의 load_env 도 os.environ 우선이라 둘의 우선순위가 같아진다.)
if [ -f "$ROOT/.env" ] && [ -z "${LT_IGNORE_ENV_FILE:-}" ]; then
  while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in ''|'#'*) continue ;; esac
    case "$line" in *=*) ;; *) continue ;; esac
    k="${line%%=*}"; v="${line#*=}"
    case "$k" in ''|*[!A-Za-z0-9_]*) continue ;; esac
    v="${v%\"}"; v="${v#\"}"; v="${v%\'}"; v="${v#\'}"
    [ -n "${!k:-}" ] || export "$k=$v"
  done < "$ROOT/.env"
fi
BUFFER_API_KEY="${BUFFER_API_KEY:-}"
# 🔴 **커튼이 생기면서 200ms 가 틀린 자리가 됐다** (2026-09-11 · ADR-0362).
#    인스타 프로필 그리드에 뜨는 건 «커스텀 썸네일»이 아니라 **영상 속 한 프레임**이고
#    (Buffer 가 thumbnailUrl 을 거절한다 — 위 주석), 그 자리를 여기 오프셋이 고른다.
#    200ms 는 «커버 0.4초의 한가운데»였다. 지금 머리는 `커튼 $curtainSec + 썸네일
#    $coverSec` 이라 200ms 지점은 **닫힌 빨간 커튼**이다 — 그대로 두면 그리드 타일이
#    전부 커튼이 된다(계정의 얼굴이 커튼 아홉 장).
#    👉 대본에서 읽어 **커튼이 끝난 뒤 썸네일 한가운데**를 고른다. 커튼이 없으면 옛 값
#    그대로다. 환경변수로 준 값이 있으면 그게 이긴다(수동 조정 여지를 남긴다).
if [ -z "${BUFFER_THUMBNAIL_MS:-}" ]; then
  # 🔴 **커튼이 있는 편만** 계산한다. 옛 편은 예전처럼 0(=«안 정함»)이다 — 여기서
  #    전 편의 기본을 바꾸면 재고의 그리드 타일이 말없이 다른 프레임이 된다.
  #    「publish-buffer.test.sh」 가 그 기본값을 핀으로 잡고 있다.
  BUFFER_THUMBNAIL_MS="$(python3 -c "
import json,sys
try: m=json.load(open(sys.argv[1]+'/storyboard.json',encoding='utf-8')).get('meta') or {}
except Exception: m={}
# 🔴 **훅 박스 v2 는 «meta.thumbAt» 이 정한다** (2026-10-02 · ADR-0607).
#    v2 엔 앞 커버가 없다 — 그리드에 뜰 한 장을 «영상 안의 프레임»으로 사람이 고르고
#    그 값을 여기서 Buffer «thumbnailOffset» 으로 넘긴다. 아래 커튼 계산은 커버가
#    있던 시절의 산식이라 v2 에선 뜻이 없다. «check-storyboard» S127 이 이 칸을 본다.
if str(m.get('layout') or '') == 'hookbox-v2':
    print(int(float(m.get('thumbAt') or 0))); raise SystemExit
if not str(m.get('series') or '').strip():
    print(0); raise SystemExit
cur = float(m.get('curtainSec', 0.6) or 0)
cov = max(0.4, float(m.get('coverSec') or 0.4))
# 🔴 **앞 썸네일 기본값이 두 기계에서 갈려 있었다** (2026-09-18 실측).
#    「prepend-cover.sh」 는 2026-09-14 이후 편에 앞 썸네일 **0.2초**를 기본으로 세우는데
#    (HEAD_SPEC_SINCE), 이 스크립트는 그 기본을 **0** 으로 읽었다. 그래서 lead 갈래를
#    안 타고 「커튼 + 커버/2」 로 갔고, 커튼 뒤 썸네일이 없어진 편(S105 · coverSec 0)에서는
#    그 지점이 **본편 한복판**이다 — 그리드 타일이 제목 없는 아무 프레임이 된다.
#    👉 같은 날짜 기준을 여기서도 쓴다. 파생값이 두 곳에 있으면 반드시 갈린다(CLAUDE.md §9).
import os, re
_fd = re.match(r'(\d{4}-\d{2}-\d{2})', os.path.basename(sys.argv[1].rstrip('/')))
_new_head = bool(_fd and _fd.group(1) >= '2026-09-14')
_lv = m.get('coverLeadSec')
# 🔴 **여는 커튼이 꺼져도 앞 썸네일은 선다** (2026-09-20 실측 · PR #346 과 같은 자리).
#    옛 조건 \`lead = 0.0 if cur == 0\` 은 «커튼 없음 = 옛 편 = 앞 썸네일 없음»에 기대고
#    있었는데, 여는 커튼이 기본 0 이 되면서 그 가정이 깨졌다. 그러면 lead 갈래를 안 타고
#    옛 식(cur + cov/2)으로 떨어지고, coverSec 0 이 \`or 0.4\` 에 걸려 **200ms** 가 나온다 —
#    앞 썸네일이 0~199ms 라 200ms 는 **본편 첫 프레임**이다(실측: 2026-10-02-저리가).
#    그리드 타일이 제목 없는 아무 프레임이 되는 건 이 값이 막으려던 바로 그 사고다.
lead = (max(0.0, float(_lv)) if _lv is not None else (0.2 if _new_head else 0.0))
# 🔴 **머리가 통째로 없는 편이 생겼다** (2026-09-24 · ADR-0520). 진단 §6-1 ①: EP.17~ 는
#    커버를 영상 앞에 안 붙인다(coverLeadSec 0) — 0초부터 이미 움직이는 장면이 나와야 한다.
#    그러면 오프셋을 «고르면 안 된다»: 위 식은 lead 가 0 이면 옛 갈래(cur + cov/2)로 떨어지고,
#    cov 가 \`max(0.4, …)\` 라 커버가 없어도 **200ms** 를 찍는다 — 본편 한복판 프레임이다.
#    👉 머리를 prepend-cover.sh 와 **같은 식으로** 다시 세서, 0 이면 0(=«안 정함»)을 준다.
#    0 이면 인스타·Buffer 가 **첫 프레임**을 쓴다. 새 규격은 그 자리에 여는 판(f-open ·
#    큰 손글씨 인용이 화면 한가운데)이 서 있어서 그리드 4:5 크롭에 온전히 든다.
_cv = m.get('coverSec')
_sec_head = (0.0 if _cv is None else max(0.0, float(_cv))) if _new_head else cov
if _sec_head + cur + lead <= 0:
    print(0); raise SystemExit
print(int(round((lead / 2 if lead > 0 else cur + cov / 2) * 1000)))" "$DIR")"
  [ "${BUFFER_THUMBNAIL_MS}" = "0" ] || \
    echo "   🖼  그리드 썸네일 = ${BUFFER_THUMBNAIL_MS}ms ($([ "${BUFFER_THUMBNAIL_MS}" -le 400 ] && echo '앞 썸네일 한가운데 · 2026-09-13' || echo '커튼 뒤 썸네일 한가운데'))"
fi
THUMB_MS="${BUFFER_THUMBNAIL_MS:-0}"

# ── 언어 가드 (2026-08-29 · F1 수정 2026-08-29) ─────────────────────────────
# 🔴 언어는 폴더와 대본이 **둘 다** 말해야 한다. 하나만 보면 «영문 폴더에 든 한국어
#    대본»을 못 잡는다. 그리고 못 잡으면 영문 편이 한국 계정 큐에 꽂히고 에러가 안 난다.
# 🔴 `meta.lang` 오타(예: "kr")는 `_locale_loader.resolve()` 가 ValueError 를 던진다.
#    생 파이썬 트레이스백 대신 이 스크립트 형식의 에러로 잡아 사람이 읽게 한다(F3).
SB_LANG="$(python3 -c "
import json,os,sys
sys.path.insert(0,'$ROOT/scripts'); import _locale_loader as _locale
p=os.path.join('$DIR','storyboard.json')
try:
    print(_locale.resolve(json.load(open(p,encoding='utf-8')).get('meta')) if os.path.exists(p) else 'ko')
except ValueError as e:
    print('ERR:' + str(e))
")"
case "$SB_LANG" in
  ERR:*)
    echo "❌ 대본 meta.lang 이 이상합니다 — ${SB_LANG#ERR:}"
    echo "   meta.lang 은 ko 또는 en 이어야 합니다."
    exit 1 ;;
esac
case "$DIR" in */output/en/*|output/en/*) DIR_LANG=en ;; *) DIR_LANG=ko ;; esac
if [ "$SB_LANG" != "$DIR_LANG" ]; then
  echo "❌ 언어가 어긋납니다 — 폴더=$DIR_LANG · 대본 meta.lang=$SB_LANG"
  echo "   둘이 같아야 합니다. 대본을 고치거나 폴더를 옮기세요."
  exit 1
fi
LANG_CODE="$SB_LANG"
# 🔴 `source.json` 을 읽어 «어느 편의 영문판인가»를 사람이 보는 자리에 찍는다.
#    T8 의 CONTRACTS 가 이 스크립트를 source.json 의 «읽는 쪽»으로 선언한다 — 실제로
#    안 읽으면 그 계약이 거짓이 되고 check-harness 가 «죽은 산출물»로 잡는다.
if [ -f "$DIR/source.json" ]; then
  echo "  · 원본 $(python3 -c "import json;print(json.load(open('$DIR/source.json'))['ko_folder'])")"
fi

# ── 채널 출처 구분 (F1) ──────────────────────────────────────────────────────
# 🔴 심판 재현: `BUFFER_CHANNEL_ID` 는 docs/AUTOMATION.md 가 «한국 채널 고정용»으로
#    안내하는 값이다 — 즉 실 .env 에 이미 들어있을 값. 언어를 안 가리고 아무 채널
#    변수나 집으면, 이 값이 그대로 영문 편에 새서 이 태스크가 막으려던 사고가 그대로
#    난다. 그래서 채널은 **언어를 정한 뒤, 언어에 맞는 출처에서만** 채운다:
#    · `--channel`(CHANNEL_FLAG) — 사람이 명시한 탈출구. 언어 무관 최우선.
#    · en → `BUFFER_CHANNEL_ID_EN` 만. `BUFFER_CHANNEL_ID` 는 안 본다.
#    · ko → `BUFFER_CHANNEL_ID` 만(지금까지 동작 그대로). `BUFFER_CHANNEL_ID_EN` 은
#      안 본다 — 비어 있으면 아래 자동조회 블록이 그대로 이어받는다(회귀 0).
if [ -n "$CHANNEL_FLAG" ]; then
  CHANNEL_ID="$CHANNEL_FLAG"
elif [ "$LANG_CODE" = "en" ]; then
  CHANNEL_ID="${BUFFER_CHANNEL_ID_EN:-}"
  if [ -z "$CHANNEL_ID" ]; then
    echo "❌ 영문 편인데 BUFFER_CHANNEL_ID_EN 이 없습니다."
    if [ -n "${BUFFER_CHANNEL_ID:-}" ]; then
      echo "   BUFFER_CHANNEL_ID 는 한국 채널 고정용이라 영문 편에는 안 씁니다."
    fi
    echo "   🔴 자동조회로 폴백하지 않습니다 — 자동조회는 «첫 인스타 채널»을 집어서"
    echo "      영문 편이 한국 계정 큐에 꽂히고 **에러가 안 납니다.**"
    echo "   → .env 에 BUFFER_CHANNEL_ID_EN 을 넣거나 --channel 로 주세요."
    exit 1
  fi
else
  CHANNEL_ID="${BUFFER_CHANNEL_ID:-}"
fi

if [ -z "$BUFFER_API_KEY" ] && [ "$DRY" -eq 0 ]; then
  cat <<'EOF'
❌ Buffer 자격증명이 없습니다 (.env 의 BUFFER_API_KEY).

준비 절차 (docs/AUTOMATION.md §Buffer 큐 적재):
  1) buffer.com 가입 → 인스타 채널 연결 (무료 플랜: 채널 3개, 채널당 대기 10개)
  2) https://publish.buffer.com/settings/api 에서 API 키 발급
  3) .env 에  BUFFER_API_KEY=...   (그리고 셸에도 export — MCP 가 같은 키를 씁니다)

지금은 건너뜁니다. --dry-run 으로 페이로드만 확인할 수 있어요.
EOF
  exit 2
fi

SLUG="$(basename "$DIR")"
CAPTION_FILE="$DIR/caption.txt"
[ -f "$CAPTION_FILE" ] || { echo "❌ caption.txt 가 없습니다: $CAPTION_FILE"; exit 1; }
CAPTION="$(cat "$CAPTION_FILE")"

# ── 폐기된 산출물이 인스타에 닿지 못하게 (ADR-0087 · 2026-08-31 신설) ──────────
# 🔴 R2 업로드보다 **앞**에 둔다. 뒤에 두면 거절해도 업로드는 이미 돌아 있다
#    (2026-08-20 에 12편이 거절당하면서 R2 만 12번 돈 전례가 아래 §메타데이터에 적혀 있다).
. "$ROOT/scripts/_retired-comment.sh"
lt_comment_guard "$DIR" "$SLUG" || exit 1

# 문자열 → GraphQL 문자열 리터럴. GraphQL 의 이스케이프는 JSON 과 같아서 jq -Rs 로 안전하다
# (캡션에는 개행·따옴표·이모지가 들어간다 — 손으로 감싸면 반드시 깨진다).
q() { printf '%s' "$1" | jq -Rs .; }

# ── 무엇을 올리나: 릴스(reel.mp4) 인가 카드뉴스(slide-*.png) 인가 ───────────────
FILES=(); KIND=""
if [ -f "$DIR/reel.mp4" ]; then
  KIND="reel"; FILES=("$DIR/reel.mp4")
else
  # 장 순서 = 캐러셀 순서다. slide-0 … slide-9 는 사전순으로 뒤집히지 않지만
  # 두 자리(slide-10)가 생기면 뒤집힌다 → sort -V 로 숫자 순서를 고정한다.
  ALL=()
  while IFS= read -r line; do ALL+=("$line"); done \
    < <(ls "$DIR"/slide-*.png 2>/dev/null | sort -V)
  if [ "${#ALL[@]}" -gt 10 ]; then
    # 조용히 자르지 않는다 — 잘린 채 큐에 들어가면 «다 올라간 줄 알고» 발행된다
    echo "⚠️  ${#ALL[@]}장인데 인스타 캐러셀 상한은 10장입니다. 앞 10장만 올립니다:"
    i=10; while [ "$i" -lt "${#ALL[@]}" ]; do echo "    빠짐 · $(basename "${ALL[$i]}")"; i=$((i+1)); done
  fi
  # 🔴 혼합 캐러셀 (2026-09-04 · ADR-0259 · 사용자 확정). 어떤 장에 `motion/slide-N.mp4`
  #    가 있으면 **그 장만 영상**으로 올린다 — 카드뉴스는 정지본인데 CTA 만 움직이는
  #    편이 있다. 장 «순서»는 그대로다: 영상이든 이미지든 slide-N 자리가 N 번째 칸이다.
  #    KINDS[] 가 칸마다 v/i 를 든다 (bash 3.2 라 연관배열을 못 쓴다).
  KINDS=()
  i=0; while [ "$i" -lt "${#ALL[@]}" ] && [ "$i" -lt 10 ]; do
    _png="${ALL[$i]}"
    _n="$(basename "$_png" .png)"; _n="${_n#slide-}"
    _mp4="$DIR/motion/slide-$_n.mp4"
    if [ -f "$_mp4" ]; then FILES+=("$_mp4"); KINDS+=("v")
    else                    FILES+=("$_png"); KINDS+=("i"); fi
    i=$((i+1))
  done
  [ "${#FILES[@]}" -gt 0 ] && KIND="cardnews"
fi
[ -n "$KIND" ] || { echo "❌ 올릴 미디어가 없습니다 (reel.mp4 도 slide-*.png 도 없음): $DIR"; exit 1; }
_NV=0; for _k in ${KINDS[@]+"${KINDS[@]}"}; do [ "$_k" = "v" ] && _NV=$((_NV+1)); done
# 🔴 `${_NV:+…}` 를 쓰면 «0» 도 비어 있지 않아서 「영상 0칸」이 찍힌다 (짝 시험이 잡았다)
_VN=""; [ "$_NV" -gt 0 ] && _VN=" (영상 $_NV칸)"
echo "▶ $SLUG · $KIND · ${#FILES[@]}개 파일$_VN"

# ── 1-a) 🔴 **캡션 자는 적재 직전에 선다** ── (2026-10-02 사장님 지시 · ADR-0604 D6) ──────
# 사장님 지시 원문: 「항상 캡션은 이렇게 작성해야한다고 **버퍼에 올릴때**」.
# 🔴 그 「항상」이 지켜지는 자리는 문서가 아니라 **여기**다. 이 스크립트는 캡션을 Buffer 로
#    나르면서 **규격을 한 줄도 안 보고 있었다** — 「규칙은 있고 배선이 없던 자리」(§3-b)의
#    네 번째 사례이고, 캡션은 적재되면 그 뒤로 사람이 손으로 고치는 수밖에 없다.
# 🔴 **R2 업로드보다 앞에 선다.** 무료 검사를 먼저 돌려야 반려될 캡션에 업로드를 안 태운다
#    (`gen-clips.sh` 의 승인 가드가 `generate cost` 바로 앞에 선 것과 같은 이유다).
# 🔴 **릴스만 본다.** 카드뉴스는 다른 트랙이고 캡션 꼴도 시리즈마다 다르다
#    (`.claude/skills/make-cardnews/SKILL.md` §3 — 릴스 자를 대면 전부 반려된다).
# 🔴 소급 0: 옛 정보형 캡션(✨ 왜 효과 · 📌 실천 · 🙋 없음)을 **일부러** 다시 올릴 일이 있으면
#    `--caption-era-waive "<왜>"` 로 «왜»를 남긴다. 이유 없는 문은 기본값이 된다.
if [ "$KIND" = "reel" ]; then
  CAP_OUT="$(python3 - "$ROOT/scripts/check-comment.py" "$CAPTION_FILE" "$DIR" <<'PYCAP'
import importlib.util, sys
spec = importlib.util.spec_from_file_location("cc", sys.argv[1])
cc = importlib.util.module_from_spec(spec); spec.loader.exec_module(cc)
text = open(sys.argv[2], encoding="utf-8").read()
folder = sys.argv[3]
if cc.caption_is_v7_story(text):
    err, warn = cc.check_caption_v7_story(text, folder)
    for e in err:
        print("ERR\t" + e)
    for w in warn:
        print("WARN\t" + w)
elif cc.caption_is_v7(text):
    print("ERR\t옛 정보형 캡션이다 (✨ 왜 효과 · 📌 실천 · ─── 칸 나열형 · 🙋 가 없다) — "
          "버퍼에 올리는 릴스 캡션은 **항상** 이야기형이다 (사장님 확정 2026-10-02)")
else:
    print("ERR\t이야기형이 아니다 — 🙋 로 열고 🧠 💡 🌱 💬 가 순서대로 서야 한다 "
          "(docs/CAPTION-COMMENT.md §v7-1 · ADR-0730). 🙋 가 판별자다")
PYCAP
)"
  CAP_ERRS="$(printf '%s\n' "$CAP_OUT" | grep -c '^ERR' || true)"
  printf '%s\n' "$CAP_OUT" | while IFS=$'\t' read -r lvl msg; do
    [ -n "${msg:-}" ] || continue
    case "$lvl" in WARN) echo "  🔺 캡션 · $msg" ;; esac
  done
  if [ "$CAP_ERRS" -gt 0 ]; then
    if [ -n "${CAP_WAIVE:-}" ]; then
      echo "  🔺 캡션 자를 면제합니다 — «$CAP_WAIVE» (--caption-era-waive)"
      # 🔴 **`|| true` 가 없으면 면제가 적재를 죽인다** (2026-10-26 실측).
      #    `while` 의 마지막 반복이 `[ "$lvl" = "ERR" ]` 에서 거짓이면 **루프 자체가 1 로 끝나고**
      #    `set -e` 가 스크립트를 **아무 말 없이** 죽인다. CAP_OUT 은 ERR 먼저 WARN 나중이라,
      #    경고가 하나라도 붙은 편은 마지막 줄이 WARN → 항상 죽는다.
      #    🔺 그래서 **경고가 없는 편은 우연히 통과했다** — EP.36 은 올라가고 EP.37 은 안 올라갔다.
      #       같은 플래그, 같은 명령인데 결과가 갈려서 원인을 찾는 데 두 번 시도가 들었다.
      printf '%s\n' "$CAP_OUT" | while IFS=$'\t' read -r lvl msg; do
        [ "$lvl" = "ERR" ] && echo "     · $msg"
      done || true
    else
      echo "❌ 캡션이 v7 이야기형 규격에 안 맞습니다 — **버퍼에 올리기 전에** 고칩니다:" >&2
      printf '%s\n' "$CAP_OUT" | while IFS=$'\t' read -r lvl msg; do
        [ "$lvl" = "ERR" ] && echo "   · $msg" >&2
      done
      echo "   → 규격: docs/CAPTION-COMMENT.md §v7 · 판정: python3 scripts/check-comment.py $DIR" >&2
      echo "   → 뼈대: python3 scripts/make-caption.py $DIR" >&2
      echo "   → 옛 시대 캡션을 **일부러** 다시 올리는 것이면: --caption-era-waive \"<왜>\"" >&2
      exit 1
    fi
  fi
fi

# ── 1) R2 업로드 → 공개 URL ────────────────────────────────────────────────────
# macOS 기본 bash 3.2 + set -u 에서 «빈 배열 전개»는 unbound 로 죽는다 → 인자를 문자열로 둔다
UP_FLAG=""; [ "$DRY" -eq 1 ] && UP_FLAG="--dry-run"
URLS=()
while IFS=$'\t' read -r _name url; do URLS+=("$url"); done \
  < <(python3 "$ROOT/scripts/upload-r2.py" "$SLUG" "${FILES[@]}" ${UP_FLAG:+"$UP_FLAG"})
[ "${#URLS[@]}" -eq "${#FILES[@]}" ] || { echo "❌ 업로드 결과 수가 안 맞습니다 (${#URLS[@]}/${#FILES[@]})"; exit 1; }

# ── 2) assets — GraphQL 입력 객체는 «키가 따옴표 없는» 리터럴이라 JSON 을 못 쓴다 ──
if [ "$KIND" = "reel" ]; then
  # thumbnailOffset: 인스타·틱톡·핀터레스트 썸네일로 쓸 프레임(ms).
  # 우리 릴스는 첫 프레임이 훅 컷이라 0 이 맞다 (compose-reel.sh 는 앞에 페이드를 안 넣는다).
  ASSETS="{ video: { url: $(q "${URLS[0]}"), metadata: { thumbnailOffset: $THUMB_MS } } }"
else
  # 🔴 칸마다 모양이 다르다 — 영상 칸은 `video`, 나머지는 `image`.
  #    영상 칸에 thumbnailOffset 을 안 준다: 그건 «게시물 대표 프레임»이라 릴스에서만
  #    뜻이 있고, 캐러셀 N 번째 칸에 주면 Buffer 가 무엇을 할지 모른다.
  ASSETS=""; _k=0
  for u in "${URLS[@]}"; do
    [ -n "$ASSETS" ] && ASSETS="$ASSETS, "
    if [ "${KINDS[$_k]}" = "v" ]; then
      ASSETS="$ASSETS{ video: { url: $(q "$u") } }"
    else
      ASSETS="$ASSETS{ image: { url: $(q "$u") } }"
    fi
    _k=$((_k+1))
  done
fi

# ── 인스타 메타데이터 (2026-08-20 신설) ────────────────────────────────────────
# 🔴 `metadata.instagram.type` 은 **필수**다. 없이 보내면 Buffer 가 이렇게 거절한다:
#      Invalid post: Instagram posts require a type (post, story, or reel).
#    12편을 그대로 밀었다가 12번 다 거절당했다(2026-08-20). 실패는 원장에 안 적히므로
#    Buffer 에는 아무것도 안 들어갔지만, R2 업로드는 12번 다 돌았다.
# 🔴 인스타가 받는 값은 **`post` · `story` · `reel` 셋뿐**이다. `PostType` enum 에는
#    `carousel` 도 있지만 그건 **다른 플랫폼용**이고, 인스타에 보내면 거절한다:
#      Instagram does not support the 'carousel' post type.
#    8장짜리 카드뉴스도 `post` 다 — 여러 장이라는 건 assets 개수가 말한다.
#    (2026-08-20 실측 — enum 에 있다고 그 채널이 받는다는 뜻이 아니다)
if [ "$KIND" = "reel" ]; then IG_TYPE="reel"; else IG_TYPE="post"; fi

# 🔴 **`firstComment` 는 이제 안 싣는다** (ADR-0087 · 2026-08-31 반영).
#    2026-08-20 에 스키마에서 `metadata.instagram.firstComment` 를 찾아 `comment.txt`
#    를 실어 보내게 만들었다. 그런데 2026-08-27 에 첫 댓글이 폐지됐고(고백은 캡션이
#    진다), 그 ADR 은 「없으면 안 보내니 고칠 게 없다」로 닫혔다 — **있을 때**를 안 봤다.
#    실제로 남아 있었고, 그것도 **안 채운 골격**이었다(2026-08-29-부부싸움).
#    폐기된 통로는 «비어 있을 때 조용한» 게 아니라 **닫혀 있어야** 한다.
#    폴더에 comment.txt 가 남아 있는 경우는 위 `lt_comment_guard` 가 판정한다.

# 🔴 SCHED 조립은 **채널을 정한 뒤**로 내렸다 (2026-09-02 · ADR-0197).
#    `--at` 이 없으면 이제 Buffer 자동 큐에 맡기지 않고 `next-slot.py` 로 **우리가** 고른다.
#    그러려면 채널이 먼저 있어야 한다(계정마다 큐가 다르다).

# ── 3) 채널 — 지정이 없으면 조직 → 인스타 채널을 찾아온다 ──────────────────────
gql() { # gql <쿼리문자열> → 응답 JSON
  curl -sS -X POST "$API" \
    -H "Content-Type: application/json" \
    -H "Authorization: Bearer $BUFFER_API_KEY" \
    --data "$(jq -n --arg q "$1" '{query:$q}')"
}
gql_check() { # gql_check <응답> <어디서> — GraphQL 은 200 으로 실패를 돌려준다
  local msg; msg="$(printf '%s' "$1" | jq -r '.errors[0].message // empty')"
  [ -z "$msg" ] || { echo "❌ $2 실패: $msg"; exit 1; }
}

# 🔴 F4 (심판 지적, 2026-08-29): 이 블록은 «ko 인데 채널 미지정»일 때만 돈다.
#    F1 이 en 쪽 «첫 인스타 채널 폴백»을 막았는데, 여기 ko 쪽 자동조회도 똑같은
#    거울상 사고를 안고 있었다 — 인스타 계정이 둘 이상이면 `[0]` 이 어느 쪽을
#    집을지 모른다. 계정이 하나일 땐 모호하지 않았지만 **영문 계정을 붙이는
#    순간** 그 «첫 번째»가 영문 계정일 수 있고, 그러면 한국 편이 영문 계정
#    큐에 꽂혀도 에러가 안 난다(절대룰 7 — 모르면 추측하지 않는다).
#    아래 `LT_FAKE_CHANNELS`(🧪 시험 전용) 는 값이 있을 때만 타고, 없으면
#    실제 Buffer 조회로 간다 — 탈 때는 반드시 한 줄 찍어 사람이 알아보게 한다.
if [ -z "$CHANNEL_ID" ] && [ "$LANG_CODE" = "ko" ] \
   && { [ "$DRY" -eq 0 ] || [ -n "${LT_FAKE_CHANNELS:-}" ]; }; then
  if [ -n "${LT_FAKE_CHANNELS:-}" ]; then
    echo "  🧪 LT_FAKE_CHANNELS 로 채널 목록을 주입했습니다 (시험 전용 — 실제 조회 안 함)"
    CH_RES="$(printf '{"data":{"channels":%s}}' "$LT_FAKE_CHANNELS")"
  else
    ORG_RES="$(gql 'query GetOrganizations { account { organizations { id } } }')"
    gql_check "$ORG_RES" "조직 조회"
    ORG="$(printf '%s' "$ORG_RES" | jq -r '.data.account.organizations[0].id // empty')"
    [ -n "$ORG" ] || { echo "❌ 조직을 못 찾았습니다: $ORG_RES"; exit 1; }

    CH_RES="$(gql "query GetChannels { channels(input: { organizationId: $(q "$ORG") }) { id name displayName service isQueuePaused } }")"
    gql_check "$CH_RES" "채널 조회"
  fi

  IG_COUNT="$(printf '%s' "$CH_RES" | jq -r '[.data.channels[]? | select(.service|ascii_downcase|test("instagram"))] | length')"
  if [ "$IG_COUNT" -eq 0 ]; then
    echo "❌ 인스타 채널을 못 찾았습니다. 연결된 채널:"
    printf '%s' "$CH_RES" | jq -r '.data.channels[]? | "  · \(.service) \(.displayName // .name) → \(.id)"'
    echo "   → .env 에 BUFFER_CHANNEL_ID 를 직접 넣거나 --channel 로 주세요."
    exit 1
  elif [ "$IG_COUNT" -gt 1 ]; then
    echo "❌ 인스타 채널이 ${IG_COUNT}개라 자동으로 못 고릅니다. 연결된 인스타 채널:"
    printf '%s' "$CH_RES" | jq -r '[.data.channels[]? | select(.service|ascii_downcase|test("instagram"))][] | "  · \(.service) \(.displayName // .name) → \(.id)"'
    echo "   → .env 에 BUFFER_CHANNEL_ID 를 못 박거나 --channel 로 주세요."
    exit 1
  fi
  CHANNEL_ID="$(printf '%s' "$CH_RES" | jq -r '[.data.channels[]? | select(.service|ascii_downcase|test("instagram"))][0].id // empty')"
  echo "  ✓ 채널 $CHANNEL_ID"
fi

# ── 3-b) 자리 — `--at` 이 없으면 **우리가 고른다** (2026-09-02 신설 · ADR-0197) ────────
# 🔴 옛 동작: `--at` 이 없으면 `mode: addToQueue` 로 **Buffer 가** 자리를 정했다. 그래서
#    ① 원장 5열에 «-» 가 남아 그날 뭐가 있는지 다음 사람이 못 보고
#    ② 사람이 손으로 `--at` 을 계산하다 **이미 찬 날**을 골랐다(2026-09-02 실측: 9/5 겹침).
#    발행 규격(릴스 매일 19:00 · 카드뉴스 매일 21:00 · 찬 자리는 건너뛴다 · ADR-0604 가
#    ADR-0185 D1·D2 를 갈음)은 `next-slot.py` 에 이미 있었는데 **아무도 안 불렀다.**
#    규칙은 있고 배선이 없던 자리다.
# 🔴 원장이 아니라 **Buffer 에 묻는다** — 원장은 «-» 줄과 옛 요청값이 섞여 있다.
#    못 물으면 **멈춘다.** 조용히 addToQueue 로 떨어지면 옛 사고로 그대로 돌아간다.
if [ -z "$AT" ] && [ "$DRY" -eq 0 ]; then
  # 🔴 두 군데가 틀려 있었다 (2026-09-04 실측 — 이 갈래가 한 번도 안 돌아 본 적이 없다):
  #    ① `$PY` 는 이 파일 어디에도 정의가 없다 → `unbound variable` 로 죽었다.
  #       이 스크립트는 나머지 전부 `python3` 를 직접 쓴다 — 거기에 맞춘다.
  #    ② `--kind reel` 이 박혀 있었다. 카드뉴스를 올릴 때도 릴스 자리를 물어서
  #       **간격 규칙이 다른 축의 답**을 받는다. `$KIND` 를 넘긴다.
  #    ③ 그리고 `--why` 진단이 **AT 에 같이 담겼다.** `--why 2>&1 >/dev/null` 는
  #       그 순간 stdout 이 «명령 치환»이라 stderr 를 캡처로 보낸다 — 사람 보라고 만든
  #       줄이 타임스탬프 앞에 붙어 Buffer 가 「DateTime cannot represent an invalid
  #       date-time-string」으로 거절했다. 진단은 **치환 밖에서** 돌려 화면으로 보낸다.
  python3 "$ROOT/scripts/next-slot.py" --kind "$KIND" --from-buffer \
    ${CHANNEL_ID:+--channel "$CHANNEL_ID"} --why >/dev/null || true
  AT="$(python3 "$ROOT/scripts/next-slot.py" --kind "$KIND" --from-buffer \
        ${CHANNEL_ID:+--channel "$CHANNEL_ID"} 2>/dev/null)"
  if [ -z "$AT" ]; then
    echo "❌ 자리를 못 골랐습니다 — Buffer 큐 조회가 안 됩니다." >&2
    echo "   Buffer 가 진실이라 원장으로 대신 세지 않습니다(원장엔 «-» 줄과 옛 요청값이 섞여 있습니다)." >&2
    echo "   «--at <ISO8601Z>» 로 직접 주거나, BUFFER_API_KEY 를 확인하세요." >&2
    exit 1
  fi
  echo "  ✓ 자리 $AT ($KIND · $([ "$KIND" = reel ] && echo 19 || echo 21):00 KST 매일 · 찬 자리 건너뜀 · Buffer 조회)"
fi

# 🔴 **릴스는 21:00 슬롯에 안 들어간다 — 거기는 카드뉴스 자리다** (2026-10-02 사장님 확정 ·
#    ADR-0604). `next-slot.py` 가 고른 자리는 애초에 맞지만, **`--at` 은 사람이 준다** —
#    규칙이 자동 경로에만 있으면 손으로 주는 자리에서 그대로 깨진다(이 파일 §3-b 의
#    「규칙은 있고 배선이 없던 자리」와 같은 모양이다). 그래서 들어오는 값을 본다.
if [ -n "$AT" ]; then
  AT_H="$(python3 -c '
import datetime,sys
d=datetime.datetime.fromisoformat(sys.argv[1].replace("Z","+00:00"))
print(d.astimezone(datetime.timezone(datetime.timedelta(hours=9))).hour)' "$AT" 2>/dev/null || echo "")"
  if [ "$KIND" = "reel" ] && [ "$AT_H" = "21" ]; then
    echo "❌ 릴스를 21:00 KST 에 넣으려 합니다 — 21:00 은 카드뉴스 자리입니다 (ADR-0604)." >&2
    echo "   릴스는 매일 19:00 입니다. 자리는 손으로 세지 말고:" >&2
    echo "   python3 scripts/next-slot.py --kind reel --channel \$BUFFER_CHANNEL_ID" >&2
    exit 1
  fi
  if [ "$KIND" = "cardnews" ] && [ "$AT_H" = "19" ]; then
    echo "🔺 카드뉴스를 19:00 KST 에 넣습니다 — 19:00 은 릴스 자리입니다 (ADR-0604)." >&2
    echo "   카드뉴스는 매일 21:00 입니다. 일부러라면 그대로 갑니다." >&2
  fi
fi

if [ -n "$AT" ]; then SCHED="mode: customScheduled
    dueAt: $(q "$AT")"; else SCHED="mode: addToQueue"; fi
[ -n "$CHANNEL_ID" ] || CHANNEL_ID="DRY_RUN_CHANNEL"
echo "  · 언어 $LANG_CODE · 채널 $CHANNEL_ID"

# ── 4) createPost ──────────────────────────────────────────────────────────────
MUTATION="mutation CreatePost {
  createPost(input: {
    text: $(q "$CAPTION")
    channelId: $(q "$CHANNEL_ID")
    schedulingType: automatic
    $SCHED
    metadata: { instagram: {
      type: $IG_TYPE
      shouldShareToFeed: true
    } }
    assets: [$ASSETS]
  }) {
    ... on PostActionSuccess { post { id text dueAt } }
    ... on MutationError { message }
  }
}"

if [ "$DRY" -eq 1 ]; then
  [ -z "$REPLACE" ] || echo "  · 교체 예정: $REPLACE (적재 확인 뒤 삭제)"
  echo "── dry-run · 보낼 페이로드 ──"
  jq -n --arg q "$MUTATION" '{query:$q}'
  exit 0
fi

SENT_EARLY=0
RES="$(gql "$MUTATION")"
gql_check "$RES" "createPost"
ERR="$(printf '%s' "$RES" | jq -r '.data.createPost.message // empty')"
[ -z "$ERR" ] || { echo "❌ createPost 거절: $ERR"; exit 1; }
POST_ID="$(printf '%s' "$RES" | jq -r '.data.createPost.post.id // empty')"
[ -n "$POST_ID" ] || { echo "❌ 응답에서 post id 를 못 찾았습니다: $RES"; exit 1; }

echo "✅ Buffer 큐에 적재 · post_id=$POST_ID"
# 🔴 원장은 **5열**이다 — 5열째 dueAt 이 없으면 `next-slot.py` 가 그 줄이 «어느 자리를
#    잡았는지» 모른다. 모르는 자리는 비어 있는 것으로 보이므로 **다음 편이 그 위에 겹친다.**
#    그래서 `--at` 없이(= Buffer 가 자리를 정하는 addToQueue) 넣으면 여기서 경고한다.
#    우리 파이프라인은 확정할 때 `next-slot.py` 로 자리를 계산해 항상 --at 을 준다
#    (`AT=$(python3 scripts/next-slot.py --kind reel)` → `--at "$AT"`).
if [ -z "$AT" ]; then
  echo "⚠️  --at 없이 적재했습니다 — 어느 슬롯에 들어갔는지 원장에 못 적습니다."
  echo "    다음 편이 같은 자리에 겹칠 수 있어요. Buffer 화면에서 직접 확인하세요."
fi
# 🔴 **원장에는 «요청한 시각»이 아니라 «Buffer 가 넣은 시각»을 적는다** (2026-09-02 실측).
#    옛 판은 `$AT`(내가 보낸 값)를 적었다. 그런데 `schedulingType: automatic` 이라
#    Buffer 는 그 시각을 **그대로 안 쓴다** — 자기 채널 스케줄의 빈 슬롯으로 옮긴다.
#    실측: `--at 2026-09-05T11:00Z` 로 보냈는데 실제 `dueAt` 은 **2026-09-03T11:00Z** 였다.
#    그래서 원장이 «9/5» 라고 적혀 있었고, 그걸 읽은 내가 «다른 편과 겹쳤다»고 잘못 읽어
#    옮길 필요가 없는 예약을 옮기려 했다. 🔴 원장이 틀리면 `next-slot.py` 도 틀린 답을 준다 —
#    그게 이 파일이 원장을 쓰는 **유일한 이유**다.
DUE="$(printf '%s' "$RES" | jq -r '.data.createPost.post.dueAt // empty')"
# 🔴 **createPost 가 돌려준 dueAt 도 최종이 아니다** (2026-09-16 실측 · 위 교훈의 한 칸 뒤).
#    위 문단은 «보낸 값이 아니라 받은 값을 적어라»까지 갔는데, 그 «받은 값»조차 임시였다:
#    왜폰만봐 편은 createPost 가 **2026-09-18T11:00Z** 를 돌려줬고, 그로부터 **약 3분 뒤**
#    Buffer 가 같은 게시물을 **2026-09-16T11:00Z** 로 옮겼다(post.updatedAt 이 증인이다).
#    원장엔 09-18 이 적혔고 실제로는 **오늘 나갈 예약**이었다 — 이틀이 어긋난 채로,
#    아무것도 실패하지 않은 채로(CLAUDE.md §9 의 «안 터지고 조용히 틀리는» 자리다).
#    👉 그래서 **한 번 더 묻는다.** 큐가 정착할 틈을 주고 게시물을 다시 읽는다.
#    실패해도 죽지 않는다 — 예약은 이미 들어갔고 그건 못 무른다. 대신 소리내어 알린다.
# 🔴 **그리고 5초는 짧았다** (2026-09-30 실측 · 이 교훈의 세 번째 칸).
#    같은 날 세 편을 올렸는데 그중 «오늘 나갈» 한 편이 **적재 57초 뒤에 그냥 나가 버렸다.**
#    5초 시점에는 `status: scheduled` · `dueAt: 오늘 20:00` 이라 아무 이상이 없었다 —
#    원장에 20:00 이 적히고, 나는 사장님께 「20:00 에 예약됐습니다」라고 보고했다.
#    **그 시각 이미 인스타에 올라가 있었다.** 되돌릴 수 없다(인스타는 영상을 안 바꿔 준다).
#    같은 병을 앞서 두 편이 앓았고 아무도 못 봤다: 09-23-오분만은 **새벽 0:54**에,
#    09-25-다해야돼는 원장이 «09-26» 이라고 적힌 채 **09-21 19:43**에 나갔다.
#    그래서 사장님 기억은 「EP.22~26 안 올렸다」인데 **둘은 올라가 있었다.**
#    👉 **틈을 90초까지 준다.** 상태가 굳으면 바로 빠져나오므로 보통은 5초에 끝난다.
#    (ADR-0553 D2)
BSTAT=""; BDUE=""
for _w in 5 10 15 20 20 20; do
  sleep "$_w"
  CONF="$(gql 'query{post(input:{id:"'"$POST_ID"'"}){id dueAt status}}' 2>/dev/null || true)"
  BDUE="$(printf '%s' "$CONF" | jq -r '.data.post.dueAt // empty' 2>/dev/null || true)"
  BSTAT="$(printf '%s' "$CONF" | jq -r '.data.post.status // empty' 2>/dev/null || true)"
  # 나갔거나 나가는 중이면 더 기다릴 게 없다 — 그리고 이게 우리가 찾는 사고다
  case "$BSTAT" in sending|sent) break ;; esac
  # 자리가 옮겨졌으면 큐가 정착한 것이다
  [ -n "$BDUE" ] && [ -n "$DUE" ] && [ "$BDUE" != "$DUE" ] && break
done
CONF="$(printf '%s' "$CONF")"
CDUE="$BDUE"
# 🔴 **`dueAt` 만 보면 «예약됨»과 «draft» 가 겉이 같다** (2026-09-19 실측 · ADR-0439 후속).
#    draft 도 `dueAt` 을 갖는다 — 그런데 **시각이 와도 절대 안 나간다.** 실측으로 인스타
#    대기 12건 중 9건이 draft 였고, 그중엔 **그날 20:00 에 나갈 편**도 있었다. 아무것도
#    실패하지 않았고 원장에는 «적재 완료»로 적혀 있었다. 위 문단이 「우리 로그는 증인이
#    아니다」까지 갔는데, 증인에게 **묻는 질문이 하나 모자랐다.**
CSTAT="$BSTAT"
# 🔴 **`sent` 는 성공이 아니다 — 우리가 «나중»을 부탁했을 때는 사고다** (2026-09-30 신설).
#    옛 판은 `scheduled|sending|sent` 를 한 칸에 묶어 «다 괜찮다»로 읽었다. 그래서 적재가
#    곧 발행이 돼 버린 세 편을 **한 번도 소리내어 말하지 않았다.** 예약을 부탁했는데 나갔으면
#    그건 예약 실패이고, **되돌릴 수 없는 쪽으로** 실패한 것이다. 원장에도 그대로 적는다.
#    근거: docs/decisions/0553-sent-is-not-a-success-when-we-asked-for-later.md
case "$CSTAT" in
  sending|sent)
    _now="$(date -u +%s)"
    _at="$(TZ=UTC date -j -f '%Y-%m-%dT%H:%M:%SZ' "${AT%%.*}Z" +%s 2>/dev/null \
           || date -u -d "$AT" +%s 2>/dev/null || echo 0)"
    if [ -n "$AT" ] && [ "$_at" -gt 0 ] && [ $((_at - _now)) -gt 600 ]; then
      echo ""
      echo "🔴🔴 **예약이 아니라 바로 나갔습니다** — 이 편은 이미 인스타에 올라가 있습니다."
      echo "     부탁한 자리: $AT"
      echo "     Buffer 의 답: status=$CSTAT · dueAt=${CDUE:-?}"
      echo "     🔴 **되돌릴 수 없습니다** — 인스타는 올라간 영상을 갈아 주지 않습니다."
      echo "        지우려면 인스타 앱에서 직접 지워야 하고, 도달은 이미 났습니다."
      echo "     post_id: $POST_ID"
      echo "     원인: createPost 가 \`schedulingType: automatic\` 이라 Buffer 가 자리를"
      echo "           자기 큐로 옮긴다 — 옮긴 자리가 «지금»이면 그대로 나갑니다."
      SENT_EARLY=1
    fi ;;
esac
case "$CSTAT" in
  scheduled|sending|sent) : ;;
  "") echo "   🔺 상태를 못 읽었습니다 — Buffer 화면에서 «예약됨»인지 직접 보세요" ;;
  *)
    echo ""
    echo "🔴🔴 적재는 됐는데 상태가 «$CSTAT» 입니다 — **이 편은 시각이 와도 안 나갑니다.**"
    echo "     draft 도 dueAt 을 갖고 있어서 «예약됨»과 겉이 같습니다. 원장에 적지 않고 멈춥니다."
    echo "     고치는 길: Buffer 에서 이 글을 열어 «큐에 추가»(addPostToQueue) 하거나,"
    echo "     같은 채널의 다른 글과 나란히 놓고 예약 시각을 다시 지정하세요."
    echo "     post_id: $POST_ID  ·  dueAt: ${CDUE:-?}"
    exit 4 ;;
esac
# ── 4-a) --replace: 새 글이 «예약됨»으로 굳은 뒤에만 옛 글을 지운다 (2026-10-16 · EP.34) ────────
# 🔴 왜 여기인가: 앞 블록이 새 글의 상태를 확정한 **직후**이고 원장 기록 **직전**이다. 새 글이
#    scheduled 가 아니면(draft 로 떨어졌거나 이미 나갔으면) 옛 글을 건드리지 않는다 — draft 면 아직
#    «갈아끼운 것»이 아니고, 나갔으면(SENT_EARLY) 사고의 증거 옆에서 지우는 꼴이 된다.
# 🔴 삭제가 거부되거나 실패해도 **예약은 되돌리지 않는다** — 큐엔 이미 들어갔고 그건 못 무른다.
#    대신 stdout 으로 「같은 편이 둘」이라고 말한다(조용히 넘어가면 또 둘 다 눌린다).
if [ -n "$REPLACE" ]; then
  if [ "$REPLACE" = "$POST_ID" ]; then
    echo "⚠️  --replace 가 방금 만든 글($POST_ID)을 가리킵니다 — 지우지 않습니다"
  elif [ "$CSTAT" = "scheduled" ]; then
    "$ROOT/scripts/buffer-delete-post.sh" "$REPLACE" \
      || echo "⚠️  옛 글이 남아 있어요 — 같은 편이 둘입니다: $REPLACE (위 메시지대로 손으로 정리하세요)"
  else
    echo "⚠️  새 글 상태가 «${CSTAT:-?}» 라 옛 글($REPLACE)을 지우지 않았어요 — 같은 편이 둘입니다"
  fi
fi

if [ -n "$CDUE" ] && [ "$CDUE" != "$DUE" ]; then
  echo "   🔺 Buffer 가 적재 «뒤에» 슬롯을 옮겼습니다: $DUE → $CDUE (원장에는 확인한 값을 적습니다)"
  DUE="$CDUE"
elif [ -z "$CDUE" ]; then
  echo "   🔺 예약 시각을 다시 확인하지 못했습니다 — 원장 값이 실제와 다를 수 있습니다"
fi
if [ -z "$DUE" ]; then
  DUE="${AT:--}"
  echo "   🔺 Buffer 가 dueAt 을 안 돌려줬습니다 — 원장에 «요청한 시각»을 적습니다(실제와 다를 수 있습니다)"
elif [ -n "$AT" ] && [ "$DUE" != "$AT" ]; then
  echo "   🔺 Buffer 가 슬롯을 옮겼습니다: 요청 $AT → 실제 $DUE (원장에는 실제를 적습니다)"
fi
echo "   📅 확정 예약: $DUE  ($(TZ=Asia/Seoul date -d "$DUE" '+%F(%a) %H:%M KST' 2>/dev/null || echo "$DUE"))"
printf '%s\t%s\t%s\t%s\t%s\n' "$(date +%F)" "$SLUG" "$KIND" "$POST_ID" "$DUE" \
  >> "$ROOT/output/queued.log"

# ── 4-b) 마스터를 데스크탑 보관함으로 복사 (릴스만) ──────────────────────────────
# 사용자 지시 (2026-09-01): 「buffer에 영상을 넣은 후에는 항상 그 영상을
#   ~/Desktop/little tale 의 marketing영상 폴더에 넣도록」.
# 🔴 **예약이 성공한 뒤에만** 복사한다 — 안 나간 편이 보관함에 섞이면 그 폴더가
#    «나간 것»의 목록 노릇을 못 한다.
# 🔴 복사 실패가 예약을 되돌리지는 않는다. 큐에는 이미 들어갔고 그건 못 무른다 —
#    그래서 실패해도 여기서 죽지 않고 **소리내어 알리기만** 한다(조용히 넘어가면
#    사람이 보관된 줄 안다 — CLAUDE.md §9 의 «안 터지고 조용히 틀리는» 자리다).
# 규칙·이름은 `scripts/archive-reel.sh` 한 곳에 있다(짝 시험이 거기 걸린다).
# 🔴 실패를 **stdout** 으로 말한다 (2026-09-16 · 사장님 지적).
#    옛 판은 `>&2` 였고, 원격에서 데스크탑 보관함이 없어 건너뛴 그 경고를 **아무도 못 봤다.**
#    「소리내어 알린다」는 뜻은 사람이 보는 자리에 찍는다는 뜻이다.
# 🔴 아래 주석을 `if` 안으로 들이지 마라 — 짝 시험이 `grep -A1` 로 호출을 잡는다.
if [ "$KIND" = "reel" ]; then
  "$ROOT/scripts/archive-reel.sh" "$DIR" || {
    echo "⚠️  보관함 복사가 안 됐습니다 — 예약은 됐습니다. 손으로 돌리세요:"
    echo "    ./scripts/archive-reel.sh \"$DIR\""
  }
fi

# ── 5) 첫 댓글 되읽기 — **삭제됨** (ADR-0087 · 2026-08-31) ────────────────────
# 여기 있던 블록은 firstComment 를 되읽어 「안 올라갔으면 발행 직후 손으로 다세요」와
# 함께 `comment.txt` 를 통째로 찍었다. 🔴 안 싣기로 한 뒤에도 그 안내가 남으면
# **매번** 「손으로 다세요」가 뜨고, 안 채운 골격이 그 화면에서 복사돼 나간다 —
# 자동 경로를 막고 손 경로를 열어 두는 셈이다. 그래서 같이 지웠다.
if [ "${SENT_EARLY:-0}" -eq 1 ]; then
  echo ""
  echo "🔴 **이 편은 예약된 게 아니라 이미 발행됐습니다.** 위 경고를 사장님께 그대로 전하세요."
  echo "   원장의 dueAt 은 «부탁한 자리»가 아니라 «Buffer 가 보낸 시각»입니다."
else
  echo "→ https://publish.buffer.com/ 에서 확인하고 발행하세요."
fi
