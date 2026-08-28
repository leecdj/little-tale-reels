#!/usr/bin/env bash
# _locale.py — 언어의 단일 진실은 storyboard.meta.lang 이다 (설계 §5-3)
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
t() { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi; }
py() { python3 -c "
import sys; sys.path.insert(0, 'scripts')
import _locale_loader as _locale
$1" 2>&1; }

echo "▶ _locale.py"
t "meta 가 비면 ko"          "$(py 'print(_locale.resolve({}))')"                  "^ko$"
t "meta 가 None 이어도 ko"    "$(py 'print(_locale.resolve(None))')"                "^ko$"
t "lang 없는 meta 도 ko"      "$(py 'print(_locale.resolve({"format":"F3"}))')"     "^ko$"
t "meta.lang=en 이면 en"      "$(py 'print(_locale.resolve({"lang":"en"}))')"       "^en$"
t "override 가 meta 를 이긴다" "$(py 'print(_locale.resolve({"lang":"ko"}, "en"))')" "^en$"
t "모르는 언어는 거절"        "$(py 'print(_locale.resolve({"lang":"jp"}))')"       "모르는 언어"
t "모르는 override 도 거절"   "$(py 'print(_locale.resolve({}, "fr"))')"            "모르는 언어"
t "ko 모듈이 실린다"          "$(py 'print(_locale.load("ko").NAME)')"              "^ko$"
t "en 모듈이 실린다"          "$(py 'print(_locale.load("en").NAME)')"              "^en$"
t "대본 하나로 둘 다 준다"     "$(py 'l,m=_locale.for_storyboard({"meta":{"lang":"en"}}); print(l, m.NAME)')" "^en en$"
t "meta 없는 대본도 ko"       "$(py 'l,m=_locale.for_storyboard({"cuts":[]}); print(l, m.NAME)')"            "^ko ko$"

# 🔴 이 레포의 대표 사고를 막는 검사다 — 한쪽 표에만 이름이 있으면 검사기가
#    «실패»가 아니라 **헛돈다** (CLAUDE.md §9 ③).
t "두 로케일의 이름 집합이 같다" "$(py '
ko, en = _locale.load("ko"), _locale.load("en")
k = {n for n in dir(ko) if n.isupper()}
e = {n for n in dir(en) if n.isupper()}
print("같음" if k == e else f"다름 ko만={sorted(k-e)} en만={sorted(e-k)}")')" "^같음$"

[ "$FAIL" -eq 0 ] && echo "✅ _locale" || echo "❌ _locale"
exit "$FAIL"
