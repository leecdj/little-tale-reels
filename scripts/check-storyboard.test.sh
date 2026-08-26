#!/usr/bin/env bash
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

# mk <이름> [파이썬 변형문] — 규격을 지키는 대본을 만들고, 주면 그 자리에서 망가뜨린다.
#   d = 대본 dict · cuts = d["cuts"] · cta = d["cta"]
#
# 🔴 픽스처마다 **자기만의 drafts/ 를 판다.** 형식 로테이션(S12)이 형제 폴더를 이력으로 읽기
#    때문에, 픽스처를 한 디렉터리에 몰아넣으면 두 번째부터 전부 S12 로 터진다.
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
           "insight": "«나중에»가 언제인지 몰라요",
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
  "cta": {"sec": 2.5, "variant": "R1", "img": "cta.png",   # ADR-0032 ④ — 5초에서 줄였다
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
t "길이가 상한과 같이 찍힌다"  "$(run "$OK")"  "12.5 / 38.0초"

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
# 🔴 하한이 5→3 으로 내려갔다 (2026-08-24 · ADR-0048 §4) — 3컷은 이제 **통과**다.
#    2컷을 남겨야 S4 가 운다. 옛 테스트(3컷 기대)는 새 하한을 못 지키는 게 아니라
#    **옛 하한을 지키고 있었다** — 규칙을 바꿀 때 같이 내려와야 하는 자리다.
t "컷이 너무 적으면 잡는다" "$(run "$(mk k_few   'del cuts[1:4]')")"                           "S4 장면이 2개"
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

echo "▶ 거울·형식 (S10·S11·S12 — §3·§6)"
t "거울 컷이 없으면 잡는다"  "$(run "$(mk m_none 'cuts[0].pop("mirror")')")"                    "S10 mirror"
t "형식 라벨 누락을 잡는다"  "$(run "$(mk x_none 'd["meta"].pop("format")')")"                  "S11 meta.format"
t "형식 오값을 잡는다"       "$(run "$(mk x_bad  'd["meta"]["format"]="F9"')")"                 "S11 meta.format"
# S12 로테이션 — 형제 폴더가 이력이다. 앞선 편을 옆에 놓아 실제로 재현한다.
#   🔴 F1·F2 두 극뿐이라 창을 「직전 1편」으로 잡았다. 창이 2편이면 남는 형식이 0이 되어
#      아무 편도 못 만든다 (check-slides.py A7 이 3극에서 창을 2로 좁힌 것과 같은 사정).
# 🔴 2026-08-17 «F3 주력 + F1·F2 교대» 로 바뀌었다:  F3 → F1 → F3 → F2 → F3 → …
#    목적이 「부모가 정보성 있게 배우는 것」인데 편당 정보량이 F1·F2 는 1개, F3 는 5개다.
#    균등 로테이션이면 정보 축이 1/3 밖에 안 된다.
# F3 로 바꾸는 최소 변형 — 순위 3개(3위→2위→1위) + 열린 고리
F3MIN='d["meta"]["format"] = "F3"
for i, c in enumerate(cuts[2:]):
    c["rank"] = 3 - i; c["label"] = "이름표"
    c["vo"] = ["이럴 때", "이런 마음이라", "«이렇게 말해»"]
cuts[0]["vo"] = ["3가지를 알려드려요"]
cuts[1]["vo"] = ["특히 1위를 다들 몰라요"]'

t "첫 편은 무엇이든 통과"          "$(run "$(mk rot_first)")" "계약 통과"

PREV="$(mk rot)"                                   # 이번 편: F1
SIB="$(dirname "$PREV")/2026-08-15-앞편"; mkdir -p "$SIB"
echo '{"meta":{"format":"F1"}}' > "$SIB/storyboard.json"
t "드라마 뒤에 또 드라마면 잡는다"  "$(run "$PREV")" "이번은 \*\*F3\*\* 다"
echo '{"meta":{"format":"F3"}}' > "$SIB/storyboard.json"
t "F3 뒤 드라마는 통과"            "$(run "$PREV")" "계약 통과"

# F3 가 연속이면 대조군이 안 생긴다
PREV2="$(mk rot_f3f3 "$F3MIN")"
SIB2="$(dirname "$PREV2")/2026-08-15-앞편"; mkdir -p "$SIB2"
echo '{"meta":{"format":"F3"}}' > "$SIB2/storyboard.json"
t "F3 연속을 잡는다"               "$(run "$PREV2")" "S12 F3 가 연속이다"

# 드라마끼리는 여전히 번갈아야 한다 — 직전 F3 앞의 드라마가 F1 이었으면 이번은 F2 다
PREV3="$(mk rot_drama)"                            # 이번 편: F1
B="$(dirname "$PREV3")"; mkdir -p "$B/2026-08-14-앞앞편" "$B/2026-08-15-앞편"
echo '{"meta":{"format":"F1"}}' > "$B/2026-08-14-앞앞편/storyboard.json"
echo '{"meta":{"format":"F3"}}' > "$B/2026-08-15-앞편/storyboard.json"
t "드라마가 안 번갈면 잡는다"       "$(run "$PREV3")" "직전 드라마 편도 F1"

t "자기 자신은 이력이 아니다"        "$(run "$(mk rot2)")" "계약 통과"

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
# 🔴 «계약 통과»로 재지 않는다 — 2026-08-25 픽스처는 S59·S61(연구 착지·예고)도 같이 걸려서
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
for c in cuts[2:]: c[\"label\"] = \"«아이 말»\"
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
t "자막 줄바꿈을 잡는다"     "$(run "$(mk c_br   'cuts[2]["vo"][0]="금방이//언제야?"')")"                     "S13.*자막에"
# 🔴 2026-08-18: `==강조==` 는 열렸다 (ADR-0034 ④ · T11 부분 개방). 막는 건 이제 «개수»다(S43).
#    `//`·`[[` 는 그대로 막힌다 — 그 둘은 CTA 문법이고 자막에 오면 자막이 2종이 된다.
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
  "$(run "$(mk g_clip 'cuts[2]["vo"][0]="엄마는 «아무것도 없어» 해"')")"                  "S35 어미가 잘렸다"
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

echo "▶ 첫 댓글 설계 (S37 — 2026-08-20 축소 · ADR-0038)"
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
t "CTA 초가 2.5 가 아니면 잡는다" \
  "$(run "$(mk b_cta  'cta["sec"]=5')")"                                          "S47 cta.sec"
t "예상 총 길이가 형식 상한을 넘으면 잡는다" \
  "$(run "$(mk b_tot  'meta["voiced"]=True; cuts.extend([dict(cuts[-1], n=20+i) for i in range(5)]); [c.__setitem__("sec", 4.0) for c in cuts]')")" "S47 예상 총 길이"
t "닫힌 착지에 landSec 이 있으면 잡는다" \
  "$(run "$(mk b_lr   'meta["landSec"]=2.5')")"                                   "S29 landing=resolved"
t "예산 안쪽 대본은 통과한다" "$(run "$(mk b_ok)")"                                "계약 통과"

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
t "자막에 //·[[ 는 여전히 막는다" \
  "$(run "$(mk s_mk   'cuts[2]["vo"]=["홱 돌면//못 따라오겠지"]')")"                "S13.*자막에"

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
  "$(run "$(mk k_selfq 'meta["speaker"]="parent"; cuts[2]["vo"]=["«다들 가잖아» 하고 말았어"]; cuts[3]["vo"]=["우리 애는 대답을 안 했어"]')")" \
  "계약 통과"
t "child 편은 인용을 계속 쓴다"  "$(run "$(mk k_ch  'cuts[2]["vo"]=["«안 갈래» 하고 울어"]')")" "계약 통과"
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

t "SC 는 F-로테이션을 안 받는다 (S12 무발동)"   "$(echo "$(run "$(mk sc_rot "$SCOK")")" | grep -c 'S12')" "^0$"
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
sc[2]["vo"]=["«밀리가 먼저 그랬어»"]')")" | grep -c 'S55')" "^0$"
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

# 🔴 S61 — 예고 컷 (2026-08-24 사용자 피드백). 연구 구간이 있으면 훅·약속에 «선생님 예고»가
#   있어야 한다. «만들 수 있는 것»으로 두면 안 넣는다(삽질방지 ⑬) — 그래서 기계가 요구한다.
PEEK='
d["meta"]["landing"] = "research"
d["meta"].pop("takeaway", None)
d["meta"]["research"] = {"journal":"J · 2014","q":"질문",
  "rows":[{"n":"3세","items":[{"ok":True,"t":"말한다"}]}],"src":"출처 (2014)"}
d["cuts"].append(dict(d["cuts"][-1], n=90, rcard=True, vo=["연구 한 줄이에요"]))
d["cuts"][-1].pop("rank", None); d["cuts"][-1].pop("label", None)
d["cuts"][-1].pop("motion", None)'
t "연구가 있는데 예고가 없으면 잡는다 (S61)" "$(run "$(mk s61_none "$DENS$PEEK" 2026-08-25)")" "S61 예고 컷이 없다"
t "예고가 있으면 통과한다 (S61)" "$(run "$(mk s61_ok "$TTL$DENS$PEEK"'
_p = dict(d["cuts"][0], n=91, seg="H", rcard=True, rpeek=True, vo=["영상 끝까지 보시면"])
_p.pop("rank", None); _p.pop("label", None); _p.pop("motion", None)
d["cuts"].insert(1, _p)' 2026-08-25)")" "계약 통과"
t "예고가 본문에 있으면 잡는다 (S61)" "$(run "$(mk s61_mid "$DENS$PEEK"'
_p = dict(d["cuts"][0], n=91, seg="B", rcard=True, rpeek=True, vo=["영상 끝까지 보시면"])
_p.pop("rank", None); _p.pop("label", None); _p.pop("motion", None)
d["cuts"].insert(3, _p)' 2026-08-25)")" "S61 예고 컷이 본문"
t "신설일 이전 재고는 면제 (S61)" "$(echo "$(run "$(mk s61_old "$DENS$PEEK" 2026-08-22)")" | grep -c 'S61')" "^0$"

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
t "연구 컷이어도 «~세요»는 잡는다 (S9)" \
  "$(run "$(mk s9_rc_preach '
cuts.append(dict(cuts[-1], n=91, seg="B", rcard=True, vo=["오늘부터 이렇게 해보세요"]))
d["meta"]["research"]={"journal":"J · 2014","q":"질문","bars":[{"name":"가","val":"1%","pct":10}],"src":"출처"}
')")" "S9 컷91"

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
#    2026-08-20 규격이라 늦은 날짜를 주면 S20·S59·S61·S64(각자 자기 신설일이 있다)에
#    같이 걸린다 — 그걸로 판정하면 이 시험이 «다른 규칙의 상태»를 재게 된다.
NEWSOFT='동화를 읽는 아이에서 동화를 만드는 아이로, 곧 나와요.//[[프로필 링크]]에서 먼저 알려드려요.'
OLDSOFT='아이가 직접 만드는 동화책, 곧 나와요.//[[프로필 링크]]에서 먼저 알려드려요.'
soft16() { echo "$(run "$1")" | grep -c 'S16 soft'; }
t "전환일 이전 편은 옛 문구를 요구한다"   "$(soft16 "$(mk soft_old   "cta['soft']='$OLDSOFT'" 2026-08-25)")" "^0$"
t "전환일 이후 편은 새 문구를 요구한다"   "$(soft16 "$(mk soft_new   "cta['soft']='$NEWSOFT'" 2026-08-27)")" "^0$"
t "전환일 이후 편이 옛 문구를 쓰면 반려"  "$(soft16 "$(mk soft_stale "cta['soft']='$OLDSOFT'" 2026-08-27)")" "^1$"
t "전환일 이전 편이 새 문구를 쓰면 반려"  "$(soft16 "$(mk soft_early "cta['soft']='$NEWSOFT'" 2026-08-25)")" "^1$"
t "반려 메시지가 «기다리는 문구»를 알려준다" \
  "$(run "$(mk soft_msg "cta['soft']='$OLDSOFT'" 2026-08-27)")" "기다리는 문구"
# FOLLOW·PROMISE 는 이력이 한 줄뿐 — «날짜와 무관하게 같은 값»이 맞는 동작이다
t "버튼 문구는 전환일 이후도 같은 값" \
  "$(run "$(mk flw_a "cta['follow']='팔로우 눌러요'" 2026-08-27)")" "버튼 문구 고정 위반"
t "버튼 문구는 전환일 이전도 같은 값" \
  "$(run "$(mk flw_b "cta['follow']='팔로우 눌러요'" 2026-08-25)")" "버튼 문구 고정 위반"

[ $FAIL -eq 0 ] && echo "✅ 전부 통과" || { echo "❌ 실패 있음"; exit 1; }
