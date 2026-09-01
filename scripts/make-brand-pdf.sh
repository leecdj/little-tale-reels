#!/usr/bin/env bash
# 브랜드 정의서 PDF — `brand/templates/brand-doc.html` 를 브랜드 서체째로 인쇄한다.
#
# 사용법:
#   ./scripts/make-brand-pdf.sh                 # output/brand/리틀테일-브랜드-정의서-<오늘>.pdf
#   ./scripts/make-brand-pdf.sh <출력.pdf>
#
# 🔴 이 PDF 는 **파생본이다.** 브랜드 정의의 권위는 `docs/POSITIONING.md` 이고 결정은
#    ADR-0156·0157·0158 이다. 여기서 만드는 건 «그걸 사람이 들고 다니는 형태»다 —
#    문안이 바뀌면 템플릿을 고치고 이걸 다시 돌린다. 손으로 PDF 를 고치지 않는다.
#
# 🔴 **서체를 파일에서 읽어 base64 로 박는다** (ADR-0089 와 같은 이유). 원격 폰트면
#    헤드리스 크롬이 `document.fonts.ready` 를 안 기다려 **시스템 고딕으로 굳는다** —
#    한 문서 안에서 서체가 오가고, 인쇄는 «성공»이라 아무도 안 죽는다.
#
# 🔴 임시 자리는 `$$` 로 가르고 `trap` 으로 치운다 (CLAUDE.md 커밋 위생 4).
set -uo pipefail
cd "$(cd "$(dirname "$0")/.." && pwd)"

OUT="${1:-output/brand/리틀테일-브랜드-정의서-$(date +%F).pdf}"
TPL="brand/brand-doc.html"
# 🔴 **`brand/templates/` 안에 두지 않는다.** 거기는 «렌더가 읽는 시각 템플릿» 자리이고
#    `check-brand.sh` 가 그 폴더에 한글 「리틀테일」이 있으면 실패시킨다(ADR-0030 —
#    시각 마크는 영문 하나). 이 문서는 마크가 아니라 **이름칸 문안**을 보여준다 —
#    이름칸은 검색 필드라 한글이 맞다(ADR-0157 D3). 경로로 갈리는 게 그 게이트의 설계다.
[ -f "$TPL" ] || { echo "❌ 템플릿이 없다: $TPL"; exit 1; }

# ── 크롬 찾기 ────────────────────────────────────────────────────────────────
# 🔴 경로를 하나만 박지 않는다 — 이 레포는 맥에서도 돌고 컨테이너에서도 돈다.
#    `render-reel-frames.sh` 가 맥 경로 하나만 박아 둬서 다른 데선 그냥 죽는다.
CHROME=""
for c in "${CHROME_BIN:-}" \
         "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" \
         "/Applications/Chromium.app/Contents/MacOS/Chromium" \
         /opt/pw-browsers/chromium-*/chrome-linux/chrome \
         "$(command -v google-chrome 2>/dev/null)" \
         "$(command -v chromium 2>/dev/null)" \
         "$(command -v chromium-browser 2>/dev/null)"; do
  [ -n "$c" ] && [ -x "$c" ] && { CHROME="$c"; break; }
done
[ -n "$CHROME" ] || { echo "❌ 크롬을 못 찾았다 — CHROME_BIN 으로 알려줘라"; exit 1; }

TMP="/tmp/lt-brandpdf-$$"
mkdir -p "$TMP" "$(dirname "$OUT")"
trap 'rm -rf "$TMP"' EXIT

# ── 서체를 박아 한 파일로 만든다 ─────────────────────────────────────────────
python3 - "$TPL" "$TMP/doc.html" <<'PY' || exit 1
import base64, pathlib, sys
root = pathlib.Path.cwd()
def font(name):
    p = root / "brand/fonts" / name
    if not p.exists():
        sys.exit(f"❌ 서체가 없다: {p}")
    return base64.b64encode(p.read_bytes()).decode()
css = "".join(
    f'@font-face{{font-family:"{fam}";font-weight:{w};font-display:block;'
    f'src:url(data:font/woff2;base64,{font(f)}) format("woff2")}}\n'
    for fam, w, f in (("Jua", 400, "Jua-400.woff2"),
                      ("Gowun Dodum", 400, "GowunDodum-400.woff2"),
                      ("Quicksand", 600, "Quicksand-600.woff2")))
html = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
if "/*FONTS*/" not in html:
    sys.exit("❌ 템플릿에 /*FONTS*/ 자리가 없다 — 서체를 못 박는다")
pathlib.Path(sys.argv[2]).write_text(html.replace("/*FONTS*/", css), encoding="utf-8")
PY

# ── 인쇄 ────────────────────────────────────────────────────────────────────
"$CHROME" --headless --disable-gpu --no-sandbox --hide-scrollbars \
  --no-pdf-header-footer --run-all-compositor-stages-before-draw \
  --virtual-time-budget=10000 --user-data-dir="$TMP/profile" \
  --print-to-pdf="$OUT" "file://$TMP/doc.html" >/dev/null 2>&1

# 🔴 크롬은 인쇄 뒤 non-zero 로 끝나기도 한다 — **결과 파일로 판정한다.**
#    그리고 «파일이 생겼다»로는 부족하다. 서체가 안 박히거나 쪽이 안 나뉘어도 파일은 생긴다.
[ -s "$OUT" ] || { echo "❌ 인쇄 실패 — 파일이 안 생겼다"; exit 1; }
python3 - "$OUT" <<'PY' || exit 1
import re, sys, pathlib
b = pathlib.Path(sys.argv[1]).read_bytes()
n = max((int(x) for x in re.findall(rb"/Count\s+(\d+)", b)), default=0)
if n < 2:
    sys.exit(f"❌ 쪽수가 {n} — 인쇄가 조용히 반쯤 됐다")
if b"FontFile" not in b:
    sys.exit("❌ 서체가 안 박혔다 — 시스템 서체로 구워졌을 수 있다")
print(f"   {n}쪽 · 서체 임베드 확인")
PY

echo "✅ $OUT"
echo "   🔴 파생본이다 — 권위는 docs/POSITIONING.md · ADR-0156·0157·0158"
