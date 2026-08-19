#!/usr/bin/env bash
# publish-buffer.sh · upload-r2.py 동작 검증 (실행 기반 — 이 저장소엔 테스트 프레임워크가 없다)
#
# 🔴 왜 생겼나 (2026-08-18): Buffer 는 예약 시점이 아니라 **발행 시점**에 미디어 URL 을
#    가지러 온다. 그래서 두 가지가 조용히 틀릴 수 있다 —
#    ① 캡션(따옴표·개행·이모지)이 GraphQL 리터럴을 깨서 페이로드가 망가지는 것
#    ② 재렌더한 영상이 «예약해둔 URL» 위에 덮여 다른 게 나가는 것.
#    둘 다 큐에 들어간 뒤에야 드러나므로 여기서 미리 잡는다.
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT

# 테스트는 실 .env 를 안 읽는다 (기계마다 키 유무가 달라 결과가 흔들린다)
export LT_IGNORE_ENV_FILE=1
export R2_PUBLIC_BASE="https://pub-test.r2.dev"
unset BUFFER_API_KEY BUFFER_CHANNEL_ID 2>/dev/null || true

t()  { if echo "$2" | grep -qE "$3";  then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$(echo "$2" | head -3)'"; FAIL=1; fi; }
tf() { if echo "$2" | grep -qF "$3";  then echo "  ✓ $1"; else echo "  ✗ $1 — 없음: '$3'";                    FAIL=1; fi; }
tn() { if echo "$2" | grep -qF "$3";  then echo "  ✗ $1 — 있으면 안 됨: '$3'"; FAIL=1; else echo "  ✓ $1"; fi; }

mkreel() { # mkreel <슬러그> [캡션] → 폴더 경로
  local d="$TMP/$1"; mkdir -p "$d"
  printf '%s' "${2:-훅 한 줄\n—\n매일 밤 한 장, 리틀테일.}" > "$d/caption.txt"
  printf 'FAKE-MP4-%s' "$1" > "$d/reel.mp4"
  printf '우리 아이는 어떻게 받아들이나요?' > "$d/comment.txt"
  echo "$d"
}
mkcard() { # mkcard <슬러그> <장수> → 폴더 경로
  local d="$TMP/$1"; mkdir -p "$d"
  printf '캡션' > "$d/caption.txt"
  local i=1; while [ "$i" -le "$2" ]; do printf 'FAKE-PNG-%s' "$i" > "$d/slide-$i.png"; i=$((i+1)); done
  echo "$d"
}
payload() { # payload <폴더> [추가옵션...] → 보낼 JSON 만
  ./scripts/publish-buffer.sh "$@" --dry-run 2>/dev/null | sed -n '/^{/,$p'
}

echo "▶ 릴스 페이로드"
D="$(mkreel 2026-08-16-미워)"
P="$(payload "$D")"
t  "JSON 이 유효하다"        "$(printf '%s' "$P" | jq -e . >/dev/null 2>&1 && echo ok)" "^ok$"
Q="$(printf '%s' "$P" | jq -r .query)"
tf "video 에셋으로 나간다"    "$Q" "video: { url:"
# 🔴 슬러그가 한글이면 **퍼센트 인코딩**돼서 나간다 (2026-08-20).
#    Buffer 는 발행 시점에 이 URL 을 가지러 오는데, 한글이 날것이면 urllib 가
#    'ascii' codec 으로 죽고 그 예외가 「버킷이 비공개」라는 **거짓 오류**로 나갔다.
#    이 기대값이 날것 한글이라 인코딩을 고친 뒤 여기가 남아 실패하고 있었다 —
#    실물이 맞고 테스트가 낡은 것이었다.
tf "R2 공개 URL 이 박힌다"    "$Q" "https://pub-test.r2.dev/2026-08-16-%EB%AF%B8%EC%9B%8C/reel-"
tn "한글이 날것으로 안 나간다" "$Q" "r2.dev/2026-08-16-미워"
tf "기본은 큐 다음 자리"      "$Q" "mode: addToQueue"
tf "썸네일 프레임을 지정한다" "$Q" "thumbnailOffset: 0"
tn "이미지 에셋은 없다"       "$Q" "image: {"

echo "▶ 카드뉴스 페이로드"
D="$(mkcard 2026-08-17-거짓말 3)"
Q="$(payload "$D" | jq -r .query)"
tf "이미지 에셋으로 나간다"  "$Q" "image: { url:"
# 에셋은 한 줄에 이어 붙으므로 «줄 수»가 아니라 «등장 횟수»를 센다 (grep -c 는 줄 수다)
t  "3장이 다 실린다"          "$(printf '%s' "$Q" | grep -o 'image: { url:' | wc -l | tr -d ' ')" "^3$"
tn "영상 에셋은 없다"         "$Q" "video: {"

echo "▶ 카드뉴스 장 순서 (캐러셀은 순서가 곧 내용이다)"
D="$(mkcard 2026-08-18-순서 11)"                       # 두 자리(slide-10)가 섞인 경우
OUT="$(./scripts/publish-buffer.sh "$D" --dry-run 2>&1)"
Q="$(printf '%s' "$OUT" | sed -n '/^{/,$p' | jq -r .query)"
ORDER="$(printf '%s' "$Q" | grep -o 'slide-[0-9]*-' | sed 's/slide-//;s/-//' | tr '\n' ' ')"
if [ "$ORDER" = "1 2 3 4 5 6 7 8 9 10 " ]; then echo "  ✓ 숫자 순서로 나간다 (사전순 뒤집힘 없음)"
else echo "  ✗ 순서가 틀렸다 — 받음: '$ORDER'"; FAIL=1; fi
tf "10장 초과를 «조용히» 안 자른다" "$OUT" "인스타 캐러셀 상한은 10장"
tf "빠진 장을 이름으로 알려준다"     "$OUT" "빠짐 · slide-11.png"

echo "▶ 시각 지정"
D="$(mkreel 2026-08-18-예약)"
Q="$(payload "$D" --at 2026-08-19T10:00:00.000Z | jq -r .query)"
tf "customScheduled 로 바뀐다" "$Q" "mode: customScheduled"
tf "dueAt 이 박힌다"           "$Q" 'dueAt: "2026-08-19T10:00:00.000Z"'
tn "큐 모드는 사라진다"        "$Q" "addToQueue"

echo "▶ 캡션 이스케이프 (여기가 제일 잘 깨진다)"
CAP='"큰따옴표" 와 \역슬래시\ 그리고
줄바꿈 · 이모지 🎈'
D="$(mkreel 2026-08-18-따옴표 "$CAP")"
P="$(payload "$D")"
t  "JSON 이 유효하다"     "$(printf '%s' "$P" | jq -e . >/dev/null 2>&1 && echo ok)" "^ok$"
BACK="$(printf '%s' "$P" | jq -r .query | sed -n 's/^    text: //p' | jq -r .)"
if [ "$BACK" = "$CAP" ]; then echo "  ✓ 캡션 원문이 그대로 복원된다"
else echo "  ✗ 캡션이 깨졌다 — 받음: '$BACK'"; FAIL=1; fi

echo "▶ 재렌더 사고 방지 (내용 해시 키)"
D="$(mkreel 2026-08-18-해시)"
U1="$(python3 scripts/upload-r2.py 2026-08-18-해시 "$D/reel.mp4" --dry-run | cut -f2)"
U2="$(python3 scripts/upload-r2.py 2026-08-18-해시 "$D/reel.mp4" --dry-run | cut -f2)"
if [ "$U1" = "$U2" ]; then echo "  ✓ 같은 내용이면 같은 URL (재실행이 안전하다)"
else echo "  ✗ 같은 내용인데 URL 이 달라졌다"; FAIL=1; fi
printf 'FAKE-MP4-재렌더' > "$D/reel.mp4"
U3="$(python3 scripts/upload-r2.py 2026-08-18-해시 "$D/reel.mp4" --dry-run | cut -f2)"
if [ "$U1" != "$U3" ]; then echo "  ✓ 내용이 바뀌면 URL 이 바뀐다 (예약본이 안 덮인다)"
else echo "  ✗ 재렌더했는데 URL 이 같다 — 예약해둔 영상이 바뀔 수 있다"; FAIL=1; fi

echo "▶ 거절해야 하는 입력"
mkdir -p "$TMP/빈폴더"
OUT="$(./scripts/publish-buffer.sh "$TMP/빈폴더" --dry-run 2>&1)"; RC=$?
t "caption.txt 없으면 거절"   "$OUT" "caption.txt"
[ "$RC" -ne 0 ] && echo "  ✓ 실패 코드로 끝난다" || { echo "  ✗ caption 없는데 0 으로 끝났다"; FAIL=1; }

mkdir -p "$TMP/미디어없음"; printf '캡션' > "$TMP/미디어없음/caption.txt"
OUT="$(./scripts/publish-buffer.sh "$TMP/미디어없음" --dry-run 2>&1)"; RC=$?
t "미디어 없으면 거절"        "$OUT" "올릴 미디어가 없습니다"
[ "$RC" -ne 0 ] && echo "  ✓ 실패 코드로 끝난다" || { echo "  ✗ 미디어 없는데 0 으로 끝났다"; FAIL=1; }

D="$(mkreel 2026-08-18-키없음)"
OUT="$(./scripts/publish-buffer.sh "$D" 2>&1)"; RC=$?
t "키 없으면 안내하고 멈춘다" "$OUT" "BUFFER_API_KEY"
[ "$RC" -eq 2 ] && echo "  ✓ exit 2 (publish-instagram.sh 와 같은 규약)" \
                || { echo "  ✗ exit $RC — 2 여야 한다"; FAIL=1; }

echo
[ "$FAIL" -eq 0 ] && echo "✅ 전부 통과" || echo "❌ 실패 있음"
exit "$FAIL"
