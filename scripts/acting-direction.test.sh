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
t "훅이 1.15배(기준 1.25 −0.1)"  "$(tsv "$D")"    "^0-0	훅-털어놓기	1.15"
t "착지가 1.1배"                 "$(tsv "$D")"    "^3-0	착지-여운	1.1	"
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

[ $FAIL -eq 0 ] && echo "✅ 전부 통과" || { echo "❌ 실패 있음"; exit 1; }
