#!/usr/bin/env bash
# extract-manuscript.py 동작 검증 (이 저장소엔 테스트 프레임워크가 없다 — 실행 기반 검증)
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

t() { # t <설명> <실제> <기대패턴>
  if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi
}

tn() { # tn <설명> <실제> <없어야 할 패턴>
  if echo "$2" | grep -qE "$3"; then echo "  ✗ $1 — 있으면 안 되는데 있다"; FAIL=1
  else echo "  ✓ $1"; fi
}
nt() { # nt <설명> <실제> <없어야 할 패턴>
  if echo "$2" | grep -qE "$3"; then echo "  ✗ $1 — '$3' 가 남아 있어요: '$2'"; FAIL=1; else echo "  ✓ $1"; fi
}

mk() { # mk <이름> — $TMP/<이름> 에 초안을 만든다
  local d="$TMP/$1"; mkdir -p "$d"
  cat > "$d/slides.json" <<'JSON'
[
 {"type":"hook","img":"/a.png","kicker":"4~8세 부모님께","headline":"“정말이야?”를 듣고\n말문이 막히셨죠","punch":"이 말이 전부가 아니에요","sub":"저도 그날은 더 안 물었어요."},
 {"type":"note","bg":"note","kicker":"그런데","title":"사실은\n다른 뜻이에요","text":"==속이려는 게 아니에요.==\n아직 [[모르는]] 거거든요.","proof":"네 살은 사실과 상상을 **같은 서랍**에 넣어요."},
 {"type":"list","bg":"sky","title":"세 마디","items":["“그래서?”","“누가 나와?”"]},
 {"type":"script","bg":"note","title":"이렇게 해보세요","lines":[{"who":"kid","name":"아이","text":"엄마, 있잖아."},{"who":"parent","name":"엄마","text":"응, 그래서?"}]},
 {"type":"stat","bg":"sky","big":"100{{번째}}","label":"흔한 일이에요","caption":"지나가는 시기예요."},
 {"type":"cta","img":"/b.png","title":"막막했다면","follow":"팔로우하고 받기","soft":"아이가 직접 만드는 동화책, 곧 나와요."}
]
JSON
  echo "$d"
}

echo "── 추출"
d="$(mk ok)"
out=$(python3 scripts/extract-manuscript.py "$d" 2>&1); code=$?
t "종료 코드 0" "$code" "^0$"
t "manuscript.txt 가 생긴다" "$([ -f "$d/manuscript.txt" ] && echo yes)" "yes"
m="$(cat "$d/manuscript.txt")"

echo "── 벗겨졌는가"
nt "형광 표기가 없다"   "$m" '=='
nt "코랄 표기가 없다"   "$m" '\[\['
nt "파랑 표기가 없다"   "$m" '\*\*'
nt "단위 표기가 없다"   "$m" '\{\{'
t  "형광 안의 글자는 남는다" "$m" '속이려는 게 아니에요'
t  "코랄 안의 글자는 남는다" "$m" '모르는'
t  "단위 안의 글자는 남는다" "$m" '100번째'

echo "── F4 짝이 안 맞는 표기(홀수)도 새지 않는다"
d5="$(mk oddmark)"
python3 - "$d5" <<'PY'
import json, sys
p = sys.argv[1] + "/slides.json"
s = json.load(open(p, encoding="utf-8"))
s[1]["text"] = "==그러니까==가 아니라==\n짝이 안 맞아도 괜찮아요."
json.dump(s, open(p, "w", encoding="utf-8"), ensure_ascii=False)
PY
python3 scripts/extract-manuscript.py "$d5" >/dev/null 2>&1
m5="$(cat "$d5/manuscript.txt")"
nt "홀수 형광 표기가 안 샌다" "$m5" '=='
t  "짝 안 맞는 표기의 글자는 남는다" "$m5" '그러니까가 아니라'

echo "── 규칙"
nt "CTA 텍스트가 없다"        "$m" '팔로우하고 받기|동화책, 곧 나와요'
nt "훅 배지(kicker)가 없다"   "$m" '4~8세 부모님께'
nt "렌더 안 되는 punch·sub 가 없다" "$m" '이 말이 전부가 아니에요|더 안 물었어요'
t  "장 안의 줄바꿈은 공백이 된다" "$m" '“정말이야\?”를 듣고 말문이 막히셨죠'
t  "대사는 이름과 함께 남는다"   "$m" '엄마: 응, 그래서\?'
t  "장 사이는 빈 줄"           "$(python3 -c "
import sys
m = open(sys.argv[1], encoding='utf-8').read()
print('paras', len([p for p in m.split(chr(10)*2) if p.strip()]))
" "$d/manuscript.txt")" 'paras 5'

echo "── 골든 출력 (구조 누수·순서·필드 누락을 한 번에 잡는다)"
# 🔴 mk()의 픽스처 JSON을 FIELDS·clean() 규칙대로 손으로 따라가 적은 기대값이다.
# 지금 나오는 출력을 그대로 복사해 넣지 않았다 — 그러면 현재 동작을 박제할 뿐
# 규칙이 맞는지는 검증이 안 된다.
cat > "$TMP/expected.txt" <<'GOLDEN'
“정말이야?”를 듣고 말문이 막히셨죠

그런데
사실은 다른 뜻이에요
속이려는 게 아니에요. 아직 모르는 거거든요.
네 살은 사실과 상상을 같은 서랍에 넣어요.

세 마디
“그래서?”
“누가 나와?”

이렇게 해보세요
아이: 엄마, 있잖아.
엄마: 응, 그래서?

100번째
흔한 일이에요
지나가는 시기예요.
GOLDEN
out=$(diff -u "$TMP/expected.txt" "$d/manuscript.txt" 2>&1)
t "픽스처 산문이 기대와 정확히 일치" "$([ -z "$out" ] && echo same || echo "$out")" "^same$"

echo "── 모르는 타입"
d2="$(mk unknown)"
python3 - "$d2" <<'PY'
import json, sys
p = sys.argv[1] + "/slides.json"
s = json.load(open(p, encoding="utf-8"))
s.insert(2, {"type": "carousel", "title": "새 타입"})
json.dump(s, open(p, "w", encoding="utf-8"), ensure_ascii=False)
PY
out=$(python3 scripts/extract-manuscript.py "$d2" 2>&1); code=$?
t "모르는 타입은 종료 코드 2" "$code" "^2$"
t "어느 장의 어떤 타입인지 알려준다" "$out" "3장.*carousel"
t "실패하면 파일을 안 남긴다" "$([ -f "$d2/manuscript.txt" ] && echo yes || echo no)" "^no$"

echo "── 아는 타입인데 내용이 텅 빈 장 (F1: 조용한 문단 누락 방지)"
# note 는 FIELDS 에 뽑을 필드가 4개 있는 타입이다. 그 4개를 전부 빈 문자열로 만들면
# "타입은 아는데 원고가 없는" 구멍이 생긴다 — 모르는 타입과 같은 급으로 죽어야 한다.
d3="$(mk emptynote)"
python3 - "$d3" <<'PY'
import json, sys
p = sys.argv[1] + "/slides.json"
s = json.load(open(p, encoding="utf-8"))
s[1] = {"type": "note", "bg": "note", "kicker": "", "title": "", "text": "", "proof": ""}
json.dump(s, open(p, "w", encoding="utf-8"), ensure_ascii=False)
PY
out=$(python3 scripts/extract-manuscript.py "$d3" 2>&1); code=$?
t "빈 note 장도 종료 코드 2" "$code" "^2$"
t "어느 장의 어떤 타입인지 알려준다(빈 장)" "$out" "2장.*note"
t "빈 장 실패도 파일을 안 남긴다" "$([ -f "$d3/manuscript.txt" ] && echo yes || echo no)" "^no$"

echo "── cta 는 필드가 원래 없어서 여전히 조용히 빠진다 (의도된 제외, 골든 단언이 위에서 이미 증명)"
d4="$(mk ctaonly)"
python3 - "$d4" <<'PY'
import json, sys
p = sys.argv[1] + "/slides.json"
s = [{"type": "hook", "headline": "아무 장면"},
     {"type": "cta", "title": "막막했다면", "follow": "팔로우하고 받기"}]
json.dump(s, open(p, "w", encoding="utf-8"), ensure_ascii=False)
PY
python3 scripts/extract-manuscript.py "$d4" >/dev/null 2>&1; code=$?
t "cta 만 있는 편은 안 죽는다(빈 목록 ≠ 빈 장)" "$code" "^0$"

echo "── 폴더가 없을 때"
out=$(python3 scripts/extract-manuscript.py "$TMP/없음" 2>&1); code=$?
t "없는 폴더는 종료 코드 1" "$code" "^1$"
echo "── 브리프 인용 판 (맨 dict 필드)"
BD="$TMP/brief"; mkdir -p "$BD"
cat > "$BD/slides.json" <<'J'
[{"type":"paper","no":"01","title":"제목","lead":["본문"],
  "quote":{"en":"english original","ko":"우리말 인용","src":"출처 · 34쪽"},
  "limit":"한계"}]
J
OUT="$(python3 scripts/extract-manuscript.py "$BD" >/dev/null 2>&1 && cat "$BD/manuscript.txt")"
t "인용의 우리말 줄이 산문에 든다" "$OUT" "우리말 인용"
t "출처 줄도 든다"                 "$OUT" "출처 · 34쪽"
tn "원문(en)은 안 든다 — 같은 주장을 두 번 세지 않는다" "$OUT" "english original"
t "한계 문장이 든다"               "$OUT" "한계"
cat > "$BD/slides.json" <<'J'
[{"type":"paper","no":"01","title":"제목","lead":["본문"],"quote":{"zz":"모르는 모양"}}]
J
OUT="$(python3 scripts/extract-manuscript.py "$BD" 2>&1)"
t "모르는 dict 는 조용히 넘어가지 않는다" "$OUT" "모르는 dict 필드"


echo "── __물결__ 밑줄 (2026-09-04)"
# 템플릿 fmt() 는 2026-09-03 부터 __물결__ 을 굵게 그리는데 추출기가 몰라서, 심판이
# 읽는 산문에 표기가 그대로 실렸다. 안 죽고 조용히 틀린 자리라 여기서 못박는다.
d="$TMP/물결"; mkdir -p "$d"
cat > "$d/slides.json" <<'JSON'
[{"type":"bridge","kicker":"그래서","title":"이유가 있어요",
  "lead":"적힌 건 __나이를 안 타는 태도__예요.\n짝이 안 맞는 __것도 지운다."}]
JSON
python3 scripts/extract-manuscript.py "$d" >/dev/null 2>&1
out="$(cat "$d/manuscript.txt")"
t  "밑줄 안의 글자는 남는다"      "$out" "나이를 안 타는 태도"
nt "물결 표기는 산문에 안 실린다" "$out" "__"

echo "── 브리프 beats 행 {label, old, new} (2026-09-04)"
# 🔴 같은 `beats` 타입인데 행 모양이 둘이다 — 밀리 지면은 {ic,tx}, 브리프는
#    {label,old,new}. 브리프 행이 통째로 산문에서 빠져 심판이 표를 못 본 채 판정했다.
d="$TMP/표"; mkdir -p "$d"
cat > "$d/slides.json" <<'JSON'
[{"type":"beats","kicker":"두 표","title":"달라요",
  "colL":"지금 필요한 역량","colR":"앞으로 오르는 폭",
  "rows":[{"label":"분석적 사고","old":"1위 · 69%","new":"55"},
          {"label":"호기심","old":"5위 안에 없어요","new":"61"}],
  "foot":"※ 재는 단위가 서로 달라요."}]
JSON
python3 scripts/extract-manuscript.py "$d" >/dev/null 2>&1
out="$(cat "$d/manuscript.txt")"
t  "행 이름이 든다"                "$out" "분석적 사고"
t  "왼쪽 값이 칸 이름을 달고 든다" "$out" "지금 필요한 역량: 1위 · 69%"
t  "오른쪽 값도 칸 이름을 단다"    "$out" "앞으로 오르는 폭: 61"
# 🔴 두 칸은 재는 단위가 다르다(순위 대 순증). 화살표로 이으면 «이게 저렇게 됐다»로
#    읽혀 원장에 없는 변화를 지어낸다 — 사용자가 34→68시간에서 잡았던 바로 그 사고다.
nt "두 칸을 화살표로 잇지 않는다" "$out" "→"

echo "── 모르는 행 모양이면 소리를 낸다"
# 「맨 dict」 갈래에는 2026-09-03 부터 있던 규율인데 「dict 의 목록」 갈래에만 없었다.
d="$TMP/모르는행"; mkdir -p "$d"
cat > "$d/slides.json" <<'JSON'
[{"type":"beats","kicker":"ㄱ","title":"ㄴ","rows":[{"우리가":"모르는","행":"모양"}]}]
JSON
out=$(python3 scripts/extract-manuscript.py "$d" 2>&1); code=$?
t  "종료 코드 2"                  "$code" "^2$"
t  "어떤 키였는지 알려준다"       "$out"  "모르는 행 모양"
tn "실패했으면 파일을 안 남긴다"  "$([ -f "$d/manuscript.txt" ] && echo yes)" "yes"

echo "── 오늘 장의 «뺄 것»(skip)은 라벨을 달고 실린다 (2026-09-04)"
# 🔴 화면은 「안 해도 돼요」 알약을 앞에 다는데 산문이 값만 실으면
#    「정답을 바로 알려주기」가 **할 일 셋째**로 읽힌다 — 심판 ③(안도 착지)이
#    「마지막이 뺄 것이다」를 판정하는 자리라, 라벨이 빠지면 뜻이 뒤집힌다.
d="$TMP/뺄것"; mkdir -p "$d"
cat > "$d/slides.json" <<'JSON'
[{"type":"today","kicker":"오늘 저녁","title":"한 번만 되물어요",
  "line":"“그러게, 왜 그럴까?”",
  "how":["답을 알아도 아이 생각부터 물어보기"],
  "skip":"정답을 바로 알려주기"}]
JSON
python3 scripts/extract-manuscript.py "$d" >/dev/null 2>&1
out="$(cat "$d/manuscript.txt")"
t "할 일은 그대로 든다"        "$out" "답을 알아도 아이 생각부터 물어보기"
t "뺄 것은 라벨을 달고 든다"   "$out" "안 해도 돼요: 정답을 바로 알려주기"
nt "라벨 없이 실리지 않는다"   "$out" "^정답을 바로 알려주기$"

echo "── 재고 전수"
# 🔴 컨트롤러 룰링: output/drafts/ 는 실제 저장소라 여기서 manuscript.txt 를 직접 만들면
# 레포가 더러워진다(커밋 후 git status 가 0이어야 함). 각 편의 slides.json 만
# $TMP/전수/{편이름}/ 으로 복사해 거기서 추출한다 — 원본에는 쓰지 않는다.
n=0
fails=0
for dd in output/drafts/*/; do
  [ -f "$dd/slides.json" ] || continue
  name="$(basename "$dd")"
  cp_d="$TMP/전수/$name"
  mkdir -p "$cp_d"
  cp "$dd/slides.json" "$cp_d/slides.json"
  python3 scripts/extract-manuscript.py "$cp_d" >/dev/null 2>&1 || { echo "  ✗ $name 추출 실패"; FAIL=1; fails=$((fails+1)); }
  n=$((n+1))
done
# 🔴 F2: 재고가 0편이면 아무것도 검사 안 한 건데 그걸 통과로 읽으면 안 된다.
# 🔴 F3: 편이 하나라도 실패했으면 위에 ✗ 줄이 있어도 마지막 ✓ 줄이 그걸 덮어써
#    스크롤백을 훑는 사람이 실패를 놓친다 — 실패가 있으면 ✓ 줄을 아예 안 찍는다.
if [ "$n" -eq 0 ]; then
  echo "  ✗ 재고가 0편이라 아무것도 검사하지 못했다 — output/drafts/ 를 확인하세요"
  FAIL=1
elif [ "$fails" -eq 0 ]; then
  echo "  ✓ 재고 $n 편 추출"
fi

[ "$FAIL" = 0 ] && echo "전부 통과" || echo "실패 있음"
exit "$FAIL"
