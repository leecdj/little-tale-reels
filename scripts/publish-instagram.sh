#!/usr/bin/env bash
# Little Tale 마케팅 — 인스타그램 캐러셀 자동 게시 (공식 Content Publishing API)
#
# 사용법: ./scripts/publish-instagram.sh output/approved/2026-08-02-책안보는아이
#
# 전제(사용자가 준비 — docs/AUTOMATION.md 참조):
#   .env 에  IG_USER_ID, IG_ACCESS_TOKEN, PUBLIC_IMAGE_BASE
#   인스타 이미지는 "공개 URL"이어야 한다 → 로컬 파일을 먼저 업로드해 URL을 만든다.
set -euo pipefail

DIR="${1:?게시할 폴더 경로가 필요합니다 (예: output/approved/2026-08-02-슬러그)}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
[ -f "$ROOT/.env" ] && set -a && . "$ROOT/.env" && set +a

IG_USER_ID="${IG_USER_ID:-}"
IG_ACCESS_TOKEN="${IG_ACCESS_TOKEN:-}"
PUBLIC_IMAGE_BASE="${PUBLIC_IMAGE_BASE:-}"
API="https://graph.facebook.com/v21.0"

if [ -z "$IG_USER_ID" ] || [ -z "$IG_ACCESS_TOKEN" ]; then
  cat <<'EOF'
❌ 인스타 자격증명이 없습니다 (.env 에 IG_USER_ID · IG_ACCESS_TOKEN).

준비 절차는 docs/AUTOMATION.md 참조. 요약:
  1) 인스타 계정을 "프로페셔널(비즈니스/크리에이터)"로 전환
  2) 페이스북 페이지와 연결
  3) Meta 개발자 앱 생성 → instagram_business_content_publish 권한 신청(앱 검수 2~4주)
  4) 장기 액세스 토큰 발급 → .env 에 저장

지금은 게시를 건너뜁니다. 승인본은 그대로 남아 있으니 수동 게시하셔도 됩니다.
EOF
  exit 2
fi

SLUG="$(basename "$DIR")"
CAPTION_FILE="$DIR/caption.txt"
[ -f "$CAPTION_FILE" ] || { echo "❌ caption.txt 가 없습니다: $CAPTION_FILE"; exit 1; }
CAPTION="$(cat "$CAPTION_FILE")"

# 슬라이드 목록 (최대 10장 — 인스타 캐러셀 상한)
# macOS 기본 bash 3.2엔 mapfile이 없다 → 이식성 있는 while-read로 채운다
SLIDES=()
while IFS= read -r line; do SLIDES+=("$line"); done < <(ls "$DIR"/slide-*.png 2>/dev/null | sort -V | head -10)
[ "${#SLIDES[@]}" -gt 0 ] || { echo "❌ slide-*.png 가 없습니다"; exit 1; }
echo "▶ $SLUG · ${#SLIDES[@]}장 게시 준비"

# 1) 각 장을 자식 컨테이너로 생성 (is_carousel_item=true)
CHILDREN=()
for f in "${SLIDES[@]}"; do
  NAME="$(basename "$f")"
  URL="${PUBLIC_IMAGE_BASE%/}/$SLUG/$NAME"
  RES="$(curl -s -X POST "$API/$IG_USER_ID/media" \
    -d "image_url=$URL" -d "is_carousel_item=true" -d "access_token=$IG_ACCESS_TOKEN")"
  ID="$(printf '%s' "$RES" | jq -r '.id // empty')"
  if [ -z "$ID" ]; then
    echo "❌ 자식 컨테이너 실패($NAME):"; printf '%s' "$RES" | jq -r '.error.message // .' | head -3; exit 1
  fi
  CHILDREN+=("$ID"); echo "  ✓ $NAME → $ID"
done

# 2) 부모 캐러셀 컨테이너
KIDS="$(IFS=,; echo "${CHILDREN[*]}")"
PARENT_RES="$(curl -s -X POST "$API/$IG_USER_ID/media" \
  -d "media_type=CAROUSEL" -d "children=$KIDS" \
  --data-urlencode "caption=$CAPTION" -d "access_token=$IG_ACCESS_TOKEN")"
PARENT="$(printf '%s' "$PARENT_RES" | jq -r '.id // empty')"
[ -n "$PARENT" ] || { echo "❌ 캐러셀 컨테이너 실패:"; printf '%s' "$PARENT_RES" | jq -r '.error.message // .'; exit 1; }
echo "  ✓ 캐러셀 컨테이너 $PARENT"

# 3) 게시
PUB_RES="$(curl -s -X POST "$API/$IG_USER_ID/media_publish" \
  -d "creation_id=$PARENT" -d "access_token=$IG_ACCESS_TOKEN")"
POST_ID="$(printf '%s' "$PUB_RES" | jq -r '.id // empty')"
[ -n "$POST_ID" ] || { echo "❌ 게시 실패:"; printf '%s' "$PUB_RES" | jq -r '.error.message // .'; exit 1; }

echo "✅ 게시 완료 · post_id=$POST_ID"
# 게시 기록 (중복 게시 방지) — 스키마(4열): 날짜 \t 슬러그 \t 타입 \t 게시ID.
# log-post.sh(수동 게시)와 같은 형식으로 통일한다 (R15) — 한 원장에 두 스키마가 있으면
# daily-run.sh의 "\t$SLUG\t" 중복 체크가 어느 한쪽을 놓칠 수 있다.
TYPE_STR="$(jq -r '.type // "unknown"' "$DIR/meta.json" 2>/dev/null || echo "unknown")"
printf '%s\t%s\t%s\t%s\n' "$(date +%F)" "$SLUG" "$TYPE_STR" "$POST_ID" >> "$ROOT/output/posted.log"

# TODO(R14/ADR-0014): 게시 직후 reach.json 의 `first_comment` 를 이 게시물($POST_ID)의
# 첫 댓글로 달아야 한다(해시태그는 첫 댓글로 간다는 결정 — check-slides.py 규칙 12·18).
# 이 저장소 어디서도 인스타 Graph API의 댓글 등록 엔드포인트(POST /{ig-media-id}/comments)를
# 실제로 호출해본 적이 없다 — 요청 형태·필요 권한(instagram_business_manage_comments 등)이
# 미확인이라 추측으로 호출을 지어내지 않는다(절대룰 7 · 팩트 추측 금지).
# 확인되면: reach.json 의 `first_comment` 값을 읽어 POST_ID 에 댓글로 등록하는 curl 호출을
# 여기에 추가한다. 그 전까지는 사람이 폰(텔레그램, telegram-notify.sh)으로 받은
# reach.json first_comment 를 앱에서 수동으로 첫 댓글에 붙인다.
