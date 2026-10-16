#!/usr/bin/env bash
# 조종간 페이지 짝 시험 — 브라우저 없이 잡을 수 있는 것만: ① 스크립트가 문법적으로 돈다 ② 데이터 블록(목업의 const DATA)이 없다
# ③ 판 넷이 db 를 구독한다(proposals · episodes · approvals · today/strip) ④ 승인 다섯 kind 가 페이지에 있다(러너 분기와 이름 일치 · P2 Task 5)
set -uo pipefail
cd "$(dirname "$0")/../.."
F=ops/cockpit/index.html; FAIL=0
T="$(mktemp -d "${TMPDIR:-/tmp}/lt-cockpit-test-$$-XXXXXX")"; trap 'rm -rf "$T"' EXIT
t()  { if grep -qF -- "$2" "$F"; then echo "  ✓ $1"; else echo "  ✗ $1 — 없음: '$2'"; FAIL=1; fi; }
tn() { if grep -qF -- "$2" "$F"; then echo "  ✗ $1 — 있으면 안 됨: '$2'"; FAIL=1; else echo "  ✓ $1"; fi; }
python3 - "$F" "$T/page.js" <<'PY'
import re, sys
h = open(sys.argv[1], encoding="utf-8").read()
m = re.search(r"<script>(.*)</script>", h, re.S)
open(sys.argv[2], "w").write(m.group(1) if m else "")
PY
if node --check "$T/page.js" 2>"$T/err"; then echo "  ✓ 스크립트 문법"; else echo "  ✗ 스크립트 문법 — $(head -3 "$T/err")"; FAIL=1; fi
tn "목업 데이터 블록이 없다" "const DATA"
t  "제안함 구독" 'collection("proposals")'
t  "진행판·성과판 구독" 'collection("episodes")'
t  "승인 잠금 구독" 'collection("approvals")'
t  "오늘 띠 구독" 'doc("today/strip")'
t  "캡처 쓰기" 'collection("captures")'
for k in script pictures final redo-cut skip; do t "승인 kind · $k" "'$k'"; done
t  "읽기 전용 판정" 'can("data.write")'
t  "그림·영상은 에셋 경로" "/_blob/"
tn "스테이지에 클립 가짜 단계 없음" "clipping"
t  "리뷰 #5 — 러너 감시 칩이 스스로 째깍인다 (db 가 조용해도)" "setInterval(setChip"
t  "리뷰 #4 — 넘긴 편(held)은 진행판에서 걸러낸다" "e.state!=='held'"
[ "$FAIL" -eq 0 ] && echo "PASS" || { echo "FAIL"; exit 1; }
