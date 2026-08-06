#!/usr/bin/env bash
# lt-index.py 동작 검증 — 실행 기반 (이 저장소엔 테스트 프레임워크가 없다)
#
# 회귀 1순위: 원본 패키지는 최상위 키 items/videos/results/data 만 읽어서
# 우리 shorts JSON(최상위 키 = "shorts")을 통째로 건너뛰었다. 144편이 조용히 사라졌다.
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT

t() { # t <설명> <실제> <기대패턴>
  if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi
}

mkdir -p "$TMP/data/shorts" "$TMP/data/youtube"
printf '그림책-추천\tP3\n' > "$TMP/data/keywords.tsv"

# shorts: 최상위 키가 "shorts", URL은 /shorts/ 형태
cat > "$TMP/data/shorts/2026-08-01-그림책-추천.json" <<'JSON'
{"collected":"2026-08-01","query":"그림책 추천","shorts":[
 {"title":"A","channel":"c1","url":"https://youtube.com/shorts/AAAAAAAAAAA","seconds":30,"views":1000,"comments":3},
 {"title":"B","channel":"c2","url":"https://youtu.be/BBBBBBBBBBB","seconds":45,"views":2000,"comments":1}
]}
JSON
# 같은 영상 A의 다음 주 스냅샷 (조회수 증가)
cat > "$TMP/data/shorts/2026-08-08-그림책-추천.json" <<'JSON'
{"collected":"2026-08-08","query":"그림책 추천","shorts":[
 {"title":"A","channel":"c1","url":"https://youtube.com/shorts/AAAAAAAAAAA","seconds":30,"views":5000,"comments":9}
]}
JSON
# youtube: 최상위 키가 "videos", URL은 watch?v= 형태
cat > "$TMP/data/youtube/2026-08-01-미매핑키워드.json" <<'JSON'
{"collected":"2026-08-01","query":"x","videos":[
 {"title":"C","channel":"c3","url":"https://youtube.com/watch?v=CCCCCCCCCCC","views":300,"likes":10,"comments":2}
]}
JSON
# 파일명 규약을 어긴 파일 — 죽지 말고 건너뛰어야 한다
echo '[]' > "$TMP/data/shorts/규약없음.json"

DB="$TMP/data/index.db"
OUT="$(python3 scripts/lt-index.py ingest "$TMP/data/shorts/*.json" "$TMP/data/youtube/*.json" --db "$DB" 2>&1)"

t "shorts 최상위 키를 읽는다 (영상 3편)" "$OUT" "영상: 3"
t "규약 위반 파일에 죽지 않는다"        "$OUT" "건너뜀|영상: 3"
t "스냅샷 날짜 2개"                      "$OUT" "스냅샷 날짜: 2"

q() { sqlite3 "$DB" "$1"; }
t "videos는 영상당 1행 (A 중복 적재 안 함)" "$(q "SELECT COUNT(*) FROM videos WHERE video_id='AAAAAAAAAAA'")" "^1$"
t "snapshots는 날짜마다 쌓인다"             "$(q "SELECT COUNT(*) FROM snapshots WHERE video_id='AAAAAAAAAAA'")" "^2$"
t "youtu.be URL에서 id 추출"                "$(q "SELECT COUNT(*) FROM videos WHERE video_id='BBBBBBBBBBB'")" "^1$"
t "watch?v= URL에서 id 추출"                "$(q "SELECT COUNT(*) FROM videos WHERE video_id='CCCCCCCCCCC'")" "^1$"
t "keywords.tsv가 pillar로 들어간다"        "$(q "SELECT pillar FROM videos WHERE video_id='AAAAAAAAAAA'")" "^P3$"
t "미매핑 키워드는 pillar NULL"             "$(q "SELECT COUNT(*) FROM videos WHERE video_id='CCCCCCCCCCC' AND pillar IS NULL")" "^1$"
t "source가 폴더명에서 온다"                "$(q "SELECT source FROM videos WHERE video_id='AAAAAAAAAAA'")" "^shorts$"

echo
[ $FAIL -eq 0 ] && echo "✅ lt-index 전부 통과" || echo "❌ 실패 있음"
exit $FAIL
