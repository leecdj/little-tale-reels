#!/usr/bin/env bash
# 🔴 Chrome 을 띄우지 않는다 — 뷰 조립까지만 본다 (렌더 전수는 느리다).
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
t() { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi; }

echo "▶ 영문 뷰 조립"
mk() { python3 - "$TMP/$1.json" "$2" <<'PY'
import json, sys
json.dump({"meta": ({"lang": sys.argv[2]} if sys.argv[2] != "none" else {}), "cuts": [], "cta": {}},
          open(sys.argv[1], "w", encoding="utf-8"), ensure_ascii=False)
PY
}
view() { cp brand/templates/reel-frame.html "$TMP/v.html"
         python3 scripts/_apply_lang.py "$TMP/v.html" "$TMP/$1.json" >/dev/null 2>&1
         cat "$TMP/v.html"; }

mk en en; mk ko ko; mk plain none
t "영문이면 lang=en"        "$(view en    | head -3)" 'lang="en"'
t "영문이면 en css 를 문다"  "$(view en)"              'reel-frame-en\.css'
t "한국어는 lang=ko 그대로"  "$(view ko    | head -3)" 'lang="ko"'
t "한국어엔 en css 가 없다"  "$(view ko    | grep -c 'reel-frame-en')" "^0$"
t "lang 없으면 한국어 취급"  "$(view plain | head -3)" 'lang="ko"'

# 🔴 지문에 새 CSS 가 들어가야 한다 — 안 들어가면 «영문 CSS 를 고쳐도 캐시가 옛 프레임을 준다»
t "CSSH 지문이 en css 를 본다" "$(grep -A1 '^CSSH=' scripts/render-reel-frames.sh)" "reel-frame-en\.css"
# 🔴 공유 파일은 이 태스크가 만지지 않는다 (CLAUDE.md §2)
t "공유 템플릿을 안 만졌다"  "$(git diff --name-only HEAD -- brand/templates/reel-frame.html brand/reel-frame.css | wc -l | tr -d ' ')" "^0$"

t "영문 CSS 가 keep-all 을 푼다" "$(grep -c 'word-break: *normal' brand/reel-frame-en.css)" "^[1-9]"
t "영문 CSS 가 Quicksand 를 쓴다" "$(grep -c 'Quicksand' brand/reel-frame-en.css)"          "^[1-9]"

[ "$FAIL" -eq 0 ] && echo "✅ 영문 뷰" || echo "❌ 영문 뷰"
exit "$FAIL"
