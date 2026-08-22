#!/usr/bin/env bash
# ref-meta.py 동작 검증 (이 저장소엔 테스트 프레임워크가 없다 — 실행 기반 검증)
#
# 🔴 왜 셸이 아니라 파이썬으로 뺐나: 정규화가 fetch-ref.sh 안 히어독에 있으면 네트워크
#    없이는 검증이 안 되고, 검증 0건인 계약은 이 레포에서 이미 한 번 썩었다
#    (check-storyboard.test.sh 헤더 참고).
#
# 픽스처는 그 자리에서 만든다. yt-dlp 실제 출력에서 우리가 읽는 필드만 남긴 것이다.
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

t() { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi; }
tn() { if echo "$2" | grep -qE "$3"; then echo "  ✗ $1 — 있으면 안 되는 게 있다: '$2'"; FAIL=1; else echo "  ✓ $1"; fi; }

# ── 픽스처 1: 캐러셀 (실측 @benchmark_l RefPost0006) ───────────────────────────
cat > "$TMP/carousel.json" <<'JSON'
{
  "_type": "playlist",
  "id": "RefPost0006",
  "title": "Post by benchmark_l",
  "description": "아직 관계에 서툰 우리 아이들은\n거절과 부정적인 감정을 표현하는 것이",
  "channel": "benchmark_l",
  "uploader_id": "57139580970",
  "uploader": "벤치마크 계정 표시명 | 육아 정보 계정",
  "like_count": 246,
  "comment_count": 5,
  "upload_date": "20260716",
  "playlist_count": 10,
  "webpage_url": "https://www.instagram.com/p/RefPost0006/",
  "entries": [{"id": "Da2kZ4aBt3Z"}, {"id": "Da2kZ5aBvSF"}]
}
JSON

# ── 픽스처 2: 단일 릴스 ─────────────────────────────────────────────────────
cat > "$TMP/reel.json" <<'JSON'
{
  "id": "RefPost0022",
  "title": "Video by benchmark_l",
  "description": "훅 한 줄",
  "channel": "benchmark_l",
  "uploader": "요즘엄마",
  "like_count": 1200,
  "comment_count": 84,
  "upload_date": "20260801",
  "duration": 149.733333,
  "width": 1080,
  "height": 1920,
  "webpage_url": "https://www.instagram.com/reel/RefPost0022/"
}
JSON

# ── 픽스처 3: 좋아요 N (0으로 나누기 방지) ──────────────────────────────────
cat > "$TMP/zero.json" <<'JSON'
{"id": "AAA", "webpage_url": "https://www.instagram.com/p/AAA/",
 "like_count": 0, "comment_count": 0, "description": "", "upload_date": "20260801"}
JSON

# ── 픽스처 4: 🔴 duration 이 없는 진짜 릴스 (2026-08-23 실측 형태) ──────────
# 실제 instagram.com/reel/RefPost0022 의 --dump-single-json 이 이 모양으로 온다.
# duration 만 보고 판정하면 이게 image 로 떨어져 릴스 레인이 통째로 안 선다.
cat > "$TMP/reel-noduration.json" <<'JSON'
{
  "_type": "video",
  "id": "RefPost0022",
  "description": "훅 한 줄",
  "channel": "benchmark_l",
  "uploader": "요즘엄마",
  "like_count": 1200,
  "comment_count": 84,
  "upload_date": "20260801",
  "duration": null,
  "width": 1080,
  "height": 1920,
  "vcodec": "vp09.00.40.08.00.01.01.01.00",
  "acodec": "mp4a.40.5",
  "ext": "mp4",
  "webpage_url": "https://www.instagram.com/reel/RefPost0022/"
}
JSON

# ── 픽스처 5·6: 🔴 세 신호를 «따로» 건다 ────────────────────────────────────
# 픽스처 4 는 _type 과 vcodec 을 «둘 다» 갖고 있어서, vcodec 절을 지워도 _type 절이
# 대신 걸려 테스트가 통과한다 (2026-08-23 돌연변이 검사에서 실측). 세 신호 중 하나가
# 조용히 죽어도 안 잡힌다는 뜻이다. 신호마다 단독으로 서는 픽스처를 따로 둔다.
cat > "$TMP/vcodec-only.json" <<'JSON'
{"id": "BBB", "webpage_url": "https://www.instagram.com/reel/BBB/",
 "description": "", "like_count": 10, "comment_count": 1, "upload_date": "20260801",
 "vcodec": "avc1.640028", "acodec": "mp4a.40.2", "ext": "mp4",
 "width": 1080, "height": 1920}
JSON
cat > "$TMP/vcodec-none.json" <<'JSON'
{"id": "CCC", "webpage_url": "https://www.instagram.com/p/CCC/",
 "description": "", "like_count": 10, "comment_count": 1, "upload_date": "20260801",
 "vcodec": "none", "acodec": "mp4a.40.2"}
JSON

run() { python3 scripts/ref-meta.py --fetched 2026-08-23 < "$1"; }

echo "── 캐러셀"
OUT="$(run "$TMP/carousel.json")"
t "kind=carousel"        "$OUT" '"kind": "carousel"'
t "shortcode"            "$OUT" '"shortcode": "RefPost0006"'
t "account"              "$OUT" '"account": "benchmark_l"'
t "posted 하이픈 형식"    "$OUT" '"posted": "2026-07-16"'
t "likes"                "$OUT" '"likes": 246'
t "comments"             "$OUT" '"comments": 5'
t "engagement 4자리"      "$OUT" '"engagement": 0.0203'
t "media_count=10"       "$OUT" '"media_count": 10'
t "fetched"              "$OUT" '"fetched": "2026-08-23"'
t "캡션 전문"             "$OUT" '아직 관계에 서툰'
tn "캐러셀엔 duration 없다" "$OUT" '"duration"'

echo "── 릴스"
OUT="$(run "$TMP/reel.json")"
t "kind=video"           "$OUT" '"kind": "video"'
t "duration"             "$OUT" '"duration": 149.73'
t "width"                "$OUT" '"width": 1080'
t "media_count=1"        "$OUT" '"media_count": 1'
t "engagement 4자리"      "$OUT" '"engagement": 0.07'

echo "── 좋아요 0"
OUT="$(run "$TMP/zero.json")"
t "engagement null"      "$OUT" '"engagement": null'
t "kind=image"           "$OUT" '"kind": "image"'

echo "── 🔴 duration 없는 진짜 릴스 — image 로 떨어지면 릴스 레인이 안 선다"
OUT="$(run "$TMP/reel-noduration.json")"
t "kind=video (duration 없어도)" "$OUT" '"kind": "video"'
t "duration 은 null 로 둔다"     "$OUT" '"duration": null'
t "해상도는 살린다"              "$OUT" '"height": 1920'

echo "── 🔴 vcodec «단독»으로도 영상이 서야 한다 (_type·duration 둘 다 없음)"
OUT="$(run "$TMP/vcodec-only.json")"
t "vcodec 만으로 kind=video"     "$OUT" '"kind": "video"'

echo "── 🔴 vcodec=none 은 영상이 아니다 (반대 방향)"
OUT="$(run "$TMP/vcodec-none.json")"
t "vcodec none 이면 kind=image"  "$OUT" '"kind": "image"'

echo "── 🔴 댓글 본문은 절대 안 담는다 (ADR-0045 §3)"
OUT="$(run "$TMP/carousel.json")"
tn "comment 텍스트 필드 없음" "$OUT" '(comment_text|comments_text|"top_comments")'

echo
[ $FAIL -eq 0 ] && echo "✅ ref-meta.py 전부 통과" || echo "❌ 실패 있음"
exit $FAIL
