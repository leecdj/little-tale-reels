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

# 🔴 **기본 캡션은 v7 이야기형이다** (2026-10-02 · ADR-0604 D6). 캡션 자가 적재 직전에
#    서므로, 옛 기본값(「훅 한 줄 / — / 매일 밤 한 장, 리틀테일.」)을 그대로 두면 **이 파일의
#    릴스 시험 거의 전부가 캡션 때문에 막힌다** — 페이로드 모양·이스케이프·첫 댓글을 재는
#    표본이 **엉뚱한 이유로** 떨어진다(실측으로 아홉이 그렇게 깨졌다).
#    한 표본은 한 규칙만 잰다 — 그래서 기본값을 규격에 맞춘다.
#    🔴 **첫 줄에 `[EP.NN]` 을 두지 않는다** (2026-10-16 정정 · A29 · ADR-0610 이 회차 번호를 걷었다).
#    옛 첫 줄 「[EP.01] 시험 표본이라 한 줄이에요 🙋」은 A29 에 걸려 **릴스 시험 전부가 main 에서 red 였다**
#    (실측 48건 ✗). 첫 줄은 «아이가 하는 행동 한 줄 + 이모지 하나»다.
V7_DEFAULT_CAPTION='불 끄고 나면 물 달라고 다시 부르는 아이 💧

🙋 이런 적 있으시죠?
시험 표본이라 장면은 짧게 적어요.
그때 부모가 한 말도 한 줄이에요.
그래서 든 감정도 한 줄이에요.

🧠 그런데 그때 아이 마음은 이래요.
이 나이 아이는 아직 시간을 길이로 느끼지 못해요.
그래서 언제 끝나는지 모르는 기다림이 더 힘들어요.

💡 이렇게 말해 보세요.
"이 노래 끝날 때까지만."
끝이 어디인지 보이면 기다리는 일이 훨씬 쉬워져요.

💬 아이가 제일 못 기다리는 건 언제인가요? 댓글로 들려주세요.
💾 다시 보려면 [저장]해 두세요.
❤️ 육아 동지에게 [공유]해 주세요.
'
mkreel() { # mkreel <슬러그> [캡션] → 폴더 경로
  local d="$TMP/$1"; mkdir -p "$d"
  printf '%s' "${2:-$V7_DEFAULT_CAPTION}" > "$d/caption.txt"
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
tn "첫 댓글은 안 실린다"      "$Q" "firstComment"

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
# 🔴 이 표본은 **일부러** v7 이 아니다 — 재는 것이 캡션 규격이 아니라 **GraphQL 리터럴**이다
#    (따옴표·역슬래시·줄바꿈·이모지가 페이로드를 깨뜨리는가). 캡션 자를 명시적으로 면제한다.
P="$(payload "$D" --caption-era-waive "이스케이프만 재는 표본이다")"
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

echo "▶ 폐기된 첫 댓글 (ADR-0087)"
# 🔴 왜 생겼나 (2026-08-31 실측): 2026-08-29-부부싸움 의 comment.txt 가 **안 채운
#    골격 그대로**였고 — 「(B1 · 장면 — 언제·어디서. 1인칭으로 두 줄)」 —
#    publish-buffer.sh 는 `[ -f ] && [ -s ]` 만 보고 그걸 firstComment 로 실었다.
#    파이프라인에 막는 게 하나도 없었다. 사람이 손으로 열어 보고 잡았다.
#    `check-comment.py` 는 통과시켰다(폐지 뒤로 comment.txt 를 안 요구한다).
TEMPLATE='(B1 · 장면 — 언제·어디서. 1인칭으로 두 줄)

(B2 · 안 되는 것 — 막힌 시도를 2줄 이상 나열한다)

(B3 · 🔴 남한테 못 한 말 한 줄 — 「솔직히…」. 이게 없으면 그냥 긴 성공담이다)
'
mkcomment() { # mkcomment <슬러그> <첫댓글 본문> → 폴더 경로
  local d; d="$(mkreel "$1")"; printf '%s' "$2" > "$d/comment.txt"; echo "$d"
}

# ① 실측 사고 그대로 — 폐지 이후 편 + 안 채운 골격
D="$(mkcomment 2026-08-29-부부싸움 "$TEMPLATE")"
OUT="$(./scripts/publish-buffer.sh "$D" --dry-run 2>&1)"; RC=$?
t  "안 채운 골격을 거절한다"      "$OUT" "안 채운 골격"
tf "걸린 줄을 보여준다"           "$OUT" "(B1 · 장면"
tf "지우라고 알려준다"            "$OUT" "rm "
[ "$RC" -ne 0 ] && echo "  ✓ 실패 코드로 끝난다" || { echo "  ✗ 골격인데 0 으로 끝났다"; FAIL=1; }
tn "페이로드를 안 만든다"         "$OUT" "createPost"

# ② 폐지 이후 편은 «채워져 있어도» 찌꺼기다 — 캡션이 고백을 진다
D="$(mkcomment 2026-08-29-채운편 '어젯밤 아이를 재우고 나서야 남편 얼굴을 봤어요.')"
OUT="$(./scripts/publish-buffer.sh "$D" --dry-run 2>&1)"; RC=$?
t  "폐지 이후 편의 comment.txt 를 거절한다" "$OUT" "폐지"
[ "$RC" -ne 0 ] && echo "  ✓ 실패 코드로 끝난다" || { echo "  ✗ 폐지 이후 편인데 0 으로 끝났다"; FAIL=1; }

# ③ 폐지 **당일**도 이후다 (경계 — 2026-08-27 부터 안 쓴다)
D="$(mkcomment 2026-08-27-폐지당일 '채워진 고백이에요.')"
OUT="$(./scripts/publish-buffer.sh "$D" --dry-run 2>&1)"; RC=$?
[ "$RC" -ne 0 ] && echo "  ✓ 폐지 당일(2026-08-27)도 거절한다" \
                || { echo "  ✗ 폐지 당일이 통과했다"; FAIL=1; }

# ④ 골격은 **날짜와 무관하게** 거절한다 — 옛 편이라도 자리표시자는 이력이 아니다
D="$(mkcomment 2026-08-16-옛편골격 "$TEMPLATE")"
OUT="$(./scripts/publish-buffer.sh "$D" --dry-run 2>&1)"; RC=$?
t "폐지 전 편이어도 골격이면 거절" "$OUT" "안 채운 골격"
[ "$RC" -ne 0 ] && echo "  ✓ 실패 코드로 끝난다" || { echo "  ✗ 옛 편 골격이 통과했다"; FAIL=1; }

# ⑤ 날짜를 못 읽는 슬러그는 «옛 편»이 아니다 — 새 편은 전부 날짜가 붙는다
D="$(mkcomment 날짜없는폴더 '채워진 고백이에요.')"
OUT="$(./scripts/publish-buffer.sh "$D" --dry-run 2>&1)"; RC=$?
t  "날짜 없는 슬러그는 폐지 이후로 본다" "$OUT" "편 날짜를 못 읽었습니다"
[ "$RC" -ne 0 ] && echo "  ✓ 실패 코드로 끝난다" || { echo "  ✗ 날짜 없는 폴더가 통과했다"; FAIL=1; }

# ⑥ 폐지 **전** 편은 그대로 둔다 (ADR-0087 §3) — 다만 안 싣고, 안 싣는다고 말한다
D="$(mkcomment 2026-08-16-옛편 '저희는 그냥 뒀어요. 첫 장으로 돌리면 책을 덮더라고요.')"
OUT="$(./scripts/publish-buffer.sh "$D" --dry-run 2>&1)"; RC=$?
[ "$RC" -eq 0 ] && echo "  ✓ 폐지 전 편은 통과한다" || { echo "  ✗ 옛 편이 거절됐다 — $OUT"; FAIL=1; }
t  "안 보낸다고 말한다"       "$OUT" "안 보냅니다"
Q="$(printf '%s' "$OUT" | sed -n '/^{/,$p' | jq -r .query)"
tn "firstComment 가 안 나간다" "$Q" "firstComment"
tf "그래도 게시물은 만든다"    "$Q" "createPost"

# ── 혼합 캐러셀 — 어떤 장에 motion/slide-N.mp4 가 있으면 그 칸만 영상 (ADR-0259) ──
echo "▶ 혼합 캐러셀"
D="$(mkcard 2026-09-06-혼합 4)"
# mkcard 는 slide-1 … slide-N 을 만든다 — 마지막 칸에 모션을 둔다(CTA 자리)
mkdir -p "$D/motion"; printf 'FAKE-MP4' > "$D/motion/slide-4.mp4"
OUT="$(./scripts/publish-buffer.sh "$D" --dry-run 2>&1)"
t  "영상 칸 수를 사람에게 말한다" "$OUT" "영상 1칸"
Q="$(payload "$D" | jq -r .query)"
tf "영상 칸이 video 로 나간다"   "$Q" "video: { url:"
tf "나머지는 image 로 나간다"    "$Q" "image: { url:"
# 🔴 순서가 뒤집히면 캐러셀이 딴 편이 된다 — 마지막 칸이 영상인지 자리로 본다
_LAST="$(printf '%s' "$Q" | grep -o 'assets: \[.*\]' | grep -o '{ [a-z]*: { url[^}]*}[^}]*}' | tail -1)"
case "$_LAST" in
  *video*) echo "  ✓ 영상이 **마지막 칸**에 선다 (자리가 안 뒤집힌다)" ;;
  *) echo "  ✗ 마지막 칸이 영상이 아니다 — $_LAST"; FAIL=1 ;;
esac
# 모션이 없으면 예전 그대로 (회귀 방어)
D2="$(mkcard 2026-09-06-정지만 4)"
OUT2="$(./scripts/publish-buffer.sh "$D2" --dry-run 2>&1)"
tn "모션이 없으면 «영상 N칸»을 안 말한다" "$OUT2" "영상"
tn "모션이 없으면 video 가 안 나간다"     "$(payload "$D2" | jq -r .query)" "video:"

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

# 🔴 적재 뒤 «예약됨»인지 실제로 묻는가 (2026-09-19 · ADR-0439 후속)
#    draft 도 dueAt 을 가지므로 dueAt 만 보면 «예약됨»과 구별이 안 된다. 실측으로
#    인스타 대기 12건 중 9건이 draft 였고 그중 하나는 그날 20:00 에 나갈 편이었다.
echo
echo "▶ 적재 뒤 상태 확인"
if grep -q 'id dueAt status' scripts/publish-buffer.sh; then
  echo "  ✓ 재확인 쿼리가 status 를 묻는다"
else
  echo "  ✗ 재확인 쿼리에 status 가 없다 — draft 를 «예약됨»으로 읽는다"; FAIL=1
fi
if grep -q 'scheduled|sending|sent' scripts/publish-buffer.sh && grep -q 'exit 4' scripts/publish-buffer.sh; then
  echo "  ✓ 예약이 아니면 원장에 안 적고 멈춘다 (exit 4)"
else
  echo "  ✗ draft 로 들어가도 그냥 지나간다"; FAIL=1
fi
# queued.log 기록이 그 판정 «뒤»에 와야 한다 — 앞에 오면 안 나갈 편이 원장에 남는다
_st=$(grep -n 'exit 4' scripts/publish-buffer.sh | head -1 | cut -d: -f1)
_lg=$(grep -n 'output/queued.log' scripts/publish-buffer.sh | tail -1 | cut -d: -f1)
if [ -n "$_st" ] && [ -n "$_lg" ] && [ "$_st" -lt "$_lg" ]; then
  echo "  ✓ 원장 기록이 상태 판정 뒤에 있다"
else
  echo "  ✗ 원장에 먼저 적고 나서 판정한다 — 안 나갈 편이 «적재 완료»로 남는다"; FAIL=1
fi


# 🔴 «나갔다»를 성공으로 읽지 않는가 (2026-09-30 · 세 편이 적재 57~61초 뒤에 발행됐다)
#    5초 시점엔 scheduled/20:00 이라 아무 이상이 없었고, 원장에도 20:00 이 적혔다.
#    그 시각 이미 인스타에 올라가 있었다 — 되돌릴 수 없는 쪽으로 조용히 틀렸다.
echo
echo "▶ 예약이 발행으로 바뀐 것을 잡는가"
if grep -q 'for _w in 5 10' scripts/publish-buffer.sh; then
  echo "  ✓ 큐가 정착할 틈을 5초보다 길게 준다"
else
  echo "  ✗ 5초만 기다린다 — 그 뒤에 Buffer 가 옮기면 못 본다"; FAIL=1
fi
if grep -q 'SENT_EARLY=1' scripts/publish-buffer.sh; then
  echo "  ✓ 부탁한 자리가 먼 미래인데 나갔으면 사고로 표시한다"
else
  echo "  ✗ sent 를 그냥 성공으로 읽는다"; FAIL=1
fi
if grep -q '예약이 아니라 바로 나갔습니다' scripts/publish-buffer.sh; then
  echo "  ✓ 되돌릴 수 없다는 것을 사람이 보는 자리에 찍는다"
else
  echo "  ✗ 사고를 조용히 넘긴다"; FAIL=1
fi
# 판정이 «sending|sent» 를 따로 보는 case 를 가져야 한다 (옛 판은 scheduled 와 한 칸이었다)
if grep -q '^  sending|sent)' scripts/publish-buffer.sh; then
  echo "  ✓ sent 를 scheduled 와 다른 칸으로 본다"
else
  echo "  ✗ sent 가 scheduled 와 같은 칸이다 — 사고가 성공으로 읽힌다"; FAIL=1
fi

echo
# 🔴 **릴스는 21:00 자리에 안 들어간다** (2026-10-02 사장님 확정 · ADR-0604 — 21:00 은
#    카드뉴스 자리다). `next-slot.py` 가 고른 자리는 애초에 맞지만 **`--at` 은 사람이 준다** —
#    규칙이 자동 경로에만 있으면 손으로 주는 자리에서 그대로 깨진다(§3-b 의 그 모양).
echo "▶ 릴스 21:00 금지 · 카드뉴스 19:00 경고 (ADR-0604)"
# 🔴 `mkreel` 은 옛 `comment.txt` 를 같이 깐다 — 그러면 ADR-0087 가드에서 먼저 죽어
#    **엉뚱한 이유로 «막혔다»가 통과로 센다.** 자리 규칙만 재려면 그 파일이 없어야 한다.
# 🔴 **캡션도 v7 이야기형이어야 한다** (2026-10-02 · ADR-0604 D6). 캡션 자가 이 가드보다
#    **앞에** 서므로, `mkreel` 의 기본 캡션(v4 꼴)을 그대로 두면 이 둘이 자리가 아니라
#    캡션 때문에 막힌다 — 실측으로 그렇게 깨졌다. 한 표본은 한 규칙만 재야 한다.
D="$(mkreel 2026-10-25-슬롯)"; rm -f "$D/comment.txt"
cp "tests/fixtures/caption/2026-10-25-pass-v7s-ep22-다해야돼/caption.txt" "$D/caption.txt"
# 21:00 KST = 12:00 UTC
OUT="$(./scripts/publish-buffer.sh "$D" --at 2026-10-25T12:00:00.000Z --dry-run 2>&1)"; RC=$?
[ "$RC" -ne 0 ] && echo "  ✓ 릴스를 21:00 에 넣으면 멈춘다" \
               || { echo "  ✗ 릴스가 21:00 자리로 그냥 들어갔다"; FAIL=1; }
tf "왜 막았는지 말한다" "$OUT" "21:00 은 카드뉴스 자리입니다"
# 19:00 KST = 10:00 UTC — 릴스의 자리다. 통과해야 한다.
OUT="$(./scripts/publish-buffer.sh "$D" --at 2026-10-25T10:00:00.000Z --dry-run 2>&1)"; RC=$?
[ "$RC" -eq 0 ] && echo "  ✓ 릴스 19:00 은 그대로 통과한다" \
               || { echo "  ✗ 릴스 19:00 이 막혔다 — 가드가 제 자리를 물었다"; FAIL=1; }
# 카드뉴스가 19:00 이면 **경고만** 한다 (사람이 일부러 그럴 수 있다).
# 🔴 종류는 폴더가 말한다 — `slide-*.png` 면 카드뉴스다(`--kind` 라는 옵션은 없다).
DC="$(mkcard 2026-10-25-카드 8)"
OUT="$(./scripts/publish-buffer.sh "$DC" --at 2026-10-25T10:00:00.000Z --dry-run 2>&1)"; RC=$?
[ "$RC" -eq 0 ] && echo "  ✓ 카드뉴스 19:00 은 막지 않는다 (경고만)" \
               || { echo "  ✗ 카드뉴스 19:00 을 막았다 — 경고여야 한다"; FAIL=1; }
tf "19:00 은 릴스 자리라고 알린다" "$OUT" "19:00 은 릴스 자리입니다"

echo
# 🔴 **캡션 자가 적재 직전에 선다** (2026-10-02 사장님 지시 · ADR-0604 D6 —
#    「항상 캡션은 이렇게 작성해야한다고 **버퍼에 올릴때**」). 이 스크립트는 캡션을 Buffer 로
#    나르면서 **규격을 한 줄도 안 보고 있었다.** 적재된 캡션은 그 뒤로 사람이 손으로 고친다.
echo "▶ 캡션 자 — 버퍼에 올리기 전에 선다 (ADR-0604 D6)"
FIXV7="tests/fixtures/caption/2026-10-25-pass-v7s-ep22-다해야돼/caption.txt"
mkreel_cap() { # mkreel_cap <슬러그> <캡션 파일> → 폴더
  local d="$TMP/$1"; mkdir -p "$d"
  cp "$2" "$d/caption.txt"; printf 'FAKE-MP4' > "$d/reel.mp4"; echo "$d"
}
# ① v7 이야기형은 그대로 지나간다
D="$(mkreel_cap 2026-10-25-캡션좋음 "$FIXV7")"
OUT="$(./scripts/publish-buffer.sh "$D" --at 2026-10-25T10:00:00.000Z --dry-run 2>&1)"; RC=$?
[ "$RC" -eq 0 ] && echo "  ✓ v7 이야기형 캡션은 통과한다" \
               || { echo "  ✗ 멀쩡한 v7 캡션이 막혔다 — $OUT"; FAIL=1; }
# ② 옛 v7 정보형(🧠 1️⃣ 2️⃣ ✨ 📌)은 막힌다 — 「항상 이야기형」이 지시다
printf '%s' '[EP.14] 잠들기 전 끊임없는 요구 🛑

───

🧠 뇌과학으로 보는 아이의 속마음
1️⃣ 편도체의 위협 경보
어두운 방에 혼자 남겨지면 뇌가 생존 위협 신호를 보내요.

💡 오늘 밤, 이렇게 말해 보세요
"10분 뒤에 한 번 더 올게."
✨ 왜 효과적일까요?
• 안정감을 줘요.

📌 실천 팁 진짜 10분 뒤에 들어가 토닥여 주세요.

💾 나중에 다시 보려면 [저장]해 두세요.
❤️ 육아 동지에게 [공유]해 주세요.
' > "$TMP/info.txt"
D="$(mkreel_cap 2026-10-25-캡션옛정보형 "$TMP/info.txt")"
OUT="$(./scripts/publish-buffer.sh "$D" --at 2026-10-25T10:00:00.000Z --dry-run 2>&1)"; RC=$?
[ "$RC" -ne 0 ] && echo "  ✓ 옛 정보형 캡션은 적재가 막힌다" \
               || { echo "  ✗ 옛 정보형 캡션이 그냥 올라갔다"; FAIL=1; }
# 🔴 문구가 2026-10-21 에 옮겨 갔다 (ADR-0730) — 1️⃣2️⃣ 는 더 이상 지문이 아니고
#    옛 정보형의 지문은 «✨ 왜 효과 · 📌 실천 · ─── 이고 🙋 가 없다»이다.
tf "왜 막았는지 말한다"          "$OUT" "옛 정보형 캡션이다"
tf "고치는 길을 알려준다"        "$OUT" "docs/CAPTION-COMMENT.md §v7"
# 🔴 **업로드보다 앞에 선다** — 반려될 캡션에 R2 업로드를 태우지 않는다
tn "R2 업로드를 안 태운다"       "$OUT" "r2.dev"
# ③ 「왜」를 적으면 지나간다 — 이미 나간 편을 일부러 다시 올릴 자리가 있다
OUT="$(./scripts/publish-buffer.sh "$D" --at 2026-10-25T10:00:00.000Z \
        --caption-era-waive "이미 나간 편 재적재" --dry-run 2>&1)"; RC=$?
[ "$RC" -eq 0 ] && echo "  ✓ --caption-era-waive 면 지나간다" \
               || { echo "  ✗ 면제했는데도 막혔다"; FAIL=1; }
tf "면제 이유를 로그에 남긴다"    "$OUT" "이미 나간 편 재적재"
# 🔴 **면제한 캡션에 «경고»가 붙어 있어도 적재가 살아야 한다** (2026-10-26 회귀 시험).
#    실측: 면제 갈래의 `while` 이 마지막 반복에서 `[ "$lvl" = "ERR" ]` 에 걸려 거짓이면
#    **루프가 1 로 끝나고 `set -e` 가 스크립트를 아무 말 없이 죽였다.** CAP_OUT 은
#    ERR 먼저 WARN 나중이라, **경고가 하나라도 있는 편은 항상** 그렇게 죽는다.
#    🔺 위 ③ 은 경고가 없는 캡션이라 **우연히 통과했다** — 그래서 한 번도 안 걸렸다.
#       EP.36 은 올라가고 EP.37 은 안 올라가서 알았다.
printf '%s' '🙋 블록이 무너지고 동생이 울자
돌아보니 첫째만 혼내게 된 저녁.

🧠 아이에게는 그 전에 일어난 '"'"'자신의 이야기'"'"'가 있거든요.

순서만 조금 바꿔 들어주셔도 "엄마는 나만 혼내"라는 서운함은 눈에 띄게 줄어들어요.

💡 이럴 때는 이렇게 말해 보세요.

1️⃣ 혼내기 전에 먼저 물어 주세요.
"무슨 일이었는지 먼저 말해 줄래?"

🌱 억울한 건 혼난 게 아니라 안 물어본 거예요.
💬 첫째가 억울해할 때 어떻게 하시나요?
' > "$TMP/warn.txt"
D="$(mkreel_cap 2026-10-25-면제에경고 "$TMP/warn.txt")"
OUT="$(./scripts/publish-buffer.sh "$D" --at 2026-10-25T10:00:00.000Z \
        --caption-era-waive "사장님 원고 그대로" --dry-run 2>&1)"; RC=$?
[ "$RC" -eq 0 ] && echo "  ✓ 면제 + 경고가 같이 있어도 적재가 산다" \
               || { echo "  ✗ 면제했는데 경고 때문에 조용히 죽었다 (rc=$RC)"; FAIL=1; }
tf "그래도 면제 이유는 남는다"    "$OUT" "사장님 원고 그대로"
# ④ 자리표시자가 남은 뼈대는 막힌다 — 뼈대가 그대로 인스타로 나가는 것을 여기서 막는다
printf '%s' '[EP.99] 시험용 한 줄 🙋

🙋 이런 적 있으시죠?
[부모가 겪는 장면 1~2줄 · 언제, 어디서, 아이가 뭐라고 했는지]

🧠 그런데 그때 아이 마음은 이래요.
아이는 아직 시간을 길이로 느끼지 못해요.

💡 이렇게 말해 보세요.
"이 노래 끝날 때까지만."
끝이 보이면 기다리는 일이 쉬워져요.

💬 아이가 제일 못 기다리는 건 언제인가요? 댓글로 들려주세요.
💾 다시 보려면 [저장]해 두세요.
❤️ 육아 동지에게 [공유]해 주세요.
' > "$TMP/ph.txt"
D="$(mkreel_cap 2026-10-25-캡션뼈대 "$TMP/ph.txt")"
OUT="$(./scripts/publish-buffer.sh "$D" --at 2026-10-25T10:00:00.000Z --dry-run 2>&1)"; RC=$?
[ "$RC" -ne 0 ] && echo "  ✓ 자리표시자가 남은 뼈대는 막힌다" \
               || { echo "  ✗ 뼈대가 그대로 올라갔다"; FAIL=1; }
tf "어느 자리표시자인지 보여준다" "$OUT" "자리표시자가 남아 있다"
# ⑤ 🔴 **카드뉴스에는 이 자를 안 댄다** — 다른 트랙이고 캡션 꼴이 시리즈마다 다르다
#    (make-cardnews/SKILL.md §3 — 릴스 자를 대면 전부 반려된다)
D="$(mkcard 2026-10-25-캡션카드 3)"
OUT="$(./scripts/publish-buffer.sh "$D" --at 2026-10-25T12:00:00.000Z --dry-run 2>&1)"; RC=$?
[ "$RC" -eq 0 ] && echo "  ✓ 카드뉴스에는 릴스 캡션 자를 안 댄다" \
               || { echo "  ✗ 카드뉴스가 릴스 캡션 자에 걸렸다 — $OUT"; FAIL=1; }

# ⑥ 🔴 **`--replace` — 재업로드가 옛 글을 지운다** (2026-10-16 · EP.34 가 큐에 둘이던 자리)
#    dry-run 은 createPost 앞에서 끝나므로 «삭제 호출»은 여기서 못 본다 — 그래서 삭제는
#    `buffer-delete-post.sh` 로 떼어 그쪽 짝 시험이 재고, 여기선 «인자가 받아지고 말해지는가»만 본다.
#    🔴 슬러그 날짜는 첫 댓글 폐지(2026-08-27 · ADR-0087)와 캡션 시대 자(2026-10-02 · A29) **둘 다 앞**으로
#    둔다 — 기본 픽스처는 comment.txt 가 있고 캡션이 `[EP.01]` 로 시작해서, 그 뒤 날짜면 다른 자에 걸려
#    «엉뚱한 이유로» 떨어진다(한 표본은 한 규칙만 잰다 · 위 payload() 케이스들이 08-16 을 쓰는 이유).
D="$(mkreel 2026-08-20-교체시험)"
OUT="$(./scripts/publish-buffer.sh "$D" --at 2026-08-20T10:00:00.000Z --replace OLD123 --dry-run 2>&1)"; RC=$?
tf "--replace dry-run 은 교체 예정을 말한다" "$OUT" "교체 예정: OLD123 (적재 확인 뒤 삭제)"
[ "$RC" -eq 0 ] && echo "  ✓ --replace 가 dry-run 을 안 깨뜨린다" || { echo "  ✗ --replace dry-run 종료 $RC — $(echo "$OUT" | grep '❌' | head -1)"; FAIL=1; }
OUT="$(./scripts/publish-buffer.sh "$D" --at 2026-08-20T10:00:00.000Z --replace --dry-run 2>&1)"; RC=$?
[ "$RC" -ne 0 ] && echo "  ✓ --replace 에 값이 없으면 멈춘다" || { echo "  ✗ --replace 빈 값(다음 옵션을 값으로 먹음)이 통과했다"; FAIL=1; }
t  "삭제는 buffer-delete-post.sh 가 한다 (호출이 있다)" "$(grep -c 'buffer-delete-post.sh' scripts/publish-buffer.sh)" "^[1-9]"

echo
[ "$FAIL" -eq 0 ] && echo "✅ 전부 통과" || echo "❌ 실패 있음"
exit "$FAIL"
