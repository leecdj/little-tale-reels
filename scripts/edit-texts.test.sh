#!/usr/bin/env bash
# edit-texts.py 동작 검증 — 텍스트 시트 왕복 (2026-08-18)
#
# 🔴 왜 테스트가 필요한가: 이 스크립트가 틀리면 **사용자가 고친 문장이 조용히 사라진다.**
#    되박기가 한 줄을 빼먹어도 영상은 정상적으로 만들어지고, 옛 문장이 그대로 나간다.
#    그래서 «빠진 KEY·모르는 KEY 는 거부»가 기능의 핵심이고 여기서 그걸 본다.
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

t() { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi; }

# mk <이름> [F3여부] — 대본 하나를 만든다. 계약은 안 돈다(이 스크립트는 규격을 안 본다)
mk() {
  local d="$TMP/$1"; mkdir -p "$d"
  KIND="${2:-F1}" python3 - "$d" <<'PY'
import json, os, sys
f3 = os.environ["KIND"] == "F3"
d = {"meta": {"title": "혼난 뒤 아이 머릿속", "format": os.environ["KIND"],
              "casting": "엄마", "insight": "엄마 화가 곧 풀린다는 걸 몰라요",
              "takeaway": "혼낸 뒤 아이가 오면, 아이 눈을 맞춰주세요.",
              "ask": "혼난 뒤 우리 아이는 어떻게 다가오나요?"},
     "cuts": [{"n": 0, "sec": 2, "vo": ["나 아까 엄마한테 엄청 혼났어"]},
              {"n": 1, "sec": 3, "vo": ["엄마가 등만 보여주네"]}],
     "cta": {"sec": 5, "title": "이런 상황은 늘 갑자기 와요",
             "promise": "어떻게 반응할지 [[매일 밤 한 장]]씩 올려요.",
             "follow": "팔로우하고 받기",
             "soft": "아이가 직접 만드는 동화책, 곧 나와요.//[[프로필 링크]]에서 먼저 알려드려요."}}
if f3:   # F3 는 컷당 자막 3줄 + 리스트 판 항목이 있다
    d["cuts"][1] = {"n": 1, "sec": 6, "rank": 5, "label": "혼날까 봐 할 때",
                    "vo": ["혼날까 봐 «내가 안 했어» 할 때", "잘못한 걸 들키기 싫어서", "«나 안 했어»"]}
json.dump(d, open(os.path.join(sys.argv[1], "storyboard.json"), "w", encoding="utf-8"),
          ensure_ascii=False, indent=2)
PY
  echo "$d"
}
ex()  { python3 scripts/edit-texts.py --export "$1" 2>&1; }
ap()  { python3 scripts/edit-texts.py --apply  "$1" 2>&1; }
val() { python3 -c "
import json,sys
d=json.load(open(sys.argv[1]+'/storyboard.json',encoding='utf-8'))
print(eval(sys.argv[2],{'d':d}))" "$1" "$2"; }

echo "▶ edit-texts.py — 텍스트 시트 왕복"

D="$(mk basic)"
t "시트를 뽑는다"          "$(ex "$D")"                          "texts.edit.txt · 항목"
t "자막 KEY 가 들어간다"    "$(cat "$D/texts.edit.txt")"          "^cut0 *= 나 아까 엄마한테"
# 🔴 한계를 **계약에서 읽는다** (2026-08-25). 「19.0」이 박혀 있었는데 ADR-0061 §3 이
#    자막 폭 상한을 13.5→27 로 열자 이 기대값만 옛 숫자로 남아 실패했다. 이 파일은
#    `edit-texts.py` 가 `cs.CAP_WIDTH_MAX` 를 찍는 걸 확인하는 자리지 숫자를 외우는 자리가 아니다.
CAPW="$(sed -n 's/^CAP_WIDTH_MAX = \([0-9.]*\).*/\1/p' scripts/check-storyboard.py)"
[ -n "$CAPW" ] || { echo "❌ check-storyboard.py 에서 CAP_WIDTH_MAX 를 못 읽었다"; exit 1; }
t "폭을 같이 찍는다"        "$(cat "$D/texts.edit.txt")"          "폭 13.4/$CAPW"
t "착지·CTA 도 들어간다"    "$(cat "$D/texts.edit.txt")"          "^takeaway = 혼낸 뒤"
t "첫 댓글 질문도 들어간다" "$(cat "$D/texts.edit.txt")"          "^ask = 혼난 뒤"

echo "▶ 왕복 — 안 고치면 아무것도 안 바뀐다"
t "고치지 않으면 «바뀐 글자 없음»" "$(ap "$D")"                   "바뀐 글자 없음"

echo "▶ 고친 값이 대본에 들어간다"
sed -i '' 's/^cut0 *= .*/cut0 = 나 아까 아빠한테 엄청 혼났어    # 주석은 무시된다/' "$D/texts.edit.txt"
sed -i '' 's/^takeaway = .*/takeaway = 아이 눈을 먼저 맞춰주세요./' "$D/texts.edit.txt"
OUT="$(ap "$D")"
t "바뀐 항목을 찍는다"      "$OUT"                                 "바뀐 글자 2개"
t "자막이 대본에 들어갔다"   "$(val "$D" 'd["cuts"][0]["vo"][0]')"  "^나 아까 아빠한테 엄청 혼났어$"
t "뒤 주석은 값에 안 섞인다" "$(val "$D" 'd["cuts"][0]["vo"][0]')"  "^[^#]*$"
t "착지도 들어갔다"          "$(val "$D" 'd["meta"]["takeaway"]')"  "^아이 눈을 먼저 맞춰주세요.$"
t "두 번 되박으면 «없음»"    "$(ap "$D")"                           "바뀐 글자 없음"

echo "▶ 사용자가 시트를 망가뜨렸을 때 — 조용히 넘기지 않는다"
E="$(mk bad)"; ex "$E" >/dev/null
sed -i '' 's/^cut0/cut9/' "$E/texts.edit.txt"
t "모르는 KEY 를 거부한다"   "$(ap "$E")"                           "모르는 KEY: cut9"
E2="$(mk gone)"; ex "$E2" >/dev/null
sed -i '' '/^takeaway/d' "$E2/texts.edit.txt"
t "줄을 지우면 거부한다"     "$(ap "$E2")"                          "빠진 KEY: takeaway"
E3="$(mk empty)"; ex "$E3" >/dev/null
sed -i '' 's/^cut0 *=.*/cut0 = /' "$E3/texts.edit.txt"
t "값을 비우면 거부한다"     "$(ap "$E3")"                          "값이 비었다"
E4="$(mk broken)"; ex "$E4" >/dev/null
printf '자막을 이렇게 씁니다\n' >> "$E4/texts.edit.txt"
t "형식이 깨지면 거부한다"   "$(ap "$E4")"                          "해석 불가"
t "거부는 대본을 안 건드린다" "$(val "$E4" 'd["meta"]["takeaway"]')" "^혼낸 뒤 아이가 오면"

echo "▶ F3 — 컷당 자막 여러 줄 + 리스트 판 항목"
F="$(mk f3 F3)"; ex "$F" >/dev/null
t "여러 줄은 cut{n}.{i} 로 나온다" "$(cat "$F/texts.edit.txt")"     "^cut1.2 *= «나 안 했어»"
t "리스트 판 항목도 나온다"        "$(cat "$F/texts.edit.txt")"     "^label1 *= 혼날까 봐 할 때"
sed -i '' 's/^cut1.1 *= .*/cut1.1 = 들키면 혼날 것 같아서/' "$F/texts.edit.txt"
sed -i '' 's/^label1 *= .*/label1 = 혼날까 봐/' "$F/texts.edit.txt"
ap "$F" >/dev/null
t "여러 줄 중 한 줄만 갈린다"  "$(val "$F" 'd["cuts"][1]["vo"]')"   "들키면 혼날 것 같아서.*«나 안 했어»"
t "리스트 판 항목이 갈린다"    "$(val "$F" 'd["cuts"][1]["label"]')" "^혼날까 봐$"

echo "▶ 칸 지우기 «(없음)» — 카드뉴스 시트에서 이식 (2026-08-18)"
# 🔴 릴스는 계약이 이름 있는 칸을 거의 전부 요구한다. 지울 수 있는 건 **여러 줄 자막의 한 줄**뿐이다.
G="$(mk del F3)"; ex "$G" >/dev/null
sed -i '' 's/^cut1.1 *= .*/cut1.1 = (없음)/' "$G/texts.edit.txt"
OUT="$(ap "$G")"
t "여러 줄 자막의 한 줄을 지운다"  "$OUT"                            "🗑 컷1 자막 한 줄 지움"
t "지운 뒤 두 줄만 남는다"        "$(val "$G" 'len(d["cuts"][1]["vo"])')" "^2$"
t "지운 건 가운데 줄이다"         "$(val "$G" 'd["cuts"][1]["vo"]')" "혼날까 봐.*«나 안 했어»"

# 필수 칸은 지울 수 없다 — 계약 조항까지 알려준다
G2="$(mk del-req)"; ex "$G2" >/dev/null
sed -i '' 's/^insight *= .*/insight = (없음)/' "$G2/texts.edit.txt"
OUT2="$(ap "$G2")"
t "필수 칸을 지우려 하면 거부한다"  "$OUT2"                           "insight. 는 지울 수 없다"
t "거부에 계약 조항을 적어준다"     "$OUT2"                           "S20·S19·S23"
t "거부는 대본을 안 건드린다"       "$(val "$G2" 'd["meta"]["insight"]')" "^엄마 화가 곧"

# 자막이 한 줄뿐인 컷은 지울 수 없다 — 컷을 없애는 건 대본이 할 일이다
G3="$(mk del-last)"; ex "$G3" >/dev/null
sed -i '' 's/^cut0 *= .*/cut0 = (없음)/' "$G3/texts.edit.txt"
t "한 줄뿐인 자막은 안 지운다"      "$(ap "$G3")"                      "한 줄뿐이라 지울 수 없다"

echo "▶ 덮어쓰기 가드 — 되박지 않은 수정을 --export 가 지우면 안 된다"
# 🔴 2026-08-18 실제 사고: --export 로 다른 세션이 고치던 시트를 덮었다.
H="$(mk guard)"; ex "$H" >/dev/null
sed -i '' 's/^cut0 *= .*/cut0 = 손으로 고친 줄/' "$H/texts.edit.txt"
t "안 되박은 수정이 있으면 거부"    "$(ex "$H")"                       "안 되박은 수정이 1개"
t "그 KEY 를 이름으로 알려준다"     "$(ex "$H")"                       "cut0"
t "거부해도 시트는 그대로다"        "$(cat "$H/texts.edit.txt")"       "^cut0 *= 손으로 고친 줄"
t "--force 면 다시 뽑는다"          "$(python3 scripts/edit-texts.py --export "$H" --force 2>&1)" "항목"
t "--force 뒤엔 원래 값이 돌아온다" "$(cat "$H/texts.edit.txt")"       "^cut0 *= 나 아까 엄마한테"

echo "▶ 종료 코드"
python3 scripts/edit-texts.py --apply "$E" >/dev/null 2>&1; t "거부는 exit 1 이상" "$?" "^[1-9]"
python3 scripts/edit-texts.py --export "$TMP/없음" >/dev/null 2>&1; t "없는 폴더도 실패" "$?" "^[1-9]"

# ── 숫자 낭독 (S71 · ADR-0137) — 고치는 사람이 **칸 옆에서** 본다
D71="$(mk s71)"
python3 - "$D71" <<'S71'
import json, sys
p = sys.argv[1] + "/storyboard.json"
d = json.load(open(p, encoding="utf-8"))
d["cuts"][0]["vo"] = ["3살 때부터 그랬어"]
d["cuts"][1]["vo"] = ["3세부터 그랬대"]        # 한자어 자리 — 조용해야 한다
json.dump(d, open(p, "w", encoding="utf-8"), ensure_ascii=False, indent=2)
S71
ex "$D71" >/dev/null
t "S71 힌트가 자막 칸 옆에 붙는다" \
  "$(grep -c 'S71' "$D71/texts.edit.txt")" "^1$"
t "S71 힌트가 풀어 쓴 말을 보여준다" \
  "$(grep -o '「세 살」' "$D71/texts.edit.txt" | head -1)" "세 살"
t "한자어 자리에는 안 붙는다 (3세)" \
  "$(grep -c '3세부터.*S71' "$D71/texts.edit.txt")" "^0$"

[ $FAIL -eq 0 ] && echo "✅ 전부 통과" || { echo "❌ 실패 있음"; exit 1; }
