#!/usr/bin/env bash
# request-apply.py 짝 시험 — 지시함(mkt_requests)의 «그 컷만» 고침을 기계가 지킨다 (ADR-0755 D3 · P5 Task 4 · 스펙 E7·E8). 네트워크 0.
# 🔴 왜: 모델은 「흐름상」 옆 컷을 손댄다 — 스냅샷과 비교해 지시 밖 컷이 바뀌면 되돌리고 failed. 대사가 바뀐 컷에 클립이 있으면 소리가
#    구워져 있어(ADR-0662) 「클립 다시 필요」를 답에 적어야 하고, 그림이 있으면 승인 해시가 깨지니 .approved 를 지운다.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
R="$(mktemp -d "${TMPDIR:-/tmp}/lt-ra-test-$$-XXXXXX")"
trap 'rm -rf "$R"' EXIT
PASS=0; FAIL=0
t() { if [ "$2" = "$3" ]; then PASS=$((PASS+1)); else FAIL=$((FAIL+1)); echo "❌ $1: 기대 [$3] 실제 [$2]"; fi; }
D="$R/output/drafts/2026-11-10-시험편"; mkdir -p "$D/scenes" "$D/clips"
SB="$D/storyboard.json"
reset_sb() { python3 - "$SB" <<'PY'
import json, sys
json.dump({"meta": {"title": "t", "ep": "EP.40", "hook_id": "h1"},
           "cuts": [{"n": 1, "kind": "scene", "vo": ["\"아빠 죽어!\""], "voWho": ["child"], "scene": "거실", "img": "cut1.png"},
                    {"n": 2, "kind": "scene", "vo": ["\"너 지금 뭐라고 했어?\""], "voWho": ["parent"], "scene": "아빠 얼굴", "img": "cut2.png"},
                    {"n": 3, "kind": "scene", "vo": ["진짜 그런 마음 아니야"], "scene": "밀리 얼굴", "img": "cut3.png"}],
           "cta": {"x": 1}}, open(sys.argv[1], "w", encoding="utf-8"), ensure_ascii=False)
PY
}
set_vo() { python3 - "$SB" "$1" "$2" <<'PY'
import json, sys
p, n, vo = sys.argv[1], int(sys.argv[2]), sys.argv[3]
d = json.load(open(p, encoding="utf-8"))
for c in d["cuts"]:
    if c["n"] == n: c["vo"] = [vo]
json.dump(d, open(p, "w", encoding="utf-8"), ensure_ascii=False)
PY
}
set_scene() { python3 - "$SB" "$1" "$2" <<'PY'
import json, sys
p, n, sc = sys.argv[1], int(sys.argv[2]), sys.argv[3]
d = json.load(open(p, encoding="utf-8"))
for c in d["cuts"]:
    if c["n"] == n: c["scene"] = sc
json.dump(d, open(p, "w", encoding="utf-8"), ensure_ascii=False)
PY
}
vo_of() { python3 -c "import json,sys;d=json.load(open(sys.argv[1]));print([c['vo'][0] for c in d['cuts'] if c['n']==int(sys.argv[2])][0])" "$SB" "$1"; }
FB="$R/data/script-feedback/2026-11-10-시험편.jsonl"
reset_sb; : > "$D/scenes/cut2.png"; : > "$D/clips/cut2.mp4"; echo "hash" > "$D/scenes/.approved"
RA="$HERE/request-apply.py"

# ① 스냅샷 → 컷 2 대사만 바꿈 → settle
EC=0; python3 "$RA" "$D" --cut 2 --text "cut2 를 더 놀란 말로" --snapshot "$R/b1.json" >"$R/o.txt" 2>&1 || EC=$?
[ -f "$R/b1.json" ] || { echo "❌ 실행 실패(종료 $EC):"; cat "$R/o.txt"; exit 1; }
t "① 스냅샷 — slug · cut 2 · 컷 셋 · 컷 2 에 png·clip · approved" "$(python3 -c "
import json,sys;b=json.load(open(sys.argv[1]));print(b['slug'],b['cut'],sorted(b['cuts']),b['cuts']['2']['has_png'],b['cuts']['2']['has_clip'],b['cuts']['1']['has_png'],b['approved'])" "$R/b1.json") $EC" "2026-11-10-시험편 2 ['1', '2', '3'] True True False True 0"
set_vo 2 '"뭐? 다시 말해 봐!"'
EC=0; OUT="$(python3 "$RA" "$D" --settle "$R/b1.json" --text "cut2 를 더 놀란 말로" --by cockpit --json 2>&1)" || EC=$?
t "① settle — 컷 2 만 · 승인 떨어짐 · 클립 다시 [2] · 피드백 1줄 · 종료 0" "$(printf '%s' "$OUT" | python3 -c "
import json,sys;r=json.loads(sys.stdin.read().splitlines()[-1]);print(r['changed_cuts'],r['out_of_scope'],r['approval_dropped'],r['clip_redo'],r['feedback_lines'],'클립 다시 필요' in r['reply'],'그림 승인' in r['reply'])") $EC" "[2] [] True [2] 1 True True 0"
t "① .approved 가 사라지고 피드백 원장에 before/after/instruction/by/cut 한 줄" "$([ -f "$D/scenes/.approved" ] && echo yes || echo no) $(wc -l < "$FB" | tr -d ' ') $(python3 -c "
import json,sys;l=json.loads(open(sys.argv[1]).readline());print(l['cut'],l['before'],l['after'],l['instruction'],l['by'],l['slug'],bool(l['at']))" "$FB")" "no 1 2 \"너 지금 뭐라고 했어?\" \"뭐? 다시 말해 봐!\" cut2 를 더 놀란 말로 cockpit 2026-11-10-시험편 True"
# ② 컷 2 지시인데 컷 3 도 바뀜 → 종료 4 · 전부 스냅샷으로 · 피드백 안 늘어남
echo "hash" > "$D/scenes/.approved"
python3 "$RA" "$D" --cut 2 --text "x" --snapshot "$R/b2.json" >/dev/null 2>&1
set_vo 2 '"어?"'; set_vo 3 '진짜 아니야'
EC=0; OUT="$(python3 "$RA" "$D" --settle "$R/b2.json" --text "x" --by cockpit --json 2>&1)" || EC=$?
t "② 지시 밖 컷 3 → 종료 4 · out_of_scope [3] · reply 에 「지시 밖 컷 3」" "$(printf '%s' "$OUT" | python3 -c "
import json,sys;r=json.loads(sys.stdin.read().splitlines()[-1]);print(r['out_of_scope'],'지시 밖 컷 3' in r['reply'],r['approval_dropped'])") $EC" "[3] True False 4"
t "② 컷 2·3 모두 스냅샷으로 돌아옴 · .approved 는 그대로 · 피드백 1줄 그대로" "$(vo_of 2) $(vo_of 3) $([ -f "$D/scenes/.approved" ] && echo yes || echo no) $(wc -l < "$FB" | tr -d ' ')" "\"뭐? 다시 말해 봐!\" 진짜 그런 마음 아니야 yes 1"
# ③ 장면만 바뀜(대사 그대로) → 클립 다시 없음 · 승인은 떨어짐 · 피드백 0줄
python3 "$RA" "$D" --cut 2 --text "cut2 장면을 부엌으로" --snapshot "$R/b3.json" >/dev/null 2>&1
set_scene 2 "부엌 식탁"
EC=0; OUT="$(python3 "$RA" "$D" --settle "$R/b3.json" --text "cut2 장면을 부엌으로" --by cockpit --json 2>&1)" || EC=$?
t "③ 장면만 — changed [2] · clip_redo [] · approval_dropped True · 피드백 0 · reply 에 그림 다시" "$(printf '%s' "$OUT" | python3 -c "
import json,sys;r=json.loads(sys.stdin.read().splitlines()[-1]);print(r['changed_cuts'],r['clip_redo'],r['approval_dropped'],r['feedback_lines'],'그림 다시' in r['reply'])") $EC $(wc -l < "$FB" | tr -d ' ')" "[2] [] True 0 True 0 1"
# ④ --cut all 은 out_of_scope 를 안 본다
python3 "$RA" "$D" --cut all --text "전체 손봐" --snapshot "$R/b4.json" >/dev/null 2>&1
set_vo 1 '"아빠 미워!"'; set_vo 3 '진짜 미운 거 아니야'
EC=0; OUT="$(python3 "$RA" "$D" --settle "$R/b4.json" --text "전체 손봐" --by cockpit --json 2>&1)" || EC=$?
t "④ all — changed [1, 3] · out_of_scope [] · 종료 0 · 피드백 +2" "$(printf '%s' "$OUT" | python3 -c "
import json,sys;r=json.loads(sys.stdin.read().splitlines()[-1]);print(r['changed_cuts'],r['out_of_scope'],r['feedback_lines'])") $EC $(wc -l < "$FB" | tr -d ' ')" "[1, 3] [] 2 0 3"
# ⑤ --revert 는 컷을 스냅샷으로 · meta·cta 는 손대지 않는다 (그 사이 meta 가 바뀌어도)
python3 - "$SB" <<'PY'
import json, sys
d = json.load(open(sys.argv[1], encoding="utf-8")); d["meta"]["note"] = "그대로"; json.dump(d, open(sys.argv[1], "w", encoding="utf-8"), ensure_ascii=False)
PY
EC=0; python3 "$RA" "$D" --revert "$R/b4.json" >/dev/null 2>&1 || EC=$?
t "⑤ revert — 컷 1·3 과 meta 가 스냅샷으로(스냅샷 뒤 넣은 meta.note 는 사라진다 · 리뷰 I1) · cta 는 그대로 · 종료 0" "$(vo_of 1) $(vo_of 3) $(python3 -c "import json,sys;d=json.load(open(sys.argv[1]));print(d['meta'].get('note'),d['cta']['x'])" "$SB") $EC" "\"아빠 죽어!\" 진짜 그런 마음 아니야 None 1 0"
# ⑥ 바뀐 게 없으면 changed [] · reply 「바뀐 것 없음」 · 종료 0 / 스냅샷 파일 없음 → 종료 2 / 폴더 없음 → 종료 1
python3 "$RA" "$D" --cut 2 --text "x" --snapshot "$R/b5.json" >/dev/null 2>&1
EC=0; OUT="$(python3 "$RA" "$D" --settle "$R/b5.json" --text "x" --by cockpit --json 2>&1)" || EC=$?
EC6=0; python3 "$RA" "$D" --settle "$R/nope.json" --text "x" --json >/dev/null 2>&1 || EC6=$?
EC7=0; python3 "$RA" "$R/output/drafts/없는편" --cut 1 --text "x" --snapshot "$R/b6.json" >/dev/null 2>&1 || EC7=$?
t "⑥ 변화 없음 → [] · 「바뀐 것 없음」 · 종료 5(done 이 아니다 · 리뷰 M1) / 스냅샷 없음 2 / 폴더 없음 1" "$(printf '%s' "$OUT" | python3 -c "
import json,sys;r=json.loads(sys.stdin.read().splitlines()[-1]);print(r['changed_cuts'],'바뀐 것 없음' in r['reply'])") $EC $EC6 $EC7" "[] True 5 2 1"
# ⑦ 컷 번호가 없는 옛 꼴(n 없음)은 자리(1부터)로 센다
python3 - "$SB" <<'PY'
import json, sys
d = json.load(open(sys.argv[1], encoding="utf-8"))
for c in d["cuts"]: c.pop("n", None)
json.dump(d, open(sys.argv[1], "w", encoding="utf-8"), ensure_ascii=False)
PY
python3 "$RA" "$D" --cut 3 --text "x" --snapshot "$R/b7.json" >/dev/null 2>&1
python3 - "$SB" <<'PY'
import json, sys
d = json.load(open(sys.argv[1], encoding="utf-8")); d["cuts"][2]["vo"] = ["셋째 줄"]; json.dump(d, open(sys.argv[1], "w", encoding="utf-8"), ensure_ascii=False)
PY
EC=0; OUT="$(python3 "$RA" "$D" --settle "$R/b7.json" --text "x" --by cockpit --json 2>&1)" || EC=$?
t "⑦ n 없는 컷은 자리로 — changed [3] · 종료 0" "$(printf '%s' "$OUT" | python3 -c "
import json,sys;r=json.loads(sys.stdin.read().splitlines()[-1]);print(r['changed_cuts'],r['out_of_scope'])") $EC" "[3] [] 0"
# ⑧ 리뷰 I1 — 컷 2 지시인데 meta(띠·parentLine)도 바뀜 → 종료 4 · meta 가 스냅샷으로 돌아옴 · reply 에 「meta」
reset_sb; python3 "$RA" "$D" --cut 2 --text "x" --snapshot "$R/b8.json" >/dev/null 2>&1
python3 - "$SB" <<'PY'
import json, sys
d = json.load(open(sys.argv[1], encoding="utf-8")); d["meta"]["title"] = "모델이 바꾼 띠"; d["meta"]["parentLine"] = "새 줄"
for c in d["cuts"]:
    if c["n"] == 2: c["vo"] = ['"어?"']
json.dump(d, open(sys.argv[1], "w", encoding="utf-8"), ensure_ascii=False)
PY
EC=0; OUT="$(python3 "$RA" "$D" --settle "$R/b8.json" --text "x" --by cockpit --json 2>&1)" || EC=$?
t "⑧ I1 — 컷 지시가 meta 를 바꾸면 종료 4 · meta_changed · meta 복원 · 컷 2 도 복원" "$(printf '%s' "$OUT" | python3 -c "
import json,sys;r=json.loads(sys.stdin.read().splitlines()[-1]);print(r['meta_changed'],'meta' in r['reply'])") $EC $(python3 -c "import json,sys;d=json.load(open(sys.argv[1]));print(d['meta']['title'],d['meta'].get('parentLine'))" "$SB") $(vo_of 2)" "True True 4 t None \"너 지금 뭐라고 했어?\""
# ⑨ --cut all 이면 meta 변경은 범위 안 — 종료 0 · meta_changed True · reply 에 적힌다 · 스냅샷에 meta 가 있다
python3 "$RA" "$D" --cut all --text "띠 고쳐" --snapshot "$R/b9.json" >/dev/null 2>&1
python3 - "$SB" <<'PY'
import json, sys
d = json.load(open(sys.argv[1], encoding="utf-8")); d["meta"]["title"] = "새 띠"; json.dump(d, open(sys.argv[1], "w", encoding="utf-8"), ensure_ascii=False)
PY
EC=0; OUT="$(python3 "$RA" "$D" --settle "$R/b9.json" --text "띠 고쳐" --by cockpit --json 2>&1)" || EC=$?
t "⑨ all — meta 변경은 범위 안 · 종료 0 · 스냅샷 meta 보존" "$(printf '%s' "$OUT" | python3 -c "
import json,sys;r=json.loads(sys.stdin.read().splitlines()[-1]);print(r['meta_changed'],r['changed_cuts'],'meta' in r['reply'])") $EC $(python3 -c "import json,sys;b=json.load(open(sys.argv[1]));print(b['meta']['title'])" "$R/b9.json")" "True [] True 0 t"
echo "PASS $PASS FAIL $FAIL"
[ "$FAIL" -eq 0 ]
