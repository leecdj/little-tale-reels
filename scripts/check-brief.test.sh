#!/usr/bin/env bash
# check-brief.py 동작 검증 (실행 기반 — 이 저장소엔 테스트 프레임워크가 없다)
#
# 🔴 왜 생겼나: 이 검사기가 지키는 것은 «형식»이 아니라 **신뢰**다. 화면에 수치가
#    붙었는데 원장 행이 없으면, 렌더도 픽셀 게이트도 캡션도 전부 통과한 채 틀린 숫자가
#    나간다 (ADR-0173 이 적은 그 자리 — 규격은 보는데 어휘·근거를 보는 규칙이 없었다).
#
# 🔴 `--today` 로 «오늘»을 주입한다. 만료 판정이 오늘 날짜를 타면 안 된다.
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
TODAY="2026-09-03"

t()  { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi; }
nt() { if echo "$2" | grep -qE "$3"; then echo "  ✗ $1 — '$3' 가 있으면 안 된다"; FAIL=1; else echo "  ✓ $1"; fi; }
tn() { if echo "$2" | grep -qE "$3"; then echo "  ✗ $1 — 받음: '$2'"; FAIL=1; else echo "  ✓ $1"; fi; }
rc() { if [ "$2" -eq "$3" ]; then echo "  ✓ $1"; else echo "  ✗ $1 — 종료코드 $2 (기대 $3)"; FAIL=1; fi; }

# ── 원장 두 개 (실물을 안 건드린다) ─────────────────────────────────────────
cat > "$TMP/facts.json" <<'J'
{ "rows": {
  "F-0001": { "tier":"1","verify":"본문","claim":"가","src":"https://a","checked":"2026-09-01","expires":"2027-09-01" },
  "F-0002": { "tier":"1","verify":"본문","claim":"나","src":"https://a","checked":"2026-09-01","expires":"—" },
  "F-0009": { "tier":"3","verify":"2차일치","claim":"블로그","src":"https://a","checked":"2026-09-01","expires":"—" },
  "F-0008": { "tier":"1","verify":"본문","claim":"낡음","src":"https://a","checked":"2025-01-01","expires":"2026-01-01" } } }
J
echo '{"id":"T-0001","name":"어떤 앱","src":"https://official.example/app","checked":"2026-09-03"}' > "$TMP/edtech.jsonl"
echo '{"id":"T-0002","name":"출처 없는 앱","src":"","checked":"2026-09-03"}' >> "$TMP/edtech.jsonl"

# ── 통과하는 원본 — 여기서 한 칸씩 무너뜨린다 ───────────────────────────────
# 🔴 케이스마다 drafts 뿌리를 «가른다». E12(훅 3연속)는 형제 폴더의 brief.json 을 읽는데,
#    한 뿌리에 픽스처를 쌓으면 앞 케이스가 «앞선 편»으로 잡혀 엉뚱한 규칙이 터진다
#    (첫 판에서 실제로 났다 — E10 케이스가 E12 로 실패했다). 3연속 시험만 뿌리를 공유한다.
mk() {  # mk <폴더이름> <파이썬 변형코드> [drafts뿌리]
  local root="${3:-$TMP/d-$1}"
  local dir="$root/$1"; mkdir -p "$dir"
  python3 - "$dir/brief.json" "$2" <<'PY'
import json, sys
p, mutate = sys.argv[1], sys.argv[2]
d = {
 "slug":"2026-09-06-철학과","track":"brief","byline":"작가 주은 · 전 AI 컨설턴트",
 "facts":["F-0001","F-0002"],
 "slides":[
  # 🔴 표지에 photo 가 «기본»이다 (2026-09-04 · E18). 사진이 없으면 E18 이 하드로 반려하므로
  #    원본이 사진을 안 깔면 아래 케이스 전부가 E18 로 빨개져 원래 재려던 규칙이 안 보인다.
  {"t":"cover","hook_type":"N","title":"빅테크가 철학 전공을 뽑기 시작했어요","badge":"근거 3편",
   "photo":{"img":"/assets/evidence/x.jpg","rights":"우리가 생성 — 제3자 권리 없음"},
   "guide":False,
   "notes":[{"text":"여기 좀 보세요","right":80,"top":300,"arrow":"dl"}]},
  {"t":"alarm","title":"우리가 배운 정답이 흔들려요","lead":["좋은 대학이 답이라고 배웠어요."]},
  {"t":"paper","no":"01","fact":"F-0001","title":"기업이 꼽은 1순위가 바뀌었어요",
   "lead":["기업 10곳 중 7곳이 분석적 사고를 핵심으로 꼽았어요."],
   "quote":{"ko":"분석적 사고가 가장 중요한 역량이에요","src":"WEF 2025"},
   "limit":"이 조사는 기업이 답한 것까지만 말해요"},
  {"t":"paper","no":"02","fact":"F-0002","title":"사람 역량이 바로 뒤였어요",
   "lead":["창의적 사고가 네 번째였어요."],
   "fig":{"no":"그림 1","svg":"<svg/>","cap":"값을 받아 다시 그렸어요"}},
  {"t":"swap","then":{"label":"예전","text":"많이 아는 아이"},"now":{"label":"지금","text":"잘 묻는 아이"}},
  {"t":"bridge","title":"그래서 여섯 살한테는요","lead":["지금 기를 수 있는 건 질문하는 버릇이에요."]},
  {"t":"today","line":"“너는 어떻게 생각해?”","how":["아이 말을 받아 한 번 더 물어봐요."]},
  {"t":"cta","title":"내일 밤 편이 궁금하면 팔로우해 두세요"}
 ]}
exec(mutate)
json.dump(d, open(p,"w",encoding="utf-8"), ensure_ascii=False)
PY
  echo "$dir/brief.json"
}
run() { python3 scripts/check-brief.py "$1" --facts "$TMP/facts.json" --edtech "$TMP/edtech.jsonl" --today "$TODAY" 2>&1; }

echo "▶ check-brief.py"

# ── 원본은 통과한다 ─────────────────────────────────────────────────────────
B="$(mk 2026-09-06-철학과 'pass')"
OUT="$(run "$B")"; rc "정상 브리프는 통과" "$?" 0
t "기계가 못 보는 것을 말해준다" "$OUT" "brief-referee"

# ── E1 계약 형태 ───────────────────────────────────────────────────────────
B="$(mk a1 'del d["byline"]')"
OUT="$(run "$B")"; rc "byline 이 없으면 실패 (E1)" "$?" 1; t "문구 (E1)" "$OUT" "E1 byline 가 없다"
B="$(mk a2 'd["track"]="cardnews"')"
t "밀리 지면을 여기로 보내면 막는다 (E1)" "$(run "$B")" "check-slides.py"

# ── E2 장 수 ───────────────────────────────────────────────────────────────
B="$(mk a3 'd["slides"]=d["slides"]+[dict(d["slides"][4]) for _ in range(3)]')"
OUT="$(run "$B")"; rc "11장이면 실패 (E2)" "$?" 1; t "는 이유가 캐러셀 칸 수다 (E2)" "$OUT" "인스타 캐러셀 칸 수"

# ── E3 자리 ────────────────────────────────────────────────────────────────
B="$(mk a4 'd["slides"][-1]["t"]="paper"')"
OUT="$(run "$B")"; rc "마지막이 CTA 가 아니면 실패 (E3)" "$?" 1; t "문구 (E3)" "$OUT" "E3 마지막 장이"
B="$(mk a5 'd["slides"][3]["t"]="chart"')"
t "모르는 장 유형 (E3)" "$(run "$B")" "모르는 장 유형: chart"

# ── E4 불안은 두 장까지 ────────────────────────────────────────────────────
B="$(mk a6 'd["slides"][2]["t"]="alarm"; d["slides"][3]["t"]="alarm"')"
OUT="$(run "$B")"; rc "불안 3장이면 실패 (E4)" "$?" 1; t "문구 (E4)" "$OUT" "FOMO 는 문을 여는 장치"

# ── E5 다리와 오늘 — 이 트랙의 존재 이유 ───────────────────────────────────
B="$(mk a7 'd["slides"][5]["t"]="paper"')"
OUT="$(run "$B")"; rc "다리가 없으면 실패 (E5)" "$?" 1; t "이유를 말한다 (E5)" "$OUT" "어른 커리어 글이다"
B="$(mk a8 'd["slides"][6]["t"]="paper"')"
rc "오늘 장이 없으면 실패 (E5)" "$(run "$B" >/dev/null; echo $?)" 1

# ── 🔴 E6 사실 계약 — 이 검사기의 존재 이유 ────────────────────────────────
B="$(mk a9 'd["slides"][2].pop("fact")')"
OUT="$(run "$B")"; rc "수치가 있는데 fact 가 없으면 실패 (E6)" "$?" 1
t "어느 낱말이 걸렸는지 보여준다 (E6)" "$OUT" "E6 3장\(paper\).*10곳"
B="$(mk b1 'd["slides"][1]["lead"]=["WEF 가 그렇게 말했어요."]')"
t "기관명도 근거를 요구한다 (E6)" "$(run "$B")" "E6 2장\(alarm\)"
B="$(mk b2 'd["slides"][1]["lead"]=["4~8세 아이를 키우는 마음은 다 같아요."]')"
tn "«4~8세»는 사실이 아니라 대상이라 안 건다 (E6)" "$(run "$B")" "E6"
B="$(mk b3 'd["slides"][0]["badge"]="근거 3편"')"
tn "표지 배지(«근거 3편»)는 우리가 센 수라 안 건다 (E6)" "$(run "$B")" "E6 1장"

# ── E7 근거 대조 ───────────────────────────────────────────────────────────
B="$(mk b4 'd["slides"][2]["fact"]="F-9999"; d["facts"].append("F-9999")')"
OUT="$(run "$B")"; rc "원장에 없는 id 는 실패 (E7)" "$?" 1; t "고칠 길을 준다 (E7)" "$OUT" "index-facts.py"
B="$(mk b5 'd["slides"][2]["fact"]="F-0009"; d["facts"].append("F-0009")')"
t "tier 3 은 화면에 못 올린다 (E7)" "$(run "$B")" "tier 3"
B="$(mk b6 'd["slides"][2]["fact"]="F-0008"; d["facts"].append("F-0008")')"
t "만료된 근거는 못 쓴다 (E7)" "$(run "$B")" "만료됐다\(2026-01-01\)"
B="$(mk b7 'd["facts"]=["F-0001"]')"
t "facts 목록과 장이 어긋나면 실패 (E7)" "$(run "$B")" "E7 장에서 쓴 근거가"
B="$(mk b8 'd["facts"].append("F-0002x") if False else d["facts"].append("F-0002")')"
:

# ── E8 착지는 안도다 ───────────────────────────────────────────────────────
B="$(mk c1 'd["slides"][-1]["title"]="지금 안 하면 뒤처져요"')"
OUT="$(run "$B")"; rc "마지막 장의 불안 어휘는 실패 (E8)" "$?" 1; t "문구 (E8)" "$OUT" "안도로 착지한다"
B="$(mk c2 'd["slides"][1]["lead"]=["아이가 뒤처질까 봐 불안해요."]')"
tn "앞쪽 불안 장은 그대로 둔다 (E8)" "$(run "$B")" "E8"

# ── E9 오늘 저녁 한 문장 ───────────────────────────────────────────────────
# 🔴 착지가 «질문»일 필요는 없다 (2026-09-04 · ADR-0287) — 따옴표 없는 한 줄도 통과.
#    옛 시험은 「따옴표가 없으면 실패」였다. 규칙이 바뀌었으니 시험도 바뀐다.
B="$(mk c3 'd["slides"][6]["line"]="너는 어떻게 생각해?"')"
rc "따옴표 없는 착지도 통과 (E9)" "$(run "$B" >/dev/null; echo $?)" 0
B="$(mk c3b 'd["slides"][6]["line"]="묻는 힘은 집에서 자라요"')"
rc "«알고 가는 한 줄»도 통과 (E9)" "$(run "$B" >/dev/null; echo $?)" 0
B="$(mk c3c 'd["slides"][6]["line"]="짧다"')"
OUT="$(run "$B")"; rc "따옴표를 안 써도 길이는 본다 (E9)" "$?" 1
t  "길이 이유를 말한다 (E9)" "$OUT" "8~40자"
B="$(mk c4 'd["slides"][6]["line"]="“응”"')"
t "너무 짧으면 실패 (E9)" "$(run "$B")" "E9 7장 line 이 3자"

# ── E10 도구 장 ────────────────────────────────────────────────────────────
B="$(mk c5 'd["slides"][4]={"t":"tool","name":"어떤 앱","edtech":"T-0001","media":"still"}')"
rc "원장에 있는 도구는 통과 (E10)" "$(run "$B" >/dev/null; echo $?)" 0
B="$(mk c6 'd["slides"][4]={"t":"tool","name":"어떤 앱","media":"still"}')"
t "edtech id 가 없으면 실패 (E10)" "$(run "$B")" "E10 5장 도구에"
B="$(mk c7 'd["slides"][4]={"t":"tool","name":"출처 없는 앱","edtech":"T-0002","media":"still"}')"
t "원장 행에 src 가 없으면 실패 (절대룰 7) (E10)" "$(run "$B")" "공식 출처에서만 옮긴다"

# ── E11 어투·절대룰 ────────────────────────────────────────────────────────
B="$(mk d1 'd["slides"][5]["lead"]=["질문하는 버릇이 중요합니다."]')"
OUT="$(run "$B")"; rc "합니다체는 실패 (E11)" "$?" 1; t "절대룰 1 을 든다 (E11)" "$OUT" "절대룰 1"
B="$(mk d2 'd["slides"][5]["lead"]=["지금 할인 중이에요."]')"
t "프로모는 실패 (절대룰 5) (E11)" "$(run "$B")" "절대룰 5"
B="$(mk d3 'd["slides"][5]["lead"]=["리틀테일에서 해보세요."]')"
t "본문의 제품 언급은 실패 (절대룰 2) (E11)" "$(run "$B")" "절대룰 2"
B="$(mk d4 'd["slides"][-1]["title"]="리틀테일 이야기가 궁금하면 팔로우해 두세요"')"
tn "CTA 에서는 제품을 말할 수 있다 (E11)" "$(run "$B")" "절대룰 2"

# ── E12 표지 훅 ────────────────────────────────────────────────────────────
B="$(mk d5 'd["slides"][0]["hook_type"]="X"')"
OUT="$(run "$B")"; rc "모르는 훅 극은 실패 (E12)" "$?" 1; t "셋을 알려준다 (E12)" "$OUT" "N 뉴스형 · Q 질문형 · G 격차형"
# 앞선 두 편이 같은 극이면 3연속이 된다 (폴더 이름이 슬러그 순서다)
SEQ="$TMP/seq"
mk 2026-09-01-앞편1 'd["slides"][0]["hook_type"]="N"' "$SEQ" >/dev/null
mk 2026-09-03-앞편2 'd["slides"][0]["hook_type"]="N"' "$SEQ" >/dev/null
B="$(mk 2026-09-06-철학과 'pass' "$SEQ")"
t "3연속 같은 극은 실패 (E12)" "$(run "$B")" "3연속"
B="$(mk 2026-09-06-철학과 'd["slides"][0]["hook_type"]="Q"' "$SEQ")"
tn "극을 바꾸면 통과 (E12)" "$(run "$B")" "E12"
# 🔴 앞선 편이 하나뿐이면 «3연속»이 성립하지 않는다 — 계정 초기가 이 상태다
SOLO="$TMP/solo"
mk 2026-09-01-첫편 'd["slides"][0]["hook_type"]="N"' "$SOLO" >/dev/null
B="$(mk 2026-09-06-둘째 'pass' "$SOLO")"
tn "앞선 편이 하나면 안 막는다 (E12)" "$(run "$B")" "3연속"

# ── 🔴 E14 근거 실물 — 남의 것을 화면에 올리는 유일한 자리 ─────────────────
B="$(mk g1 'd["slides"][2]["evidence"]={"img":"/assets/evidence/a.png","cap":"교육부 보도자료 1쪽","rights":"공공누리 제1유형"}')"
rc "권리를 적은 실물은 통과 (E14)" "$(run "$B" >/dev/null; echo $?)" 0
B="$(mk g2 'd["slides"][2]["evidence"]={"img":"/assets/evidence/a.png","cap":"교육부 보도자료 1쪽"}')"
OUT="$(run "$B")"; rc "rights 가 없으면 실패 (E14)" "$?" 1
t "어디를 읽어야 하는지 준다 (E14)" "$OUT" "brand/assets/evidence/README.md"
B="$(mk g3 'd["slides"][2]["evidence"]={"cap":"x","rights":"공공누리"}')"
t "img 가 없으면 실패 (E14)" "$(run "$B")" "E14 3장 evidence 에 img 가 없다"
B="$(mk g4 'd["slides"][1]["evidence"]={"img":"/a.png","cap":"x","rights":"공공누리"}')"
t "fact 없는 장의 실물은 실패 (E14)" "$(run "$B")" "어느 주장의"
B="$(mk g5 'd["slides"][2]["evidence"]={"img":"/a.png","rights":"공공누리"}')"
OUT="$(run "$B")"; rc "cap 이 없으면 경고지 실패가 아니다 (E14)" "$?" 0
t "출처 표시가 조건이라고 말한다 (E14)" "$OUT" "출처 표시가 조건"

# ── E13 영상 칸 ────────────────────────────────────────────────────────────
B="$(mk e1 'd["slides"][4]={"t":"tool","name":"어떤 앱","edtech":"T-0001","media":"video"}')"
rc "8장 + 영상은 통과 (E13)" "$(run "$B" >/dev/null; echo $?)" 0
B="$(mk e2 'd["slides"][4]={"t":"tool","name":"어떤 앱","edtech":"T-0001","media":"video"}; d["slides"]=d["slides"]+[dict(d["slides"][3]) for _ in range(2)]')"
OUT="$(run "$B")"; rc "10장 + 영상은 실패 (E13)" "$?" 1; t "문구 (E13)" "$OUT" "E13 영상 칸이 있는데"

# ── 🔴 E15 문단 금지 — 사용자 지적 「글이 너무 많다」의 처방 ────────────────
B="$(mk h1 'd["slides"][1]["lead"]=["우리는 답을 빠르고 정확하게 내는 걸로 평가받으며 자랐고, 그래서 아이한테도 그걸 먼저 가르치게 되는 거예요."]')"
OUT="$(run "$B")"; rc "60자 넘는 항목은 실패 (E15)" "$?" 1
t "구로 쪼개라고 말한다 (E15)" "$OUT" "문단을 쓰지 말고 구로 쪼개라"
B="$(mk h2 'd["slides"][1]["lead"]=["오십자가 안 되는 짧은 구예요.","이것도 짧은 구 한 줄이에요."]')"
rc "짧은 구 둘은 통과 (E15)" "$(run "$B" >/dev/null; echo $?)" 0
B="$(mk h3 'd["slides"][6]["how"]=["쉰 자가 조금 넘는 줄을 하나 만들어서 장당 합계를 넘겨 볼게요."]*5')"
OUT="$(run "$B")"; rc "장당 합계가 넘으면 실패 (E15)" "$?" 1
t "한 가지만 말하라고 한다 (E15)" "$OUT" "한 장이 한 가지만"

# ── 🔴 E16 강조는 마크업으로 — 사용자 지적 「색이 아니라 <>로 강조」 ─────────
B="$(mk h4 'd["slides"][1]["title"]="우리가 배운 «정답»이 흔들려요"')"
OUT="$(run "$B")"; rc "«»로 강조하면 실패 (E16)" "$?" 1
t "셋 중 하나를 쓰라고 한다 (E16)" "$OUT" "코랄.*형광.*물결"
B="$(mk h5 'd["slides"][1]["title"]="우리가 배운 [[정답]]이 흔들려요"')"
rc "마크업 강조는 통과 (E16)" "$(run "$B" >/dev/null; echo $?)" 0
B="$(mk h6 'd["slides"][2]["quote"]={"ko":"원문에 «이런» 괄호가 있어요","src":"어디 2025"}')"
tn "인용 원문의 괄호는 안 건다 (E16)" "$(run "$B")" "E16"

# ── 🔴 E17 시각 요소 — 레퍼런스 넷의 공통 ──────────────────────────────────
B="$(mk h7 'd["slides"][3].pop("fig")')"
OUT="$(run "$B")"; rc "시각 요소가 없으면 실패 (E17)" "$?" 1
t "무엇을 넣어야 하는지 준다 (E17)" "$OUT" "beats"
B="$(mk h8 'd["slides"][3].pop("fig"); d["slides"][4]={"t":"beats","title":"숫자","rows":[{"ic":"1","tx":"한 줄"}]}')"
rc "beats 장이 있으면 통과 (E17)" "$(run "$B" >/dev/null; echo $?)" 0
B="$(mk h9 'd["slides"][0].pop("notes")')"
OUT="$(run "$B")"; rc "표지 주석 누락은 경고지 실패가 아니다 (E17)" "$?" 0
t "후킹 장치가 없다고 말한다 (E17)" "$OUT" "후킹 장치가 없다"
# 🔴 두 번 옮긴 자리다. ⓐ2026-09-04 ADR-0289 — 옛 시험은 「사진이 있으면 경고를 안 낸다」였는데
#    E18 이 사진을 **하드로** 요구하면서 죽은 검사가 됐다. ⓑ2026-09-05 ADR-0300 — 표지가
#    릴스처럼 **훅 인용**으로 열게 되면서 핀은 «여러 후킹 장치 중 하나»가 됐다.
#    👉 규칙이 재는 것은 «핀이 있나»가 아니라 «후킹 장치가 있나»다. 규칙이 옮기면 시험도 옮긴다.
B="$(mk h9b 'd["slides"][0].pop("notes")')"
OUT="$(run "$B")"; rc "사진이 있어도 후킹 장치가 없으면 경고지 실패는 아니다 (E17)" "$?" 0
t "둘 중 하나를 넣으라고 말한다 (E17)" "$OUT" "hookline"
# 🔴 훅 인용이 핀을 갈음한다 — 이게 안 되면 E17 은 **늘 켜진 등**이 된다(사진 표지엔
#    화풍상 핀을 안 얹으므로). 늘 켜진 등은 사람이 검사기 전체를 안 믿게 만든다.
B="$(mk h9c 'd["slides"][0].pop("notes"); d["slides"][0]["hookline"]="“이거 왜 배워요?”"')"
OUT="$(run "$B")"; rc "훅 인용이 있으면 통과 (E17)" "$?" 0
nt "경고를 안 낸다 (E17)" "$OUT" "E17"

# ── 🔴 E18 표지 사진 — 밀리가 제목을 덮는데 픽셀 게이트가 못 봤다 ───────────
B="$(mk i1 'pass')"
rc "사진 깔린 표지는 통과 (E18)" "$(run "$B" >/dev/null; echo $?)" 0
B="$(mk i2 'd["slides"][0].pop("photo")')"
OUT="$(run "$B")"; rc "표지에 사진이 없으면 실패 (E18)" "$?" 1
t "무엇이 없는지 말한다 (E18)" "$OUT" "E18 표지에 photo 가 없다"
t "만드는 명령을 같이 준다 (E18)" "$OUT" "gen-evidence-photo.sh"
B="$(mk i3 'd["slides"][0]["photo"]={"rights":"우리가 생성"}')"
t "photo 에 img 가 없으면 실패 (E18)" "$(run "$B")" "E18 표지에 photo 가 없다"
B="$(mk i4 'd["slides"][0]["guide"]="milli-point-cut.png"')"
OUT="$(run "$B")"; rc "표지에 밀리를 세우면 실패 (E18)" "$?" 1
t "픽셀 게이트가 못 본다고 말한다 (E18)" "$OUT" "E18 표지에 guide 가"

# ── 🔴 E19 한 장에 강조는 하나 — 템플릿 주석엔 있었고 기계가 없었다 ─────────
B="$(mk i5 'd["slides"][5]["title"]="그래서 [[여섯 살]]한테는요"')"
rc "강조 하나는 통과 (E19)" "$(run "$B" >/dev/null; echo $?)" 0
B="$(mk i6 'd["slides"][5]["title"]="그래서 [[여섯 살]]한테는요"; d["slides"][5]["lead"]=["지금 기를 건 ==묻는 힘==이에요."]')"
rc "제목 하나 + 본문 하나는 통과 (E19)" "$(run "$B" >/dev/null; echo $?)" 0
B="$(mk i7 'd["slides"][5]["title"]="그래서 [[여섯 살]]한테는요"; d["slides"][5]["lead"]=["지금 기를 건 ==묻는 힘==이에요.","그건 __집에서__ 자라요."]')"
OUT="$(run "$B")"; rc "셋이면 실패 (E19)" "$?" 1
t "강조가 강조를 지운다고 말한다 (E19)" "$OUT" "E19 6장\(bridge\) 에 강조가 3개"
# 표의 각주·콜럼명도 화면이다 — visible_texts 가 안 걷는 자리를 brief_texts 가 걷는다
B="$(mk i8 'd["slides"][4]={"t":"beats","title":"[[표]]","colL":"[[지금]]","colR":"[[앞으로]]","rows":[{"label":"가","old":"1위","new":"55"}]}')"
t "표의 콜럼명도 강조로 센다 (E19)" "$(run "$B")" "E19 5장\(beats\) 에 강조가 3개"

# ── 🔴 E20 형광은 nowrap 이라 길면 판 밖으로 넘친다 ────────────────────────
B="$(mk j1 'd["slides"][5]["title"]="그래서 ==열두 자까지는 괜찮아요=="')"
rc "형광 12자는 통과 (E20)" "$(run "$B" >/dev/null; echo $?)" 0
B="$(mk j2 'd["slides"][5]["title"]="그래서 ==열세 자가 넘으면 넘쳐요=="')"
OUT="$(run "$B")"; rc "형광 13자는 실패 (E20)" "$?" 1
t "nowrap 이라 넘친다고 말한다 (E20)" "$OUT" "E20 6장\(bridge\) title 형광"
t "대안을 준다 (E20)" "$OUT" "코랄"

# ── 🔴 E21 표의 한 칸에 값 하나 — 사용자 지적 「너무 복잡하다」 ─────────────
B="$(mk k1 'd["slides"][4]={"t":"beats","title":"표","axis":"compare","rows":[{"label":"분석적 사고","old":"1위","new":"55"}]}')"
rc "한 칸에 값 하나는 통과 (E21)" "$(run "$B" >/dev/null; echo $?)" 0
B="$(mk k2 'd["slides"][4]={"t":"beats","title":"표","axis":"compare","rows":[{"label":"분석적 사고","old":"1위 · 69%","new":"55"}]}')"
OUT="$(run "$B")"; rc "한 칸에 값 둘이면 실패 (E21)" "$?" 1
t "어느 칸인지 짚는다 (E21)" "$OUT" "E21 5장\(beats\) rows\[0\].old 에 값이 둘이다"
# 🔴 자릿점과 합성어는 값 하나다 — 여기서 헛짖으면 파일럿(「1,000곳」)이 소급해 빨개진다
B="$(mk k3 'd["slides"][4]={"t":"beats","title":"표","rows":[{"label":"AI 중점학교","old":"1,000곳","new":"2,000곳"}]}')"
tn "자릿점(1,000곳)은 값 하나다 (E21)" "$(run "$B")" "E21"
B="$(mk k4 'd["slides"][4]={"t":"beats","title":"표","axis":"compare","rows":[{"label":"역량","old":"호기심·평생학습","new":"61"}]}')"
tn "붙여 쓴 가운뎃점은 합성어다 (E21)" "$(run "$B")" "E21"

# ── 🔴 E22 원장에 없는 «변화»를 말하지 않는다 — 심판 4차 지적 ──────────────
B="$(mk m1 'd["slides"][4]={"t":"beats","title":"표","axis":"compare","colR":"더 중요해진다는 답","rows":[{"label":"역량","old":"1위","new":"55"}]}')"
rc "«더 중요해진다는 답»은 통과 (E22)" "$(run "$B" >/dev/null; echo $?)" 0
B="$(mk m2 'd["slides"][4]={"t":"beats","title":"표","axis":"compare","colR":"오르는 폭","rows":[{"label":"역량","old":"1위","new":"55"}]}')"
OUT="$(run "$B")"; rc "«오르는 폭»은 실패 (E22)" "$?" 1
t "원장에 없는 뜻이라고 말한다 (E22)" "$OUT" "E22 5장\(beats\) colR 에"
t "대신 쓸 말을 준다 (E22)" "$OUT" "더 중요해진다는 답"
B="$(mk m3 'd["slides"][5]["lead"]=["늘어난 시간만큼 아이가 자라요."]')"
t "다리 장의 «늘어난»도 잡는다 (E22)" "$(run "$B")" "E22 6장\(bridge\)"
# 🔴 전·후 축(axis 기본값 change)은 진짜 변화다 — 거기선 「늘어난」이 참이다
B="$(mk m4 'd["slides"][4]={"t":"beats","title":"표","foot":"※ 늘어난 학교 수예요.","rows":[{"label":"학교","old":"1,000곳","new":"2,000곳"}]}')"
tn "전·후 축(beats change)은 예외다 (E22)" "$(run "$B")" "E22"
B="$(mk m5 'd["slides"][4]={"t":"beats","title":"표","axis":"compare","foot":"※ 늘어난 폭이에요.","rows":[{"label":"역량","old":"1위","new":"55"}]}')"
t "compare 축이면 각주도 잡는다 (E22)" "$(run "$B")" "E22 5장\(beats\) foot 에"

# ── 색인이 없을 때 ─────────────────────────────────────────────────────────
B="$(mk f1 'pass')"
OUT="$(python3 scripts/check-brief.py "$B" --facts "$TMP/없음.json" --edtech "$TMP/edtech.jsonl" --today "$TODAY" 2>&1)"
rc "색인이 없으면 실패" "$?" 1; t "먼저 돌릴 명령을 알려준다" "$OUT" "index-facts.py"

echo; [ "$FAIL" -eq 0 ] && echo "✅ check-brief 시험 통과" || echo "❌ 실패 있음"
exit "$FAIL"
