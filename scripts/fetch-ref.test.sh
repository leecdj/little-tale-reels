#!/usr/bin/env bash
# fetch-ref.sh 동작 검증
#
# 🔴 네트워크가 필요한 부분은 기본으로 안 돈다. LT_NET=1 을 줘야 실제 취득을 시도한다 —
#    CI 도 없고 인스타가 언제 바뀔지 모르는데 매번 네트워크를 때리면 «테스트가 빨간 게
#    정상»이 되어 아무도 안 본다. 계약 검증(인자·경로·금지 플래그)은 항상 돈다.
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

t()  { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi; }
tn() { if echo "$2" | grep -qE "$3"; then echo "  ✗ $1 — 있으면 안 되는 게 있다"; FAIL=1; else echo "  ✓ $1"; fi; }

SRC="$(cat scripts/fetch-ref.sh)"

echo "── 인자 계약"
OUT="$(./scripts/fetch-ref.sh 2>&1 || true)"
t "인자 없으면 사용법"        "$OUT" '사용법'

OUT="$(./scripts/fetch-ref.sh "https://example.com/nope" 2>&1 || true)"
t "인스타 URL 이 아니면 거절"  "$OUT" '인스타'

echo "── 🔴 상대 출력 경로가 «부른 사람 자리»를 벗어나면 안 된다"
# 2026-08-23 실측: `cd "$(dirname "$0")/.."` 가 있으면 상대 출력이 **레포 루트**에 떨어지고,
# 성공 줄은 상대 경로를 그대로 찍어 어디 갔는지도 알 수 없었다. 구조로 막는다.
t "소스가 cd 로 자리를 옮기지 않는다"  "$(grep -cE '^[[:space:]]*cd ' scripts/fetch-ref.sh)" '^0$'
t "옆 스크립트를 절대경로로 부른다"    "$SRC" 'HERE.*/ref-meta\.py|\$HERE/ref-meta\.py'

echo "── 🔴 로그인 취득 금지 (ADR-0045 §2) — 소스에 흔적조차 없어야 한다"
tn "쿠키 플래그 없음"          "$SRC" '\-\-cookies'
tn "브라우저 쿠키 플래그 없음"  "$SRC" '\-\-cookies-from-browser'
tn "계정 로그인 플래그 없음"    "$SRC" '\-\-username|\-\-password|\-\-netrc'

echo "── 🔴 고정 이름 금지 (CLAUDE.md §5) — 임시 경로가 세션마다 갈려야 한다"
t "임시 경로에 \$\$ 를 쓴다"    "$SRC" '\$\$'
t "trap 으로 치운다"           "$SRC" 'trap'

echo "── 셸 문법"
OUT="$(bash -n scripts/fetch-ref.sh 2>&1 && echo OK)"
t "bash -n 통과"              "$OUT" 'OK'

# ══ 🔴 반쪽 취득 (2026-08-23 실측) ═══════════════════════════════════════════
# @benchmark_bi/RefPost0011 은 20장짜리 캐러셀인데 **10장만** 떨어지고 ✅ 로 끝났다.
# 인스타가 썸네일을 `.jpg` 10 · `.heic` 10 으로 섞어 주는데 이동이 `-name '*.jpg'`
# 하나였고, `find` 는 0건이어도 성공이라 `set -e` 에 안 걸렸다. 성공 줄은 파일이 아니라
# meta 의 media_count 를 찍어서 «20개»라고 **말했다** — 받은 것과 말한 것이 어긋났다.
#
# 🔴 소스 grep 만으로는 «통과만 하는 가드»가 된다. 가짜 yt-dlp 를 PATH 앞에 세워
#    가드가 **실제로 우는지** 네트워크 없이 본다. 스텁은 두 모드를 흉내낸다:
#    --dump-single-json → $LT_STUB_JSON 을 뱉고, 아니면 $LT_STUB_FILES 를 cwd 에 쓴다.
echo "── 🔴 반쪽 취득을 잡는다 (스텁 yt-dlp · 네트워크 없음)"
STUB="$TMP/bin"; mkdir -p "$STUB"
cat > "$STUB/yt-dlp" <<'STUBEOF'
#!/usr/bin/env bash
for a in "$@"; do [ "$a" = "--dump-single-json" ] && { cat "$LT_STUB_JSON"; exit 0; }; done
for f in $LT_STUB_FILES; do printf 'x' > "$f"; done
exit 0
STUBEOF
chmod +x "$STUB/yt-dlp"

# 캐러셀 4장이라고 «말하는» 픽스처. 실제로 몇 장을 쓸지는 LT_STUB_FILES 가 정한다.
cat > "$TMP/stub.json" <<'JSONEOF'
{"_type":"playlist","id":"STUB4","webpage_url":"https://www.instagram.com/p/STUB4/",
 "channel":"acc","uploader":"이름","upload_date":"20260801","description":"캡션",
 "like_count":100,"comment_count":10,"playlist_count":4,"entries":[{},{},{},{}]}
JSONEOF

stub_run() { # $1=받을 파일들  $2=출력디렉터리
  ( export PATH="$STUB:$PATH" LT_STUB_JSON="$TMP/stub.json" LT_STUB_FILES="$1"
    ./scripts/fetch-ref.sh "https://www.instagram.com/p/STUB4/" "$2" 2>&1 ) || true
}

D="$TMP/half"; OUT="$(stub_run "01.jpg 02.jpg" "$D")"
t "4장이라는데 2장이면 잡는다"   "$OUT" '반쪽 취득 — 4개라는데 2개만'
t "«받았다»고 조용히 끝내지 않는다" "$OUT" '⚠️'
# 🔴 종료코드까지 본다 — 화면에만 울고 0 으로 끝나면 스킬이 다음 칸으로 넘어간다.
( export PATH="$STUB:$PATH" LT_STUB_JSON="$TMP/stub.json" LT_STUB_FILES="01.jpg 02.jpg"
  ./scripts/fetch-ref.sh "https://www.instagram.com/p/STUB4/" "$TMP/half-rc" >/dev/null 2>&1 )
t "반쪽이면 종료코드가 0 이 아니다" "$?" '^[1-9]'
t "받은 건 남겨 둔다"            "$(ls "$TMP/half-rc"/*.jpg 2>/dev/null | wc -l | tr -d ' ')" '^2$'

D="$TMP/full"; OUT="$(stub_run "01.jpg 02.jpg 03.jpg 04.jpg" "$D")"
t "4장 다 오면 통과"            "$OUT" '✅'
t "4장이 실제로 남았다"         "$(ls "$D"/*.jpg 2>/dev/null | wc -l | tr -d ' ')" '^4$'

# 🔴 회귀의 핵심 — 확장자가 섞여도 한 장도 안 흘린다.
D="$TMP/mixed"; OUT="$(stub_run "01.jpg 02.heic 03.webp 04.png" "$D")"
t "확장자가 섞여도 4장 다 건진다" "$(ls "$D" 2>/dev/null | grep -cv '^meta\.json$' | tr -d ' ')" '^4$'
tn "섞여도 반쪽 경고는 안 뜬다"   "$OUT" '❌|⚠️'

echo "── 썸네일 포맷 통일 (읽을 수 있어야 한다)"
# HEIC 는 그대로 두면 사람도 도구도 못 읽는다. yt-dlp 가 ffmpeg 로 jpg 로 접게 한다 —
# 실측에서 20/20 전부 정상 JPEG 으로 나왔다 (2026-08-23).
t "썸네일을 jpg 로 통일한다"     "$SRC" '\-\-convert-thumbnails[[:space:]]+jpg'

if [ "${LT_NET:-0}" = "1" ]; then
  echo "── 실제 취득 (LT_NET=1)"
  D="$TMP/ref"
  OUT="$(./scripts/fetch-ref.sh "https://www.instagram.com/p/RefPost0006/" "$D" 2>&1 || true)"
  t "meta.json 생성"          "$(ls "$D" 2>/dev/null)"        'meta.json'
  t "캐러셀 이미지 생성"       "$(ls "$D" 2>/dev/null)"        '01\.jpg'
  t "kind=carousel"           "$(cat "$D/meta.json" 2>/dev/null)" '"kind": "carousel"'
  tn "댓글 본문 없음"          "$(cat "$D/meta.json" 2>/dev/null)" '(comment_text|top_comments)'

  # 🔴 회귀 원본 — 이 게시물이 `.jpg` 10 · `.heic` 10 으로 와서 반쪽이 났다 (2026-08-23).
  #    기존 LT_NET 픽스처(RefPost0006)는 전부 jpg 라서 이걸 못 잡았다.
  echo "── 🔴 확장자가 섞인 실제 캐러셀 (회귀 원본)"
  DM="$TMP/mixed-net"
  OUT="$(./scripts/fetch-ref.sh "https://www.instagram.com/p/RefPost0011/" "$DM" 2>&1 || true)"
  t "20장이 다 떨어졌다"       "$(ls "$DM"/*.jpg 2>/dev/null | wc -l | tr -d ' ')" '^20$'
  t "heic 가 남아 있지 않다"    "$(ls "$DM" 2>/dev/null | grep -c '\.heic$' | tr -d ' ')" '^0$'
  tn "반쪽 경고 없음"          "$OUT" '❌|⚠️'

  echo "── 🔴 영상 파일 이름이 고정 이름(source)이 아니라 shortcode 다 (I2 · CLAUDE.md §4)"
  DV="$TMP/ref-video"
  OUTV="$(./scripts/fetch-ref.sh "https://www.instagram.com/reel/RefPost0022/" "$DV" 2>&1 || true)"
  t "shortcode.mp4 로 저장된다"   "$(ls "$DV" 2>/dev/null)"   '^RefPost0022\.mp4$'
  tn "고정 이름 source.mp4 는 없다" "$(ls "$DV" 2>/dev/null)" '^source\.mp4$'

  echo "── 🔴 상대 경로로 불러도 부른 자리에 떨어지나 (실제 취득)"
  SCRIPT="$PWD/scripts/fetch-ref.sh"
  ( cd "$TMP" && "$SCRIPT" "https://www.instagram.com/p/RefPost0006/" "여기로" >/dev/null 2>&1 || true )
  t "부른 자리에 생겼다"       "$(ls "$TMP/여기로/meta.json" 2>/dev/null || echo NONE)" 'meta\.json'
  t "레포 루트엔 안 생겼다"    "$(ls -d "여기로" 2>/dev/null || echo NONE)" '^NONE$'
else
  echo "── 실제 취득: 건너뜀 (LT_NET=1 로 켜라)"
fi

echo
[ $FAIL -eq 0 ] && echo "✅ fetch-ref.sh 전부 통과" || echo "❌ 실패 있음"
exit $FAIL
