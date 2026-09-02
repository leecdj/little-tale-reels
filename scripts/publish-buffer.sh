#!/usr/bin/env bash
# Little Tale 마케팅 — 승인본을 R2 에 올리고 Buffer 큐에 꽂는다 (ADR-0025)
#
# 사용법:
#   ./scripts/publish-buffer.sh output/drafts/2026-08-16-미워              # 큐 다음 자리
#   ./scripts/publish-buffer.sh <폴더> --at 2026-08-19T10:00:00.000Z       # 시각 지정(UTC)
#   ./scripts/publish-buffer.sh <폴더> --dry-run                           # 안 올리고 페이로드만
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

DIR=""; AT=""; DRY=0; THUMB=""; CHANNEL_ID="${BUFFER_CHANNEL_ID:-}"
while [ $# -gt 0 ]; do
  case "$1" in
    --at) AT="${2:?--at 에는 ISO8601 UTC 가 필요합니다 (예: 2026-08-19T10:00:00.000Z)}"; shift 2 ;;
    --channel) CHANNEL_ID="${2:?--channel 에는 채널 ID 가 필요합니다}"; shift 2 ;;
    # 🔴 --thumb 는 **막혔다** (2026-08-26 00:1x 실측). 스키마에 VideoAssetInput.thumbnailUrl
    #    이 «있지만» createPost 가 거절한다: 「social networks do not accept custom video
    #    thumbnail images … set metadata.thumbnailOffset (IG·TikTok·Pinterest only)」.
    #    → 커버는 영상 «속» 프레임이어야 한다. 그래서 커버를 영상 머리 0.4초로 붙이고
    #    BUFFER_THUMBNAIL_MS=200(커버 한가운데)으로 오프셋을 잡는다 (2026-08-26 사용자
    #    확정 「영상 머리에 커버 0.4초」· EXTERNAL-FACTS 그리드 크롭 행).
    --thumb) echo "❌ --thumb 는 폐기됐다 — Buffer 가 thumbnailUrl 을 거절한다 (위 주석). 커버는 영상 머리 0.4초 + BUFFER_THUMBNAIL_MS=200 으로 넣어라"; exit 1 ;;
    --dry-run) DRY=1; shift ;;
    -*) echo "❌ 모르는 옵션: $1"; exit 1 ;;
    *) DIR="$1"; shift ;;
  esac
done
[ -n "$DIR" ] || { echo "❌ 폴더 경로가 필요합니다 (예: output/drafts/2026-08-16-미워)"; exit 1; }
[ -d "$DIR" ] || { echo "❌ 폴더가 없습니다: $DIR"; exit 1; }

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
CHANNEL_ID="${CHANNEL_ID:-${BUFFER_CHANNEL_ID:-}}"
THUMB_MS="${BUFFER_THUMBNAIL_MS:-0}"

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
  i=0; while [ "$i" -lt "${#ALL[@]}" ] && [ "$i" -lt 10 ]; do FILES+=("${ALL[$i]}"); i=$((i+1)); done
  [ "${#FILES[@]}" -gt 0 ] && KIND="cardnews"
fi
[ -n "$KIND" ] || { echo "❌ 올릴 미디어가 없습니다 (reel.mp4 도 slide-*.png 도 없음): $DIR"; exit 1; }
echo "▶ $SLUG · $KIND · ${#FILES[@]}개 파일"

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
  ASSETS=""
  for u in "${URLS[@]}"; do
    [ -n "$ASSETS" ] && ASSETS="$ASSETS, "
    ASSETS="$ASSETS{ image: { url: $(q "$u") } }"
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

# 🔴 **첫 댓글이 API 에 있다** — `metadata.instagram.firstComment`.
#    유료 플랜 UI 기능으로만 알고 있었는데 스키마에 필드가 있다(2026-08-20 인트로스펙션).
#    `comment.txt` 가 있으면 같이 보낸다. 우리 릴스는 착지 투표를 첫 댓글로 받는다.
IG_COMMENT=""
if [ -f "$DIR/comment.txt" ] && [ -s "$DIR/comment.txt" ]; then
  IG_COMMENT="
      firstComment: $(jq -Rs . < "$DIR/comment.txt")"
fi

if [ -n "$AT" ]; then SCHED="mode: customScheduled
    dueAt: $(q "$AT")"; else SCHED="mode: addToQueue"; fi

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

if [ -z "$CHANNEL_ID" ] && [ "$DRY" -eq 0 ]; then
  ORG_RES="$(gql 'query GetOrganizations { account { organizations { id } } }')"
  gql_check "$ORG_RES" "조직 조회"
  ORG="$(printf '%s' "$ORG_RES" | jq -r '.data.account.organizations[0].id // empty')"
  [ -n "$ORG" ] || { echo "❌ 조직을 못 찾았습니다: $ORG_RES"; exit 1; }

  CH_RES="$(gql "query GetChannels { channels(input: { organizationId: $(q "$ORG") }) { id name displayName service isQueuePaused } }")"
  gql_check "$CH_RES" "채널 조회"
  # 🔴 **인스타 채널이 둘 이상이면 «첫 개»를 집지 않고 멈춘다** (2026-09-02 실측 사고).
  #    계정이 하나뿐이던 시절의 코드다. 지금은 한국(@littletale_official)·영어
  #    (@littletale.kids) 둘이고, `channels` 응답 순서가 **영어가 먼저**다.
  #    그래서 `--channel` 없이 올리면 **한국어 영상이 영어 계정 큐에 꽂히고 에러가 안 난다** —
  #    실측: 2026-09-02-말안듣는3가지이유 를 그렇게 올렸고, 9/5 예약이 잡힌 뒤에야
  #    `docs/ACCOUNTS.md` 를 보고 알았다. `editPost` 는 `channelId` 를 안 받아 **옮길 수도 없다**
  #    (지우고 다시 올려야 하고, 지우는 건 사람 몫이다).
  #    🔴 ACCOUNTS.md 에 「반드시 --channel 로 명시한다」고 **글로는 적혀 있었다.**
  #    글만 있고 기계가 없으면 읽는 사람이 없는 날 그대로 터진다 (CLAUDE.md §9).
  IG_IDS="$(printf '%s' "$CH_RES" | jq -r '[.data.channels[]? | select(.service|ascii_downcase|test("instagram"))] | .[].id')"
  IG_N="$(printf '%s' "$IG_IDS" | grep -c . || true)"
  if [ "$IG_N" -eq 0 ]; then
    echo "❌ 인스타 채널을 못 찾았습니다. 연결된 채널:"
    printf '%s' "$CH_RES" | jq -r '.data.channels[]? | "  · \(.service) \(.displayName // .name) → \(.id)"'
    echo "   → .env 에 BUFFER_CHANNEL_ID 를 직접 넣거나 --channel 로 주세요."
    exit 1
  fi
  if [ "$IG_N" -gt 1 ]; then
    echo "❌ 인스타 채널이 $IG_N 개입니다 — **어디 올릴지는 기계가 못 고릅니다.**"
    printf '%s' "$CH_RES" | jq -r '.data.channels[]? | select(.service|ascii_downcase|test("instagram")) | "  · \(.displayName // .name) → \(.id)"'
    echo "   → --channel <ID> 로 명시하세요 (docs/ACCOUNTS.md 의 «버퍼 채널 ID» 표)."
    echo "   🔴 첫 개를 집으면 한국어 편이 영어 계정에 올라가고 **에러가 안 납니다** (2026-09-02 실측)."
    exit 1
  fi
  CHANNEL_ID="$(printf '%s' "$IG_IDS" | head -1)"
  echo "  ✓ 채널 $CHANNEL_ID (인스타 채널이 하나뿐이라 자동 선택)"
fi
[ -n "$CHANNEL_ID" ] || CHANNEL_ID="DRY_RUN_CHANNEL"

# ── 4) createPost ──────────────────────────────────────────────────────────────
MUTATION="mutation CreatePost {
  createPost(input: {
    text: $(q "$CAPTION")
    channelId: $(q "$CHANNEL_ID")
    schedulingType: automatic
    $SCHED
    metadata: { instagram: {
      type: $IG_TYPE
      shouldShareToFeed: true$IG_COMMENT
    } }
    assets: [$ASSETS]
  }) {
    ... on PostActionSuccess { post { id text } }
    ... on MutationError { message }
  }
}"

if [ "$DRY" -eq 1 ]; then
  echo "── dry-run · 보낼 페이로드 ──"
  jq -n --arg q "$MUTATION" '{query:$q}'
  exit 0
fi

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
printf '%s\t%s\t%s\t%s\t%s\n' "$(date +%F)" "$SLUG" "$KIND" "$POST_ID" "${AT:--}" \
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
if [ "$KIND" = "reel" ]; then
  "$ROOT/scripts/archive-reel.sh" "$DIR" || {
    echo "⚠️  보관함 복사가 안 됐습니다 — 예약은 됐습니다. 손으로 돌리세요:" >&2
    echo "    ./scripts/archive-reel.sh \"$DIR\"" >&2
  }
fi

# ── 5) 첫 댓글 — **자동 등록된다** (2026-08-20 실측으로 정정) ─────────────────
# 🔴 여기 「우리는 무료라 손으로 단다」고 적혀 있었는데 **둘 다 틀렸다**:
#    계정은 유료고(사용자 정정), `metadata.instagram.firstComment` 가 실제로 등록된다.
#    되읽어 확인했다 — post 6a862014e5065537ab48ce30 에 252자가 올라가 있었다.
#    안내문이 틀리면 사람이 **이미 달린 댓글을 또 단다.** 그래서 되읽어서 말한다.
if [ -f "$DIR/comment.txt" ] && [ -n "${POST_ID:-}" ]; then
  FC_LEN="$(gql "query { post(input:{id:\"$POST_ID\"}) {
      metadata { ... on InstagramPostMetadata { firstComment } } } }" \
    | jq -r '.data.post.metadata.firstComment // "" | length')"
  echo
  if [ "${FC_LEN:-0}" -gt 0 ]; then
    echo "✅ 첫 댓글이 예약본에 등록됐습니다 (${FC_LEN}자) — 손으로 달지 마세요"
  else
    echo "📝 첫 댓글이 안 올라갔습니다 — 발행 직후 손으로 답니다:"
    echo "────────────────────────────────────────"
    cat "$DIR/comment.txt"
    echo "────────────────────────────────────────"
  fi
fi
echo "→ https://publish.buffer.com/ 에서 확인하고 발행하세요."
