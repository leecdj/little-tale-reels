#!/usr/bin/env bash
# rank-brief.py 검증 (실행 기반)
#
# 🔴 왜 생겼나: 이 판이 틀리면 **이미 쓴 근거로 다음 편을 만든다.** 그래도 아무것도
#    안 터진다 — check-brief 는 «원장에 있나»만 보지 «전에 썼나»는 안 본다.
#    그래서 «안 쓴 것»을 세는 계산과 만료 판정을 여기서 잰다.
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
t()  { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi; }
tn() { if echo "$2" | grep -qE "$3"; then echo "  ✗ $1 — 있으면 안 되는데 있다"; FAIL=1; else echo "  ✓ $1"; fi; }

# 🔴 실물 경로를 안 건드린다 — 이 판은 data/ 와 output/drafts/ 를 통째로 읽는다.
#    그래서 «가짜 레포»를 만들고 거기서 돌린다.
FAKE="$TMP/repo"; mkdir -p "$FAKE/data" "$FAKE/output/drafts" "$FAKE/scripts"
cp scripts/rank-brief.py "$FAKE/scripts/"
cat > "$FAKE/data/facts-index.json" <<'J'
{ "rows": {
  "F-0001": {"tier":"1","verify":"본문","claim":"쓴 것","src":"https://a","checked":"2026-09-01","expires":"—"},
  "F-0002": {"tier":"1","verify":"본문","claim":"안 쓴 것","src":"https://a","checked":"2026-09-01","expires":"—"},
  "F-0003": {"tier":"2","verify":"본문","claim":"곧 만료","src":"https://a","checked":"2026-09-01","expires":"2026-10-01"},
  "F-0004": {"tier":"1","verify":"본문","claim":"이미 만료","src":"https://a","checked":"2025-01-01","expires":"2026-01-01"},
  "F-0005": {"tier":"1","verify":"본문","claim":"여유 있음","src":"https://a","checked":"2026-09-01","expires":"2028-01-01"} } }
J
mkbrief() { # mkbrief <슬러그> <훅> <fact...>
  local slug="$1" hook="$2"; shift 2
  mkdir -p "$FAKE/output/drafts/$slug"
  python3 - "$FAKE/output/drafts/$slug/brief.json" "$hook" "$@" <<'PY'
import json,sys
p,hook,facts = sys.argv[1],sys.argv[2],sys.argv[3:]
json.dump({"slug":"x","track":"brief","byline":"b","facts":facts,
  "slides":[{"t":"cover","hook_type":hook,"fact":facts[0],"title":"t"}]},
  open(p,"w",encoding="utf-8"),ensure_ascii=False)
PY
}
run() { (cd "$FAKE" && python3 scripts/rank-brief.py --today "${1:-2026-09-03}" 2>&1); }

echo "▶ rank-brief.py"

# ── 편이 없을 때 ───────────────────────────────────────────────────────────
OUT="$(run)"
t "만료된 행은 유효에서 뺀다"       "$OUT" "유효 4"
t "안 쓴 것을 센다"                 "$OUT" "안 쓴 것 4"
tn "만료된 행은 후보에 안 올린다"   "$OUT" "F-0004"
t "만료 임박을 알린다"              "$OUT" "F-0003.*2026-10-01"
tn "여유 있는 행은 임박이 아니다"   "$OUT" "F-0005  2028"
t "훅은 셋 다 쓸 수 있다"           "$OUT" "쓸 수 있는 극"

# ── 🔴 쓴 근거는 후보에서 빠진다 ───────────────────────────────────────────
mkbrief 2026-09-06-가 N F-0001
OUT="$(run)"
t "쓴 근거를 뺀다"                  "$OUT" "안 쓴 것 3"
tn "쓴 근거는 후보 목록에 없다"     "$(echo "$OUT" | sed -n '/안 쓴 근거/,/^$/p')" "F-0001"
t "만든 편을 센다"                  "$OUT" "만든 편 1편"

# ── 🔴 훅 3연속 ────────────────────────────────────────────────────────────
mkbrief 2026-09-09-나 N F-0002
OUT="$(run)"
t "같은 극이 둘이면 다음엔 못 쓴다" "$OUT" "N\(뉴스형\)는 못 쓴다"
mkbrief 2026-09-09-나 Q F-0002
OUT="$(run)"
tn "극이 갈리면 안 막는다"          "$OUT" "못 쓴다"

# ── 바닥선 ─────────────────────────────────────────────────────────────────
mkbrief 2026-09-12-다 G F-0003
mkbrief 2026-09-15-라 N F-0005
OUT="$(run)"
t "재고가 바닥나면 근거부터 적재하라고 한다" "$OUT" "근거부터 적재한다"
t "왜 막히는지 말한다"              "$OUT" "1차 출처"

# ── 색인이 없을 때 ─────────────────────────────────────────────────────────
rm "$FAKE/data/facts-index.json"
OUT="$(run)"; t "색인이 없으면 무엇을 돌릴지 알려준다" "$OUT" "index-facts.py"

echo; [ "$FAIL" -eq 0 ] && echo "✅ rank-brief 시험 통과" || echo "❌ 실패 있음"
exit "$FAIL"
