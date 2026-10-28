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
# ── P3 Task 6 (설계서 §3-9 D6) — 표·차트 넷·판정 뷰·유지 캡처 칸
teq() { if [ "$2" = "$3" ]; then echo "  ✓ $1"; else echo "  ✗ $1 — 기대 [$3] 실제 [$2]"; FAIL=1; fi; }
t  "Chart.js 4.4.1 cdnjs 고정" "Chart.js/4.4.1/chart.umd.min.js"
t  "계정 문서 구독" 'doc("account/snapshots")'
t  "판정 원장 구독" 'collection("judgments")'
t  "표는 가로 스크롤 컨테이너" 'class="tablewrap"'
t  "overflow-x:auto" "overflow-x:auto"
t  "사전 등록 null 은 「증거 없음」" "증거 없음"
t  "캡처 칸에 유지 15초" "ret15"
t  "차트 라이브러리 실패 문장" "차트 라이브러리를 못 불러왔어요"
# 🔴 바늘은 작은따옴표 — 큰따옴표면 ${esc(fol)} 가 «bad substitution» 으로 비어 grep 이 아무거나 맞춘다(실측 2026-10-28 · 메모리 「빈 grep 패턴」)
t  "팔로우 숫자는 esc 로 (jsonb 에 문자열이 오면 스크립트가 돈다 · wonder-words-ai 리뷰 2026-10-28)" '<b>${esc(fol)}</b>'
t  "프로필 방문 숫자도 esc 로" '<b>${esc(vis)}</b>'
# 순수 함수는 <script id="lt-pure"> 블록에 있고 DOM 을 안 만진다 — node 로 그대로 돌린다
python3 - "$F" "$T/pure.js" <<'PY'
import re, sys
h = open(sys.argv[1], encoding="utf-8").read()
m = re.search(r'<script id="lt-pure">(.*?)</script>', h, re.S)
open(sys.argv[2], "w").write((m.group(1) if m else "") + "\n")
PY
NODE_OUT="$(node -e '
const LT = require(process.argv[1]);
const r = LT.chartReach([{slug:"a",m:{reach:100},ep:1,posted_at:"2026-01-01"},{slug:"b",m:{reach:null},ep:2,posted_at:"2026-01-02"},{slug:"c",m:{reach:300},ep:3,posted_at:"2026-01-03"}]);
console.log("REACH", r.labels.length, r.median5.length);
const rows = LT.tableRows([{slug:"a",m:{follows:3,reach:1000},ep:1},{slug:"b",m:{follows:1,reach:null},ep:2}], {a:{verdict:"이김",evidence:{preregistered:null}}});
console.log("ROWS", rows[0].follow_rate, rows[1].follow_rate, rows[0].follow_ci.length, rows[0].verdict, rows[0].preregistered, rows[1].verdict);
console.log("RET", LT.chartRetention([{slug:"a",tv:"hook",m:{retention:{"2s":80,"5s":55,"15s":30}}},{slug:"b",m:{retention:{"2s":80}}},{slug:"c",m:{}}]).length);
console.log("GATES", LT.chartGates([{m:{reach:100,follows:2}},{m:{reach:null,follows:2}},{m:{reach:100,follows:null}}]).length);
console.log("ACC", LT.chartAccount({ig_api_daily:{"2026-10-01":{follower_count:1,profile_views:5},"2026-10-02":{follower_count:2,profile_views:null}},snapshots:[]}).labels.length, LT.chartAccount({snapshots:[{measured_at:"2026-09-15",followers:47,profile_visits:130}]}).followers[0]);
' "$T/pure.js" 2>&1)"
gn() { printf "%s\n" "$NODE_OUT" | grep "^$1 " | cut -d" " -f2-; }
teq "chartReach — reach null 편은 뺀다 · median5 길이 = 편 수" "$(gn REACH)" "2 2"
teq "tableRows — 팔로우율 소수 2자리 · reach null 이면 null · Wilson CI 둘 · 판정·사전등록(null) 붙음 · 판정 없으면 null" "$(gn ROWS)" "0.3 null 2 이김 null null"
teq "chartRetention — 세 값 다 있는 편만" "$(gn RET)" "1"
teq "chartGates — 둘 다 숫자인 편만" "$(gn GATES)" "1"
teq "chartAccount — API 일별 우선(하나라도 숫자인 날) · 없으면 스냅샷" "$(gn ACC)" "2 47"
[ "$FAIL" -eq 0 ] && echo "PASS" || { echo "FAIL"; exit 1; }
