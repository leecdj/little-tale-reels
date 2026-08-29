#!/usr/bin/env bash
# _locale.py — 언어의 단일 진실은 storyboard.meta.lang 이다 (설계 §5-3)
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
t() { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi; }
py() { python3 -c "
import sys; sys.path.insert(0, 'scripts')
import _locale_loader as _locale
$1" 2>&1; }

echo "▶ _locale.py"
t "meta 가 비면 ko"          "$(py 'print(_locale.resolve({}))')"                  "^ko$"
t "meta 가 None 이어도 ko"    "$(py 'print(_locale.resolve(None))')"                "^ko$"
t "lang 없는 meta 도 ko"      "$(py 'print(_locale.resolve({"format":"F3"}))')"     "^ko$"
t "meta.lang=en 이면 en"      "$(py 'print(_locale.resolve({"lang":"en"}))')"       "^en$"
t "override 가 meta 를 이긴다" "$(py 'print(_locale.resolve({"lang":"ko"}, "en"))')" "^en$"
t "모르는 언어는 거절"        "$(py 'print(_locale.resolve({"lang":"jp"}))')"       "모르는 언어"
t "모르는 override 도 거절"   "$(py 'print(_locale.resolve({}, "fr"))')"            "모르는 언어"
t "ko 모듈이 실린다"          "$(py 'print(_locale.load("ko").NAME)')"              "^ko$"
t "en 모듈이 실린다"          "$(py 'print(_locale.load("en").NAME)')"              "^en$"
t "대본 하나로 둘 다 준다"     "$(py 'l,m=_locale.for_storyboard({"meta":{"lang":"en"}}); print(l, m.NAME)')" "^en en$"
t "meta 없는 대본도 ko"       "$(py 'l,m=_locale.for_storyboard({"cuts":[]}); print(l, m.NAME)')"            "^ko ko$"

# 🔴 이 레포의 대표 사고를 막는 검사다 — 한쪽 표에만 이름이 있으면 검사기가
#    «실패»가 아니라 **헛돈다** (CLAUDE.md §9 ③).
t "두 로케일의 이름 집합이 같다" "$(py '
ko, en = _locale.load("ko"), _locale.load("en")
k = {n for n in dir(ko) if n.isupper()}
e = {n for n in dir(en) if n.isupper()}
print("같음" if k == e else f"다름 ko만={sorted(k-e)} en만={sorted(e-k)}")')" "^같음$"

echo "▶ 로케일 표"
t "ko 폭 상한 27.0"        "$(py 'print(_locale.load("ko").CAP_WIDTH_MAX)')"        "^27\.0$"
t "ko 라틴 가중치 0.55"     "$(py 'print(_locale.load("ko").CAP_W_LATIN)')"          "^0\.55$"
t "ko 속도 1.25"           "$(py 'print(_locale.load("ko").VOICE_SPEED)')"          "^1\.25$"
t "ko 서수 «첫째»"          "$(py 'print(_locale.load("ko").ordinal_word("list", 1))')" "^첫째$"
t "ko 서수 «3위»"           "$(py 'print(_locale.load("ko").ordinal_word("rank", 3))')" "^3위$"
# 🔴 기대값이 «웃습니다» 가 아니라 «습니다» 다 — 브리프의 기대값이 틀렸다.
#    판정은 «받침 ㅂ + 니다» 조각이라(_locale_ko.style_violations 주석) 잡히는 건 「습니다」다.
#    「웃습니다」로 두면 구현 전 AttributeError 역추적에 그 글자가 찍혀 **거짓 통과**한다.
t "ko 합니다체를 잡는다"     "$(py 'print(_locale.load("ko").style_violations("아이가 웃습니다"))')" "^\\['습니다'\\]$"
t "ko 해요체는 통과"        "$(py 'print(_locale.load("ko").style_violations("아이가 웃어요"))')"   "^\[\]$"
# 🔴 en 폭은 아직 «안 잰 값»이다 — 그럴듯한 기본값으로 조용히 통과하면 안 된다
t "en 폭 상한은 아직 None"  "$(py 'print(_locale.load("en").CAP_WIDTH_MAX)')"        "^None$"
t "en 서수 «First»"        "$(py 'print(_locale.load("en").ordinal_word("list", 1))')" "^First$"
t "en 서수 «#3»"           "$(py 'print(_locale.load("en").ordinal_word("rank", 3))')" "^#3$"
t "en 금지 오프너를 잡는다"  "$(py 'print(_locale.load("en").style_violations("As a parent, you know this"))')" "As a parent,"
t "en 훈계형을 잡는다"      "$(py 'print(_locale.load("en").style_violations("You should stay calm"))')"       "You should"
t "en 축약 안 한 형태를 잡는다" "$(py 'print(_locale.load("en").style_violations("It is not a big deal"))')"   "It is"
t "en 정상 문장은 통과"     "$(py 'print(_locale.load("en").style_violations("She is not being difficult."))')" "^\[\]$"

# 🔴 한국어 화면에서 **픽셀로 잰** 값 넷. en 은 전부 «안 잰 값»이라 None 이어야 하고,
#    소비 지점(check-storyboard.measured)이 큰 소리로 죽어야 한다 (절대룰 7).
t "ko 판 글귀 폭 15.0"      "$(py 'print(_locale.load("ko").LABEL_WIDTH_MAX)')"       "^15\.0$"
t "ko 배지 폭은 정수 24"    "$(py 'print(repr(_locale.load("ko").BADGE_WIDTH_MAX))')" "^24$"
t "ko 옛 폭 19.0"          "$(py 'print(_locale.load("ko").CAP_WIDTH_OLD)')"         "^19\.0$"
t "en 판 글귀 폭은 아직 None" "$(py 'print(_locale.load("en").LABEL_WIDTH_MAX)')"      "^None$"
t "en 배지 폭도 아직 None"   "$(py 'print(_locale.load("en").BADGE_WIDTH_MAX)')"      "^None$"
t "en 옛 폭도 아직 None"     "$(py 'print(_locale.load("en").CAP_WIDTH_OLD)')"        "^None$"
# 🔴 어투 «규칙 이름»도 언어가 든다 — 영문 편에 「합니다체」가 찍히면 안 된다
t "ko 어투 문구는 지금 문구 그대로" "$(py '
want = "합니다체 " + chr(39) + "습니다" + chr(39) + " — 해요체 하나 (절대룰 1)"
got = _locale.load("ko").STYLE_RULE_NOTE.format(hit="습니다")
print("같음" if got == want else "다름: " + repr(got))')" "^같음$"
t "en 어투 문구는 EN-VOICE" "$(py 'print(_locale.load("en").STYLE_RULE_NOTE.format(hit="You should"))')" "EN-VOICE"
t "en 어투 문구에 «합니다체» 가 없다" "$(py 'print("있음" if "합니다체" in _locale.load("en").STYLE_RULE_NOTE else "없음")')" "^없음$"

echo "▶ 캡션 로케일"
# 🔴 브리프 초안은 "2 4" 를 기대했지만 틀렸다 — check-comment.py 의 지금 규칙은
#    「고백부에 3~4개」다(2026-08-27 · ADR-0113 · check_caption() 의
#    `if not (3 <= len(emo) <= 4)`). 「최대 2개」는 ADR-0087 로 폐지된 옛 comment.txt
#    규칙의 잔상이다. 실측 표본(tests/fixtures/caption/pass-고백캡션)도 고백부 이모지가
#    정확히 3개라 「2~4」로 두면 이 표본부터 반려된다 — ko 값은 다시 정하지 않고
#    «지금 도는 것»을 그대로 옮긴다는 지시를 따른 결과다.
t "ko 이모지 범위 3~4"     "$(py 'l=_locale.load("ko");print(l.EMOJI_RANGE_MIN, l.EMOJI_RANGE_MAX)')" "^3 4$"
t "en 이모지 범위 2~4"     "$(py 'l=_locale.load("en");print(l.EMOJI_RANGE_MIN, l.EMOJI_RANGE_MAX)')" "^2 4$"
t "ko 해시태그 금지"       "$(py 'print(_locale.load("ko").HASHTAGS_ALLOWED)')" "^False$"
t "en 해시태그도 금지"     "$(py 'print(_locale.load("en").HASHTAGS_ALLOWED)')" "^False$"
t "en 독자 호명이 있다"    "$(py 'print(len(_locale.load("en").READER_ADDRESS) > 0)')" "^True$"
# ko 는 check-comment.py:77 의 ADDRESS 튜플을 그대로 옮긴 값이다 — 글자까지 같아야 한다
t "ko 독자 호명이 ADDRESS 그대로다" "$(py 'print(_locale.load("ko").READER_ADDRESS)')" "^\('여러분', '부모님', '어머님', '아버님', '다들'\)\$"
t "ko B5 구분자가 있다"    "$(py 'print(len(_locale.load("ko").ASK_SPLIT) > 0)')" "^True$"

echo "▶ 파일 계약"
t "source.json 이 표에 있다"        "$(grep -c 'source.json' scripts/check-harness.py)"        "^[1-9]"

[ "$FAIL" -eq 0 ] && echo "✅ _locale" || echo "❌ _locale"
exit "$FAIL"
