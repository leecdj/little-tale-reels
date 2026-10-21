#!/usr/bin/env bash
# make-caption.py 동작 검증 (실행 기반 — 이 저장소엔 테스트 프레임워크가 없다)
#
# 🔴 왜 생겼나: 릴스 1호까지 **릴스에는 캡션이 없었다.** 무음 릴스에서 캡션 첫 줄이
#    「무슨 말인지」를 전하는 유일한 문자 통로인데 그게 비어 있었다 (2026-08-17).
#
# 🔴 2026-09-01 · ADR-0162 로 골격이 **v4(질문 한 줄)** 로 바뀌었다. 이 시험도 같이
#    바뀐다 — 옛 단언(「첫 줄이 속마음 · 둘째 줄이 행동」·「질문은 첫 댓글로」)은
#    v3 골격을 재던 것이고, 그 골격은 폐지됐다. 🔴 **시험을 안 고치면 새 규격이
#    «시험에서만» 틀린 것처럼 보인다**(tests/fixtures/caption/README.md 와 같은 조항).
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
t() { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi; }

mk() { # mk <이름> [파이썬 변형문]
  local d="$TMP/$1"; mkdir -p "$d"
  MUT="${2:-}" python3 - "$d" <<'PY'
import json, os, sys
d = {"meta": {"insight": "«나중에»가 언제인지 몰라요",
              "takeaway": "시계 대신 손바닥에 표시해요",
              "ask": "우리 아이는 어떻게 받아들이나요?"},
     "cuts": [{"n": 0, "vo": ["그림자가 먼저 도착해 있어"]}],
     "cta": {"promise": "답할 말을 [[매일 밤 한 편]]씩 올려요.",
             "soft": "아이가 직접 만드는 동화책, 곧 나와요.//[[프로필 링크]]에서 먼저 알려드려요."}}
mut = os.environ.get("MUT", "")
if mut:
    exec(mut)
json.dump(d, open(os.path.join(sys.argv[1], "storyboard.json"), "w", encoding="utf-8"),
          ensure_ascii=False)
PY
  echo "$d"
}
adopt() { # adopt <폴더> <줄> — 채굴기가 남기는 근거 파일을 흉내낸다
  LINE="$2" python3 - "$1" <<'PY'
import json, os, sys
json.dump({"version": 1, "candidates": [],
           "chosen": {"index": 0, "line": os.environ["LINE"]}},
          open(os.path.join(sys.argv[1], "caption-question.json"), "w", encoding="utf-8"),
          ensure_ascii=False)
PY
}
cap() { python3 scripts/make-caption.py "$1" --stdout 2>&1; }

echo "▶ make-caption.py — v4 골격 (질문 한 줄 · ADR-0162)"
D="$(mk ok)"
OUT="$(cap "$D")"
# 🔴 **첫 줄이 질문이다.** 인스타는 «더 보기» 위에 두 줄만 보여준다 — v3 는 거기에
#    장면 고백을 세우고 질문을 네 번째 덩어리에 뒀고, 첫 편이 조회 N · 댓글 N 이었다.
# 🔴 v5 (2026-09-02): 훅부가 «부름표 + 질문» 두 줄이 되면서 아래 줄 번호가 하나씩 밀렸다.
# 🔴 **부름표와 질문이 한 줄이다** (2026-09-02 · ADR-0186). 옛 판은 둘이 각각 한 줄이었고
#    이 단언들이 그 자리를 세고 있었다 — 한 줄로 붙으면서 뒤가 전부 한 칸씩 당겨졌다.
#    인스타 «더 보기» 위 두 줄에 질문이 **온전히** 들어가게 하는 것이 이 골격의 목적이다.
t "첫 줄이 부름표 + 질문이다" "$(echo "$OUT" | sed -n '2p')" "^\[같이 이야기해요 💬\] 우리 아이는 어떻게 받아들이나요\?$"
t "둘째 줄은 비어 있다"       "$(echo "$OUT" | sed -n '3p' | wc -c | tr -d ' ')" "^1$"
t "셋째 줄이 구분선이다"      "$(echo "$OUT" | sed -n '4p')" "^—$"
# 🔴 v3 골격의 잔재가 남으면 안 된다 — 장면·실토·연구가 캡션에 들어오는 순간
#    질문이 «더 보기» 아래로 밀린다(그게 v4 가 고친 병이다).
t "장면 고백이 안 들어간다"   "$(echo "$OUT" | grep -c '나중에.*언제인지')" "^0$"
t "행동 한 줄이 안 들어간다"  "$(echo "$OUT" | grep -c '손바닥에 표시')" "^0$"
# 🔴 **정기성 약속 폐기** (2026-09-01 사용자 «매일밤 한편 올리는게 어려울거같아서»).
#    지킬 수 없는 약속은 깨질 때 정체성까지 데려간다. 계정 이름과 핸들만 남긴다.
t "정기성 약속이 사라졌다"    "$(echo "$OUT" | grep -c '매일 밤 한')" "^0$"
t "계정 정체성이 들어간다"    "$OUT" "리틀테일 \(@littletale.kids\)"
# 🔴 문구를 여기 **베껴 적지 않는다** — 정본은 `_locale_ko.WHAT_WE_DO_HISTORY` 다.
#    2026-09-04 에 그 줄이 「AI 시대에 …」로 바뀌었는데 이 시험만 옛 문구를 들고
#    있어서 **열흘 넘게 빨간불**이었다(2026-09-14 발견). 픽스처는 날짜가 없으므로
#    «지금 값»을 기다린다 — 생성기가 쓰는 것과 같은 자리에서 읽는다.
_WWD="$(python3 -c "import sys; sys.path.insert(0,'scripts'); import _locale_ko as L; print(L.WHAT_WE_DO)")"
t "하는 일 한 줄이 들어간다"  "$OUT" "$(printf %s "$_WWD" | sed 's/[.[\*^$]/\\&/g')"
# 🔴 A6 — 이 문구는 `check-comment.py` 의 `FOLLOW` 상수와 글자까지 같아야 한다.
#    규칙은 2026-08-25 에 섰는데 기계가 없어 이틀 만에 예약 14편 중 12편에서 사라졌다.
# 🔴 «내일 밤» → «다음 편» (2026-09-02 사용자 확정) — CTA 는 ADR-0161 으로 정기성을
#    버렸는데 캡션만 매일을 약속하고 있었다.
t "팔로우 한 줄이 들어간다"   "$OUT" "다음 편이 궁금하면 팔로우해 두세요\."
# 🔴 옛 판은 `check-comment.py` 를 **grep** 해서 리터럴이 같은지 봤다. 그건 «사본이 둘»을
#    전제한 시험이라, 문구가 바뀌자 시험도 같이 낡았다. 이제 생성기가 검사기에서 **읽어
#    오므로**(사본 없음) 두 값이 실제로 같은지를 런타임으로 잰다 — 배선이 끊기면 잡힌다.
t "A6 문구가 check-comment 와 같다 (사본이 아니라 배선)" "$(python3 - <<'PY6'
import importlib.util, os
def load(f):
    s = importlib.util.spec_from_file_location(f.replace("-", "_"), os.path.join("scripts", f))
    m = importlib.util.module_from_spec(s); s.loader.exec_module(m); return m
mc, cc = load("make-caption.py"), load("check-comment.py")
print("1" if mc.FOLLOW == cc.FOLLOW and mc.TALK_HEADER == cc.TALK_HEADER
      and mc.follow_for("2026-09-01-x") == cc.follow_for("2026-09-01-x") else "0")
PY6
)" "^1$"
# 🔴 맨 끝은 **North Star** 다 — 제품·링크 유도가 아니다 (ADR-0074 · 2026-08-27 사용자
#    「cta문구 바꿨잖아 … 규칙이 적용이 안 된 건가?」). 캡션 착지는 `cta.soft` 를 그대로
#    깔므로 `check-storyboard.SOFT` 를 바꾸면 여기까지 따라온다 — 그 배선을 이 줄이 지킨다.
# 🔴 픽스처 날짜가 `SOFT_SWITCH`(8/26) 이전이라 **옛 착지**가 맞다.
t "착지가 cta.soft 를 그대로 깐다" "$OUT" "프로필 링크에서 먼저 알려드려요"
# B7 — ADR-0031 이후 편은 해시태그가 **캡션 맨 끝** 3~5개다. 여태 이 상수는 정의만
# 돼 있고 아무도 안 써서 생성본에 해시태그가 **한 줄도** 없었다.
t "해시태그가 맨 끝에 붙는다"  "$(echo "$OUT" | grep -c '^#육아 ')" "^1$"
t "해시태그가 3~5개다"        "$(echo "$OUT" | tr ' ' '\n' | grep -c '^#')" "^5$"
t "자리표시자라고 알린다"      "$OUT" "기본 자리표시자"
# 마크업이 새어 나가면 인스타에 대괄호가 그대로 찍힌다
t "\[\[강조\]\] 마크업이 벗겨진다"   "$(echo "$OUT" | grep -c '\[\[')" "^0$"
t "== 강조 마크업이 벗겨진다"        "$(echo "$OUT" | grep -c '==')" "^0$"
t "// 는 줄바꿈이 된다"             "$(echo "$OUT" | grep -c '//')" "^0$"
# 🔴 첫 댓글은 폐지됐다 (ADR-0087 · 2026-08-27). 생성기가 계속 만들면 «없는 게 정상»인
#    파일이 매 편 생기고, 그 존재가 캡션 게이트의 합격선(`has_comment`)까지 바꾼다.
t "comment.txt 를 안 만든다"  "$(echo "$OUT" | grep -c 'comment.txt ──')" "^0$"

echo "▶ 질문의 근거 — caption-question.json 이 meta.ask 를 이긴다 (ADR-0144 Q1)"
# 🔴 캡션이 질문 한 줄뿐이면 **그 줄이 곧 캡션**이다. 근거 파일과 한 글자라도 다르면
#    게이트 Q1 이 반려하므로, 생성기가 같은 파일을 읽어야 파이프라인이 닫힌다.
D2="$(mk adopted)"; adopt "$D2" "부모님들은 아이가 글자를 못 읽을 때 어떻게 하세요?"
OUT2="$(cap "$D2")"
# 🔴 v5 (2026-09-02): 훅부는 «부름표 + 질문»이고 **한 줄**이다 (ADR-0186).
#    줄 번호로 집으면 골격이 바뀔 때마다 깨지므로 **줄 전체 일치**(grep -x)로 본다.
#    옛 판은 둘이 각각 한 줄이라 「질문만 있는 줄」과 「부름표 다음 줄」을 셌다 —
#    붙으면서 둘 다 0이 됐다. 지금은 **붙은 그 한 줄**이 캡션에 정확히 한 번 있는지를 센다.
t "채택된 줄이 캡션이 된다"   "$(echo "$OUT2" | grep -cx '\[같이 이야기해요 💬\] 부모님들은 아이가 글자를 못 읽을 때 어떻게 하세요?')" "^1$"
t "부름표와 질문이 같은 줄이다" \
  "$(echo "$OUT2" | grep -c '^\[같이 이야기해요 💬\] .*?$')" "^1$"
t "meta.ask 는 밀려난다"      "$(echo "$OUT2" | grep -c '우리 아이는 어떻게')" "^0$"
t "근거가 있으면 안 조른다"    "$(echo "$OUT2" | grep -c 'mine-questions')" "^0$"
t "근거가 없으면 채굴을 시킨다" "$OUT" "mine-questions.py"

echo "▶ 착지 질문이 아예 없으면 만들지 않는다"
t "ask 가 없으면 오류"       "$(cap "$(mk noask 'd["meta"].pop("ask")')")" "착지 질문이 없습니다"
t "ask 없으면 exit 1"        "$(python3 scripts/make-caption.py "$(mk noask2 'd["meta"].pop("ask")')" >/dev/null 2>&1; echo $?)" "^1$"
t "storyboard 없으면 오류"    "$(python3 scripts/make-caption.py "$TMP/없음" 2>&1)" "storyboard.json 없음"

echo "▶ 파일 쓰기"
# 실제로 파일을 쓰는가 + BOM 이 없는가 (인스타 붙여넣기에서 첫 글자가 깨진다)
D3="$(mk write)"; python3 scripts/make-caption.py "$D3" >/dev/null 2>&1
t "caption.txt 를 쓴다"      "$([ -f "$D3/caption.txt" ] && echo ok)" "ok"
t "comment.txt 를 안 쓴다"   "$([ -f "$D3/comment.txt" ] && echo 있음 || echo 없음)" "^없음$"
# BOM(EF BB BF)이 붙으면 인스타 붙여넣기에서 첫 글자가 깨진다. 첫 바이트가 ef 면 안 된다.
t "BOM 없이 쓴다"            "$(head -c 1 "$D3/caption.txt" | xxd -p | grep -c '^ef$')" "^0$"

# 🔴 **사람이 쓴 것을 덮지 않는다** (2026-08-24). 2026-08-24 하루에 caption 이 다섯 번
#    덮였다 — `recompose-reel.sh` 가 매번 이 스크립트를 부르는데 캡션은 «뼈대만 깔고
#    사람이 채우는» 파일이라, 덮이면 사람이 쓴 문안이 자리표시자로 되돌아간다.
#    한 번은 사용자가 Buffer 에서 고친 문안까지 되밀렸다.
printf '사람이 쓴 캡션입니다.\n' > "$D3/caption.txt"
python3 scripts/make-caption.py "$D3" >/dev/null 2>&1
t "있는 caption.txt 를 안 덮는다"  "$(cat "$D3/caption.txt")" "^사람이 쓴 캡션입니다\.$"
t "그대로 둔다고 알린다"          "$(python3 scripts/make-caption.py "$D3" 2>&1)" "그대로 둡니다"
python3 scripts/make-caption.py "$D3" --force >/dev/null 2>&1
# 🔴 질문은 **부름표와 같은 줄**이다 (2026-09-02 · ADR-0186). 옛 판은 2행을 읽었다 —
#    부름표가 1행, 질문이 2행이었기 때문이다. 지금은 한 줄이라 1행을 읽는다.
t "--force 는 덮는다"             "$(sed -n '1p' "$D3/caption.txt")" "우리 아이는 어떻게 받아들이나요"
t "부름표와 질문이 «같은 줄»이다"  "$(sed -n '1p' "$D3/caption.txt")" '^\[같이 이야기해요 💬\] .*\?$'
t "부름표가 캡션 첫 줄이다"        "$(head -1 "$D3/caption.txt")" "^\[같이 이야기해요"
t "--force 는 옛 판을 남긴다"     "$(cat "$D3"/_versions/caption.txt.*.bak 2>/dev/null)" "^사람이 쓴 캡션입니다\.$"

echo "▶ 🔴 생성본이 게이트를 통과한다 (생성기 ↔ 검사기 배선)"
# 🔴 이 단언이 이 시험에서 제일 크다. 여태 생성본은 **해시태그도 서명 블록도 없어서**
#    `check-comment.py` 를 통과한 적이 없다 — 생성기와 게이트가 서로 다른 골격을 알고
#    있었고, 아무도 그 사실을 재지 않았다(CLAUDE.md §9 「조용히 틀리는 자리」).
D4="$TMP/2026-09-01-생성본"; mkdir -p "$D4"
cp "$(mk gate)/storyboard.json" "$D4/storyboard.json"
adopt "$D4" "부모님들은 아이가 글자를 못 읽을 때 어떻게 하세요?"
python3 scripts/make-caption.py "$D4" >/dev/null 2>&1
GOUT="$(python3 scripts/check-comment.py "$D4" 2>&1)"; GRC=$?
if [ "$GRC" -eq 0 ]; then echo "  ✓ 생성본이 check-comment.py 를 통과한다"
else echo "  ✗ 생성본이 게이트에 반려됐다"; printf '%s\n' "$GOUT" | sed 's/^/      /'; FAIL=1; fi


echo "▶ v6 — 연구 없는 편(meta.noResearch)은 빈칸을 안 남긴다 (2026-09-22 · ADR-0474)"
# 🔴 왜 생겼나: 이 포맷엔 연구 카드가 **없다.** 그런데 뼈대가 연구 칸·「그래서 할 말」 칸을
#    자리표시자로 깔아서, A13 이 「채우세요」라고 하는데 **채울 카드가 없었다**(실측 8편).
#    셋 다 이미 대본에 있는 값이다 — 간판 셋째 줄 · 커튼 위 한마디 · 연구 없음.
V6MUT='
meta["ep"] = "EP.14"
meta["coverQuote"] = "엄마,//물 줘!"
meta["epTitle"] = "핑계가 아니에요"
meta["parentLine"] = "자기 전에 한 번 더 올게."
meta["noResearch"] = True
cuts[0]["vo"] = ["불 끄면 엄마 방에 가잖아."]'
V6D="$(mk 2026-09-28-noresearch "meta = d['meta']; cuts = d['cuts']$(printf '\n%s' "$V6MUT")")"
V6OUT="$(cap "$V6D")"
t "회차가 훅 첫 줄 맨 앞에 붙는다"       "$(echo "$V6OUT" | sed -n '2p')" '^\[EP\.14\] "엄마, 물 줘!"$'
t "훅 둘째 줄이 간판 셋째 줄이다"        "$(echo "$V6OUT" | sed -n '3p')" '^핑계가 아니에요$'
t "«그래서 할 말» 자리에 커튼 위 한마디" "$(echo "$V6OUT" | grep -A1 '오늘은 이렇게' | tail -1)" '^자기 전에 한 번 더 올게\.$'
t "🔴 연구 자리표시자를 안 깐다"         "$(echo "$V6OUT" | grep -c '연구 한두 줄')" "^0$"
t "🔴 «그래서 할 말» 자리표시자도 없다"  "$(echo "$V6OUT" | grep -c '카드의 «그래서 할 말»')" "^0$"
t "🔴 생성본이 A13 을 통과한다 (배선)"   "$(echo "$V6OUT" | python3 -c "
import sys, pathlib
sys.path.insert(0, 'scripts')
import importlib
cc = importlib.import_module('check-comment')
e, w = cc.check_caption_v6(sys.stdin.read(), '$V6D')
print(' '.join(x for x in e if x.startswith('A13')) or 'A13없음')")" "^A13없음$"
# 🔴 회차표는 자리표시자가 아니다 — 모양이 같아서 A13 에 걸렸다(2026-09-22 실측).
t "🔴 연구 있는 편의 빈칸은 그대로 걸린다" \
  "$(cap "$(mk 2026-09-28-withresearch "meta = d['meta']; meta['coverQuote'] = '엄마,//물 줘!'")" | grep -c '연구 한두 줄')" "^1$"

echo "▶ v7 이야기형 — 🙋·🧠 는 자리표시자, 💡 의 큰따옴표 한 줄은 자동 (2026-10-02 · ADR-0604)"
# 🔴 편 날짜가 v7 경계(2026-10-02) 뒤면 이 뼈대가 나온다. 소급 0 — 09-21~10-01 편은 v6 다.
V7MUT="meta['ep'] = 'EP.28'
meta['coverQuote'] = '나 혼자//못 해'
meta['parentLine'] = '엄마 여기서 볼게.//다 올라가면 손 흔들어 줘.'"
V7D="$(mk 2026-10-25-v7s "meta = d['meta']$(printf '\n%s' "$V7MUT")")"
V7OUT="$(cap "$V7D")"
# 🔴 **회차 번호는 걷었다** (2026-10-02 사장님 · ADR-0610). 화면에서 번호를 뗀 ADR-0607 과
#    같은 자리다 — 간판은 「속마음 동화」 하나다. 이 시험이 뒤집히지 않으면 생성기만 고치고
#    시험은 옛 규격을 든 채 남아, 다음 사람이 번호를 되살려도 **빨개지지 않는다.**
t "첫 줄에 회차가 **없다** (ADR-0610)"  "$(echo "$V7OUT" | sed -n '2p' | grep -c '^\[EP\.')" "^0$"
t "첫 줄이 비어 있지 않다"              "$(echo "$V7OUT" | sed -n '2p' | tr -d ' ' | wc -c | tr -d ' ')" "^[2-9][0-9]*$"
# 🔴 **골격이 2026-10-21 에 옮겨 갔다** (ADR-0730 이 ADR-0604 D6 을 갈음). 사장님 발행본
#    EP.34·35 에서 뜬 꼴이다 — 🙋 가 **캡션의 첫 줄**이고(앞에 따로 서던 훅 줄이 없다),
#    꼬리는 🌱 💬 💾 이며 ❤️ 는 안 쓴다. 💡 아래에 1️⃣2️⃣3️⃣ 단계가 선다.
t "🙋 로 연다 (첫 줄이 곧 🙋)"          "$(echo "$V7OUT" | sed -n '2p' | grep -c '^🙋 ')" "^1$"
t "🧠 칸 머리가 있다"                  "$(echo "$V7OUT" | grep -c '^🧠 ')" "^1$"
t "💡 아래 1️⃣2️⃣3️⃣ 단계가 셋"           "$(echo "$V7OUT" | grep -cE '^(1️⃣|2️⃣|3️⃣) ')" "^3$"
t "🌱 💬 💾 꼬리 셋이 있다"            "$(echo "$V7OUT" | grep -cE '^(🌱|💬|💾) ')" "^3$"
t "❤️ 는 안 깐다 (사장님 판에 없다)"     "$(echo "$V7OUT" | grep -c '^❤️ ')" "^0$"
# 🔴 `//` 는 카드의 줄바꿈 지시다 — 먼저 공백으로 바꾼다. `plain()` 을 먼저 부르면
#    큰따옴표 한 줄이 **두 줄로 쪼개진다**(2026-10-02 실측: EP.27).
t "💡 의 큰따옴표가 한 줄이다"         "$(echo "$V7OUT" | grep -c '^"엄마 여기서 볼게. 다 올라가면 손 흔들어 줘."$')" "^1$"
# 🔴 v6 의 잔재가 없어야 한다 — 해시태그·연구 줄·CTA 한 줄은 v7 이 안 쓴다.
t "해시태그를 안 깐다"                 "$(echo "$V7OUT" | grep -c '^#')" "^0$"
t "v6 연구 자리표시자가 없다"          "$(echo "$V7OUT" | grep -c '연구 한두 줄')" "^0$"
# 🔴 **생성본은 «자리표시자»로만 걸린다** (배선). 뼈대가 자기 게이트의 다른 규칙에
#    걸리면 사람이 못 고치는 실패가 된다 — 실측(2026-10-02)으로 뼈대 안의 «»(꺾쇠)가
#    A30 에 걸렸고, 그래서 자리표시자 문구에서 꺾쇠를 뺐다.
t "🔴 생성본은 A29 자리표시자로만 걸린다 (배선)" "$(python3 - "$V7D" <<'PYW'
import importlib.util, json, sys
s = importlib.util.spec_from_file_location("mc", "scripts/make-caption.py")
mc = importlib.util.module_from_spec(s); s.loader.exec_module(mc)
cc = mc._cc
d = json.load(open(sys.argv[1] + "/storyboard.json", encoding="utf-8"))
cap, _ = mc.build(d, sys.argv[1])
err, _w = cc.check_caption_v7_story(cap, sys.argv[1])
other = [e for e in err if "자리표시자" not in e]
print("자리표시자만" if (err and not other) else "다른것도:" + "|".join(other))
PYW
)" "^자리표시자만$"

[ $FAIL -eq 0 ] && echo "✅ 전부 통과" || { echo "❌ 실패 있음"; exit 1; }
