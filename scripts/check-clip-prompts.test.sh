#!/usr/bin/env bash
# check-clip-prompts.py 동작 검증 — 모순 세 종류를 잡나, 깨끗한 건 조용한가,
# 그리고 🔴 **못 읽으면 «없다»가 아니라 «판정 불가»라고 하나.**
#
# 🔴 마지막 항목이 이 파일의 핵심이다. ce 세션이 커버 검사를 두 번 잘못 짰는데
#    (1차: 검사가 죽으며 «커버 없다»로 거짓 반려 · 2차: 스텝이 죽었는데 통과)
#    두 실패 모양이 **겉으로 같다** — 조용한 통과는 조용한 실패와 구분이 안 된다.
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
t() { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi; }

run() { # run <프롬프트> [motion] → 판정 메시지(없으면 «조용»)
  P="$1" M="${2-달린다}" python3 - <<'PY'
import importlib.util, os
s = importlib.util.spec_from_file_location("g", "scripts/check-clip-prompts.py")
g = importlib.util.module_from_spec(s); s.loader.exec_module(g)
print(" | ".join(g.check_one(9, os.environ["P"], os.environ["M"])) or "조용")
PY
}
D="Director's note (Korean, follow it):"

echo "▶ 클립 프롬프트 모순 관문"

t "C1 «어른은 조각» 잠금 + 어른 동작 지시" \
  "$(run "Any adult in this frame stays a FRAGMENT — whatever part of them the first frame shows is all.
$D 엄마가 고개를 돌려 아이를 본다.")" "C1"

t "C2 «들고남 금지» 잠금 + 퇴장 지시" \
  "$(run "🔴 NOBODY AND NOTHING ENTERS OR LEAVES the frame.
$D 엄마의 뒷모습이 화면 오른쪽 밖으로 나가고, 밀리는 그대로 앉아 있다.")" "C2"

t "C3 «카메라 고정» 잠금 + 카메라 이동 지시" \
  "$(run "The camera is locked off: no pan, no zoom, no dolly.
$D 카메라가 따라 움직이며 얼굴로 다가간다.")" "C3"

t "깨끗한 프롬프트는 조용하다" \
  "$(run "🔴 NOBODY AND NOTHING ENTERS OR LEAVES the frame.
$D 밀리가 고개만 문 쪽으로 돌린다.")" "^조용$"

# 🔴 잠금이 «안 켜진» 프롬프트는 노트에 퇴장이 있어도 조용해야 한다 —
#    모순은 «두 지시가 부딪히는 것»이지 낱말 하나가 아니다.
t "잠금이 없으면 퇴장 지시는 모순이 아니다" \
  "$(run "A plain prompt with no locks at all.
$D 엄마가 화면 밖으로 나간다.")" "^조용$"

# 🔴 여기가 이 파일의 핵심 — 못 읽으면 통과가 아니라 «판정 불가»다
t "감독 노트를 못 찾으면 «판정 불가»로 실패한다" \
  "$(run "The camera is locked off: no pan, no zoom.")" "감독 노트를 못 찾았다"

t "판정 불가를 «모순 없음»으로 세지 않는다" \
  "$(run "The camera is locked off.")" "통과시키지 않는다"

# 🔴 짝 시험이 잡아 준 자리 (2026-09-02) — 첫 판은 이것도 실패시켜 `gen-clips.test.sh` 를 깼다.
#    `motion` 이 비면 감독 노트가 **원래 안 붙는다**. 모순할 대상이 없으니 조용해야 한다.
t "시킨 동작이 없으면 노트가 없어도 조용하다" \
  "$(run "The camera is locked off." "")" "^조용$"


# 🔴 K3 — 속마음 컷은 아무도 입을 안 움직인다 (2026-09-05 · ADR-0320)
#    판정(is_inner)과 관문(check_inner)을 **따로** 본다. 판정만 맞고 관문이 헛돌면
#    프롬프트가 옛 템플릿으로 돌아가도 조용히 통과한다 — 그게 이 규칙이 막으려는 병이다.
echo "▶ K3 — 속마음 컷"
k3() { # k3 <vo(JSON)> <voWho(JSON 또는 -)> <프롬프트가 입을 닫히나(y/n)>
  V="$1" W="$2" M="$3" python3 - <<'PY'
import importlib.util, json, os
s = importlib.util.spec_from_file_location("g", "scripts/check-clip-prompts.py")
g = importlib.util.module_from_spec(s); s.loader.exec_module(g)
cut = {"vo": json.loads(os.environ["V"])}
if os.environ["W"] != "-":
    cut["voWho"] = json.loads(os.environ["W"])
p = ("ONLY the following moves. NOBODY SPEAKS in this shot."
     if os.environ["M"] == "y" else
     "ONLY the following moves. MILLI's mouth opens and closes as if speaking.")
print(("속마음" if g.is_inner(cut) else "대사"), "·",
      " | ".join(g.check_inner(9, p, cut)) or "조용")
PY
}
t "K3 따옴표 없는 자막은 속마음이다"            "$(k3 '["오늘도 결국","소리를 질렀어요"]' - y)" "^속마음"
t "K3 인용 자막은 실제 대사다"                  "$(k3 '["\"엄마 미워!\""]' - n)" "^대사"
t "K3 voWho 가 있으면 실제 대사다"              "$(k3 '["엄마가 그랬어요"]' '["child"]' n)" "^대사"
t "K3 자막 없는 컷도 속마음이다 (무대사 오프닝)"  "$(k3 '[]' - y)" "^속마음"
# 🔴 여기가 핵심 — 관문이 실제로 «막나». 판정만 맞고 안 막으면 헛도는 게이트다
t "K3 속마음인데 말하는 입을 시키면 반려한다"     "$(k3 '["오늘도 결국"]' - n)" "속마음인데 프롬프트가"
t "K3 속마음에 입을 닫히면 조용하다"             "$(k3 '["오늘도 결국"]' - y)" "조용$"
t "K3 실제 대사 컷은 말하는 입이어도 조용하다"    "$(k3 '["\"엄마 미워!\""]' - n)" "조용$"
# 🔴 인용 옆에 서술이 있으면 그 인용은 «생각»이다 (2026-09-05 정정 · ADR-0325)
t "K3 줄이 전부 인용이면 대사다"          "$(k3 '["\"이것도 아직 못 해?\"","\"한번 해볼까?\""]' - n)" "^대사"
t "K3 인용 옆에 서술이 있으면 속마음이다"  "$(k3 '["\"우리 애만 늦는 건가?\"","갑자기 불안해졌어요"]' - y)" "^속마음"
t "K3 그 컷에 말하는 입을 시키면 반려한다" "$(k3 '["\"우리 애만 늦는 건가?\"","갑자기 불안해졌어요"]' - n)" "속마음인데 프롬프트가"
t "K3 서술 옆 인용도 voWho 로 덮어쓴다"    "$(k3 '["\"우리 애만 늦는 건가?\"","갑자기 불안해졌어요"]' '["mom"]' n)" "^대사"
t "K3 빈 줄은 세지 않는다"                "$(k3 '["\"엄마 미워!\"","  "]' - n)" "^대사"

# ── K84 촬영 문법 필드 (2026-09-06 · ADR-0344) ──────────────────────────────
runcam() { # runcam <cut-json> [format] → 판정(없으면 «조용»)
  C="$1" F="${2-F1}" python3 - <<'PY'
import importlib.util, json, os
s = importlib.util.spec_from_file_location("g", "scripts/check-clip-prompts.py")
g = importlib.util.module_from_spec(s); s.loader.exec_module(g)
cp = g._load("cp", "scripts/clip-prompt.py")
cut = json.loads(os.environ["C"])
print(" | ".join(g.check_cam(7, cut, {"format": os.environ["F"]}, cp)) or "조용")
PY
}

echo "▶ K84 촬영 문법 필드 — 어휘·note·SC·정지 컷·light"

t "K84 필드가 없으면 조용하다 (옛 대본 그대로)" \
  "$(runcam '{"motion":"밀리가 고개를 든다"}')" "^조용$"
t "K84 static + angle eye 는 조용하다" \
  "$(runcam '{"cam":{"move":"static","angle":"eye"}}')" "^조용$"
t "K84 dolly-in + note 는 조용하다" \
  "$(runcam '{"cam":{"move":"dolly-in","note":"두 걸음 뒤의 밀리에게 천천히 다가간다"}}')" "^조용$"
t "K84 어휘 밖 move 는 반려 (조립기가 잠금으로 떨어진다)" \
  "$(runcam '{"cam":{"move":"orbit","note":"돈다"}}')" "K84 cam.move='orbit'"
t "K84 move 가 있는데 note 가 없으면 반려 — 「어디로」가 없으면 표류한다" \
  "$(runcam '{"cam":{"move":"pan-left"}}')" "cam.note"
t "K84 angle 이 어휘 밖이면 반려" \
  "$(runcam '{"cam":{"move":"static","angle":"dutch"}}')" "cam.angle='dutch'"
t "K84 SC 에서 zoom 은 반려 (S96 · 코미디는 멀리서)" \
  "$(runcam '{"cam":{"move":"zoom-in","note":"밀리 얼굴로"}}' SC)" "에서 cam.move=zoom-in"
t "K84 SC 에서 pan 은 된다" \
  "$(runcam '{"cam":{"move":"pan-right","note":"식탁을 훑는다"}}' SC)" "^조용$"
t "K84 되감기 «정지» 컷에 움직임은 반려" \
  "$(runcam '{"motion":"화면 정지. 자막 교체 — 혼자 놀았어 → 말이 안 나왔어","cam":{"move":"dolly-in","note":"밀리에게"}}')" "정지» 컷인데"
t "K84 light 20자 넘으면 반려" \
  "$(runcam '{"light":"창가에서 들어오는 늦은 오후의 역광이 밀리의 머리카락을 감싼다"}')" "light 가 [0-9]+자"
t "K84 light 20자 안은 조용하다" \
  "$(runcam '{"light":"창가 역광 · 늦은 오후"}')" "^조용$"
t "K84 움직이는 컷의 motion 에 «카메라는 고정» 이 남아 있으면 반려 (C3 가 못 보는 자리)" \
  "$(runcam '{"motion":"밀리가 고개를 든다. 카메라는 고정이다.","cam":{"move":"dolly-in","note":"얼굴로"}}')" "카메라는 고정"
t "K84 static 컷의 motion 에 «카메라는 고정» 은 조용하다 (모순이 아니다)" \
  "$(runcam '{"motion":"밀리가 고개를 든다. 카메라는 고정이다.","cam":{"move":"static"}}')" "^조용$"
t "K84 cam 이 객체가 아니면 반려" \
  "$(runcam '{"cam":"dolly-in"}')" "은 객체다"

# ── K85 연출 파생 (2026-09-06 · ADR-0345) ────────────────────────────────────
rundir() { # rundir <cut-json> <folder-name> → 판정(없으면 «조용»)
  C="$1" F="$2" python3 - <<'PY'
import importlib.util, json, os
s = importlib.util.spec_from_file_location("g", "scripts/check-clip-prompts.py")
g = importlib.util.module_from_spec(s); s.loader.exec_module(g)
cp = g._load("cp", "scripts/clip-prompt.py")
print(" | ".join(g.check_direct(4, json.loads(os.environ["C"]), os.environ["F"], cp)) or "조용")
PY
}
derive() { # derive <cut-json> <folder-name> → 파생된 cam.move (없으면 «없음»)
  C="$1" F="$2" python3 - <<'PY'
import importlib.util, json, os
s = importlib.util.spec_from_file_location("cp", "scripts/clip-prompt.py")
cp = importlib.util.module_from_spec(s); s.loader.exec_module(cp)
print((cp.derived_cam(json.loads(os.environ["C"]), os.environ["F"]) or {}).get("move") or "없음")
PY
}
NEW="output/drafts/2026-09-20-새편"; OLD="output/drafts/2026-09-02-옛편"

echo "▶ K85 연출 파생 — 속마음은 얼굴로, 대사는 세우고, 회상은 표지"

t "K85 파생: 속마음 컷(따옴표·voWho 없음)은 dolly-in 이 된다" \
  "$(derive '{"vo":["그 말이 제일 무서워"],"shot":"close"}' "$NEW")" "^dolly-in$"
t "K85 파생: 대사 컷(voWho)은 파생하지 않는다" \
  "$(derive '{"vo":["\"오늘 누구랑 놀았어?\""],"voWho":["parent"]}' "$NEW")" "^없음$"
t "K85 파생: 인용 줄은 대사라 파생하지 않는다" \
  "$(derive '{"vo":["\"같이 놀자\""]}' "$NEW")" "^없음$"
t "K85 파생: 옛 편(소급 안 함)은 속마음이어도 파생하지 않는다" \
  "$(derive '{"vo":["그 말이 제일 무서워"]}' "$OLD")" "^없음$"
t "K85 파생: 되감기 «정지» 컷은 속마음이어도 파생하지 않는다" \
  "$(derive '{"vo":["말이 안 나왔어"],"motion":"화면 정지. 자막 교체"}' "$NEW")" "^없음$"
t "K85 파생: 대본의 cam 이 있으면 그것이 이긴다" \
  "$(derive '{"vo":["그 말이 제일 무서워"],"cam":{"move":"crane-up","note":"위로"}}' "$NEW")" "^crane-up$"
t "K85 속마음 컷에 이유 없는 static 은 반려" \
  "$(rundir '{"vo":["그 말이 제일 무서워"],"cam":{"move":"static"}}' "$NEW")" "이유 없이"
t "K85 속마음 컷 static + note 는 연출가의 선택 — 조용" \
  "$(rundir '{"vo":["그 말이 제일 무서워"],"cam":{"move":"static","note":"이 컷은 정지가 낫다 — 뒤 컷이 다가간다"}}' "$NEW")" "^조용$"
t "K85 대사 컷이 close 로 dolly-in 하면 반려 (속마음과 겹친다)" \
  "$(rundir '{"vo":["\"같이 놀자\""],"voWho":["child"],"shot":"close","cam":{"move":"dolly-in"}}' "$NEW")" "겹쳐"
t "K85 회상에 voWho 가 있으면 반려" \
  "$(rundir '{"vo":["\"같이 놀자\""],"voWho":["child"],"flashback":true}' "$NEW")" "회상 컷에 voWho"
t "K85 flashback 이 불리언이 아니면 반려" \
  "$(rundir '{"vo":["그때"],"flashback":"yes"}' "$NEW")" "true/false"
t "K85 옛 편은 전부 조용하다" \
  "$(rundir '{"vo":["그 말이 제일 무서워"],"cam":{"move":"static"}}' "$OLD")" "^조용$"


# 🔴 판정이 **한 곳**에만 있나 (2026-09-08 · ADR-0353)
#    사본이 생기면 갈리고, 갈려도 안 터진다 — 실측으로 사흘 동안 아무도 못 봤다.
echo "▶ 속마음 판정은 한 곳에만 있다"
t "검사기가 clip-prompt 의 함수를 그대로 쓴다" "$(python3 - <<'PY'
import importlib.util
def load(n,p):
    s=importlib.util.spec_from_file_location(n,p); m=importlib.util.module_from_spec(s); s.loader.exec_module(m); return m
g=load("g","scripts/check-clip-prompts.py"); cp=load("cp","scripts/clip-prompt.py")
cut={"vo":['"우리 애만 늦는 건가?"',"갑자기 불안해졌어요"]}
print("같음" if g.is_inner(cut)==cp.is_inner_voice(cut)==True else "갈림")
PY
)" "^같음$"
t "검사기에 판정 사본이 없다" \
  "$(grep -c 'not all(.*in str(l) for l in lines)' scripts/check-clip-prompts.py)" "^0$"


# 🔴 지시된 표정은 조각이 아니다 (2026-09-08 · ADR-0354)
#    낱말 인접으로 뜻을 추측하던 규칙이 **세 번째로** 뒤집혔다 — 「얼굴 앞에 아무것도 없다」
#    (손이 얼굴을 안 가린다)를 「얼굴이 안 보인다」로 읽었고 Kling 이 사유 없이 failed 를 줬다.
echo "▶ 어른의 표정을 지시한 컷은 «조각»으로 잠기지 않는다"
_frag() { # _frag <scene> <face(JSON)> → 조각|사람
  # 🔴 `clip-prompt.py` 에는 부를 수 있는 조립 함수가 없다 — 프롬프트는 `main()` 안에서
  #    만들어진다. 그래서 검사기도 이 스크립트를 **하위 프로세스로** 돌린다.
  #    시험도 같은 길로 가야 «실제로 나가는 프롬프트»를 재는 것이 된다.
  local d; d="$(mktemp -d "${TMPDIR:-/tmp}/lt-frag-$$-XXXXXX")"
  SCENE="$1" FACE="$2" python3 - "$d" <<'PYFIX'
import json, os, sys
sb = {"meta": {"cast": ["milli", "mother"], "title": "t"},
      "cuts": [{"n": 0, "kind": "scene", "shot": "close", "emotion": "좌절",
                "vo": ["한 줄이에요"], "motion": "고개가 천천히 숙어진다.",
                "scene": os.environ["SCENE"], "face": json.loads(os.environ["FACE"])}]}
json.dump(sb, open(os.path.join(sys.argv[1], "storyboard.json"), "w", encoding="utf-8"),
          ensure_ascii=False)
PYFIX
  local out; out="$(python3 scripts/clip-prompt.py "$d" --cut 0 2>/dev/null)"
  rm -rf "$d"
  case "$out" in *FRAGMENT*) echo "조각" ;; "") echo "빈프롬프트" ;; *) echo "사람" ;; esac
}
# 뜻이 뒤집히던 그 문장 — 손이 얼굴을 «가리지 않는다»는 뜻이다
t "「얼굴 앞에 아무것도 없다」 + 엄마 표정 지시 → 사람" \
  "$(_frag '두 손이 얼굴에서 멀리 떨어져 무릎 위에 있다. 얼굴 앞에 아무것도 없다.' '{"엄마":"눈썹 안쪽이 올라간다"}')" "^사람$"
t "「얼굴은 프레임 밖이다」 여도 엄마 표정을 지시했으면 사람" \
  "$(_frag '엄마의 얼굴은 프레임 밖이다.' '{"엄마":"입이 굳는다"}')" "^사람$"
# 🔴 원래 뜻은 살아 있어야 한다 — 아이만 지시된 컷은 그대로 잠긴다
t "아이만 표정을 지시했으면 어른은 조각으로 잠긴다" \
  "$(_frag '엄마의 얼굴은 프레임 밖이다. 밀리만 화면에 있다.' '{"밀리":"눈이 커진다"}')" "^조각$"
t "표정 지시가 아예 없어도 조각 판정은 그대로" \
  "$(_frag '엄마의 얼굴은 프레임 밖이다.' '{}')" "^조각$"

# ── K84 정지 표지 — 목록이 좁아 헛돌던 자리 (2026-09-16 회귀) ──────────────
# 🔴 밥먹다일어나 컷3 의 motion 이 「정지. 사람도 카메라도 움직이지 않는다.」였는데
#    K84 가 한 줄도 안 잡았다. 그 컷은 dolly-in 이라 프롬프트 맨 뒤 노트가 앞의 카메라
#    문장과 싸우는 채 크레딧으로 갈 뻔했다. 낱말을 넓혔으니 그 꼴들을 여기서 못박는다.
K84W() { python3 -c "
import importlib.util, sys
s = importlib.util.spec_from_file_location('m', 'scripts/check-clip-prompts.py')
m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
mo = sys.argv[1]
hit = any(k in mo for k in m.K84_FIXED_WORDS) or bool(m.K84_FREEZE_RE.search(mo)) \
      or any(k in mo for k in m.K84_FREEZE)
print('잡음' if hit else '놓침')" "$1"; }

t "「정지. 사람도 카메라도 움직이지 않는다.」를 잡는다" \
  "$(K84W '정지. 사람도 카메라도 움직이지 않는다.')" '^잡음$'
t "「카메라도 움직이지」 꼴을 잡는다" \
  "$(K84W '밀리가 일어서고 카메라도 움직이지 않는다')" '^잡음$'
t "옛 꼴(「화면 정지」)도 그대로 잡는다" \
  "$(K84W '화면 정지 + 자막만 바뀐다')" '^잡음$'
# 🔴 넓히면서 «정지»가 들어간 멀쩡한 문장까지 잡으면 안 된다 — 여는 자리만 본다
t "문장 가운데의 «정지»는 안 잡는다 (과잉 반응 방지)" \
  "$(K84W '밀리가 걸음을 멈췄다가 다시 걷는다. 정지선 앞이다')" '^놓침$'


# ── K99. 전환문장이 속마음 컷에서 입을 벌린다 ── (2026-10-01 · ADR-0583)
#
# 🔴 왜 — 속마음 컷 프롬프트에 «입을 다문 채로 끝까지»와 파생 전환문장
#    「다문 입에서 **털어놓는 입으로 벌어지고**」가 같이 들어가 정면으로 싸웠다.
#    모순된 프롬프트는 Kling 이 **사유 없이 failed** 를 준다.
# 🔴 정규식을 좁게 잡으면 못 잡는다 — 실제 문장은 「입**에서** … 입**으로** 벌어지고」라
#    「입」과 「벌어」 사이에 조사가 낀다. 그래서 **닫는 쪽 문장**도 같이 시험해
#    과잉 반응을 막는다(「벌어져 있던 입이 다물리기 시작한 얼굴」은 조용해야 한다).
echo "▶ K99 전환 ↔ 입 잠금"
K99() { python3 - "$1" <<'PY99'
import re, sys
rx = re.compile(r"입[^.·,\n]{0,8}?(?:벌어|벌려|열리|열어|떼[어고])")
print("잡음" if rx.search(sys.argv[1]) else "놓침")
PY99
}
t "🔴 «입으로 벌어지고» 를 잡는다 (조사가 껴 있어도)" \
  "$(K99 '다문 입에서 털어놓는 입으로 벌어지고, 눈이 아래에서 앞으로 올라온다')" '^잡음$'
t "«입이 크게 벌어진다» 도 잡는다" \
  "$(K99 '입이 크게 벌어진다')" '^잡음$'
t "🔴 닫는 문장은 안 잡는다 (과잉 반응 방지)" \
  "$(K99 '벌어져 있던 입이 다물리기 시작한 얼굴')" '^놓침$'
t "입이 안 나오는 전환도 안 잡는다" \
  "$(K99 '떠돌던 눈이 한 점에 멈추고, 입술이 안으로 말린다')" '^놓침$'
t "검사기가 shift 파일을 읽는 자리가 있다" \
  "$(grep -c 'cut{n}.shift.txt' scripts/check-clip-prompts.py)" '^1$'

[ $FAIL -eq 0 ] && echo "✅ 전부 통과" || { echo "❌ 실패 있음"; exit 1; }
