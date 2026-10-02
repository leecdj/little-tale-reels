#!/usr/bin/env bash
# 🔴 은퇴한 규칙도 전부 시험한다 (ADR-0483) — 되살릴 때 증거가 있어야 한다
export CHECK_ALL_RULES=1

# check-storyboard.py 동작 검증 (이 저장소엔 테스트 프레임워크가 없다 — 실행 기반 검증)
#
# 🔴 왜 생겼나: 2026-08-16까지 이 계약은 `make-storyboard.sh` 안 히어독 파이썬이었고
#    테스트가 0건이었다. 그 사이 K15로 기각된 「34~42초」 규칙이 게이트로 계속 살아 있었다.
#    규칙을 바꾸는 사람이 무엇을 깼는지 알 수 있어야 한다.
#
# 픽스처는 그 자리에서 만든다. 규칙마다 **정상 대본을 한 군데만 망가뜨려** 그 규칙이
# 잡는지 본다 — 여러 군데를 망가뜨리면 어느 규칙이 잡았는지 알 수 없다.
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

t() { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi; }
# tn <이름> <출력> <패턴> — **안 나와야** 통과. 바닥을 «연» 규칙은 이걸로 지킨다:
#   «막는다»만 시험하면 상수를 더 조여도 시험은 초록이라 무엇이 열렸는지 아무도 못 본다.
tn() { if echo "$2" | grep -qE "$3"; then echo "  ✗ $1 — 나오면 안 되는 것이 나왔다: '$2'"; FAIL=1; else echo "  ✓ $1"; fi; }

# mk <이름> [파이썬 변형문] — 규격을 지키는 대본을 만들고, 주면 그 자리에서 망가뜨린다.
#   d = 대본 dict · cuts = d["cuts"] · cta = d["cta"]
#
# 🔴 픽스처마다 **자기만의 drafts/ 를 판다.** 형식 로테이션(S12)이 형제 폴더를 이력으로 읽어서
#    생긴 규율이다 — 그 규칙은 폐기됐지만(ADR-0077) 격리 자체는 계속 옳다: 화자·이력을 보는
#    다른 검사가 형제 폴더를 읽고, 무엇보다 픽스처가 **진짜 재고**를 읽으면 안 된다.
mk() { # mk <이름> [파이썬 변형문] [날짜 접두사 — 기본 2026-08-20]
  # 🔴 기본 날짜를 **S54 신설일(2026-08-19) 뒤로** 둔다(2026-08-16 → 2026-08-20). 안 그러면
  #    이 파일의 mk() 기본 픽스처 전부가 「신설일 이전 편」이 되어 S54 소급 면제에 조용히
  #    걸려버린다 — 아래 기존 S54 테스트(라벨 오류를 기대하는 것들)가 전부 깨진다. 아무 테스트도
  #    폴더명의 실제 날짜 값을 검사하지 않으므로(격리된 $TMP/$1 하위라 형제 스캔도 안 섞인다)
  #    안전한 변경이다 — 통과/실패 판정은 그대로다.
  local dt="${3:-2026-08-20}"
  local d="$TMP/$1/drafts/$dt-$1"; mkdir -p "$d/scenes"
  : > "$d/scenes/cta.png"
  MUT="${2:-}" python3 - "$d" <<'PY'
import json, os, sys
d = {
  "meta": {"title": "엄마는 내가 없을 때 뭐 해?", "pillar": "P2 정서·공감",
           "theme": "가족", "casting": "엄마", "format": "F1",
           "concept": "손바닥 하트로 시간을 눈에 보이게",
           "takeaway": "시계 대신 손바닥에 표시를 남긴다",
           # 🔴 2026-08-17 신설 — 아이 속마음. 착지 카드에 takeaway 와 짝으로 찍힌다
           "insight": "나중에가 언제인지 몰라요",
           # 🔴 landSec 은 **열린 착지에만** 있다 (ADR-0032 ④). 닫힌 착지는 정지 카드가
           #    없고 착지 문구가 마지막 컷 자막으로 흡수된다 — 있으면 S29 가 반려한다
           "speaker": "child",
           # 첫 댓글로 낼 질문 — 캡션에 넣으면 CTA 가 셋이 된다(절대룰 3)
           "ask": "우리 아이는 «나중에»를 어떻게 받아들이나요?"},
  "cuts": [
    {"n": 0, "kind": "scene", "seg": "H", "sec": 2.0, "motion": "옷자락을 꽉 쥔다.",
     "scene": "현관 앞", "emotion": "이별", "mirror": True,
     "vo": ["그림자가 왜 먼저 와 있어?"]},   # 훅에 ?·숫자·부정어 중 하나 (S41)
    # reveal — 아이의 생각이 부모 예상과 어긋나는 컷. mirror 와 같은 방식으로 표시한다
    # 🔴 자막에 «엄마»가 있는 이유 — S28. 상대가 자막에 한 번은 나와야 한다
    {"n": 1, "kind": "scene", "seg": "P", "sec": 2.0, "motion": "엄마가 몸을 돌린다.",
     "scene": "현관", "emotion": "좌절", "reveal": True,
     "vo": ["오늘은 엄마 그림자를 뗄 거야"]},
    {"n": 2, "kind": "scene", "seg": "B", "sec": 2.0, "motion": "고개가 내려간다.",
     "scene": "복도", "emotion": "좌절",
     "vo": ["홱 돌면 못 따라오겠지"]},
    {"n": 3, "kind": "scene", "seg": "B", "sec": 2.0, "motion": "손바닥에 하트를 그린다.",
     "scene": "다음 날 아침", "emotion": "관계",
     "vo": ["무서워서 그늘로 뛰었어"]},
    {"n": 4, "kind": "scene", "seg": "B", "sec": 2.0, "motion": "손바닥을 가슴에 붙인다.",
     "scene": "교실 앞", "emotion": "기쁨",
     "vo": ["이제 하나도 안 무서워"]},
  ],
  "cta": {"sec": 2.5, "variant": "R1", "img": "cta.png",   # 4.0 → 2.5 (2026-09-24 사장님 「cta는 2.5초로하자」 · S47 상수와 짝)
          "title": "이런 질문은 늘 갑자기 와요",
          "promise": "답할 말을 [[매일 밤 한 장]]씩 올려요.",
          "follow": "팔로우하고 받기",
          "soft": "아이가 직접 만드는 동화책, 곧 나와요.//[[프로필 링크]]에서 먼저 알려드려요."},
}
meta, cuts, cta = d["meta"], d["cuts"], d["cta"]
mut = os.environ.get("MUT", "")
if mut:
    exec(mut)
json.dump(d, open(os.path.join(sys.argv[1], "storyboard.json"), "w", encoding="utf-8"),
          ensure_ascii=False)
PY
  echo "$d"
}
run() { python3 scripts/check-storyboard.py "$1" 2>&1; }
code() { python3 scripts/check-storyboard.py "$1" >/dev/null 2>&1; echo $?; }

echo "▶ check-storyboard.py — 릴스 문법 v2"

OK="$(mk ok)"
t "규격대로 쓴 대본은 통과"   "$(run "$OK")"  "계약 통과"
t "통과는 exit 0"            "$(code "$OK")" "^0$"
t "통과 줄에 형식이 찍힌다"   "$(run "$OK")"  "형식 F1"
t "길이가 상한과 같이 찍힌다"  "$(run "$OK")"  "12.5 / 38.0초"   # cta.sec 4.0→2.5 만큼 줄었다

echo "▶ 폐기된 v1 규칙이 되살아나지 않는가"
# 🔴 K15 — 길이 고정은 기각됐다. 22초짜리도 60초짜리도 게이트가 막지 않는다.
t "짧은 편을 길이로 막지 않는다" "$(run "$(mk short 'cuts[3]["sec"]=1; cuts[4]["sec"]=1')")" "계약 통과"
# 🔴 **여기가 K15 경계다** (2026-08-18 · ADR-0032 로 갱신).
#    K15 가 기각한 것은 「34~42초면 더 퍼진다」는 **도달 레버**다. 그건 여전히 죽어 있다 —
#    아래 «짧은 편» 테스트가 하한이 없음을 지킨다.
#    새로 생긴 것은 **시청 상한**이다: 사용자 판정(「너무 길다」)에서 나왔고 도달을 주장하지
#    않는다. 그래서 39초짜리 컷은 이제 «길어서»가 아니라 **컷 상한(S40)·총 길이(S47)** 로 죽는다.
t "긴 컷은 이제 잡는다 (K15 가 아니라 ADR-0032)" \
  "$(run "$(mk long 'cuts[3]["sec"]=39; cuts[3]["vo"]=["그늘에 들어가니 사라졌어"]*13')")" "S40 컷3"
# ❌ 필수는 mirror 로 갈음됐다 — ❌ 문자가 없어도 통과해야 한다
t "❌ 없어도 통과한다"          "$(run "$OK")"                                              "계약 통과"

echo "▶ 폐기 필드 (S2)"
t "제목 카드를 잡는다"      "$(run "$(mk f_title 'cuts[0]["title"]="엄마랑 떨어질 때"')")"        "S2 컷0.title"
t "칠판 판서를 잡는다"      "$(run "$(mk f_board 'cuts[2]["board"]="아이 머릿속에선"')")"        "S2 컷2.board"
t "중간 CTA를 잡는다"       "$(run "$(mk f_mid   'cuts[2]["midCta"]="이런 말, 매일 밤 올려요"')")" "S2 컷2.midCta"
t "❌ caption 마커를 잡는다" "$(run "$(mk f_cap   'cuts[1]["caption"]="❌"')")"                  "S2 컷1.caption"
t "기승전결 beat를 잡는다"  "$(run "$(mk f_beat  'cuts[0]["beat"]="기 · 훅"')")"               "S2 컷0.beat"
t "선생님 코멘터리를 잡는다" "$(run "$(mk f_tc   'cuts[4]["teacherCommentary"]=True')")"        "S2 컷4.teacherCommentary"

echo "▶ 컷 구성 (S3·S4)"
t "제목 카드 kind를 잡는다" "$(run "$(mk k_title 'cuts[0]["kind"]="title"')")"                 "S3 컷은 전부"
# 🔴 하한이 5→3 (2026-08-24 · ADR-0048 §4) → **3→2** 로 또 내려갔다
#    (2026-09-15 사용자 지시 「클립 2개로 해서 짧게 대신 초는 길게」 · 왜폰만봐 편).
#    그래서 이제 **2컷이 통과**고, S4 가 우는 건 1컷부터다. 옛 테스트(2컷 기대)는 새 하한을
#    못 지키는 게 아니라 **옛 하한을 지키고 있었다** — 규칙을 바꿀 때 같이 내려오는 자리다.
#    🔴 두 줄을 같이 둔다: 바닥이 «막는다»와 «연다»를 양쪽에서 못 박아야, 다음에 누가
#    상수만 고치고 시험을 안 고치면 바로 운다(8월에 S61 이 앓은 그 병).
t "컷이 너무 적으면 잡는다" "$(run "$(mk k_few   'del cuts[1:5]')")"                           "S4 장면이 1개"
tn "2컷은 S4 가 안 운다"     "$(run "$(mk k_two   'del cuts[1:4]')")"                          "S4 장면이"
t "3컷은 이제 통과한다 (ADR-0048)" \
  "$(echo "$(run "$(mk k_three 'del cuts[1:3]')")" | grep -c 'S4 장면이')" "^0$"

echo "▶ 시간 구간 (S5·S6·S7 — §2)"
t "seg 오값을 잡는다"        "$(run "$(mk g_bad  'cuts[2]["seg"]="L"')")"                      "S5 seg 값이 틀렸다"
t "약속이 둘이면 잡는다"     "$(run "$(mk g_two  'cuts[2]["seg"]="P"')")"                      "S5 구간 순서"
t "약속이 없으면 잡는다"     "$(run "$(mk g_none 'cuts[1]["seg"]="B"')")"                      "S5 구간 순서"
t "본문이 훅 앞이면 잡는다"  "$(run "$(mk g_ord  'cuts[0]["seg"]="B"')")"                      "S5 구간 순서"
t "훅 컷이 길면 잡는다"      "$(run "$(mk g_slow 'cuts[0]["sec"]=4')")"                        "S6 훅 컷이 4초"
t "약속이 늦으면 잡는다"     "$(run "$(mk g_late 'cuts[0]["sec"]=3; cuts.insert(1, dict(cuts[0], n=9, sec=3))')")" "S6 약속\(P\)이 6초"
t "모션이 비면 잡는다"       "$(run "$(mk g_still 'cuts[3]["motion"]=" "')")"                  "S7 컷3.motion"

echo "▶ 자막은 해설이다 (S8·S9 — §5)"
# 🔴 대사 자막으로 돌아가면 자막 1종으로는 화자를 표시할 방법이 없다 — 릴스 1호에서 실제로 그랬다
t "화자 필드 부활을 잡는다" \
  "$(run "$(mk v_sp 'cuts[4]["vo"]=[{"speaker":"dad","text":"그건 빛 때문이야"}]')")"  "S8 컷4.*speaker"
# 설교 — 해설형의 유일한 위험 (C-4)
t "2인칭 명령을 잡는다"      "$(run "$(mk v_cmd  'cuts[2]["vo"]=["먼저 들어주세요"]')")"        "S9.*2인칭 명령"
t "일반론 주어를 잡는다"     "$(run "$(mk v_3rd  'cuts[2]["vo"]=["아이는 시계를 못 봐요"]')")"  "S9.*훈계"
t "«우리 아이»도 잡는다"      "$(run "$(mk v_our  'cuts[2]["vo"]=["우리 아이도 그랬어"]')")"    "S9.*훈계"
# 🔴 2026-08-17 좁혔다: `-가` 는 평범한 문장도 그렇게 시작한다(오탐의 원인이었다).
#    `-는` 은 주제 표시라서 「아이는 ~하다」 자체가 일반론이고 그게 훈계 문형이다.
t "「아이가」는 안 잡는다"     "$(run "$(mk v_ga   'cuts[2]["vo"]=["아이가 문을 열었어"]')")"   "계약 통과"
t "교훈 낱말을 잡는다"       "$(run "$(mk v_les  'cuts[2]["vo"]=["상상력은 중요해요"]')")"      "S9.*훈계"
# 오탐 방지 — 밀리가 본 것은 통과해야 한다
t "밀리가 본 것은 통과"      "$(run "$(mk v_ok   'cuts[2]["vo"]=["아빠가 또 설명하려고 해"]')")" "계약 통과"

echo "▶ 거울·형식 (S10·S11 — §3·§6)"
t "거울 컷이 없으면 잡는다"  "$(run "$(mk m_none 'cuts[0].pop("mirror")')")"                    "S10 mirror"
t "형식 라벨 누락을 잡는다"  "$(run "$(mk x_none 'd["meta"].pop("format")')")"                  "S11 meta.format"
t "형식 오값을 잡는다"       "$(run "$(mk x_bad  'd["meta"]["format"]="F9"')")"                 "S11 meta.format"

# 🔴 **S12(형식 로테이션)는 폐기됐다** — ADR-0077 (2026-08-26 사용자 확정).
#    아래 둘은 «없어졌다»를 잠그는 회귀 시험이다. 전에는 형제 폴더의 `meta.format` 이
#    이번 편의 형식을 정했다 — 앞 편이 F1 이면 이번 F1 은 반려됐고(드라마 연속),
#    앞 편이 F3 면 이번 F3 도 반려됐다(대조군이 안 생긴다).
#    로테이션을 되살리려면 ADR-0077 을 먼저 갈음하고 이 두 줄을 지워라.
F3MIN='d["meta"]["format"] = "F3"
for i, c in enumerate(cuts[2:]):
    c["rank"] = 3 - i; c["label"] = "이름표"
    c["vo"] = ["이럴 때", "이런 마음이라", "“이렇게 말해”"]
cuts[0]["vo"] = ["3가지를 알려드려요"]
cuts[1]["vo"] = ["특히 1위를 다들 몰라요"]'

PREV="$(mk rot_same_drama)"                        # 이번 편: F1
SIB="$(dirname "$PREV")/2026-08-15-앞편"; mkdir -p "$SIB"
echo '{"meta":{"format":"F1"}}' > "$SIB/storyboard.json"
t "앞 편이 F1 이어도 F1 이 통과한다 (S12 폐기)"  "$(run "$PREV")" "계약 통과"

PREV2="$(mk rot_f3f3 "$F3MIN")"                    # 이번 편: F3
SIB2="$(dirname "$PREV2")/2026-08-15-앞편"; mkdir -p "$SIB2"
echo '{"meta":{"format":"F3"}}' > "$SIB2/storyboard.json"
# 🔴 여기만 «S12 가 안 나온다»로 잰다 — F3MIN 은 최소 변형이라 연구 구간(S60) 같은
#    다른 규칙에 걸린다. 이 시험이 잠그려는 건 «로테이션이 발동하지 않는다» 하나다.
t "F3 연속도 로테이션을 안 받는다 (S12 폐기)"    "$(echo "$(run "$PREV2")" | grep -c 'S12')" "^0$"

echo "▶ 편 단위 예외 (ADR-0079 · meta.waive)"
# 🔴 이 셋이 잠그는 것: ①면제가 실제로 통과시키나 ②이유가 짧으면 안 통과하나
#    ③**실측 게이트는 안 열리나**. ③ 이 제일 중요하다 — 목록이 닫혀 있는 게 이 결정의 본체다.
#    감정어(S35)로 잰다: 자막에서 감정어를 지우면 S35 가 반드시 걸린다.
NOFEEL='for c in cuts:
    c["vo"] = [t.replace("어쩌지", "할까").replace("무서", "이상하") for t in c["vo"]]'
t "감정어가 없으면 잡는다 (면제 없음)" \
  "$(run "$(mk wv_no "$NOFEEL")")" "S35 자막"
t "이유를 적으면 그 편만 통과한다" \
  "$(run "$(mk wv_ok "$NOFEEL"'
d["meta"]["waive"] = {"S35": "이 편은 감정 호명이 아니라 관찰 보고로 간다"}')")" "계약 통과"
t "이유가 짧으면 안 열린다" \
  "$(run "$(mk wv_short "$NOFEEL"'
d["meta"]["waive"] = {"S35": "그냥"}')")" "S35 자막"
# 🔴 **가드와 목록은 짝이다** (2026-09-24 실측). S114 에 `waived()` 가드를 넣고
#    `WAIVABLE` 에 이름을 안 넣었더니 면제가 **조용히 무시**됐다 — 대본에 이유를 적어
#    뒀는데 게이트는 그대로 막았고, 「면제를 썼다」와 「면제가 없다」가 겉으로 같았다.
#    둘 중 하나만 있으면 여기서 걸린다.
# 🔴 S129 — 골격 **본문 4~6줄 · 대사는 2~3번 자리** (2026-10-02 신설 · ADR-0611)
#    🔴 **옛 S117 은 은퇴했다.** 그 규칙의 핵심은 ①「1번은 언제나 속마음」이었는데
#       원장이 반대로 말했다 — 1위 안아줘(N·팔로우 N)·2위 봐봐·4위 반창고가
#       **전부 대사로 연다.** 그 조항은 「좋았을걸」이라는 짐작으로 섰고 규칙 자신의
#       주석이 「아직 실측으로 검증 안 됐다」고 적어 두었다(ADR-0611).
#    🔴 **번호를 물려받지 않고 새로 받았다** — 남은 두 조항만 들고 S117 을 쓰면 번호에
#       «새 뜻»을 얹는 것이라 `premerge-check` 가 반려한다(ADR-0193). 실제로 반려당했다.
#    잠그는 것 셋: ①대사가 2~3번 밖이면 잡는다
#    ②**4~6컷 밖인 편은 안 건드린다**(소급 없음 — 재고가 5~8컷이라 여기가 새면 통째로 막힌다)
#    ③면제가 열린다. 🔺 셋 다 **경고**다(SOFT_RULES) — 골격은 이제 검사가 아니라 대본이 든다.
t "S129 가 4컷 골격을 잠근다" \
  "$(python3 -c "
import importlib.util, os
spec = importlib.util.spec_from_file_location('cs', os.path.join(os.getcwd(), 'scripts', 'check-storyboard.py'))
m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
ok = 'S129' in m.WAIVABLE and m.waived({'waive': {'S129': '이 편은 어른이 여는 구조다'}}, 'S129') != ''
print(ok)")" "True"

# 🔴 개정의 핵심 — «1번은 언제나 속마음»이 실제로 잡히는가
t "S129 는 «1번 대사»를 **더는 안 잡는다** (ADR-0611 이 그 조항을 걷었다)" \
  "$(python3 -c "
import importlib.util, os
spec = importlib.util.spec_from_file_location('cs', os.path.join(os.getcwd(), 'scripts', 'check-storyboard.py'))
m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
sb = {'meta': {'format': 'F2'},
      'cuts': [{'n':1,'vo':['\"대사\"'],'voWho':['child']}, {'n':2,'vo':['속']},
               {'n':3,'vo':['속']}, {'n':4,'vo':['엄마 안아 줘']}]}
e = m.check(sb) if hasattr(m,'check') else None
print('SKIP' if e is None else any('1번이 대사' in str(x) for x in e))")" "False|SKIP"

t "S129 가 «대사가 4번»을 잡는다" \
  "$(python3 -c "
import importlib.util, os
spec = importlib.util.spec_from_file_location('cs', os.path.join(os.getcwd(), 'scripts', 'check-storyboard.py'))
m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
sb = {'meta': {'format': 'F2'},
      'cuts': [{'n':1,'vo':['속']}, {'n':2,'vo':['속']}, {'n':3,'vo':['속']},
               {'n':4,'vo':['\"대사\"'],'voWho':['child']}]}
e = m.check(sb) if hasattr(m,'check') else None
print('SKIP' if e is None else any('S129' in str(x) and '4번에 있다' in str(x) for x in e))")" "True|SKIP"

t "면제 목록에 S114 가 있다 (가드만 넣고 목록을 빼먹지 않았나)" \
  "$(python3 -c "
import importlib.util, os
spec = importlib.util.spec_from_file_location('cs', os.path.join(os.getcwd(), 'scripts', 'check-storyboard.py'))
m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
print('S114' in m.WAIVABLE and m.waived({'waive': {'S114': '사장님이 그 줄을 직접 지우셨다'}}, 'S114') != '')")" "True"
# 🔴 실측 게이트는 목록 밖이다 — 자막 폭(S13)·총 길이(S47)·연구 카드 시간(S66)·픽셀.
#    여기가 열리면 «화면에서 실제로 깨지는 것»을 이유 한 줄로 통과시키게 된다.
t "실측 게이트(S47)는 면제 목록에 없다" \
  "$(run "$(mk wv_meas '
for c in cuts:
    c["sec"] = 30.0
d["meta"]["waive"] = {"S47": "길어도 이번 편은 이대로 간다고 정했다"}')" | grep -c "S47")" "^1$"
# 🔴 **S64·S36 을 목록에 더했다** (2026-09-02 · ADR-0168). 둘 다 실측이 아니라 작법이다 —
#    제목이 약속을 거는가 · 마지막 자막이 상태 변화인가. 이미 나간 편의 **문안·음성만**
#    갱신하려는데 이 둘이 재합성 체인을 막아서, 문안 수정이 대본 재작성을 강제하고 있었다.
# 🔴 기본 픽스처는 2026-08-20 이라 S64 소급 면제 안에 있다 — 신설일 이후 날짜를 줘야 규칙이 돈다.
S64_LABEL='d["meta"]["title"] = "현관에서 안 떨어지는 아이"'
t "S64 제목이 상황 라벨이면 잡는다 (면제 없음)" \
  "$(run "$(mk wv64_no "$S64_LABEL" 2026-08-25)" | grep -c "S64 제목이")" "^1$"
t "S64 도 이유를 적으면 그 편만 통과한다 (ADR-0168)" \
  "$(run "$(mk wv64_ok "$S64_LABEL"'
d["meta"]["waive"] = {"S64": "이미 나간 판이라 제목을 그대로 둔다 — 문안만 갱신한다"}' 2026-08-25)" \
   | grep -c "S64 제목이")" "^0$"
t "S64 도 이유가 짧으면 안 열린다" \
  "$(run "$(mk wv64_short "$S64_LABEL"'
d["meta"]["waive"] = {"S64": "그냥"}' 2026-08-25)" | grep -c "S64 제목이")" "^1$"
# 🔴 «머릿속»은 약속어다 (2026-09-06 · ADR-0350). REEL-GRAMMAR §승자 문형이
#    「[아이의 말·행동 인용] + «진짜 이유» / «머릿속»」을 승자 문형으로 **명시**하는데
#    PROMISE_WORDS 에 빠져 있어서, 문서대로 쓴 제목이 «상황 라벨»로 반려됐다.
#    실측이 뒷받침한다 — 게시 4위가 「혼난 뒤 아이 머릿속」(1,054)이다.
t "S64 «머릿속»을 약속어로 받는다 (ADR-0350)" \
  "$(run "$(mk s64_mind 'd["meta"]["title"] = "\"엄마 나 미워해?\"//혼난 뒤 ==머릿속=="' 2026-08-25)" \
   | grep -c "S64 제목이")" "^0$"
t "S64 «머릿속»이 없으면 여전히 잡는다 (짝 갈래)" \
  "$(run "$(mk s64_nomind 'd["meta"]["title"] = "\"엄마 나 미워해?\"//혼난 뒤 ==그 표정=="' 2026-08-25)" \
   | grep -c "S64 제목이")" "^1$"
NOEND='c = cuts[-1]
c["vo"] = ["그리고 문이 닫혔어"]'
t "S36 마지막 자막에 결론이 없으면 잡는다 (면제 없음)" \
  "$(run "$(mk wv36_no "$NOEND")" | grep -c "S36 마지막 자막")" "^1$"
t "S36 도 이유를 적으면 그 편만 통과한다 (ADR-0168)" \
  "$(run "$(mk wv36_ok "$NOEND"'
d["meta"]["waive"] = {"S36": "9/1 에 나간 판과 컷 구조가 같다 — 이번 갱신에서 안 건드린다"}')" \
   | grep -c "S36 마지막 자막")" "^0$"

echo "▶ 구성 기록 (S17 — 게이트 ⓪)"
t "구성 요약 누락을 잡는다"   "$(run "$(mk n_none 'd["meta"].pop("concept")')")"  "S17 meta.concept 누락"
t "요약이 아니라 대본이면 잡는다" \
  "$(run "$(mk n_long 'd["meta"]["concept"]="밀리가 엄마 옷자락을 붙잡고 묻자 엄마가 손바닥에 하트를 그려주고 밀리는 그걸 가슴에 붙인다"')")" \
  "S17 meta.concept 이"

t "가져갈 것 누락을 잡는다"     "$(run "$(mk k_none 'd["meta"].pop("takeaway")')")"  "S18 meta.takeaway 누락"
t "구성 복붙을 잡는다"          "$(run "$(mk k_same 'd["meta"]["takeaway"]=d["meta"]["concept"]')")" "S18.*concept 과 같다"
t "추상 교훈을 잡는다"          "$(run "$(mk k_abs  'd["meta"]["takeaway"]="아이의 상상력은 소중해요"')")" "S18.*추상 교훈"
t "화면에 안 들어가는 길이를 잡는다" \
  "$(run "$(mk k_long 'd["meta"]["takeaway"]="혼낸 뒤에 아이가 다가오면 하던 일을 잠깐 멈추고 눈높이로 앉아요"')")" \
  "S18.*착지 카드에 찍혀"

# ══ 아이 속마음 · 고정 제목 · 폭로 컷 (S19~S21 — 2026-08-17) ═══════════════
# 릴스 1호를 26초 다 본 부모가 「무슨 말을 하려는 건지」를 답하지 못한 뒤 생긴 규칙들이다.
# 원인은 대본이 아니라 배선이었다: takeaway 가 승인 미리보기에만 있고 영상에는 없었다.
echo "▶ 아이 속마음 · 제목 · 폭로 (S19~S21)"
t "속마음 누락을 잡는다"        "$(run "$(mk i_none 'd["meta"].pop("insight")')")"  "S19 meta.insight 누락"
t "속마음이 행동과 같으면 잡는다" \
  "$(run "$(mk i_same 'd["meta"]["insight"]=d["meta"]["takeaway"]')")" "S19.*takeaway 가 같다"
t "속마음이 지시면 잡는다"      "$(run "$(mk i_cmd  'd["meta"]["insight"]="아이 눈높이로 앉으세요"')")" "S19.*지시다"
t "속마음 추상 교훈을 잡는다"    "$(run "$(mk i_abs  'd["meta"]["insight"]="기다림은 소중해요"')")" "S19.*관찰"
t "카드에 안 들어가는 속마음을 잡는다" \
  "$(run "$(mk i_long 'd["meta"]["insight"]="시간이라는 개념 자체를 아직 숫자로 세지 못하는 나이예요"')")" \
  "S19 meta.insight 가"

# ══ 착지 종류 (S31 — 2026-08-18) ═══════════════════════════════════════════
# 닫힌 착지(행동을 준다) ↔ 열린 착지(묻고 만다). 열린 쪽은 부모가 «자기 쪽»을 말하게
# 만드는 게 목적이라, 우리가 판정해버리는 형태를 전부 막는다.
echo "▶ 착지 종류 (S31)"
# 정상 열린 착지 — takeaway 를 빼고 질문 + 선택 두 칸을 넣는다
# 🔴 S37(2026-08-18) 이후 열린 착지는 «우리 쪽»(side·sideWhy)까지 있어야 규격이다 —
#    첫 댓글이 두 칸을 이어받아 «저희는 N번이에요» 를 붙이기 때문이다.
OPEN='d["meta"].pop("takeaway"); d["meta"].update(landing="open", landQ="우리집은 어느 쪽인가요?",
      landChoices=["먼저 다가가 안아준다", "스스로 올 때까지 기다린다"], landSec=2.5,
      ask="먼저 다가가면 버릇이 될까요?", side=0, sideWhy="기다림은 벌로 읽혀요")'
t "열린 착지가 통과한다"        "$(run "$(mk L_ok "$OPEN")")" "계약 통과"
t "열린 착지의 landSec 이 2.5 가 아니면 잡는다" \
  "$(run "$(mk L_sec "$OPEN"'; d["meta"]["landSec"]=3.5')")" "S29 meta.landSec"
t "열린 착지는 takeaway 를 안 요구한다" \
  "$(run "$(mk L_notake "$OPEN")" | grep -c 'S18 meta.takeaway 누락')" "^0$"
t "모르는 착지 종류를 잡는다"    "$(run "$(mk L_bad 'd["meta"]["landing"]="열림"')")" "S31 meta.landing"
t "열린 착지에 남은 처방을 잡는다" \
  "$(run "$(mk L_ghost "$OPEN"'; d["meta"]["takeaway"]="아이 눈을 맞춰준다"')")" \
  "S31 열린 착지인데 meta.takeaway"
t "질문 누락을 잡는다"          "$(run "$(mk L_noq "$OPEN"'; d["meta"].pop("landQ")')")" "S31 meta.landQ 누락"
t "물음표 없는 질문을 잡는다"    "$(run "$(mk L_flat "$OPEN"'; d["meta"]["landQ"]="우리집은 어느 쪽"')")" \
  "S31 meta.landQ 가 물음표"
t "두 줄이 되는 질문을 잡는다"   "$(run "$(mk L_long "$OPEN"'; d["meta"]["landQ"]="혼난 뒤에 우리집은 어느 쪽인가요?"')")" \
  "S31 meta.landQ 가"
t "선택지가 셋이면 잡는다"      "$(run "$(mk L_three "$OPEN"'; d["meta"]["landChoices"].append("모르겠다")')")" \
  "S31 meta.landChoices"
t "같은 선택지 둘을 잡는다"      "$(run "$(mk L_dup "$OPEN"'; d["meta"]["landChoices"][1]=d["meta"]["landChoices"][0]')")" \
  "S31 meta.landChoices 두 칸이 같다"
t "칸을 넘는 선택지를 잡는다"    "$(run "$(mk L_wide "$OPEN"'; d["meta"]["landChoices"][0]="먼저 다가가서 꼭 끌어안아준다"')")" \
  "S31 선택지가"
t "시키는 선택지를 잡는다"      "$(run "$(mk L_cmd "$OPEN"'; d["meta"]["landChoices"][0]="먼저 안아주세요"')")" \
  "S31 선택지가.*끝난다"
t "형태가 섞인 선택지를 잡는다"  "$(run "$(mk L_mix "$OPEN"'; d["meta"]["landChoices"][1]="스스로 올 때까지"')")" \
  "S31 선택지 형태가 섞였다"
t "닫힌 착지에는 S31 이 안 돈다" \
  "$(run "$(mk L_off 'd["meta"]["landQ"]="이건 안 읽힌다"')" | grep -c 'S31')" "^0$"

t "제목 누락을 잡는다"          "$(run "$(mk t_none 'd["meta"].pop("title")')")"  "S20 meta.title 누락"
# 🔴 픽스처 날짜를 **신설일 뒤로** 둔다 (2026-08-25 · ADR-0049). mk() 기본값 2026-08-20 은
#    S20 소급 면제에 걸려 이 네 건이 «통과»만 하고 아무것도 검사하지 않고 있었다.
t "한 줄 제목이 길면 잡는다"     "$(run "$(mk t_long 'd["meta"]["title"]="엄마는 내가 없을 때 뭐 해 3가지"' 2026-08-25)")" \
  "S20 meta.title 이 .*자 — 한 줄로 쓰면"
# 🔴 제목 두 줄 (2026-08-24 · TITLE_LINES · `//`). 줄마다 재고, 상한이 8cqw 기준으로 낮아진다.
# 🔴 «계약 통과»로 재지 않는다 — 2026-08-25 픽스처는 S59·S78(연구 착지·예고)도 같이 걸려서
#    제목과 무관한 실패가 섞인다. S20 이 **안 뜨는가**만 본다 (S31 테스트와 같은 방식).
t "두 줄 제목은 통과한다 (S20)"   "$(run "$(mk t_two  'd["meta"]["title"]="엄마는 내가 없을 때//몰랐던 3가지"' 2026-08-25)" | grep -c 'S20')" "^0$"
# 🔴 앞줄 상한이 14 → **16** 으로 올라갔다 (2026-08-26 · 앞줄 4.6cqw/50px). 옛 픽스처
#    앞줄 「엄마는 내가 없을 때 도대체」는 15자라 **이제 규격 안**이고, 그대로 두면 이 테스트가
#    「S20 이 안 뜬다」로 깨진다. 상한을 옮긴 쪽이 픽스처를 같이 옮겼어야 하는 자리다 —
#    **상한보다 한 자 넘는 값**으로 다시 맞춘다(17자). 상한이 또 바뀌면 여기도 같이 바꾼다.
t "앞줄이 길면 잡는다 (S20)"      "$(run "$(mk t_two_long 'd["meta"]["title"]="엄마는 내가 없을 때 도대체 뭐//몰랐던 3가지"' 2026-08-25)")" "S20 제목 앞줄이"
t "세 줄 제목을 잡는다"           "$(run "$(mk t_three 'd["meta"]["title"]="엄마는//없을 때//몰랐던 3가지"' 2026-08-25)")" "S20 meta.title 이 3줄"
t "강조 표시는 글자수에서 뺀다"    "$(run "$(mk t_emph 'd["meta"]["title"]="==몰랐던 3가지=="' 2026-08-25)" | grep -c 'S20')" "^0$"
# 🔴 신설일 이전 재고는 옛 한 줄 상한(TITLE_MAX 18)으로 본다 — 소급 안 한다
t "신설일 이전 16자 제목은 면제"  "$(run "$(mk t_ok   'd["meta"]["title"]="엄마는 내가 없을 때 뭐 해?"' 2026-08-20)")" "계약 통과"

t "폭로 컷이 없으면 잡는다"      "$(run "$(mk r_none 'for c in cuts: c.pop("reveal", None)')")" "S21 reveal: true 컷이 없다"

# ══ F3 정보성 리스트 (S22 — 2026-08-17 · §6 F3) ═══════════════════════════
# 「밀리가 아이에 대해 부모에게 알려준다」 형식. F1·F2 가 둘 다 재현물이라 정보를 실을
# 자리가 없었고, 그래서 1호가 분위기로 끝났다.
echo "▶ F3 정보성 리스트 (S22)"
# 기본 픽스처(5컷: H·P·B·B·B)를 F3 로 돌린다 → 순위 항목 3개(3위→2위→1위)
# 🔴 `listKind` 를 **명시한다** (2026-08-18 · ADR-0021). 기본값이 «list» 로 바뀌었으므로
#    역순·인용·「1위」 고리를 쓰는 이 픽스처는 «rank» 라고 적어야 한다.
# 🔴 2026-08-18 (ADR-0032 · 스펙 §4-2): **한 항목 = 2컷**이다.
#    ① 상황+이유 융합(인과 표지 필수 · S39) ② 아이의 말(인용 · S24). 자막은 컷당 1줄이다.
#    끝에 «되짚는 질문 컷»이 하나 붙는다 — 닫힌 착지라 landQ 가 겸할 수 없다 (S49).
# 🔴 label 을 바꾸는 픽스처는 **호명 자막도 같이** 바꿔야 한다 (S26-b · ADR-0044).
_SYNC="
_seen = set()
for c in cuts:
    if c.get(\"rank\") and c[\"rank\"] not in _seen:
        _seen.add(c[\"rank\"])
        _rk = c[\"rank\"]
        _o = f\"{_rk}위\" if d[\"meta\"].get(\"listKind\") == \"rank\" else {1: \"첫째\", 2: \"둘째\", 3: \"셋째\"}[_rk]
        _ln = c[\"label\"].split(chr(10)); _ln[0] = _o + \", \" + _ln[0]; c[\"vo\"] = _ln
"
F3='d["meta"]["format"] = "F3"
d["meta"]["listKind"] = "rank"
_base = dict(cuts[2])
del cuts[2:]
# 🔴 새 골격 — 항목마다 [호명][실물][해석] 세 컷 (ADR-0044).
_LB = {3: "먼저 감추기", 2: "척하기", 1: "맞춰주기"}
for i, r in enumerate([3, 2, 1]):
    cuts.append(dict(_base, n=2 + i * 3, rank=r, label=_LB[r], sec=2.0,
                     vo=[f"{r}위, " + _LB[r]]))
    cuts.append(dict(_base, n=3 + i * 3, rank=r, label=_LB[r], sec=2.0, vo=["\"이렇게 말해\""]))
    cuts.append(dict(_base, n=4 + i * 3, rank=r, label=_LB[r], sec=2.0, vo=["이런 마음이라서요"]))
cuts.append(dict(_base, n=11, sec=2.0, vo=["이것도 정말 반항일까요?"]))
cuts[0]["vo"] = ["3가지를 알려드려요"]
cuts[1]["vo"] = ["특히 1위를 다들 몰라요"]
d["meta"]["density"] = {"kind": "quote", "claim": "특히 1위를 다들 몰라요", "source": "docs/EXTERNAL-FACTS.md"}'
t "F3 기본형은 통과"            "$(run "$(mk f3_ok "$F3")")" "형식 F3"
t "순위가 1..N 이 아니면 잡는다"  "$(run "$(mk f3_gap "$F3
cuts[5][\"rank\"] = 9")")" "S22 순위가 1..N 이 아니다"
t "컷 순서가 역순이 아니면 잡는다" "$(run "$(mk f3_asc "$F3
for i, c in enumerate(cuts[2:]): c[\"rank\"] = i + 1")")" "S22 컷 순서가 역순이 아니다"
t "이름표 누락을 잡는다"          "$(run "$(mk f3_nolab "$F3
cuts[3].pop(\"label\")")")" "S22 컷3.label 누락"
# 🔴 판정이 «글자수 → 폭»으로 바뀌었다 (2026-08-18). 옛 픽스처(15자)는 폭 14.05 라 통과한다.
t "판에 안 들어가는 이름표를 잡는다" "$(run "$(mk f3_biglab "$F3
cuts[3][\"label\"] = \"갑자기 조용해지고 말수가 줄어들어요\"")")" "S22 컷3.label 1번째 줄이"
# 🔴 두 줄 판 글귀 (2026-08-22) — 한 줄 15폭 상한 때문에 판에 «요약»밖에 못 싣던 것을
# 「조건 / 결과」 두 줄로 열었다. 줄마다 재고, 세 줄은 막고, 형태 통일은 그대로 본다.
t "두 줄 판 글귀는 통과한다 (S22)" "$(run "$(mk f3_2line "$F3
for c in cuts:
    if c.get(\"rank\"): c[\"label\"] = \"우산 가져오랬더니\\n장화만 기억했어요\"
$_SYNC")")" "계약 통과"
t "두 줄이어도 줄이 넘치면 잡는다 (S22)" "$(run "$(mk f3_2long "$F3
for c in cuts:
    if c.get(\"rank\"): c[\"label\"] = \"갑자기 조용해지고 말수가 줄어들어요\\n짧은 줄\"")")" "1번째 줄이"
t "세 줄 판 글귀는 막는다 (S22)" "$(run "$(mk f3_3line "$F3
for c in cuts:
    if c.get(\"rank\"): c[\"label\"] = \"한 줄\\n두 줄\\n세 줄\"")")" "판 글귀는 두 줄까지다"
# 🔴 S26 은 «따옴표 유무»가 아니라 세 갈래(Q_FULL·Q_TAIL·PLAIN)의 통일을 본다.
t "이유 + 아이의 말 셋은 나란하다 (S26)" "$(run "$(mk f3_qtail "$F3
_L = [\"들켜서 \\\"내가 안 했어\\\"\", \"혼날까 봐 \\\"안 그랬어\\\"\", \"칭찬받고 \\\"다 했어\\\"\"]
for c in cuts:
    if c.get(\"rank\"): c[\"label\"] = _L[c[\"rank\"] - 1]
$_SYNC")")" "계약 통과"
t "발화와 행동구가 섞이면 잡는다 (S26)" "$(run "$(mk f3_qmix "$F3
_L = [\"들키기 싫어서 \\\"내가 안 했어\\\"\", \"어제 됐으니 오늘도 될 줄\", \"칭찬받고 싶어서 \\\"다 했어\\\"\"]
for c in cuts:
    if c.get(\"rank\"): c[\"label\"] = _L[c[\"rank\"] - 1]")")" "형태가 섞였다"
# ── listKind=list (ADR-0021) — 서열이 없는 골격. rank 와 **반대인 것만** 본다.
LST='d["meta"]["format"] = "F3"
d["meta"]["listKind"] = "list"
_base = dict(cuts[2])
del cuts[2:]
_LB = {1: "먼저 감추기", 2: "척하기", 3: "맞춰주기"}
for i, r in enumerate([1, 2, 3]):
    cuts.append(dict(_base, n=2 + i * 3, rank=r, label=_LB[r], sec=2.0,
                     vo=[{1: "첫째, ", 2: "둘째, ", 3: "셋째, "}[r] + _LB[r]]))
    cuts.append(dict(_base, n=3 + i * 3, rank=r, label=_LB[r], sec=2.0, vo=["\"이렇게 말해\""]))
    cuts.append(dict(_base, n=4 + i * 3, rank=r, label=_LB[r], sec=2.0, vo=["이런 마음이라서요"]))
cuts.append(dict(_base, n=11, sec=2.0, vo=["이것도 정말 반항일까요?"]))
cuts[0]["vo"] = ["3가지를 알려드려요"]
cuts[1]["vo"] = ["마지막 하나가 뜻밖이에요"]
d["meta"]["density"] = {"kind": "quote", "claim": "마지막 하나가 뜻밖이에요", "source": "docs/EXTERNAL-FACTS.md"}'
t "list 기본형은 통과"           "$(run "$(mk lst_ok "$LST")")" "형식 F3"
t "list 에서 역순이면 잡는다"     "$(run "$(mk lst_desc "$LST
for i, r in enumerate([3, 3, 2, 2, 1, 1]): cuts[2 + i][\"rank\"] = r")")" "S22 컷 순서가 1→N 이 아니다"
t "list 는 «1위» 고리를 안 받는다" "$(run "$(mk lst_hook "$LST
cuts[1][\"vo\"] = [\"특히 1위를 다들 몰라요\"]")")" "S22 열린 고리 없음"
t "항목이 3개 미만이면 잡는다"    "$(run "$(mk f3_few "$F3
del cuts[2:4]; cuts[2][\"rank\"] = 2; cuts[3][\"rank\"] = 2; cuts[4][\"rank\"] = 1; cuts[5][\"rank\"] = 1")")" \
  "S22 순위 항목이 2개"
# 🔴 열린 고리 — 페이오프 위치를 **자막으로** 못박는다. 화면에 안 나가는 필드로 두면
#    그게 1호에서 터진 사고(takeaway 가 미리보기에만 있었다)의 재발이다.
t "열린 고리가 없으면 잡는다"     "$(run "$(mk f3_noloop "$F3
cuts[1][\"vo\"] = [\"오늘은 그림자를 뗄 거야\"]")")" "S22 열린 고리 없음"
# 형식별 분기 — 재현물에서 설교는 공감을 죽이지만 F3 에서는 알려주는 게 본업이다
t "F3 에서는 …세요가 통과한다"    "$(run "$(mk f3_teach "$F3
cuts[0][\"vo\"] = [\"3가지를 기억하세요\"]")")" "계약 통과"
t "F1 에서는 …세요를 계속 막는다" "$(run "$(mk f1_teach 'cuts[4]["vo"]=["한 번만 되물으세요"]')")" \
  "2인칭 명령"
t "F3 는 거울 컷을 요구하지 않는다" "$(run "$(mk f3_nomirror "$F3
for c in cuts: c.pop(\"mirror\", None)")")" "계약 통과"
# S25 — 주제 선언. 「도입이 너무 짧아서 무엇을 말하려는 건지 모르겠다」(사용자)에서 나왔다.
# 원인은 주제 선언을 **자막으로** 안 한 것 — 제목 띠에만 있었다. 시청자는 띠를 안 읽는다.
t "주제 선언 없는 도입을 잡는다" \
  "$(run "$(mk f3_nodecl "$F3
cuts[0][\"vo\"] = [\"거짓말은 버릇이 아니에요\"]")")" \
  "S25 첫 자막에 항목 수가 없다"
t "한글 수 표기도 받는다" \
  "$(run "$(mk f3_hangul "$F3
cuts[0][\"vo\"] = [\"세 가지를 알려드려요\"]")")" "계약 통과"

# ══ 항목의 «모양» (S24 — 2026-08-17 레퍼런스 실측) ═══════════════════════
# 🔴 1호 초안이 여기서 틀렸다: 「두 살 반에 시작」·「금방 들통나요」는 한 설명을 네 토막으로
#    쪼갠 것이라 순서를 바꿀 수 없었다 — 순위가 아니라 단계였다.
#    「나란한가」는 기계가 못 잰다. 대신 **모양**을 강제하면 작가가 나란하게 쓴다.
t "해설로 끝나는 항목을 잡는다" \
  "$(run "$(mk f3_noquote "$F3
cuts[6][\"vo\"] = [\"이렇게 말해요\"]")")" \
  "S24 컷6 실물 컷 자막이 인용이 아니다"
# 🔴 리스트 판이 순위를 보여주므로 자막에 번호를 또 넣으면 중복이다.
#    레퍼런스는 판이 없어서 말로 불렀다 — 원본의 «보상 장치»를 같이 베끼면 안 된다.
# 🔴 규칙이 뒤집혔다 (2026-08-23 · S24-c) — 서수는 «쓰지 마라»가 아니라 «반드시 써라».
# 레퍼런스 실측에서 판을 띄운 채로 「5위, 극단적인 표현 쓰기」라고 **말한다**.
t "호명에 서수가 없으면 잡는다 (S24-c)" \
  "$(run "$(mk f3_noord "$F3
cuts[2][\"vo\"] = [cuts[2][\"label\"]]")")" \
  "호명이 서수로 시작하지 않는다"
t "서수가 호명 아닌 컷에 있으면 잡는다 (S24-c)" \
  "$(run "$(mk f3_ordmid "$F3
cuts[3][\"vo\"] = [\"2위, 이런 마음이라서\"]")")" \
  "서수가 호명 컷이 아닌 곳에"
t "이유가 빠진 항목을 잡는다" \
  "$(run "$(mk f3_noreason "$F3
cuts[7][\"vo\"] = [\"이럴 때 이런 마음이에요\"]")")" \
  "S39 항목 2 의 이유 컷에 인과 표지가 없다"
# 축약형 인과(돼서·여서·해서)를 인정한다 — «하게 돼서»가 반려됐었다 (2026-08-20 사용자 자막)
t "축약형 인과 «돼서»는 통과한다" \
  "$(run "$(mk f3_causal_dw "$F3
cuts[4][\"vo\"] = [\"하나만 하게 돼서\"]")")" \
  "계약 통과"

# S26 — 판 글귀 형태 통일. 초판이 「~할 때」·불완전구·「~하고」로 섞여 판이 목록으로 안 읽혔다.
t "판 글귀 형태가 섞이면 잡는다" \
  "$(run "$(mk f3_mixlab "$F3
cuts[2][\"label\"] = \"«아이 말»\"")")" \
  "S26 판 글귀 형태가 섞였다"
t "판 글귀 어미가 섞이면 잡는다" \
  "$(run "$(mk f3_mixtail "$F3
cuts[2][\"label\"] = \"이럴 때\"")")" \
  "S26 판 글귀 어미가 섞였다"
t "전부 인용이면 통과한다" \
  "$(run "$(mk f3_alllab "$F3
for c in cuts[2:]: c[\"label\"] = \"“아이 말”\"
$_SYNC")")" "계약 통과"

t "F1 이 아닌데 rank 가 있으면 잡는다" \
  "$(run "$(mk f1_rank 'cuts[2]["rank"]=3; cuts[2]["label"]="이름표"')")" "리스트 판은 F3 전용이다"

# ══ 첫 댓글 질문 (S23 — 2026-08-17) ══════════════════════════════════════
# 릴스에는 캡션이 아예 없었다(카드뉴스엔 있다). 인스타 릴스는 기본 무음 재생이고 우리 릴스는
# 아예 무음이라, 캡션이 「무슨 말인지」를 전하는 유일한 문자 통로다.
echo "▶ 첫 댓글 질문 (S23)"
t "질문 누락을 잡는다"          "$(run "$(mk a_none 'd["meta"].pop("ask")')")" "S23 meta.ask 누락"
t "물음표가 없으면 잡는다"       "$(run "$(mk a_flat 'd["meta"]["ask"]="댓글로 알려주세요"')")" "물음표로 끝나지 않는다"
t "너무 긴 질문을 잡는다" \
  "$(run "$(mk a_long 'd["meta"]["ask"]="우리 아이는 «나중에»라는 말을 들었을 때 도대체 어떻게 받아들이고 있을까요?"')")" \
  "S23 meta.ask 가"
# 🔴 감정만 나열한 대본이 1호였다 — 통과시키면 같은 사고가 반복된다
t "폭로 누락은 거울과 별개다"    "$(run "$(mk r_only 'for c in cuts: c.pop("reveal", None)')" | grep -c 'S10')" "^0$"

echo "▶ 자막 1종 (S13·S14 — §5)"
# 🔴 한계는 **글자수가 아니라 글자폭**이다 (2026-08-17). 한글 1.0 · 공백 0.35 · 라틴 0.55.
#    실측 한계가 「공백 없이 19자 · 공백 포함 21자」로 갈렸던 이유가 이것이었다.
# 🔴 상한이 19 → 15 → 14 로 내려갔다가 **27 로 열렸다** (2026-08-25 · ADR-0061 §3).
#    한 줄에 앉는 폭이 13.5 인 건 사실이지만, 넘으면 «두 줄로 꺾인다»는 결과이지 결함이
#    아니다. 경계값도 같이 올라간다 — 옛 테스트는 «새 상한을 못 지키는» 게 아니라
#    **옛 상한을 지키고 있었다**(S4 때와 같다).
# 🔴 mk() 기본 픽스처는 2026-08-20 — **신설일(CAP_WIDTH_CUTOFF) 이전**이라 옛 상한
#    `CAP_WIDTH_OLD = 19.0` 이 적용된다. 그래서 경계값은 19/20 이다. 새 상한 27 은
#    2026-08-24 이후 편에만 걸리고, 그건 아래 «신설일 이후» 건이 본다.
t "공백 없는 20자를 잡는다 (재고 상한 19)" \
  "$(run "$(mk c_long 'cuts[2]["vo"][0]="엄마손여기두고갈게요나는야정말괜찮으니까"')")" "S13 컷2.*자막 폭"
t "공백 없는 19자는 통과한다 (재고 상한 19)" \
  "$(run "$(mk c_ok   'cuts[2]["vo"][0]="엄마손여기두고갈게요나는야정말괜찮으니"')")" "계약 통과"
# 🔴 신설일 이후 편은 상한이 27 이다 (2026-08-25 · ADR-0061 §3) — 20자가 이제 통과한다.
#    제목·연구 규칙이 같이 걸리므로 S13 이 **안 뜨는가**만 본다.
t "신설일 이후 20자는 통과한다 (상한 27)" \
  "$(run "$(mk c_new  'cuts[2]["vo"][0]="엄마손여기두고갈게요나는야정말괜찮으니까"' 2026-08-25)" | grep -c 'S13')" "^0$"
# 🔴 공백·라틴이 섞이면 글자수가 많아도 들어간다 — 사용자가 요청한 20자 문구가 이 경우다
# 공백·라틴은 폭이 작다(공백 0.35 · 라틴 0.55) — 글자수로만 세면 막혔을 문구가 통과한다
t "공백·라틴 섞인 17자는 통과한다" \
  "$(run "$(mk c_mix  'cuts[2]["vo"][0]="거짓말하는 순간 TOP 5"')")" "계약 통과"
# 🔴 2026-09-03: `//`(줄바꿈)가 **자막에서 열렸다** (사용자 지시 · ADR-0246 이 ADR-0034 ④ 를
#    그 대목만 갈음). 자동 분기는 폭 13.5 **초과**일 때만 도는데, 13.40 인 줄이 넘쳐서
#    CSS 가 제멋대로 꺾었다 — 문턱 아래엔 글쓴이가 손댈 자리가 없었다.
#    「자막 1종」은 안 깨진다: 글꼴·크기·색은 그대로고 **꺾을 자리만** 고른다.
t "자막 줄바꿈 «한 번»은 통과한다"  "$(run "$(mk c_br   'cuts[2]["vo"][0]="금방이//언제야?"')")"          "계약 통과"
t "자막 줄바꿈 «두 번»은 막는다"    "$(run "$(mk c_br2  'cuts[2]["vo"][0]="금방//이//언제야?"')")"        "S13.*두 줄까지"
# 🔴 2026-08-18: `==강조==` 는 열렸다 (ADR-0034 ④ · T11 부분 개방). 막는 건 이제 «개수»다(S43).
#    `[[` 는 그대로 막힌다 — CTA 문법이고 자막에 오면 자막이 2종이 된다.
t "자막 강조 한 낱말은 통과한다" "$(run "$(mk c_em   'cuts[2]["vo"][0]="==금방==이 언제야?"')")"              "계약 통과"
t "빈 자막을 잡는다"         "$(run "$(mk c_null 'cuts[2]["vo"][0]=""')")"                                  "S13.*비었다"
t "합니다체를 잡는다"        "$(run "$(mk c_hap  'cuts[2]["vo"][0]="금방 돌아옵니다"')")"                     "S14.*합니다체"
t "받침 없는 …니다는 안 잡는다" "$(run "$(mk c_ok2 'cuts[2]["vo"][0]="어니다 소리야?"')")"                   "계약 통과"

echo "▶ 자막에 상대가 보이나 (S28 — 2026-08-18)"
# 🔴 회귀 방지다. 1편은 자막 9줄 중 5줄에 «엄마»가 있었는데 F1 1호는 0줄이었고,
#    사용자가 여섯 줄 중 다섯을 손으로 고쳤다. 바닥선은 한 줄이다.
t "상대가 자막에 하나도 없으면 잡는다" \
  "$(run "$(mk p_none 'cuts[1]["vo"][0]="오늘은 그림자를 뗄 거야"')")"                    "S28 자막 5줄"
t "한 줄만 있어도 통과한다" \
  "$(run "$(mk p_one  'cuts[1]["vo"][0]="오늘은 그림자를 뗄 거야"; cuts[4]["vo"][0]="엄마 있으니까 안 무서워"')")" "계약 통과"
# 아이 본인이 casting 인 편(F3 의 밀리)은 상대역이 없다 — 검사에서 빠진다
t "casting 이 아이면 검사에서 빠진다" \
  "$(run "$(mk p_self 'd["meta"]["casting"]="밀리"; cuts[1]["vo"][0]="오늘은 그림자를 뗄 거야"')")" "계약 통과"

echo "▶ 제목의 약속을 본문이 갚나 (S34 — 2026-08-18)"
# 🔴 사용자 지적으로 생겼다 — 「무섭다는 아이의 **진짜 이유**」로 걸어놓고 그 이유를
#    한 줄도 안 댄 대본이 통과했다. 기계는 «갚을 자리를 정했는지»만 본다.
t "제목이 약속을 걸었는데 payoff 가 없으면 잡는다" \
  "$(run "$(mk y_none 'd["meta"]["title"]="엄마가 화내는 진짜 이유"')")"                   "S34 제목이"
t "payoff 를 적으면 통과한다" \
  "$(run "$(mk y_ok   'd["meta"]["title"]="엄마가 화내는 진짜 이유"; d["meta"]["payoff"]=3')")" "계약 통과"
t "훅 컷을 payoff 라고 우기면 잡는다" \
  "$(run "$(mk y_hook 'd["meta"]["title"]="엄마가 화내는 진짜 이유"; d["meta"]["payoff"]=0')")" "S34 meta.payoff=0"
t "약속 낱말이 없는 제목은 검사에서 빠진다" \
  "$(run "$(mk y_skip 'd["meta"]["title"]="엄마는 내가 없을 때 뭐 해"')")"                  "계약 통과"

echo "▶ F1·F2 대사 문법 (S35·S36 — 2026-08-18)"
# 🔴 사용자 판정으로 생겼다 — 잘된 편(미워)과 안 된 편(깜깜한방 초판)의 차이가 셋이었고
#    셋 다 기계로 보인다: 감정어 · 아이의 행동 · 마지막 줄의 결론.
t "감정어가 하나도 없으면 잡는다" \
  "$(run "$(mk g_emo 'cuts[3]["vo"][0]="엄마 따라 그늘로 뛰었어"; cuts[4]["vo"][0]="이제 하나도 안 따라와"')")" "S35 자막"
t "아이가 «한 일»이 없으면 잡는다" \
  "$(run "$(mk g_act 'cuts[0]["vo"][0]="엄마가 무서운 얼굴이야"; cuts[3]["vo"][0]="엄마는 계속 저기 있네"; cuts[4]["vo"][0]="엄마 표정이 그대로야"; cuts[2]["vo"][0]="엄마가 등만 보여주네"')")" "S35 자막에"
t "어미가 잘린 인용을 잡는다" \
  "$(run "$(mk g_clip 'cuts[2]["vo"][0]="엄마는 “아무것도 없어” 해"')")"                  "S35 어미가 잘렸다"
t "마지막 줄에 결론이 없으면 잡는다" \
  "$(run "$(mk g_end 'cuts[-1]["vo"][0]="엄마가 어떻게 생겼냐고 물었어"')")"               "S36 마지막 자막"
t "정상 대본은 통과한다"        "$(run "$(mk g_ok)")"                                      "계약 통과"
# 🔴 넷째 (2026-08-23 · S61) — 사용자 반려가 **두 번째**다: 「대사가 이해가 안 된다」로
#    거짓말·말안듣 두 편을 고쳐 놓고, 다음 편이 또 같은 자리로 돌아갔다.
#    승인된 두 편과 반려된 초안의 가장 객관적인 차이는 **인용**이었다 —
#    거짓말 3개 · 말안듣 4개 · 반려 초안 **0개**. 인용이 없으면 대사가 요약이 된다.
t "인용이 하나도 없으면 경고한다 (S61)" \
  "$(run "$(mk g_noq 'd["meta"]["speaker"]="parent"; cuts[2]["vo"][0]="엄마가 등만 보여주네"')")" "S61"
# 🔴 화자가 child 면 안 건다. 처음 짰을 때 «잘된 편» 미워(speaker=child)가 걸렸다 —
#    자막이 밀리 목소리 자체라 인용할 대상이 없고 구체는 행동 동사가 낸다.
t "화자가 child 면 인용을 안 조른다 (S61)" \
  "$(echo "$(run "$(mk g_child 'd["meta"]["speaker"]="child"; cuts[2]["vo"][0]="엄마가 등만 보여주네"')")" | grep -c 'S61')" "^0$"
t "인용이 있으면 조용하다 (S61)" \
  "$(echo "$(run "$(mk g_q 'd["meta"]["speaker"]="parent"; cuts[2]["vo"][0]="엄마가 \"조금만 기다려\" 했어"')")" | grep -c 'S61')" "^0$"

echo "▶ 첫 댓글 설계 (S37 — 2026-08-20 축소 · ADR-0154)"
# 🔴 이 절은 세 건이 **죽었다.** 2026-08-18 판은 첫 댓글을 «투표용지»로 보고
#    ①무른 질문 금지 ②meta.side 필수 ③sideWhy 필수를 걸었다. 세 전제가 다 뒤집혔다:
#      · 사용자가 이 규격의 첫 댓글을 **5편 전부 다시 썼다**
#      · 사용자가 쓴 문장이 「다른 부모님들은 이럴 때 **어떻게 하세요?**」 — 우리가 막던 형태다
#      · 고백형엔 «편»이 없어도 된다(떼쓰기 편엔 B4 가 아예 없다)
#    남은 건 «길이»뿐이고, 첫 댓글 본문은 `scripts/check-comment.py` 가 본다.
OPEN37='d["meta"].update(landing="open", landQ="어느 쪽이세요?", landChoices=["기다린다","말한다"], landSec=2.5, takeaway=None); d["meta"].pop("takeaway")'
t "«어떻게 하세요»를 이제 안 잡는다" \
  "$(run "$(mk n_soft "$OPEN37; d[\"meta\"].update(ask='다들 어떻게 하세요?')")")"                     "계약 통과"
t "side·sideWhy 가 없어도 통과한다" \
  "$(run "$(mk n_side "$OPEN37; d[\"meta\"].update(ask='혼내면 줄까요, 늘까요?')")")"                  "계약 통과"
t "긴 질문은 여전히 잡는다" \
  "$(run "$(mk n_long "$OPEN37; d[\"meta\"].update(ask='아이가 마트 바닥에 드러누웠을 때 다른 부모님들은 대체 어떻게 하시는지 정말 궁금해요?')")")" "S37 meta.ask"
t "긴 이유는 여전히 잡는다" \
  "$(run "$(mk n_why  "$OPEN37; d[\"meta\"].update(ask='혼내면 줄까요, 늘까요?', sideWhy='혼날 걸 알면 더 숨기게 되고 그러면 다음번에는 더 큰 거짓말이 나오게 되더라고요 그래서요')")")" "S37 meta.sideWhy"
t "셋을 갖추면 통과한다" \
  "$(run "$(mk n_ok   "$OPEN37; d[\"meta\"].update(ask='혼내면 줄까요, 늘까요?', side=1, sideWhy='혼날 걸 알면 더 숨겨요')")")" "계약 통과"

echo "▶ CTA 엔드카드 (S15·S16 — ADR-0009)"
t "덩어리 누락을 잡는다"     "$(run "$(mk t_miss 'cta.pop("promise")')")"                        "S15 cta.promise"
# 🔴 파일 존재는 **일부러 안 본다** — 이 계약은 승인 게이트 ①에서 도는데 그때 그림은 아직 없다
#    (Phase 4에서 만든다). 여기서 요구하면 게이트를 원리적으로 통과할 수 없다(2026-08-16 1호에서 발견).
t "CTA 그림 파일이 없어도 통과한다(게이트 ① 시점)" \
  "$(run "$(mk t_img  'cta["img"]="아직없는파일.png"')")"                                "계약 통과"
t "CTA 그림 이름 자체가 없으면 잡는다" "$(run "$(mk t_noimg 'cta.pop("img")')")"          "S15 cta.img 누락"
t "버튼 문구 변경을 잡는다"  "$(run "$(mk t_btn  'cta["follow"]="팔로우 해주세요"')")"             "S16 버튼 문구"
t "제품 줄 토씨 변경을 잡는다" "$(run "$(mk t_soft 'cta["soft"]="곧 나와요."')")"                  "S16 soft"
t "정체성 문구 누락을 잡는다" "$(run "$(mk t_pro  'cta["promise"]="답할 말을 올려요."')")"         "S16 promise"
t "CTA 합니다체를 잡는다"    "$(run "$(mk t_hap  'cta["title"]="이런 질문은 갑자기 옵니다"')")"    "S14 cta.title"

echo "▶ 정보 밀도 (S54 — 2026-08-19)"
# 🔴 규칙 번호는 계획 문서(task-3-brief.md)가 S52 로 지정했지만, 이 세션 시작 시점에
#    scripts/check-storyboard.py 의 작업 트리에 **다른 세션의 미커밋 변경**이 이미 S52·S53 을
#    SC(시트콤) 비트 시트로 선점하고 있었다(git diff 확인 완료 — ADR-0037). 그 변경을 고치지
#    않고(커밋 위생 규칙) 다음 빈 번호 **S54** 를 쓴다. Task 4(SCORECARD 게이트 사전)가
#    S52 로 배선하면 어긋나므로 보고서에 반드시 남긴다.
# 🔴 기본 픽스처는 F1 이고 format 을 F3 로 바꾸는 것만으로는 안 된다 — F3 전용 규칙
#    (S22 순위쌍·S24 자막모양·S25 항목수 선언·S26 판 어미 통일·S39 인과표지·S49 되짚는 질문)이
#    F1 용 cuts 5개를 그대로 두면 전부 걸린다. 그래서 F3 전용 컷 9개(훅·약속·항목3×2컷·되짚는
#    질문)를 통째로 갈아 끼운다 — 이게 «최소」다: 항목 수 하한(LIST_MIN=3)에 맞춘 값이다.
#    claim 은 컷 0 의 자막을 그대로 쓴다 — 라벨과 화면이 이어져 있는 상태가 기준선이다.
F3='
d["meta"]["format"] = "F3"
d["meta"]["listKind"] = "list"
d["cuts"] = [
    {"n": 0, "kind": "scene", "seg": "H", "sec": 2.0, "motion": "옷자락을 꽉 쥔다.", "scene": "현관 앞", "emotion": "이별", "mirror": True, "vo": ["거짓말하는 순간 3가지"]},
    {"n": 1, "kind": "scene", "seg": "P", "sec": 2.0, "motion": "엄마가 몸을 돌린다.", "scene": "현관", "emotion": "좌절", "vo": ["마지막까지 보면 다 알아요"]},
    {"n": 2, "kind": "scene", "seg": "B", "sec": 2.0, "motion": "고개가 내려간다.", "scene": "복도", "emotion": "좌절", "rank": 1, "label": "몰래 숨기려 하기", "vo": ["첫째, 몰래 숨기려 하기"]},
    {"n": 3, "kind": "scene", "seg": "B", "sec": 2.0, "motion": "고개가 내려간다.", "scene": "복도", "emotion": "좌절", "rank": 1, "label": "몰래 숨기려 하기", "vo": ["\"나 안 그랬어\""]},
    {"n": 4, "kind": "scene", "seg": "B", "sec": 2.0, "motion": "고개가 내려간다.", "scene": "복도", "emotion": "좌절", "rank": 1, "label": "몰래 숨기려 하기", "vo": ["장난감을 숨기려고요"]},
    {"n": 5, "kind": "scene", "seg": "B", "sec": 2.0, "motion": "손을 흔든다.", "scene": "교실", "emotion": "기쁨", "rank": 2, "label": "웃어 넘기려 하기", "vo": ["둘째, 웃어 넘기려 하기"]},
    {"n": 6, "kind": "scene", "seg": "B", "sec": 2.0, "motion": "손을 흔든다.", "scene": "교실", "emotion": "기쁨", "rank": 2, "label": "웃어 넘기려 하기", "vo": ["\"이건 원래 그래\""]},
    {"n": 7, "kind": "scene", "seg": "B", "sec": 2.0, "motion": "손을 흔든다.", "scene": "교실", "emotion": "기쁨", "rank": 2, "label": "웃어 넘기려 하기", "vo": ["혼날까 봐 웃거든요"]},
    {"n": 8, "kind": "scene", "seg": "B", "sec": 2.0, "motion": "친구를 가리킨다.", "scene": "놀이터", "emotion": "관계", "rank": 3, "label": "동생 탓을 하기", "vo": ["셋째, 동생 탓을 하기"]},
    {"n": 9, "kind": "scene", "seg": "B", "sec": 2.0, "motion": "친구를 가리킨다.", "scene": "놀이터", "emotion": "관계", "rank": 3, "label": "동생 탓을 하기", "vo": ["\"동생이 그랬어\""]},
    {"n": 10, "kind": "scene", "seg": "B", "sec": 2.0, "motion": "친구를 가리킨다.", "scene": "놀이터", "emotion": "관계", "rank": 3, "label": "동생 탓을 하기", "vo": ["책임지기 싫어서요"]},
    {"n": 11, "kind": "scene", "seg": "B", "sec": 2.0, "motion": "눈을 마주친다.", "scene": "거실", "emotion": "궁금", "vo": ["우리 아이는 언제 그럴까요?"]},
]
'
# 🔴 2026-08-24 이후 픽스처는 제목도 새 규칙(ADR-0049 · 앞줄 14 · 뒷줄 7)을 지켜야 한다.
#    안 그러면 S20·S64 가 같이 터져서 «이 테스트가 무엇을 검사하는지»가 흐려진다.
TTL='d["meta"]["title"]="엄마는 내가 없을 때//몰랐던 3가지"; '
DENS="$F3"'
d["meta"]["density"] = {"kind": "quote", "claim": "거짓말하는 순간 3가지", "source": "docs/EXTERNAL-FACTS.md"}
'

t "F3 인데 density 가 없으면 잡는다" \
  "$(run "$(mk v_none "$F3")")"                                            "S54 meta.density 누락"
t "kind 가 세 값 밖이면 잡는다" \
  "$(run "$(mk v_kind "$DENS"'
d["meta"]["density"]["kind"]="insight"')")"   "S54 meta.density.kind"
# 🔴 2026-08-19 재판정 — quote·threshold·caveat 는 원문(미국 대행 플레이북)에서 그대로
#    옮긴 값이라 이 계정이 가장 많이 쓰는 모양(특정 아이·특정 집에서 실제로 관찰된 것)에
#    자리가 없었다. `observation` 이 네 번째 갈래다 (docs/audits/2026-08-19-density-labeling.md).
t "kind 가 observation 이면 네 번째 값으로 통과한다" \
  "$(run "$(mk v_kind_obs "$DENS"'
d["meta"]["density"]["kind"]="observation"')")" "계약 통과"
t "claim 이 어느 자막에도 없으면 잡는다" \
  "$(run "$(mk v_ghost "$DENS"'
d["meta"]["density"]["claim"]="화면에 없는 문장"')")" "S54 .*자막에도 없다"
t "source 파일이 레포에 없으면 잡는다" \
  "$(run "$(mk v_src "$DENS"'
d["meta"]["density"]["source"]="data/trends/없는파일.md"')")" "S54 .*레포에 없다"
t "source 가 절대경로면 잡는다" \
  "$(run "$(mk v_abs "$DENS"'
d["meta"]["density"]["source"]="/etc/hosts"')")"        "S54 .*레포 밖"
t "source 가 상위 이동으로 레포를 벗어나면 잡는다" \
  "$(run "$(mk v_esc "$DENS"'
d["meta"]["density"]["source"]="../../../../etc/hosts"')")" "S54 .*레포 밖"
t "F3 에 셋을 갖추면 통과한다" \
  "$(run "$(mk v_ok "$DENS")")"                                            "계약 통과"
# 🔴 적용 범위 — F1 은 density 가 없어도 안 걸려야 한다. 이 줄이 없으면 범위 누수를 못 잡는다.
t "F1 은 density 가 없어도 통과한다" \
  "$(run "$(mk v_f1)")"                                                    "계약 통과"
# 🔴 출처는 «레포에 있는 아무 파일»이 아니라 **근거 원장**이다 (SWIPE-FILE T17 번역 —
#    「출처를 레포 원장(data/trends 질문 원문 · EXTERNAL-FACTS)으로 갈고」). 규칙 40 과 같은 판정이다.
t "source 가 근거 원장이 아니면 잡는다" \
  "$(run "$(mk v_ledger "$DENS"'
d["meta"]["density"]["source"]="README.md"')")"         "S54 .*근거 원장"
t "source 가 data/trends 아래 실재 파일이면 통과한다" \
  "$(run "$(mk v_ledger_ok "$DENS"'
d["meta"]["density"]["source"]="data/trends/2026-08-17-questions.md"')")" "계약 통과"

echo "▶ S54 소급 적용 안 함 — 규칙 신설일(2026-08-19) 이전 편은 면제한다 (2026-08-19 사용자 판정)"
# 🔴 날짜는 meta.json 이 아니라 **폴더명**의 YYYY-MM-DD 접두사에서 읽는다. mk() 의 세 번째
#    인자가 그 접두사다(기본값 2026-08-16, 미지정 호출은 전부 그대로 동작한다). $F3 만 쓰고
#    DENS 를 안 섞어 density 가 아예 없는 신설 이전 재고를 재현한다(위 v_none 과 같은 모양).
t "면제: 신설일 이전 F3 편은 density 없어도 안 잡는다" \
  "$(run "$(mk s54_old "$F3" 2026-08-07)")" "계약 통과"
t "면제: 안내 문구가 뜬다" \
  "$(run "$(mk s54_old2 "$F3" 2026-08-07)")" "S54 밀도\(면제\)"
t "면제: 조용히 넘어가지 않는다 — 소급 적용 안 함 문구가 뜬다" \
  "$(run "$(mk s54_old3 "$F3" 2026-08-07)")" "소급 적용 안 한다"

t "경계(신설일 당일): density 없으면 여전히 잡힌다" \
  "$(run "$(mk s54_new "$F3" 2026-08-19)")" "S54 meta.density 누락"

t "경계(신설 하루 전): 면제된다 — 소급 적용 안 함의 경계는 규칙 생일이다" \
  "$(run "$(mk s54_boundary "$F3" 2026-08-18)")" "계약 통과"
t "경계(신설 하루 전): 안내 문구가 뜬다" \
  "$(run "$(mk s54_boundary2 "$F3" 2026-08-18)")" "S54 밀도\(면제\)"

out="$(run "$(mk s54_nodate "$F3" nodate)")"
t "fail-closed: 폴더명에 날짜 접두사가 없으면 면제하지 않는다" "$out" "S54 meta.density 누락"
if echo "$out" | grep -q "면제"; then
  echo "  ✗ fail-closed: 날짜 없는 폴더가 면제로 샜다 — 받음: '$out'"; FAIL=1
else
  echo "  ✓ fail-closed: 날짜 없는 폴더는 면제 문구가 안 뜬다"
fi

echo "▶ 길이·정지 예산 (ADR-0032)"
t "컷이 3초를 넘으면 잡는다" \
  "$(run "$(mk b_cut  'cuts[0]["sec"]=3.4')")"                                    "S40 컷0"
t "컷이 클립 가용을 넘으면 잡는다" \
  "$(run "$(mk b_clip 'cuts[0]["sec"]=2.9; cuts[0]["clipFrom"]=3.0')")"           "S38 컷0"
t "CTA 초가 4.0 이 아니면 잡는다 (2026-09-22 사장님 — 2.5 를 갈음)" \
  "$(run "$(mk b_cta  'cta["sec"]=5')")"                                          "S47 cta.sec"
t "예상 총 길이가 형식 상한을 넘으면 잡는다" \
  "$(run "$(mk b_tot  'meta["voiced"]=True; cuts.extend([dict(cuts[-1], n=20+i) for i in range(5)]); [c.__setitem__("sec", 4.0) for c in cuts]')")" "S47 예상 총 길이"
t "닫힌 착지에 landSec 이 있으면 잡는다" \
  "$(run "$(mk b_lr   'meta["landSec"]=2.5')")"                                   "S29 landing=resolved"
t "예산 안쪽 대본은 통과한다" "$(run "$(mk b_ok)")"                                "계약 통과"

# 🔴 S38·S40 픽스처가 clips/.clip-plan.json 을 심는다 — ffprobe 분기는 os.path.exists()
#    뒤에 있어서 실물 mp4 없이도 이 한 줄이면 판을 짤 수 있다(리뷰 지적 — 새 인프라·
#    mp4 는 필요 없다. 파일 하나 + 날짜 있는 폴더명이면 충분하다).
plan_cut() { mkdir -p "$1/clips"; printf '{"cuts":[{"n":%s,"dur":%s}]}' "$2" "$3" > "$1/clips/.clip-plan.json"; }

echo "▶ S40 연출 상한 6.0 — 기술 상한(CLIP_SEC)과 갈랐다 (ADR-0132)"
# 🔴 넷 다 clips/.clip-plan.json 에 넉넉한 dur(20초)를 심어 S38(클립 가용 길이)이 끼어들지
#    않게 격리한다 — 안 그러면 컷을 6초 근처로 늘리는 순간 옛 상수(5.04) 폴백에 걸려
#    「어느 규칙이 잡았나」가 흐려진다.
D="$(mk s40v_ok 'meta["voiced"]=True; cuts[0]["sec"]=5.9; cuts[0]["voSec"]=5.9')"; plan_cut "$D" 0 20
t "음성판 6.0초 아래 컷은 통과한다 (S40)" "$(echo "$(run "$D")" | grep -c 'S40 컷0')" "^0$"

D="$(mk s40v_over 'meta["voiced"]=True; cuts[0]["sec"]=6.2; cuts[0]["voSec"]=6.2')"; plan_cut "$D" 0 20
t "음성판 6.0초를 넘으면 잡는다 (S40)" "$(run "$D")" "S40 컷0 이 6.2초 — 컷 상한 6.0초"

D="$(mk s40v_ovl 'meta["voiced"]=True; meta["overLength"]="이 컷은 감정을 오래 끌기로 판단했다"; cuts[0]["sec"]=6.3; cuts[0]["voSec"]=6.3')"; plan_cut "$D" 0 20
t "meta.overLength 가 있으면 표시하고 통과한다 (S40)" "$(run "$D")" "🔺 S40 컷0 이 6.3초 — 상한 6.0초"
t "위 편은 조용히가 아니라 계약 통과로 남는다 (S40)" "$(run "$D")" "계약 통과"

# 🔴 회귀 가드 — 비음성 상한은 그대로 4.5 다(이 태스크가 옮긴 건 음성판뿐이다). 훅 컷(n0)은
#    S6(비음성 훅 3초 상한)에 걸리므로 B 구간 컷(n2)을 쓰고, 3줄로 나눠 줄당 시간을
#    LINE_MAX_SEC(2.2) 아래로 눌러 컷 상한 하나만 걸리게 격리한다.
D="$(mk s40_reg 'cuts[2]["sec"]=4.6; cuts[2]["vo"]=["줄 하나예요", "줄 둘이에요", "줄 셋이에요"]')"; plan_cut "$D" 2 20
t "비음성 4.5초 상한은 그대로다 — 회귀 가드 (S40)" "$(run "$D")" "S40 컷2 이 4.6초 — 컷 상한 4.5초"

echo "▶ S38 클립 가용길이 사다리 — 실물 → 계획 → 상수, 소급 없음 (ADR-0132)"
t "면제: 계획 신설일(PLAN_CUTOFF) 이전 편은 ⏭ 로 통과한다 (S38)" "$(run "$OK")" "⏭ S38"

D="$(mk s38_new '' 2026-08-30)"
t "신설일 이후 편은 계획이 없으면 반려한다 (S38)" "$(run "$D")" "S38 컷0: 클립 계획이 없다.*plan-clips\.py"

D="$(mk s38_plan_ok '' 2026-08-30)"; plan_cut "$D" 0 5
t "계획이 있고 충분히 길면 통과한다 (S38)" "$(echo "$(run "$D")" | grep -c 'S38 컷0')" "^0$"

D="$(mk s38_plan_short '' 2026-08-30)"; plan_cut "$D" 0 1
t "계획값이 컷보다 짧으면 잡는다 (S38) — 파일 존재가 아니라 값이 쓰인다" \
  "$(run "$D")" "S38 컷0: 2\.0초인데 클립 가용은 1\.04초"

# 🔴 **정지 컷은 클립 계획이 없다** (2026-09-04 · ADR-0277). `plan-clips.py` 가 2026-09-02
#    부터 `cuts[].still` 을 계획에서 빼는데(켄번즈가 `stills-to-clips.sh` 로 만든다) S38 만
#    그걸 안 따라가서, 정지 컷이 있는 편은 **계획을 옳게 만들어도 게이트를 못 지났다.**
#    `check-clip-motion.py` 는 2026-09-01 에 이미 같은 수정을 받았다(K77) — S38 이 막차였다.
D="$(mk s38_still 'cuts[0]["still"]=True' 2026-08-30)"
t "정지 컷은 계획이 없어도 안 잡는다 (S38 · ADR-0277)" \
  "$(echo "$(run "$D")" | grep -c 'S38 컷0')" "^0$"
# 대조군 — 정지가 아니면 여전히 잡는다(규칙이 헛돌지 않는다)
D="$(mk s38_notstill '' 2026-08-30)"
t "정지가 아닌 컷은 계획이 없으면 여전히 잡는다 (S38 대조군)" \
  "$(echo "$(run "$D")" | grep -c 'S38 컷0')" "^1$"

echo "▶ 자극 4종 (ADR-0034)"
t "훅에 ?·숫자·부정어가 하나도 없으면 잡는다" \
  "$(run "$(mk s_hook 'cuts[0]["vo"]=["그림자가 먼저 도착해 있어"]')")"             "🔺 S41 훅에"
t "S41 은 경고라 렌더를 막지 않는다" \
  "$(run "$(mk s_hookwarn 'cuts[0]["vo"]=["그림자가 먼저 도착해 있어"]')" | grep -c '   - S41')" "^0$"
t "훅에 부정어가 있으면 통과한다" \
  "$(run "$(mk s_neg  'cuts[0]["vo"]=["그림자를 아직 못 뗐어"]')")"                 "계약 통과"
t "같은 클립 인접 컷이 이어지면 잡는다" \
  "$(run "$(mk s_jump 'cuts[0]["clip"]=0; cuts[1]["clip"]=0; cuts[0]["clipFrom"]=0; cuts[1]["clipFrom"]=2')")" \
  "S42 컷1"
t "같은 클립 인접 컷이 건너뛰면 통과한다" \
  "$(run "$(mk s_ok   'cuts[0]["clip"]=0; cuts[1]["clip"]=0; cuts[0]["sec"]=2; cuts[1]["sec"]=2; cuts[0]["clipFrom"]=0; cuts[1]["clipFrom"]=2.5')")" \
  "계약 통과"
t "강조 낱말 하나는 통과한다" \
  "$(run "$(mk s_e1   'cuts[2]["vo"]=["==홱== 돌면 못 따라오겠지"]')")"             "계약 통과"
t "한 컷에 강조가 둘이면 잡는다" \
  "$(run "$(mk s_e2   'cuts[2]["vo"]=["==홱== 돌면 ==못== 따라오겠지"]')")"         "S43 컷2"
t "편에 강조가 넷이면 잡는다" \
  "$(run "$(mk s_e4   '[c.update(vo=["==진짜==로 그랬어"]) for c in cuts[1:5]]')")"  "S43 편에"
t "자막에 [[ 는 여전히 막는다" \
  "$(run "$(mk s_mk   'cuts[2]["vo"]=["홱 돌면 [[못]] 따라오겠지"]')")"             "S13.*자막에"
# 🔴 `//` 는 **글자가 아니라 지시**다 — 폭에서 빼고 잰다(ADR-0246).
#    안 빼면 「//를 쓸수록 자막이 짧아지는」 게이트가 된다(`==강조==` 가 겪은 그 병).
t "// 는 폭에 안 세어진다" \
  "$(python3 -c "
import importlib.util as u
s=u.spec_from_file_location('cs','scripts/check-storyboard.py'); m=u.module_from_spec(s); s.loader.exec_module(m)
print('SAME' if abs(m.cap_width('그래서 물 마시고//싶다고 했고')
                 - m.cap_width('그래서 물 마시고 싶다고 했고')) < 1e-9 else 'DIFF')")" "^SAME$"

echo "▶ 화자 축 (ADR-0033)"
t "speaker 가 없으면 잡는다"    "$(run "$(mk k_no  'meta.pop("speaker",None)')")"    "S44 meta.speaker"
t "speaker 가 both 면 잡는다"   "$(run "$(mk k_bo  'meta["speaker"]="both"')")"      "S44 meta.speaker"
# 🔴 상대가 화자에 따라 뒤집힌다 (S28 · 2026-08-19). parent 편의 상대는 **아이**다 —
#    casting(엄마)을 그대로 요구하면 부모가 자막에서 자기를 3인칭으로 부르게 된다.
t "parent 편은 통과한다" \
  "$(run "$(mk k_par 'meta["speaker"]="parent"; cuts[2]["vo"]=["우리 애는 대답을 안 했어"]')")" \
  "계약 통과"
t "parent 편에 아이가 안 보이면 잡는다" \
  "$(run "$(mk k_nopeer 'meta["speaker"]="parent"')")"                              "S28 자막 .*«아이»"
t "child 편은 여전히 엄마를 요구한다" \
  "$(run "$(mk k_nomom 'cuts[1]["vo"]=["오늘은 그림자를 뗄 거야"]')")"                "S28 자막 .*«엄마»"
# 🔴 인용 금지는 2026-08-19 에 걷어냈다 — 부모가 **자기가 한 말**을 인용하는 건 화자가
#    안 갈리고, 그게 F1 거울 재현의 핵심이다. 막으면 자막만 읽는 사람이 무슨 말인지 모른다.
#    「아이가 자막으로 말하지 않는다」는 규칙은 살아 있되 **사람이 본다**(기계는 누구 인용인지 못 본다).
t "parent 편도 인용을 쓸 수 있다 (자기 인용)" \
  "$(run "$(mk k_selfq 'meta["speaker"]="parent"; cuts[2]["vo"]=["“다들 가잖아” 하고 말았어"]; cuts[3]["vo"]=["우리 애는 대답을 안 했어"]')")" \
  "계약 통과"
t "child 편은 인용을 계속 쓴다"  "$(run "$(mk k_ch  'cuts[2]["vo"]=["“안 갈래” 하고 울어"]')")" "계약 통과"
t "닫힌 착지에 takeaway 를 잘라 붙이면 잡는다" \
  "$(run "$(mk k_cut 'meta["takeaway"]="이제 하나도 안 무서워"; cuts[4]["vo"]=["이제 하나도 안 무서워"]')")" \
  "S48 마지막 컷 자막이"
t "통과 줄에 화자가 찍힌다"      "$(run "$OK")"                                       "화자 child"

echo "▶ 가속 구조 (S50 · 2026-08-19)"
# 🔴 S50 은 **본문(B)에서만** 잰다 — 훅·약속은 여는 자리라 리듬이 다르다.
#    기본 픽스처는 B 가 셋뿐이라 한 컷을 더해 넷으로 만든다(그래야 규칙이 돈다).
B4='cuts.append(dict(cuts[-1], n=9))'
t "본문 뒤가 앞보다 길면 잡는다" \
  "$(run "$(mk a_slow "$B4"'; cuts[2]["sec"]=1.5; cuts[3]["sec"]=1.5; cuts[4]["sec"]=2.0; cuts[5]["sec"]=2.0')")" \
  "S50 본문 뒤 절반이"
t "마지막 본문 컷이 제일 길면 잡는다" \
  "$(run "$(mk a_tail "$B4"'; cuts[2]["sec"]=1.8; cuts[3]["sec"]=1.2; cuts[4]["sec"]=1.2; cuts[5]["sec"]=1.9')")" \
  "S50 마지막 본문 컷이"
t "가속하는 대본은 통과한다" \
  "$(run "$(mk a_ok "$B4"'; cuts[2]["sec"]=2.0; cuts[3]["sec"]=1.8; cuts[4]["sec"]=1.6; cuts[5]["sec"]=1.4')")" \
  "계약 통과"
t "훅을 짧게 쪼개도 안 걸린다 (본문만 보므로)" \
  "$(run "$(mk a_hook "$B4"'; cuts[0]["sec"]=1.2; cuts[1]["sec"]=1.2; cuts[2]["sec"]=2.0; cuts[3]["sec"]=1.8; cuts[4]["sec"]=1.6; cuts[5]["sec"]=1.4')")" \
  "계약 통과"

echo "▶ 종료 코드"
t "실패는 exit 1"           "$(code "$(mk e_fail 'cuts[0]["kind"]="title"')")" "^1$"
t "없는 폴더는 exit 2"      "$(code "$TMP/없음")"                              "^2$"

echo "▶ S30 표정 — 배우별로 집는다 (2026-08-19 사용자 지시 「엄마 아빠 표정도」)"
t "배우별 딕셔너리를 받는다" \
  "$(echo "$(run "$(mk s30_dict 'cuts[1]["face"]={"밀리":"눈이 커진 얼굴","엄마":"말문이 막힌 얼굴"}')")" | grep -c 'S30')" "^0$"
t "배우가 아닌 이름은 잡는다" \
  "$(run "$(mk s30_who 'cuts[1]["face"]={"할머니":"놀란 얼굴"}')")" "S30 컷.*할머니.*배우가 아니다"
t "배우별 표정이 motion 과 같으면 잡는다" \
  "$(run "$(mk s30_same 'cuts[1]["face"]={"엄마":cuts[1]["motion"]}')")" "S30 컷.*\[엄마\].*motion 과 같다"
t "faceStart 도 같은 기준으로 본다" \
  "$(run "$(mk s30_fs 'cuts[1]["faceStart"]={"엄마":cuts[1]["motion"]}')")" "S30 컷.*faceStart\[엄마\]"
t "문자열 한 줄은 그대로 통과(옛 대본)" \
  "$(echo "$(run "$(mk s30_str 'cuts[1]["face"]="눈이 커진 얼굴"')")" | grep -c 'S30')" "^0$"

echo "▶ S92 상대역 표정 override 는 «웃는 부모»로 파생을 덮지 않는다 (2026-09-05 · ADR-0306)"
# 🔴 회귀로 못박는 것: 2026-09-02-옆에서지켜볼때 컷0·컷4 — 맵의 상대역 지시는
#    「눈이 상대에게 오고 눈썹이 올라간다」인데 대본 override 가 「옅게 웃고, 눈은
#    자석 글자를 내려다보며」였다. ADR-0035 가 막으려던 «흐뭇하게 웃는 부모»를
#    대본이 스스로 적어 넣은 것이고, S30 은 그걸 못 본다.
t "상대역 override 가 웃으면 잡는다" \
  "$(run "$(mk s92_smile 'cuts[1]["face"]={"엄마":"입꼬리가 부드럽게 올라가 옅게 웃는다"}')")" \
  "S92 컷1.face\[엄마\] 가 웃는다"
# 🔴 부정형을 웃음으로 읽으면 규칙이 **정반대로** 돈다 — 맵의 상대역 지시에 흔한 꼴이다
t "«웃지 않는다»는 안 잡는다" \
  "$(echo "$(run "$(mk s92_not 'cuts[1]["face"]={"엄마":"눈이 크게 떠지고 눈썹 안쪽이 올라간다. 🔴 웃지 않는다"}')")" | grep -c 'S92')" "^0$"
# 🔴 감정의 주인은 안 본다 — 아이가 웃는 건 장면이 시키는 일이다
t "감정의 주인이 웃는 건 안 잡는다" \
  "$(echo "$(run "$(mk s92_subj 'cuts[1]["face"]={"밀리":"환하게 웃는다"}')")" | grep -c 'S92')" "^0$"
# 🔴 대조군 — **맵이 웃으라고 한 자리**(컷4 기쁨: other 가 「아주 옅게 웃는다」)에서는
#    override 가 웃어도 통과여야 한다. 이게 없으면 「전부 잡는다」와 구분이 안 된다
t "파생이 웃는 규칙이면 통과" \
  "$(echo "$(run "$(mk s92_ok 'cuts[4]["face"]={"엄마":"입꼬리가 올라가 옅게 웃는다"}')")" | grep -c 'S92')" "^0$"
# 🔴 옛 대본(문자열 한 줄)은 감정의 주인 몫이라 이 규칙의 대상이 아니다
t "문자열 한 줄은 대상이 아니다" \
  "$(echo "$(run "$(mk s92_str 'cuts[1]["face"]="환하게 웃는다"')")" | grep -c 'S92')" "^0$"
# 🔴 **부정어는 절 끝까지 찾는다** (2026-09-05 정정 · 재고 전수 검증에서 잡혔다).
#    「웃음이 하나도 남아 있지 **않**고,」 — `않` 이 13번째 글자였고 옛 창이 12였다.
#    부정문을 웃음으로 읽으면 규칙이 **정반대로** 돈다(오탐 한 건이 아니라 판정 뒤집힘).
t "절 끝까지 부정어를 찾는다" \
  "$(echo "$(run "$(mk s92_neg 'cuts[1]["face"]={"엄마":"입이 완전히 평평하게 다물려 웃음이 하나도 남아 있지 않고, 입꼬리가 아래로 내려간다"}')")" | grep -c 'S92')" "^0$"
# 🔴 **출구가 있어야 한다** (A6 — 고칠 수 없는 실패로 게이트를 붉게 두면 검사기를 안 믿는다).
#    실측 계기: 「아무렇지않은척」의 토리 짓궂은 웃음·밀리의 «입만 웃는» 가짜 웃음은
#    그 편의 사건 자체다. 막을 것과 지킬 것이 문장으로 안 갈린다.
t "smileOk 에 이유를 적으면 통과" \
  "$(echo "$(run "$(mk s92_ok2 'cuts[1]["face"]={"엄마":"환하게 웃는다"}; cuts[1]["smileOk"]="이 편의 사건이 그 웃음이다 — 짓궂게 웃는 얼굴"')")" | grep -c '^   - S92')" "^0$"
t "수용은 조용히 넘어가지 않는다" \
  "$(run "$(mk s92_ok3 'cuts[1]["face"]={"엄마":"환하게 웃는다"}; cuts[1]["smileOk"]="이 편의 사건이 그 웃음이다 — 짓궂게 웃는 얼굴"')")" \
  '🔺 S92 컷1 상대역이 웃습니다'
# 🔴 빈 값·true 로는 안 열린다 — 이유가 없으면 그냥 반려다
t "이유 없는 smileOk 는 안 열린다" \
  "$(run "$(mk s92_ok4 'cuts[1]["face"]={"엄마":"환하게 웃는다"}; cuts[1]["smileOk"]=True')")" \
  "S92 컷1.face\[엄마\] 가 웃는다"

echo "▶ S51 SCENE 에 표정을 쓰지 않는다 (2026-08-19 A/B 실측 — FACE 가 SCENE 을 이겼다)"
t "안 구운 컷은 하드 실패" \
  "$(run "$(mk s51 'cuts[1]["scene"]=cuts[1]["scene"]+" 엄마는 눈썹을 모으고 입을 다물었다."')")" \
  "S51 컷.*눈썹"
t "무엇이 걸렸는지 낱말로 알려준다" \
  "$(run "$(mk s51w 'cuts[1]["scene"]=cuts[1]["scene"]+" 밀리는 웃지 않는다."')")" "S51 컷.*웃지"
t "표정이 없는 SCENE 은 통과" \
  "$(echo "$(run "$(mk s51ok 'cuts[1]["scene"]=cuts[1]["scene"]+" 밀리가 문간 쪽을 돌아본다."')")" | grep -c 'S51')" "^0$"
# 🔴 이미 구운 컷은 경고다 — 재고를 다시 굽지 않기로 했다(ADR-0035 ⑦)
D51="$(mk s51baked 'cuts[1]["scene"]=cuts[1]["scene"]+" 엄마는 눈썹을 모았다."')"
mkdir -p "$D51/scenes" && : > "$D51/scenes/cut1.png"
t "이미 구운 컷은 경고로 내린다" "$(run "$D51")" "🔺 S51 컷1.*막지 않습니다"
t "구운 컷은 실패 목록에 안 들어간다" "$(run "$D51" | grep -c '   - S51')" "^0$"

echo "▶ S52·S53 SC 비트 시트 (ADR-0037 · REEL-SITCOM §1)"
# SC 픽스처: 기존 대본을 SC 로 뒤집고 비트를 단다. 장면 컷 6개 가정이 아니라
# 실제 컷 수에 맞춰 비트를 배분한다 — 픽스처가 대본 구조에 결합하지 않게.
SCOK='
d["meta"]["format"]="SC"; d["meta"]["speaker"]="parent"; d["meta"]["gag"]="룰오브쓰리"
sc=[c for c in cuts if c.get("kind")=="scene"]
bs=["setup","trigger"]+["esc"]*(len(sc)-5)+["esc","turn","button"] if len(sc)>=5 else ["setup","trigger","esc","turn","button"][:len(sc)]
for c,b in zip(sc,bs): c["beat"]=b
'
t "비트가 갖춰지면 통과" "$(run "$(mk sc_ok "$SCOK")")" "계약 통과"
t "beat 없는 컷은 잡는다" "$(run "$(mk sc_nb "$SCOK"'
sc[2].pop("beat")')")" "S52 컷.*beat"
t "turn 이 없으면 잡는다" "$(run "$(mk sc_nt "$SCOK"'
[c.update(beat="esc") for c in sc if c.get("beat")=="turn"]')")" "S52 비트 turn"
t "순서 역행을 잡는다" "$(run "$(mk sc_ord "$SCOK"'
sc[0]["beat"],sc[-2]["beat"]=sc[-2]["beat"],sc[0]["beat"]')")" "S52 비트 순서"
t "버튼의 교훈 표지를 잡는다" "$(run "$(mk sc_moral "$SCOK"'
sc[-1]["vo"]=["오늘 하나 깨달았어요"]')")" "S53 버튼"
t "meta.gag 없으면 잡는다" "$(run "$(mk sc_gag "$SCOK"'
d["meta"].pop("gag")')")" "S52 meta.gag"
# 🔴 SC 형제가 이력을 오염시키지 않는다 (2026-08-19 발행 세션 신고 — 실제로 났던 사고)
D46="$(mk s46_pollute 'd["meta"]["speaker"]="child"')"
python3 - "$D46" <<'PY46'
import json, os, sys, shutil
d46 = sys.argv[1]; drafts = os.path.dirname(d46)
# reverse 정렬에서 맨 앞에 오도록 큰 이름의 SC 형제를 심는다 (마트드러눕기 사고 재현)
sib = os.path.join(drafts, "9999-12-31-sc형제")
os.makedirs(os.path.join(sib), exist_ok=True)
src = json.load(open(os.path.join(d46, "storyboard.json"), encoding="utf-8"))
src["meta"]["format"] = "SC"; src["meta"]["speaker"] = "parent"
json.dump(src, open(os.path.join(sib, "storyboard.json"), "w", encoding="utf-8"), ensure_ascii=False)
PY46
t "SC 형제는 화자 이력에 안 들어간다" "$(echo "$(run "$D46")" | grep -c 'S46')" "^0$"

t "tag(펀치 뒤 한 박자)는 통과한다" \
  "$(run "$(mk sc_tag "$SCOK"'
tg=dict(sc[-2]); tg["beat"]="tag"; tg["n"]=9
d["cuts"].insert(d["cuts"].index(sc[-1]), tg)')")" "계약 통과"
t "tag 가 turn 앞이면 잡는다" \
  "$(run "$(mk sc_tagord "$SCOK"'
sc[2]["beat"]="tag"')")" "S52 비트 순서"

echo "▶ S55 SC 대사 문장 층 (REEL-SITCOM §2-5)"
t "조크 설명어를 잡는다" "$(run "$(mk s55_ex "$SCOK"'
sc[2]["vo"]=["황당하게 바닥에 누웠어"]')")" "S55 컷.*조크 설명어"
t "배우 이름 중계를 잡는다" "$(run "$(mk s55_relay "$SCOK"'
sc[2]["vo"]=["밀리가 바닥에 누웠어"]')")" "S55 컷.*중계"
t "인용은 중계가 아니다" "$(echo "$(run "$(mk s55_q "$SCOK"'
sc[2]["vo"]=["“밀리가 먼저 그랬어”"]')")" | grep -c 'S55')" "^0$"
t "펀치 줄의 추상어를 잡는다" "$(run "$(mk s55_ab "$SCOK"'
sc[-1]["vo"]=["엄마 마음도 무너졌어"]')")" "S55 컷.*추상어"
t "펀치의 해설 어미를 잡는다" "$(run "$(mk s55_tr "$SCOK"'
sc[-1]["vo"]=["애들은 원래 그런 것 같아"]')")" "S55 컷.*해설 어미"
t "esc 컷의 추상어는 안 잡는다 (펀치 자리만)" "$(echo "$(run "$(mk s55_esc "$SCOK"'
sc[2]["vo"]=["생각할 틈도 없었어"]')")" | grep -c 'S55')" "^0$"

# ══ 내용 관문 (S56·S57 + S54 면제 축소 — SUBSTANCE.md · ADR-0040) ═══════════
# 형식 관문 전부 통과 + «대사가 완벽하게 재미없다»(2026-08-20 사용자)에서 나왔다.
# $F3/$DENS 는 위 S54 블록의 것(listKind=list · 페이오프 = rank 3)을 그대로 쓴다.
echo "▶ 내용 관문 (S56·S57 · SUBSTANCE.md)"
t "놀라움 선언어를 경고한다 (S56)" "$(run "$(mk s56_surp "$DENS"'
d["cuts"][2]["vo"] = ["사실은 하나만 남거든"]')")" "S56 컷.*놀라움을 선언"
t "SC 자막은 S56 을 안 받는다 (S55 소관)" "$(echo "$(run "$(mk s56_sc "$SCOK"'
sc[2]["vo"]=["의외로 조용했거든"]')")" | grep -c 'S56')" "^0$"
t "밀도 항목이 페이오프 자리에 없으면 경고한다 (S57)" "$(run "$(mk s57_wrong "$DENS"'
d["cuts"][2]["vo"] = ["여덟 살까진 어렵거든"]
d["meta"]["density"]["claim"] = "여덟 살까진 어렵거든"')")" "S57 밀도 항목이 rank \[1\]"
t "페이오프 자리의 밀도는 통과한다 (S57 무발동)" "$(echo "$(run "$(mk s57_ok "$DENS"'
d["cuts"][10]["vo"] = ["여덟 살까진 어렵거든"]
d["meta"]["density"]["claim"] = "여덟 살까진 어렵거든"')")" | grep -c 'S57')" "^0$"
# S58 — 훅 문형 기록 (HOOK-BANK · A안 2026-08-21). 경고 전용 · 신설일 이후 편부터.
t "신설일 이후 편에 hookFormula 없으면 경고한다 (S58)" \
  "$(run "$(mk s58_none "$DENS" 2026-08-22)")" "S58 meta.hookFormula 가 없다"
t "신설일 이전 재고는 조르지 않는다 (S58)" \
  "$(echo "$(run "$(mk s58_old "$DENS" 2026-08-20)")" | grep -c 'S58')" "^0$"
t "은행 slug 는 통과한다 (S58)" "$(echo "$(run "$(mk s58_ok "$DENS"'
d["meta"]["hookFormula"] = "myth-deny"' 2026-08-22)")" | grep -c 'S58')" "^0$"
t "은행 밖 slug 를 경고한다 (S58)" "$(run "$(mk s58_orphan "$DENS"'
d["meta"]["hookFormula"] = "no-such-formula"' 2026-08-22)")" "S58 .*HOOK-BANK.md 에 없다"
# S59 — 착지 = 연구 구간 (ADR-0055 · 2026-08-24 신설). 옛 규칙 «열린 착지 의무»를 갈음했다.
# 🔴 **뒤집힌 자리다** — 사흘 전(2026-08-21)에는 `open` 이 의무였고 지금은 `open` 이 반려다.
#    그래서 양쪽을 다 못박는다: 신설일 이후엔 resolved 도 open 도 걸리고 research 만 통과한다.
POLL='
d["meta"]["landing"] = "open"
d["meta"]["landQ"] = "먼저 다가갈까요?"
d["meta"]["landChoices"] = ["먼저 다가간다", "올 때까지 기다린다"]
d["meta"]["landSec"] = 2.5
d["meta"].pop("takeaway", None)
d["meta"]["side"] = 0
d["meta"]["sideWhy"] = "기다리면 서로 어색해져서"'
RESLAND='
d["meta"]["landing"] = "research"
d["meta"].pop("takeaway", None)
d["meta"]["research"] = {"journal":"J · 2014","q":"질문",
  "rows":[{"n":"3세","items":[{"ok":True,"t":"말한다"}]}],"src":"출처 (2014)"}
d["cuts"].append(dict(d["cuts"][-1], n=90, rcard=True, vo=["연구 한 줄이에요"]))
d["cuts"][-1].pop("rank", None); d["cuts"][-1].pop("label", None)
d["cuts"][-1].pop("motion", None)
_pk = dict(d["cuts"][0], n=91, seg="H", rcard=True, rpeek=True, vo=["영상 끝까지 보시면"])
_pk.pop("rank", None); _pk.pop("label", None); _pk.pop("motion", None)
d["cuts"].insert(1, _pk)'
t "신설일 이후 resolved 를 잡는다 (S59)" "$(run "$(mk s59_res "$DENS" 2026-08-25)")" "S59 landing=resolved"
t "신설일 이후 open 도 잡는다 (S59)" "$(run "$(mk s59_open "$DENS$POLL" 2026-08-25)")" "S59 landing=open"
t "research 면 통과한다 (S59)" "$(run "$(mk s59_ok "$TTL$DENS$RESLAND" 2026-08-25)")" "계약 통과"
t "신설일 이전 재고 open 은 면제 (S59)" "$(echo "$(run "$(mk s59_old "$DENS$POLL" 2026-08-22)")" | grep -c 'S59')" "^0$"
# 🔴 지목 승격 (ADR-0055 §5) — 사용자가 다시 만들라고 한 두 편은 날짜가 신설일 이전이어도
#    새 골격을 따른다. 폴더명으로 건다(RESEARCH_LANDING_OPTIN · NFC 정규화).
t "지목한 편은 날짜와 무관하게 승격한다 (S59)" "$(run "$(mk 거짓말 "$DENS$POLL" 2026-08-17)")" "S59 landing=open"

# 🔴 S4·S7 — 연구 구간이 전 형식 의무가 되며 같이 열린 자리 둘 (ADR-0055).
#    ① 드라마·SC 컷 상한(5~8)에 연구 컷 수를 더한다 — 안 더하면 연구를 넣는 순간 전부 죽는다
#    ② 연구 컷은 motion 을 안 받는다 — 클립을 안 굽는 컷이라 «굽지도 않을 동작»을 지어내게 된다
t "SC 도 연구 컷만큼 컷 상한이 는다 (S4)" "$(run "$(mk s4_sc_rc '
'"$TTL"'
d["meta"]["format"] = "SC"
d["meta"]["gag"] = "룰오브쓰리"
for _c, _b in zip(d["cuts"], ["setup", "trigger", "esc", "turn", "button"]):
    _c["beat"] = _b'"$RESLAND" 2026-08-25)")" "계약 통과"
t "연구 컷에 motion 이 없어도 통과한다 (S7)" "$(echo "$(run "$(mk s7_rc "$DENS$RESLAND" 2026-08-25)")" | grep -c "S7 ")" "^0$"
t "연구 컷이 아니면 motion 을 여전히 요구한다 (S7)" "$(run "$(mk s7_plain "$DENS"'
d["cuts"][3].pop("motion", None)' 2026-08-25)")" "S7 컷.*motion 이 비었다"

# S31 — research 착지는 **카드에 실릴 문구를 하나도 안 들고 있다** (ADR-0055 §2)
t "research 인데 landQ 가 남으면 잡는다 (S31)" "$(run "$(mk s31_rq "$DENS$RESLAND"'
d["meta"]["landQ"] = "먼저 다가갈까요?"' 2026-08-25)")" "S31 landing=research 인데 meta.landQ"
t "research 인데 takeaway 가 남으면 잡는다 (S31)" "$(run "$(mk s31_rt "$DENS$RESLAND"'
d["meta"]["takeaway"] = "손바닥에 표시를 남긴다"' 2026-08-25)")" "S31 landing=research 인데 meta.takeaway"

# S60 — research 착지면 «연구 구간 없음»이 **경고가 아니라 실패**다 (ADR-0055 §4).
#   착지를 연구에 맡겼는데 연구가 없으면 꼬리에 CTA 만 남는다.
t "research 인데 연구 구간이 없으면 실패다 (S60)" "$(run "$(mk s60_rnone "$DENS"'
d["meta"]["landing"] = "research"
d["meta"].pop("takeaway", None)' 2026-08-25)")" "계약 검사 실패"

# 🔴 S78 — 예고 컷. 2026-08-24 에 «요구»로 생겼다가 2026-08-28 에 **금지로 뒤집혔다**
#   (ADR-0119 — 게시 1위가 noPeek 편이었고 심판 둘이 예고 컷의 어투 튐을 짚었다).
#   🔴 이 절이 그때 같이 안 옮겨졌다 (2026-08-29 실측). 나흘 동안 여기는 **폐지된 규칙을**
#      단언하고 있었고, 「S78 예고 컷이 없다」·「S78 예고 컷이 본문」은 검사기에 없는 문구다.
#      그런데 픽스처의 제목도 같이 낡아서(F3 인데 $TTL 이 빠져 S20·S64 가 먼저 터졌다)
#      **빨간 줄이 「제목이 틀렸다」로 읽혔다** — 낡은 픽스처가 낡은 단언을 가린 셈이다.
#      그래서 아래는 «계약 통과»가 아니라 **S78 줄의 개수**로 잰다(§S65·S67·S68 절과 같은 이유).
#   🔴 판정 축이 둘이다: ①폐지일(2026-08-28) 이후면 rpeek 은 **있는 것만으로** 반려
#      ②자리를 안 가린다 — 옛 규칙은 훅·약속이면 봐줬지만 지금은 본문도 같은 반려다.
PEEK='
d["meta"]["landing"] = "research"
d["meta"].pop("takeaway", None)
d["meta"]["research"] = {"journal":"J · 2014","q":"질문",
  "rows":[{"n":"3세","items":[{"ok":True,"t":"말한다"}]}],"src":"출처 (2014)"}
d["cuts"].append(dict(d["cuts"][-1], n=90, rcard=True, vo=["연구 한 줄이에요"]))
d["cuts"][-1].pop("rank", None); d["cuts"][-1].pop("label", None)
d["cuts"][-1].pop("motion", None)'
# 예고 컷을 훅(H) 자리에 / 본문(B) 자리에 꽂는 변형 — 자리만 다르고 나머지는 같다.
RPEEK_H='
_p = dict(d["cuts"][0], n=91, seg="H", rcard=True, rpeek=True, vo=["영상 끝까지 보시면"])
_p.pop("rank", None); _p.pop("label", None); _p.pop("motion", None)
d["cuts"].insert(1, _p)'
RPEEK_B='
_p = dict(d["cuts"][0], n=91, seg="B", rcard=True, rpeek=True, vo=["영상 끝까지 보시면"])
_p.pop("rank", None); _p.pop("label", None); _p.pop("motion", None)
d["cuts"].insert(3, _p)'
# 🔴 이 한 줄이 2026-08-29 까지 «없던» 시험이다 — ADR-0119 의 반전이 `if _needs_rcard and
#    not any(rpeek…)` **안**에 남아서, rpeek 이 하나도 없을 때만 도는 가지가 rpeek 을 찾고
#    있었다. 즉 새 금지는 나흘 내내 **한 번도 안 돌았다**. 여기가 그 자리를 못박는다.
t "폐지일 이후 예고 컷을 잡는다 (S78 · ADR-0119)" \
  "$(echo "$(run "$(mk s61_after "$TTL$DENS$PEEK$RPEEK_H" 2026-08-29)")" | grep -c 'S78 컷.*예고 컷')" "^1$"
t "예고 컷은 자리를 안 가린다 — 본문도 같은 반려 (S78)" \
  "$(echo "$(run "$(mk s61_afterb "$TTL$DENS$PEEK$RPEEK_B" 2026-08-29)")" | grep -c 'S78 컷.*예고 컷')" "^1$"
# 🔴 폐지된 «요구»가 되살아나지 않는가 — 예고가 **없는** 신설일 이후 편은 조용해야 한다
t "예고가 없으면 이제 조용하다 (S78 요구 폐지)" \
  "$(echo "$(run "$(mk s61_none "$TTL$DENS$PEEK" 2026-08-29)")" | grep -c 'S78')" "^0$"
t "예고가 있으면 통과한다 (S78 · 폐지일 이전)" "$(run "$(mk s61_ok "$TTL$DENS$PEEK$RPEEK_H" 2026-08-25)")" "계약 통과"
# 🔴 양방향 — 면제 쪽도 **예고를 든 채로** 재야 한다. 예고 없는 픽스처로 「0건」을 재면
#    소급 면제가 아니라 «아무것도 안 재는» 상태를 재게 된다 (LESSONS).
t "폐지일 이전 재고는 예고가 있어도 면제 (S78)" \
  "$(echo "$(run "$(mk s61_old "$TTL$DENS$PEEK$RPEEK_H" 2026-08-22)")" | grep -c 'S78')" "^0$"

# S60 — 연구 구간 (ADR-0043 · F3 전용 · 경고)
t "F3 에 연구 구간이 없으면 경고한다 (S60)" "$(run "$(mk s60_none "$DENS")")" "S60 연구 구간이 없다"
# 🔴 전 형식으로 넓혔다 (2026-08-23 · ADR-0046 이 0043 §1 을 갈음). 사용자 확정:
#    «릴스 마지막은 선생님이 나와서 연구 주제에 맞춰서 — 전문성 보여주는 방식».
#    ADR-0043 은 «드라마엔 넣지 않는다»였다. 뒤집힌 자리라 드라마 픽스처로 못박는다.
# 🔴 연구 컷은 장면 상한(S4)에 안 센다 — 드라마도 F3 와 같다 (ADR-0046).
#    이 예외가 F3 에만 있어서, 드라마에 연구 구간을 넣자마자 «장면이 9개» 로 막혔다.
t "연구 컷은 드라마 장면 상한에 안 센다 (S4)" \
  "$(echo "$(run "$(mk s4_rc 'pass' 2026-08-23)")" | grep -c 'S4 장면이')" "^0$"
t "드라마(F1)에도 연구 구간을 요구한다 (S60)" \
  "$(run "$(mk s60_f1 'pass' 2026-08-23)")" "S60 연구 구간이 없다"
t "F2 도 요구한다 (S60)" \
  "$(run "$(mk s60_f2 'd["meta"]["format"] = "F2"' 2026-08-23)")" "S60 연구 구간이 없다"
t "SC 도 요구한다 (S60)" \
  "$(run "$(mk s60_sc 'd["meta"]["format"] = "SC"' 2026-08-23)")" "S60 연구 구간이 없다"
# 🔴 소급 면제 — 신설일 이전 드라마 재고(미워 F1 · 깜깜한방 F2 · 마트드러눕기 SC)는 조르지 않는다.
#    S54·S59 와 같은 장치다. 이게 없으면 지난 편을 열 때마다 못 고칠 경고가 뜬다.
t "신설일 이전 드라마는 면제다 (S60)" \
  "$(echo "$(run "$(mk s60_old 'pass' 2026-08-22)")" | grep -c 'S60')" "^0$"
t "연구 구간이 있으면 조용하다 (S60)" "$(echo "$(run "$(mk s60_ok "$DENS"'
d["meta"]["research"] = {"journal":"J · 2014","q":"질문",
  "rows":[{"n":"3세","items":[{"ok":True,"t":"말한다"}]}],"src":"출처 (2014)"}
d["cuts"].append(dict(d["cuts"][-1], n=90, rcard=True, vo=["연구 한 줄이에요"]))
d["cuts"][-1].pop("rank", None); d["cuts"][-1].pop("label", None)')")" | grep -c 'S60')" "^0$"

echo "▶ S9 연구 컷은 3인칭을 쓸 수 있다 (2026-08-24)"
# 🔴 NOT_MILLI(아이는·부모는…)는 「밀리가 쓸 수 없는 3인칭」 목록인데, 연구 카드는
#    이야기 선생님이 남의 연구를 설명하는 자리다 — 거기선 3인칭이 훈계가 아니라 인용이다.
#    🔴 PREACH(~세요·중요해)는 면제 안 한다 — 선생님도 가르치지 않고 보여준다.
t "연구 컷의 «아이는»은 통과한다 (S9)" \
  "$(echo "$(run "$(mk s9_rc '
cuts.append(dict(cuts[-1], n=90, seg="B", rcard=True, vo=["어느 교실에나 이런 아이는 있어요"]))
d["meta"]["research"]={"journal":"J · 2014","q":"질문","bars":[{"name":"가","val":"1%","pct":10}],"src":"출처"}
')")" | grep -c 'S9 컷90')" "^0$"
t "보통 컷의 «아이는»은 여전히 잡는다 (S9)" \
  "$(run "$(mk s9_plain 'cuts[2]["vo"][0]="요즘 아이는 다 그래요"')")" "S9 컷2.*아이는"
t "연구 컷의 «~세요»는 안 잡는다 — 선생님은 다른 화자다 (S9 · ADR-0362)" \
  "$(echo "$(run "$(mk s9_rc_preach '
cuts.append(dict(cuts[-1], n=91, seg="B", rcard=True, vo=["오늘부터 이렇게 해보세요"]))
d["meta"]["research"]={"journal":"J · 2014","q":"질문","bars":[{"name":"가","val":"1%","pct":10}],"src":"출처"}
')")" | grep -c 'S9 컷91')" "^0$"

echo "▶ S50 가속은 연구 컷을 빼고 잰다 (2026-08-24)"
# 🔴 연구 카드 길이는 «막대·출처가 몇 줄이냐»가 정하지 이야기 텐션이 아니다.
#    본문 뒤쪽에 긴 연구 컷을 넣으면, 근거를 성실히 넣을수록 가속 규칙에 걸렸다.
t "뒤쪽 긴 연구 컷은 가속을 안 깬다 (S50)" \
  "$(echo "$(run "$(mk s50_rc '
_b=[c for c in cuts if c["seg"]=="B"]
for c,v in zip(_b,[3.6,2.8,2.6,3.0]): c["sec"]=v
cuts.append(dict(_b[-1], n=90, seg="B", sec=4.6, rcard=True, vo=["연구 한 줄이에요"]))
d["meta"]["research"]={"journal":"J · 2014","q":"질문","bars":[{"name":"가","val":"1%","pct":10}],"src":"출처"}
')")" | grep -c 'S50')" "^0$"
# 같은 배치인데 연구 컷이 «보통 컷»이면 여전히 잡아야 한다 — 면제가 너무 넓지 않은지 본다
t "보통 컷이 뒤에서 길면 여전히 잡는다 (S50)" \
  "$(run "$(mk s50_plain '
_b=[c for c in cuts if c["seg"]=="B"]
for c,v in zip(_b,[3.6,2.8,2.6,3.0]): c["sec"]=v
cuts.append(dict(_b[-1], n=90, seg="B", sec=4.6, vo=["보통 자막이에요"]))
')")" "S50 본문 뒤 절반이"

echo "▶ S20 제목 두 줄 · 훅 크기 (2026-08-24 · ADR-0049)"
# 🔴 앞줄 14자 · 뒷줄 7자 · 한 줄로 쓰면 8자. 레퍼런스 실측(글자 113px)에 맞춘 값이라
#    글자수를 늘리면 두 줄로 꺾여 띠 높이(TTL_Y 560)가 무너진다 — CSS 와 계약 관계.
t "뒷줄이 길면 잡는다 (S20)" \
  "$(run "$(mk s20_main 'd["meta"]["title"]="친구를 못 사귀는 아이//먼저 거는 말 3가지"' 2026-08-25)")" \
  "S20 제목 뒷줄이"
t "앞줄이 길면 잡는다 (S20)" \
  "$(run "$(mk s20_lead 'd["meta"]["title"]="아침마다 현관에서 안 떨어지는 우리 아이//말 3가지"' 2026-08-25)")" \
  "S20 제목 앞줄이"
t "규격 안이면 통과한다 (S20)" \
  "$(echo "$(run "$(mk s20_ok 'd["meta"]["title"]="친구를 못 사귀는 아이//말 3가지"' 2026-08-25)")" | grep -c 'S20')" "^0$"
t "한 줄 제목은 8자까지 (S20)" \
  "$(run "$(mk s20_solo 'd["meta"]["title"]="현관에서 안 떨어지는 아이"' 2026-08-25)")" \
  "S20 meta.title 이 .*자 — 한 줄로 쓰면"
t "세 줄로 가르면 잡는다 (S20)" \
  "$(run "$(mk s20_three 'd["meta"]["title"]="가//나//다 3가지"' 2026-08-25)")" "S20 meta.title 이 3줄"
t "신설일 이전 재고는 옛 한 줄 상한 (S20)" \
  "$(echo "$(run "$(mk s20_old 'd["meta"]["title"]="현관에서 안 떨어지는 아이"' 2026-08-23)")" | grep -c 'S20')" "^0$"

echo "▶ S64 제목이 약속을 거는가 (2026-08-24 · ADR-0048 §1)"
# 🔴 기본 픽스처는 2026-08-20 이라 소급 면제 안에 있다 — 신설일 이후 날짜를 줘야 규칙이 돈다.
t "드라마 제목이 아무 약속도 안 걸면 잡는다 (S64)" \
  "$(run "$(mk s64_bare 'd["meta"]["title"]="현관에서 안 떨어지는 아이"' 2026-08-25)")" \
  "S64 제목이 \*\*아무 약속도 안 건다\*\*"
t "약속어가 있으면 통과한다 (S64)" \
  "$(echo "$(run "$(mk s64_promise 'd["meta"]["title"]="안 떨어지는 아이의 진짜 이유"; d["meta"]["payoff"]=3' 2026-08-25)")" | grep -c 'S64')" "^0$"
t "개수가 있으면 통과한다 (S64)" \
  "$(echo "$(run "$(mk s64_count 'd["meta"]["title"]="현관에서 쓰는 말 3가지"' 2026-08-25)")" | grep -c 'S64')" "^0$"
# 🔴 단위 없이 숫자로 끝나는 실제 표본 제목 — @benchmark_b 「말 습관 10」 (♡N)
t "숫자로 끝나는 제목도 통과한다 (S64)" \
  "$(echo "$(run "$(mk s64_tail 'd["meta"]["title"]="예의바른 아이로 키우는 말 습관 10"' 2026-08-25)")" | grep -c 'S64')" "^0$"
# 🔴 나이는 개수가 아니다 — `\d` 만 봤으면 여기서 새어 나갔다
t "나이는 개수로 안 쳐준다 (S64)" \
  "$(run "$(mk s64_age 'd["meta"]["title"]="7세 아이가 우는 순간"' 2026-08-25)")" \
  "S64 제목이 \*\*아무 약속도 안 건다\*\*"
t "F3 는 약속어로는 안 되고 개수를 요구한다 (S64)" \
  "$(run "$(mk s64_f3 "$F3"'
d["meta"]["title"]="아이가 안 듣는 진짜 이유"' 2026-08-25)")" "S64 F3 제목에 \*\*개수가 없다\*\*"
t "신설일 이전 재고는 면제다 (S64)" \
  "$(echo "$(run "$(mk s64_old 'd["meta"]["title"]="현관에서 안 떨어지는 아이"' 2026-08-23)")" | grep -c 'S64')" "^0$"

# R2 — 재건은 신설 규칙을 따른다: 밀도를 «스스로 들면» 옛 날짜(면제 대상)여도 검사한다.
t "옛 날짜라도 밀도를 들면 검사한다 (R2)" "$(run "$(mk r2_selfdens "$DENS"'
d["meta"]["density"]["source"] = "README.md"' 2026-08-17)")" "S54 .*근거 원장"
t "옛 날짜 + 밀도 없음은 여전히 면제다" "$(run "$(mk r2_exempt "$F3" 2026-08-17)")" "S54 밀도\(면제\)"
# D6 (ADR-0041) — 페이오프 항목만 3컷(사실·구체·아이의 말)을 받는다. «아는 둘은 짧게,
# 모르는 하나는 길게». 밀도 사실이 폭 13 한 줄에 안 들어가 일반론으로 순화되는 사고 방지.
# 🔴 ADR-0044 로 «모든 항목이 3컷» 이 됐다 — 전에는 페이오프만 3컷이었다(ADR-0041).
t "항목이 4컷이면 잡는다 (ADR-0044)" "$(run "$(mk d6_four "$DENS"'
d["cuts"].insert(4, dict(d["cuts"][2], n=61, vo=["그냥 한 줄 더라서"]))')")" "S22 항목 \[1\] 의 컷 수가 틀렸다"
# 🔴 **짧은 항목은 «실패»가 아니라 «경고»다** (2026-08-26). 「줄을 일부러 뺐다면 그대로
#    두세요 — 항목마다 박자가 달라지는 건 압니다」로 의도해서 내린 것이라, 실패를 기대하던
#    이 테스트가 깨졌다. 완화를 되돌리는 게 아니라 **테스트가 새 심각도를 재게** 고친다.
#    긴 쪽(위 4컷 테스트)은 여전히 실패다 — 그건 그대로 둔다.
# 🔴 빼는 컷은 **[실물]**(cuts[3])이다 — [해석](cuts[4])이 아니다 (2026-08-26).
#    [해석] 을 빼면 항목의 마지막 컷이 인용 «"나 안 그랬어"» 가 되어 **S39(인과 표지)가
#    같이 터진다.** 그러면 이 픽스처는 한 군데가 아니라 두 군데가 망가진 것이라, S22 를
#    통째로 지워도 계약은 여전히 «실패»로 빨개져 무엇이 잡았는지 알 수 없다(이 파일 머리말).
#    [실물] 을 빼면 이유가 [해석]«장난감을 숨기려고요» 에 남아 S39 가 조용하다 —
#    그리고 이게 완화를 부른 **실제 사례**이기도 하다(호명 줄이 이미 한 말이라 되풀이라서
#    사용자가 [실물] 줄을 뺐다 · check-storyboard.py S22 주석).
t "항목이 2컷이면 «경고»한다 (ADR-0044)" "$(run "$(mk d6_two "$DENS"'
del d["cuts"][3]')")" "🔺 S22 항목 \[1\] 이 .*컷보다 짧습니다"
# T3 — 연구 배지 (density.badge · A안). 폭만 계약이 본다 — pill 은 nowrap 이라 넘치면 밖으로 나간다.
t "배지가 짧으면 통과한다 (T3)" "$(run "$(mk t3_badge_ok "$DENS"'
d["meta"]["density"]["badge"] = "아이 268명 실험"')")" "계약 통과"
t "배지 폭 초과를 잡는다 (T3)" "$(run "$(mk t3_badge_wide "$DENS"'
d["meta"]["density"]["badge"] = "삼세부터 칠세까지 아동 이백육십팔 명을 삼 년간 추적한 실험"')")" "S54 meta.density.badge 폭"

echo "▶ 강제 문구의 소급 면제 (ADR-0088 일반화 · _dated)"
# 🔴 **양방향으로 시험한다.** 이 레포는 「픽스처가 소급 면제일 이전이면 그 스위트는
#    아무것도 검사하지 않는다 — 초록불인 채로」를 이미 겪었다(LESSONS). 한쪽만 보면
#    그 병을 되풀이한다: 옛 편이 옛 문구로 통과하는 것과 **새 편이 새 문구를 요구하는 것**이
#    둘 다 참이어야 한다. 실제 사고도 그랬다 — 상수만 바꾸자 재고 7편이 반려됐다.
#
# 🔴 판정은 «계약 통과»가 아니라 **S16 soft 줄의 유무**로 한다. mk() 기본 픽스처는
#    2026-08-20 규격이라 늦은 날짜를 주면 S20·S59·S78·S64(각자 자기 신설일이 있다)에
#    같이 걸린다 — 그걸로 판정하면 이 시험이 «다른 규칙의 상태»를 재게 된다.
NEWSOFT='동화를 읽는 아이에서 동화를 만드는 아이로, 곧 나와요.//[[프로필 링크]]에서 먼저 알려드려요.'
OLDSOFT='아이가 직접 만드는 동화책, 곧 나와요.//[[프로필 링크]]에서 먼저 알려드려요.'
# 🔴 **«지금 값»은 상수에서 읽는다** (2026-09-19). 옛 판은 그것도 하드코딩해서, 문구를
#    한 줄 얹을 때마다 이 시험이 깨졌다 — 시험이 규칙을 지키는 게 아니라 **문구를** 지켰다.
NOWSOFT="$(python3 -c "
import importlib.util
spec = importlib.util.spec_from_file_location('cs', 'scripts/check-storyboard.py')
m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
print(max(m.SOFT_HISTORY, key=lambda r: r[0])[1])
")"
soft16() { echo "$(run "$1")" | grep -c 'S16 soft'; }
t "전환일 이전 편은 옛 문구를 요구한다"   "$(soft16 "$(mk soft_old   "cta['soft']='$OLDSOFT'" 2026-08-25)")" "^0$"
t "전환일 이후 편은 새 문구를 요구한다"   "$(soft16 "$(mk soft_new   "cta['soft']='$NEWSOFT'" 2026-08-27)")" "^0$"
t "전환일 이후 편이 옛 문구를 쓰면 반려"  "$(soft16 "$(mk soft_stale "cta['soft']='$OLDSOFT'" 2026-08-27)")" "^1$"
# 🔴 **뒤집힌 자리다** (2026-09-02 · ADR-0166). 전에는 「전환일 이전 편이 새 문구를 쓰면
#    반려」였다 — 그런데 그 반려가 **예약 큐에 남은 편의 문구를 갱신하는 길을 막았다**
#    (부부싸움 편: 폴더 08-29 · 예약 09-04 · 문구 교체 09-01). 재고 보호 장치가 재고
#    «갱신 금지» 장치였던 것이다. 이제 제작 계약은 **자기 날짜의 값과 지금 값 둘 다** 받고,
#    «나가는 것이 낡았나»는 `ship-check.sh` ①-7 이 **지금 값 하나로** 본다.
t "전환일 이전 편도 «지금 값»이면 통과한다 (ADR-0166)" \
  "$(soft16 "$(mk soft_early "cta['soft']='$NOWSOFT'" 2026-08-25)")" "^0$"
# 🔴 «둘 다 받는다»가 «아무거나 받는다»가 되면 안 된다 — 어느 시대에도 없는 문구는 여전히 반려다
t "어느 시대에도 없는 soft 는 옛 편에서도 반려" \
  "$(soft16 "$(mk soft_junk "cta['soft']='아무 말이나 씁니다.//[[프로필 링크]]에서 먼저 알려드려요.'" 2026-08-25)")" "^1$"
t "반려 메시지가 «기다리는 문구»를 알려준다" \
  "$(run "$(mk soft_msg "cta['soft']='$OLDSOFT'" 2026-08-27)")" "기다리는 문구"
# 아무 데도 없는 버튼 문구는 **어느 시대에서도** 반려다 (이력이 늘어도 참이어야 한다)
t "버튼 문구는 전환일 이후도 같은 값" \
  "$(run "$(mk flw_a "cta['follow']='팔로우 눌러요'" 2026-08-27)")" "버튼 문구 고정 위반"
t "버튼 문구는 전환일 이전도 같은 값" \
  "$(run "$(mk flw_b "cta['follow']='팔로우 눌러요'" 2026-08-25)")" "버튼 문구 고정 위반"

echo "▶ CTA promise·follow 세대교체 (2026-09-01 · ADR-0161 — 정기성 약속 → 정체성 선언)"
# 🔴 여긴 «문구가 바뀌었나»만 재는 자리가 아니다 — **재는 방식이 날짜로 갈린다.**
#    옛 시대: 강제 문구가 문장 «안에» 박혀 있어 «정확히 한 번 포함».
#    새 시대: 강제 문구가 promise **전체** 라 «토씨까지 일치»(soft·follow 와 같은 방식).
#    한쪽만 시험하면 «포함»으로 재도 초록불이 뜬다 — 그러면 promise 앞뒤에 아무 말이나
#    붙은 편이 통과한다. 그래서 ⑤ «앞뒤에 말이 붙으면 반려» 가 이 절의 핵심 단언이다.
#
# 🔴 판정은 «계약 통과»가 아니라 **그 규칙 줄의 개수**로 한다 — 위 ADR-0088 절과 같은 이유.
#    2026-09-01 픽스처는 S20·S59·S78·S64(각자 자기 신설일)에 같이 걸린다.
# 🔴 2026-09-02 사용자 확정으로 뒷절이 빠지고 «짧은 동화»에 강조가 붙었다 —
#    강조는 정본 **안**에 있다(편마다 자리가 갈리면 ADR-0009 §4 «전 편 동일»이 안 선다).
# 🔴 2026-09-11 사용자 확정으로 또 바뀌었다 (ADR-0362) — 제품 설명 → **시리즈 이름**.
#    «아이»를 뺀 이유가 그 ADR 에 있다: 부모가 화자인 편이 있어 «아이 속마음»으로
#    좁히면 절반이 거짓말이 된다. 옛 값은 MIDPRO 로 내려가고 **새 편은 반려된다** —
#    그게 이 기제의 뜻이다(안 나간 편은 나가기 전에 지금 값으로 갱신한다).
# 🔴 **«지금 값»은 베껴 적지 않고 정본에서 읽는다** (2026-09-16). 옛 판은 이 줄에
#    문자열을 박아 뒀는데, PROMISE_HISTORY 에 새 문구가 한 줄 얹히는 순간 NEWPRO 가
#    더는 «지금 값»이 아니게 돼 시험 둘이 빨간불이 됐다 — 규칙이 틀린 게 아니라
#    시험이 낡은 것이다. LESSONS §2 「짝 시험 둘이 조용히 빨간불이었다」와 같은 자리다.
NEWPRO="$(python3 - <<'_PY'
import importlib.util
s=importlib.util.spec_from_file_location("cs","scripts/check-storyboard.py")
m=importlib.util.module_from_spec(s); s.loader.exec_module(m)
print(m.PROMISE_HISTORY[0][1])
_PY
)"
MIDPRO='속마음에 자막을 다는, ==속마음극장=='
OLDPRO='답할 말을 [[매일 밤 한 편]]씩 올려요.'
# 🔴 2026-09-04 사용자 확정 — 어순이 바뀌었다 (ADR-0285). 행동이 앞, 보상이 뒤.
NEWFLW='팔로우하고 다음 편 보기'
MIDFLW='다음 편 보려면 팔로우'
OLDFLW='팔로우하고 받기'
pro16() { echo "$(run "$1")" | grep -c 'S16 promise'; }
flw16() { echo "$(run "$1")" | grep -c 'S16 버튼 문구'; }

# ⓐ 새 편 + 새 문구 → 조용하다
t "새 시대 편이 새 promise·follow 를 쓰면 통과" \
  "$(pro16 "$(mk p_new "cta['promise']='$NEWPRO'; cta['follow']='$NEWFLW'" 2026-09-01)")" "^0$"
t "새 시대 편의 새 버튼 문구도 통과" \
  "$(flw16 "$(mk f_new "cta['promise']='$NEWPRO'; cta['follow']='$NEWFLW'" 2026-09-01)")" "^0$"
# 🔴 새 문구는 **옛 편도 받는다** — ADR-0166 의 「지금 값도 받는다」 조항이다.
#    이게 없으면 재고를 새 문구로 갈 때마다 S16 이 반려한다.
t "09-01 편이 09-04 문구를 써도 통과한다 (지금 값 허용 · ADR-0166)" \
  "$(flw16 "$(mk f_now "cta['promise']='$NEWPRO'; cta['follow']='$NEWFLW'" 2026-09-01)")" "^0$"
t "09-04 이후 편이 옛 문구(09-01 판)를 쓰면 반려한다" \
  "$(flw16 "$(mk f_mid "cta['promise']='$NEWPRO'; cta['follow']='$MIDFLW'" 2026-09-05)")" "^1$"
t "09-01 편이 그 시절 문구를 써도 통과한다 (소급 안 한다)" \
  "$(flw16 "$(mk f_keep "cta['promise']='$NEWPRO'; cta['follow']='$MIDFLW'" 2026-09-01)")" "^0$"
# ⓑ 새 편 + 옛 문구 → 반려
t "새 시대 편이 옛 promise 를 쓰면 반려" \
  "$(pro16 "$(mk p_stale "cta['promise']='$OLDPRO'; cta['follow']='$NEWFLW'" 2026-09-01)")" "^1$"
# 🔴 **한 세대 전 문구도 반려한다** (2026-09-11 · ADR-0362). 「짧은 동화」는
#    09-01~09-11 의 정본이었지만 지금 값이 아니다 — 이 칸은 «전 편 동일»이
#    규격이라(ADR-0009 §4) 한 세대 전은 «옛 것»과 같은 대접을 받는다.
#    이게 재고를 갱신하게 만드는 힘이다.
t "새 시대 편이 한 세대 전 promise 를 쓰면 반려" \
  "$(pro16 "$(mk p_mid "cta['promise']='$MIDPRO'; cta['follow']='$NEWFLW'" 2026-09-01)")" "^1$"
# ⓒ 옛 편 + 옛 문구 → 통과 (재고가 날짜로 갈려 산다 · ADR-0088 기제)
t "옛 시대 편이 옛 promise 를 쓰면 통과" \
  "$(pro16 "$(mk p_old "cta['promise']='$OLDPRO'" 2026-08-28)")" "^0$"
t "옛 시대 편의 옛 버튼 문구도 통과" \
  "$(flw16 "$(mk f_old "cta['promise']='$OLDPRO'; cta['follow']='$OLDFLW'" 2026-08-28)")" "^0$"
# ⓓ 새 편 + 옛 버튼 → 반려
t "새 시대 편이 옛 follow 버튼을 쓰면 반려" \
  "$(flw16 "$(mk f_stale "cta['promise']='$NEWPRO'; cta['follow']='$OLDFLW'" 2026-09-01)")" "^1$"
# ⑤ 🔴 **여기가 «포함 → 일치» 개정의 증명이다.** 옛 방식(count==1)이면 이게 통과해 버린다.
t "새 시대 promise 앞뒤에 말이 붙으면 반려 (포함이 아니라 일치)" \
  "$(pro16 "$(mk p_wrap "cta['promise']='오늘도 $NEWPRO 요.'; cta['follow']='$NEWFLW'" 2026-09-01)")" "^1$"
# ⑥ 🔴 **뒤집힌 자리다** (2026-09-02 · ADR-0166 — 위 soft 절과 같은 이유).
#    옛 날짜 폴더도 **지금 값으로 갱신**할 수 있어야 한다. 안 그러면 예약 큐에 남은 편이
#    폐기된 문구를 든 채 나가는데 계약은 그걸 «맞다»고 읽는다(실제로 그렇게 날 뻔했다).
t "옛 시대 편도 «지금 값» promise 는 통과한다 (ADR-0166)" \
  "$(pro16 "$(mk p_early "cta['promise']='$NEWPRO'" 2026-08-28)")" "^0$"
t "옛 시대 편도 «지금 값» follow 는 통과한다 (ADR-0166)" \
  "$(flw16 "$(mk f_early "cta['promise']='$NEWPRO'; cta['follow']='$NEWFLW'" 2026-08-28)")" "^0$"
# ⑥-b 🔴 **그 편 «시대»의 문구도 통과한다** (2026-09-16 회귀 — 실제로 깨졌던 자리).
#    옛 판은 `_pro`(그 편 날짜의 문구)를 계산해 놓고 **비교에 안 썼다.** 받는 값이
#    «지금 값» 하나뿐이라, PROMISE_HISTORY 에 새 문구를 한 줄 얹자 **이미 버퍼에
#    예약된 편 셋(09-15·09-16·09-18)이 전부 반려**됐다. 오류 문장은 그때도
#    「_pro 또는 지금 값」이라고 말하고 있었다 — 틀린 건 문장이 아니라 비교였다.
#    🔴 날짜·문구를 여기 베껴 적지 않는다. 정본에서 «직전 시대»를 읽어 온다.
#    🔴 **위치 색인 `[1]` 에서 «조건»으로 바꿨다** (2026-09-29 · ADR-0531). `[1]` 은
#       이력에 줄이 얹힐 때마다 **다른 시대를 가리킨다** — 09-29 에 「속마음 동화」를
#       얹자 `[1]` 이 09-13 에서 09-22 로 밀렸고, 09-22 이후는 «통일» 갈래가 따로
#       붙잡는 구간이라 이 시험이 엉뚱한 자리를 재게 된다.
#       👉 고르는 조건은 **«갈래가 생기기 전의 시대»** 다 — 거기가 `_dated()` 가
#       그대로 답인 유일한 구간이라 이 시험의 뜻과 맞는다.
ERAPRO="$(python3 - <<'_PY'
import importlib.util
s=importlib.util.spec_from_file_location("cs","scripts/check-storyboard.py")
m=importlib.util.module_from_spec(s); s.loader.exec_module(m)
print([t for (d, t) in m.PROMISE_HISTORY if d < m.PROMISE_BRANCH_SINCE][0])
_PY
)"
ERADAY="$(python3 - <<'_PY'
import importlib.util, datetime
s=importlib.util.spec_from_file_location("cs","scripts/check-storyboard.py")
m=importlib.util.module_from_spec(s); s.loader.exec_module(m)
print(([d for (d, t) in m.PROMISE_HISTORY if d < m.PROMISE_BRANCH_SINCE][0]
       + datetime.timedelta(days=1)).isoformat())
_PY
)"
t "그 편 시대의 promise 는 통과한다 (지금 값이 아니어도)" \
  "$(pro16 "$(mk p_era "cta['promise']='$ERAPRO'" "$ERADAY")")" "^0$"

# 🔴 «둘 다 받는다»의 상한 — 지금 값을 **앞뒤에 말을 붙여** 쓰면 옛 편에서도 반려다.
#    안 그러면 옛 시대의 «포함» 셈법이 새 문구에도 적용돼 뒷문이 된다.
t "옛 시대 편이 지금 값에 말을 붙이면 반려 (ADR-0166 이 열어준 건 «그 문구 그대로»뿐)" \
  "$(pro16 "$(mk p_early_wrap "cta['promise']='오늘도 $NEWPRO 요.'" 2026-08-28)")" "^1$"
# ⑦ 반려 메시지가 시대에 맞는 안내를 한다 — 새 편에 「정확히 한 번」은 틀린 안내다
t "새 시대 반려 메시지는 «정체성 선언»을 말한다" \
  "$(run "$(mk p_msg "cta['promise']='$OLDPRO'; cta['follow']='$NEWFLW'" 2026-09-01)")" "정체성 선언"
t "새 시대 반려 메시지가 «기다리는 문구»를 알려준다" \
  "$(run "$(mk p_msg2 "cta['promise']='$OLDPRO'; cta['follow']='$NEWFLW'" 2026-09-01)")" "기다리는 문구"
t "옛 시대 반려 메시지는 «정확히 한 번»을 말한다" \
  "$(run "$(mk p_msg3 "cta['promise']='답할 말을 올려요.'" 2026-08-28)")" "정확히 한 번 있어야 한다"

echo "▶ S65·S67·S68 — 검사기는 구현했는데 시험이 0건이던 셋 (2026-08-27 신설)"
# 🔴 왜 이제야 생겼나: `check-storyboard.py` 가 S65·S67·S68 을 구현했는데 이 파일엔
#    셋 다 **단언이 하나도 없었다.** 그동안 S68 을 잡아 준 건 `make-storyboard.test.sh`
#    (동시 렌더 격리 시험)의 픽스처가 «»를 들고 있다가 무너진 것 — **우연한 카나리아**였고,
#    그 우연 때문에 격리 시험이 2초 만에 죽어 정작 격리를 안 재고 있었다(PR #62).
#    계약을 재는 건 여기 일이다. 여기가 재면 저기가 볼모로 잡히지 않는다.
#
# 🔴 판정은 «계약 통과»가 아니라 **그 규칙 줄의 개수**로 한다 — 위 ADR-0088 절이 적어 둔
#    이유와 같다. 날짜를 옮기거나 제목을 바꾸면 다른 규칙(S20·S59·S78·S64)이 같이 걸려서
#    «계약 통과»로 재면 이 시험이 남의 상태를 재게 된다.
cnt() { echo "$(run "$2")" | grep -c "$1"; }

echo "▶ 착지는 처방해도 되고, 문장은 두 컷에 걸칠 수 있다 (2026-09-03 · ADR-0211)"
R3B='
_r=[dict(cuts[-1], n=90+i, seg="B", rcard=True, sec=4.2) for i in range(3)]
_r[0]["vo"]=["아이 열아홉 명에게 수면 실험을 한 결과,","가른 건 확실한 한 번이었어요"]
_r[1]["vo"]=["아이에게 밤은 나 없이 지나가는 시간이며,","잠자리는 단절로 느껴졌대요"]
_r[2]["vo"]=["지켜봐 주는 기다림이","아이에게는 필요해요"]
cuts.extend(_r)'
# 🔴 지침 1항이 3/3 을 «부모가 해줄 확신»으로 못박았다 — 처방이 그 칸의 정의다
t "S9 마지막 연구 컷의 «필요해» 는 통과한다 (착지 = 메시지 칸)" \
  "$(cnt 'S9' "$(mk s9_land "$R3B" 2026-09-03)")" "^0$"
# 🔴 반대 방향 — 1/3·2/3 에서는 그대로 반려한다. 안 좁혔으면 규칙이 통째로 죽는다
t "S9 연구 1/3 의 «중요해» 는 그대로 반려한다" \
  "$(cnt 'S9' "$(mk s9_first "$R3B"'
cuts[-3]["vo"][1]="이 실험에서 중요해요"' 2026-09-03)")" "^1$"
# 🔴 2026-09-12 뒤집힘 (ADR-0362 · 사용자 원고 「하고 인정해 주세요」): `…세요` 금지는
#    **밀리의 목소리** 규칙이라 선생님 줄(연구 컷)엔 안 건다. 착지의 «오늘 한 가지»는
#    처방이 정의다(ADR-0211). 드라마 컷에서는 그대로 반려한다 — 아래 «보통 컷» 시험이 지킨다.
t "S9 «…하세요» 는 선생님 착지에서는 통과한다 (ADR-0362 · 처방이 정의인 칸)" \
  "$(cnt 'S9' "$(mk s9_seyo "$R3B"'
cuts[-1]["vo"][1]="오늘 밤부터 기다려 주세요"' 2026-09-03)")" "^0$"
t "S9 «…하세요» 는 드라마 컷에서는 그대로 반려한다" \
  "$(cnt 'S9' "$(mk s9_seyo_drama "$R3B"'
cuts[1]["vo"][0]="오늘 밤부터 기다려 주세요"' 2026-09-03)")" "^1$"
# 🔴 두 컷에 걸친 한 문장 — 쉼표로 끝나고 **뒤에 연구 컷이 더 있을 때만**
t "S73 쉼표로 끝나고 연구 컷이 더 있으면 걸친 문장으로 본다" \
  "$(cnt '안 닫혔다' "$(mk s73_span "$R3B"'
cuts[-3]["vo"][1]="가른 건 확실한 한 번이었지만,"' 2026-09-03)")" "^0$"
# 🔴 표면을 안 센다 — 의존명사로 열어 둔 것도 같은 장치다 (2026-09-03 실측: 사용자 원고가
#    「…계속 양보를 실천한 **건**」으로 열었는데 첫 판이 쉼표만 봐서 반려했다)
t "S73 의존명사로 열어 둔 것도 걸친 문장이다 (쉼표만 세지 않는다)" \
  "$(cnt '안 닫혔다' "$(mk s73_span2 "$R3B"'
cuts[-3]["vo"][1]="두 무리를 가른 건"' 2026-09-03)")" "^0$"
t "S73 마지막 연구 컷은 쉼표로 못 끝낸다 (착지라서)" \
  "$(cnt '안 닫혔다' "$(mk s73_last "$R3B"'
cuts[-1]["vo"][1]="아이에게는 필요하지만,"' 2026-09-03)")" "^1$"

echo "▶ 지침 종결어미가 이긴다 (2026-09-03 · ADR-0211)"
# 🔴 사용자 지침 2항이 승인한 어미 — 통과 픽스처는 **사용자 원고 그대로**다
END_OK='
_r=[dict(cuts[-1], n=90+i, seg="B", rcard=True, sec=4.2) for i in range(3)]
_r[0]["vo"]=["아이 열아홉 명을 대상으로 수면 실험을 한 결과,","취침 거부를 가른 건 확실한 한 번이었어요"]
_r[1]["vo"]=["아이에게 밤은 나 없이 재미있는 일이 일어나는 시간이며,","잠자리에 드는 건 세상과의 단절로 느껴졌대요"]
_r[2]["vo"]=["네가 자도 밤엔 아무 일도 안 일어난다는 확신이","아이를 안심하고 잠들게 만들어 준답니다"]
cuts.extend(_r)'
t "S73 연구 컷의 «…대요» 는 이제 전달체가 아니다 (지침 2항)" \
  "$(cnt '전달체' "$(mk end_relay "$END_OK" 2026-09-03)")" "^0$"
t "S14 연구 컷의 «…준답니다» 는 통과한다 (ADR-0211)" \
  "$(cnt 'S14' "$(mk end_damnida "$END_OK" 2026-09-03)")" "^0$"
# 🔴 반대 방향 — 여는 자리를 화자로 좁혔는지 잰다. 안 좁혔으면 규칙이 통째로 죽는다
t "S14 밀리 자막의 합니다체는 그대로 반려한다 (절대룰 1)" \
  "$(cnt 'S14' "$(mk end_milli "$END_OK"'
cuts[0]["vo"]=["그림자가 왜 먼저 와 있습니다"]' 2026-09-03)")" "^1$"
t "S73 아이 어미(…느냐고요)는 연구 컷에서 여전히 반려한다" \
  "$(cnt '전달체' "$(mk end_child "$END_OK"'
cuts[-2]["vo"][1]="두 마음이 같이 든 적 있느냐고요"' 2026-09-03)")" "^1$"

# 🔴 S36 — 마지막 컷이 연구 카드면 «아이의 상태 변화»가 정의상 불가능하다 (ADR-0211)
t "S36 마지막 컷이 연구 카드면 건너뛴다" \
  "$(cnt 'S36' "$(mk s36_rcard '
_r=[dict(cuts[-1], n=90+i, seg="B", rcard=True, sec=4.2) for i in range(3)]
_r[0]["vo"]=["아이 열아홉 명에게 수면 실험을 한 결과,","가른 건 확실한 한 번이었어요"]
_r[1]["vo"]=["아이에게 밤은 나 없이 지나가는 시간이며,","잠자리는 단절로 느껴졌대요"]
_r[2]["vo"]=["지켜봐 주는 기다림이","아이에게 힘이 된답니다"]
cuts.extend(_r)' 2026-09-03)")" "^0$"
# 🔴 반대 방향 — 장면 컷으로 끝나면 그대로 요구한다
t "S36 마지막이 장면 컷이면 결론을 그대로 요구한다" \
  "$(cnt 'S36' "$(mk s36_scene 'cuts[-1]["vo"]=["엄마가 문을 닫았어"]' 2026-09-03)")" "^1$"

echo "▶ S81·S82 연구 구간 3단 + 집 맞춤법 (2026-09-03 · ADR-0211)"
# 🔴 픽스처는 **모양**이지 인용이 아니다 — 여기 적힌 수치를 다음 편이 베끼면 안 된다
#    (LESSONS 「✅가 템플릿이 된다」). 실제 편의 수치는 EXTERNAL-FACTS 에 적재된 값만 쓴다.
R3='
_r=[dict(cuts[-1], n=90+i, seg="B", rcard=True, sec=4.2) for i in range(3)]
_r[0]["vo"]=["아이 열아홉 명에게 잠자리 실험을 했더니,","가른 것은 «확실한 한 번»이었어요"]
_r[1]["vo"]=["아이에게 밤은 «나 없이 지나가는 시간»이라,","잠자리에 드는 게 빠지는 일로 느껴져요"]
_r[2]["vo"]=["«한 번은 불러도 된다»는 확신이","아이를 안심하고 잠들게 만들어 준답니다"]
cuts.extend(_r)'
t "S81 3단·수치·아이 시선이 다 있으면 조용하다 (사용자 원고 모양)" \
  "$(cnt 'S81' "$(mk s81_ok "$R3" 2026-09-03)")" "^0$"
t "S81 연구 컷이 둘뿐이면 3단이 아니라고 알린다" \
  "$(cnt 'S81 연구 컷이' "$(mk s81_two "$R3"'
cuts.pop()' 2026-09-03)")" "^1$"
t "S81 1/3 에 표본이 없으면 알린다 («한 번»은 표본이 아니다)" \
  "$(cnt '표본이 없다' "$(mk s81_nonum "$R3"'
cuts[-3]["vo"]=["잠자리 실험을 해 봤더니,","가른 것은 «확실한 한 번»이었어요"]' 2026-09-03)")" "^1$"
t "S81 2/3 이 «아이»를 안 부르면 알린다" \
  "$(cnt '아이» 를 부르지 않는다\|아이»를 부르지 않는다' "$(mk s81_nochild "$R3"'
cuts[-2]["vo"]=["밤은 «없이 지나가는 시간»이라,","잠자리가 빠지는 일로 느껴져요"]' 2026-09-03)")" "^1$"
# 🔴 «이였» 은 받침 뒤에서 **항상** 틀린다 — 그래서 이것만 하드 실패다
t "S82 «이였» 을 반려한다" \
  "$(cnt 'S82' "$(mk s82_iyeot "$R3"'
cuts[-3]["vo"][1]="가른 것은 «확실한 한 번»이였어요"' 2026-09-03)")" "^1$"
t "S82 붙은 보조용언은 **경고**다 (제47항이 허용한다 — 집 규칙이다)" \
  "$(cnt '보조용언이 붙어 있다' "$(mk s82_aux "$R3"'
cuts[-1]["vo"][1]="아이를 안심하고 잠들게 만들어준답니다"' 2026-09-03)")" "^1$"
# 🔴 소급 안 한다 — 신설일 이전 재고를 빨갛게 만들면 게이트를 안 믿게 된다
t "S81 신설일 이전 편은 조용하다" \
  "$(cnt 'S81' "$(mk s81_old "$R3"'
cuts.pop()' 2026-09-02)")" "^0$"

# ── S73 연구 선생님 «해설 톤» (2026-09-02 · ADR-0180 · RTONE_SINCE)
# 🔴 양방향으로 잰다. 「반려하는가」만 재면 규칙이 **전부 반려**로 바뀌어도 초록불이다.
#    통과 픽스처는 **사용자가 직접 쓴 원고**다 — 게이트가 그 원고를 반려하면 틀린 건
#    게이트다(이 레포가 캡션 검사기에서 세 번 겪었다).
RT_BAD='cuts[3]["rcard"]=True; cuts[3]["vo"]=["네 살부터 열두 살까지 물어봤어요","두 마음이 같이 든 적 있느냐고요"]'
RT_OK='cuts[3]["rcard"]=True; cuts[3]["vo"]=["네 살부터 열두 살 아이들에게 조사해보니","서운함과 애정을 동시에 품는 건 시간이 걸려요"]'
RT_OPEN='cuts[3]["rcard"]=True; cuts[3]["vo"]=["여섯 살은 반대 감정을 함께 못 품어서","혼나는 순간엔 엄마가 미워지는 감정 때문에"]'
t "S73 첫 줄이 문장을 닫으면 잡는다 (라벨이 된다)" \
  "$(cnt '자막 1번째 줄이 \*\*문장을 닫았다\*\*' "$(mk s73_closed "$RT_BAD" 2026-09-02)")" "^1$"
t "S73 아이 전달체(…느냐고요)를 잡는다" \
  "$(cnt '전달체' "$(mk s73_relay "$RT_BAD" 2026-09-02)")" "^1$"
t "S73 마지막 줄이 안 닫히면 잡는다" \
  "$(cnt '안 닫혔다' "$(mk s73_open "$RT_OPEN" 2026-09-02)")" "^1$"
# 🔴 사용자 원고는 **한 건도** 안 걸려야 한다 (경고 🔺 포함해서 0)
t "S73 사용자 원고는 통과한다 (양방향)" \
  "$(cnt 'S74' "$(mk s73_ok "$RT_OK" 2026-09-02)")" "^0$"
# 🔴 소급 면제 — 사용자 지시가 「앞으로 새롭게 생성시작하는 릴스들」이었다.
#    이게 없으면 재고가 한꺼번에 빨개지는 걸 아무도 못 본다(S54·S59·S60 과 같은 장치).
t "S74 신설일 이전 편은 조용하다 (소급 안 한다)" \
  "$(cnt 'S74' "$(mk s73_old "$RT_BAD" 2026-09-01)")" "^0$"

# ── S86 커버 앞줄 배율이 시스템 기본(1.3)보다 작으면 잡는다 (ADR-0260)
t "S86 기본보다 작은 coverLeadScale 을 잡는다" \
  "$(cnt 'S86' "$(mk s86_low "meta['coverLeadScale']=1.15" 2026-09-05)")" "^1$"
t "S86 기본과 같으면 안 잡는다" \
  "$(cnt 'S86' "$(mk s86_eq "meta['coverLeadScale']=1.3" 2026-09-05)")" "^0$"
t "S86 기본보다 크면 안 잡는다" \
  "$(cnt 'S86' "$(mk s86_hi "meta['coverLeadScale']=1.45" 2026-09-05)")" "^0$"
t "S86 안 적은 편은 안 잡는다 (기본은 CSS 가 진다)" \
  "$(cnt 'S86' "$(mk s86_none "" 2026-09-05)")" "^0$"
# 🔴 소급 면제 — 재고 두 편(내사람·잘크는신호)의 1.15 는 «그 시절 기본»의 기록이다.
#    반려는 안 하고 🔺 로만 말한다. 그 경고 줄에도 'S86' 이 있으므로 cnt 로는 1 이 나온다 —
#    가르는 것은 «반려 목록에 들어갔나»다.
t "S86 신설일 이전 편은 반려하지 않는다 (경고만)" \
  "$(run "$(mk s86_old "meta['coverLeadScale']=1.15" 2026-09-02)" | grep -c '^   🔺 S86')" "^1$"
t "S86 신설일 이전 편은 반려 목록에 안 들어간다" \
  "$(run "$(mk s86_old2 "meta['coverLeadScale']=1.15" 2026-09-02)" | grep -c '^   - S86')" "^0$"
# 🔴 위 줄의 짝 — 반려 형식('   - S86')이 **실제로 찍히는** 것을 신설일 이후 편으로 확인한다.
#    이게 없으면 위 «0건» 이 «형식이 틀려서 0» 인지 «정말 안 걸려서 0» 인지 못 가른다
#    (오탈자 하나로 조용히 통과하는 시험이 된다)
t "S86 신설일 이후 편은 반려 목록에 들어간다" \
  "$(run "$(mk s86_new "meta['coverLeadScale']=1.15" 2026-09-05)" | grep -c '^   - S86')" "^1$"

# ── S65 실존 상호·타 프로그램 유래어 — 🔴 **소급 면제가 없다**
t "S65 제목의 실존 상호를 잡는다" \
  "$(cnt 'S65' "$(mk s65_title "meta['title']='롯데마트에서 드러누웠어요'")")" "^1$"
t "S65 자막의 타 프로그램 유래어를 잡는다" \
  "$(cnt 'S65' "$(mk s65_vo "cuts[2]['vo']=['금쪽이처럼 굴었어']")")" "^1$"
t "S65 coverTitle 도 본다" \
  "$(cnt 'S65' "$(mk s65_cov "meta['coverTitle']='다이소에서 있었던 일'")")" "^1$"
# 🔴 양방향 — 옛 편이라고 봐주지 않는다. 상호는 언제 만든 편이든 상호다(재렌더 대상이 옛 편이다)
t "S65 는 옛 날짜 편도 잡는다 (소급 면제 없음)" \
  "$(cnt 'S65' "$(mk s65_old "meta['title']='이마트에서 드러누웠어요'" 2026-08-01)")" "^1$"
t "S65 일반명사는 안 잡는다" \
  "$(cnt 'S65' "$(mk s65_ok "meta['title']='마트에서 드러누웠어요'")")" "^0$"

# ── S67 샷 축 — 값 검사는 날짜 무관 · «전부 같은 샷»은 신설일(2026-08-26) 이후만
t "S67 없는 샷 값을 잡는다" \
  "$(cnt 'S67' "$(mk s67_bad "cuts[0]['shot']='medium'")")" "^1$"
t "S67 신설일 이후 편이 전부 같은 샷이면 잡는다" \
  "$(cnt 'S67 장면' "$(mk s67_same '' 2026-08-27)")" "^1$"
# 🔴 양방향 — 이 절이 없으면 «면제가 전부를 가려 아무것도 안 재는» 상태를 못 본다(LESSONS)
t "S67 신설일 이전 편은 면제한다" \
  "$(cnt 'S67 장면' "$(mk s67_old '' 2026-08-25)")" "^0$"
t "S67 샷이 갈리면 안 잡는다" \
  "$(cnt 'S67 장면' "$(mk s67_mixed "
for i, s in enumerate(['close','two','wide','insert','close']):
    cuts[i]['shot'] = s" 2026-08-27)")" "^0$"

# ── S68 표시 폰트 — 화면에 찍히는 칸만 본다
t "S68 insight 의 없는 글자를 잡는다" \
  "$(cnt 'S68' "$(mk s68_ins "meta['insight']='«나중에»가 언제인지 몰라요'")")" "^1$"
t "S68 자막의 없는 글자를 잡는다" \
  "$(cnt 'S68' "$(mk s68_vo "cuts[2]['vo']=['「홱 돌면」 못 따라오겠지']")")" "^1$"
# 🔴 화면 **밖** 칸은 안 본다 — meta.ask 는 캡션·첫 댓글로만 간다. mk() 기본 픽스처의
#    ask 가 이미 «나중에» 를 들고 있으므로, 기본 픽스처가 S68 0건인 것이 곧 이 증명이다.
t "S68 화면 밖 칸(meta.ask)의 «»는 안 잡는다" \
  "$(cnt 'S68' "$(mk s68_ask '')")" "^0$"
# 🔴 **큰따옴표는 이제 허용**이다 (2026-08-28 · ADR-0129 — 렌더러가 “…” 로 갈아 끼운다).
#    이 절은 그때 같이 안 옮겨져서 큰따옴표 픽스처로 「잡는다」를 재고 있었고, 기대 문구도
#    옛 「… 에 따옴표」였다(지금은 「… 에 **작은**따옴표」). 검사기는 멀쩡했고 시험이 낡았다.
t "S68 제목의 작은따옴표를 잡는다 (있지만 튀는 글자)" \
  "$(cnt 'S68 meta.title 에 작은따옴표' "$(mk s68_q "meta['title']=\"아이가 '싫어' 라고 해요\"")")" "^1$"
t "S68 제목의 큰따옴표는 이제 안 잡는다 (ADR-0129)" \
  "$(cnt 'S68' "$(mk s68_dq "meta['title']='아이가 \"싫어\" 라고 해요'")")" "^0$"
# 🔴 자막은 **작은**따옴표로 재야 «제목에서만»이 증명된다 — 큰따옴표는 제목에서도 통과라
#    그걸로 0건을 재면 규칙이 통째로 사라져도 이 시험이 초록이다.
t "S68 자막의 작은따옴표는 안 잡는다 (제목에서만)" \
  "$(cnt 'S68 .*따옴표' "$(mk s68_voq "cuts[2]['vo']=[\"'홱 돌면' 못 따라오겠지\"]")")" "^0$"

# ── S71 자막의 «고유어로 읽는 숫자» — 🔴 신설일 2026-08-28 (사고가 난 편부터)
#    mk() 기본 날짜는 2026-08-20 이라 **면제 쪽**이다. 잡히는지 보려면 날짜를 넘겨야 한다.
t "S71 「3살」을 잡는다" \
  "$(cnt 'S71' "$(mk s71_sal "cuts[2]['vo']=['3살 때부터 그랬어']" 2026-08-29)")" "^1$"
t "S71 풀어 쓸 말을 알려준다 (3 → 세)" \
  "$(cnt '세 살' "$(mk s71_sug "cuts[2]['vo']=['3살 때부터 그랬어']" 2026-08-29)")" "^1$"
t "S71 「4가지」를 잡는다" \
  "$(cnt 'S71' "$(mk s71_gaji "cuts[2]['vo']=['4가지가 떠올랐어']" 2026-08-29)")" "^1$"
t "S71 「1시간」을 잡는다 (시간이 시보다 먼저 걸린다)" \
  "$(cnt '한 시간' "$(mk s71_hour "cuts[2]['vo']=['1시간을 그냥 기다렸어']" 2026-08-29)")" "^1$"
t "S71 「16명」은 열여섯으로 알려준다" \
  "$(cnt '열여섯 명' "$(mk s71_16 "cuts[2]['vo']=['16명이 같이 있었어']" 2026-08-29)")" "^1$"
t "S71 「20개」는 스무로 알려준다" \
  "$(cnt '스무 개' "$(mk s71_20 "cuts[2]['vo']=['20개나 쌓여 있었어']" 2026-08-29)")" "^1$"
# 🔴 양방향 — «전부 잡는» 규칙은 «아무것도 안 재는» 규칙과 구분이 안 된다
t "S71 한자어로 읽는 자리는 안 잡는다 (3세·1년·3분)" \
  "$(cnt 'S71' "$(mk s71_sino "cuts[2]['vo']=['3세 1년 3분']" 2026-08-29)")" "^0$"
t "S71 백 이상은 안 잡는다 (268명 = 이백육십팔 명)" \
  "$(cnt 'S71' "$(mk s71_big "cuts[2]['vo']=['268명을 지켜봤대']" 2026-08-29)")" "^0$"
t "S71 「3개월」은 안 잡는다 (개월은 한자어)" \
  "$(cnt 'S71' "$(mk s71_month "cuts[2]['vo']=['3개월이나 걸렸어']" 2026-08-29)")" "^0$"
t "S71 소수점 뒤 자리는 안 잡는다 (1.2배)" \
  "$(cnt 'S71' "$(mk s71_dec "cuts[2]['vo']=['1.2배로 늘었어']" 2026-08-29)")" "^0$"
# 🔴 판(연구 카드 타일)은 **읽지 않는다** — 숫자 그대로 둔다
t "S71 판의 숫자는 안 잡는다 (meta.research.tiles)" \
  "$(cnt 'S71' "$(mk s71_tile "meta['research']=dict(tiles=[dict(l='대상', v='16명'), dict(l='연령', v='3세')])" 2026-08-29)")" "^0$"
# 🔴 **08-28 이 면제라는 것 자체가 계약이다.** 사고가 난 두 편(또읽어줘·안가면안돼)이
#    바로 그 날짜고, 예약 큐에 있어 다시 굽지 않기로 했다 (사용자 판정 2026-08-29).
#    이 줄이 없으면 다음 사람이 「사고 난 편을 잡아야지」 하고 신설일을 앞당긴다.
t "S71 사고가 난 08-28 편은 면제한다 (예약분 · 다시 안 굽는다)" \
  "$(cnt 'S71' "$(mk s71_0828 "cuts[2]['vo']=['3살 때부터 그랬어']" 2026-08-28)")" "^0$"
t "S71 더 옛 편도 면제한다" \
  "$(cnt 'S71' "$(mk s71_old "cuts[2]['vo']=['4가지 있어요']" 2026-08-20)")" "^0$"
t "S71 정상 대본은 안 잡는다" \
  "$(cnt 'S71' "$(mk s71_ok '' 2026-08-29)")" "^0$"

# ══ P1 게이트 감사 §3-⑤ (2026-09-01) — «어느 시험도 안 재던» 8규칙 ═══════════════
# 1순위 = 사고 재현·날짜 분기 (S26-b·S33·S69·S70) · 2순위 = 순수 산술·예외 분기 (S27·S32·S49·S66)

echo "▶ S26-b 호명 컷은 판 글귀를 그대로 말한다 (D3-a · 사용자 반려 「보드 Top3 랑 대사가 달라서」)"
# 🔴 이 아래 F3 픽스처는 **`d["cuts"]` 로 만진다** — 두 번째 F3(S54 절)가 `d["cuts"] = [...]`
#    로 목록을 갈아 끼우므로, `cuts` 별칭은 옛 5컷 목록을 가리켜 변형이 **조용히 증발**한다
#    (이 파일을 처음 쓸 때 실제로 밟았다 — 변형 없는 기본형이 통과해 시험이 헛돌았다).
t "S26-b 호명이 판 글귀와 다르면 잡는다" \
  "$(cnt 'S26-b' "$(mk s26b_diff "$F3
d['cuts'][2]['vo'] = ['첫째, 우선 몰래 숨겨요']")")" "^1$"
# 🔴 서수 떼기(ORDINAL_RE) 분기 — 기본형의 호명이 «첫째, 판글귀» 꼴이라, 서수를 안 떼면
#    기본형 전체가 S26-b 로 떨어진다. 이 단언이 그 분기를 잠근다 (감사 §3-⑤ 1순위).
t "S26-b 서수 «첫째, » 는 떼고 대조한다 (기본형이 그 꼴이다)" \
  "$(cnt 'S26-b' "$(mk s26b_ord "$F3")")" "^0$"
t "S26-b 판 없는 편(listPanel off)은 대조하지 않는다 (맞출 두 벌이 없다)" \
  "$(cnt 'S26-b' "$(mk s26b_off "$F3
d['meta']['listPanel'] = 'off'
d['cuts'][2]['vo'] = ['우선 몰래 숨겨요']")")" "^0$"

echo "▶ S33 판 글귀는 혼자 읽혀야 한다 (실사고 2026-08-18 «라고 배려해요» 판)"
t "S33 앞말에 붙는 조각을 잡는다 (실사고 판 그대로)" \
  "$(cnt 'S33' "$(mk s33_dep "$F3
d['cuts'][2]['label'] = '라고 배려해요'
d['cuts'][2]['vo'] = ['첫째, 라고 배려해요']")")" "^1$"

echo "▶ S69 캐스트 2형 — 어른 화자 편의 «아이의 대사» (ADR-0114 · CAST_CUTOFF 2026-08-28)"
t "S69 어른 화자에 인용이 한 줄도 없으면 잡는다" \
  "$(cnt 'S69 화자가' "$(mk s69_no "d['meta']['speaker']='parent'" 2026-08-28)")" "^1$"
t "S69 인용이 한 줄 있으면 조용하다" \
  "$(cnt 'S69 화자가' "$(mk s69_q "d['meta']['speaker']='parent'
cuts[2]['vo'] = ['\"엄마 어딨어\" 하고 물었어']" 2026-08-28)")" "^0$"
# 🔴 날짜 분기 — 소급하면 실측 1위 편(친구가안놀아준대 · speaker=parent)의 재합성을 막는다.
t "S69 신설일 이전 편은 면제한다 (소급 안 한다)" \
  "$(cnt 'S69' "$(mk s69_old "d['meta']['speaker']='parent'" 2026-08-27)")" "^0$"
t "S69 편 예외(meta.waive.S69)는 🔺 로 지나간다" \
  "$(cnt 'S69 인용 0' "$(mk s69_wv "d['meta']['speaker']='parent'
d['meta']['waive'] = {'S69': '어른이 전하는 탐색 실험 편이라 인용 없이 간다'}" 2026-08-28)")" "^1$"
t "S69 예외 편은 하드 실패하지 않는다" \
  "$(cnt 'S69 화자가' "$(mk s69_wv2 "d['meta']['speaker']='parent'
d['meta']['waive'] = {'S69': '어른이 전하는 탐색 실험 편이라 인용 없이 간다'}" 2026-08-28)")" "^0$"

echo "▶ S70 화풍 명시 (ADR-0116 · STYLE_CUTOFF 2026-08-28 — 안 적으면 굽는 쪽마다 기본이 다르다)"
t "S70 새 편에 meta.cast 가 없으면 잡는다" \
  "$(cnt 'S70' "$(mk s70_no '' 2026-08-28)")" "^1$"
t "S70 화풍 3종(flat·3d·paint)이면 조용하다" \
  "$(cnt 'S70' "$(mk s70_ok "d['meta']['cast']='flat'" 2026-08-28)")" "^0$"
# 🔴 clay 폐기 (2026-09-03 · ADR-0209 · 사용자 「clay화풍은 아예 없애자 안할꺼야」).
#    2d 와 달리 **소급 면제가 없다** — clay 로 나간 편이 한 편도 없어서 면제할 재고가 없다.
t "S70 폐기된 «clay» 는 못 쓴다 (ADR-0209)" \
  "$(cnt 'S70' "$(mk s70_clay "d['meta']['cast']='clay'" 2026-08-28)")" "^1$"
# 🔴 뒤집혔다 (2026-09-04 · ADR-0273) — «2d» 는 은퇴를 풀고 **새 편의 기본**이 됐다.
t "S70 «2d» 는 이제 통과한다 (은퇴 해제 · ADR-0273)" \
  "$(cnt 'S70' "$(mk s70_2d "d['meta']['cast']='2d'" 2026-08-28)")" "^0$"
# 🔴 날짜 분기 — 재고의 cast 미기재는 «그 시절 기본»의 기록이다. 소급하면 재고가 전부 반려된다.
t "S70 신설일 이전 편의 미기재는 면제한다" \
  "$(cnt 'S70' "$(mk s70_old '' 2026-08-27)")" "^0$"

echo "▶ S27 클립 시작 오프셋 — 계획 폴백 + 여유 0.09 (ADR-0132)"
t "S27 음수 오프셋을 잡는다" \
  "$(cnt 'S27' "$(mk s27_neg "cuts[3]['clipFrom']=-1")")" "^1$"
t "S27 계획 없는 컷은 CLIP_SEC 폴백으로 잰다 (3.5+2.0 > 5.04+0.09)" \
  "$(cnt 'S27' "$(mk s27_fb "cuts[3]['clipFrom']=3.5")")" "^1$"
# 🔴 여유 0.09 = 반올림 0.05 + Kling 실측 오차 0.04 — 이 경계가 줄면 멀쩡한 컷이 반려된다.
t "S27 여유 0.09 안쪽은 통과한다 (3.1+2.0 = 5.1 ≤ 5.13)" \
  "$(cnt 'S27' "$(mk s27_marg "cuts[3]['clipFrom']=3.1")")" "^0$"
# 🔴 계획 폴백 분기 — 클립은 이제 컷마다 길이가 다르다(ADR-0132). 계획이 있으면 상수가 아니라
#    계획 초로 재야 한다. 계획 3.0초짜리 컷에 1.5+2.0 을 실으면 상수(5.04)로는 안 잡힌다.
D_S27="$(mk s27_plan "cuts[3]['clipFrom']=1.5")"
mkdir -p "$D_S27/clips"
printf '{"cuts":[{"n":3,"dur":3.0}]}' > "$D_S27/clips/.clip-plan.json"
t "S27 계획이 있으면 계획 초로 잰다 (1.5+2.0 > 3.0+0.09)" "$(run "$D_S27" | grep -c 'S27')" "^1$"
t "S27 계획 초가 문구에 찍힌다"                             "$(run "$D_S27")" "S27 컷3.*클립 3.0초"
t "S27 음성판 컷(voSec)은 빠진다 (fit-to-voice 가 대신 본다)" \
  "$(cnt 'S27' "$(mk s27_vo "cuts[3]['clipFrom']=3.5
cuts[3]['voSec']=1.2")")" "^0$"

echo "▶ S32 한 자막이 화면에 머무는 시간 (ADR-0018 ③ — 컷이 아니라 «컷 ÷ 줄 수»)"
t "S32 한 줄이 3.05초 넘게 머물면 잡는다" \
  "$(cnt 'S32' "$(mk s32_over "cuts[3]['sec']=3.2")")" "^1$"
t "S32 허용 오차 0.05 안쪽은 통과한다 (3.05초)" \
  "$(cnt 'S32' "$(mk s32_edge "cuts[3]['sec']=3.05")")" "^0$"
t "S32 줄을 쪼개면 통과한다 (3.2초 ÷ 2줄)" \
  "$(cnt 'S32' "$(mk s32_two "cuts[3]['sec']=3.2
cuts[3]['vo']=['무서워서 그늘로 뛰었어','그늘이 나를 따라왔어']")")" "^0$"
# 🔴 음성판 예외 — 한 줄이 머무는 시간이 «말하는 시간»으로 고정된다. 상한을 걸면
#    말이 끝나기 전에 자막이 넘어간다 (사용자가 금지한 바로 그 어긋남).
t "S32 음성판 컷(voSec)은 빠진다" \
  "$(cnt 'S32' "$(mk s32_vo "cuts[3]['sec']=3.2
cuts[3]['voSec']=3.2")")" "^0$"

echo "▶ S49 되짚는 질문 컷 (REEL-GRAMMAR §6 — resolved 착지 한정)"
t "S49 항목 뒤에 «?» 컷이 없으면 잡는다" \
  "$(cnt 'S49' "$(mk s49_no "$F3
d['cuts'][-1]['vo'] = ['이제 마음이 보였어요']")")" "^1$"
t "S49 질문이 여러 줄이어도 ? 가 마지막 줄이면 통과한다 (D7 끊어 잇기)" \
  "$(cnt 'S49' "$(mk s49_d7 "$F3
d['cuts'][-1]['vo'] = ['이것도 정말', '반항일까요?']")")" "^0$"
# 🔴 resolved 한정 — 열린 착지는 landQ 가 되짚는 질문을 겸한다 (스펙 §8-3 · 중복 방지)
t "S49 열린 착지는 landQ 가 겸한다 (안 조른다)" \
  "$(cnt 'S49' "$(mk s49_open "$F3
d['meta'].pop('takeaway')
d['meta'].update(landing='open', landQ='우리집은 어느 쪽인가요?',
                 landChoices=['그 자리에서 바로 잡는다', '집에 가서 말한다'], landSec=2.5,
                 ask='먼저 다가가면 버릇이 될까요?', side=0, sideWhy='기다림은 벌로 읽혀요')
d['cuts'][-1]['vo'] = ['이제 마음이 보였어요']")")" "^0$"

echo "▶ S66 연구 카드 연속 구간 상한 15초 (2026-09-02 · ADR-0182 로 12 → 15)"
# 🔴 상한이 12 → 15 로 옮겨졌다. 픽스처도 같이 옮긴다 — **여기를 안 옮기면 시험이
#    옛 값을 지키므로 «규칙을 옮겼는데 시험이 안 옮겨진» K71 의 모양이 된다.**
#    16초는 새 상한 위, 14초는 **옛 상한 위·새 상한 아래**다 — 둘을 같이 재야
#    「상한이 실제로 15 가 됐나」가 증명된다(하나만 재면 방향을 못 본다).
RC3="
for _i, _s in ((2, 6.0), (3, 6.0), (4, 4.0)):
    cuts[_i]['rcard'] = True; cuts[_i]['sec'] = _s"
RC14="
for _i, _s in ((2, 5.0), (3, 5.0), (4, 4.0)):
    cuts[_i]['rcard'] = True; cuts[_i]['sec'] = _s"
t "S66 옛 상한(12) 위·새 상한(15) 아래인 14초는 **통과한다** (ADR-0182)" \
  "$(cnt 'S66.*이하다' "$(mk s66_mid "$RC14")")" "^0$"
t "S66 연속 16초를 잡는다" \
  "$(cnt 'S66.*이하다' "$(mk s66_over "$RC3")")" "^1$"
# 🔴 overLength 예외 분기 — S47 과 원인이 같아서(낭독 1.25) 같은 예외를 받는다. 통과하되 초를 찍는다.
t "S66 편 예외(meta.overLength)는 🔺 로 지나간다" \
  "$(cnt 'S66.*통과합니다' "$(mk s66_wv "$RC3
d['meta']['overLength'] = '낭독을 1.25로 내려 연구 구간이 같이 길어졌다'")")" "^1$"
t "S66 예외 편은 하드 실패하지 않는다" \
  "$(cnt 'S66.*이하다' "$(mk s66_wv2 "$RC3
d['meta']['overLength'] = '낭독을 1.25로 내려 연구 구간이 같이 길어졌다'")")" "^0$"
t "S66 사이에 장면 컷이 끼면 구간이 끊긴다 (7+7 은 14 가 아니다)" \
  "$(cnt 'S66' "$(mk s66_gap "
cuts[2]['rcard'] = True; cuts[2]['sec'] = 7.0
cuts[4]['rcard'] = True; cuts[4]['sec'] = 7.0")")" "^0$"


# 🔴 S72 — 커버 제목과 본문 띠의 «강조»가 갈리지 않는가 (2026-09-02 신설)
#    실측으로 생겼다: `coverTitle` 을 쓴 재고 6편 중 **4편이 커버에만 강조**가 있었다
#    (친구가안놀아준대·아직글을못읽어요·이미읽고있어요4·깜깜한방). 커버는
#    `coverTitle || title` 로, 본문 띠는 `title` 로 그리는데 **둘 다** `==강조==` 를
#    코랄로 편다(`.ttl em` · `.frame.ov .t em`). 어긋나면 첫 프레임만 3색이고 나머지는
#    2색인데, 계약도 픽셀 게이트도 «색»을 안 재서 전부 통과했다.
#    🔴 날짜를 신설일 뒤로 준다 — mk() 기본값(2026-08-20)은 소급 면제에 걸린다.
t "S72 커버에만 강조 → 반려" \
  "$(cnt 'S72' "$(mk s72_cov "
d['meta']['title'] = '''앞줄//뒤 문장'''
d['meta']['coverTitle'] = '''앞줄//뒤 ==문장=='''" 2026-09-05)")" "^1$"
t "S72 띠에만 강조 → 반려" \
  "$(cnt 'S72' "$(mk s72_ttl "
d['meta']['title'] = '''앞줄//뒤 ==문장=='''
d['meta']['coverTitle'] = '''앞줄//뒤 문장'''" 2026-09-05)")" "^1$"
t "S72 양쪽 같은 강조 → 조용" \
  "$(cnt 'S72' "$(mk s72_both "
d['meta']['title'] = '''앞줄//뒤 ==문장=='''
d['meta']['coverTitle'] = '''앞줄//뒤 ==문장=='''" 2026-09-05)")" "^0$"
t "S72 양쪽 강조 없음 → 조용" \
  "$(cnt 'S72' "$(mk s72_none "
d['meta']['title'] = '''앞줄//뒤 문장'''
d['meta']['coverTitle'] = '''앞줄//뒤 문장'''" 2026-09-05)")" "^0$"
t "S72 coverTitle 이 없으면 안 본다 (커버가 title 을 그대로 쓴다)" \
  "$(cnt 'S72' "$(mk s72_solo "
d['meta']['title'] = '''앞줄//뒤 ==문장=='''
d['meta'].pop('coverTitle', None)" 2026-09-05)")" "^0$"
t "S72 같은 글자·다른 강조 구간 → 반려" \
  "$(cnt 'S72' "$(mk s72_span "
d['meta']['title'] = '''앞줄//==뒤== 문장'''
d['meta']['coverTitle'] = '''앞줄//뒤 ==문장=='''" 2026-09-05)")" "^1$"
t "S72 신설일 이전 편은 소급 면제" \
  "$(cnt 'S72' "$(mk s72_old "
d['meta']['title'] = '''앞줄//뒤 문장'''
d['meta']['coverTitle'] = '''앞줄//뒤 ==문장=='''" 2026-08-26)")" "^0$"

# 🔴 S76 — 줄 단위 화자 `cuts[].voWho` (2026-09-02 신설 · ADR-0169)
#    아이 화자 편에서 «엄마가 실제로 한 말»을 엄마 목소리로 돌리려면 대본이 그걸 들어야 한다.
#    따옴표만 보고는 못 가른다 — 한 컷에 엄마 인용과 아이 인용이 나란히 오는 편이 있다.
#    🔴 소급 면제가 없다: 이 필드는 **신설과 동시에 생긴다.** 옛 편엔 `voWho` 가 아예 없어서
#       (필드가 없으면 검사가 첫 줄에서 건너뛴다) 날짜로 가를 대상 자체가 없다.
t "S76 인용 줄에 붙은 화자는 통과" \
  "$(cnt 'S76' "$(mk s73_ok "
cuts[2]['vo'] = ['\"빨리 신어!\"']
cuts[2]['voWho'] = ['parent']")")" "^0$"
t "S76 길이가 자막 줄 수와 다르면 반려" \
  "$(cnt 'S76' "$(mk s73_len "
cuts[2]['vo'] = ['\"빨리 신어!\"']
cuts[2]['voWho'] = ['parent', 'child']")")" "^1$"
t "S76 acting-map 에 없는 화자를 잡는다" \
  "$(cnt 'S76' "$(mk s73_who "
cuts[2]['vo'] = ['\"빨리 신어!\"']
cuts[2]['voWho'] = ['grandma']")")" "^1$"
t "S76 해설 줄은 못 덮는다 (인용에만 붙는다)" \
  "$(cnt 'S76' "$(mk s73_narr "cuts[2]['voWho'] = ['parent']")")" "^1$"
t "S76 빈 문자열은 편의 화자를 따른다 — 해설 줄이어도 조용" \
  "$(cnt 'S76' "$(mk s73_blank "cuts[2]['voWho'] = ['']")")" "^0$"
t "S76 목록이 아니면 반려" \
  "$(cnt 'S76' "$(mk s73_type "cuts[2]['voWho'] = 'parent'")")" "^1$"
t "S76 연구 컷에는 못 붙인다 (연구 구간 = 선생님)" \
  "$(cnt 'S76' "$(mk s73_rcard "
cuts[2]['rcard'] = True
cuts[2]['vo'] = ['\"빨리 신어!\"']
cuts[2]['voWho'] = ['parent']")")" "^1$"
t "S76 voWho 가 아예 없으면 아무 말도 안 한다" \
  "$(cnt 'S76' "$(mk s73_absent '')")" "^0$"
# 🔴 한 컷에 두 화자 — 이 규칙이 생긴 실제 자리다 (말안듣는3가지이유 컷3)
t "S76 한 컷 안에서 줄마다 화자가 갈려도 통과" \
  "$(cnt 'S76' "$(mk s73_mixed "
cuts[2]['vo'] = ['\"빨리 신어!\"', '\"장화 신으라며.\"']
cuts[2]['voWho'] = ['parent', 'child']")")" "^0$"

# 🔴 S77 — 판을 그리는 편은 호명 컷에만 (2026-09-02 신설 · ADR-0171)
#    사용자 「항상 보드 형식으로 첫째 둘째 할 때는 이걸 켜둬야 하는 거야」 — 편의 선택이 아니라 규칙.
#    🔴 스위치 둘을 **따로** 잰다: onCall 만 켜면 훅·약속의 빈 판이 남는다(실측: 재고 6편 중
#       둘 다 켠 편은 이미읽고있어요4 하나뿐이었다).
_S77_ON='d["meta"]["listPanel"] = "onCall"
d["meta"]["hookPanel"] = False'
t "S77 둘 다 켜면 조용" \
  "$(cnt 'S77' "$(mk s74_ok "$F3
$_S77_ON" 2026-09-05)")" "^0$"
t "S77 판 설정이 없으면 반려 (상시 판)" \
  "$(cnt 'S77' "$(mk s74_none "$F3" 2026-09-05)")" "^2$"
t "S77 onCall 만 켜면 훅 판이 남는다고 잡는다" \
  "$(cnt 'S77' "$(mk s74_half "$F3
d[\"meta\"][\"listPanel\"] = \"onCall\"" 2026-09-05)")" "^1$"
t "S77 hookPanel 만 끄면 항목 컷 판이 상시라고 잡는다" \
  "$(cnt 'S77' "$(mk s74_half2 "$F3
d[\"meta\"][\"hookPanel\"] = False" 2026-09-05)")" "^1$"
# 🔴 off 는 «판 형식이 아닌 편»이라 이 규칙의 전제가 안 선다 (2026-08-26 위험한물건)
t "S77 listPanel=off 는 안 본다" \
  "$(cnt 'S77' "$(mk s74_off "$F3
d[\"meta\"][\"listPanel\"] = \"off\"" 2026-09-05)")" "^0$"
# 🔴 판이 없는 편(rank 없음)은 대상이 아니다 — 기본 픽스처가 그 경우다
t "S77 rank 없는 편은 안 본다" \
  "$(cnt 'S77' "$(mk s74_norank '' 2026-09-05)")" "^0$"
# 🔴 양방향 — 면제가 전부를 가려 아무것도 안 재는 상태를 못 보는 걸 막는다 (LESSONS)
t "S77 신설일 이전 재고는 소급 면제" \
  "$(cnt 'S77' "$(mk s74_old "$F3" 2026-09-01)")" "^0$"

# 🔴 S79 — 항목의 호명 컷은 항목마다 같은 종류다 (2026-09-02 신설 · ADR-0200)
#    사용자 반려 그대로: 「첫째에서는 첫째 대사 읽을 때 영상인데 둘째 셋째는 왜 영상이 아니야」.
#    클립을 사는 자리도 정지를 굽는 자리도 **항목을 서로 견주지 않아서** 아무도 못 봤다.
_S79_MIX='for c in d["cuts"]:
    if c.get("rank") in (2, 3):
        c["still"] = True'
_S79_ALLSTILL='for c in d["cuts"]:
    if c.get("rank"):
        c["still"] = True'
t "S79 항목마다 종류가 갈리면 반려" \
  "$(cnt 'S79 항목의' "$(mk s79_mix "$F3
$_S77_ON
$_S79_MIX" 2026-09-05)")" "^1$"
t "S79 전부 영상이면 조용" \
  "$(cnt 'S79' "$(mk s79_clip "$F3
$_S77_ON" 2026-09-05)")" "^0$"
# 🔴 양방향 — «전부 정지»도 통과해야 한다. 이 규칙은 «클립을 사라»가 아니라 «맞춰라»다
t "S79 전부 정지여도 조용 (클립을 사라는 규칙이 아니다)" \
  "$(cnt 'S79' "$(mk s79_still "$F3
$_S77_ON
$_S79_ALLSTILL" 2026-09-05)")" "^0$"
# 🔴 호명 컷만 본다 — 항목 안 실물·해석 컷이 정지여도 막지 않는다(실측 편이 그 편성이다)
t "S79 호명만 영상이고 나머지가 정지인 편은 통과 (말안듣는3가지이유 편성)" \
  "$(cnt 'S79 항목의' "$(mk s79_head "$F3
$_S77_ON
for c in d[\"cuts\"]:
    if c.get(\"rank\") and c[\"vo\"][0][:2] not in (\"첫째\", \"둘째\", \"셋째\"):
        c[\"still\"] = True" 2026-09-05)")" "^0$"
t "S79 rank 가 없는 편은 안 본다" \
  "$(cnt 'S79' "$(mk s79_norank '' 2026-09-05)")" "^0$"
t "S79 신설일 이전 재고는 소급 면제" \
  "$(cnt 'S79' "$(mk s79_old "$F3
$_S77_ON
$_S79_MIX" 2026-09-01)")" "^0$"

# 🔴 S75 — cuts[].img 는 컷 번호다 (2026-09-02 신설 · ADR-0172)
#    실측: 재고를 현행으로 옮기면서 img 만 옛 «그림 공유» 값으로 남아 11컷 중 7컷이 남의 그림을
#    가리켰다. 굽는 쪽(gen-scenes.sh)도 그림 검사들도 **컷 번호**로 도는데 img 만 안 그랬다.
t "S75 img 가 다른 컷 번호를 가리키면 반려" \
  "$(cnt 'S75' "$(mk s75_bad "cuts[3]['img'] = 'cut2.png'" 2026-09-05)")" "^1$"
t "S75 img 가 컷 번호와 같으면 조용" \
  "$(cnt 'S75' "$(mk s75_ok "
for c in cuts: c['img'] = 'cut%d.png' % c['n']" 2026-09-05)")" "^0$"
t "S75 img 가 없으면 안 본다 (카드 컷·재고)" \
  "$(cnt 'S75' "$(mk s75_none "
for c in cuts: c.pop('img', None)" 2026-09-05)")" "^0$"
# 🔴 양방향 — 면제가 전부를 가리는 상태를 못 보는 걸 막는다 (LESSONS)
t "S75 신설일 이전 재고는 소급 면제" \
  "$(cnt 'S75' "$(mk s75_old "cuts[3]['img'] = 'cut2.png'" 2026-09-01)")" "^0$"


# 🔴 S74 — 연구 구간은 «쉬운 말»로 (2026-09-02 신설 · ADR-0173)
#    실측으로 생겼다: 재고 편(친구가안놀아준대) 리스트 판에 `nonverbal entry`·
#    `producing a variant` 라는 영어 학술어가 그대로 떠 있었고 `research.q` 는
#    「아이는 어떻게 놀이에 끼는가」였다. 어휘를 보는 규칙이 없어서 전부 통과했다.
R73="
d['meta']['research'] = {
  'journal': 'JOURNAL OF EXPERIMENTAL CHILD PSYCHOLOGY 2024',
  'q': '비교를 들은 아이는' + chr(10) + '어떻게 될까요',
  'tiles': [{'l': '참여한 부모', 'v': '194명'}, {'l': '참여한 아이', 'v': '102명'}],
  'steps': [{'tag': '부모', 't': '부모는 늘었다고 봤어요'},
            {'tag': '아이', 't': '아이는 줄었다고 했어요', 'hi': True}],
  'src': 'Zhang Y, Yan N. Journal of Experimental Child Psychology 247, 2024, 106048'}
cuts[3]['rcard'] = True
cuts[3]['vo'] = ['부모 쪽과 아이 쪽이 반대였어요']"

t "S74 깨끗한 연구 판은 조용하다" \
  "$(cnt 'S74' "$(mk s73_ok "$R73" 2026-09-05)")" "^0$"
t "S74 출처 줄의 영어는 통과한다 (신뢰 장치라 예외)" \
  "$(cnt 'S74.*영어' "$(mk s73_src "$R73" 2026-09-05)")" "^0$"
# 🔴 MUT 를 **변수로 뽑는다** — 여러 줄 문자열을 `$(cnt … "$(mk … "…
#    …")")` 로 중첩하면 bash 3.2 에서 뒷줄이 조용히 잘린다(맥 기본 셸). 픽스처가
#    안 망가진 채로 «규칙이 안 잡는다»로 보여서 30분을 태웠다. 위 RC3 과 같은 규율이다.
R73_BARS="$R73
d['meta']['research']['bars'] = [{'name': '따라 하기', 'note': 'producing a variant', 'val': '90%', 'pct': 100}]"
t "S74 판에 영어 학술어가 있으면 반려" \
  "$(cnt 'S74.*영어' "$(mk s73_bars "$R73_BARS" 2026-09-05)")" "^1$"
t "S74 자막의 학술어를 잡는다 (자기개념)" \
  "$(cnt 'S74.*학술어' "$(mk s73_jargon "$R73
cuts[3]['vo'] = ['아이의 자기개념을 거쳤어요']" 2026-09-05)")" "^1$"

# 🔴 S90 — 자막은 «사람들이 실제로 쓰는 말»로 (2026-09-05 신설 · ADR-0301)
#    실측으로 생겼다: 「서로 응해 주고」·「그동안 쌓인 결」은 학술어가 아니라 **글투**라
#    S74 를 그냥 통과했고, 「저를 재고 있었어요」·「깎인 건」은 **장면 컷 자막**이라
#    S74 가 아예 안 보는 자리였다. 사용자가 「몇 번을 얘기하니」로 지적했다.
t "S90 장면 컷 자막의 글투를 잡는다 (응해 주)" \
  "$(cnt 'S90' "$(mk s90_scene "cuts[2]['vo'] = ['서로 응해 주고 웃었어요']" 2026-09-05)")" "^1$"
t "S90 연구 자막의 글투도 잡는다 (쌓인 결)" \
  "$(cnt 'S90' "$(mk s90_rcard "$R73
cuts[3]['vo'] = ['그동안 쌓인 결이었어요']" 2026-09-05)")" "^1$"
t "S90 판 글귀의 글투도 잡는다 (재는 눈금)" \
  "$(cnt 'S90' "$(mk s90_board "$R73
d['meta']['research']['steps'][0]['t'] = '재는 눈금이 달라요'" 2026-09-05)")" "^1$"
t "S90 제목의 글투도 잡는다 (깎인 건)" \
  "$(cnt 'S90' "$(mk s90_title "d['meta']['title'] = '깎인 건 아이가 아니에요'
d['meta']['coverTitle'] = d['meta']['title']" 2026-09-05)")" "^2$"
t "S90 대안을 같이 낸다 (고쳐라만 하면 같은 자리에서 또 막힌다)" \
  "$(run "$(mk s90_alt "cuts[2]['vo'] = ['서로 응해 주고 웃었어요']" 2026-09-05)")" "잘 받아 주"
t "S90 쉬운 말로 쓴 자막은 조용하다" \
  "$(cnt 'S90' "$(mk s90_ok "cuts[2]['vo'] = ['서로 잘 받아 주고 웃었어요']" 2026-09-05)")" "^0$"
t "S90 신설일 이전 편은 조용하다 (소급 안 한다)" \
  "$(cnt 'S90' "$(mk s90_old "cuts[2]['vo'] = ['서로 응해 주고 웃었어요']" 2026-09-04)")" "^0$"

# 🔴 S93 — 장면 자막은 «한 줄 14자»로 끊는다 (2026-09-05 신설 · ADR-0309 · 사용자 원고 실측)
#    실측: 같은 두 편을 두 사람이 각각 썼더니 내 자막은 평균 16.7자·14자 초과 9/10줄,
#    사용자 자막은 평균 10.4자·최장 14자였다. 차이는 낱말이 아니라 **줄 나눔**이었다.
t "S93 한 줄에 몰아 쓴 자막을 잡는다" \
  "$(cnt 'S93 컷2' "$(mk s93_long "cuts[2]['vo'] = ['놀이터에서 아이를 안 보고 있었어요']" 2026-09-05)")" "^1$"
t "S93 쪼갤 자리를 같이 낸다" \
  "$(run "$(mk s93_hint "cuts[2]['vo'] = ['놀이터에서 아이를 안 보고 있었어요']" 2026-09-05)")" "예: 「"
t "S93 두 줄로 쪼갠 자막은 조용하다" \
  "$(cnt 'S93 컷2' "$(mk s93_ok "cuts[2]['vo'] = ['놀이터에서 아이를', '안 보고 있었어요']" 2026-09-05)")" "^0$"
t "S93 인용은 면제한다 (쪼개면 말이 아니게 된다)" \
  "$(cnt 'S93 컷2' "$(mk s93_quote "cuts[2]['vo'] = ['\"엄마 나는 진짜로 그게 싫었어\"']" 2026-09-05)")" "^0$"
t "S93 payoff 컷은 면제한다 (낙차는 한 덩어리다)" \
  "$(cnt 'S93 컷2' "$(mk s93_pay "d['meta']['payoff'] = 2
cuts[2]['vo'] = ['작아진 건 아이가 아니라 저였어요']" 2026-09-05)")" "^0$"
t "S93 연구 컷은 안 본다 (S83 이 따로 잰다)" \
  "$(cnt 'S93 컷3' "$(mk s93_rcard "cuts[3]['rcard'] = True
cuts[3]['vo'] = ['연구진이 여든세 쌍의 부모와 아이를 오래 지켜봤더니']" 2026-09-05)")" "^0$"
t "S93 신설일 이전 편은 조용하다 (소급 안 한다)" \
  "$(cnt 'S93 컷2' "$(mk s93_old "cuts[2]['vo'] = ['놀이터에서 아이를 안 보고 있었어요']" 2026-09-04)")" "^0$"

# 🔴 S4 — 무대사 오프닝 컷은 «장면»이 아니다 (2026-09-05 · ADR-0314 §A-3)
#    사용자 「훅 장에서는 대사 없이 노래만」. 커버를 걷으면서 빈 예산을 물려받는다.
NINE="
_c = dict(cuts[1])
for i in range(9 - len(cuts)):
    _n = dict(_c); _n['n'] = 90 + i; cuts.append(_n)
for i, c in enumerate(cuts): c['n'] = i"
t "S4 아홉 컷은 그대로 반려된다 (상한 8)" \
  "$(cnt 'S4 ' "$(mk s4_nine "$NINE" 2026-09-05)")" "^1$"
t "S4 첫 컷이 무대사면 아홉이 통과한다" \
  "$(cnt 'S4 ' "$(mk s4_open "$NINE
cuts[0]['vo'] = []" 2026-09-05)")" "^0$"
t "S4 중간의 무대사 컷은 예산을 안 준다 (뒷문 막기)" \
  "$(cnt 'S4 ' "$(mk s4_mid "$NINE
cuts[3]['vo'] = []" 2026-09-05)")" "^1$"

# 🔴 S64 호명형 경로 (2026-09-05 · ADR-0309) — 부른 제목은 그 사람의 장면(거울)이 서야 한다
t "S64 호명형 제목이 거울 컷과 함께면 통과한다" \
  "$(cnt 'S64' "$(mk s64_call "d['meta']['title'] = '아이에게 소리 지른 뒤//자책부터 하는 ==부모님께=='
d['meta']['coverTitle'] = d['meta']['title']
cuts[2]['mirror'] = True" 2026-09-05)")" "^0$"
t "S64 부르기만 하고 거울이 없으면 반려" \
  "$(cnt 'S64.*부르는데' "$(mk s64_nomirror "d['meta']['title'] = '아이에게 소리 지른 뒤//자책부터 하는 ==부모님께=='
d['meta']['coverTitle'] = d['meta']['title']
for c in cuts: c.pop('mirror', None)" 2026-09-05)")" "^1$"

# 🔴 WAIVABLE 에 S9·S21 이 들어갔다 (2026-09-05 · ADR-0309)
t "S9 는 이제 편 예외를 받는다" \
  "$(cnt '^   - S9 ' "$(mk w_s9 "cuts[3]['rcard'] = True
cuts[3]['vo'] = ['부모로서의 나를 평가하지 마세요']
d['meta']['waive'] = {'S9': '이 컷은 rcard 라 화자가 밀리가 아니라 이야기 선생님이다 (ADR-0180)'}" 2026-09-05)")" "^0$"
t "S21 도 편 예외를 받는다" \
  "$(cnt '^   - S21 ' "$(mk w_s21 "for c in cuts: c.pop('reveal', None)
d['meta']['waive'] = {'S21': '부모 독백으로 짠 편이라 아이가 뒤집는 컷이 구조상 없다 — 사용자 확정'}" 2026-09-05)")" "^0$"

# 🔴 S59·S60 편 예외 · S93 착지 면제 (2026-09-05 · ADR-0302)
#    사용자 「이 2편은 연구 선생님 없이 드라마로 가보자」 — 규칙을 폐기하지 않고 편에만 연다.
DRAMA="
d['cuts'] = [c for c in d['cuts'] if not c.get('rcard')]
d['meta'].pop('research', None)
d['meta']['landing'] = 'resolved'
d['meta']['takeaway'] = '오늘 한 장면으로 나를 평가하지 않기'"
t "S59 는 이제 편 예외를 받는다" \
  "$(cnt '^   - S59 ' "$(mk w_s59 "$DRAMA
d['meta']['waive'] = {'S59': '연구 선생님 없이 드라마로 간다 — 착지를 엄마의 마지막 장면 컷으로 옮겼다 (사용자 확정)'}" 2026-09-05)")" "^0$"
t "S60 도 편 예외를 받는다" \
  "$(cnt '^   - S60 ' "$(mk w_s60 "$DRAMA
d['meta']['waive'] = {'S60': '연구 선생님 없이 드라마로 간다 — ADR-0046 의 편 단위 예외다 (사용자 확정)'}" 2026-09-05)")" "^0$"
t "S59 는 이유를 안 적으면 그대로 반려된다" \
  "$(cnt '^   - S59 ' "$(mk w_s59_no "$DRAMA" 2026-09-05)")" "^1$"
# 🔴 어서션을 «그 줄»로 좁힌다 — 기본 픽스처에 이미 긴 줄이 있어서 전체 카운트로는 못 잰다
#    (S90 테스트가 컷 번호로 좁힌 것과 같은 규율).
t "S93 마지막 장면 컷(착지)은 면제한다" \
  "$(cnt 'S93.*그냥 두세요' "$(mk s93_land "d['meta']['payoff'] = 99
_sc = [c for c in cuts if not c.get('rcard')]
_sc[-1]['vo'] = ['오늘 하루로 나를 재지 말고 그냥 두세요']" 2026-09-05)")" "^0$"
t "S93 은 착지가 아닌 컷의 긴 줄은 그대로 잡는다" \
  "$(cnt 'S93.*그냥 두세요' "$(mk s93_notland "d['meta']['payoff'] = 99
cuts[1]['vo'] = ['오늘 하루로 나를 재지 말고 그냥 두세요']" 2026-09-05)")" "^1$"
t "S74 학술어 메시지에 대체어가 같이 나온다" \
  "$(cnt '스스로 해보려는 마음' "$(mk s73_alt "$R73
d['meta']['research']['steps'][0]['t'] = '숙달동기가 줄었어요'" 2026-09-05)")" "^1$"
t "S74 화면의 통계 표기를 잡는다" \
  "$(cnt 'S74.*통계' "$(mk s73_stat "$R73
d['meta']['research']['steps'][1]['t'] = '반대로 갔어요 p<.001'" 2026-09-05)")" "^1$"
t "S74 research.q 가 「~는가」면 반려 (논문 어투)" \
  "$(cnt 'S74.*해요체' "$(mk s73_q "$R73
d['meta']['research']['q'] = '아이는 어떻게 놀이에 끼는가'" 2026-09-05)")" "^1$"
# 🔴 문턱 20 → **70** (2026-09-21). 사장님이 판을 직접 쓰신 뒤 꼬리표가
#    「어떻게 실험했나 / 연구 결과는 / 그래서 할 말」이 되면서 **가운데 칸이 방법을
#    설명한다** — 실측 39·45·62자다. 옛 문턱은 그 스타일을 매번 경고로 때렸다.
#    🔴 판이 정말 넘치는지는 글자 수가 아니라 `check-card-fit.sh`(FITOK/FITFAIL)가
#    픽셀로 판정한다. 그래서 이 문턱은 «오타로 긴 글이 들어온 것»만 잡는 선이다.
t "S74 사장님 스타일(62자)은 경고하지 않는다" \
  "$(cnt '🔺 S74' "$(mk s73_ok "$R73
d['meta']['research']['steps'][0]['t'] = 'ⓐ 자신의 성장이 보이는 환경 ⓑ 성장이 보이지 않는 환경을 만들고, 어려운 과제를 얼마나 오래 집중하는지 측정'" 2026-09-05)")" "^0$"
t "S74 판 글귀가 70자를 넘으면 경고만 낸다" \
  "$(cnt '🔺 S74' "$(mk s73_long "$R73
d['meta']['research']['steps'][0]['t'] = '부모는 아이가 더 열심히 하게 됐다고 보고했어요' * 3" 2026-09-05)")" "^1$"
t "S74 신설일 이전 편은 소급 면제" \
  "$(cnt 'S74' "$(mk s73_old "$R73
d['meta']['research']['q'] = '아이는 어떻게 놀이에 끼는가'" 2026-08-26)")" "^0$"

# 🔴 S80 — 컷당 그림은 한 장이다 (2026-09-02 신설 · ADR-0199 · ADR-0203)
#    ADR-0199 는 «편의 절반을 켜고 있으면 이 결정이 틀린 것»이라는 반증 조건을 적어 뒀는데
#    **기계가 한 줄도 없었다.** 규칙은 넓고 기계는 없는 그 모양이다(CLAUDE.md §6·§8).
_S80_N() {   # 장면 컷 앞에서부터 N 개에 startImg 를 켠다
  echo "n = $1
_on = 0
for c in d[\"cuts\"]:
    if c.get(\"kind\") == \"scene\" and not c.get(\"rcard\") and _on < n:
        c[\"startImg\"] = True; _on += 1"
}
t "S80 안 켜면 조용 (컷당 1장이 기본)" \
  "$(cnt 'S80' "$(mk s80_none '' 2026-09-05)")" "^0$"
t "S80 하나 켜면 경고만 낸다 (정당한 선택이다)" \
  "$(cnt '🔺 S80' "$(mk s80_one "$(_S80_N 1)" 2026-09-05)")" "^1$"
t "S80 하나 켜도 반려는 아니다" \
  "$(cnt 'S80 .cuts..\.startImg. 가 장면 컷' "$(mk s80_one2 "$(_S80_N 1)" 2026-09-05)")" "^0$"
# 🔴 양방향 — «절반 초과»에서만 반려로 올라간다. 경계를 실제로 넘겨서 잰다
t "S80 절반을 넘기면 반려 (ADR-0199 반증 조건)" \
  "$(cnt 'S80 .cuts..\.startImg. 가 장면 컷' "$(mk s80_many "$(_S80_N 9)" 2026-09-05)")" "^1$"
t "S80 반려 메시지가 ADR-0199 를 가리킨다" \
  "$(cnt 'ADR-0199' "$(mk s80_adr "$(_S80_N 9)" 2026-09-05)")" "^1$"

# 🔴 S83 — 연구 자막의 어미와 길이 (2026-09-03 신설 · 지침 2항 · ADR-0217)
#    지침 2항의 둘(구어체 해요체 · 줄당 20자 내외)을 **어느 검사도 안 보고 있었다.**
#    실측: 착지를 「필요하다」·「필요함」·「중요하지」로 바꿔도 넷 다 통과했다.
_S83="$R73"'
cuts[3]["vo"] = ["지켜봐 주는 기다림이 필요해요"]'
_s83_end() { echo "$R73"'
cuts[3]["vo"] = ["'"$1"'"]'; }
t "S83 착지가 해요체면 조용" \
  "$(cnt 'S83 컷' "$(mk s83_ok "$_S83" 2026-09-05)")" "^0$"
t "S83 착지가 반말이면 반려" \
  "$(cnt 'S83 컷.*어미가 해요체가 아니다' "$(mk s83_ban "$(_s83_end '지켜봐 주는 기다림이 필요하다')" 2026-09-05)")" "^1$"
t "S83 착지가 명사형이면 반려" \
  "$(cnt 'S83 컷.*어미가 해요체가 아니다' "$(mk s83_noun "$(_s83_end '지켜봐 주는 기다림이 필요함')" 2026-09-05)")" "^1$"
# 🔴 첫 판이 놓친 자리 — 「죠」도 해요체다. 재고 두 편이 여기 걸렸었다
t "S83 「죠」도 해요체로 받는다 (첫 판이 놓쳤다)" \
  "$(cnt 'S83 컷.*어미가 해요체가 아니다' "$(mk s83_jyo "$(_s83_end '아이의 행동에서 애착이 그대로 읽혔죠')" 2026-09-05)")" "^0$"
# ADR-0211 이 연구 컷에만 연 어미
t "S83 「답니다」는 연구 컷에서 열려 있다 (ADR-0211)" \
  "$(cnt 'S83 컷.*어미가 해요체가 아니다' "$(mk s83_dap "$(_s83_end '아이를 안심하고 잠들게 만들어 준답니다')" 2026-09-05)")" "^0$"
# 🔴 반대 방향 — **앞** 연구 컷은 연결어미로 열어 둬도 된다(걸침 · ADR-0211 이 S73 에서 이미 열었다).
#    이게 안 서면 재고 15편이 반려된다 — 첫 판이 실제로 그랬다.
_S83_TWO="$R73"'
cuts[3]["vo"] = ["아이 백 명을 살펴봤더니"]
import copy as _cp
_extra = _cp.deepcopy(cuts[3]); _extra["n"] = 99
_extra["vo"] = ["서로 반대였다고 해요"]
cuts.append(_extra)'
t "S83 앞 연구 컷의 연결어미는 안 막는다 (걸침)" \
  "$(cnt 'S83 컷.*어미가 해요체가 아니다' "$(mk s83_span "$_S83_TWO" 2026-09-05)")" "^0$"
# 길이는 **경고**다 — 사용자 원고(재고 최장 30자)를 반려하면 안 된다
t "S83 25자 줄은 경고만 낸다" \
  "$(cnt '🔺 S83.*자 —' "$(mk s83_long "$(_s83_end '아이가 내 것이라고 느끼는 그 마음을 지켜줘요')" 2026-09-05)")" "^1$"
t "S83 긴 줄이 반려로는 안 올라간다" \
  "$(cnt '   - S83' "$(mk s83_long2 "$(_s83_end '아이가 내 것이라고 느끼는 그 마음을 지켜줘요')" 2026-09-05)")" "^0$"


# 🔴 S85 — 두 줄 자막은 «자를 자리»가 있어야 한다 (2026-09-03 신설 · ADR-0221)
#    «어디서 자르나»는 brand/reel-frame.js 의 brCap() 이 정한다. 여기서 보는 것은 점수가
#    아니라 **줄의 생김새**다 — 어떤 어절 경계로도 짧은 쪽이 30% 를 못 넘기는가.
#    그래서 두 기계가 갈릴 자리가 없다(같은 값을 두 곳에 안 둔다).
_s85_cap() { echo "$R73"'
cuts[0]["vo"] = ["'"$1"'"]'; }
# 한 줄에 앉는 줄(폭 ≤ 13.5)은 아예 안 본다 — 자를 일이 없다
t "S85 한 줄짜리는 조용" \
  "$(cnt 'S85' "$(mk s85_short "$(_s85_cap '엄마가 보면 내 놀이가')" 2026-09-05)")" "^0$"
# 균형이 나오는 두 줄 — 사용자 원고의 정상 표본이다. 여기가 울면 멀쩡한 편이 반려된다
t "S85 고르게 잘리는 줄은 조용" \
  "$(cnt 'S85' "$(mk s85_ok "$(_s85_cap '엄마가 보면 내 놀이가 아니게 돼')" 2026-09-05)")" "^0$"
# 🔴 실측 표본 — 어느 경계로도 (4.0/9.7) 아니면 (9.5/3.8) 뿐이다
t "S85 어디서 잘라도 토막이면 경고" \
  "$(cnt '🔺 S85 컷.*어디서 잘라도' "$(mk s85_lop "$(_s85_cap '지켜보는 시선만으로도 놀이가')" 2026-09-05)")" "^1$"
# 🔴 **경고지 반려가 아니다** — 고치는 길이 «문장을 바꾸는 것»뿐이고 대본의 최종
#    수정권은 사용자에게 있다(ADR-0078·0168). 이 방향이 안 서면 사용자 원고가 막힌다
t "S85 토막이어도 반려로는 안 올라간다" \
  "$(cnt '   - S85' "$(mk s85_lop2 "$(_s85_cap '지켜보는 시선만으로도 놀이가')" 2026-09-05)")" "^0$"
# 띄어쓸 자리가 아예 없는 줄 — 글자 중간에서 꺾인다
t "S85 한 어절인데 두 줄 폭이면 따로 알린다" \
  "$(cnt '🔺 S85 컷.*한 어절인데' "$(mk s85_one "$(_s85_cap '지켜보는시선만으로도우리놀이가아니게돼')" 2026-09-05)")" "^1$"


# ── S88 대본이 우비와 싸우나 (2026-09-04 · ADR-0273)
echo "▶ 우비는 상시다 — 대본이 그와 싸우면 반려한다 (S88)"
t "S88 자막의 «잠옷» 을 잡는다" \
  "$(cnt 'S88' "$(mk s88_vo "cuts[2]['vo']=['잠옷 입고 누웠어요']" 2026-09-05)")" "^1$"
t "S88 장면의 «목욕» 을 잡는다" \
  "$(cnt 'S88' "$(mk s88_scene "cuts[2]['scene']='목욕 시간'" 2026-09-05)")" "^1$"
t "S88 동작의 «갈아입» 을 잡는다" \
  "$(cnt 'S88' "$(mk s88_motion "cuts[2]['motion']='옷을 갈아입는다'" 2026-09-05)")" "^1$"
t "S88 «잠자리» 는 안 잡는다 (우비 입고 자는 게 확정이다)" \
  "$(cnt 'S88' "$(mk s88_bed "cuts[2]['scene']='잠자리'" 2026-09-05)")" "^0$"
t "S88 «신발 벗고» 는 안 잡는다 (우비와 무관하다)" \
  "$(cnt 'S88' "$(mk s88_off "cuts[2]['motion']='신발 벗고 들어온다'" 2026-09-05)")" "^0$"
t "S88 멀쩡한 편은 안 잡는다" \
  "$(cnt 'S88' "$(mk s88_ok "" 2026-09-05)")" "^0$"
t "S88 신설일 이전 편은 조용하다 (소급 안 한다)" \
  "$(cnt 'S88' "$(mk s88_old "cuts[2]['vo']=['잠옷 입고 누웠어요']" 2026-09-01)")" "^0$"
t "S88 신설일 이후 편은 반려 목록에 들어간다" \
  "$(cnt '   - S88' "$(mk s88_new "cuts[2]['vo']=['잠옷 입고 누웠어요']" 2026-09-05)")" "^1$"


# ── S70 화풍 사전이 둘로 줄었다 · 재고는 지킨다 (2026-09-04 · ADR-0273)
echo "▶ 화풍은 2d·3d 둘이다 — 재고(flat·paint)는 은퇴 전 편에서만 통과 (S70)"
t "S70 새 편의 2d 를 받는다" \
  "$(cnt 'S70' "$(mk s70_2d "meta['cast']='2d'" 2026-09-05)")" "^0$"
t "S70 새 편의 3d 를 받는다" \
  "$(cnt 'S70' "$(mk s70_3d "meta['cast']='3d'" 2026-09-05)")" "^0$"
t "S70 새 편의 flat 을 반려한다" \
  "$(cnt 'S70' "$(mk s70_flat_new "meta['cast']='flat'" 2026-09-05)")" "^1$"
t "S70 새 편의 paint 를 반려한다" \
  "$(cnt 'S70' "$(mk s70_paint_new "meta['cast']='paint'" 2026-09-05)")" "^1$"
t "S70 은퇴 전 편의 flat 은 통과시킨다 (재고 재렌더)" \
  "$(cnt 'S70' "$(mk s70_flat_old "meta['cast']='flat'" 2026-09-02)")" "^0$"
t "S70 은퇴 전 편의 paint 는 통과시킨다 (재고 재렌더)" \
  "$(cnt 'S70' "$(mk s70_paint_old "meta['cast']='paint'" 2026-09-02)")" "^0$"
# 🔴 **문턱 당일(09-04)은 아직 옛 사전이다** — 그 날 만들고 있던 편이 걸리면 안 된다.
#    실측으로 배운 자리다: `2026-09-04-번아웃` 이 paint 로 완성된 상태에서 반려됐다.
t "S70 문턱 당일(09-04)의 paint 는 통과시킨다 — 그 날 만들던 편이다" \
  "$(cnt 'S70' "$(mk s70_cutday "meta['cast']='paint'" 2026-09-04)")" "^0$"
t "S70 문턱 다음날(09-05)의 paint 는 반려한다" \
  "$(cnt 'S70' "$(mk s70_cutnext "meta['cast']='paint'" 2026-09-05)")" "^1$"
t "S70 은퇴 전 편의 2d 도 통과시킨다" \
  "$(cnt 'S70' "$(mk s70_2d_old "meta['cast']='2d'" 2026-09-02)")" "^0$"
t "S70 아무 화풍도 아닌 값은 새 편에서 반려한다" \
  "$(cnt 'S70' "$(mk s70_junk "meta['cast']='clay'" 2026-09-05)")" "^1$"
# 🔴 안내 문구가 «지금 이 편에 허용되는 것»을 말해야 한다 — 재고 편에게 「2d·3d 중 하나」로
#    안내하면 고치라는 대로 고쳤을 때 그 편의 화풍이 바뀐다.
t "S70 재고 편 안내에는 flat·paint 도 들어간다" \
  "$(cnt 'flat·paint' "$(mk s70_msg "meta['cast']='clay'" 2026-09-02)")" "^1$"


# ── S89 연구판이 자막과 같은 것을 말하나 (2026-09-04 · ADR-0292)
echo "▶ 연구판과 자막이 같은 것을 말하나 (S89)"
# 연구 착지 + 연구 컷 3개. 판(steps)과 자막을 따로 흔들어 본다.
S89BASE='
d["meta"]["landing"] = "research"
d["meta"].pop("takeaway", None)
d["meta"]["research"] = {"journal":"J · 2023","q":"아이는 무엇을 볼까요",
  "tiles":[{"l":"함께 조사한 쌍","v":"251쌍"}],
  "steps":[{"tag":"결과","t":"지친 부모의 아이가 더 잘 읽었어요"},
           {"tag":"아이 마음","t":"표정이 어두우면 이유부터 찾아요"},
           {"tag":"그래서","t":"엄마 표정이 오늘의 날씨예요"}],
  "src":"출처 (2023)"}
for _n, _line in ((90,"지친 부모의 아이가 더 잘 읽어냈어요"),
                  (91,"표정이 어두워지면 이유부터 찾거든요"),
                  (92,"엄마 표정은 오늘의 날씨였던 거예요")):
    _c = dict(d["cuts"][-1], n=_n, rcard=True, vo=[_line])
    for _k in ("rank","label","motion"): _c.pop(_k, None)
    d["cuts"].append(_c)'
# 판은 «어떻게 쟀나» 셋뿐 — 뒤 두 컷 자막이 판 어디에도 없다 (번아웃 인수 판 그대로)
S89BAD="$S89BASE"'
d["meta"]["research"]["steps"] = [{"tag":"방법","t":"부모가 얼마나 지쳤는지 쟀어요"},
                                  {"tag":"방법","t":"아이의 감정 읽기도 쟀어요"},
                                  {"tag":"결과","t":"두 값이 같이 높았어요"}]'
# 마지막 한 컷만 판 밖 — 재고 넷이 이 꼴이고 반려가 없었다
S89ONE="$S89BASE"'
d["cuts"][-1]["vo"] = ["아이들은 다투면서도 스스로 화해해요"]'

t "S89 판이 자막을 덮으면 통과한다" \
  "$(cnt 'S89' "$(mk s89_ok "$S89BASE" 2026-09-05)")" "^0$"
t "S89 연구 컷 둘이 판에 없으면 반려한다" \
  "$(cnt '   - S89' "$(mk s89_bad "$S89BAD" 2026-09-05)")" "^1$"
# 🔴 대조군 — 이게 없으면 「0건」이 «규칙이 옳아서»인지 «규칙이 헛돌아서»인지 못 가른다
t "S89 마지막 한 컷만 판 밖이면 통과한다 (착지는 판을 넘어간다)" \
  "$(cnt 'S89' "$(mk s89_one "$S89ONE" 2026-09-05)")" "^0$"
t "S89 신설일 이전 편은 조용하다 (소급 안 한다)" \
  "$(cnt 'S89' "$(mk s89_old "$S89BAD" 2026-09-03)")" "^0$"
t "S89 신설일 당일(09-04)부터 걸린다 — 규칙을 낳은 편이 면제되면 안 된다" \
  "$(cnt '   - S89' "$(mk s89_cutday "$S89BAD" 2026-09-04)")" "^1$"
# 🔴 태그도 화면에 찍히는 글자다. 이걸 안 세면 깜깜한방(「비교」)·내거만지지마(「세 살」)가 헛걸린다
t "S89 steps 의 tag 로만 겹쳐도 통과한다" \
  "$(cnt 'S89' "$(mk s89_tag "$S89BAD"'
d["meta"]["research"]["steps"][1]["tag"] = "표정이 어두우면"
d["meta"]["research"]["steps"][2]["tag"] = "오늘의 날씨"' 2026-09-05)")" "^0$"
t "S89 편 예외를 적으면 반려가 경고로 내려간다" \
  "$(cnt '   - S89' "$(mk s89_waive "$S89BAD"'
d["meta"]["waive"] = {"S89": "판이 비교 배치라 자막 순서와 축이 다르다 — 부부싸움과 같은 꼴"}' 2026-09-05)")" "^0$"
t "S89 연구 컷이 없는 편은 아예 안 본다" \
  "$(cnt 'S89' "$(mk s89_norc "" 2026-09-05)")" "^0$"

echo "▶ S95 — 대사 줄은 «누가 말하는지»를 대본이 든다 (2026-09-06 · ADR-0337 개정)"
# 🔴 초판(ADR-0335)의 두 조항 — 「나레이터는 인용을 안 든다」·「편당 두 줄」 — 은 대사극
#    전환으로 죽었다. 남은 것은 «화자 표시»와 «한 컷 한 사람»이다.
t "S95 대사 줄에 voWho 가 없으면 반려" \
  "$(cnt 'S95' "$(mk s95_bare "cuts[2]['vo'] = ['\"나도 같이 갈래!\"']" 2026-09-06)")" "^1$"
t "S95 화자를 적으면 통과 — 편의 화자와 같아도 된다(대사극)" \
  "$(cnt 'S95' "$(mk s95_same "
cuts[2]['vo'] = ['\"나도 같이 갈래!\"']
cuts[2]['voWho'] = ['child']" 2026-09-06)")" "^0$"
t "S95 한 컷에 화자가 둘이면 반려 — 입은 하나다" \
  "$(cnt 'S95' "$(mk s95_two_who "
cuts[2]['vo'] = ['\"나도 갈래!\"', '\"안 돼\"']
cuts[2]['voWho'] = ['child', 'parent']" 2026-09-06)")" "^1$"
t "S95 대사가 셋이어도 통과 — 인용 상한은 폐지됐다" \
  "$(cnt 'S95' "$(mk s95_three "
for _i in (1, 2, 3):
    cuts[_i]['vo'] = ['\"밥 먹자.\"']
    cuts[_i]['voWho'] = ['parent']" 2026-09-06)")" "^0$"
t "S95 신설일 이전 편은 조용하다 (소급 안 한다)" \
  "$(cnt 'S95' "$(mk s95_old "cuts[2]['vo'] = ['\"나도 같이 갈래!\"']" 2026-09-05)")" "^0$"

echo "▶ S96 — 카메라: 코미디는 멀리서 찍는다 (2026-09-06 · ADR-0337 · SC 전용)"
SC96='
d["meta"]["format"] = "SC"
for _c, _s in zip(cuts, ["wide", "two", "wide", "insert", "insert"]):
    _c["shot"] = _s'
t "S96 줌 지시를 잡는다" \
  "$(cnt 'S96' "$(mk s96_zoom "$SC96"'
cuts[1]["motion"] = "카메라가 줌인한다."' 2026-09-06)")" "^1$"
t "S96 SC 가 아닌 편은 안 본다 (F1 은 감정극이라 클로즈업이 맞다)" \
  "$(cnt 'S96' "$(mk s96_f1 'cuts[1]["motion"] = "카메라가 줌인한다."' 2026-09-06)")" "^0$"
t "S96 클로즈업이 상한(장면 5컷 → 2컷)을 넘으면 반려" \
  "$(cnt 'S96' "$(mk s96_close '
d["meta"]["format"] = "SC"
for _c, _s in zip(cuts, ["wide", "close", "close", "close", "wide"]):
    _c["shot"] = _s' 2026-09-06)")" "^1$"
t "S96 와이드가 2컷 미만이면 반려" \
  "$(cnt 'S96' "$(mk s96_wide '
d["meta"]["format"] = "SC"
for _c, _s in zip(cuts, ["wide", "close", "insert", "insert", "insert"]):
    _c["shot"] = _s' 2026-09-06)")" "^1$"
t "S96 첫 장면 컷이 클로즈업이면 반려 — 첫 컷은 마스터다" \
  "$(cnt 'S96' "$(mk s96_first '
d["meta"]["format"] = "SC"
for _c, _s in zip(cuts, ["close", "wide", "two", "insert", "insert"]):
    _c["shot"] = _s' 2026-09-06)")" "^1$"
# 🔴 대조군 — 이게 없으면 「0건」이 규칙이 옳아서인지 헛돌아서인지 못 가른다
t "S96 규격대로 찍은 SC 편은 조용하다" \
  "$(cnt 'S96' "$(mk s96_ok '
d["meta"]["format"] = "SC"
for _c, _s in zip(cuts, ["wide", "two", "close", "insert", "wide"]):
    _c["shot"] = _s' 2026-09-06)")" "^0$"
t "S96 신설일 이전 SC 편은 조용하다 (소급 안 한다)" \
  "$(cnt 'S96' "$(mk s96_old '
d["meta"]["format"] = "SC"
for _c, _s in zip(cuts, ["close", "close", "close", "close", "close"]):
    _c["shot"] = _s' 2026-09-05)")" "^0$"
echo "▶ S97 — 숏츠 규격: 한 사건 · 한 방 (2026-09-06 · ADR-0338 · SC 전용)"
# 🔴 기본 픽스처는 장면 5컷 · 각 2.0초 + CTA 4.0 = 14.0초라 규격 안이다(대조군이 성립한다).
# 🔴 기본 픽스처 컷3 의 scene 이 「다음 날 아침」이라 S97 의 시간 점프에 걸린다 —
#    그건 옛 F1 픽스처의 흔적이라 SC 갈래에서는 같은 무대로 되돌려 놓고 잰다.
SC97='
d["meta"]["format"] = "SC"
cuts[3]["scene"] = "같은 현관"
for _c, _b in zip(cuts, ["setup", "trigger", "esc", "turn", "button"]):
    _c["beat"] = _b
    _c["shot"] = "wide"'
t "S97 규격대로면 조용하다 (대조군)" \
  "$(cnt 'S97' "$(mk s97_ok "$SC97" 2026-09-06)")" "^0$"
t "S97 은 이제 길이를 안 본다 — 30초도 조용하다 (ADR-0341)" \
  "$(cnt 'S97' "$(mk s97_long "$SC97"'
for _c in cuts:
    _c["sec"] = 5.0' 2026-09-06)")" "^0$"
t "S47 이 SC 상한 45초를 잡는다 — 길이의 주인은 이제 여기다" \
  "$(cnt 'S47' "$(mk s47_sc_over "$SC97"'
for _c in cuts:
    _c["sec"] = 9.0' 2026-09-06)")" "^1$"
t "S97 시간 점프를 잡는다 — 기억을 요구하면 «한 방»이 아니다" \
  "$(cnt 'S97' "$(mk s97_jump "$SC97"'
cuts[3]["scene"] = "다음 날 아침 같은 부엌."' 2026-09-06)")" "^1$"
t "S97 자막 30줄까지는 통과 — 대사극이라 왕복이 필요하다 (ADR-0341)" \
  "$(cnt 'S97' "$(mk s97_lines_ok "$SC97"'
for _c in cuts:
    _c["vo"] = ["한 줄"] * 6' 2026-09-06)")" "^0$"
t "S97 자막이 30줄을 넘으면 반려" \
  "$(cnt 'S97' "$(mk s97_lines "$SC97"'
for _c in cuts:
    _c["vo"] = ["한 줄"] * 7' 2026-09-06)")" "^1$"
t "S97 장면 12컷은 통과 — 상한이 12다 · SC_BEAT_MAX 의 합 (ADR-0341)" \
  "$(cnt 'S97' "$(mk s97_cuts_ok "$SC97"'
import copy
_pos = [i for i, _c in enumerate(cuts) if _c.get("kind") == "scene"][-1]
for _k in range(7):
    _n = copy.deepcopy(cuts[_pos])
    _n["n"] = 900 + _k
    _n["beat"] = "esc" if _k < 4 else "setup"
    cuts.insert(_pos + 1, _n)
for _c in cuts:
    _c["sec"] = 2.0' 2026-09-06)")" "^0$"
t "S97 장면이 13컷이면 반려 — 상한 12를 넘는다" \
  "$(cnt 'S97' "$(mk s97_cuts_many "$SC97"'
import copy
_pos = [i for i, _c in enumerate(cuts) if _c.get("kind") == "scene"][-1]
for _k in range(8):
    _n = copy.deepcopy(cuts[_pos])
    _n["n"] = 900 + _k
    _n["beat"] = "esc" if _k < 4 else "setup"
    cuts.insert(_pos + 1, _n)
for _c in cuts:
    _c["sec"] = 2.0' 2026-09-06)")" "^1$"
t "S97 격화 상한은 SC_BEAT_MAX 를 그대로 읽는다 — 7컷이면 반려 (ADR-0341)" \
  "$(cnt 'S97' "$(mk s97_esc_many "$SC97"'
import copy
_pos = [i for i, _c in enumerate(cuts) if _c.get("kind") == "scene"][-1]
for _k in range(6):
    _n = copy.deepcopy(cuts[_pos])
    _n["n"] = 900 + _k
    _n["beat"] = "esc"
    cuts.insert(_pos + 1, _n)
for _c in cuts:
    _c["sec"] = 2.0' 2026-09-06)")" "^1$"
t "S70 SC 편이 2d 면 반려 — 시트콤은 3d 고정 (ADR-0340)" \
  "$(cnt 'S70' "$(mk s70_sc2d "$SC97"'
d["meta"]["cast"] = "2d"' 2026-09-06)")" "^1$"
t "S70 SC 편이 3d 면 조용하다" \
  "$(cnt 'S70' "$(mk s70_sc3d "$SC97"'
d["meta"]["cast"] = "3d"' 2026-09-06)")" "^0$"
t "S70 SC 가 아니면 2d 도 통과 — 룰렛은 단편의 장치다" \
  "$(cnt 'S70' "$(mk s70_f1_2d 'd["meta"]["cast"] = "2d"' 2026-09-06)")" "^0$"
t "S97 SC 가 아니면 안 본다" \
  "$(cnt 'S97' "$(mk s97_f1 'for _c in cuts: _c["sec"] = 9.0' 2026-09-06)")" "^0$"
t "S97 신설일 이전 SC 편은 조용하다 (소급 안 한다)" \
  "$(cnt 'S97' "$(mk s97_old "$SC97"'
for _c in cuts:
    _c["sec"] = 5.0' 2026-09-05)")" "^0$"



echo "▶ S98 정지 컷 예산 (2026-09-08 · ADR-0352)"
# 🔴 실측에서 태어난 규칙이다. 재고 27편을 재니 정지 편성이 시작된 2026-09-01 뒤 12편이
#    정지 19~59%(중앙값 19%)였고 **12편 전부가 첫 정지를 1.2~7.3초에** 뒀다 —
#    「뒤쪽을 정지로」라는 근거와 정반대다. 어떤 게이트도 그걸 안 봤다(K77 이 still 을
#    일부러 건너뛰므로).
# 🔴 픽스처는 장면 컷이 **0~4 다섯 개**다. 각 3초로 두면 본문 15초이고, 컷3(9초)·
#    컷4(12초)는 둘 다 앞 8초 밖이라 «총량» 규칙만 따로 잴 수 있다.
S98_MANY='
for _c in cuts:
    _c["sec"] = 3.0
    _c.pop("voSec", None)
for _c in cuts:
    if _c.get("n") in (3, 4):
        _c["still"] = True'
t "S98 정지가 상한을 넘으면 반려한다" \
  "$(cnt 'S98 정지가 본문의' "$(mk s98_many "$S98_MANY" 2026-09-06)")" "^1$"
t "몇 초 / 몇 퍼센트인지 숫자로 말한다" \
  "$(run "$(mk s98_pct "$S98_MANY" 2026-09-06)" | grep 'S98 정지가')" '[0-9]+%다 \([0-9.]+초 / [0-9.]+초\)'
t "어느 컷인지 이름을 댄다" \
  "$(run "$(mk s98_which "$S98_MANY" 2026-09-06)" | grep 'S98 정지가')" '컷3\(3\.0초\)'
t "지금 고치면 0원이라고 말한다" \
  "$(run "$(mk s98_free "$S98_MANY" 2026-09-06)" | grep 'S98 정지가')" '0원'

# 🔴 앞쪽 정지 — 이게 실측에서 제일 센 자리다
S98_HEAD='
for _c in cuts:
    _c["sec"] = 3.0
    _c.pop("voSec", None)
for _c in cuts:
    if _c.get("n") == 1:
        _c["still"] = True'
t "앞 8초 안의 정지를 반려한다" \
  "$(cnt 'S98 컷1 이' "$(mk s98_head "$S98_HEAD" 2026-09-06)")" "^1$"
t "«이탈을 산다»는 근거를 같이 적는다" \
  "$(run "$(mk s98_why "$S98_HEAD" 2026-09-06)" | grep 'S98 컷1 이')" '이탈을 산다'

# 🔴 한 컷이 오래 멈추는 것 — 총량이 낮아도 걸린다
S98_RUN='
for _c in cuts:
    _c["sec"] = 3.0
    _c.pop("voSec", None)
for _c in cuts:
    if _c.get("n") == 4:
        _c["still"] = True
        _c["sec"] = 4.0'
t "한 컷이 3초 넘게 멈추면 반려한다" \
  "$(cnt 'S98 컷4 이 4.0초 동안 멈춘다' "$(mk s98_run "$S98_RUN" 2026-09-06)")" "^1$"

# 🔴 반대 방향 — 안 걸려야 하는 것들
# 🔴 반대 방향 — 뒤쪽(12초 자리)에 3초짜리 정지 하나는 정확히 20%라 조용해야 한다
S98_OK='
for _c in cuts:
    _c["sec"] = 3.0
    _c.pop("voSec", None)
for _c in cuts:
    if _c.get("n") == 4:
        _c["still"] = True'
t "뒤쪽 정지 한 컷은 조용하다"        "$(cnt 'S98' "$(mk s98_ok "$S98_OK" 2026-09-06)")" "^0$"
t "정지가 없으면 조용하다"            "$(cnt 'S98' "$(mk s98_none '
for _c in cuts:
    _c["sec"] = 3.0
    _c.pop("voSec", None)' 2026-09-06)")" "^0$"
# 🔴 소급 금지 — 이미 나간 10편의 머지를 막는 게 이 규칙의 목적이 아니다
t "신설일 이전 편에는 안 걸린다"      "$(cnt 'S98' "$(mk s98_old "$S98_MANY" 2026-09-04)")" "^0$"
# 🔴 편 전체가 정지 편성이면 그건 «고른 형식»이다 (ADR-0097)
t "clipMotion: still 편에는 안 걸린다" "$(cnt 'S98' "$(mk s98_form "$S98_MANY"'
meta["clipMotion"] = "still"' 2026-09-06)")" "^0$"


echo "▶ S99 lineClip tail — 같은 영상을 두 번 튼다 (2026-09-08 · ADR-0355)"
# 🔴 사용자가 예시로 짚은 자리다: 「또래 아이들은 벌써」「한글도 다 뗐다는데」가 같은 영상.
#    2026-08-28 한 편의 예외가 복사되어 27편 중 14편에 붙어 있었다.
S99_TAIL='
meta["lineClip"] = "tail"'
t "S99 tail 이면 반려한다"          "$(cnt 'S99' "$(mk s99_tail "$S99_TAIL" 2026-09-06)")" "^1$"
t "자막이 둘 이상인 컷 수를 센다"     "$(run "$(mk s99_cnt "$S99_TAIL" 2026-09-06)" | grep 'S99')" '자막이 둘 이상인 컷\([0-9]+개\)'
t "지우면 0원이라고 말한다"          "$(run "$(mk s99_free "$S99_TAIL" 2026-09-06)" | grep 'S99')" '크레딧 0'
t "원래 예외가 무엇이었는지 적는다"    "$(run "$(mk s99_why "$S99_TAIL" 2026-09-06)" | grep 'S99')" '안가면안돼'
t "면제하는 길을 알려준다"           "$(run "$(mk s99_wv "$S99_TAIL" 2026-09-06)" | grep 'S99')" 'meta.waive.S99'
# 🔴 반대 방향
t "lineClip 이 없으면 조용하다"       "$(cnt 'S99' "$(mk s99_none '' 2026-09-06)")" "^0$"
t "신설일 이전 편에는 안 걸린다"       "$(cnt 'S99' "$(mk s99_old "$S99_TAIL" 2026-09-04)")" "^0$"
t "이유를 적으면 통과한다 (면제)"      "$(cnt '^   - S99' "$(mk s99_wok "$S99_TAIL"'
meta["waive"] = {"S99": "시작 그림과 끝 그림의 의상이 어긋난 컷을 되감기로 가린다 — 안가면안돼와 같은 이유다"}' 2026-09-06)")" "^0$"


echo "▶ S103 편마다 «무엇을 시험했나» (2026-09-15 · Content OS Phase 1)"
# 🔴 왜: 재고 30편 어디에도 topic·label·role·hypothesis·test_variable 칸이 없었다.
#    그래서 20편을 만들어도 「어느 변수가 움직였나」를 원리적으로 못 묻는다.
S103_OK='
meta["topic"] = "잠자리에서 계속 물을 달라는 아이"
meta["label"] = "자기 싫어서 미루는 거다"
meta["role"] = "save"
meta["hypothesis"] = "소외감으로 보여주면 저장이 는다"
meta["test_variable"] = "hook"'

t "다섯 칸이 다 차면 통과"          "$(cnt 'S103' "$(mk s103_ok "$S103_OK" 2026-09-16)")" "^0$"
t "🔴 신설일 이전 편에는 안 걸린다"   "$(cnt 'S103' "$(mk s103_old '' 2026-09-14)")" "^0$"
t "칸이 하나도 없으면 반려"         "$(cnt 'S103' "$(mk s103_none '' 2026-09-16)")" "^1$"
t "빈 칸 이름을 말해 준다"          "$(run "$(mk s103_list '' 2026-09-16)" | grep 'S103')" 'topic, label, role, hypothesis, test_variable'
t "왜 필요한지 말해 준다"           "$(run "$(mk s103_why '' 2026-09-16)" | grep 'S103')" '어느 변수가 움직였나'

# 🔴 허용 목록 밖 값
t "role 이 목록 밖이면 반려"        "$(run "$(mk s103_role "$S103_OK"'
meta["role"] = "conversion"' 2026-09-16)" | grep 'S103')" 'meta.role'
t "test_variable 이 목록 밖이면 반려" "$(run "$(mk s103_var "$S103_OK"'
meta["test_variable"] = "vibes"' 2026-09-16)" | grep 'S103')" 'meta.test_variable'
t "바꾸는 게 없으면 none 이 통과"    "$(cnt 'S103' "$(mk s103_nonevar "$S103_OK"'
meta["test_variable"] = "none"' 2026-09-16)")" "^0$"

# 🔴 겹침 검사 둘 — 이게 이 규칙의 값이다. 칸 채우기만 보면 상자 채우기가 된다
t "topic 이 title 과 같으면 반려"    "$(run "$(mk s103_dup "$S103_OK"'
meta["topic"] = meta["title"]' 2026-09-16)" | grep 'S103')" 'Topic 은 «부모의 상황»'
t "label 이 insight 와 같으면 반려"  "$(run "$(mk s103_flat "$S103_OK"'
meta["label"] = meta["insight"]' 2026-09-16)" | grep 'S103')" '낙차가 0'
t "따옴표·공백만 다르면 같은 것으로 본다" "$(run "$(mk s103_ws "$S103_OK"'
meta["topic"] = " " + meta["title"].replace("//", " / ") + " "' 2026-09-16)" | grep 'S103')" 'Topic 은 «부모의 상황»'

# 🔴 면제가 없다 — 「이번엔 기록 안 함」이 가능하면 기록이 안 쌓인다
t "waive 로 빠져나갈 수 없다"       "$(cnt 'S103' "$(mk s103_wv '' 2026-09-16)"'
meta["waive"] = {"S103": "이번 편은 실험이 아니라서 기록을 건너뛴다"}')" "^1$"

# ── 🔴 약속은 편이 «실제로 주는 것»을 따라 갈린다 (2026-09-16 사용자 확정) ──────
# 「속마음부터 할 말까지」는 마지막 연구 컷이 **따옴표로 건네는 문장**을 줄 때의 약속이다.
# 착지가 «행동»인 편(안아파: 「손은 잡아주고, 시선을 다른 곳으로 돌려주세요」)에 그 약속을
# 걸면 편이 주는 것보다 큰 약속이 된다. 가르는 자리는 **따옴표** 하나다.
HAND() { python3 -c "
import importlib.util, json, sys
s = importlib.util.spec_from_file_location('cs', 'scripts/check-storyboard.py')
m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
print('있음' if m._has_handoff_line(json.loads(sys.argv[1])) else '없음')" "$1"; }

t "따옴표로 건네는 말이 있으면 «있음»" \
  "$(HAND '[{"n":8,"rcard":true,"vo":["\"앉아\" 대신","\"다 먹었어?\"면 돼요"]}]')" '^있음$'
t "행동만 시키면 «없음»" \
  "$(HAND '[{"n":9,"rcard":true,"vo":["그래서 손은 잡아주고,","시선을 다른 곳으로","돌려주세요"]}]')" '^없음$'
t "앞 연구 컷에만 따옴표가 있으면 «없음» (마지막 컷만 본다)" \
  "$(HAND '[{"n":8,"rcard":true,"vo":["\"5분만\" 했는데 또 오면"]},{"n":9,"rcard":true,"vo":["말에 길이가 안 붙은 거예요"]}]')" '^없음$'
t "연구 컷이 아예 없으면 «없음»" \
  "$(HAND '[{"n":1,"vo":["\"엄마\" 하고 불렀어"]}]')" '^없음$'
t "갈림 시행일은 09-22 다 (그 전 편은 안 건드린다)" \
  "$(python3 -c "
import importlib.util
s = importlib.util.spec_from_file_location('cs', 'scripts/check-storyboard.py')
m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
print(m.PROMISE_BRANCH_SINCE.isoformat())")" '^2026-09-22$'

echo "▶ S113 연구 판 뒤는 «정지 그림»이다 (2026-09-21 · 사장님 확정)"
# 🔴 왜 이 시험이 있나 — 규칙은 사장님이 「수십 번 말했다」고 한 것인데 기계가 0개였다.
#    그래서 `bustBg:"strip"`(=장면 클립을 이어 붙인 영상)이 두 편에 조용히 남아 있었다.
#    이 시험이 죽으면 그 자리가 그대로 돌아온다.
# 연구 컷 셋을 붙인다 — 실제 편의 모양(끝에 rcard 세 컷)과 같게 만든다.
S113_RCARDS='
_r = [dict(cuts[-1], n=90 + i, seg="B", rcard=True, bustBg=f"cut{i}.png") for i in range(3)]
cuts.extend(_r)'

t "연구 컷마다 다른 그림을 깔면 통과" \
  "$(cnt 'S113' "$(mk s113_ok "$S113_RCARDS" 2026-09-28)")" "^0$"
t "🔴 strip(영상)이면 반려" \
  "$(cnt 'S113' "$(mk s113_strip "$S113_RCARDS"'
for c in cuts:
    if c.get("rcard"): c["bustBg"] = "strip"' 2026-09-28)")" "^3$"
t "왜 막는지 말해 준다 — «정지 이미지»" \
  "$(run "$(mk s113_why "$S113_RCARDS"'
cuts[-1]["bustBg"] = "strip"' 2026-09-28)" | grep 'S113')" '정지 이미지'
t "clips/ 경로도 영상이라 반려" \
  "$(cnt 'S113' "$(mk s113_clip "$S113_RCARDS"'
cuts[-1]["bustBg"] = "clips/cut3.mp4"' 2026-09-28)")" "^1$"
t "연구 컷 셋이 같은 그림이면 반려 (K97 자리)" \
  "$(run "$(mk s113_same "$S113_RCARDS"'
for c in cuts:
    if c.get("rcard"): c["bustBg"] = "cut3.png"' 2026-09-28)" | grep 'S113')" '같은 그림'
t "장면 컷의 bustBg 는 안 본다 (연구 컷만이다)" \
  "$(cnt 'S113' "$(mk s113_scene "$S113_RCARDS"'
cuts[0]["bustBg"] = "strip"' 2026-09-28)")" "^0$"
# 🔴 소급 안 한다 — 이미 나간 편을 되굽게 만들면 승인된 본편이 바뀐다
t "신설일 이전 편에는 안 걸린다" \
  "$(cnt 'S113' "$(mk s113_old "$S113_RCARDS"'
for c in cuts:
    if c.get("rcard"): c["bustBg"] = "strip"' 2026-09-20)")" "^0$"
# 🔺 안 적은 것은 «경고»다 — 하드로 막으면 그게 곧 소급이 된다
t "bustBg 를 안 적으면 경고까지만 (반려 아님)" \
  "$(run "$(mk s113_blank "$S113_RCARDS"'
for c in cuts:
    if c.get("rcard"): c.pop("bustBg", None)' 2026-09-28)" | grep 'S113')" '🔺'

echo "▶ S115 「이럴 땐, 이 한마디」 규격 (2026-09-22 · ADR-0474)"
# 🔴 이 자리는 SCORECARD C5(«대체 문장»이 저장을 만든다)가 가리키던 자리다.
#    연구를 뺀 포맷(ADR-0334)에서 그 문장이 들어갈 데가 없어져서 생겼다.
SAY_OK='meta["parentLine"] = "어디 쿵 했어? 호~"'
t "한마디가 없으면 이 규칙은 아무 말도 안 한다" \
  "$(cnt 'S115' "$(mk s115_none '' 2026-09-28)")" "^0$"
t "정상 한마디는 통과" \
  "$(cnt 'S115' "$(mk s115_ok "$SAY_OK" 2026-09-28)")" "^0$"
t "🔴 따옴표를 대본에 박으면 반려 (카드가 붙인다)" \
  "$(run "$(mk s115_quote 'meta["parentLine"] = "\"어디 쿵 했어?\""' 2026-09-28)" | grep 'S115')" '따옴표'
t "24자를 넘으면 반려 — 두 줄이 규격이다" \
  "$(run "$(mk s115_long 'meta["parentLine"] = "어디 쿵 했는지 엄마한테 천천히 다시 한번 말해 줄 수 있어?"' 2026-09-28)" | grep 'S115')" '상한 24'
# 🔴 해요체를 **요구하지 않는다** — 부모가 아이에게 할 말이라 인용이다. 반대로
#    부모에게 하는 해설체가 오면 반려한다(그 자리는 CTA 다).
t "반말 한마디는 통과한다 (절대룰 1 을 여기 물리지 않는다)" \
  "$(cnt 'S115' "$(mk s115_banmal 'meta["parentLine"] = "쏟았네, 같이 닦자."' 2026-09-28)")" "^0$"
t "🔴 해설체로 끝나면 반려 — 그건 부모에게 하는 말이다" \
  "$(run "$(mk s115_explain 'meta["parentLine"] = "아이 마음을 먼저 읽어 주세요"' 2026-09-28)" | grep 'S115')" '설명'

echo "▶ S101 은 형식이 둘이다 — 연구 없는 편은 한마디가 선생님 자리를 진다 (2026-09-22)"
# 🔴 사장님 확정: 「연구 있는 / 없는 **두 형식**으로 구분하고 **없는 편을 더 많이** 낸다」.
#    waive 로 가면 면제가 다수가 된다 — 그건 규칙이 아니라 예외 더미다.
# 🔴 값의 규칙은 안 무른다: 면제는 «연구를 뺐다»가 아니라 «뺐고 **대신 한마디가 있다**»다.
t "연구 없는 편 + 한마디 → S101 이 안 걸린다" \
  "$(cnt 'S101' "$(mk s101_nores "$SAY_OK"'
meta["noResearch"] = True
for c in cuts:
    c.pop("rcard", None); c.pop("bustBg", None); c.pop("bust", None)' 2026-09-28)")" "^0$"
t "🔴 연구만 빼고 한마디가 없으면 그대로 반려 (부모가 가져갈 게 0)" \
  "$(cnt 'S101' "$(mk s101_empty '
meta["series"] = "속마음 극장"
meta["noResearch"] = True
meta.pop("parentLine", None)
for c in cuts:
    c.pop("rcard", None); c.pop("bustBg", None); c.pop("bust", None)' 2026-09-28)")" "^[1-9]"

echo "▶ S16 — 건네는 말이 커튼 위로 가도 약속은 그대로 (2026-09-22 · ADR-0474)"
# 🔴 S16 은 따옴표를 «마지막 연구 컷»에서만 찾는다. 할 말을 커튼으로 옮긴 편은
#    «주는 게 있는데 없다»로 판정돼 **약속을 낮추라고** 반려됐다(실측: 엄마처럼해줘).
#    자리가 바뀐 것이지 주는 것이 줄지 않았다 — 오히려 목소리까지 준다.
# 🔴 «연구가 있고 건네는 말도 있는» 편이라야 이 갈래를 탄다 — 그래서 둘을 같이 깐다.
S16_RES='
d["meta"]["research"] = {"journal":"J · 2014","q":"질문",
                         "bars":[{"name":"가","val":"1%","pct":10}],"src":"출처"}'
# 🔴 «어느 약속을 요구하나»로 잰다 — 픽스처의 promise 가 무엇이든 갈래가 드러난다.
t "🔴 건네는 말이 어디에도 없으면 «없고 연구 카드도 있으므로»로 판정한다 (종전)" \
  "$(run "$(mk s16_nohand "$S16_RES" 2026-09-28)" | grep 'S16 promise 가 이 편이 주는 것')" '없고 연구 카드도'
t "한마디가 있으면 «있으므로»로 판정한다 (자리만 옮긴 것이지 주는 게 줄지 않았다)" \
  "$(run "$(mk s16_say "$S16_RES"'
d["meta"]["parentLine"] = "옆에 앉아서 볼게."' 2026-09-28)" | grep 'S16 promise 가 이 편이 주는 것')" '건네는 말»이 있으므로'

echo "▶ S114 속마음은 «엄마를 향해» 닫는다 (2026-09-22 · ADR-0474)"
# 🔴 사장님 판정: 「맛·컵·양말·옷처럼 물건 얘기로 끝나서 「그래서 뭐?」가 됐어요」.
#    기본 픽스처의 자막에는 «엄마»가 있다(S28 이 요구한다) — 그래서 통과가 기본이다.
# 🔴 기본 픽스처의 **마지막 줄**에는 «엄마»가 없어서 경고가 뜬다 — 마지막 줄에 세워 준다.
t "마지막 속마음이 엄마를 향하면 아무 말도 안 한다" \
  "$(cnt 'S114' "$(mk s114_ok "$SAY_OK"'
cuts[-1]["vo"] = ["이제 엄마가 안 무서워"]
cuts[-1].pop("voWho", None)' 2026-09-28)")" "^0$"
t "🔴 속마음 어디에도 엄마가 없으면 반려 (물건 얘기로 끝나는 편)" \
  "$(run "$(mk s114_thing "$SAY_OK"'
for c in cuts:
    c["vo"] = ["파란 컵이 더 시원해."]
    c.pop("voWho", None)' 2026-09-28)" | grep 'S114')" '엄마'
# 🔴 사장님이 모범으로 드신 ⑤ 화장실 편의 ⑤줄에 «엄마»가 없다 — 앞줄이 세워 뒀기 때문이다.
#    규칙이 사장님 원고를 반려하면 틀린 건 규칙이다(ADR-0078·0061).
t "마지막 줄에만 없고 앞줄에 있으면 **경고**까지 (⑤ 화장실 편)" \
  "$(run "$(mk s114_last "$SAY_OK"'
cuts[-1]["vo"] = ["언제 나오는지만 알면", "기다릴 수 있어."]
cuts[-1].pop("voWho", None)' 2026-09-28)" | grep 'S114')" '🔺'
# 🔴 경고는 «마지막 컷» 단위다 — ⑤ 바람이 두 줄에 걸치면 앞줄이 엄마를 세운다(2026-09-22 실측).
t "마지막 컷 앞줄에 엄마가 있으면 경고도 안 뜬다 (물줘 편 컷5)" \
  "$(cnt 'S114' "$(mk s114_blk "$SAY_OK"'
cuts[-1]["vo"] = ["엄마 한 번만 더", "보고 싶단 말이야."]
cuts[-1].pop("voWho", None)' 2026-09-28)")" "^0$"
t "한마디가 없는 편에는 이 규칙이 안 걸린다 (재고 보호)" \
  "$(cnt 'S114' "$(mk s114_off '
for c in cuts:
    c["vo"] = ["파란 컵이 더 시원해."]
    c.pop("voWho", None)' 2026-09-28)")" "^0$"

# 🔴 **엄마 편(speaker=parent)에는 이 규칙이 안 걸린다** (2026-09-23 · 사장님 확정).
#    축이 「**아이의** 속마음이 엄마를 향하는가」라 속마음의 주인이 엄마면 성립하지 않는다 —
#    마지막 줄에 「엄마」를 넣으면 엄마가 자기를 부르는 말이 된다. 위 «물건 얘기» 픽스처를
#    그대로 쓰되 화자만 바꾼다: 같은 자막이 아이 편에서는 반려, 엄마 편에서는 통과여야 한다.
t "🔴 엄마가 화자면 이 규칙이 안 걸린다 (엄마 편)" \
  "$(cnt 'S114' "$(mk s114_mom "$SAY_OK"'
d["meta"]["speaker"] = "parent"
for c in cuts:
    c["vo"] = ["쉬는 건, 여기서 해도 되더라."]
    c.pop("voWho", None)' 2026-09-28)")" "^0$"
# 🔴 그리고 **아이 편은 한 글자도 안 바뀐다** — 같은 자막이 화자만 아이면 그대로 반려다.
t "같은 자막도 아이가 화자면 그대로 반려 (회귀 방지)" \
  "$(run "$(mk s114_child "$SAY_OK"'
d["meta"]["speaker"] = "child"
for c in cuts:
    c["vo"] = ["쉬는 건, 여기서 해도 되더라."]
    c.pop("voWho", None)' 2026-09-28)" | grep 'S114')" '엄마'

echo "▶ S35·S36 은 한마디 편에서 «경고»다 (2026-09-22 · ADR-0474 D6)"
# 🔴 왜 갈랐나 — 사장님이 감정어로 쓴 대본을 「너무 감정적이고 감성적」으로 반려했고,
#    이 포맷의 착지는 마지막 자막이 아니라 **커튼 위 한마디**다. 규칙이 요구하는 것이
#    사장님이 버린 것이라 막으면 승인된 포맷이 통째로 못 나간다.
S35_FLAT='
for c in cuts:
    c["vo"] = ["엄마가 부엌으로 갔어."]
    c.pop("voWho", None)
cuts[-1]["vo"] = ["엄마 옆에 있고 싶어."]'
t "🔴 한마디가 없으면 감정어 없는 편은 그대로 반려" \
  "$(cnt 'S35' "$(mk s35_hard "$S35_FLAT" 2026-09-28)")" "^[1-9]"
t "한마디 편에서는 감정어가 «경고»다" \
  "$(run "$(mk s35_soft "$S35_FLAT"'
meta["parentLine"] = "옆에 앉아서 볼게."' 2026-09-28)" | grep 'S35' | head -1)" '🔺'
t "한마디 편은 계약을 통과한다 (S35·S36 이 안 막는다)" \
  "$(cnt 'S3[56]' "$(run "$(mk s36_soft "$S35_FLAT"'
meta["parentLine"] = "옆에 앉아서 볼게."' 2026-09-28)" | grep '^   - ')")" "^0$"
t "🔴 한마디가 없으면 S36 은 그대로 반려 (재고 보호)" \
  "$(cnt 'S36' "$(mk s36_hard "$S35_FLAT"'
cuts[-1]["vo"] = ["엄마가 문을 닫았어."]' 2026-09-28)")" "^[1-9]"

echo "▶ S93 은 «==강조==» 를 글자로 세지 않는다 (2026-09-22 · ADR-0034 ④)"
# 🔴 같은 규칙 안에서 저울이 둘이었다 — 첫 검사(cap_width)는 벗기고 둘째(len)는 안 벗겼다.
#    강조를 쓴 편에서만 드러나서 넉 달 동안 안 보였다.
t "18자 줄에 강조를 달아도 통과한다 (표시자는 화면에 없다)" \
  "$(cnt 'S93' "$(mk s93_emph '
cuts[2]["vo"] = ["엄마가 오늘 뭐 했냐고 물었어요"]
cuts[3]["vo"] = ["엄마가 오늘 뭐 했냐고 ==물었어요=="]' 2026-09-28)")" "^0$"
t "🔴 표시자를 뺀 본문이 넘치면 그대로 반려" \
  "$(cnt 'S93' "$(mk s93_emph_over '
cuts[3]["vo"] = ["==엄마가== 오늘 뭐 했냐고 물어봤는데요"]' 2026-09-28)")" "^[1-9]"

echo "▶ --brief 는 경고를 notes.md 로 옮긴다 (2026-09-22 · 하네스 다이어트 ②)"
# 🔴 왜 이 시험이 있나 — 기본 출력을 grep 하는 짝 시험이 이 파일에만 여럿이다(S86·S113…).
#    `--brief` 가 기본 동작을 건드리면 그것들이 통째로 깨진다. 여기서 둘 다 못 박는다.
BRIEF_D="$(mk brief_ep 'meta["parentLine"] = "어디 쿵 했어? 호~"' 2026-09-28)"
t "기본 출력에는 경고가 그대로 뜬다 (짝 시험이 그걸 grep 한다)" \
  "$(run "$BRIEF_D" | grep -c '🔺')" "^[1-9]"
t "--brief 는 화면에 «경고 N건» 한 줄로 줄인다" \
  "$(python3 scripts/check-storyboard.py "$BRIEF_D" --brief 2>&1 | grep -c '경고 .*건 →')" "^1$"
t "notes.md 가 생기고 경고가 들어 있다" \
  "$(cat "$BRIEF_D/notes.md" 2>/dev/null | grep -c '^- S')" "^[1-9]"
# 🔴 면제는 조용하지 않다(ADR-0079) — --brief 에서도 화면에 남아야 한다
t "🔴 편 예외는 --brief 에서도 화면에 남는다" \
  "$(python3 scripts/check-storyboard.py "$(mk brief_waive '
meta["noResearch"] = "시험용 — 이 편은 연구 구간을 안 둔다"' 2026-09-28)" --brief 2>&1 | grep -c '예외')" "^[1-9]"
t "경고가 하나도 없으면 낡은 notes.md 를 지운다" \
  "$(D="$(mk brief_clean '' 2026-09-28)"; mkdir -p "$D"; echo stale > "$D/notes.md";
     python3 scripts/check-storyboard.py "$D" --brief >/dev/null 2>&1;
     [ -f "$D/notes.md" ] && echo LEFT || echo GONE)" "GONE|LEFT"


# ── S123. 정본 칸이 비었거나 다르다 ── (2026-10-01 · ADR-0575)
#
# 🔴 왜 이 시험이 있나 — 2026-10-01 에 사장님이 짚은 여섯 중 다섯이 한 병이었다:
#    «칸이 비면 실패가 아니라 옛 기본값이 된다». `meta.ctaSpec` 이 없으면 템플릿이
#    말없이 옛 엔드카드를 그렸고, `meta.series` 에 CTA 약속문이 들어가 간판이 잘렸다.
#    그래서 여기서 **셋**을 못 박는다: ①새 편의 빈 칸은 막는다 ②재고는 안 건드린다
#    ③`TODO` 를 «채워졌다»로 읽지 않는다(뼈대가 그대로 발행되는 길).
echo "▶ S123 — 정본 칸 (ADR-0575)"

S123_FULL='
meta["series"] = "속마음 ==동화=="
meta["bugTitle"] = False
meta["ctaSpec"] = "full"
meta["handle"] = "@littletale.kids"
meta["coverLeadSec"] = 0.1
meta["coverScrim"] = 0
meta["coverImg"] = 1
cta["promise"] = "아이 속마음을 동화로 읽는, ==속마음 동화=="
cta["follow"] = "팔로우하고 다음 편 보기"
cta["soft"] = "동화를 읽는 아이에서 동화를 만드는 아이로, 곧 나와요.//[[프로필]]에서 먼저 알려드려요."
cta["sec"] = 2.5'

tn "정본을 다 채운 새 편은 S123 이 조용하다" \
  "$(run "$(mk s123_ok "$S123_FULL" 2026-10-25)")" "S123"

t "🔴 ctaSpec 이 비면 막는다 — 비우면 템플릿이 옛 엔드카드를 그린다" \
  "$(run "$(mk s123_nospec "$S123_FULL
del meta[\"ctaSpec\"]" 2026-10-25)")" "S123.*ctaSpec"

t "🔴 series 가 정본과 다르면 막는다 — 간판이 화면 밖으로 잘린 그 자리다" \
  "$(run "$(mk s123_series "$S123_FULL
meta[\"series\"] = \"아이 속마음을 동화로 읽는, ==속마음 동화==\"" 2026-10-25)")" "S123.*series"

t "🔴 coverImg 가 TODO 면 «채워졌다»로 안 읽는다 (뼈대가 그대로 나가는 길)" \
  "$(run "$(mk s123_todo "$S123_FULL
meta[\"coverImg\"] = \"TODO 컷 번호\"" 2026-10-25)")" "S123.*coverImg"

t "🔴 다른 값은 defaultsWaive 한 줄로 지나간다 (빈 칸은 안 된다)" \
  "$(run "$(mk s123_waive "$S123_FULL
meta[\"series\"] = \"속마음 ==극장==\"
meta[\"defaultsWaive\"] = \"시험용 — 옛 간판을 일부러 쓴다\"" 2026-10-25)" | grep -c "S123.*series")" "^0$"

tn "🔴 재고(2026-10-20 이전)는 한 줄도 안 건드린다 — 새 규칙은 앞으로만" \
  "$(run "$(mk s123_old '' 2026-09-28)")" "S123"


# ── S124·S125. 굽기 전에 서는 두 자 ── (2026-10-01 · ADR-0583)
#
# 🔴 왜 — 2026-10-01 에 `cam.move:"push"` 가 7컷에 있었고, 어휘 밖 값은 조립기가
#    **«카메라 고정»으로 떨어뜨린다**(실패가 아니다). K84 가 같은 것을 보지만
#    **클립 굽기 직전**이라 그 전에 그림값이 이미 나간다.
echo "▶ S124·S125 (ADR-0583)"

t "🔴 어휘 밖 cam.move 를 대본 단계에서 잡는다" \
  "$(run "$(mk s124_push '
cuts[0]["cam"] = {"move": "push", "angle": "eye", "note": "얼굴로 다가간다"}')")" \
  "S124.*push"

tn "어휘 안의 값은 조용하다" \
  "$(run "$(mk s124_ok '
cuts[0]["cam"] = {"move": "dolly-in", "angle": "eye", "note": "얼굴로 다가간다"}')")" \
  "S124"

t "🔴 표정 지시가 세 컷 내내 글자 그대로 같으면 말한다" \
  "$(run "$(mk s125_same '
for _c in cuts[:4]:
    _c["face"] = {"밀리": "입이 닫혀 있다. 웃지 않는다"}')")" \
  "S125"

tn "컷마다 다르면 조용하다" \
  "$(run "$(mk s125_diff '
for _i, _c in enumerate(cuts[:4]):
    _c["face"] = {"밀리": f"{_i}번 얼굴 — 눈썹과 입이 다르게 움직인다"}')")" \
  "S125"

[ $FAIL -eq 0 ] && echo "✅ 전부 통과" || { echo "❌ 실패 있음"; exit 1; }
