#!/usr/bin/env bash
# 버퍼에 올린 **완성본**을 데스크탑 보관함으로 복사한다 (릴스 · 카드뉴스).
#
# 사용자 지시 (2026-09-01): 「buffer에 영상을 넣은 후에는 항상 그 영상을
#   ~/Desktop/little tale 의 marketing영상 폴더에 넣도록」.
#
# 왜 별도 스크립트인가: `publish-buffer.sh` 안에 두면 **시험이 닿지 않는다** —
# 그 스크립트의 짝 시험은 전부 `--dry-run` 경로를 타고, dry-run 은 createPost 앞에서
# 끝난다. 보관은 그 뒤에 일어나므로 «한 번도 안 돌려본 코드»가 된다.
# 떼어 놓으면 시험이 걸리고, 지난 편을 손으로 보관할 때도 같은 길을 쓴다.
#
# 사용법:
#   ./scripts/archive-reel.sh output/drafts/2026-08-28-안가면안돼
#   LT_VIDEO_ARCHIVE=/tmp/보관 ./scripts/archive-reel.sh <폴더>     # 시험·다른 자리
#
# 이름 규칙은 그 폴더의 실측 관례다 — `<편이름>-<길이>초.mp4` (날짜 접두사는 뗀다).
#   실측: 또읽어줘-33.7초.mp4 · 안가면안돼-38.9초.mp4 · 배터리-18.9초.mp4
#
# 종료 코드: 0 = 복사함 · 1 = 입력 오류(폴더·mp4 없음) · 2 = 보관함이 없어서 건너뜀
# 🔴 부르는 쪽(publish-buffer.sh)은 **실패해도 예약을 되돌리지 않는다.** 큐에는 이미
#    들어갔고 그건 못 무른다 — 그래서 조용히 넘어가지 않고 소리내어 알리기만 한다.
set -euo pipefail

SELF_DIR="$(cd "$(dirname "$0")" && pwd)"
ARCHIVE_DIR="${LT_VIDEO_ARCHIVE:-$HOME/Desktop/little tale/marketing영상}"
R2_PREFIX="marketing영상/"

# ── --pull : R2 보관함 → 이 기계의 보관함 (맥으로 «당기는» 길) ──────────────────
# 🔴 왜 (2026-09-16 · 사장님 요청 「맥으로 당기는 명령 만들어줘」):
#    편을 원격(폰·웹)에서 구우면 마스터가 **R2 에만** 남는다 — 원격 컨테이너는 사장님
#    맥 데스크탑에 쓸 수가 없다. 그대로 두면 데스크탑 보관함이 점점 비어 간다.
#    그래서 반대 방향을 낸다: R2 에 있고 여기 없는 것만 내려받는다.
# 🔴 **읽기 전용이다** — R2 의 것을 지우지 않고, 이미 있는 파일도 덮지 않는다.
#    (보관함은 사람이 손을 대는 폴더다. 덮어쓰면 손질한 판이 조용히 사라진다.)
# 🔴 같은 편의 판본이 여럿이면 **최근 것 하나만** 받는다 (`--list` 가 최근 것부터 준다).
#    이름에 해시가 박혀 키는 다르지만 보관함 이름은 같기 때문이다.
# 시험 이음매: `LT_R2_LIST_FILE=<파일>` 이면 망 대신 그 파일을 목록으로 읽는다.
if [ "${1:-}" = "--pull" ]; then
  shift
  PULL_DRY=0
  [ "${1:-}" = "--dry-run" ] && { PULL_DRY=1; shift; }
  [ $# -eq 0 ] || { echo "❌ --pull 은 인자를 안 받습니다 (--dry-run 만)" >&2; exit 1; }

  if [ ! -d "$ARCHIVE_DIR" ]; then
    echo "❌ 보관함이 없습니다: $ARCHIVE_DIR" >&2
    echo "   이건 **보관함이 있는 기계(맥)** 에서 도는 명령입니다 — 원격 컨테이너엔 데스크탑이 없습니다." >&2
    exit 2
  fi

  LIST="$(mktemp)"; SEEN="$(mktemp)"; trap 'rm -f "$LIST" "$SEEN"' EXIT
  if [ -n "${LT_R2_LIST_FILE:-}" ]; then
    cat "$LT_R2_LIST_FILE" > "$LIST"
  else
    python3 "$SELF_DIR/upload-r2.py" --list "$R2_PREFIX" > "$LIST" || {
      echo "❌ R2 목록을 못 읽었습니다 — .env 의 R2 자격증명을 확인하세요" >&2; exit 1; }
  fi

  GOT=0; HAVE=0; OLD=0
  while IFS="$(printf '\t')" read -r KEY URL; do
    [ -n "$KEY" ] || continue
    REL="${KEY#$R2_PREFIX}"
    # 키의 `-<내용해시8>` 을 떼면 보관함 이름이 된다 (`key_for` 의 역이다)
    NAME="$(printf '%s' "$REL" | sed -E 's/-[0-9a-f]{8}(\.[A-Za-z0-9]+)$/\1/')"
    if grep -qxF "$NAME" "$SEEN" 2>/dev/null; then OLD=$((OLD+1)); continue; fi
    printf '%s\n' "$NAME" >> "$SEEN"
    if [ -e "$ARCHIVE_DIR/$NAME" ]; then HAVE=$((HAVE+1)); continue; fi
    if [ "$PULL_DRY" = 1 ]; then echo "  + $NAME"; GOT=$((GOT+1)); continue; fi
    mkdir -p "$(dirname "$ARCHIVE_DIR/$NAME")"
    if curl -fsSL --max-time 300 -o "$ARCHIVE_DIR/$NAME.part" "$URL"; then
      mv "$ARCHIVE_DIR/$NAME.part" "$ARCHIVE_DIR/$NAME"   # 🔴 다 받은 뒤에 제 이름을 준다
      echo "  ✓ $NAME"; GOT=$((GOT+1))
    else
      rm -f "$ARCHIVE_DIR/$NAME.part"
      echo "  ✗ $NAME — 내려받기 실패: $URL" >&2
    fi
  done < "$LIST"

  [ "$PULL_DRY" = 1 ] && echo "ⓘ dry-run — 받을 것 ${GOT}개 · 이미 있음 ${HAVE}개 · 옛 판본 ${OLD}개" \
                      || echo "✅ 보관함 당기기 끝 — 받음 ${GOT}개 · 이미 있음 ${HAVE}개 · 옛 판본 ${OLD}개"
  echo "   $ARCHIVE_DIR"
  exit 0
fi

DIR="${1:-}"
[ -n "$DIR" ] || { echo "사용법: $0 <편폴더>   ·   $0 --pull [--dry-run]" >&2; exit 1; }
[ -d "$DIR" ] || { echo "❌ 폴더가 없습니다: $DIR" >&2; exit 1; }
# 🔴 카드뉴스도 보관한다 (2026-09-04). 옛 판은 `reel.mp4` 가 없으면 **실패**했고,
#    `publish-buffer.sh` 는 그 실패를 알리기만 하므로 **카드뉴스는 조용히 안 보관됐다.**
#    보관의 뜻은 «릴스를 모은다»가 아니라 «버퍼에 올린 것을 손 닿는 곳에 둔다»다.
KIND=""
if   [ -f "$DIR/reel.mp4" ]; then KIND="reel"
elif ls "$DIR"/slide-*.png >/dev/null 2>&1; then KIND="cardnews"
else echo "❌ 올린 미디어가 없습니다 (reel.mp4 도 slide-*.png 도 없음): $DIR" >&2; exit 1; fi

# 🔴 **원격(폰·웹)에는 그 데스크탑 폴더가 아예 없다** (2026-09-16 실측 · 사장님 지적).
#    왜폰만봐 편을 원격에서 구워 Buffer 에 올렸는데 이 스크립트가 `exit 2` 로 건너뛰었고,
#    그 경고는 **stderr 로만** 갔다 — 즉 보관함에 안 들어간 채 아무도 몰랐다.
#    (2026-09-08 의 「경고를 stderr 로만 뱉었고 읽는 사람이 없었다」가 새 경로로 재발했다.)
#    🔴 원격에서 맥 데스크탑에 쓸 방법은 없다. 그런데 **마스터는 이미 R2 에 있다** —
#    Buffer 가 발행 때 가지러 오는 그 파일이다. 그러니 보관함을 «없음»으로 두지 말고
#    R2 의 `marketing영상/` 칸에 같은 이름으로 한 벌 두고, 주소를 소리내어 말한다.
#    보관의 뜻은 «데스크탑»이 아니라 «버퍼에 올린 것을 손 닿는 곳에 둔다»이므로
#    폰에서 눌러 받을 수 있으면 그 뜻은 지켜진다.
# 🔴 되돌림은 **기본 경로일 때만**이다 — `LT_VIDEO_ARCHIVE` 로 자리를 «명시»했는데 없으면
#    그건 오류지 원격이 아니다(시험도 그 길로 이 스크립트의 건너뜀을 잰다).
REMOTE_ARCHIVE=0
if [ ! -d "$ARCHIVE_DIR" ]; then
  # `LT_IGNORE_ENV_FILE` 는 `publish-buffer.sh` 와 같은 뜻이다 — 시험이 실 `.env` 를 안 타게 한다.
  # 🔴 이게 없으면 짝 시험이 **진짜로 R2 에 올린다.** 시험은 망을 건드리면 안 된다.
  _r2=0; [ -n "${R2_BUCKET:-}" ] && _r2=1
  [ -z "${LT_IGNORE_ENV_FILE:-}" ] && grep -qs '^R2_BUCKET=' "$(dirname "$0")/../.env" && _r2=1
  if [ -z "${LT_VIDEO_ARCHIVE:-}" ] && [ "$_r2" = 1 ]; then
    REMOTE_ARCHIVE=1
    echo "ⓘ 데스크탑 보관함이 이 기계엔 없습니다 — R2 보관함(marketing영상/)으로 갑니다"
  else
    # 🔴 문구의 「보관 폴더가 없습니다」는 짝 시험이 잡는 자리다 — 이유를 덧붙이되 이 말은 남긴다.
    echo "⚠️  보관 폴더가 없습니다 — 건너뜁니다: $ARCHIVE_DIR"
    [ -n "${LT_VIDEO_ARCHIVE:-}" ] || echo "    (R2 설정도 없어 원격 보관함으로도 못 갑니다)"
    exit 2
  fi
fi

SLUG="$(basename "$DIR")"
# 날짜 접두사(2026-08-28-) 를 뗀다 — 보관함은 편 이름으로 찾는 곳이다
EP_NAME="$(printf '%s' "$SLUG" | sed -E 's/^[0-9]{4}-[0-9]{2}-[0-9]{2}-//')"

# 길이는 «잰 값»이다. 못 재면 이름에서 뺀다 — 틀린 수를 파일명에 박는 것보다 없는 게 낫다
if [ "$KIND" = "reel" ]; then
  DUR="$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$DIR/reel.mp4" 2>/dev/null \
         | awk 'NF{printf "%.1f", $1}')"
  if [ -n "$DUR" ]; then
    # 🔴 `${DUR}` 의 중괄호는 장식이 아니다 — bash 3.2 는 `$DUR초` 에서 «초»의 첫
    #    바이트(0xEC)를 변수 이름에 삼켜 `set -u` 아래 「DUR<0xEC>: unbound variable」로
    #    죽는다. 🔴 그런데 **로케일을 탄다**: LC_CTYPE=C 인 셸에서 손으로 치면 멀쩡히
    #    통과하고, **파이썬이 부를 때만** 터진다(PEP 538 이 자식에게 LC_CTYPE=UTF-8 을
    #    물려준다). 2026-09-08 실측 — `sync-buffer.sh --media-only` 로 릴스 4편을
    #    갈아끼웠는데 보관함이 **조용히 옛 판으로 남았다.** 부르는 쪽의 `||` 가 경고를
    #    stderr 로만 뱉었고 그걸 읽는 사람이 없었다(CLAUDE.md §9 그대로다).
    NAME="$EP_NAME-${DUR}초.mp4"
  else
    echo "⚠️  길이를 못 쟀습니다 — 이름에 길이를 안 넣습니다" >&2
    NAME="$EP_NAME.mp4"
  fi
  if [ "$REMOTE_ARCHIVE" = 1 ]; then
    # 이름을 보관함 관례대로 붙여서 올린다 — 키는 `marketing영상/<이름>-<해시>.mp4` 가 된다.
    TMPD="$(mktemp -d)"; trap 'rm -rf "$TMPD"' EXIT
    cp "$DIR/reel.mp4" "$TMPD/$NAME"
    # 🔴 `python3` 그대로 쓴다 — `upload-r2.py` 가 자기 안에서 boto3 있는 인터프리터를 찾는다
    #    (`publish-buffer.sh` 도 같은 길이다). `_resolve-py.sh` 는 PIL·numpy 용이라 여기선 틀린 자다.
    URL="$(python3 "$(dirname "$0")/upload-r2.py" marketing영상 "$TMPD/$NAME" 2>/dev/null | awk -F'\t' 'NF>1{print $2}' | tail -1)"
    [ -n "$URL" ] || { echo "❌ R2 보관함 업로드 실패 — 마스터는 아직 이 컨테이너에만 있습니다"; exit 2; }
    echo "✅ R2 보관함에 복사 · $NAME"
    echo "   $URL"
  else
    cp "$DIR/reel.mp4" "$ARCHIVE_DIR/$NAME"
    echo "✅ 보관함에 복사 · $NAME"
  fi
else
  # 카드뉴스는 파일이 여럿이라 **편 폴더**로 넣는다. 캐러셀 순서가 곧 파일 이름이라
  # 이름을 안 바꾼다 — 손으로 다시 올릴 때 그 순서가 그대로 필요하다.
  # 🔴 갈아끼운 편은 옛 판이 남으면 안 된다 — 먼저 비우고 넣는다.
  # 🔴 원격엔 데스크탑이 없다 — 릴스와 같은 칸(R2 `marketing영상/<편이름>/`)으로 보낸다.
  #    안 그러면 여기서 «없는 폴더에 쓰기»로 죽는다(위에서 exit 2 를 안 했으므로).
  if [ "$REMOTE_ARCHIVE" = 1 ]; then
    FILES=("$DIR"/slide-*.png)
    ls "$DIR"/motion/slide-*.mp4 >/dev/null 2>&1 && FILES+=("$DIR"/motion/slide-*.mp4)
    [ -f "$DIR/caption.txt" ] && FILES+=("$DIR/caption.txt")
    python3 "$(dirname "$0")/upload-r2.py" "marketing영상/$EP_NAME" "${FILES[@]}" >/dev/null 2>&1 \
      || { echo "❌ R2 보관함 업로드 실패 — 마스터는 아직 이 컨테이너에만 있습니다"; exit 2; }
    echo "✅ R2 보관함에 복사 · marketing영상/$EP_NAME/ (${#FILES[@]}개)"
    exit 0
  fi
  OUT="$ARCHIVE_DIR/$EP_NAME"
  rm -rf "$OUT"; mkdir -p "$OUT"
  N=0
  for f in "$DIR"/slide-*.png; do cp "$f" "$OUT/"; N=$((N+1)); done
  # 모션 칸이 있으면 같이 — 그게 실제로 올라간 파일이다
  if ls "$DIR"/motion/slide-*.mp4 >/dev/null 2>&1; then
    for f in "$DIR"/motion/slide-*.mp4; do
      cp "$f" "$OUT/"; N=$((N+1))
      # 같은 자리의 정지본은 지운다 — 올라간 건 영상이다
      rm -f "$OUT/$(basename "$f" .mp4).png"
    done
  fi
  [ -f "$DIR/caption.txt" ] && cp "$DIR/caption.txt" "$OUT/"
  echo "✅ 보관함에 복사 · $EP_NAME/ (${N}개)"
fi
