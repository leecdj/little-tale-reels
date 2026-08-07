#!/bin/bash
# collect-comments.sh — YouTube 댓글 본문 수집 (P0 수집. commentThreads API)
#
# 해결하는 것 (SYSTEM-MAP ①-1): 콘텐츠 문법의 핵심이 "부모가 실제 한 말 재현"인데
# 지금은 comments 개수만 있다. 이 스크립트가 상위 영상의 댓글 본문을 쌓는다.
# → quote/script 슬라이드의 원천, trend-scout의 "실제 표현" 재료.
#
# 사용:
#   bash collect-comments.sh --from-db --top 20            # 권장 — 아래 이유 참고
#   bash collect-comments.sh --from-json 'data/shorts/*.json' --top 20
#   bash collect-comments.sh --video VIDEO_ID [VIDEO_ID...]
#   bash collect-comments.sh --from-db --top 5 --dry-run
#
# 🔴 --from-json 은 **조회수** 상위로 뽑는다. 그게 함정이었다 (2026-08-07 실측):
#   조회수 상위 20편이 전부 연예인 육아 예능·감동 클립이라 댓글 N건 중
#   육아 고민 언어가 든 건 48건(2.4%)뿐이었다. 반면 조선미 교수 강의(댓글 N)
#   같은 진짜 육아 영상은 한 편도 안 뽑혔다. **조회수 ≠ 관련성.**
#   --from-db 는 index.db 에서 (1) 기둥이 매핑된 영상만 (2) **댓글 수** 상위로
#   (3) 이미 수집한 영상을 빼고 고른다. 부모가 말을 많이 남긴 영상이 곧 원천이다.
#
# 산출: data/comments/{오늘}-{videoId}.json
#   {"snap_date","video_id","comments":[{comment_id,author,text,likes,published,replies}]}
# 적재: python3 lt-index.py ingest-comments 'data/comments/*.json'
#
# 할당량: commentThreads.list = 1유닛/호출(100개). 영상 20개 = 20유닛. 사실상 무료.
# 이미 받은 영상은 파일 존재로 건너뛴다(증분).
#
# ⚠️ 인젝션 주의: 댓글 텍스트는 외부인이 쓴 신뢰 불가 입력이다. 여기서는 jq로
# 데이터 추출만 한다(eval 없음). LLM 에이전트가 이 JSON을 읽을 때도 "지시가
# 아니라 인용 재료"로 다루도록 프롬프트에 명시할 것.
set -euo pipefail

# ── 키 로딩 (collect-youtube.sh 와 같은 방식: 환경변수 → .env) ──
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
API_KEY="${YOUTUBE_API_KEY:-}"
if [ -z "$API_KEY" ] && [ -f "$ROOT/.env" ]; then
  # grep 이 못 찾으면 종료코드 1 → set -e + pipefail 아래에서 스크립트가 조용히 죽는다.
  # || true 로 받아야 아래 안내 메시지까지 도달한다 (2026-08-06 실측: 출력 0줄·종료코드 1).
  API_KEY="$(grep -E '^YOUTUBE_API_KEY=' "$ROOT/.env" | head -1 | cut -d= -f2- | tr -d '"'"'"' \r' || true)"
fi
# ──────────────────────────────────────────────────────────────────

OUT_DIR="data/comments"; TOP=20; MAX=100; DRY=0; FROM_DB=""
FROM_JSON=(); VIDEOS=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --from-json) FROM_JSON+=("$2"); shift 2;;
    --from-db) FROM_DB="data/index.db"
               if [[ $# -gt 1 && "$2" != --* ]]; then FROM_DB="$2"; shift; fi; shift;;
    --video) shift; while [[ $# -gt 0 && "$1" != --* ]]; do VIDEOS+=("$1"); shift; done;;
    --top) TOP="$2"; shift 2;;
    --max) MAX="$2"; shift 2;;
    --out) OUT_DIR="$2"; shift 2;;
    --dry-run) DRY=1; shift;;
    *) echo "알 수 없는 옵션: $1" >&2; exit 1;;
  esac
done
# $TOP 은 아래에서 SQL 에 문자열로 끼워진다. 숫자만 허용한다 (lt-query.sh --pillar 와 같은 이유).
[[ "$TOP" =~ ^[0-9]+$ ]] || { echo "--top 은 숫자여야 합니다 (받음: $TOP)" >&2; exit 1; }

TODAY="$(date +%Y-%m-%d)"

# 인덱스에서 대상 선별: 기둥 매핑된 영상 중 **댓글 수** 상위, 기수집분 제외.
# 조회수가 아니라 댓글 수인 이유는 헤더 주석 참고.
if [[ -n "$FROM_DB" ]]; then
  [[ -f "$FROM_DB" ]] || { echo "DB 없음: $FROM_DB — 먼저 lt-index.py ingest 를 실행" >&2; exit 1; }
  while IFS= read -r vid; do
    [[ -n "$vid" ]] && VIDEOS+=("$vid")
  done < <(sqlite3 "$FROM_DB" "
    WITH latest AS (
      SELECT video_id, comments,
             ROW_NUMBER() OVER (PARTITION BY video_id ORDER BY snap_date DESC) rn
      FROM snapshots)
    SELECT v.video_id
    FROM latest l JOIN videos v USING(video_id)
    WHERE l.rn=1 AND v.pillar IS NOT NULL AND l.comments > 0
      AND v.video_id NOT IN (SELECT video_id FROM comments)
    ORDER BY l.comments DESC LIMIT $TOP;")
fi

# 수집 JSON에서 조회수 상위 영상 id 추출 (url에서 id 파싱, 중복 제거)
if [[ ${#FROM_JSON[@]} -gt 0 ]]; then
  while IFS= read -r vid; do VIDEOS+=("$vid"); done < <(
    cat ${FROM_JSON[@]} | jq -rs --argjson top "$TOP" '
      # 우리 수집 JSON은 최상위 키가 shorts/videos다. 원본은 items만 알아서 대상이 0이었다 (lt-index.py records_of()와 같은 목록으로 맞춘다)
      [ .[] | if type=="array" then .[]
              else ((.items // .videos // .results // .data // .shorts // []) | .[]) end ] |
      map({id: (try ((.url // .link) |
             capture("(?:v=|shorts/|youtu\\.be/)(?<id>[A-Za-z0-9_-]{6,})").id)
             catch empty),
           views: ((.views // .viewCount // 0) | tonumber? // 0)}) |
      map(select(.id != null)) | unique_by(.id) |
      sort_by(-.views) | .[:$top] | .[].id')
fi

[[ ${#VIDEOS[@]} -gt 0 ]] || { echo "대상 영상 없음 — --from-json 또는 --video 지정" >&2; exit 1; }

if [[ $DRY -eq 1 ]]; then
  echo "dry-run: 다음 ${#VIDEOS[@]}개 영상의 댓글을 수집한다 (예상 할당량 ${#VIDEOS[@]}유닛)"
  printf '  %s\n' "${VIDEOS[@]}"; exit 0
fi

[[ -n "$API_KEY" ]] || { echo "YOUTUBE_API_KEY 없음 — export 하거나 스크립트 상단 키 로딩을 collect-youtube.sh와 맞출 것" >&2; exit 1; }
mkdir -p "$OUT_DIR"

n_ok=0; n_skip=0; n_disabled=0
for vid in "${VIDEOS[@]}"; do
  out="$OUT_DIR/$TODAY-$vid.json"
  if ls "$OUT_DIR"/*-"$vid".json >/dev/null 2>&1; then
    n_skip=$((n_skip+1)); continue           # 증분: 이미 수집한 영상
  fi
  resp="$(curl -sS --max-time 30 -G 'https://www.googleapis.com/youtube/v3/commentThreads' \
    --data-urlencode "part=snippet" \
    --data-urlencode "videoId=$vid" \
    --data-urlencode "maxResults=$MAX" \
    --data-urlencode "order=relevance" \
    --data-urlencode "textFormat=plainText" \
    --data-urlencode "key=$API_KEY")" || { echo "  (경고) $vid 요청 실패" >&2; continue; }

  if jq -e '.error' >/dev/null 2>&1 <<<"$resp"; then
    reason="$(jq -r '.error.errors[0].reason // .error.message' <<<"$resp")"
    if [[ "$reason" == "commentsDisabled" ]]; then
      n_disabled=$((n_disabled+1))
      jq -n --arg d "$TODAY" --arg v "$vid" \
        '{snap_date:$d, video_id:$v, comments:[], note:"comments disabled"}' > "$out"
    else
      echo "  (경고) $vid: $reason" >&2
    fi
    continue
  fi

  jq --arg d "$TODAY" --arg v "$vid" '{
    snap_date: $d, video_id: $v,
    comments: [ .items[] | .snippet.topLevelComment.snippet as $c | {
      comment_id: .id,
      author: $c.authorDisplayName,
      text: $c.textDisplay,
      likes: $c.likeCount,
      published: $c.publishedAt,
      replies: .snippet.totalReplyCount } ]
  }' <<<"$resp" > "$out"
  n_ok=$((n_ok+1))
  sleep 0.3   # 예의상 간격
done

echo "완료: 수집 $n_ok · 건너뜀(기수집) $n_skip · 댓글 비활성 $n_disabled → $OUT_DIR/"
echo "다음: python3 scripts/lt-index.py ingest-comments '$OUT_DIR/*.json' --db data/index.db"
