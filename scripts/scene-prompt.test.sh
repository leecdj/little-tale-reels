#!/usr/bin/env bash
# scene-prompt.py 테스트 — **부부싸움 편(2026-08-29)에서 실측된 시작 그림 결함**을 픽스처로 되살린다.
#
# 🔴 왜 이 형태냐 (ADR-0145). 그 편은 시작 그림 7장 중 **6장이 결함**이었다:
#    대본에 없는 어른 5장(여럿은 화면 끝에 잘린 채) · 의상 오류 2장. 원인은 «지시가 약해서»가
#    아니라 시작 프롬프트에 **장면이 한 줄도 없어서**였다 — CAST·FRAME 의 무조건문
#    (「어른은 앞쪽 조각으로」·「밀리는 언제나 노란 우비」)에 반대할 것이 없었다.
#    그래서 여기 assert 는 전부 **«그 말이 프롬프트에 있으면 안 된다»** 꼴이다.
#    (전부 수정 전 코드에서 실패하는 것을 확인하고 넣었다.)
#
# 🔴 그림을 굽지 않는다 — 이 테스트는 **텍스트만** 본다. 비용 0원.
set -uo pipefail
cd "$(dirname "$0")/.."
ROOT="$PWD"
PASS=0; FAIL=0
# 🔴 고정 이름을 쓰지 않는다 — 세션이 여럿이다 (CLAUDE.md §5)
WORK="$(mktemp -d "${TMPDIR:-/tmp}/lt-sp-test-$$-XXXX")"
trap 'rm -rf "$WORK"' EXIT

# 픽스처: 컷0 = 시험 대상, 컷1 = «장면에 엄마가 있는» 대조군.
# 🔴 `meta.casting: "엄마"` 가 핵심이다 — `acting-direction.people()` 이 casting 을 텍스트에
#    섞으므로 엄마가 **모든 컷**의 파생 출연진에 들어온다. 그게 유령 어른이 새던 통로다.
mk() {  # $1 이름  $2 컷0 scene  $3 컷0 motion
  local d="$WORK/$1"; mkdir -p "$d"
  python3 - "$d" "$2" "$3" <<'PY'
import json, io, sys
d, s0, m0 = sys.argv[1], sys.argv[2], sys.argv[3]
sb = {"meta": {"title": "테스트//픽스처", "format": "F2", "casting": "엄마",
               "speaker": "child", "cast": "3d", "frameSubject": "child",
               "theme": "밤", "place": "밤 아이 방",
               "concept": "밀리는 문 앞에서 소리를 센다",
               "props": "밀리: 짧은 빨간 곱슬머리 · 연노랑 잠옷 · 맨발.",
               "lighting": "밤 — 머리맡 등 하나."},
      "cuts": [
          # 🔴 `startImg` 를 켠다 — 2026-09-02 부터 시작 프롬프트는 **부를 때만** 나온다
          #    (ADR-0199 · 컷 하나에 그림 하나). 아래 «시작 프롬프트가 …» 항목들은
          #    그 손잡이를 켠 컷의 계약이라 픽스처가 켜 놓아야 잰다.
          {"n": 0, "kind": "scene", "seg": "hook", "emotion": "호기심", "shot": "close",
           "startImg": True,
           "scene": s0, "motion": m0, "vo": ["문이 닫혀 있어요"]},
          {"n": 1, "kind": "scene", "seg": "body", "emotion": "폭로", "shot": "two",
           "startImg": True,
           "scene": "밤 복도. 엄마(노란 가디건)가 문 손잡이를 잡고 서 있고 밀리가 앞쪽에 앉아 있다.",
           "motion": "엄마가 고개를 돌린다.", "vo": ["엄마가 문을 닫았어요"]}]}
io.open(d + "/storyboard.json", "w", encoding="utf-8").write(json.dumps(sb, ensure_ascii=False))
PY
  python3 scripts/scene-prompt.py "$d" >/dev/null 2>&1 \
    || { echo "  ✗ 픽스처 생성 실패: $1"; FAIL=$((FAIL+1)); }
  echo "$d"
}

has() {   # 파일에 이 말이 **있어야** 한다
  local name="$1" f="$2" pat="$3"
  if grep -qF -- "$pat" "$f"; then echo "  ✓ $name"; PASS=$((PASS+1))
  else echo "  ✗ $name — «$pat» 가 없다: $(basename "$f")"; FAIL=$((FAIL+1)); fi
}
hasnt() { # 파일에 이 말이 **있으면 안 된다**
  local name="$1" f="$2" pat="$3"
  if grep -qF -- "$pat" "$f"; then
    echo "  ✗ $name — «$pat» 가 아직 있다: $(basename "$f")"; FAIL=$((FAIL+1))
  else echo "  ✓ $name"; PASS=$((PASS+1)); fi
}

# ── ① 어른이 없는 장면 ────────────────────────────────────────────────
echo "▶ 대본에 어른이 없는 컷 — 시작 그림 5/7 에 유령 어른이 섰던 자리"
A="$(mk dry "밤 아이 방. 밀리(연노랑 잠옷, 맨발)가 닫힌 방문 앞에 혼자 앉아 있다. 어른은 화면에 없다." "밀리가 귀를 문판에 가져다 댄다.")"
A="$(echo "$A" | tail -1)"
S="$A/scenes/cut0-a.prompt.txt"; E="$A/scenes/cut0.prompt.txt"

has   "시작 프롬프트가 SCENE 을 든다"            "$S" "SCENE:"
has   "시작 프롬프트가 CONTINUITY 를 든다"       "$S" "🔴 CONTINUITY"
has   "시작 프롬프트가 LIGHT SOURCE 를 든다"     "$S" "LIGHT SOURCE"
hasnt "시작 — 어른을 «앞쪽 조각»으로 허가하지 않는다"  "$S" "FOREGROUND FRAGMENT"
hasnt "시작 — 장면에 없는 엄마를 부르지 않는다"        "$S" "the MOTHER"
has   "시작 — 밀리 단독을 못 박는다"                   "$S" "THE ONLY PEOPLE IN THIS PICTURE ARE Milli — and NOBODY ELSE"
# 🔴 2026-09-20 — 명단이 «머릿수»까지 말하게 되면서 문장이 갈렸다(사장님 「같은 사람을 두 번
#    그리는 실수를 다시는 반복 안 하도록 강화하라」 · 오분만 컷1 에 엄마가 둘 나왔다).
#    이 시험이 지키려는 것은 «명단을 닫는다»이므로 그 뜻을 그대로 두고 문장만 새 것으로 옮긴다.
has   "시작 — 명단을 «이게 전부»로 준다"               "$S" "ARE EXACTLY: Milli — that is 1 person in total, and NOBODY ELSE"
has   "시작 — 각자 «정확히 한 번»을 못 박는다"          "$S" "EACH OF THEM IS DRAWN EXACTLY ONCE"
has   "시작 — 끝내기 전에 머리를 세라고 한다"           "$S" "COUNT THE HEADS IN THE PICTURE"
# 🔴 끝 그림도 같은 병이었다 — 장면이 우연히 반대말을 해서 «대개» 이겼을 뿐이다
hasnt "끝 — 어른 허가가 없다 (거울상 결함)"            "$E" "FOREGROUND FRAGMENT"
hasnt "끝 — 표정표가 없는 엄마를 부르지 않는다"        "$E" "the MOTHER"

echo "▶ 비가 없는 컷도 우비다 — 서명이지 날씨가 아니다 (ADR-0273 · 옛 ADR-0145 의 반대)"
has   "시작 — 노란 우비를 강제한다"               "$S" "YELLOW RAINCOAT"
has   "시작 — 빨간 장화를 강제한다"               "$S" "RED RAIN BOOTS"
has   "시작 — 프레임 규격이 장화를 전제한다"       "$S" "Her LEGS and BOOTS"
hasnt "시작 — 옷을 장면에서 가져오라고 말하지 않는다" "$S" "There is NO rain in this cut"
hasnt "시작 — 맨발로 되돌리지 않는다"             "$S" "Her LEGS and FEET"
has   "끝 — 같은 잠금이 끝에도 있다"              "$E" "COSTUME LOCK"

echo "▶ 되감기 장치(THE ONLY DIFFERENCE)는 그대로 산다"
has "시작 — THE ONLY DIFFERENCE 가 남아 있다"    "$S" "THE ONLY DIFFERENCE:"
has "시작 — 참조를 베끼라는 말이 남아 있다"      "$S" "MATCH THE RENDERING STYLE OF THE ATTACHED REFERENCE"
has "시작 — 동작을 되감으라고 말한다"            "$S" "THE MOVEMENT HAS NOT HAPPENED YET"
has "시작 — 장면을 «무대»로만 읽으라고 못 박는다" "$S" "Do NOT read it for the ACTION"

# ── ② 대조군: 장면에 어른이 있으면 들어와야 한다 ─────────────────────
echo "▶ 대조군 — 장면에 엄마가 적힌 컷은 엄마가 들어온다 (지우기가 아니라 «장면대로»)"
S1="$A/scenes/cut1-a.prompt.txt"
has "시작 — 엄마가 명단에 있다"                  "$S1" "ARE EXACTLY: Milli, the MOTHER"
has "시작 — 엄마 서명이 붙는다"                  "$S1" "the MOTHER"

# ── ②-b 아이가 둘인 컷 (2026-09-03 · ADR-0230) ───────────────────────
# 🔴 실측 결함: `_adults` 가 «밀리가 아니면 어른» 이라 **세 살 동생이 어른으로 분류**됐고,
#    FRAME 이 「어른은 화면 끝 앞쪽 조각으로 넣어라」를 지시했다 — 아이를 잘린 어깨로
#    그리라는 셈이다. 등록 캐스트에도 이미 토리(7세)가 있어 같은 병을 앓고 있었다.
#    2026-09-02-동생한테양보해 컷1·4 에서 `check-prompts` P8 이 굽기 직전에 잡았다.
echo "▶ 아이가 둘인 컷 — 둘째 아이를 «어른»으로 보지 않는다"
K="$WORK/kids"; mkdir -p "$K"
python3 - "$K" <<'PYK'
import json, io, sys
d = sys.argv[1]
sb = {"meta": {"title": "테스트//형제", "format": "F2", "casting": "엄마",
               "speaker": "child", "cast": "3d", "frameSubject": "child",
               "theme": "거실", "place": "늦은 오후 거실", "kidCast": ["동생"],
               "concept": "밀리가 인형을 안는다",
               "props": "밀리: 짧은 빨간 곱슬머리 · 노란 티셔츠. 동생: 세 살 · 하늘색 티셔츠.",
               "lighting": "늦은 오후 — 창으로 낮은 햇빛."},
      "cuts": [{"n": 0, "kind": "scene", "seg": "hook", "emotion": "거부", "shot": "close",
                "startImg": True, "who": ["밀리", "동생"],
                "scene": "늦은 오후 거실. 밀리가 인형을 가슴에 끌어안고 몸을 튼다. 동생의 손끝만 화면 귀퉁이에 걸친다. 어른은 화면에 없다.",
                "motion": "밀리가 인형을 반대쪽으로 옮긴다.", "vo": ["주기 싫었어"]}]}
io.open(d + "/storyboard.json", "w", encoding="utf-8").write(json.dumps(sb, ensure_ascii=False))
PYK
python3 scripts/scene-prompt.py "$K" >/dev/null 2>&1 || { echo "  ✗ 형제 픽스처 생성 실패"; FAIL=$((FAIL+1)); }
K0="$K/scenes/cut0-a.prompt.txt"
hasnt "아이 둘 — 둘째를 «어른 앞쪽 조각»으로 허가하지 않는다" "$K0" "FOREGROUND FRAGMENT"
has   "아이 둘 — 둘을 다 명단에 세운다"                      "$K0" "THE ONLY PEOPLE IN THIS PICTURE ARE Milli and her LITTLE BROTHER"
hasnt "아이 둘 — «밀리가 유일» 로 자기 장면과 싸우지 않는다"  "$K0" "Every hand we see is HERS"

# ── ③ 대조군: 비가 오면 의상 잠금이 살아난다 ─────────────────────────
echo "▶ 대조군 — 비 오는 컷은 우비 잠금이 그대로다 (조건을 없앤 게 아니라 «걸었다»)"
B="$(mk rain "비가 내리는 골목. 밀리가 노란 우비를 입고 빨간 장화를 신은 채 서 있다. 어른은 화면에 없다." "밀리가 웅덩이를 밟는다.")"
B="$(echo "$B" | tail -1)"
has "비 오는 컷은 COSTUME LOCK 을 받는다"        "$B/scenes/cut0-a.prompt.txt" "COSTUME LOCK"
has "비 오는 컷은 장화 규격을 유지한다"          "$B/scenes/cut0-a.prompt.txt" "Her LEGS and BOOTS"

# ── ③-2 구도 수치가 «글자»로 그려진 사고 ──────────────────────────────
# 🔴 2026-09-03 · 아무렇지않은척 컷2: 프레임 블록의 「28.2%」·「55%」가 **흰 글씨 + 지시선**
#    으로 하늘을 가로질러 그려져 나왔다. 소품 한정 금지(«PROPS ARE WHERE TEXT LEAKS IN»)만
#    있었고 **전면 금지가 없었다** — 수치를 프롬프트에 적으면서 「이건 지시다」를 안 말했다.
echo "▶ 프레임 수치는 «지시»지 «내용»이 아니다 (2026-09-03)"
has "수치가 지시라고 못박는다"      "$E" "NUMBERS IN THIS FRAME BLOCK ARE INSTRUCTIONS"
has "숫자·퍼센트·지시선을 금지한다"  "$E" "Never draw a percentage, a number, a measuring line"

# ── ④ 명단 판정이 한 곳인가 ──────────────────────────────────────────
# 🔴 이 결함은 «같은 판정이 네 곳에 흩어져» 생겼다 (서명·프레임 지시·표정표·클립 표정).
#    하나로 모았으니 **모은 자리를 쓰는지**를 본다 — 다시 흩어지면 여기서 걸린다.
echo "▶ 화면 명단은 cast_here() 한 곳에서 나온다"
python3 - <<'PY'
import importlib.util, sys, os
spec = importlib.util.spec_from_file_location("sp", os.path.join(os.getcwd(), "scripts", "scene-prompt.py"))
sp = importlib.util.module_from_spec(spec); spec.loader.exec_module(sp)
bad = 0
cases = [
    ({"scene": "밀리가 혼자 앉아 있다.", "motion": ""}, ["밀리", "엄마"], ["밀리"]),
    ({"scene": "엄마가 문을 연다.", "motion": ""},      ["밀리", "엄마"], ["밀리", "엄마"]),
    ({"scene": "밀리와 토리가 논다.", "motion": ""},    ["밀리", "토리"], ["밀리", "토리"]),
    ({"scene": "빈 방.", "motion": ""},                 ["엄마"],         ["밀리"]),
    ({"scene": "복도.", "motion": "엄마가 뒤를 본다."},  ["밀리", "엄마"], ["밀리", "엄마"]),
]
for cut, who, want in cases:
    got = sp.cast_here(cut, who)
    if got != want:
        print("  ✗ cast_here(%r, %r) = %r (기대 %r)" % (cut["scene"], who, got, want)); bad += 1
if bad == 0:
    print("  ✓ cast_here 가 장면·동작만 보고 명단을 낸다 (5케이스)")
sys.exit(1 if bad else 0)
PY
if [ "$?" = "0" ]; then PASS=$((PASS+1)); else FAIL=$((FAIL+1)); fi

# 🔴 네 자리가 정말 같은 명단을 쓰는지 — 소스에서 센다. 새로 흩어지면 여기서 보인다.
echo "▶ 흩어진 사본이 남아 있지 않나"
if grep -n 'for w in _cast_here if w != "밀리"' scripts/scene-prompt.py >/dev/null; then
  echo "  ✗ 프레임 지시가 아직 faces() 를 직접 읽는다 (ADR-0145 이전 판)"; FAIL=$((FAIL+1))
else
  echo "  ✓ 프레임 지시가 파생 출연진을 직접 읽지 않는다"; PASS=$((PASS+1))
fi
if grep -n 'if k == "밀리" or k in _here' scripts/scene-prompt.py >/dev/null; then
  echo "  ✗ 클립 표정이 아직 자기만의 거르기를 한다 (ADR-0145 이전 판)"; FAIL=$((FAIL+1))
else
  echo "  ✓ 클립 표정이 별도 거르기를 하지 않는다"; PASS=$((PASS+1))
fi

# ── ⑤ 얼굴이 프레임 밖인 배우 (2026-08-31 · ADR-0149) ────────────────
# 🔴 픽스처는 **부부싸움 편 컷4 의 장면 글 그대로**다. 그 컷은 카메라를 카펫 바닥에 두고
#    문틈으로 «부모의 다리와 그림자»만 들여보낸다 — 얼굴은 벽 저쪽이다. 그런데 같은
#    브리프가 「🔴 FACES … Draw EVERY face … · the MOTHER: 말문이 막힌 얼굴」을 주문했고,
#    두 롤 다 어른이 아이 방 안에 섰다. `cuts[].face` 를 지워도 안 없어진다(파생이다).
# 🔴 **사람은 명단에 남아야 한다** — 다리와 그림자가 이 그림의 요점이다. 명단에서 빼면
#    「MILLI IS THE ONLY PERSON … no knee belonging to anyone else」가 그 다리를 금지한다.
echo "▶ 얼굴이 프레임 밖인 어른 — 부부싸움 컷4 (2롤을 버린 자리 · ADR-0149)"
C="$(mk faceoff "같은 밤. 밀리 방 안, 카펫 바닥 높이에 놓인 카메라가 방문 쪽을 본다. 밀리(짧은 빨간 곱슬머리, 연노랑 잠옷, 맨발)가 프레임 왼쪽 앞 카펫에 무릎을 세우고 앉아 문틈 옆에 얼굴을 붙이고 있다. 밀리는 오른쪽을 향한 옆얼굴이고 두 눈은 문틈 안쪽을 향해 오른쪽으로 간다. 엄마와 아빠는 이 벽 저쪽 거실에 두 걸음 떨어져 서 있다. 카메라가 카펫 바닥에 있어서 문틈으로 들어오는 것은 바닥 가까운 높이뿐이고, 두 사람의 얼굴과 몸통은 그보다 위, 벽 저쪽에 있다. 문틈 안에 들어오는 것은 셋이다 — 저쪽 거실의 노란 마룻바닥, 그 바닥을 밟고 선 두 사람의 다리 아랫부분(엄마는 맨발과 민트 원피스 자락, 아빠는 회색 실내화와 남색 바짓단), 그리고 그 발에서 이쪽으로 길게 뻗은 두 개의 검은 그림자." "밀리 손끝이 문 가장자리에 닿아 문을 반 뼘 더 밀어 열고, 카펫 위 빛 쐐기가 그만큼 넓어지면서 그 안에 누운 두 그림자가 함께 길어진다.")"
C="$(echo "$C" | tail -1)"
CE="$C/scenes/cut0.prompt.txt"; CS="$C/scenes/cut0-a.prompt.txt"; CF="$C/scenes/cut0.shift.txt"

hasnt "끝 — 프레임 밖인 엄마 얼굴을 주문하지 않는다"   "$CE" "· the MOTHER:"
hasnt "끝 — 아빠도 같다"                              "$CE" "· the FATHER:"
has   "끝 — 밀리 얼굴은 살아남는다 (요점이다)"         "$CE" "· Milli:"
has   "끝 — 어른은 «그림 속 사람»으로 남는다"          "$CE" "ARE EXACTLY: Milli, the MOTHER, the FATHER"
has   "끝 — 얼굴이 프레임 밖임을 «말한다»"             "$CE" "the MOTHER, the FATHER: THE FACE IS OUT OF FRAME"
hasnt "끝 — «필요하면 얼굴을 작게» 꼬리가 빠진다"      "$CE" "show it small and further back"
hasnt "시작 — 시작 그림도 어른 얼굴을 안 부른다"       "$CS" "· the MOTHER:"
has   "시작 — 시작 그림에도 밀리 얼굴은 있다"          "$CS" "· Milli:"
has   "시작 — 시작 그림도 부재를 말한다"               "$CS" "THE FACE IS OUT OF FRAME"
hasnt "클립 전환 — 없는 얼굴의 전환은 안 나간다"       "$CF" "the MOTHER:"
has   "클립 전환 — 밀리 전환은 남는다"                 "$CF" "Milli:"

echo "▶ 대조군 — 얼굴이 보이는 어른은 그대로 표정을 받는다 (지우기가 아니다)"
C1="$C/scenes/cut1.prompt.txt"
has   "대조군 — 엄마가 표정표에 있다"                  "$C1" "· the MOTHER:"
hasnt "대조군 — 부재 선언이 안 붙는다"                 "$C1" "THE FACE IS OUT OF FRAME"
has   "대조군 — «필요하면 작게» 꼬리가 남는다"         "$C1" "show it small and further back"

# 🔴 판정 자체를 케이스로 잡는다 — `cast_here` 와 **다른 질문**을 묻는 함수다.
echo "▶ 얼굴 명단은 face_here() 가 낸다 (cast_here 의 짝)"
python3 - <<'PY'
import importlib.util, sys, os
spec = importlib.util.spec_from_file_location("sp", os.path.join(os.getcwd(), "scripts", "scene-prompt.py"))
sp = importlib.util.module_from_spec(spec); spec.loader.exec_module(sp)
bad = 0
cases = [
    # 부부싸움 컷4 — 이름을 안 부른 부재 문장(«두 사람의 얼굴»)이 어른만 무는가
    ({"scene": "밀리는 오른쪽을 향한 옆얼굴이고 두 눈은 문틈 안쪽을 향해 간다. "
               "두 사람의 얼굴과 몸통은 그보다 위, 벽 저쪽에 있다. "
               "엄마는 맨발과 민트 원피스 자락, 아빠는 회색 실내화와 남색 바짓단.",
      "motion": ""}, ["밀리", "엄마", "아빠"], ["밀리"]),
    # 잘크는신호 — 한 문장 안에 주인과 부재가 같이 있는 표준 표기
    ({"scene": "화면 오른쪽 앞쪽에 엄마의 어깨와 팔 한쪽만 걸쳐 들어와 있다 — 얼굴은 보이지 않는다. "
               "밀리가 화면 한가운데 서서 두 팔을 벌린다.", "motion": ""},
     ["밀리", "엄마"], ["밀리"]),
    # 또읽어줘 컷5 — 사람이 통째로 밖이면 얼굴도 밖이다 (아이도 예외가 아니다)
    ({"scene": "엄마 단독 클로즈업 — 밀리는 프레임 밖이다.", "motion": ""},
     ["밀리", "엄마"], ["엄마"]),
    # 대조군 ① 시선은 부재가 아니다 — 「프레임 밖을 본다」로 얼굴을 지우면 안 된다
    ({"scene": "엄마가 걸음을 멈추고 놀란 눈이 프레임 밖 아래를 향한다. 밀리가 옆에 선다.",
      "motion": ""}, ["밀리", "엄마"], ["밀리", "엄마"]),
    # 대조군 ② 부재는 «그 문장이 부른 사람»만 문다 — 옆에 선 어른은 얼굴을 지킨다
    ({"scene": "엄마의 얼굴과 머리는 프레임 밖이다. 아빠는 문가에서 웃는 얼굴로 서 있다.",
      "motion": ""}, ["밀리", "엄마", "아빠"], ["밀리", "아빠"]),
    # 대조군 ③ 아무 말이 없으면 전원이 얼굴을 받는다 (기본값을 안 뒤집는다)
    ({"scene": "밤 복도. 엄마가 문 손잡이를 잡고 서 있고 밀리가 앞쪽에 앉아 있다.",
      "motion": ""}, ["밀리", "엄마"], ["밀리", "엄마"]),
]
for cut, who, want in cases:
    got = sp.face_here(cut, who)
    if got != want:
        print("  ✗ face_here(%r…, %r) = %r (기대 %r)" % (cut["scene"][:20], who, got, want)); bad += 1
if bad == 0:
    print("  ✓ face_here 가 사람마다 «얼굴이 보이나»를 가른다 (6케이스)")
sys.exit(1 if bad else 0)
PY
if [ "$?" = "0" ]; then PASS=$((PASS+1)); else FAIL=$((FAIL+1)); fi

echo "▶ 시작 프롬프트가 «자세를 되감아라»와 «같은 자세»를 같이 말하지 않는가 (2026-09-01)"
python3 - <<'PY2'
import importlib.util, os, sys
spec = importlib.util.spec_from_file_location("sp", os.path.join(os.getcwd(), "scripts", "scene-prompt.py"))
sp = importlib.util.module_from_spec(spec); spec.loader.exec_module(sp)
bad = 0
# 🔴 왜 있나: `SAME` 꼬리가 무조건 「same pose, same shoulders」였다. `{diff}` 가 바로 위에서
#    「POSITIONS must visibly differ」라고 말해도 마지막 줄이 그걸 덮었고, 그래서 시작·끝이
#    쌍둥이로 나왔다 — Kling 이 보간할 게 없어 컷당 7.5크레딧이 «안 움직이는 5초»가 됐다.
#    1229행 주석이 2026-08-27 에 이미 진단한 병인데, 지시만 심고 취소하는 줄을 안 지워
#    2026-09-01 까지 살아 있었다 (CLAUDE.md §9 «안 터지고 조용히 틀리는» 자리).
moved = sp.SAME.format(frame="F", stage="S", style="X",
                       diff="…Their POSITIONS must visibly differ from the reference…",
                       hold=sp.HOLD_MOVED)
still = sp.SAME.format(frame="F", stage="S", style="X", diff="…얼굴만…", hold=sp.HOLD_STILL)
if "same pose" in moved.lower():
    print("  ✗ 되감는 갈래에 «same pose» 가 남아 있다 — 위의 지시를 스스로 취소한다"); bad += 1
if "same shoulders" in moved.lower():
    print("  ✗ 되감는 갈래에 «same shoulders» 가 남아 있다"); bad += 1
if "pose" not in moved.lower():
    print("  ✗ 되감는 갈래가 자세를 아예 말하지 않는다 — 무엇이 달라야 하는지 안 알려준다"); bad += 1
if "same pose" not in still.lower():
    print("  ✗ 안 되감는 갈래는 «same pose» 를 지켜야 한다 (얼굴만 다른 컷의 일관성)"); bad += 1
# 🔴 K78 — 되감기가 «이름 불린 사람»에게만 걸리는가 (2026-09-02).
#    초판은 모든 인물의 자세를 되감아서, 미워 컷3 에서 **엄마 고개까지** 되감겼다
#    (motion 은 밀리만 말했다). 끝 그림은 엄마가 등을 보이므로 클립이 «외면»이 된다.
for need in ("ONLY the person the director's note names",
             "if the note does not name them, they did not move",
             "shown from behind here too"):
    if need not in moved:
        print("  \u2717 되감는 갈래에 «%s» 가 없다 — 안 움직인 사람까지 되감긴다" % need); bad += 1
if "ONLY the person" in still:
    print("  \u2717 고정 갈래에 이름 제한이 붙었다 — 거기는 아무도 안 움직인다"); bad += 1
if bad == 0:
    print("  ✓ 움직임이 있는 컷은 자세를 되감고, 없는 컷은 자세를 지킨다")
    print("  ✓ 되감기는 대본이 이름을 부른 사람에게만 걸린다 (K78)")
sys.exit(1 if bad else 0)
PY2
if [ "$?" = "0" ]; then PASS=$((PASS+1)); else FAIL=$((FAIL+1)); fi

echo "▶ 컷 하나에 그림 하나 — 시작 프롬프트는 부를 때만 (ADR-0199)"
# 🔴 왜 이 시험이냐: `gen-scenes.sh` 는 대본이 아니라 **프롬프트 파일**을 보고 굽는다.
#    그래서 「대본에서 껐는데 옛 -a 프롬프트가 남아 있다」는 곧 **안 쓰는 그림을 계속
#    굽는다**가 된다. 2026-08-26 에 정확히 그 형태로 $0.13 을 태웠다(고아 프롬프트).
D="$(mk one_image "밤 아이 방. 밀리가 문 앞에 앉아 있다." "밀리가 고개를 든다.")"
OUT="$(python3 - "$D" <<'PY2'
import json, os, subprocess, sys
d = sys.argv[1]
sb = os.path.join(d, "storyboard.json")
j = json.load(open(sb, encoding="utf-8"))
# 픽스처는 둘 다 켜져 있다 — 하나를 끄고 다시 돌린다
j["cuts"][0]["startImg"] = False
json.dump(j, open(sb, "w", encoding="utf-8"), ensure_ascii=False)
r = subprocess.run(["python3", "scripts/scene-prompt.py", d],
                   capture_output=True, text=True)
sc = os.path.join(d, "scenes")
print("END0", os.path.exists(os.path.join(sc, "cut0.prompt.txt")))
print("START0", os.path.exists(os.path.join(sc, "cut0-a.prompt.txt")))
print("START1", os.path.exists(os.path.join(sc, "cut1-a.prompt.txt")))
print("SAID", "옛 시작 프롬프트 삭제" in r.stdout)
PY2
)"
t2() { if echo "$OUT" | grep -q "^$1\$"; then echo "  ✓ $2"; PASS=$((PASS+1));
       else echo "  ✗ $2 — 받음: $(echo "$OUT" | tr '\n' ' ')"; FAIL=$((FAIL+1)); fi; }
t2 "END0 True"   "끈 컷도 끝 프롬프트는 그대로 쓴다"
t2 "START0 False" "끈 컷의 시작 프롬프트는 **지운다** (안 지우면 계속 굽는다)"
t2 "START1 True"  "켠 컷은 시작 프롬프트가 그대로 나온다 (손잡이가 산다)"
t2 "SAID True"    "지웠다고 **말한다** — 조용히 사라지지 않는다"

# ── `--cut N` 은 **그 컷만** 건드린다 (2026-09-03) ─────────────────────────
#    🔴 실측 사고: `--cut 1` 한 번에 컷0·컷2 의 prompt·shift 파일이 **«고아»로 지워졌다.**
#    아래 고아 청소가 `rows` 를 「대본에 있는 컷 전부」로 읽는데, `--cut` 이 걸리면
#    `rows` 에 그 컷 하나만 남기 때문이다. 커밋돼 있어서 되살렸을 뿐이다.
OUT="$(python3 - <<'PY3'
import json, os, subprocess, tempfile
d = tempfile.mkdtemp()
sb = {"meta": {"style": "flat", "speaker": "child", "title": "ㄱ//ㄴ"},
      "cuts": [{"n": i, "kind": "scene", "vo": ["줄%d" % i], "sec": 2.0,
                "scene": "밀리가 방에 앉아 있다.", "shot": "two",
                "face": {"밀리": "입을 다물고 눈썹이 수평이다."},
                "emotion": "평온", "who": ["밀리"], "motion": "밀리가 고개를 돌린다."}
               for i in range(3)]}
os.makedirs(os.path.join(d, "scenes"), exist_ok=True)
json.dump(sb, open(os.path.join(d, "storyboard.json"), "w", encoding="utf-8"), ensure_ascii=False)
subprocess.run(["python3", "scripts/scene-prompt.py", d], capture_output=True, text=True)
sc = os.path.join(d, "scenes")
before = sorted(os.path.basename(f) for f in os.listdir(sc) if f.endswith(".txt"))
subprocess.run(["python3", "scripts/scene-prompt.py", d, "--cut", "1"], capture_output=True, text=True)
after = sorted(os.path.basename(f) for f in os.listdir(sc) if f.endswith(".txt"))
print("KEPT", before == after)
print("LOST", [f for f in before if f not in after])
PY3
)"
t2 "KEPT True" "\`--cut N\` 이 다른 컷의 프롬프트를 안 지운다"

echo

# 🔴 **배우 묘사는 `brand/cast.json` 에서만 온다** (2026-10-01 신설)
#    왜: 같은 배우를 편마다 손으로 다시 적어서 묘사가 갈렸다 — 전수 실측에서 엄마가
#    4가지(노란가디건 52편 · 베이지니트 5 · 옷 없음 7), 밀리가 4가지였다. 그리고 두 묘사가
#    한 프롬프트에 같이 들어가면 모델이 흘린다(엄마가 시트에 없는 분홍 앞치마로 나왔다).
echo "▶ 배우 묘사를 cast.json 것으로 갈아 끼운다"
CAST_OUT="$(python3 - <<'CASTPY' 2>&1
import importlib.util as u, sys
spec = u.spec_from_file_location("sp", "scripts/scene-prompt.py")
m = u.module_from_spec(spec); sys.argv = ["scene-prompt.py"]
try: spec.loader.exec_module(m)
except SystemExit: pass
old = ("밀리(짧은 빨간 뽀글머리) — 편 내내 같다. 엄마(갈색 웨이브, 베이지 니트, 긴 치마) "
       "— 편 내내 같다. 소품: 물컵 · 엄마 가방(의자 등받이에 걸림).")
out = m._cast_override(old)
print("OLD_GONE", "베이지 니트" not in out)
print("NEW_IN", "물방울 앞치마" in out)
print("PROPS_KEPT", "물컵" in out and "엄마 가방" in out)
plain = "밀리는 한 짝만 신었다. 식탁에 빵 접시."
print("UNTOUCHED", m._cast_override(plain) == plain)
m._CAST_JSON = {}
print("NO_LEDGER_KEEPS", m._cast_override(old) == old)
CASTPY
)"
castchk() {
  if echo "$CAST_OUT" | grep -qF "$2"; then echo "  ✓ $1"; PASS=$((PASS+1))
  else echo "  ✗ $1 — 받음: $(echo "$CAST_OUT" | grep "${2%% *}" || echo 없음)"; FAIL=$((FAIL+1)); fi
}
castchk "편이 적은 옛 묘사가 사라진다"       "OLD_GONE True"
castchk "cast.json 의 묘사가 들어간다"       "NEW_IN True"
castchk "소품(물컵·가방)은 안 걷는다"         "PROPS_KEPT True"
castchk "배우를 안 적은 편은 손대지 않는다"    "UNTOUCHED True"
castchk "원장을 못 읽으면 편 것을 그대로 쓴다" "NO_LEDGER_KEEPS True"

echo "합계: 통과 $PASS · 실패 $FAIL"
[ "$FAIL" = "0" ] || { echo "❌ 실패 있음"; exit 1; }
echo "✅ 전부 통과"

