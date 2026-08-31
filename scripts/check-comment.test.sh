#!/usr/bin/env bash
# 캡션·첫 댓글 검사기를 검사한다 — 「답을 아는 표본」에 대 본다 (2026-08-27 신설).
#
# 🔴 왜 있나: 이 검사기는 **사용자가 직접 쓴 원고를 세 번 반려했다.** 세 번 다 원인이
#   검사기 쪽이었다 — ①「A인가요, B인가요」를 B5 보기로 못 알아봄(2026-08-26)
#   ②「부모님에게는」·존대 종결을 A3 호명으로 못 알아봄(2026-08-26)
#   ③ ADR-0087 이 고백을 캡션으로 옮겼는데 A2「카드뉴스 훅부는 질문 1줄」이 남아
#     사용자가 Buffer 에 직접 쓴 카드뉴스 캡션을 반려함(2026-08-27 · 이 시험의 계기).
#   셋 다 «규격이 바뀐 걸 검사기만 몰랐다»이고, 셋 다 **다음 편을 쓸 때야** 드러났다.
#   답을 모르는 채로 재는 도구를 고치면 도구가 틀렸는지 원고가 틀렸는지 알 수 없다.
#   그래서 답이 정해진 표본을 박아 두고 검사기가 그 답을 내는지 먼저 본다.
#
# 표본은 `tests/fixtures/caption/` 에 있다 — **본보기가 아니라 시험지다**(그 폴더의 README).
set -uo pipefail
cd "$(dirname "$0")/.."
FIX="tests/fixtures/caption"
PASS=0; FAIL=0
ok(){ echo "  ✓ $1"; PASS=$((PASS+1)); }
ng(){ echo "  ✗ $1"; FAIL=$((FAIL+1)); }

# run <pass|fail> <기대 문구 또는 -> <폴더…>
run(){
  local want="$1" needle="$2"; shift 2
  local d out rc got
  for d in "$@"; do
    [ -d "$d" ] || { ng "표본이 없습니다: $d"; return; }
  done
  out="$(python3 scripts/check-comment.py "$@" 2>&1)"; rc=$?
  got=pass; [ "$rc" -ne 0 ] && got=fail
  local label; label="$(basename "$1")"; [ "$#" -gt 1 ] && label="$label + $(basename "$2")"
  if [ "$got" != "$want" ]; then
    ng "$label — $want 이어야 하는데 $got 로 판정했습니다. 검사기가 틀렸습니다"
    printf '%s\n' "$out" | sed 's/^/      /'
    return
  fi
  # 🔴 «실패했다»만 보면 **엉뚱한 이유로 실패한 것**을 통과로 센다. 규칙을 못 박는다.
  if [ "$needle" != "-" ] && ! printf '%s' "$out" | grep -qF -- "$needle"; then
    ng "$label — $got 은 맞는데 이유가 다릅니다 (기대: «$needle»)"
    printf '%s\n' "$out" | sed 's/^/      /'
    return
  fi
  ok "$label → $got"
}

[ -d "$FIX" ] || { echo "❌ 표본 폴더가 없습니다: $FIX"; exit 1; }

echo "── 합격이어야 하는 것"
# 🔴 이게 이 시험의 이유다 — 사용자가 Buffer 에 직접 쓴 카드뉴스 캡션(ADR-0087 고백 골격).
#    2026-08-27 실측: post 6a8f0c3633bdae0f299c5d25 · ImageAsset 8개 · firstComment 빈칸.
run pass - "$FIX/pass-고백캡션"
# 옛 편은 첫 댓글이 아직 있다. 소급해서 조르지 않는다 (ADR-0087 조항 3).
# 🔴 이 표본은 캡션 질문과 착지 질문이 **글자까지 같다** — ADR-0074 가 시키는 그대로다.
#    한 편의 두 면이 서로를 «중복»으로 신고하면 안 된다.
run pass - "$FIX/pass-옛편-첫댓글있음"

echo "── 불합격이어야 하는 것"
# 첫 댓글도 없고 캡션도 질문 한 줄 = 7층 고백이 통째로 증발했다.
run fail "A2 캡션 훅부가 1덩어리" "$FIX/fail-고백이없다"
run fail "A2 묻는 물음표가 3개"   "$FIX/fail-물음표셋"
run fail "서명 블록이 없다"        "$FIX/fail-서명없음"
# B3 중복 — **폴더를 둘 이상 줘야만 돈다.** 한 편만 주면 절대 안 잡히는 종류다.
run fail "편을 가로지르는 중복"    "$FIX/dup-편ㄱ" "$FIX/dup-편ㄴ"

# 🔴 v3 (2026-08-27 · ADR-0113) — 셋 다 «다른 건 다 맞는데 이것 하나만 틀린» 표본이다.
#    한 표본이 여러 이유로 떨어지면 «무엇을 재는 검사인지»가 흐려진다.
run fail "A8 고백부에 인용부호가 있다"        "$FIX/fail-인용부호"
run fail "A9 한 줄이 문장을 둘 이상 물고 있다" "$FIX/fail-두문장한줄"
run fail "이모지가 고백부에 0개"              "$FIX/fail-이모지부족"

# 🔴 A6 (ADR-0067 D3) — 규칙은 2026-08-25 에 섰는데 **기계가 없어서 이틀 만에 12편에서
#    사라졌다.** 이 표본이 그 자리를 지킨다. 팔로우 한 줄 말고는 전부 규격대로다.
run fail "A6 팔로우 한 줄이 없다"             "$FIX/fail-팔로우없음"

# 🔴 출처 표기는 겹쳐도 된다 — 두 편이 같은 연구를 지면 서지는 **글자까지 같아야** 맞다.
#    옛 판은 인용 줄 하나 때문에 두 편을 중복으로 반려했다(실측: 아직글을못읽어요 ·
#    이미읽고있어요4 — 문장은 전부 달랐다). 겹침은 «표현»의 문제고 서지는 표현이 아니다.
run pass - "$FIX/cite-편ㄱ" "$FIX/cite-편ㄴ"

echo "── 언어 배선 회귀 (T8 리뷰 F1)"
# 🔴 왜 있나: 위의 8단언(_locale.test.sh)은 표에 이름이 «있다»만 본다 — 표가
#   `check-comment.py` 안에서 실제로 **읽히는지**는 증명하지 못한다. 심판이
#   check_caption() 안에서 LC.EMOJI_RANGE_MIN/MAX · LC.READER_ADDRESS 를 옛 한국어
#   하드코딩으로 되돌리는 사보타주로 이걸 실측했다 — `_locale.test.sh`도
#   `check-comment.test.sh`(당시 판)도 전부 초록이었다. 이 자리가 이 계획에서 같은
#   병의 네 번째다(T3 emotion·pillar / T4 img / T7 채널 출처 / 지금).
# 🔴 **축은 두 표의 값이 실제로 다른 것만 고른다.** READER_ADDRESS 는 어휘 자체가
#   완전히 다르고(ko="여러분"류 / en="do you"류), EMOJI_RANGE 는 하한이 다르다
#   (ko=3 / en=2) — 그래서 고백부 이모지 **정확히 2개**가 ko 에서만 떨어진다.
#   같은 값(예: MAX=4)을 축으로 고르면 이 검사는 언제나 통과해 «가만히 도는 게이트»가
#   된다 — 그게 바로 지금 고치는 병이라 일부러 피했다.
lang_run() { # lang_run <lang|-> <want=pass|fail> <폴더> [기대 문구 | !없어야 하는 문구]
  # 🔴 macOS 기본 bash(3.2)는 빈 배열 `"${extra[@]}"` 를 `set -u` 아래서 "unbound
  #    variable" 로 문지른다(4.4+에서 고쳐진 결함) — 배열 대신 분기로 피한다.
  local lc="$1" want="$2" d="$3" needle="${4:-}" out rc got
  if [ "$lc" = "-" ]; then
    out="$(python3 scripts/check-comment.py "$d" 2>&1)"; rc=$?
  else
    out="$(python3 scripts/check-comment.py "$d" --lang "$lc" 2>&1)"; rc=$?
  fi
  got=pass; [ "$rc" -ne 0 ] && got=fail
  local label="$(basename "$d") --lang ${lc}"
  if [ "$got" != "$want" ]; then
    ng "$label — $want 이어야 하는데 $got 로 판정했습니다"
    printf '%s\n' "$out" | sed 's/^/      /'
    return
  fi
  # 🔴 위 `run` 과 같은 이유다 — «판정»만 보면 **엉뚱한 이유로 그렇게 된 것**을 통과로 센다.
  #    `!` 로 시작하면 «그 문구가 나오면 안 된다»다(회귀 축을 그렇게 못 박는다).
  if [ -n "$needle" ]; then
    case "$needle" in
      "!"*)
        if printf '%s' "$out" | grep -qF -- "${needle#!}"; then
          ng "$label — 나오면 안 되는 문구가 나왔습니다 («${needle#!}»)"
          printf '%s\n' "$out" | sed 's/^/      /'
          return
        fi ;;
      *)
        if ! printf '%s' "$out" | grep -qF -- "$needle"; then
          ng "$label — $got 은 맞는데 이유가 다릅니다 (기대: «$needle»)"
          printf '%s\n' "$out" | sed 's/^/      /'
          return
        fi ;;
    esac
  fi
  ok "$label → $got"
}
# 축 1 — EMOJI_RANGE (하한이 갈린다: ko=3 / en=2). 같은 캡션, 이모지 정확히 2개.
lang_run -  fail "$FIX/lang-이모지경계"
lang_run en pass "$FIX/lang-이모지경계"
# 축 2 — READER_ADDRESS (어휘 자체가 다르다). 같은 캡션, en 호명("do you")만 있다.
lang_run -  fail "$FIX/lang-호명경계"
lang_run en pass "$FIX/lang-호명경계"

echo "── 영문 어투 (T9 · docs/EN-VOICE.md)"
# 🔴 왜 있나: 절대룰 1(해요체)은 **한국어에만** 걸린다. 그래서 영문 캡션에는 어투를 보는
#   게이트가 **한 줄도 없었다** — `_locale_en.style_violations` 는 `check-storyboard.py`
#   (자막 `cuts[].vo`)에서만 돌고 `caption.txt`·`comment.txt` 는 아무도 안 봤다.
#   규격이 문서에만 있으면 다음 편이 옛 어투로 돌아간다(이 검사기가 생긴 이유 그대로).
# 🔴 **축이 실제로 갈린다**: 같은 영문 캡션 한 장을 두 번 돌린다. `--lang en` 은 축약 안 한
#   「do not」을 반려하고, ko 에는 그런 규칙이 아예 없어서 그 문구가 **안 나온다**
#   (ko 의 어투는 HAPNIDA 가 보고, 영문 문장에는 안 걸린다). 배선을 빼면 en 쪽이
#   fail→pass 로 뒤집혀 이 단언이 죽는다 — 실측으로 확인했다(T9 리포트).
lang_run en fail "$FIX/lang-어투경계" "어투 위반 'do not'"
lang_run -  fail "$FIX/lang-어투경계" '!어투 위반'
# «깨끗한 영문은 통과한다» — 통째로 반려하는 게이트가 아니라는 쪽 (위 축 2 표본을 겸용한다)
lang_run en pass "$FIX/lang-호명경계" '!어투 위반'

echo "── 서명 블록 (T9 F1 · 확정 두 줄)"
# 🔴 왜 있나: `IDENTITY`·`FOLLOW` 가 `check-comment.py` 의 **모듈 상수**였다. 그래서 영문 편
#   캡션 끝에 **한국어 서명이 그대로 붙어도 검사가 통과했다** — 아무도 안 막는 자리였다.
#   2026-08-31 사용자가 확정한 영문 두 줄(포지셔닝 → 약속)이 정확히 그 칸을 채우려고 나온 것이다.
# 🔴 **축이 실제로 갈린다**: 같은 영문 캡션에 **한국어 서명**을 붙여 두 번 돌린다.
#   ko 는 그 서명이 규격이라 서명 지적이 **안 나오고**(A3 호명으로만 떨어진다),
#   en 은 확정 두 줄이 없다고 반려한다. 표에 이름만 있는 걸론 이 단언이 안 선다 —
#   `LC.IDENTITY` 를 ko 리터럴로 되돌리는 사보타주에서 실제로 죽는 것을 확인했다(T9 리포트).
lang_run en fail "$FIX/lang-서명경계" "서명 블록에 «Turning what's on your kid's mind into stories.»가 없다"
lang_run -  fail "$FIX/lang-서명경계" '!서명 블록에'
# 확정 두 줄을 단 영문 캡션은 통과한다 (반대쪽 — 통째로 반려하는 게이트가 아니다)
lang_run en pass "$FIX/lang-호명경계" '!서명 블록에'

# 🔴 영문 서명에 한국어가 **한 글자도** 없어야 한다. 「en 이 통과한다」만 보면 표 값이
#   한국어여도 초록이다 — 그게 지금 고치는 병이라 글자로 본다(표 값 + 실제 픽스처 꼬리).
sig_ko="$(python3 - <<'PY2'
import re, sys, os
sys.path.insert(0, "scripts")
import _locale_loader as _locale
en = _locale.load("en")
bad = [n for n in ("IDENTITY", "FOLLOW") if re.search(r"[가-힣]", getattr(en, n))]
for d in ("lang-호명경계", "lang-어투경계", "lang-이모지경계"):
    p = os.path.join("tests/fixtures/caption", d, "caption.txt")
    tail = re.split(r"^\s*—\s*$", open(p, encoding="utf-8").read(), maxsplit=1, flags=re.M)
    if len(tail) > 1 and re.search(r"[가-힣]", tail[1]):
        bad.append(d + "/서명")
print("섞임: " + ", ".join(bad) if bad else "없음")
PY2
)"
if [ "$sig_ko" = "없음" ]; then
  ok "영문 서명에 한국어가 한 글자도 없다 (표 값 + 픽스처 꼬리)"
else
  ng "영문 서명에 한국어가 섞였다 — $sig_ko"
fi

# 🔴 문서와 기계가 갈리는 걸 막는다 (CLAUDE.md §9 ③). 금지 패턴의 **값**은 표에만 살고
#   `docs/EN-VOICE.md` 는 «왜»를 진다 — 그런데 표에 패턴을 더하고 문서를 안 고치면
#   사람이 읽는 규격과 기계가 거는 규격이 갈린다. 갈려도 안 터지므로 여기서 본다.
drift="$(python3 - <<'PY'
import sys
sys.path.insert(0, "scripts")
import _locale_loader as _locale
en = _locale.load("en")
doc = open("docs/EN-VOICE.md", encoding="utf-8").read()
missing = [p for p in en._forbidden_openers + en._forbidden_phrases + en._uncontracted
           if p.strip() not in doc]
print("갈림: " + ", ".join(missing) if missing else "같음")
PY
)"
if [ "$drift" = "같음" ]; then
  ok "docs/EN-VOICE.md 가 표의 금지 패턴을 전부 담고 있다"
else
  ng "docs/EN-VOICE.md 와 _locale_en.py 가 갈렸다 — $drift"
fi

echo "── $PASS 통과 · $FAIL 실패"
[ "$FAIL" -eq 0 ]
