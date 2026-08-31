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
lang_run() { # lang_run <lang|-> <want=pass|fail> <폴더>
  # 🔴 macOS 기본 bash(3.2)는 빈 배열 `"${extra[@]}"` 를 `set -u` 아래서 "unbound
  #    variable" 로 문지른다(4.4+에서 고쳐진 결함) — 배열 대신 분기로 피한다.
  local lc="$1" want="$2" d="$3" out rc got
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
  else
    ok "$label → $got"
  fi
}
# 축 1 — EMOJI_RANGE (하한이 갈린다: ko=3 / en=2). 같은 캡션, 이모지 정확히 2개.
lang_run -  fail "$FIX/lang-이모지경계"
lang_run en pass "$FIX/lang-이모지경계"
# 축 2 — READER_ADDRESS (어휘 자체가 다르다). 같은 캡션, en 호명("do you")만 있다.
lang_run -  fail "$FIX/lang-호명경계"
lang_run en pass "$FIX/lang-호명경계"

echo "── $PASS 통과 · $FAIL 실패"
[ "$FAIL" -eq 0 ]
