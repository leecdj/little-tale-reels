#!/usr/bin/env bash
# 연기맵의 **언어 선택** 검증 — `brand/acting-map.en.json` ↔ `brand/acting-map.json` (계획 T11)
#
# 🔴 왜 이 시험이 필요한가: 배선이 끊겨도 **아무것도 안 터진다.** 영문 대본을 한국어
#    맵으로 구우면 한국어 페르소나(스타일 지시)로 영어 문장을 읽고, 한국어 청음으로 고른
#    배우(Zephyr)가 영어를 말한다 — 소리는 나므로 렌더도 게이트도 통과한다.
#    (CLAUDE.md §9 «안 터지고 조용히 틀리는» 자리.)
#
# 🔴 그래서 «파일이 있다»를 확인하지 않는다. **실제 소비자를 돌려** 무슨 맵·무슨 보이스로
#    갈지 찍게 하고, 그 다음 **배선을 잘라** 같은 단언이 실패하는지까지 본다.
#    돈은 안 쓴다 — `--plan` 은 TTS 를 한 번도 안 부른다.
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMP="$(mktemp -d)"
CUT="scripts/.wiring-cut.$$.py"          # 🔴 $$ 로 가른다 (CLAUDE.md §4)
BADMAP="brand/.lang-test.$$.json"
trap 'rm -rf "$TMP" "$CUT" "$BADMAP"' EXIT

t() { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi; }
n() { if echo "$2" | grep -qE "$3"; then echo "  ✗ $1 — 있으면 안 되는 것이 있다: '$2'"; FAIL=1; else echo "  ✓ $1"; fi; }

# ── 픽스처: 같은 뼈대의 en·ko 두 편. 화자 셋(child·parent·teacher)이 다 나온다 ──
mkfix() { # mkfix <폴더> <lang|-> [파이썬 변형문]
  local d="$TMP/$1"; mkdir -p "$d"
  LANG_V="$2" MUT="${3:-}" python3 - "$d" <<'PY'
import json, os, sys
en = os.environ["LANG_V"] == "en"
d = {"meta": {"format": "F1", "speaker": "child"},
     "cuts": [
       {"n": 0, "seg": "H", "sec": 3, "emotion": "좌절",
        "vo": ["She asked the same thing four times."] if en else ["엄마한테 엄청 혼났어"]},
       {"n": 1, "seg": "B", "sec": 3, "emotion": "전개", "speaker": "parent",
        "vo": ["I ran out of answers."] if en else ["나는 할 말이 없었어"]},
       {"n": 2, "seg": "B", "sec": 3, "emotion": "호기심", "rcard": True,
        "vo": ["Kids re-asked about 1% of the time."] if en else ["아이들은 1%만 다시 물었어요"]},
       {"n": 3, "seg": "B", "sec": 3, "emotion": "기쁨",
        "vo": ["So I told her the long version."] if en else ["그래서 길게 말해줬어"]}]}
if en:
    d["meta"]["lang"] = "en"
cuts = d["cuts"]
mut = os.environ.get("MUT", "")
if mut:
    exec(mut)
json.dump(d, open(os.path.join(sys.argv[1], "storyboard.json"), "w", encoding="utf-8"),
          ensure_ascii=False)
PY
  echo "$d"
}
EN="$(mkfix en en)"
KO="$(mkfix ko -)"
plan() { python3 scripts/gen-voice-onetake.py "$1" --plan 2>&1; }

echo "▶ 선택 — 대본의 meta.lang 이 맵을 고른다 (실제 소비자 gen-voice-onetake.py)"
t "영문 편이 영문 맵을 연다"    "$(plan "$EN")"  "연기맵 brand/acting-map\.en\.json \(meta\.lang=en\)"
t "한국어 편이 한국어 맵을 연다" "$(plan "$KO")"  "연기맵 brand/acting-map\.json \(meta\.lang=ko\(기본\)\)"

echo "▶ 확정 보이스 셋이 실제로 배정된다 (2026-08-31 사용자 청음)"
t "child=Leda"          "$(plan "$EN" | awk -F'\t' '$1~/child/{print $2}')"    "보이스=Leda"
t "parent=Vindemiatrix" "$(plan "$EN" | awk -F'\t' '$1~/parent/{print $2}')"   "보이스=Vindemiatrix"
t "teacher=Erinome"     "$(plan "$EN" | awk -F'\t' '$1~/teacher/{print $2}')"  "보이스=Erinome"

echo "▶ 한국어 회귀 0 — 같은 뼈대의 한국어 편은 값이 한 글자도 안 바뀐다"
t "child=Zephyr · 1.4배"        "$(plan "$KO" | grep -E '^ +child')"    "보이스=Zephyr.*속도=1\.4배"
t "parent=Kore · 1.25배"        "$(plan "$KO" | grep -E '^ +parent')"   "보이스=Kore.*속도=1\.25배"
t "teacher=Vindemiatrix·1.4875" "$(plan "$KO" | grep -E '^ +teacher')"  "보이스=Vindemiatrix.*속도=1\.4875배"
n "한국어 편에 영어 배우가 안 샌다" "$(plan "$KO")" "Leda|Erinome"

echo "▶ 🔴 배선을 끊으면 위 단언이 정말 실패하는가 (시험에 이빨이 있나)"
sed 's/vd\.load_map_for(d)/vd.load_map()/' scripts/gen-voice-onetake.py > "$CUT"
t "끊긴 판은 영문 편에 한국어 맵을 연다" "$(python3 "$CUT" "$EN" --plan 2>&1)" "연기맵 brand/acting-map\.json"
t "끊긴 판은 영문 편에 Zephyr 를 준다"   "$(python3 "$CUT" "$EN" --plan 2>&1)" "보이스=Zephyr"
n "끊긴 판에는 확정 보이스가 없다"       "$(python3 "$CUT" "$EN" --plan 2>&1)" "Leda|Erinome"

echo "▶ 영어 속도는 «안 잰 값»이다 — 굽기가 T12 를 가리키며 멈춘다 (절대룰 7)"
OUT="$(python3 scripts/gen-voice-onetake.py "$EN" 2>&1)"; RC=$?
t "굽기가 실패한다 (exit≠0)"        "$RC"                     "^[1-9]"
t "«안 잰 값»이라고 말한다"          "$OUT"                    "안 잰 값"
t "T12 를 가리킨다"                  "$OUT"                    "T12"
t "고칠 파일을 이름으로 준다"        "$OUT"                    "acting-map\.en\.json"
t "TTS 를 안 불렀다 (voice/ 없음)"   "$([ -d "$EN/voice" ] && echo 있음 || echo 없음)"  "^없음$"
t "계획표는 «미실측»으로 찍는다"     "$(plan "$EN")"           "미실측\(T12\)"
t "한국어 편은 그대로 기준 속도가 선다" "$(python3 -c "
import importlib.util as u
sp=u.spec_from_file_location('vd','scripts/acting-direction.py'); m=u.module_from_spec(sp); sp.loader.exec_module(m)
print(m.base_speed(m.load_map()))")"  "^1\.25$"

echo "▶ 다른 소비자 — acting-direction.py --check 도 같은 자리에서 죽는다"
t "영문 편 --check 가 T12 로 죽는다" "$(python3 scripts/acting-direction.py "$EN" --check 2>&1)" "안 잰 값.*|T12"
t "한국어 편 --check 는 그대로 통과"  "$(python3 scripts/acting-direction.py "$KO" --check 2>&1)" "^✓ 연기 지시"

echo "▶ 사본을 안 만든다 — 언어 무관 키는 한국어 맵에서 상속한다"
t "규칙 32종이 en 에 그대로 상속된다" "$(python3 -c "
import importlib.util as u, json
sp=u.spec_from_file_location('vd','scripts/acting-direction.py'); m=u.module_from_spec(sp); sp.loader.exec_module(m)
ko=m.load_map(); en=m.load_map_for({'meta':{'lang':'en'}})
raw=json.load(open('brand/acting-map.en.json',encoding='utf-8'))
print('상속' if en['rules']==ko['rules'] and 'rules' not in raw and len(ko['rules'])>=20 else '사본이 생겼다')")"  "^상속$"
t "영문 페르소나에 한글이 없다" "$(python3 -c "
import json,re
m=json.load(open('brand/acting-map.en.json',encoding='utf-8'))
txt=[m['base']['persona']]+[v for k,v in m['personas'].items() if not k.startswith('_')]
bad=[t for t in txt if re.search(r'[가-힣]',t)]
print('한글 섞임: '+str(bad) if bad else '전부 영어')")"  "^전부 영어$"

echo "▶ 언어 의존 키를 빼먹으면 조용히 안 넘어간다 (LANG_KEYS)"
python3 -c "
import json
json.dump({'_extends':'acting-map.json','base':{'speed':None},'personas':{},'speeds':None,'pitches':None},
          open('$BADMAP','w',encoding='utf-8'))"
t "voices 누락을 잡는다" "$(python3 -c "
import importlib.util as u
sp=u.spec_from_file_location('vd','scripts/acting-direction.py'); m=u.module_from_spec(sp); sp.loader.exec_module(m)
try:
    m.load_map('$BADMAP'); print('그냥 통과했다')
except SystemExit as e: print(str(e).replace(chr(10),' '))")"  "언어 의존 키를 안 덮었다: voices"

echo "▶ 감정 9/11 — 규칙에 있다고 쓸 수 있는 게 아니다"
t "규칙은 11종·card-map 은 9종·차이는 궁금·안심" "$(python3 -c "
import json
m=json.load(open('brand/acting-map.json',encoding='utf-8'))
card=set(json.load(open('brand/card-map.json',encoding='utf-8'))['emotions'])
cov=set()
for r in m['rules']:
    e=r['when'].get('emotion')
    cov|=set(e if isinstance(e,list) else ([e] if e else []))
print(f'규칙{len(cov)} 카드{len(card)} 여분={sorted(cov-card)}')")"  "규칙11 카드9 여분=\['궁금', '안심'\]"
EBAD="$(mkfix enbad en 'cuts[0]["emotion"]="궁금"')"
KBAD="$(mkfix kobad -  'cuts[0]["emotion"]="궁금"')"
t "영문 편의 «궁금» 을 굽기가 막는다"      "$(python3 scripts/gen-voice-onetake.py "$EBAD" 2>&1)"      "쓸 수 없는» 감정"
t "영문 편의 «궁금» 을 --check 가 막는다"  "$(python3 scripts/acting-direction.py "$EBAD" --check 2>&1)" "쓸 수 없는» 감정"
n "한국어 편의 «궁금» 은 안 막는다(회귀 0)" "$(python3 scripts/acting-direction.py "$KBAD" --check 2>&1)" "쓸 수 없는» 감정"

[ $FAIL -eq 0 ] && echo "✅ 전부 통과" || { echo "❌ 실패 있음"; exit 1; }
