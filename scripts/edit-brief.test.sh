#!/usr/bin/env bash
# edit-brief.py 왕복 검증 (실행 기반 — 이 저장소엔 테스트 프레임워크가 없다)
#
# 🔴 왜 생겼나: 이 왕복의 제일 나쁜 실패는 «고쳤는데 아무 일도 안 일어나는 것»이다.
#    사람은 고쳤다고 믿고 다음 단계로 간다. 그래서 ⓐ모르는 키를 조용히 무시하지 않고
#    ⓑ지울 수 없는 칸을 지우려 하면 막고 ⓒ원본(brief.json)으로 돌아가는지를 잰다.
#    ⓒ 가 특히 중요하다 — slides.json 으로 되박으면 다음 컴파일이 통째로 덮어쓴다.
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
D="$TMP/2026-09-06-시험"; mkdir -p "$D"

t()  { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi; }
tn() { if echo "$2" | grep -qE "$3"; then echo "  ✗ $1 — 받음: '$2'"; FAIL=1; else echo "  ✓ $1"; fi; }
rc() { if [ "$2" -eq "$3" ]; then echo "  ✓ $1"; else echo "  ✗ $1 — 종료코드 $2 (기대 $3)"; FAIL=1; fi; }

fresh() {
  cat > "$D/brief.json" <<'J'
{ "slug":"2026-09-06-시험","track":"brief","byline":"작가 주은",
  "facts":["F-0001"],
  "slides":[
    {"t":"cover","hook_type":"N","fact":"F-0001","title":"첫 줄\n둘째 줄","badge":"근거 1편"},
    {"t":"alarm","kicker":"지금 흔들리는 것","title":"제목","lead":["첫 문단","둘째 문단"]},
    {"t":"paper","no":"01","fact":"F-0001","title":"근거 제목","lead":["본문"],
     "quote":{"ko":"인용","src":"출처"},
     "fig":{"no":"그림 1","svg":"<svg/>","cap":"도표 설명"},
     "evidence":{"img":"/a.png","cap":"발췌","rights":"공공누리 제1유형"},
     "limit":"한계"},
    {"t":"today","kicker":"오늘","line":"“너는 어떻게 생각해?”","how":["하나","둘"]},
    {"t":"cta","title":"CTA","follow":"팔로우"}]}
J
  python3 scripts/edit-brief.py --export "$D" >/dev/null
}
val() { grep -E "^$1 = " "$D/texts.edit.txt" | head -1 | sed "s/^$1 = //"; }
set_() { python3 - "$D/texts.edit.txt" "$1" "$2" <<'PY'
import sys,io
p,k,v = sys.argv[1],sys.argv[2],sys.argv[3]
ls=open(p,encoding="utf-8").read().split("\n")
out=[f"{k} = {v}" if l.startswith(k+" = ") else l for l in ls]
open(p,"w",encoding="utf-8").write("\n".join(out))
PY
}
field() { python3 -c "
import json,sys; d=json.load(open('$D/brief.json',encoding='utf-8'))
print(eval('d'+sys.argv[1]))" "$1" 2>/dev/null; }
# 🔴 줄바꿈이 든 값은 `grep` 이 줄 단위라 못 잰다 — repr 로 한 줄에 편다
fieldr() { python3 -c "
import json,sys; d=json.load(open('$D/brief.json',encoding='utf-8'))
print(repr(eval('d'+sys.argv[1])))" "$1" 2>/dev/null; }

echo "▶ edit-brief.py"

# ── 뽑기 ───────────────────────────────────────────────────────────────────
fresh
t "화면 글자를 뽑는다"          "$(cat "$D/texts.edit.txt")" "s2.title = 제목"
t "목록은 칸마다 뽑는다"        "$(cat "$D/texts.edit.txt")" "s2.lead.1 = 둘째 문단"
t "중첩(인용)도 뽑는다"         "$(cat "$D/texts.edit.txt")" "s3.quote.ko = 인용"
t "줄바꿈은 토큰으로 접는다"    "$(val s1.title)" "첫 줄 // 둘째 줄"
# 🔴 글자가 아닌 것 · 판단인 것은 안 뽑는다
tn "fact 는 안 뽑는다"          "$(cat "$D/texts.edit.txt")" "fact"
tn "hook_type 은 안 뽑는다"     "$(cat "$D/texts.edit.txt")" "hook_type"
tn "도표 SVG 는 안 뽑는다"      "$(cat "$D/texts.edit.txt")" "svg"
tn "권리 표기는 안 뽑는다"      "$(cat "$D/texts.edit.txt")" "rights"
t  "도표 설명은 뽑는다"         "$(cat "$D/texts.edit.txt")" "s3.fig.cap = 도표 설명"

# ── 안 고치면 조용하다 ─────────────────────────────────────────────────────
t "변경 없으면 그렇게 말한다"   "$(python3 scripts/edit-brief.py --apply "$D")" "변경 없음"

# ── 🔴 되박는 곳이 brief.json 이다 ─────────────────────────────────────────
set_ s2.title "고친 제목"
OUT="$(python3 scripts/edit-brief.py --apply "$D")"; rc "고치면 되박는다" "$?" 0
t  "무엇을 고쳤는지 센다"       "$OUT" "고침 1"
t  "brief.json 에 들어간다"     "$(field "['slides'][1]['title']")" "^고친 제목$"
tn "slides.json 을 만들지 않는다 (컴파일은 build-brief 몫)" "$(ls "$D")" "slides.json"

# ── 줄바꿈 왕복 ────────────────────────────────────────────────────────────
fresh; set_ s1.title "가 // 나 // 다"
python3 scripts/edit-brief.py --apply "$D" >/dev/null
t "줄이 셋으로 풀린다"           "$(field "['slides'][0]['title']" | wc -l | tr -d ' ')" "^3$"
python3 scripts/edit-brief.py --export "$D" >/dev/null
t "다시 뽑으면 같은 토큰으로 접힌다" "$(val s1.title)" "^가 // 나 // 다$"

# ── 🔴 모르는 키를 조용히 무시하지 않는다 ──────────────────────────────────
fresh; echo "s9.없는칸 = 값" >> "$D/texts.edit.txt"
OUT="$(python3 scripts/edit-brief.py --apply "$D")"; rc "모르는 키는 실패" "$?" 1
t "무엇이 모르는 키인지 보여준다" "$OUT" "s9.없는칸"

# ── 지움 ───────────────────────────────────────────────────────────────────
fresh; set_ s2.kicker "(없음)"
OUT="$(python3 scripts/edit-brief.py --apply "$D")"; rc "지울 수 있는 칸은 지워진다" "$?" 0
t "지움을 센다"                 "$OUT" "지움 1"
t "칸이 사라진다"               "$(field "['slides'][1].get('kicker')")" "^None$"

fresh; set_ s2.title "(없음)"
OUT="$(python3 scripts/edit-brief.py --apply "$D")"; rc "제목은 못 지운다" "$?" 1
t "이유를 말한다"               "$OUT" "빈 장이 나간다"

fresh; set_ s2.lead.0 "(없음)"
python3 scripts/edit-brief.py --apply "$D" >/dev/null
t "목록에서 한 칸만 지우면 나머지가 당겨진다" "$(field "['slides'][1]['lead']")" "^\['둘째 문단'\]$"

# ── 키를 지우면 그 칸은 그대로 둔다 ────────────────────────────────────────
fresh; python3 - "$D/texts.edit.txt" <<'PY'
p=__import__("sys").argv[1]
ls=[l for l in open(p,encoding="utf-8").read().split("\n") if not l.startswith("s2.title = ")]
open(p,"w",encoding="utf-8").write("\n".join(ls))
PY
OUT="$(python3 scripts/edit-brief.py --diff "$D")"
t "시트에서 빠진 키를 알린다"   "$OUT" "빠진 키 1개"

# ── 브리프가 아닌 폴더 ─────────────────────────────────────────────────────
mkdir -p "$TMP/밀리"; echo '[]' > "$TMP/밀리/slides.json"
OUT="$(python3 scripts/edit-brief.py --export "$TMP/밀리" 2>&1)"; rc "밀리 지면 폴더는 거부" "$?" 2
t "어느 트랙 전용인지 말한다"   "$OUT" "브리프 트랙 전용"

echo; [ "$FAIL" -eq 0 ] && echo "✅ edit-brief 시험 통과" || echo "❌ 실패 있음"
exit "$FAIL"
