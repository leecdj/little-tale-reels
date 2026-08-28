#!/usr/bin/env bash
# plan-clips.py 검증 (실행 기반)
#
# 여기서 못 박는 것 일곱:
#   ① 사다리 경계 — 2.9→3 · 3.0→3 · 3.01→4 · 15.0→15 · 15.01→거부
#   ② 바닥 3초 — Kling 이 2초를 안 받는다
#   ③ 줄 오프셋이 «누적»이다 (꼬리 되감기가 아니다)
#   ④ 연출 상한 6.0 초과는 meta.overLength 없으면 계획을 거부한다
#   ⑤ 연구 컷(rcard)·CTA 는 계획에 안 들어간다 (클립이 없다)
#   ⑥ 낭비 회계가 «구운 초 − 쓴 초» 다
#   ⑦ --check 가 음성이 바뀌면 낡음(3)으로 죽는다
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMP="$(mktemp -d "${TMPDIR:-/tmp}/lt-planclips-$$-XXXXXX")"   # 🔴 고정 이름 금지
trap 'rm -rf "$TMP"' EXIT
t() { if printf '%s' "$2" | grep -qE "$3"; then echo "  ✓ $1"
      else echo "  ✗ $1 — 기대 '/$3/' · 받음:"; printf '%s\n' "$2" | sed 's/^/      /'; FAIL=1; fi; }

M() { python3 -c "
import importlib.util,sys
s=importlib.util.spec_from_file_location('pc','scripts/plan-clips.py')
m=importlib.util.module_from_spec(s); s.loader.exec_module(m)
$1"; }

# ① 사다리
O=$(M "print(m.ladder(2.9), m.ladder(3.0), m.ladder(3.01), m.ladder(15.0))")
t "사다리 경계" "$O" '^3 3 4 15$'
O=$(M "
try: m.ladder(15.01); print('NOERR')
except ValueError as e: print('ERR')")
t "15 초과는 거부" "$O" '^ERR$'

# ② 바닥
O=$(M "print(m.ladder(0.5), m.ladder(2.26))")
t "바닥 3초" "$O" '^3 3$'

# ③ 누적 오프셋
O=$(M "print(m.offsets([2.13, 1.97, 1.4]))")
t "줄 오프셋이 누적이다" "$O" '^\[0\.0, 2\.13, 4\.1\]$'

# 편 픽스처 — 음성 없이 --predict 로 돈다
D="$TMP/2026-08-28-시험편"
mkdir -p "$D/clips"
cat > "$D/storyboard.json" <<'JSON'
{ "meta": { "title": "시험편", "voiced": true, "speaker": "child" },
  "cuts": [
    { "n": 0, "kind": "scene", "sec": 2.37, "vo": ["불 껐는데 저기 뭐가 있어"] },
    { "n": 1, "kind": "scene", "sec": 4.10, "vo": ["무서워서 엄마를 불렀어", "엄마는 아무것도 없대"] },
    { "n": 2, "kind": "scene", "rcard": true, "sec": 7.0, "vo": ["연구 카드는 클립이 없어요"] }
  ] }
JSON

# ⑤ 연구 컷 제외
O=$(python3 scripts/plan-clips.py "$D" --predict --json 2>&1)
t "연구 컷은 계획에 없다" "$O" '"n": 0'
N=$(printf '%s' "$O" | python3 -c "import json,sys; print(len(json.load(sys.stdin)['cuts']))")
t "장면 컷만 2개" "$N" '^2$'

# ⑥ 낭비 회계
O=$(python3 scripts/plan-clips.py "$D" --predict 2>&1)
t "낭비를 초로 찍는다" "$O" '낭비'
t "견적을 크레딧으로 찍는다" "$O" '크레딧|cr'

# ④ 연출 상한
python3 - "$D" <<'PY'
import json,sys
p=sys.argv[1]+"/storyboard.json"; d=json.load(open(p,encoding="utf-8"))
d["cuts"][0]["sec"]=6.5; d["cuts"][0]["vo"]=["아주 긴 대사가 여기에 들어갑니다 정말로 길어요"]
json.dump(d,open(p,"w",encoding="utf-8"),ensure_ascii=False)
PY
O=$(python3 scripts/plan-clips.py "$D" --json 2>&1; echo "rc=$?")
t "6.0초 초과는 계획을 거부한다" "$O" 'rc=1'
t "거부 사유가 연출 상한이다" "$O" '연출 상한|overLength'

python3 - "$D" <<'PY'
import json,sys
p=sys.argv[1]+"/storyboard.json"; d=json.load(open(p,encoding="utf-8"))
d["meta"]["overLength"]="착지에서 한 호흡을 길게 간다 — 사용자 확정"
json.dump(d,open(p,"w",encoding="utf-8"),ensure_ascii=False)
PY
O=$(python3 scripts/plan-clips.py "$D" --json 2>&1; echo "rc=$?")
t "overLength 가 있으면 통과" "$O" 'rc=0'
t "긴 컷은 7초를 굽는다" "$O" '"dur": 7'

# ⑦ 신선도 — 계획을 쓰고 나서 storyboard 를 고치면 --check 가 죽는다
python3 scripts/plan-clips.py "$D" >/dev/null 2>&1
O=$(python3 scripts/plan-clips.py "$D" --check 2>&1; echo "rc=$?")
t "갓 만든 계획은 신선하다" "$O" 'rc=0'
python3 - "$D" <<'PY'
import json,sys
p=sys.argv[1]+"/storyboard.json"; d=json.load(open(p,encoding="utf-8"))
d["cuts"][1]["sec"]=4.9; d["cuts"][1]["voSec"]=[2.9,2.0]
json.dump(d,open(p,"w",encoding="utf-8"),ensure_ascii=False)
PY
O=$(python3 scripts/plan-clips.py "$D" --check 2>&1; echo "rc=$?")
t "대본이 바뀌면 낡음(3)으로 죽는다" "$O" 'rc=3'

[ "$FAIL" = 0 ] && echo "✅ plan-clips 통과" || { echo "❌ 실패"; exit 1; }
