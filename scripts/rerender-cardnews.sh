#!/usr/bin/env bash
# 카드뉴스 텍스트 왕복의 뒷반 — 시트 되박기 → 검사 → PNG 전장 재렌더 → 픽셀 검사.
#
# 왜 있나 (2026-08-18 · ADR-0018 조항 7):
#   `edit-slides.py --export` 로 글자를 뽑아 사람이 고치고 나면, 그 다음이 매번 손이었다.
#   되박고 · 작업본 만들고 · 서버 띄우고 · 8장 캡처하고 · 검사하는 다섯 단계다.
#   손으로 하면 «작업본 만들 때 두 번 밟은 지뢰»(cardnews-design SKILL.md)를 또 밟는다.
#
#   🔴 **재렌더는 0원이다.** 브라우저 스크린샷이라 클립도 TTS 도 없다. 그래서 몇 번이고 돌린다.
#
# 사용법:
#   ./scripts/rerender-cardnews.sh output/drafts/{슬러그}
#   ./scripts/rerender-cardnews.sh output/drafts/{슬러그} --no-apply   # 시트 없이 현재 JSON 으로만 다시 굽는다
set -uo pipefail
cd "$(dirname "$0")/.."
ROOT="$(pwd)"

FOLDER="${1:-}"
[ -z "$FOLDER" ] && { echo "사용법: $0 output/drafts/{슬러그} [--no-apply]"; exit 2; }
[ -d "$FOLDER" ] || { echo "❌ 폴더 없음: $FOLDER"; exit 2; }
[ -f "$FOLDER/slides.json" ] || { echo "❌ slides.json 없음: $FOLDER"; exit 2; }
APPLY=1; [ "${2:-}" = "--no-apply" ] && APPLY=0

SLUG="$(basename "${FOLDER%/}")"
# 🔴 작업본은 **우리 이름의 칸**에만 짓는다. `brand/_r/{슬러그}` 에는 cardnews-designer 가
#    만든 작업본이 편별로 이미 살아 있고(gitignore 라 커밋에도 안 잡힌다), 같은 이름을 쓰면
#    끝에서 `rm -rf` 할 때 **남의 작업본을 지운다.** 슬러그는 날짜로 시작하므로 `_rerender`
#    와 절대 겹치지 않는다.
WORK_NAME="_rerender"
WORK="$ROOT/brand/_r/$WORK_NAME"
PORT=4599
STARTED_SERVER=0

cleanup() {
  [ "$STARTED_SERVER" = "1" ] && kill "$SERVER_PID" 2>/dev/null
  rm -rf "$WORK"
}
trap cleanup EXIT

# ── 1. 시트 되박기 ────────────────────────────────────────────────
if [ "$APPLY" = "1" ] && [ -f "$FOLDER/texts.edit.txt" ]; then
  echo "① 시트 되박기"
  python3 scripts/edit-slides.py --apply "$FOLDER" || exit 1
elif [ "$APPLY" = "1" ]; then
  echo "① 시트 없음 — 현재 slides.json 으로 굽는다 (뽑으려면 edit-slides.py --export)"
fi

# ── 2. 텍스트 검사 (렌더 전에 건다 — 실패한 글자를 굽는 건 낭비다) ──
echo "② 텍스트 검사"
python3 scripts/check-slides.py "$FOLDER"
TEXT_OK=$?

# ── 3. 작업본 만들기 ──────────────────────────────────────────────
# 🔴 두 지뢰를 코드로 막는다 (cardnews-design SKILL.md):
#    ①치환을 lambda 로 준다 — 문자열로 주면 JSON 의 \n 이 진짜 줄바꿈으로 풀려 스크립트가 깨진다
#    ②tokens.css 를 절대경로로 바꾼다 — 서버 루트가 brand/ 라 상대경로는 404 → 순백 8장
echo "③ 작업본"
mkdir -p "$WORK"
python3 - "$ROOT" "$FOLDER" "$WORK" <<'PY' || exit 1
import json, re, sys
root, folder, work = sys.argv[1], sys.argv[2], sys.argv[3]
tpl = open(f"{root}/brand/templates/cardnews.html", encoding="utf-8").read()
slides = json.load(open(f"{folder}/slides.json", encoding="utf-8"))
body = "const SLIDES = " + json.dumps(slides, ensure_ascii=False, indent=2) + ";"
out, n = re.subn(r"const SLIDES = \[.*?\n\];", lambda m: body, tpl, count=1, flags=re.S)
out, m = re.subn(r'href="\.\./tokens\.css"', 'href="/tokens.css"', out, count=1)
if n != 1: sys.exit("❌ 템플릿에서 SLIDES 배열을 못 찾았다")
if m != 1: sys.exit("❌ 템플릿에서 tokens.css 경로를 못 찾았다")
open(f"{work}/render.html", "w", encoding="utf-8").write(out)
print(f"   {len(slides)}장")
PY

N="$(python3 -c "import json;print(len(json.load(open('$FOLDER/slides.json',encoding='utf-8'))))")"
# 질감 축은 meta.json 이 권위다 — 렌더 파라미터와 어긋나면 check-slides A6 가 잡는다
TX="$(python3 -c "
import json,os
p='$FOLDER/meta.json'
print(','.join(json.load(open(p,encoding='utf-8')).get('texture',[])) if os.path.exists(p) else '')")"

# ── 4. 서버 ───────────────────────────────────────────────────────
if lsof -ti:$PORT >/dev/null 2>&1; then
  echo "④ 서버 재사용 (:$PORT)"
else
  echo "④ 서버 띄움 (:$PORT)"
  (cd "$ROOT/brand" && python3 -m http.server $PORT >/dev/null 2>&1) &
  SERVER_PID=$!
  STARTED_SERVER=1
  sleep 1
fi

# ── 5. 캡처 ───────────────────────────────────────────────────────
CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
[ -x "$CHROME" ] || { echo "❌ Chrome 없음: $CHROME"; exit 1; }
echo "⑤ 캡처 ${N}장 (tx=${TX:-없음})"
for i in $(seq 0 $((N-1))); do
  rm -rf "/tmp/lt-shot-$i"
  # macOS 엔 timeout 이 없다. Chrome 이 캡처 후 안 죽는 경우가 있어 perl alarm 으로 감싼다.
  # --virtual-time-budget: 웹폰트(Jua·Gowun Dodum)를 기다린다. 없으면 시스템 폰트로 폴백돼 브랜드가 깨진다.
  perl -e 'alarm 30; exec @ARGV' "$CHROME" --headless=new --no-sandbox --disable-gpu \
    --no-first-run --no-default-browser-check --disable-extensions --hide-scrollbars \
    --force-device-scale-factor=1 --window-size=1080,1350 --user-data-dir="/tmp/lt-shot-$i" \
    --virtual-time-budget=4000 \
    --screenshot="$FOLDER/slide-$i.png" \
    "http://localhost:$PORT/_r/$WORK_NAME/render.html?only=$i&tx=$TX" >/dev/null 2>&1
  [ -f "$FOLDER/slide-$i.png" ] || { echo "   ❌ slide-$i.png 안 나옴"; }
done

# ── 6. 픽셀 검사 ──────────────────────────────────────────────────
echo "⑥ 픽셀 검사"
python3 scripts/check-render.py "$FOLDER"
PIX_OK=$?

echo
if [ "$TEXT_OK" -eq 0 ] && [ "$PIX_OK" -eq 0 ]; then
  echo "✅ 재렌더 완료 — $FOLDER"
  echo "   👤 PNG 를 눈으로 본다: 글자 잘림·사라짐은 기계가 원리상 못 잡는다"
else
  echo "❌ 검사 실패 — 위 항목을 고치고 다시 돌린다 (렌더는 0원이다)"
  exit 1
fi
