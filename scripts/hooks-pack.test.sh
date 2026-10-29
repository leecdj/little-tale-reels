#!/usr/bin/env bash
# hooks-pack.py 짝 시험 — 첫마디 후보 목록 → mkt_hooks 행 (ADR-0755 D1 · P5 Task 2). 네트워크 0.
# 🔴 왜: 월요일 07:30 에 후보 6행이 «스스로» 서야 한다. 18자 넘는 첫마디·같은 첫마디 둘이 그대로 올라가면 화면이 자른 글과 쌍둥이를 보여 준다.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
R="$(mktemp -d "${TMPDIR:-/tmp}/lt-hp-test-$$-XXXXXX")"
trap 'rm -rf "$R"' EXIT
PASS=0; FAIL=0
t() { if [ "$2" = "$3" ]; then PASS=$((PASS+1)); else FAIL=$((FAIL+1)); echo "❌ $1: 기대 [$3] 실제 [$2]"; fi; }
cat > "$R/cand.json" <<'JSON'
[{"line": "아빠 죽어!", "reason": "화났는데 다른 말을 몰라", "fun": "철렁 → 작고 귀여운 이유", "source": "지식iN: 아이가 죽어라고 해요", "topic": "센 말", "axis": "속마음 번역", "hyp": "센 말일수록 이유가 작다", "material": [{"src": "naver_kin", "quote": "5살이 자꾸 죽어 하고 말해요"}]},
 {"line": "동생 갖다 버려!", "reason": "나도 엄마 무릎에 앉고 싶어", "fun": "미움이 아니라 자리", "topic": "동생", "axis": "속마음 번역", "hyp": "h2"},
 {"line": "엄마 늙었어! 할머니 같아!", "reason": "흰머리가 무서워", "fun": "놀림 → 걱정", "topic": "엄마", "axis": "속마음 번역", "hyp": "h3"},
 {"line": "아빠 죽어!", "reason": "중복 후보", "fun": "x", "topic": "센 말", "axis": "a", "hyp": "h"},
 {"line": "엄마 아빠 이혼해!", "reason": "큰 소리 나면 배가 아파", "fun": "철렁 → 작게 말해 줘", "topic": "부부싸움", "axis": "a", "hyp": "h4"},
 {"line": "왜 맨날 나만 혼내!", "reason": "동생이 먼저 뺏었어", "fun": "억울함", "topic": "형제", "axis": "a", "hyp": "h5"},
 {"line": "엄마 나 봐봐 봐봐 봐봐 봐봐 봐봐!", "reason": "열아홉 자", "fun": "x", "topic": "t", "axis": "a", "hyp": "h"},
 {"line": "엄마, 안아 줘!", "reason": "유치원에서 하루 참았어", "fun": "부탁", "topic": "부탁", "axis": "a", "hyp": "h6"},
 {"line": "엄마처럼 해 줘!", "reason": "엄마가 하면 다 돼", "fun": "흉내", "topic": "부탁", "axis": "a", "hyp": "h7"}]
JSON
EC=0; python3 "$HERE/hooks-pack.py" --week 2026-11-02 --from "$R/cand.json" --out "$R/rows.json" --now "2026-11-02T07:31+09:00" 2>"$R/err.txt" >"$R/out.txt" || EC=$?
[ -f "$R/rows.json" ] || { echo "❌ 실행 실패(종료 $EC):"; cat "$R/err.txt" "$R/out.txt"; exit 1; }
cat > "$R/chk.py" <<'PY'
import json, sys, uuid
rows = json.load(open(sys.argv[1], encoding="utf-8"))
ids = [r["id"] for r in rows]
print("ROWS", len(rows), all(uuid.UUID(i).version == 4 for i in ids), len(set(ids)) == len(ids))
print("META", rows[0]["week"], rows[0]["status"], rows[0]["by"], rows[0]["at"], rows[0]["updated_at"])
print("LINES", [r["line"] for r in rows])
print("DOC", rows[0]["doc"]["topic"], rows[0]["doc"]["axis"], rows[0]["doc"]["hyp"], rows[0]["doc"]["material"][0]["src"], rows[0]["source"], rows[1]["source"], "line" in rows[0]["doc"])
PY
OUT="$(python3 "$R/chk.py" "$R/rows.json" 2>&1)" || { echo "❌ 실행 실패:"; echo "$OUT"; cat "$R/err.txt"; exit 1; }
g() { printf '%s\n' "$OUT" | grep "^$1 " | cut -d' ' -f2-; }
t "행 6 · 전부 uuid4 · id 겹침 없음 · 종료 0" "$(g ROWS) $EC" "6 True True 0"
t "week 그대로 · status pending · by cockpit-propose(기본) · at·updated_at = --now" "$(g META)" "2026-11-02 pending cockpit-propose 2026-11-02T07:31+09:00 2026-11-02T07:31+09:00"
t "순서 보존 · 중복(아빠 죽어!)·19자 는 빠지고 6개에서 자른다(엄마처럼 해 줘! 는 7번째라 빠짐)" "$(g LINES)" "['아빠 죽어!', '동생 갖다 버려!', '엄마 늙었어! 할머니 같아!', '엄마 아빠 이혼해!', '왜 맨날 나만 혼내!', '엄마, 안아 줘!']"
t "doc 에 topic·axis·hyp·material · source 는 열로(없으면 None) · line 은 doc 에 안 겹친다" "$(g DOC)" "센 말 속마음 번역 센 말일수록 이유가 작다 naver_kin 지식iN: 아이가 죽어라고 해요 None False"
t "버린 둘이 stderr 에 — 중복 1 · 18자 넘음 1 · 한도 넘침 1" "$(grep -c '중복' "$R/err.txt") $(grep -c '18자' "$R/err.txt") $(grep -c '한도' "$R/err.txt")" "1 1 1"
python3 "$HERE/hooks-pack.py" --week 2026-11-02 --from "$R/cand.json" --out "$R/rows3.json" --limit 3 --by cockpit-propose >/dev/null 2>&1 || true
echo '[]' > "$R/empty.json"; EC0=0; python3 "$HERE/hooks-pack.py" --week 2026-11-02 --from "$R/empty.json" --out "$R/rows0.json" >"$R/o0.txt" 2>&1 || EC0=$?
t "--limit 3 → 3행 · 후보 0건 → 종료 2 + 「후보 0건」" "$(python3 -c "import json,sys;print(len(json.load(open(sys.argv[1]))))" "$R/rows3.json") $EC0 $(grep -c '후보 0건' "$R/o0.txt")" "3 2 1"
echo "PASS $PASS FAIL $FAIL"
[ "$FAIL" -eq 0 ]
