#!/usr/bin/env bash
# 브랜드 정의서 인쇄를 검사한다 (2026-09-01 신설).
#
# 🔴 왜 있나: 인쇄는 **조용히 반쯤 되는** 자리다. 서체가 안 박혀도, 표지가 두 쪽으로 새도,
#   자리 표시자가 지워져도 크롬은 «성공»으로 끝내고 PDF 파일은 멀쩡히 생긴다.
#   이 레포가 이미 겪은 병이다 — 원격 폰트가 늦어 시스템 고딕으로 구워졌는데
#   렌더도 픽셀 게이트도 전부 통과했다(ADR-0089).
# 🔴 크롬이 없으면 **건너뛰지 않고 실패한다.** 「0건 통과」가 이 레포의 대표 사고다.
set -uo pipefail
cd "$(dirname "$0")/.."

TMP="/tmp/make-brand-pdf-test.$$"
mkdir -p "$TMP"
trap 'rm -rf "$TMP"' EXIT

PASS=0; FAIL=0
ok(){ echo "  ✓ $1"; PASS=$((PASS+1)); }
ng(){ echo "  ✗ $1"; FAIL=$((FAIL+1)); }

pages(){ python3 - "$1" <<'PY'
import re, sys, pathlib
b = pathlib.Path(sys.argv[1]).read_bytes()
print(max((int(x) for x in re.findall(rb"/Count\s+(\d+)", b)), default=0))
PY
}

echo "── 템플릿 자체 ──────────────────────────────────────"
TPL="brand/brand-doc.html"
if [ -f "$TPL" ]; then ok "템플릿이 있다"; else ng "템플릿이 없습니다: $TPL"; fi
grep -q '/\*FONTS\*/' "$TPL" \
  && ok "서체를 박을 자리(/*FONTS*/)가 있다" \
  || ng "자리 표시자가 사라졌습니다 — 서체가 안 박히는데 인쇄는 «성공»합니다"
if grep -nE 'https?://[^"]*(fonts\.googleapis|fonts\.gstatic|\.woff)' "$TPL" >/dev/null; then
  ng "원격 폰트 참조가 있습니다 — 헤드리스 크롬은 기다려주지 않습니다 (ADR-0089)"
else
  ok "원격 폰트 참조 0건"
fi
# 🔴 `brand/templates/` 밖에 있어야 한다 — 거기 있으면 check-brand.sh 가 한글 마크로 반려한다
[ -f "brand/templates/brand-doc.html" ] \
  && ng "brand/templates/ 안으로 옮겨졌습니다 — check-brand.sh(ADR-0030)가 반려합니다" \
  || ok "brand/templates/ 밖에 있다 (시각 마크 게이트와 안 부딪힌다)"

echo "── 실제로 굽는다 ────────────────────────────────────"
OUT="$TMP/out.pdf"
if ./scripts/make-brand-pdf.sh "$OUT" >"$TMP/log" 2>&1; then
  ok "인쇄가 0 으로 끝난다"
  n="$(pages "$OUT")"
  [ "${n:-0}" -ge 2 ] && ok "쪽이 나뉜다 (${n}쪽)" || ng "쪽수가 ${n} — 인쇄가 반쯤 됐습니다"
  grep -q "FontFile" <(python3 -c "
import sys,pathlib; sys.stdout.write(pathlib.Path('$OUT').read_bytes().decode('latin-1'))") \
    && ok "서체가 파일에 박혔다" || ng "서체가 안 박혔습니다 — 시스템 서체로 구워졌습니다"
else
  ng "인쇄가 실패했습니다 (크롬이 없으면 CHROME_BIN 으로 알려주세요)"
  sed 's/^/      /' "$TMP/log"
fi

echo "── 표지가 한 쪽에 맞는가 (@page:first) ───────────────"
# 🔴 `@page:first{margin:0}` 이 안 먹으면 297mm 표지가 둘째 쪽으로 샌다 — 빈 쪽이 생기고
#    그래도 인쇄는 «성공»이다. 답을 아는 표본으로 그 규칙 자체를 잰다.
cat > "$TMP/probe.html" <<'EOF'
<!doctype html><meta charset=utf-8><style>
@page{size:A4;margin:17mm 16mm 15mm} @page:first{margin:0}
body{margin:0} .cover{height:297mm;page-break-after:always}
</style><div class=cover>표지</div><div>둘째 쪽</div>
EOF
CH=""
for c in "${CHROME_BIN:-}" "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" \
         /opt/pw-browsers/chromium-*/chrome-linux/chrome \
         "$(command -v google-chrome 2>/dev/null)" "$(command -v chromium 2>/dev/null)"; do
  [ -n "$c" ] && [ -x "$c" ] && { CH="$c"; break; }
done
if [ -z "$CH" ]; then
  ng "크롬을 못 찾아 표지 검사를 못 했습니다 — 건너뛰지 않고 실패로 셉니다"
else
  "$CH" --headless --disable-gpu --no-sandbox --no-pdf-header-footer \
        --user-data-dir="$TMP/p" --print-to-pdf="$TMP/probe.pdf" "$TMP/probe.html" >/dev/null 2>&1
  n="$(pages "$TMP/probe.pdf")"
  [ "${n:-0}" -eq 2 ] \
    && ok "297mm 표지 + 한 줄 = 2쪽 (@page:first 가 먹는다)" \
    || ng "2쪽이어야 하는데 ${n}쪽 — 표지가 새고 빈 쪽이 생깁니다"
fi

echo
echo "합계: ✓ $PASS  ✗ $FAIL"
[ "$FAIL" -eq 0 ]
