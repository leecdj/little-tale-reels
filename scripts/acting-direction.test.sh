#!/usr/bin/env bash
# acting-direction.py 동작 검증 — 연기 지시(목소리 + 표정) 파생 (2026-08-18)
#
# 🔴 왜 테스트가 필요한가: 이 파생이 **조용히 틀리면 아무도 모른다.** 음성은 그럴듯하게 나오고
#    (톤만 엉뚱하고), 그림도 나온다(표정만 엉뚱하고). 「감정을 안 받는다」가 다시 시작되는데
#    산출물은 정상으로 보인다. 그래서 ① 규칙 우선순위 ② 감정 전수 커버리지 ③ 하드 실패를 본다.
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

t() { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi; }

mk() { # mk <이름> [파이썬 변형문]
  local d="$TMP/$1"; mkdir -p "$d"
  MUT="${2:-}" python3 - "$d" <<'PY'
import json, os, sys
d = {"meta": {"format": "F1", "casting": "엄마", "title": "혼난 뒤 아이 머릿속"},
     "cuts": [
       {"n": 0, "seg": "H", "sec": 3, "emotion": "좌절", "vo": ["엄마한테 엄청 혼났어"]},
       {"n": 1, "seg": "P", "sec": 3, "emotion": "호기심", "reveal": True, "vo": ["엄마가 또 그러면 어떡해?"]},
       {"n": 2, "seg": "B", "sec": 3, "emotion": "좌절", "mirror": True, "vo": ["엄마가 등만 보여주네"]},
       {"n": 3, "seg": "B", "sec": 3, "emotion": "기쁨", "vo": ["엄마가 웃었어"]}]}
cuts = d["cuts"]
mut = os.environ.get("MUT", "")
if mut:
    exec(mut)
json.dump(d, open(os.path.join(sys.argv[1], "storyboard.json"), "w", encoding="utf-8"), ensure_ascii=False)
PY
  echo "$d"
}
run()  { python3 scripts/acting-direction.py "$1" 2>&1; }
face() { python3 scripts/acting-direction.py "$1" --face 2>&1; }
tsv()  { python3 scripts/acting-direction.py "$1" --tsv 2>&1; }

echo "▶ acting-direction.py — 연기 지시 파생"
D="$(mk ok)"
t "모든 줄에 지시가 붙는다"      "$(run "$D")"    "^  0-0"
t "훅은 훅 톤이 이긴다"          "$(run "$D")"    "0-0  훅-털어놓기"
t "훅 질문/폭로보다 구간이 먼저"  "$(run "$D")"    "1-0  약속-예고"
t "거울 컷은 거울-관찰"          "$(run "$D")"    "2-0  거울-관찰"
t "마지막 컷은 착지-여운"        "$(run "$D")"    "3-0  착지-여운"

echo "▶ 속도 — 훅은 기준보다 느리고, 기쁨은 빠르다"
# ?? **기대값을 숫자로 박지 않는다 — base.speed 에서 판다** (2026-09-20).
#    이 세 줄은 `base 1.25` 를 글자로 들고 있었다. 2026-09-20 에 사용자 지시로 base 가
#    **1.11 로 내려가자 이 시험이 통째로 빨개졌고**(실측 10건), 그 빨강은 «코드가 틀렸다»가
#    아니라 «시험이 옛 base 를 기억한다»였다. 시험이 상수를 들면 사용자가 상수를 바꾸는
#    날 시험이 그 결정을 반대한다 — `SPEED_FLOOR` 가 같은 날 같은 병으로 그림 생성을
#    막았던 것과 **같은 자리**다(acting-direction.py 의 그 문단).
#    ?? 보는 것은 «값»이 아니라 «관계»다: 훅은 기준보다 느리고 착지는 그보다 더 느리다.
_SPD="$(python3 -c "
import importlib.util as u
sp=u.spec_from_file_location('ad','scripts/acting-direction.py'); m=u.module_from_spec(sp); sp.loader.exec_module(m)
vm=m.load_map_for({'meta':{}})
print(m.tone_speed(vm,-0.10), m.tone_speed(vm,-0.15))")"
_HOOK="${_SPD%% *}"; _LAND="${_SPD##* }"
t "훅이 base−0.10 비율이다 ($_HOOK)"   "$(tsv "$D")"    "^0-0	훅-털어놓기	$_HOOK"
t "착지가 base−0.15 비율이다 ($_LAND)" "$(tsv "$D")"    "^3-0	착지-여운	$_LAND	"
t "착지가 훅보다 느리다"              "$(python3 -c "print('yes' if $_LAND < $_HOOK else 'no')")" "^yes$"
t "스타일에 페르소나가 붙는다"    "$(tsv "$D")"    "일곱 살 여자아이"

echo "▶ 표정 — 컷당 3단(전·전환·후) + 클립 전환 문장"
t "컷마다 여섯 칸이 나온다"      "$(face "$D")"   "^cut0	훅-털어놓기	.+	.+	.+	.+"
t "전환 칸이 비지 않는다" "$(python3 -c "
import json
m=json.load(open('brand/acting-map.json',encoding='utf-8'))
bad=[r['tone'] for r in m['rules'] if not (r.get('face') or {}).get('turn') or not r['face'].get('shift')]
print('빈 칸: '+','.join(bad) if bad else '전부 채워짐')")"  "전부 채워짐"
t "3단이 서로 다르다" "$(python3 -c "
import json
m=json.load(open('brand/acting-map.json',encoding='utf-8'))
bad=[r['tone'] for r in m['rules'] if len({r['face']['start'],r['face']['turn'],r['face']['end']})<3]
print('겹침: '+','.join(bad) if bad else '전부 3단')")"  "전부 3단"
t "대본의 face 가 끝 표정을 덮어쓴다" "$(python3 -c "
import json,subprocess,os
d=json.load(open('$D/storyboard.json',encoding='utf-8')); d['cuts'][0]['face']='덮어쓴 표정'
json.dump(d,open('$D/storyboard.json','w',encoding='utf-8'),ensure_ascii=False)
out=subprocess.run(['python3','scripts/acting-direction.py','$D','--face'],capture_output=True,text=True).stdout
print('덮어썼다' if '덮어쓴 표정' in out.split(chr(10))[0] else '안 먹힘')")"  "덮어썼다"

echo "▶ card-map 감정 전수 커버리지 (하나라도 빠지면 그 편에서 음성이 죽는다)"
t "9종 감정이 다 덮인다" "$(python3 -c "
import json
m=json.load(open('brand/acting-map.json',encoding='utf-8'))
c=json.load(open('brand/card-map.json',encoding='utf-8'))['emotions']
cov=set()
for r in m['rules']:
    e=r['when'].get('emotion')
    cov|=set(e if isinstance(e,list) else ([e] if e else []))
miss=sorted(set(c)-cov)
print('빠진 감정: '+','.join(miss) if miss else '전수 커버')")"  "전수 커버"
t "톤이 10종 이상" "$(python3 -c "
import json; print(len(json.load(open('brand/acting-map.json',encoding='utf-8'))['rules']),'종')")"  "^(1[0-9]|[2-9][0-9]) 종"

echo "▶ 규칙이 없으면 조용히 넘기지 않는다"
E="$(mk unknown 'cuts[2]["emotion"]="분노"; cuts[2].pop("mirror")')"
t "모르는 감정을 잡는다"   "$(run "$E")"                                        "규칙 없음|규칙을 못 찾은"
t "실패는 exit 1"        "$(python3 scripts/acting-direction.py "$E" --check >/dev/null 2>&1; echo $?)" "^1$"

echo "▶ 표정 — **화면에 선 사람 전부**가 받는다 (2026-08-19 사용자 지시 「표정연기 일순위」)"
t "배우마다 한 줄이 나온다"      "$(face "$D")"   "^cut0	훅-털어놓기	(밀리|엄마)	"
t "한 컷에 두 배우가 다 나온다"  "$(face "$D" | awk -F'\t' '$1=="cut0"{print $3}' | sort | tr '\n' ' ')" "^밀리 엄마 $"
t "부모 표정이 아이 표정의 복사가 아니다" "$(python3 -c "
import importlib.util as u, json
sp=u.spec_from_file_location('vd','scripts/acting-direction.py'); m=u.module_from_spec(sp); sp.loader.exec_module(m)
d=json.load(open('$D/storyboard.json',encoding='utf-8')); v=m.load_map()
same=[c['n'] for c in d['cuts'] if len(set(map(tuple,m.faces(v,d,c).values())))<2]
print('겹친 컷: '+str(same) if same else '전부 다르다')")"  "전부 다르다"

t "규칙 23종에 부모 표정 4칸이 다 있다" "$(python3 -c "
import json
m=json.load(open('brand/acting-map.json',encoding='utf-8'))
bad=[r['tone'] for r in m['rules'] if not all(str(((r.get('face') or {}).get('other') or {}).get(k,'')).strip() for k in ('start','turn','end','shift'))]
print('빈 칸: '+','.join(bad) if bad else '전부 채워짐')")"  "전부 채워짐"
t "부모 표정도 3단이 서로 다르다" "$(python3 -c "
import json
m=json.load(open('brand/acting-map.json',encoding='utf-8'))
bad=[r['tone'] for r in m['rules'] if len({r['face']['other']['start'],r['face']['other']['turn'],r['face']['other']['end']})<3]
print('겹침: '+','.join(bad) if bad else '전부 3단')")"  "전부 3단"

# 🔴 `other` 는 «부모»가 아니라 «상대역»이다 — parent 편에서는 그 자리에 밀리가 선다.
#    「아이」로 못박으면 밀리에게 「상대가 아니라 아이를 본다」가 붙어 자기 자신을 가리킨다.
t "부모 표정 문구가 «아이»로 못박히지 않았다" "$(python3 -c "
import json
m=json.load(open('brand/acting-map.json',encoding='utf-8'))
bad=[r['tone'] for r in m['rules'] if any('아이' in v for v in r['face']['other'].values())]
print('못박힘: '+','.join(bad) if bad else '전부 상대역')")"  "전부 상대역"

echo "▶ 표정 덮어쓰기 — 배우별로 집는다"
O="$(mk over 'cuts[0]["face"]={"엄마":"말문이 막힌 얼굴"}; cuts[0]["faceStart"]={"밀리":"아직 모르는 얼굴"}')"
t "딕셔너리가 엄마 끝 표정만 덮어쓴다" "$(face "$O" | awk -F'\t' '$1=="cut0" && $3=="엄마"{print $6}')"  "^말문이 막힌 얼굴$"
t "밀리 끝 표정은 그대로 파생"        "$(face "$O" | awk -F'\t' '$1=="cut0" && $3=="밀리"{print $6}')"  "얼굴"
t "딕셔너리가 밀리 시작 표정을 덮어쓴다" "$(face "$O" | awk -F'\t' '$1=="cut0" && $3=="밀리"{print $4}')"  "^아직 모르는 얼굴$"
t "문자열은 감정의 주인 몫으로 남는다" "$(python3 -c "
import importlib.util as u, json
sp=u.spec_from_file_location('vd','scripts/acting-direction.py'); m=u.module_from_spec(sp); sp.loader.exec_module(m)
print(m.overrides({'face':'한 줄짜리'},'face','밀리'))")"  "\{'밀리': '한 줄짜리'\}"
t "parent 편은 감정의 주인이 부모다" "$(python3 -c "
import importlib.util as u
sp=u.spec_from_file_location('vd','scripts/acting-direction.py'); m=u.module_from_spec(sp); sp.loader.exec_module(m)
print(m.subject(dict(meta=dict(speaker='parent',casting='아빠'))), m.subject(dict(meta=dict())))")"  "^아빠 밀리$"

echo "▶ 부모 표정이 비면 조용히 넘기지 않는다"
# 🔴 규칙 **이름을 박지 않는다** (2026-08-25 수리). 옛 판은 `rules[0]` 이 «훅-알림»이라고
#    가정했는데, 규칙이 추가되며 순서가 바뀌자 «SC-인용»이 나와 실패했다 — 검사기는 멀쩡한데
#    **테스트가 거짓말한 것**이다. 지금은 그 자리의 실제 이름을 읽어 대조한다.
t "face.other 빈칸을 --check 가 잡는다" "$(python3 -c "
import importlib.util as u
sp=u.spec_from_file_location('vd','scripts/acting-direction.py'); m=u.module_from_spec(sp); sp.loader.exec_module(m)
v=m.load_map(); v['rules'][0]['face']['other']['end']=''
holes=m.other_holes(v)
want=v['rules'][0]['tone'] + ' (end)'
print('맞음' if holes and want in str(holes) else f'못 본다 (기대 {want} · 받음 {holes})')")"  "맞음"
t "지금 지도는 빈칸이 없다" "$(python3 -c "
import importlib.util as u
sp=u.spec_from_file_location('vd','scripts/acting-direction.py'); m=u.module_from_spec(sp); sp.loader.exec_module(m)
print(m.other_holes(m.load_map()) or '빈칸 없음')")"  "빈칸 없음"


# 🔴 «없다»를 «있다»로 읽던 자리 (2026-09-02 신설)
#    실측: 2026-09-02-비교당할때 컷4 의 장면에 「이 컷에는 밀리 혼자만 있다 — 엄마도 …
#    화면 어디에도 없다」라고 썼는데 `people()` 이 이름만 보고 «엄마 있음»으로 셌다.
#    그래서 props 필터가 엄마를 안 뺐고, 두 번 구워 두 번 다 엄마가 그려졌다.
#    🔴 «배제를 세게 쓸수록 더 확실히 들어오는» 자기부정 구조라 반드시 시험이 있어야 한다.
echo "▶ 배제 문장을 «있다»로 읽지 않는다"
_who() { python3 -c "
import importlib.util as u, json, sys
sp=u.spec_from_file_location('ad','scripts/acting-direction.py'); m=u.module_from_spec(sp); sp.loader.exec_module(m)
d=json.loads(sys.argv[1]); print(','.join(m.people(d, d['cuts'][0])))" "$1"; }

BASE='{"meta":{"casting":"엄마","frameSubject":"child"},"cuts":[{"n":0,"scene":"SCENE","motion":""}]}'
t "배제 절이면 안 넣는다" \
  "$(_who "$(printf '%s' "$BASE" | python3 -c "import json,sys;d=json.load(sys.stdin);d['cuts'][0]['scene']='이 컷에는 밀리 혼자만 있다 — 엄마도, 다른 사람의 손·팔·옷자락도 화면 어디에도 없다.';print(json.dumps(d,ensure_ascii=False))")")" \
  "^밀리$"
t "«안 보인다» 도 배제다" \
  "$(_who "$(printf '%s' "$BASE" | python3 -c "import json,sys;d=json.load(sys.stdin);d['cuts'][0]['scene']='복도. 🔴 엄마는 이 컷에 안 보인다 — 목소리만 넘어온다.';print(json.dumps(d,ensure_ascii=False))")")" \
  "^밀리$"
t "실제로 나오면 넣는다" \
  "$(_who "$(printf '%s' "$BASE" | python3 -c "import json,sys;d=json.load(sys.stdin);d['cuts'][0]['scene']='거실. 엄마가 문틈 너머에서 통화하며 서 있다.';print(json.dumps(d,ensure_ascii=False))")")" \
  "엄마"
t "한 절이라도 긍정이면 넣는다 (얼굴만 안 보이는 경우)" \
  "$(_who "$(printf '%s' "$BASE" | python3 -c "import json,sys;d=json.load(sys.stdin);d['cuts'][0]['scene']='엄마의 뒷모습이 복도에 서 있다. 🔴 엄마 얼굴은 안 보인다.';print(json.dumps(d,ensure_ascii=False))")")" \
  "엄마"
# 🔴 `frameSubject` 가 child 가 **아니면** casting 을 종전대로 본다 — 옛 편이 안 깨져야 한다
t "frameSubject 가 child 가 아니면 casting 이 산다" \
  "$(_who '{"meta":{"casting":"엄마"},"cuts":[{"n":0,"scene":"거실.","motion":""}]}')" \
  "엄마"

echo "▶ 말 빠르기(pace · ADR-0376) — 지시가 속도를 만들고 명목 속도는 1.0"
_pace() { VOICE_ENGINE="$1" python3 -c "
import importlib.util as u, json
sp=u.spec_from_file_location('ad','scripts/acting-direction.py'); m=u.module_from_spec(sp); sp.loader.exec_module(m)
vm=m.load_map_for({'meta':{}})
c=m.pace_of(vm,'child'); print('say' if c and c['say'] else 'nosay', c['target'] if c else '-', m.nominal_speed(vm,'child'), m.nominal_speed(vm,'teacher',1.1))
old={'base':{'speed':1.25},'speeds':{'teacher':1.19,'_default':1.0}}
print(m.pace_of(old,'teacher'), m.nominal_speed(old,'teacher'))
"; }
O="$(_pace gemini)"
# ?? 여기도 base 에서 판다 — 위 문단과 같은 이유다. 보는 것은 «옛 식(base × 배수)을
#    쓰나»이지 그 곱이 얼마냐가 아니다. (역할 배수 1.12·1.19 는 사용자가 따로 정한
#    상대값이라 그대로 들고, base 만 맵에서 읽는다.)
_NOM="$(python3 -c "
import importlib.util as u
sp=u.spec_from_file_location('ad','scripts/acting-direction.py'); m=u.module_from_spec(sp); sp.loader.exec_module(m)
vm=m.load_map_for({'meta':{}})
print(m.nominal_speed(vm,'child'), m.nominal_speed(vm,'teacher',1.1))")"
t "세 목소리 다 pace 가 꺼져 옛 식이다 (base × 역할 배수 = $_NOM)" "$O" "^nosay - $_NOM\$"
t "pace 가 없는 맵은 옛 식(base × 배수)이다" "$O" '^None 1\.4875$'
O="$(_pace typecast)"
t "typecast 화자의 명목 속도는 tempo 다 (아이 1.25 · 선생님 1.15 × rate 1.1 = 1.265 · 아이 pace 는 꺼짐)" "$O" '^nosay - 1\.25 1\.265$'

echo "▶ TTS 엔진 (engine · 2026-09-13) — 기본 gemini · VOICE_ENGINE=typecast 면 제품 배우"
_eng() { VOICE_ENGINE="$1" python3 -c "
import importlib.util as u, json
sp=u.spec_from_file_location('ad','scripts/acting-direction.py'); m=u.module_from_spec(sp); sp.loader.exec_module(m)
vm=m.load_map_for({'meta':{}})
e,c=m.engine_of(vm,'child'); print(e, (c or {}).get('name'), (c or {}).get('voice_id','')[:3], (c or {}).get('tempo'), (c or {}).get('pitch'), ((c or {}).get('preset') or {}).get('preset'))
e1,_=m.engine_of(vm,'parent'); e3,_=m.engine_of(vm,'teacher'); print(e1, e3)
e2,c2=m.engine_of(vm,'prop'); print(e2)
" 2>/dev/null; }
O="$(_eng "")"
t "아이도 gemini 다 (2026-09-13 23:19 자라고하면 방식 복귀 · Typecast 는 speakers.child: typecast 로 되돌린다)" "$O" '^gemini None  None None None$'
t "엄마·선생님은 gemini 다 (Typecast 셋 다는 청음으로 기각 · ADR-0380 rejected)" "$O" '^gemini gemini$'
O="$(_eng gemini)"
t "VOICE_ENGINE=gemini 면 전부 gemini 로 돌아간다 (되돌릴 길)" "$O" '^gemini None  None None None$'
O="$(_eng typecast)"
t "voice_id 없는 화자(prop)는 gemini 로 떨어진다" "$O" 'gemini$'

[ $FAIL -eq 0 ] && echo "✅ 전부 통과" || { echo "❌ 실패 있음"; exit 1; }
