#!/usr/bin/env bash
# proposal-pack.py 짝 시험 — 편 폴더 → 조종간 제안함 문서 꼴 (네트워크 없음 · check-flow 출력은 문자열로 준다).
#
# 🔴 왜 (2026-10-16 · P2 Task 1): 조종간 제안함은 db 문서를 그대로 그린다. 화자 접기(said·inner·parent)·
#    사건 비율 문장·제목의 마크(==·//) 걷기가 틀리면 사장님이 보는 카드가 틀린다. 그 자리를 못 박는다.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
TMP="$(mktemp "${TMPDIR:-/tmp}/lt-pp-test-$$-XXXXXX.py")"
ROOTT="$(mktemp -d "${TMPDIR:-/tmp}/lt-pp-root-$$-XXXXXX")"
trap 'rm -rf "$TMP" "$ROOTT"' EXIT
PASS=0; FAIL=0
t() { if [ "$2" = "$3" ]; then PASS=$((PASS+1)); else FAIL=$((FAIL+1)); echo "❌ $1: 기대 [$3] 실제 [$2]"; fi; }

cat > "$TMP" <<'PYEOF'
import sys, os, importlib.util, json
spec = importlib.util.spec_from_file_location("pp", os.path.join(sys.argv[1], "proposal-pack.py"))
pp = importlib.util.module_from_spec(spec); spec.loader.exec_module(pp)
d = os.path.join(sys.argv[2], "2026-11-10-시험편"); os.makedirs(d)
json.dump({"meta": {"ep": "EP.40", "title": "a//==b==", "topic": "t", "hypothesis": "h", "test_variable": "hook",
                    "ending": "punch", "place": "밤 거실", "parentLine": "같이//하자"},
           "cuts": [{"vo": ["\"엄마 싫어!\""], "voWho": ["child"], "sec": 2.5},
                    {"vo": ["그게 아니라"], "sec": 1.2},
                    {"vo": ["해 준다니까?"], "voWho": ["parent"]},
                    {"vo": "밀리 한 줄", "who": "밀리"}]},
          open(os.path.join(d, "storyboard.json"), "w", encoding="utf-8"), ensure_ascii=False)
r = pp.pack(d, "── 2026-11-10-시험편  ·  드라마 5줄 · 사건 1 (20%)\n  🔴  4컷 [상태] x")
print("HEAD", r["ep"], r["title"], r["slug"], r["status"], r["tv"], r["ending"], r["parentLine"])
print("WHO", [c["who"] for c in r["cuts"]], r["cuts"][0]["vo"], r["cuts"][1]["sec"], r["cuts"][2]["sec"])
print("FLOW", r["flow"], r["flowLow"])
r2 = pp.pack(d, "── x · 드라마 컷 2개 — **밝힘형이라 흐름 검사 밖이다**")
print("FLOW2", r2["flow"], r2["flowLow"])
r3 = pp.pack(d, None)
print("FLOW3", r3["flow"], r3["flowLow"])
print("KEYS", sorted(k for k in r if k != "cuts"))
# P5 (ADR-0755 D2) — 첫마디 행과 제안을 잇는 칸: 인자 > meta.hook_id > None
r4 = pp.pack(d, None, hook_id="h1"); sb = json.load(open(os.path.join(d, "storyboard.json"), encoding="utf-8")); sb["meta"]["hook_id"] = "h2"
json.dump(sb, open(os.path.join(d, "storyboard.json"), "w", encoding="utf-8"), ensure_ascii=False)
r5 = pp.pack(d, None); r6 = pp.pack(d, None, hook_id="h1")
print("HOOK", r4["hook_id"], r5["hook_id"], r6["hook_id"], r["hook_id"])
PYEOF

OUT="$(python3 "$TMP" "$HERE" "$ROOTT" 2>&1)" || { echo "❌ 실행 실패:"; echo "$OUT"; exit 1; }
g() { printf '%s\n' "$OUT" | grep "^$1 " | cut -d' ' -f2-; }
t "머리 — ep 정수 · 제목 마크 걷음 · 슬러그 · pending" "$(g HEAD)" "40 a b 2026-11-10-시험편 pending hook punch 같이 하자"
t "화자 접기 said·inner·parent·said(밀리) · vo 는 목록 · sec 없으면 None" "$(g WHO)" "['said', 'inner', 'parent', 'said'] ['\"엄마 싫어!\"'] 1.2 None"
t "사건 비율 문장 · 60% 미만은 flowLow" "$(g FLOW)" "사건 1/5줄 (20%) · 목표 60%+ True"
t "밝힘형은 흐름 검사 밖 · flowLow False" "$(g FLOW2)" "밝힘형 · 흐름 검사 밖 False"
t "흐름 모름" "$(g FLOW3)" "흐름 — 확인 필요 False"
t "문서 칸" "$(g KEYS)" "['created_at', 'ending', 'ep', 'flow', 'flowLow', 'hook_id', 'hyp', 'parentLine', 'place', 'slug', 'status', 'title', 'topic', 'tv']"
t "P5 — hook_id: 인자 > meta.hook_id > None" "$(g HOOK)" "h1 h2 h1 None"
echo "PASS $PASS FAIL $FAIL"
[ "$FAIL" -eq 0 ]
