#!/usr/bin/env bash
# archive-reel.sh 시험 — 보관 이름과 «조용히 안 하기»를 못박는다.
#
# 🔴 왜 별도 시험인가: 이 일이 publish-buffer.sh 안에 있었으면 시험이 **하나도 안 걸린다** —
#    그 짝 시험은 전부 `--dry-run` 경로인데 dry-run 은 createPost 앞에서 끝나고,
#    보관은 그 뒤다. 떼어 놓은 이유가 이것이라 여기서 그 이유를 지킨다.
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT

t()  { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$(echo "$2" | head -3)'"; FAIL=1; fi; }
tf() { if echo "$2" | grep -qF "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 없음: '$3'"; FAIL=1; fi; }
teq(){ if [ "$2" = "$3" ]; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음 '$2' · 기대 '$3'"; FAIL=1; fi; }
# 🔴 `tn`(나오면 안 되는 것)이 **정의된 적이 없었다** (2026-09-16 발견). 그런데 아래에서 두 번
#    부르고 있었다 — bash 는 「command not found」를 stderr 로 뱉고 **FAIL 을 안 세운다.**
#    그래서 그 검사들은 한 번도 안 돌았는데 스위트는 「✅ 전부 통과」였다.
#    CLAUDE.md §9 의 «안 터지고 조용히 틀리는» 자리 그대로다 — 시험 자신이 그 병을 앓았다.
tn() { if echo "$2" | grep -qF "$3"; then echo "  ✗ $1 — 나오면 안 되는 것이 나왔다: '$3'"; FAIL=1; else echo "  ✓ $1"; fi; }

have_ffmpeg=1; command -v ffmpeg >/dev/null 2>&1 || have_ffmpeg=0

mkep() { # mkep <슬러그> <초> → 폴더. 진짜 mp4 를 굽는다(길이를 재는 게 이 시험의 핵심이다)
  local d="$TMP/src/$1"; mkdir -p "$d"
  if [ "$have_ffmpeg" -eq 1 ]; then
    ffmpeg -v error -f lavfi -i "testsrc2=size=64x64:rate=10:duration=$2" \
           -c:v libx264 -pix_fmt yuv420p "$d/reel.mp4" </dev/null
  else
    printf 'NOT-AN-MP4' > "$d/reel.mp4"
  fi
  echo "$d"
}

echo "▶ 이름 — 날짜 접두사를 떼고 길이를 붙인다"
OUT="$TMP/보관1"; mkdir -p "$OUT"
EP="$(mkep 2026-08-28-안가면안돼 3)"
RES="$(LT_VIDEO_ARCHIVE="$OUT" ./scripts/archive-reel.sh "$EP" 2>&1)"; RC=$?
teq "종료 코드 0" "$RC" "0"
if [ "$have_ffmpeg" -eq 1 ]; then
  tf "날짜 접두사가 떨어진다" "$(ls "$OUT")" "안가면안돼-3.0초.mp4"
  t  "«2026-» 가 이름에 안 남는다" "$(ls "$OUT")" '^안가면안돼'
else
  echo "  ⚠️ ffmpeg 없음 — 길이 검사는 건너뜀 (이름 규칙만 본다)"
  t "편 이름으로 시작한다" "$(ls "$OUT")" '^안가면안돼'
fi

echo "▶ 길이가 다르면 이름도 다르다 (같은 편을 두 번 구워도 안 덮어쓴다)"
if [ "$have_ffmpeg" -eq 1 ]; then
  EP2="$(mkep 2026-08-29-안가면안돼 5)"
  LT_VIDEO_ARCHIVE="$OUT" ./scripts/archive-reel.sh "$EP2" >/dev/null 2>&1
  teq "보관함에 두 파일" "$(ls "$OUT" | wc -l | tr -d ' ')" "2"
  tf "5초판이 따로 남는다" "$(ls "$OUT")" "안가면안돼-5.0초.mp4"
else
  echo "  ⚠️ ffmpeg 없음 — 건너뜀"
fi

echo "▶ 날짜 접두사가 없는 편도 된다 (커버·수동 폴더)"
OUT2="$TMP/보관2"; mkdir -p "$OUT2"
EP3="$(mkep 배터리 2)"
RES="$(LT_VIDEO_ARCHIVE="$OUT2" ./scripts/archive-reel.sh "$EP3" 2>&1)"
t "이름이 편 그대로다" "$(ls "$OUT2")" '^배터리'

# ── 카드뉴스 (2026-09-04 · 옛 판은 reel.mp4 가 없으면 실패해서 **조용히 안 보관됐다**) ──
echo "▶ 카드뉴스는 편 폴더로 보관한다"
OUT3="$TMP/보관3"; mkdir -p "$OUT3"
CN="$TMP/2026-09-06-질문중심"; mkdir -p "$CN/motion"
for i in 0 1 2 3; do printf 'PNG%s' "$i" > "$CN/slide-$i.png"; done
printf 'MP4' > "$CN/motion/slide-3.mp4"
printf '캡션' > "$CN/caption.txt"
RES="$(LT_VIDEO_ARCHIVE="$OUT3" ./scripts/archive-reel.sh "$CN" 2>&1)"; RC=$?
teq "카드뉴스도 종료 0" "$RC" "0"
tf  "편 폴더가 생긴다"  "$(ls "$OUT3")" "질문중심"
tf  "캡션도 같이 간다"  "$(ls "$OUT3/질문중심")" "caption.txt"
tf  "모션 칸이 mp4 로"  "$(ls "$OUT3/질문중심")" "slide-3.mp4"
# 🔴 영상이 올라간 자리의 정지본은 남으면 안 된다 — 손으로 다시 올릴 때 둘 다 집는다
tn  "같은 자리 png 는 없다" "$(ls "$OUT3/질문중심")" "slide-3.png"
tf  "나머지 png 는 그대로" "$(ls "$OUT3/질문중심")" "slide-0.png"
# 갈아끼우면 옛 판이 남으면 안 된다
printf 'PNG-OLD' > "$OUT3/질문중심/slide-9.png"
LT_VIDEO_ARCHIVE="$OUT3" ./scripts/archive-reel.sh "$CN" >/dev/null 2>&1
tn  "다시 보관하면 옛 파일이 사라진다" "$(ls "$OUT3/질문중심")" "slide-9.png"

echo "▶ 보관함이 없으면 — 조용히 넘어가지 않는다"
RES="$(LT_VIDEO_ARCHIVE="$TMP/없는폴더" ./scripts/archive-reel.sh "$EP" 2>&1)"; RC=$?
teq "종료 코드 2 (건너뜀)" "$RC" "2"
tf "왜 건너뛰었는지 말한다" "$RES" "보관 폴더가 없습니다"

# 🔴 원격(폰·웹)에는 데스크탑 보관함이 아예 없다 (2026-09-16 · 사장님 지적으로 드러났다).
#    그때 조용히 건너뛰면 **버퍼엔 올라갔는데 보관은 안 된 편**이 생긴다. 실제로 생겼다.
#    이제 기본 경로가 없고 R2 가 있으면 R2 `marketing영상/` 으로 간다.
#    🔴 여기서 **망을 타면 안 된다** — `LT_IGNORE_ENV_FILE=1` 로 실 `.env` 를 막고 판단만 잰다.
echo "▶ 데스크탑 보관함이 없는 기계에서 — 어디로 갈지 고른다"
RES="$(env -u LT_VIDEO_ARCHIVE -u R2_BUCKET LT_IGNORE_ENV_FILE=1 HOME="$TMP/없는집" \
       ./scripts/archive-reel.sh "$EP" 2>&1)"; RC=$?
teq "R2 도 없으면 종료 코드 2"   "$RC" "2"
tf  "그래도 이유를 말한다"        "$RES" "보관 폴더가 없습니다"
tf  "R2 로도 못 간다고 말한다"    "$RES" "R2 설정도 없어"
RES="$(env -u LT_VIDEO_ARCHIVE LT_IGNORE_ENV_FILE=1 R2_BUCKET=시험버킷 HOME="$TMP/없는집" \
       ./scripts/archive-reel.sh "$EP" 2>&1 || true)"
tf  "R2 가 있으면 그쪽으로 간다고 말한다" "$RES" "R2 보관함"
tn  "명시한 자리가 없을 때는 R2 로 안 샌다" \
    "$(LT_VIDEO_ARCHIVE="$TMP/없는폴더" R2_BUCKET=시험버킷 ./scripts/archive-reel.sh "$EP" 2>&1 || true)" \
    "R2 보관함"

# 🔴 반대 방향 — R2 보관함을 이 기계로 «당긴다» (2026-09-16 · 사장님 요청).
#    원격에서 구운 편은 마스터가 R2 에만 남는다. 그대로 두면 데스크탑 보관함이 비어 간다.
#    🔴 망을 안 탄다 — `LT_R2_LIST_FILE` 로 목록을 주고 `file://` 로 받는다.
echo "▶ --pull : R2 보관함 → 이 기계"
PULLSRC="$TMP/r2원본"; mkdir -p "$PULLSRC"
printf 'FAKE-A' > "$PULLSRC/a.mp4"; printf 'FAKE-B' > "$PULLSRC/b.png"
PULLDST="$TMP/당긴보관함"; mkdir -p "$PULLDST"
LIST="$TMP/list.tsv"
{ printf '%s\t%s\n' "marketing영상/미워-9.0초-aaaaaaaa.mp4"        "file://$PULLSRC/a.mp4"
  printf '%s\t%s\n' "marketing영상/미워-9.0초-bbbbbbbb.mp4"        "file://$PULLSRC/a.mp4"
  printf '%s\t%s\n' "marketing영상/질문중심/slide-1-cccccccc.png"  "file://$PULLSRC/b.png"; } > "$LIST"

RES="$(LT_VIDEO_ARCHIVE="$PULLDST" LT_R2_LIST_FILE="$LIST" ./scripts/archive-reel.sh --pull --dry-run 2>&1)"
tf "dry-run 은 받을 것을 이름으로 말한다" "$RES" "미워-9.0초.mp4"
tf "해시를 뗀 이름으로 말한다"            "$RES" "+ 미워-9.0초.mp4"
tn "dry-run 은 실제로 안 받는다"          "$(ls "$PULLDST")" "미워"

RES="$(LT_VIDEO_ARCHIVE="$PULLDST" LT_R2_LIST_FILE="$LIST" ./scripts/archive-reel.sh --pull 2>&1)"
tf "받은 개수를 말한다"        "$RES" "받음 2개"
tf "같은 편의 옛 판본은 건너뛴다" "$RES" "옛 판본 1개"
t  "파일이 실제로 들어갔다"     "$(ls "$PULLDST")" '미워-9\.0초\.mp4'
t  "카드뉴스는 편 폴더째 들어간다" "$(ls "$PULLDST/질문중심" 2>&1)" 'slide-1\.png'
tn "부분 내려받기 찌꺼기가 안 남는다" "$(ls "$PULLDST")" ".part"

RES="$(LT_VIDEO_ARCHIVE="$PULLDST" LT_R2_LIST_FILE="$LIST" ./scripts/archive-reel.sh --pull 2>&1)"
tf "두 번째는 아무것도 안 받는다 (멱등)" "$RES" "받음 0개"
tf "이미 있는 것으로 센다"               "$RES" "이미 있음 2개"

RES="$(LT_VIDEO_ARCHIVE="$TMP/없는보관함" LT_R2_LIST_FILE="$LIST" ./scripts/archive-reel.sh --pull 2>&1)"; RC=$?
teq "보관함이 없으면 종료 코드 2"  "$RC" "2"
tf  "맥에서 돌리라고 말한다"       "$RES" "맥"

echo "▶ 입력이 틀리면 — 만들지 않고 반려한다"
RES="$(LT_VIDEO_ARCHIVE="$OUT" ./scripts/archive-reel.sh "$TMP/없는편" 2>&1)"; RC=$?
teq "없는 폴더 → 1" "$RC" "1"
mkdir -p "$TMP/src/빈편"
RES="$(LT_VIDEO_ARCHIVE="$OUT" ./scripts/archive-reel.sh "$TMP/src/빈편" 2>&1)"; RC=$?
teq "reel.mp4 없음 → 1" "$RC" "1"
tf "무엇이 없는지 말한다" "$RES" "reel.mp4"

echo "▶ 배선 — publish-buffer 가 실제로 부르는가 (안 불리는 스크립트는 없는 스크립트다)"
t "publish-buffer.sh 가 archive-reel.sh 를 실행한다" \
  "$(grep -E '^\s*"\$ROOT/scripts/archive-reel\.sh"' scripts/publish-buffer.sh)" 'archive-reel\.sh'
t  "릴스일 때만 부른다" "$(grep -A1 'KIND" = "reel"' scripts/publish-buffer.sh | tail -20)" 'archive-reel'

# 🔴 **Buffer 에 영상이 들어가는 길은 둘이다** (2026-09-02 · ADR-0167). 새 게시물은
#    `publish-buffer.sh`, **이미 예약된 게시물의 영상 교체**는 `sync-buffer.sh --media`.
#    사용자 지시는 「buffer에 영상을 넣은 후에는 **항상**」인데 기계가 한쪽에만 걸려 있어서,
#    교체하면 보관함이 옛 판을 든 채 조용히 남았다. 두 길 다 여기서 못 박는다.
t "sync-buffer.sh 도 archive-reel.sh 를 실행한다" \
  "$(grep -E '^\s*"\$ROOT/scripts/archive-reel\.sh"' scripts/sync-buffer.sh)" 'archive-reel\.sh'
t "영상이 실제로 바뀐 교체에서만 부른다 (문안만 고친 호출은 보관함을 안 건드린다)" \
  "$(grep -B2 '\$ROOT/scripts/archive-reel\.sh' scripts/sync-buffer.sh)" 'media_same" -eq 0'
t "카드뉴스 캐러셀은 안 부른다 (VideoAsset 일 때만)" \
  "$(grep -B2 '\$ROOT/scripts/archive-reel\.sh' scripts/sync-buffer.sh)" 'VideoAsset'

echo "▶ 로케일 — 파이썬이 부를 때(LC_CTYPE=UTF-8)도 돈다"
# 🔴 2026-09-08 실측: `NAME="$EP_NAME-$DUR초.mp4"` 에서 bash 3.2 가 «초»의 첫
#    바이트(0xEC)를 변수 이름에 삼켜 「DUR<0xEC>: unbound variable」로 죽었다.
#    🔴 **이 시험 파일은 그때도 초록이었다** — 시험 셸의 LC_CTYPE 이 `C` 라
#    0xEC 가 alnum 이 아니어서 멀쩡히 지나갔기 때문이다. 실제 호출자는 파이썬이고,
#    PEP 538 이 자식에게 `LC_CTYPE=UTF-8` 을 물려준다. 그래서 **릴스 4편의
#    보관본이 조용히 옛 판으로 남았다**(부르는 쪽 `||` 가 stderr 로만 경고했다).
#    👉 «돌려는 보되 한 로케일에서만» 재는 시험은 이 버그를 못 잡는다.
OUTL="$TMP/보관로케일"; mkdir -p "$OUTL"
EPL="$(mkep 2026-08-28-로케일편 2)"
RESL="$(LC_ALL= LC_CTYPE=UTF-8 LT_VIDEO_ARCHIVE="$OUTL" ./scripts/archive-reel.sh "$EPL" 2>&1)"; RCL=$?
teq "UTF-8 로케일에서도 종료 코드 0" "$RCL" "0"
t   "unbound variable 로 안 죽는다" "$RESL" '보관함에 복사'
if [ "$(ls "$OUTL" | wc -l | tr -d ' ')" = "1" ]; then
  echo "  ✓ 파일이 실제로 들어갔다 ($(ls "$OUTL"))"
else
  echo "  ✗ 파일이 안 들어갔다 — 받음: '$RESL'"; FAIL=1
fi

echo
if [ "$FAIL" -eq 0 ]; then echo "✅ 전부 통과"; else echo "❌ 실패 있음"; fi
exit "$FAIL"
