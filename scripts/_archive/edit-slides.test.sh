#!/usr/bin/env bash
# edit-slides.py 동작 검증 — 카드뉴스 텍스트 시트 왕복 (2026-08-18)
#
# 🔴 왜 필요한가: 릴스 쪽(`edit-texts.py`)엔 처음부터 테스트가 있었는데 카드뉴스 쪽은 없었다.
#    이 스크립트가 틀리면 **사용자가 고친 문장이 조용히 사라진다** — 되박기가 한 줄을 빼먹어도
#    PNG 는 정상적으로 나오고 옛 문장이 그대로 게시된다. 그래서 «거부»가 기능의 핵심이다.
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

t() { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi; }

mk() {  # 카드뉴스 초안 하나. 계약은 안 돈다(이 스크립트는 규격을 안 본다)
  local d="$TMP/$1"; mkdir -p "$d"
  cat > "$d/slides.json" <<'JSON'
[
 {"type":"hook","img":"/a.png","kicker":"4~8세 부모님께","headline":"동생 재우고 왔더니\n첫째가 젖병을 물고 있다면?","punch":"그날 밤 답은 집마다 다를 거예요","sub":"저는 웃어버렸어요.","hook_type":"갈림길형"},
 {"type":"script","bg":"sky","kicker":"그 밤의 대화","title":"저는 말문이\n막혔어요","lines":[{"who":"kid","name":"첫째","text":"나도 아기 할래."},{"who":"parent","name":"엄마","text":"너 이제 여섯 살이잖아."}]},
 {"type":"fork","bg":"cream","kicker":"여기서 답이 갈려요","title":"뭐라고\n하는 게 좋을까요","aTag":"받아주는 집","a":"“오늘은 아기 해도 돼.”","bTag":"선을 긋는 집","b":"“그래도 언니는 언니야.”"},
 {"type":"big","bg":"sky","line":"어느 쪽이세요?","sub":"우리 집은 어땠나요."},
 {"type":"list","bg":"peach","kicker":"기억할 것","title":"세 가지","items":["기다려요","물어봐요","안아줘요"],"foot":"오늘 밤부터요."},
 {"type":"cta","img":"/b.png","title":"답이 막혔던 밤","promise":"[[매일 밤 한 장]]씩 올려요.","follow":"팔로우하고 받기","soft":"아이가 직접 만드는 동화책, 곧 나와요.","cta_promise":"regular"}
]
JSON
  cat > "$d/caption.txt" <<'CAP'
아기처럼 구는 첫째, 받아줄까요 선을 그을까요?

—
매일 밤 한 장, 리틀테일.
아이 말에 뭐라고 답할지 같이 정해요.

아이가 직접 만드는 동화책, 곧 나와요.
프로필 링크에서 먼저 알려드려요.
CAP
  printf '저희 집은 받아준 쪽이었어요. 그 밤만요.\n\n#첫째맘 #리틀테일\n' > "$d/comment.txt"
  echo "$d"
}
ex()  { python3 scripts/edit-slides.py --export "$1" 2>&1; }
ap()  { python3 scripts/edit-slides.py --apply  "$1" 2>&1; }
di()  { python3 scripts/edit-slides.py --diff   "$1" 2>&1; }
val() { python3 -c "
import json,sys
d=json.load(open(sys.argv[1]+'/slides.json',encoding='utf-8'))
print(eval(sys.argv[2],{'d':d}))" "$1" "$2"; }
set_() { python3 - "$1" "$2" "$3" <<'PY'
import re,sys
p,key,new=sys.argv[1:4]; s=open(p,encoding="utf-8").read()
s2=re.sub(rf"^({re.escape(key)}\s*=).*$", lambda m: m.group(1)+" "+new, s, count=1, flags=re.M)
assert s2!=s, f"시트에서 {key} 를 못 찾았다"
open(p,"w",encoding="utf-8").write(s2)
PY
}

echo "▶ edit-slides.py — 카드뉴스 텍스트 시트 왕복"

D="$(mk basic)"
t "시트를 뽑는다"            "$(ex "$D")"                     "texts.edit.txt · 항목"
t "슬라이드 KEY 가 들어간다"  "$(cat "$D/texts.edit.txt")"     "^s1.headline"
t "줄바꿈을 // 로 접는다"     "$(cat "$D/texts.edit.txt")"     "동생 재우고 왔더니 // 첫째가"
t "대사도 칸마다 나온다"      "$(cat "$D/texts.edit.txt")"     "^s2.lines.0 *= 나도 아기 할래"
t "항목도 칸마다 나온다"      "$(cat "$D/texts.edit.txt")"     "^s5.items.0 *= 기다려요"
t "fork 두 갈래가 나온다"     "$(cat "$D/texts.edit.txt")"     "^s3.a *= “오늘은 아기"
t "캡션 질문이 들어간다"      "$(cat "$D/texts.edit.txt")"     "^caption *= 아기처럼 구는"
t "첫 댓글 답이 들어간다"     "$(cat "$D/texts.edit.txt")"     "^comment *= 저희 집은 받아준"
t "성역 문구가 시트에 없다"   "$(grep -c '매일 밤 한 장, 리틀테일' "$D/texts.edit.txt")" "^0$"
t "해시태그가 시트에 없다"    "$(grep -c '첫째맘' "$D/texts.edit.txt")"                  "^0$"
t "그림 프롬프트도 없다"      "$(grep -c 'imgPrompt\|/a.png' "$D/texts.edit.txt")"       "^0$"
# 🔴 punch·sub 는 2026-08-15 훅 2슬롯 계약으로 폐지됐다 — 데이터는 남아도 1장에 렌더되지 않는다.
#    시트에 뜨면 사용자가 «화면에 나가는 줄»로 알고 고치는데 고쳐도 아무 데도 안 보인다 (2026-08-18 지적).
t "렌더 안 되는 punch 를 안 뽑는다" "$(grep -c '^s1.punch' "$D/texts.edit.txt")"          "^0$"
t "렌더 안 되는 sub 를 안 뽑는다"   "$(grep -c '^s1.sub' "$D/texts.edit.txt")"            "^0$"
t "그래도 원본 JSON 에는 남아 있다" "$(val "$D" 'sorted(d[0])')"                          "punch"

echo "▶ 왕복 — 안 고치면 아무것도 안 바뀐다"
t "차이 없음"                "$(di "$D")"                     "변경 없음"
t "되박을 것 없음"            "$(ap "$D")"                     "변경 없음"

echo "▶ 고친 값이 slides.json 에 들어간다"
set_ "$D/texts.edit.txt" "s2.title" "저는 답이 // 막혔어요"
set_ "$D/texts.edit.txt" "caption" "받아줄까요 선을 그을까요?"
OUT="$(ap "$D")"
t "바뀐 항목을 찍는다"        "$OUT"                                  "되박음 2개"
t "줄바꿈이 복원된다"         "$(val "$D" 'repr(d[1]["title"])')"     "저는 답이.n막혔어요"
t "캡션 본문이 갈린다"        "$(head -1 "$D/caption.txt")"           "^받아줄까요 선을 그을까요\?$"
t "캡션 성역은 그대로다"      "$(cat "$D/caption.txt")"               "매일 밤 한 장, 리틀테일"
t "두 번 되박으면 «변경 없음»" "$(ap "$D")"                            "변경 없음"

echo "▶ 시트를 망가뜨렸을 때 — 조용히 넘기지 않는다"
E="$(mk bad)"; ex "$E" >/dev/null
sed -i '' 's/^s1.kicker/s9.kicker/' "$E/texts.edit.txt"
t "모르는 KEY 를 거부한다"     "$(ap "$E")"                            "모르는 KEY: s9.kicker"
E2="$(mk gone)"; ex "$E2" >/dev/null
sed -i '' '/^s1.kicker/d' "$E2/texts.edit.txt"
t "줄을 지우면 거부한다"       "$(ap "$E2")"                           "빠진 KEY: s1.kicker"
E3="$(mk empty)"; ex "$E3" >/dev/null
set_ "$E3/texts.edit.txt" "s1.kicker" ""
t "값을 비우면 거부한다"       "$(ap "$E3")"                           "값이 비었다"
E4="$(mk broken)"; ex "$E4" >/dev/null
printf '이렇게 쓰면 안 됩니다\n' >> "$E4/texts.edit.txt"
t "형식이 깨지면 거부한다"     "$(ap "$E4")"                           "해석 불가"
t "거부는 원본을 안 건드린다"   "$(val "$E4" 'd[0]["kicker"]')"         "^4~8세 부모님께$"

echo "▶ 칸 지우기 «(없음)» (2026-08-18 — 6장 sub 를 지워 달라는 요구에서 나왔다)"
G="$(mk del)"; ex "$G" >/dev/null
set_ "$G/texts.edit.txt" "s4.sub" "(없음)"
ap "$G" >/dev/null
t "칸이 통째로 사라진다"       "$(val "$G" '"sub" in d[3]')"           "^False$"
t "같은 장의 다른 칸은 남는다"  "$(val "$G" 'd[3]["line"]')"            "^어느 쪽이세요\?$"
G2="$(mk del-core)"; ex "$G2" >/dev/null
set_ "$G2/texts.edit.txt" "s2.title" "(없음)"
t "장의 뼈대는 못 지운다"      "$(ap "$G2")"                           "title. 는 장의 뼈대다"
t "지울 수 있는 칸을 알려준다"  "$(ap "$G2")"                           "지울 수 있는 칸"
G3="$(mk del-cap)"; ex "$G3" >/dev/null
set_ "$G3/texts.edit.txt" "caption" "(없음)"
t "캡션은 못 지운다"           "$(ap "$G3")"                           "지울 수 없다"

echo "▶ 덮어쓰기 가드 — 되박지 않은 수정을 --export 가 지우면 안 된다"
# 🔴 2026-08-18 실제 사고: --export 로 다른 세션이 고치던 시트를 덮었다.
H="$(mk guard)"; ex "$H" >/dev/null
set_ "$H/texts.edit.txt" "s1.kicker" "손으로 고친 줄"
t "안 되박은 수정이 있으면 거부"  "$(ex "$H")"                          "안 되박은 수정이 1개"
t "그 KEY 를 이름으로 알려준다"   "$(ex "$H")"                          "s1.kicker"
t "거부해도 시트는 그대로다"      "$(cat "$H/texts.edit.txt")"          "^s1.kicker *= 손으로 고친 줄"
t "--force 면 다시 뽑는다"        "$(python3 scripts/edit-slides.py --export "$H" --force 2>&1)" "항목"
t "--force 뒤엔 원래 값이 돌아온다" "$(cat "$H/texts.edit.txt")"        "^s1.kicker *= 4~8세 부모님께"

echo "▶ 종료 코드"
python3 scripts/edit-slides.py --apply "$E" >/dev/null 2>&1; t "거부는 exit 1 이상" "$?" "^[1-9]"
python3 scripts/edit-slides.py --export "$TMP/없음" >/dev/null 2>&1; t "없는 폴더도 실패" "$?" "^[1-9]"

[ $FAIL -eq 0 ] && echo "✅ 전부 통과" || { echo "❌ 실패 있음"; exit 1; }
