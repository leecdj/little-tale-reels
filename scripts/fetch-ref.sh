#!/usr/bin/env bash
# fetch-ref.sh — 벤치마크 URL 하나를 «분석할 수 있는 파일»로 바꾼다
#
# 왜: 분해기(analyze-reel.sh)는 파일만 받는다. 그 계약을 깨지 않으려고 취득을 여기
#     한 칸으로 뺐다. 분해기는 URL 을 계속 몰라도 되고, 취득 정책이 바뀌어도 안 바뀐다.
#
# 경계 (ADR-0045):
#   · 공개·로그아웃만 받는다. 쿠키·로그인·가짜 계정은 이 스크립트에 없다.
#   · 댓글 «본문»은 안 받는다 — 좋아요·댓글수·참여율만 (ref-meta.py 가 강제).
#   · 받은 파일은 분석 입력이지 재배포 자산이 아니다 (ADR-0012 §2 유지).
#
# 사용법:
#   ./scripts/fetch-ref.sh <url> [출력디렉터리]
#   ./scripts/fetch-ref.sh https://www.instagram.com/reel/XXXX/
#
# 산출:
#   meta.json         캡션·계정·좋아요·댓글수·참여율·게시일
#   <shortcode>.mp4   영상일 때 — 고정 이름(source.mp4)을 쓰지 않는다. 분해기(analyze-reel.sh·
#                     ref-subtitles.sh)의 기본 출력 경로가 입력 파일 이름에서 나오는데, 모든
#                     영상이 같은 이름이면 서로 다른 벤치마크가 한 기본 경로에서 섞인다
#                     (2026-08-23 리뷰 실측 — CLAUDE.md §4).
#   01.jpg …          캐러셀일 때 (파일 이름 순서 = 장 순서)
set -euo pipefail

# 🔴 cd 하지 않는다. `cd` 한 뒤에 상대 출력 경로를 받으면 **부른 사람 자리가 아니라
#    레포 루트에 파일이 떨어지고**, 성공 줄은 상대 경로를 그대로 찍어 어디 갔는지도 알 수 없다
#    (2026-08-23 리뷰에서 실측). analyze-reel.sh 도 cd 하지 않는다 — 같은 규약을 지킨다.
#    필요한 건 옆 스크립트 한 개뿐이라 절대 경로로 부른다.
HERE="$(cd "$(dirname "$0")" && pwd)"

die() { echo "❌ $*" >&2; exit 1; }

[ $# -ge 1 ] || die "사용법: $0 <url> [출력디렉터리]"
URL="$1"

case "$URL" in
  https://www.instagram.com/*|https://instagram.com/*) ;;
  *) die "인스타 공개 게시물 URL 만 받는다 (받은 것: $URL)" ;;
esac

command -v yt-dlp >/dev/null 2>&1 || die "yt-dlp 가 없다 (brew install yt-dlp)"

# 🔴 고정 이름을 쓰지 않는다 — 두 세션이 동시에 돌면 서로의 임시 파일을 덮는다 (CLAUDE.md §4).
WORK="$(mktemp -d "${TMPDIR:-/tmp}/lt-fetch-$$-XXXXXX")"
trap 'rm -rf "$WORK"' EXIT

echo "▶ 메타데이터 조회"
yt-dlp --no-warnings --skip-download --ignore-no-formats-error \
       --dump-single-json "$URL" > "$WORK/ytdlp.json" \
  || die "메타데이터를 못 받았다 — 비공개이거나 삭제된 게시물일 수 있다: $URL"

python3 "$HERE/ref-meta.py" < "$WORK/ytdlp.json" > "$WORK/meta.json" \
  || die "메타 정규화 실패"

SHORTCODE="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["shortcode"] or "unknown")' "$WORK/meta.json")"
KIND="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["kind"])' "$WORK/meta.json")"

OUT="${2:-data/inbox/ref/$SHORTCODE}"
mkdir -p "$OUT"

if [ "$KIND" = "video" ]; then
  echo "▶ 영상 받는 중"
  yt-dlp --no-warnings -o "$WORK/source.%(ext)s" "$URL" >/dev/null \
    || die "영상을 못 받았다. yt-dlp 권한이 열려 있나? (.claude/settings.json 의 Bash(yt-dlp:*))"
  # 확장자가 mp4 가 아닐 수 있다 — 병합 결과를 찾아 옮긴다
  SRC="$(ls "$WORK"/source.* 2>/dev/null | head -1)"
  [ -n "$SRC" ] || die "받은 영상 파일을 못 찾았다"
  # 🔴 고정 이름 source.mp4 를 쓰지 않는다 — analyze-reel.sh·ref-subtitles.sh 가 입력
  #    파일 이름에서 기본 출력 경로를 뽑는데, 전부 source 면 서로 다른 벤치마크가
  #    같은 기본 경로(data/inbox/reels/source)에서 섞인다 (CLAUDE.md §4).
  mv "$SRC" "$OUT/$SHORTCODE.mp4"
else
  echo "▶ 이미지 받는 중 (장 순서 = 파일 이름 순서)"
  # 🔴 캐러셀 이미지는 «포맷»이 아니라 썸네일로 열린다. --write-thumbnail 이 원본 해상도를 준다.
  # 🔴 인스타는 한 게시물 안에서도 포맷을 섞어 준다 — @benchmark_bi/RefPost0011 은 20장이
  #    `.jpg` 10 · `.heic` 10 으로 왔다 (2026-08-23 실측). HEIC 를 그대로 두면 사람도
  #    도구도 못 읽으므로 ffmpeg 로 접어 규격을 하나로 만든다.
  ( cd "$WORK" && yt-dlp --no-warnings --skip-download --ignore-no-formats-error \
      --write-thumbnail --convert-thumbnails jpg -o "%(playlist_index)02d" "$URL" >/dev/null ) \
    || die "이미지를 못 받았다: $URL"
  # 🔴 확장자로 거르지 않는다. `-name '*.jpg'` 하나였을 때 heic 절반이 조용히 사라졌고,
  #    find 는 0건이어도 성공이라 `set -e` 가 안 잡았다. json 말고는 전부 옮긴다.
  find "$WORK" -maxdepth 1 -type f ! -name '*.json' -exec mv {} "$OUT/" \;
fi

mv "$WORK/meta.json" "$OUT/meta.json"

# 🔴 받은 개수를 «파일로» 센다. 예전엔 성공 줄이 meta 의 media_count 를 찍어서, 절반만
#    떨어져도 «20개»라고 말했다. 말한 것과 받은 것이 어긋나면 그건 실패다 — 반쪽으로
#    분석하면 장 순서도 낙차 지점도 틀린다. 파일은 남긴다(들여다볼 수 있게), 종료코드로 운다.
GOT="$(find "$OUT" -maxdepth 1 -type f ! -name 'meta.json' | wc -l | tr -d ' ')"
WANT="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["media_count"])' "$OUT/meta.json")"

echo "✅ $OUT/"
python3 - "$OUT/meta.json" "$GOT" <<'PY'
import json, sys
m = json.load(open(sys.argv[1]))
print(f"   {m['kind']} · @{m['account']} · {m['posted']}")
print(f"   좋아요 {m['likes']} · 댓글 {m['comments']} · 참여율 {m['engagement']}")
# 🔴 duration 은 영상이어도 null 일 수 있다 (실측 2026-08-23 — 인스타 릴스가 그렇다).
#    kind 만 보고 이어붙이면 화면에 «Nones» 가 찍힌다. 값이 있을 때만 붙인다.
dur = f" · {m['duration']}s" if m.get("duration") else ""
print(f"   미디어 {m['media_count']}개 · 받은 파일 {sys.argv[2]}개{dur}")
PY

if [ "$GOT" -ne "$WANT" ]; then
  echo "⚠️  반쪽 취득 — ${WANT}개라는데 ${GOT}개만 떨어졌다. 받은 건 위 자리에 남겨 뒀다." >&2
  echo "    이대로 분석하면 장 순서와 낙차 지점이 틀린다. 다시 받아라." >&2
  exit 1
fi
