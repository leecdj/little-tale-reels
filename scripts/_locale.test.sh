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
# 🔴 1.25 → 1.0 (2026-09-13 · ADR-0376 — 속도는 지시가 만들고 atempo 는 미세보정뿐이다).
#    표는 그날 바뀌었는데 이 줄만 안 따라와 **머지된 채로 빨갛게** 있었다.
t "ko 속도 1.0"            "$(py 'print(_locale.load("ko").VOICE_SPEED)')"          "^1\.0$"
t "ko 서수 «첫째»"          "$(py 'print(_locale.load("ko").ordinal_word("list", 1))')" "^첫째$"
t "ko 서수 «3위»"           "$(py 'print(_locale.load("ko").ordinal_word("rank", 3))')" "^3위$"
# 🔴 기대값이 «웃습니다» 가 아니라 «습니다» 다 — 브리프의 기대값이 틀렸다.
#    판정은 «받침 ㅂ + 니다» 조각이라(_locale_ko.style_violations 주석) 잡히는 건 「습니다」다.
#    「웃습니다」로 두면 구현 전 AttributeError 역추적에 그 글자가 찍혀 **거짓 통과**한다.
t "ko 합니다체를 잡는다"     "$(py 'print(_locale.load("ko").style_violations("아이가 웃습니다"))')" "^\\['습니다'\\]$"
t "ko 해요체는 통과"        "$(py 'print(_locale.load("ko").style_violations("아이가 웃어요"))')"   "^\[\]$"
# 🔴 en 폭은 **2026-09-01 실측**이다 (T8b · ADR-0159 · scripts/calibrate-en-width.sh ·
#    Quicksand 400 · **5.6cqw** · 1080px 렌더). 「한 줄 → 두 줄」 전이를 픽셀에서 찾고,
#    거기에 템플릿 `brCap` 천장(13.5 − 부동소수 0.1)을 겹쳐 **작은 쪽**을 쓴 값이다.
#    여기 숫자가 바뀌면 `.cap` 글자 크기·상자 폭·brCap 상한 중 하나가 바뀐 것이다 — 다시 재라.
t "en 폭 상한 13.4 (실측)"  "$(py 'print(_locale.load("en").CAP_WIDTH_MAX)')"        "^13\.4$"
# 🔴 **템플릿이 천장이라는 사실 자체를 잰다.** 이 값이 brCap 상한을 넘으면 계약이
#    통과시킨 자막을 템플릿이 <br> 로 꺾고, 그 두 줄은 렌더 게이트에서야 걸린다
#    (늦고 비싸다). brCap 상한은 템플릿에서 **읽어 온다** — 베끼면 갈린다.
t "en 폭 상한이 템플릿 brCap 천장 아래다" "$(py '
import re
# 🔴 천장이 템플릿에서 **공용 JS** 로 옮겨 갔다 (brand/reel-frame.js). 템플릿에는
#    이제 그 숫자가 없어서 이 정규식이 None 을 집고 AttributeError 로 죽고 있었다.
lim = float(re.search(r"CAP_ONE_LINE_DEFAULT = ([0-9.]+)",
                      open("brand/reel-frame.js", encoding="utf-8").read()).group(1))
print("아래" if _locale.load("en").CAP_WIDTH_MAX < lim else f"넘음(brCap {lim})")')" "^아래$"
t "en 서수 «First»"        "$(py 'print(_locale.load("en").ordinal_word("list", 1))')" "^First$"
t "en 서수 «#3»"           "$(py 'print(_locale.load("en").ordinal_word("rank", 3))')" "^#3$"
t "en 금지 오프너를 잡는다"  "$(py 'print(_locale.load("en").style_violations("As a parent, you know this"))')" "As a parent,"
t "en 훈계형을 잡는다"      "$(py 'print(_locale.load("en").style_violations("You should stay calm"))')"       "You should"
t "en 축약 안 한 형태를 잡는다" "$(py 'print(_locale.load("en").style_violations("It is not a big deal"))')"   "It is"
t "en 정상 문장은 통과"     "$(py 'print(_locale.load("en").style_violations("She is not being difficult."))')" "^\[\]$"

# 🔴 화면에서 **픽셀로 잰** 값 넷. ko 는 Gowun Dodum/Jua 자면, en 은 Quicksand 자면이라
#    값이 다르다 — 같으면 한쪽이 남의 서체로 잰 것이다 (절대룰 7 · T6).
t "ko 판 글귀 폭 15.0"      "$(py 'print(_locale.load("ko").LABEL_WIDTH_MAX)')"       "^15\.0$"
t "ko 배지 폭은 정수 24"    "$(py 'print(repr(_locale.load("ko").BADGE_WIDTH_MAX))')" "^24$"
t "ko 옛 폭 19.0"          "$(py 'print(_locale.load("ko").CAP_WIDTH_OLD)')"         "^19\.0$"
t "en 판 글귀 폭 13.1 (실측)" "$(py 'print(_locale.load("en").LABEL_WIDTH_MAX)')"      "^13\.1$"
t "en 배지 폭 25.8 (실측)"   "$(py 'print(_locale.load("en").BADGE_WIDTH_MAX)')"      "^25\.8$"
# 🔴 셋 다 «소수 한 자리»여야 한다 — 정수나 None 으로 돌아가면 잰 값이 아니다
t "en 픽셀 실측 셋은 소수 한 자리" "$(py '
m = _locale.load("en")
import re
print("맞음" if all(re.fullmatch(r"[0-9]+\.[0-9]", str(getattr(m, n)))
                  for n in ("CAP_WIDTH_MAX", "LABEL_WIDTH_MAX", "BADGE_WIDTH_MAX")) else "틀림")')" "^맞음$"
# 🔴 `CAP_WIDTH_OLD` **만** None 으로 남는다 — «안 쟀다»가 아니라 **«잴 것이 없다»**다.
#    소급 유예는 상한 신설일(2026-08-24) 이전 폴더에만 쓰는데 영문 편은 그 뒤에만 생긴다.
#    닿을 수 없는 가지라 화면도 재고도 없다 — 닿는 날이 오면 큰 소리로 죽는 게 맞다.
t "en 옛 폭은 None 그대로"   "$(py 'print(_locale.load("en").CAP_WIDTH_OLD)')"        "^None$"

# ── 픽셀 게이트 좌표 (T8b · ADR-0159) — `check-render.py` 가 프레임에서 재는 값 ──────
# 🔴 ko 는 **회귀 0** 이 걸린 자리다: `check-render.py` 의 상수를 글자까지 옮긴 값이라
#    하나라도 바뀌면 한국어 편 판정이 달라진다 (그 파일이 시작할 때 스스로 대조한다).
# 🔴 91 → 75 (2026-09-20 · T11 v4 — 사장님 「자막 height 가 너무 큰 것 같아」).
t "ko 자막 상자 높이 75"     "$(py 'print(_locale.load("ko").CAP_H1)')"           "^75$"
t "ko 자막 아랫변 1539"      "$(py 'print(_locale.load("ko").CAP_BOTTOM)')"       "^1539$"
t "ko 연구 자막 아랫변 1611" "$(py 'print(_locale.load("ko").CAP_BOTTOM_RC)')"    "^1611$"
# 🔴 en 은 5.6cqw 렌더에서 픽셀로 잰 값이다 (1줄 86px · 2줄 167px · 아랫변 y1558).
t "en 자막 상자 높이 86 (실측)"  "$(py 'print(_locale.load("en").CAP_H1)')"        "^86$"
t "en 자막 아랫변 1558 (실측)"   "$(py 'print(_locale.load("en").CAP_BOTTOM)')"    "^1558$"
t "en 연구 자막 아랫변 1623 (실측)" "$(py 'print(_locale.load("en").CAP_BOTTOM_RC)')" "^1623$"
# 🔴 **좌표가 언어마다 달라야 의미가 있다** — 같아지면 한쪽이 남의 자면으로 잰 것이다
t "두 언어의 자막 좌표가 다르다" "$(py '
ko, en = _locale.load("ko"), _locale.load("en")
print("다름" if (ko.CAP_H1, ko.CAP_BOTTOM, ko.CAP_BOTTOM_RC)
              != (en.CAP_H1, en.CAP_BOTTOM, en.CAP_BOTTOM_RC) else "같음")')" "^다름$"
# 🔴 `CAP_H_MAX`(145)는 **공유**다 — 두 줄 자막은 두 언어 다 막아야 한다.
#    영문 2줄이 167px 라 계속 걸린다. 자면을 더 줄이면 이 단언이 먼저 터진다.
t "en 두 줄이 CAP_H_MAX 를 넘는다" "$(py '
import re
src = open("scripts/check-render.py", encoding="utf-8").read()
hmax = int(re.search(r"^CAP_H_MAX\s*=\s*(\d+)", src, re.M).group(1))
h2 = 167          # 🔴 5.6cqw 실측 (2줄 상자 높이) — 자면을 바꾸면 다시 재라
print("막힌다" if h2 > hmax else f"안 막힌다(2줄 {h2} ≤ {hmax})")')" "^막힌다$"

# ── 연구(선생님) 자막 규격 — 🔴 언어별이다 (2026-09-02 · ADR-0160) ────────────────
# ko 는 `check-render.py` 상수를 그대로 옮긴 값이고(회귀 0), en 은 5.6cqw 렌더에서
# 픽셀로 잰 값이다: 1줄 잉크 54~68px · 아랫변 y1617~1629 · 2줄 120~148px.
t "ko 연구 1줄 높이 75"      "$(py 'print(_locale.load("ko").CAP_H1_RC)')"       "^75$"
t "ko 연구 두 줄 가드 140"   "$(py 'print(_locale.load("ko").CAP_H_MAX_RC)')"    "^140$"
t "en 연구 1줄 높이 61 (실측)"  "$(py 'print(_locale.load("en").CAP_H1_RC)')"    "^61$"
t "en 연구 두 줄 가드 94 (실측)" "$(py 'print(_locale.load("en").CAP_H_MAX_RC)')" "^94$"
# 🔴 **여기가 이 상수의 존재 이유다** — 가드는 «두 줄»에서 걸려야 한다.
#    1줄 최대와 2줄 최소 사이에 있지 않으면, 멀쩡한 한 줄을 반려하거나(아래)
#    두 줄을 그냥 통과시킨다(위). 공유 N 은 en 에서 후자였다 — 두 줄 135px 이 샜다.
t "en 가드가 1줄 최대와 2줄 최소 사이다" "$(py '
en = _locale.load("en")
h1_max, h2_min = 68, 120      # 🔴 5.6cqw 실측 — 자면을 바꾸면 calibrate-en-rc.sh 로 다시 재라
print("사이" if h1_max < en.CAP_H_MAX_RC < h2_min else f"밖(가드 {en.CAP_H_MAX_RC})")')" "^사이$"
t "ko 가드가 1줄 최대와 2줄 최소 사이다" "$(py '
ko = _locale.load("ko")
h1_max, h2_min = 75, 185      # 🔴 7.4cqw 실측 (check-render.py 머리 주석)
print("사이" if h1_max < ko.CAP_H_MAX_RC < h2_min else f"밖(가드 {ko.CAP_H_MAX_RC})")')" "^사이$"
# 🔴 공유로 되돌아가면(두 값이 같아지면) 한쪽이 남의 자면으로 잰 것이다
t "연구 자막 규격이 언어마다 다르다" "$(py '
ko, en = _locale.load("ko"), _locale.load("en")
print("다름" if (ko.CAP_H1_RC, ko.CAP_H_MAX_RC, ko.CAP_BOTTOM_RC)
              != (en.CAP_H1_RC, en.CAP_H_MAX_RC, en.CAP_BOTTOM_RC) else "같음")')" "^다름$"
# 🔴 **CSS 와 표는 계약 관계다** — 영문 연구 자막이 5.6cqw 가 아니면 위 값들이 무효다
t "영문 연구 자막 자면이 5.6cqw 다" "$(py '
import re
css = re.sub(r"/\*.*?\*/", "", open("brand/reel-frame-en.css", encoding="utf-8").read(), flags=re.S)
m = re.search(r"html\[lang=.en.\][^{}]*\.frame\.rc\s+\.cap\s*\{[^}]*font-size:\s*([0-9.]+)cqw", css)
print(m.group(1) if m else "규칙 없음")')" "^5\.6$"
t "영문 두 자막 자면이 같다" "$(py '
import re
css = re.sub(r"/\*.*?\*/", "", open("brand/reel-frame-en.css", encoding="utf-8").read(), flags=re.S)
fs = re.findall(r"html\[lang=.en.\][^{}]*\.cap\s*\{[^}]*font-size:\s*([0-9.]+)cqw", css)
print("같음" if len(fs) == 2 and fs[0] == fs[1] else f"다름({fs})")')" "^같음$"
# 🔴 **가중치는 두 표가 같아야 한다.** Quicksand 실측은 0.3289/0.6048 이지만 넣지 않았다 —
#    갈리는 순간 `check-storyboard._shared_weights_or_die()` 가 터지고, `cap_width()` 를
#    언어 없이 부르는 **한국어 전용 호출부 일곱**이 죽는다(한국어 회귀 0 위반).
#    이 줄이 그 결합을 기계로 잡아 둔다 — 일곱에 언어를 물린 뒤에야 여기를 고쳐라.
t "en·ko 가중치가 아직 같다" "$(py '
ko, en = _locale.load("ko"), _locale.load("en")
print("같음" if (ko.CAP_W_SPACE, ko.CAP_W_LATIN) == (en.CAP_W_SPACE, en.CAP_W_LATIN) else "갈림")')" "^같음$"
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

# ── 서명 블록 (T9 F1) — 상수였던 것이 표로 왔다 ──────────────────────────────────
# 🔴 ko 는 `check-comment.py` 의 모듈 상수를 **글자까지** 옮긴 값이다(회귀 0). 여기가
#    한 글자라도 달라지면 한국어 편 판정 문구가 달라진다.
t "ko 정체성 표지가 상수 그대로" "$(py 'print(_locale.load("ko").IDENTITY)')" "^리틀테일$"
# 🔴 **표가 «한 줄»이 아니라 «이력»을 든다** (2026-09-02 병합 — 언어축 × 날짜축).
#    이 단언은 옛 판에서 「내일 밤 …」 한 줄을 얼렸는데, 사용자가 2026-09-02 에 문구를
#    「다음 편 …」으로 바꾸면서 옛 편은 옛 문구를 기다리게 됐다. 얼릴 것은 «지금 한 줄»이
#    아니라 **두 시대 전부**다 — 최신값만 보면 소급 면제가 통째로 사라져도 초록이다.
t "ko 팔로우 지금 값"      "$(py 'print(_locale.load("ko").FOLLOW)')" "^다음 편이 궁금하면 팔로우해 두세요\.$"
# 🔴 괄호를 그대로 찍으면 `grep -E` 가 그걸 «그룹»으로 읽어 리터럴로 안 잰다 — 평문으로 편다.
t "ko 팔로우 이력이 두 시대" "$(py 'print(" / ".join(d + " " + s for d, s in _locale.load("ko").FOLLOW_HISTORY))')" \
  "^2026-09-01 다음 편이 궁금하면 팔로우해 두세요\. / 2026-01-01 내일 밤 편이 궁금하면 팔로우해 두세요\.\$"
t "ko 지금 값 = 이력 맨 위"  "$(py 'ko=_locale.load("ko"); print(ko.FOLLOW == ko.FOLLOW_HISTORY[0][1])')" "^True$"
# 🔴 en 은 2026-08-31 사용자 확정 두 줄이다 — 포지셔닝 → 약속.
t "en 정체성이 확정 1줄" "$(py 'print(_locale.load("en").IDENTITY)')" "^Turning what's on your kid's mind into stories\.$"
t "en 약속이 확정 2줄"   "$(py 'print(_locale.load("en").FOLLOW)')"   "^For parents raising little minds\.$"
# 🔴 en 은 나간 편이 없어 시대가 하나다 — 이력이 «있는지»는 본다(없으면 follow_for 가 터진다).
t "en 이력이 한 줄"      "$(py 'print(len(_locale.load("en").FOLLOW_HISTORY))')" "^1$"
t "en 지금 값 = 이력 맨 위" "$(py 'en=_locale.load("en"); print(en.FOLLOW == en.FOLLOW_HISTORY[0][1])')" "^True$"
# 🔴 «영문인가»를 글자로 본다 — 표 값이 한국어면 영문 캡션에 한국어 서명이 붙는다(고치는 병 그 자체)
t "en 서명에 한글이 없다" "$(py '
import re
m = _locale.load("en")
print("있음" if re.search(r"[가-힣]", m.IDENTITY + m.FOLLOW) else "없음")')" "^없음$"
# 🔴 판정 «문구»도 언어가 든다 — 영문 편에 「팔로우 한 줄」이 찍히면 안 된다(STYLE_RULE_NOTE 와 같은 조항)
t "ko 서명 문구는 지금 문구 그대로" "$(py '
ko = _locale.load("ko")
want = "서명 블록에 «리틀테일»가 없다 — 구분선 아래는 편마다 안 바뀌는 고정 꼬리다"
print("같음" if ko.IDENTITY_NOTE.format(sig=ko.IDENTITY) == want else "다름: " + repr(ko.IDENTITY_NOTE))')" "^같음$"
t "ko A6 문구는 지금 문구 그대로" "$(py '
ko = _locale.load("ko")
want = ("A6 팔로우 한 줄이 없다 — 정체성 2줄 바로 뒤에 «다음 편이 궁금하면 팔로우해 두세요.» "
        "(ADR-0067 D3). 엔드카드의 팔로우 버튼은 완주자만 보는데 캡션은 "
        "훅에서 이탈한 사람도 읽는다. 전 편 **같은 문구**다")
print("같음" if ko.FOLLOW_NOTE.format(follow=ko.FOLLOW) == want else "다름: " + repr(ko.FOLLOW_NOTE))')" "^같음$"
t "en A6 문구에 «팔로우 한 줄» 이 없다" "$(py 'print("있음" if "팔로우 한 줄" in _locale.load("en").FOLLOW_NOTE else "없음")')" "^없음$"

# ── A10 «하는 일» 한 줄 (2026-09-02 · ADR-0206) ──────────────────────────────────
# 🔴 ko 는 이력에 갈래가 없다 — 사용자가 게시분까지 전부 고치기로 했다(USER-TASKS U19).
#    그래도 **표의 꼴은 FOLLOW_HISTORY 와 같다**: 다음에 문구가 바뀌면 줄을 쌓는다.
# 🔴 시대가 **둘**이 됐다 (2026-09-04 문구 교체). 위 주석의 「갈래가 없다」는 «게시분까지
#    전부 고친다»는 뜻이지 «이력이 한 줄»이라는 뜻이 아니었는데, 이 줄이 그렇게 읽고 있었다.
t "ko 하는 일 지금 값" "$(py 'print(_locale.load("ko").WHAT_WE_DO)')" \
  "^AI 시대에 아이에게 무엇이 필요한지, 근거를 찾아 정리해요\.$"
t "ko 하는 일 이력이 두 시대" "$(py 'print(len(_locale.load("ko").WHAT_WE_DO_HISTORY))')" "^2$"
t "ko 하는 일 지금 값 = 이력 맨 위" "$(py 'ko=_locale.load("ko"); print(ko.WHAT_WE_DO == ko.WHAT_WE_DO_HISTORY[0][1])')" "^True$"
# 🔴 **en 은 이 자리가 «없다»** — 빈 이력이 그 뜻이다(`_locale_en` 주석). 「아직 안 정했다」와
#    구분되는 자리라 시험이 못 박는다: 값이 실수로 채워지면 영문 캡션이 같은 말을 두 번 한다
#    (en `IDENTITY` 가 이미 이 문장의 영어판이다 — EN-VOICE E8).
t "en 하는 일 이력이 비었다" "$(py 'print(len(_locale.load("en").WHAT_WE_DO_HISTORY))')" "^0$"
# 🔴 빈 표를 받은 `what_we_do_for()` 는 빈 문자열을 돌려주고 A10 은 판정을 건너뛴다.
#    이 단언이 없으면 en 표가 비었다는 사실만 얼고 «그래서 게이트가 어떻게 되는가»는 안 잰다.
t "en 편은 A10 판정을 건너뛴다" "$(py '
import importlib.util, os
sp = importlib.util.spec_from_file_location("_cc", "scripts/check-comment.py")
cc = importlib.util.module_from_spec(sp); sp.loader.exec_module(cc)
en, ko = _locale.load("en"), _locale.load("ko")
print(repr(cc.what_we_do_for("2026-09-02-편", en)) + " / " + str(bool(cc.what_we_do_for("2026-09-02-편", ko))))')" \
  "^'' / True$"

# 🔴 **언어축 × 날짜축이 실제로 곱해지는가** (2026-09-02 병합). 위 단언들은 표에 값이
#    «있다»만 본다 — `check-comment.follow_for()` 가 언어로 표를 고르고 날짜로 줄을
#    고르는지는 증명하지 못한다. 네 칸(ko/en × 옛/새)을 전부 본다: 한 축이라도 죽으면
#    (예: LC 를 무시하고 ko 표만 보면 · 날짜를 무시하고 최신값만 주면) 여기서 갈린다.
t "follow_for 가 언어×날짜 네 칸을 가른다" "$(py '
import importlib.util, os
s = importlib.util.spec_from_file_location("cc", os.path.join("scripts", "check-comment.py"))
cc = importlib.util.module_from_spec(s); s.loader.exec_module(cc)
ko, en = _locale.load("ko"), _locale.load("en")
print("|".join([
    cc.follow_for("2026-09-05-x", ko),   # ko 새 시대
    cc.follow_for("2026-08-20-x", ko),   # ko 옛 시대 (소급 면제)
    cc.follow_for("2026-09-05-x", en),   # en (시대 하나)
    cc.follow_for("2026-08-20-x", en),
    cc.follow_for("2026-08-20-x"),       # LC 없으면 ko — 기본 언어
]))')" \
  "^다음 편이 궁금하면 팔로우해 두세요\.\|내일 밤 편이 궁금하면 팔로우해 두세요\.\|For parents raising little minds\.\|For parents raising little minds\.\|내일 밤 편이 궁금하면 팔로우해 두세요\.\$"

echo "▶ 파일 계약"
# 🔴 이 줄은 **걷는다** — `source.json` 은 영문 트랙의 계약이고, 그 트랙은 2026-09-07 에
#    보관됐다(ADR-0348 · CLAUDE.md 지식 배선). 계약 표에서 같이 내려간 것이 맞다.
#    「되살리면 하네스 계약 셋(source.json · brief.skeleton.json · brief.en.md)도 되살린다」가
#    커널에 적혀 있으므로, 되살리는 날 이 줄도 같이 돌아온다.
t "영문 계약은 트랙과 함께 보관됐다" "$(grep -c 'source.json' scripts/check-harness.py)"        "^0$"

[ "$FAIL" -eq 0 ] && echo "✅ _locale" || echo "❌ _locale"
exit "$FAIL"
