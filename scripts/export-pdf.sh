#!/usr/bin/env bash
# 카드뉴스 → **텍스트가 살아 있는** PDF (Canva·Figma 등에서 손으로 고치려고)
#
# 왜 PNG 가 아니라 PDF 인가 (2026-09-04 · 사용자 요청):
#   PNG 는 납작해서 남의 도구에서 글자 한 자도 못 고친다. PDF 로 뽑으면 글자가
#   글자로 남아(서체 임베드) Canva 에 올렸을 때 **텍스트 상자로 열린다** —
#   워딩도 자리도 사람이 직접 옮길 수 있다.
#
# 🔴 한 장씩 굽고 합친다. 전장을 한 번에 인쇄하면 Chrome 이 페이지 경계를 잘못
#    잡아 8장이 **10페이지**로 나온다(2026-09-04 실측). `?only=N` 이면 슬라이드가
#    하나뿐이라 페이지가 정확히 하나다. 느리지만(장당 ≈10초) 맞는 값이 나온다.
#
# 🔴 이 PDF 는 **게이트 밖 산출물**이다. 여기서 고친 결과물은 근거 원장 대조도,
#    해요체 검사도, 픽셀 게이트도 한 번도 안 거친다. 수치·기관명을 남의 도구에서
#    고치면 아무도 안 잡는다 — 고친 뒤에는 사람이 원장과 다시 맞춰야 한다.
#
# 사용법:
#   ./scripts/export-pdf.sh output/drafts/{슬러그}
#   ./scripts/export-pdf.sh output/drafts/{슬러그} --out ~/Desktop/편집용.pdf
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

FOLDER=""; OUT=""
while [ $# -gt 0 ]; do
  case "$1" in
    --out) OUT="${2:?--out 뒤에 경로가 필요합니다}"; shift 2 ;;
    --out=*) OUT="${1#--out=}"; shift ;;
    -h|--help) sed -n '2,22p' "$0"; exit 0 ;;
    *) FOLDER="$1"; shift ;;
  esac
done
[ -n "$FOLDER" ] || { echo "❌ 편 폴더가 필요합니다 — 예: output/drafts/2026-09-06-질문중심" >&2; exit 2; }
FOLDER="${FOLDER%/}"
SLIDES="$FOLDER/slides.json"
[ -f "$SLIDES" ] || { echo "❌ slides.json 이 없습니다: $SLIDES" >&2; exit 2; }

command -v pdfunite >/dev/null 2>&1 || {
  echo "❌ pdfunite 가 없습니다 (poppler). 설치: brew install poppler" >&2; exit 2; }
CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
[ -x "$CHROME" ] || { echo "❌ Chrome 없음: $CHROME" >&2; exit 2; }

N="$(python3 -c "import json;print(len(json.load(open('$SLIDES',encoding='utf-8'))))")"
[ "$N" -gt 0 ] || { echo "❌ slides.json 이 비었습니다" >&2; exit 2; }
[ -n "$OUT" ] || OUT="$FOLDER/$(basename "$FOLDER")-편집용.pdf"

# 🔴 고정 이름은 전부 충돌 지점이다 (CLAUDE.md §세션이 여럿이다 4) — $$ 로 가른다
WORK_NAME="_pdf-$$"
WORK="$ROOT/brand/_r/$WORK_NAME"
TMP="$(mktemp -d)"
SERVER_PID=""
cleanup() {
  [ -n "$SERVER_PID" ] && kill "$SERVER_PID" 2>/dev/null || true
  rm -rf "$WORK" "$TMP"
}
trap cleanup EXIT

echo "① 작업본 ($N장)"
mkdir -p "$WORK"
python3 - "$ROOT" "$SLIDES" "$WORK" <<'PY' || exit 1
import json, re, sys
root, slides_p, work = sys.argv[1], sys.argv[2], sys.argv[3]
tpl = open(f"{root}/brand/templates/cardnews.html", encoding="utf-8").read()
slides = json.load(open(slides_p, encoding="utf-8"))
body = "const SLIDES = " + json.dumps(slides, ensure_ascii=False, indent=2) + ";"
out, n = re.subn(r"const SLIDES = \[.*?\n\];", lambda m: body, tpl, count=1, flags=re.S)
if n != 1: sys.exit("❌ 템플릿에서 SLIDES 배열을 못 찾았다")
out, m = re.subn(r'href="\.\./tokens\.css"', 'href="/tokens.css"', out, count=1)
if m != 1: sys.exit("❌ 템플릿에서 tokens.css 경로를 못 찾았다")
# 인쇄 규격 — 810pt x 1012.5pt = 1080 x 1350px (4:5). 그림자·둥근모서리는 종이에
# 필요 없고, 남기면 Canva 에서 카드마다 흰 테두리가 생긴다.
out = out.replace("</head>", """<style>
@page { size: 810pt 1012.5pt; margin: 0; }
@media print {
  html, body { margin:0 !important; padding:0 !important; background:#fff !important; }
  .slide { width:1080px !important; height:1350px !important;
           box-shadow:none !important; border-radius:0 !important;
           margin:0 !important; overflow:hidden !important; }
}
</style></head>""", 1)
open(f"{work}/render.html", "w", encoding="utf-8").write(out)
PY

echo "② 서버"
PORT=$(( 4600 + ($$ % 300) ))
while lsof -ti:$PORT >/dev/null 2>&1; do
  PORT=$(( PORT + 1 ))
  [ "$PORT" -gt 4999 ] && { echo "❌ 4600~4999 가 전부 점유됐습니다" >&2; exit 1; }
done
( cd "$ROOT/brand" && python3 -m http.server "$PORT" >/dev/null 2>&1 ) &
SERVER_PID=$!
serves_me() { curl -sf -m 3 "http://localhost:$PORT/_r/$WORK_NAME/render.html" >/dev/null 2>&1; }
for _ in $(seq 1 12); do serves_me && break; sleep 0.5; done
serves_me || { echo "❌ 서버가 작업본을 못 줍니다 (:$PORT)" >&2; exit 1; }
echo "   :$PORT"

echo "③ 한 장씩 인쇄 (장당 ≈10초)"
PAGES=""
i=0
while [ "$i" -lt "$N" ]; do
  # 🔴 Chrome 151 은 PDF 를 다 쓰고도 안 죽는다 — alarm 으로 끊는다(렌더러와 같은 수법).
  #    그 SIGALRM 을 bash 가 「Alarm clock」으로 떠드니 서브셸에서 삼킨다.
  ( perl -e 'alarm 45; exec @ARGV' "$CHROME" --headless=new --no-sandbox --disable-gpu \
      --no-first-run --no-default-browser-check --hide-scrollbars \
      --user-data-dir="$TMP/prof-$i" --virtual-time-budget=8000 \
      --print-to-pdf="$TMP/pg-$i.pdf" --no-pdf-header-footer \
      "http://localhost:$PORT/_r/$WORK_NAME/render.html?only=$i" >/dev/null 2>&1 ) 2>/dev/null || true
  [ -s "$TMP/pg-$i.pdf" ] || { echo "❌ $((i+1))장 인쇄 실패" >&2; exit 1; }
  # 🔴 «한 장 = 한 페이지»를 여기서 확인한다. 넘치면 합쳤을 때 장수가 조용히 어긋난다.
  p="$(pdfinfo "$TMP/pg-$i.pdf" 2>/dev/null | awk '/^Pages/{print $2}')"
  [ "$p" = "1" ] || { echo "❌ $((i+1))장이 ${p}페이지로 나왔습니다 — 내용이 카드 높이를 넘습니다" >&2; exit 1; }
  PAGES="$PAGES $TMP/pg-$i.pdf"
  printf '   %d/%d\r' "$((i+1))" "$N"
  i=$(( i + 1 ))
done
echo "   $N/$N"

echo "④ 합치기"
# shellcheck disable=SC2086
pdfunite $PAGES "$OUT"
GOT="$(pdfinfo "$OUT" 2>/dev/null | awk '/^Pages/{print $2}')"
[ "$GOT" = "$N" ] || { echo "❌ 합친 결과가 ${GOT}페이지입니다 (${N}장이어야 합니다)" >&2; exit 1; }

# 텍스트가 진짜 살아 있는지 — 이게 이 스크립트의 존재 이유라 여기서 확인한다.
LINES="$(pdftotext "$OUT" - 2>/dev/null | grep -cv '^[[:space:]]*$' || true)"
[ "${LINES:-0}" -ge "$N" ] || {
  echo "❌ PDF 에 살아 있는 텍스트가 ${LINES}줄뿐입니다 — 글자가 그림으로 구워졌습니다" >&2
  exit 1; }

SIZE="$(pdfinfo "$OUT" 2>/dev/null | awk -F': *' '/^Page size/{print $2}')"
echo
echo "✅ $GOT 페이지 · $SIZE · 텍스트 ${LINES}줄 → $OUT"
echo "   Canva: 만들기 → 디자인 업로드 에 이 파일을 넣으면 글자·자리를 직접 고칠 수 있습니다."
echo "   👤 🔴 여기서 고친 것은 근거 대조·어투 검사·픽셀 게이트를 **한 번도 안 거칩니다.**"
echo "      수치·기관명을 고쳤으면 docs/EXTERNAL-FACTS.md 와 사람이 다시 맞춰야 합니다."
