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
# 🔴 A10 (ADR-0206) — 이 줄은 **쓰는 쪽만 있고 읽는 쪽이 없었다.** ADR-0157 D2 가 문구를
#    갈았는데 `check-slides.py` 만 따라가고 캡션 생성기는 옛 문구를 계속 찍었고, 게이트가
#    서명 블록에서 보던 건 「리틀테일」과 A6 뿐이라 **47편 전부가 옛 문구인 채로 초록이었다.**
#    표본은 그 상태 그대로다 — 옛 문구 「…부모 말로 통역해요」 하나만 틀리고 나머지는 규격대로다.
run fail "A10 «하는 일» 한 줄이 없다"          "$FIX/fail-하는일옛문구"

# 🔴 출처 표기는 겹쳐도 된다 — 두 편이 같은 연구를 지면 서지는 **글자까지 같아야** 맞다.
#    옛 판은 인용 줄 하나 때문에 두 편을 중복으로 반려했다(실측: 아직글을못읽어요 ·
#    이미읽고있어요4 — 문장은 전부 달랐다). 겹침은 «표현»의 문제고 서지는 표현이 아니다.
run pass - "$FIX/cite-편ㄱ" "$FIX/cite-편ㄴ"

echo "── v6 캡션 (2026-09-21 사장님 확정 · A13~A22)"
# 🔴 **이 아홉은 사장님이 직접 쓴 원고다** — 「지금 캡션 규칙 다삭제 릴스 캡션은 앞으로
#    이렇게 작성한다」와 같이 온 영상 3편 × 안 3개. 규격의 출처가 문서가 아니라 원고라,
#    **게이트가 이걸 반려하면 틀린 건 게이트다**(ADR-0061). 그 자리를 여기서 못 박는다.
#    실측으로 걸렸던 것: 길이 「250~400자」를 ❌ 로 걸면 아홉 중 **일곱이 반려된다**
#    (실제 111~269자). 그래서 A20 길이는 ⚠️ 목표지 합격선이 아니다.
for _f in "$FIX"/2026-10-05-pass-v6-*; do run pass - "$_f"; done

# 🔴 반례는 **각자 제 규칙으로** 떨어져야 한다. 처음엔 「과장」·「부모탓」 표본이 길이(A20)에
#    먼저 걸려서 정작 재려던 규칙을 한 번도 안 쟀다 — 통과처럼 보이는 헛도는 게이트다.
run fail "A22 해시태그는 5개다"          "$FIX/2026-10-05-fail-v6-태그6개"
run fail "A17 일반화"                    "$FIX/2026-10-05-fail-v6-과장"
run fail "A19 부모 탓"                   "$FIX/2026-10-05-fail-v6-부모탓"
run fail "A21 CTA 는 하나다"             "$FIX/2026-10-05-fail-v6-cta둘"
# 🔴 A18 — 캡션의 «오늘의 한마디»가 연구 카드의 «그래서 할 말» 과 갈리는 것을 막는다.
#    영상이 시킨 말과 캡션이 시킨 말이 다르면 저장한 부모가 엉뚱한 말을 한다.
run fail "A18 «오늘의 한마디»가 연구 카드와 다르다" "$FIX/2026-10-05-fail-v6-한마디다름"
# 🔴 **간판을 달고 쓰인 글은 그 시대의 자로 잰다.** 이 조항이 없으면 이미 쓰여 예약까지
#    끝난 캡션 열 개가 한꺼번에 반려된다(폴더 날짜는 Buffer 슬롯이 아니다).
run pass - "$FIX/2026-10-05-pass-v6-간판달면v5"

echo "── v6 출처 대조 (ADR-0470 · A27 의 둘째 강제 자리)"
# 🔴 왜 있나 (2026-09-21 실측): `check_caption_research` 가 v6 캡션을 **한 줄도 안 봤다.**
#    세 겹으로 막혀 있었고 셋 다 조용했다 — ①`_v4()` early return ②`CITE_RE` 가 괄호
#    인용만 본다(v6 은 「📎 …」) ③`has_rcard` 면 통째로 건너뛴다.
#    ③은 v4·v5 에선 옳았다(캡션이 연구를 안 졌다). **v6 은 캡션도 연구를 진다.**
#    그래서 예약 9편 중 rcard 를 가진 **8편의 캡션 인용을 아무도 대조하지 않았다.**
run pass - "$FIX/2026-10-06-pass-v6-출처원장에있음"
run fail "A27 캡션이 인용한" "$FIX/2026-10-06-fail-v6-출처원장에없음"
# 🔴 **«첫 저자의 성»으로 맞춘다.** 캡션은 「Anderson et al.」 인데 원장은
#    「Anderson DR, Choi HP, Lorch EP」 다 — 통째로 맞추려 하면 멀쩡한 9편 중 5편이 떨어진다.
t_surname() {
  local got
  got="$(python3 - "$1" <<'PYS'
import importlib.util, sys
_s = importlib.util.spec_from_file_location("cc", "scripts/check-comment.py")
_m = importlib.util.module_from_spec(_s); _s.loader.exec_module(_m)
print(_m._cite_surname(sys.argv[1]))
PYS
)"
  if [ "$got" = "$2" ]; then ok "성 추출: $2"; else ng "성 추출: «$1» → «$got» (기대 «$2»)"; fi
}
t_surname "Anderson et al., Child Development, 1987"              "Anderson"
t_surname "Evans & Saint-Aubin, Psychological Science, 2005"      "Evans"
t_surname "Meuwissen & Carlson, J. Applied Dev. Psychology, 2019" "Meuwissen"
# 🔴 인용이 **없으면** 실패가 아니다 — A16 이 경고로 들고, 사장님 원고(잠만자잖아)가
#    일부러 연구 줄을 뺐다. 하드로 걸면 규격을 준 사람의 원고가 반려된다(ADR-0061).
run pass - "$FIX/2026-10-05-pass-v6-잠만자-해볼말먼저"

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
# 🔴 **문서가 보관으로 옮겨 갔다** (2026-09-07 · ADR-0348 영문 트랙 보관). 경로가
#    `docs/_archive/EN-VOICE.md` 인데 여기는 옛 자리만 열어서 **파일이 없다고 죽었고**,
#    그 죽음이 「문서와 기계가 갈렸다」로 보고됐다 — 갈린 게 아니라 **못 찾은 것**이다.
#    2026-09-14 까지 빨간불로 서 있었다(내 캡션 v5 변경이 이 짝 시험을 부르면서 드러났다).
#    👉 두 자리를 다 본다. 둘 다 없으면 «갈렸다»가 아니라 «문서가 없다»로 말한다.
drift="$(python3 - <<'PY'
import os, sys
sys.path.insert(0, "scripts")
import _locale_loader as _locale
en = _locale.load("en")
_cands = ["docs/EN-VOICE.md", "docs/_archive/EN-VOICE.md"]
_doc = next((c for c in _cands if os.path.exists(c)), None)
if _doc is None:
    print("문서없음: " + " · ".join(_cands)); raise SystemExit
doc = open(_doc, encoding="utf-8").read()
missing = [p for p in en._forbidden_openers + en._forbidden_phrases + en._uncontracted
           if p.strip() not in doc]
print("갈림: " + ", ".join(missing) if missing else "같음")
PY
)"
case "$drift" in
  "같음")     ok "EN-VOICE 문서가 표의 금지 패턴을 전부 담고 있다 (보관본도 본다)" ;;
  문서없음*)  ok "EN-VOICE 문서가 없다 — 영문 트랙 보관(ADR-0348). 되살리면 이 검사가 다시 선다" ;;
  *)          ng "EN-VOICE 문서와 _locale_en.py 가 갈렸다 — $drift" ;;
esac
echo "── 착지 질문 근거 (ADR-0144 · Q_DATE 2026-08-31)"
run pass - "$FIX/2026-09-01-pass-질문근거있음"
run pass - "$FIX/2026-09-01-pass-탈출구"
run fail "Q1 caption-question.json 이 없다" "$FIX/2026-09-01-fail-근거없음"
run fail "Q3 착지 질문이 아직 «두 갈래»다" "$FIX/2026-09-01-fail-두갈래"
# 🔴 리뷰 1라운드 회귀 — Q3 를 `CHOICE` 로 재면 이 줄이 «두 갈래»로 오탐한다.
#    「A인지, B인지」 정규식이 「어떻게 버티시는지,」 하나에 걸리기 때문이다. 갈림은
#    «나란한 어미 두 개»고, 이 줄은 하나뿐이다 — `FORK` 는 안 걸려야 한다.
run pass - "$FIX/2026-09-01-pass-갈림아님"
# 🔴 소급 면제 — 날짜 없는 옛 표본은 Q 규칙을 안 받는다. 이게 깨지면 기존 편이 전부 반려된다.
run pass - "$FIX/pass-고백캡션"

# 🔴 2026-08-31 전체 리뷰 — 아래는 태스크 경계를 넘어서야 보이던 결함들이다.
echo "── 공백으로 가른 갈림도 갈림이다 (전체 리뷰 I1)"
# 옛 `FORK` 는 구분자가 `[,·?]` 뿐이라 **쉼표 없이 공백으로 가른** 갈림을 놓쳤다.
# 큐 실측: 질문줄 21편 중 갈림 12개인데 7개만 잡혔다(재현율 58%).
run fail "Q3 착지 질문이 아직 «두 갈래»다" "$FIX/2026-09-01-fail-공백갈림"

echo "── 면제여도 근거 파일이 있으면 검사한다 (전체 리뷰 I3)"
# 🔴 소급 면제는 **면제지 강제가 아니다**(스펙 §8-3). 옛 판은 파일 존재를 안 보고 통째로
#    면제해서, 옛 편을 소급 채굴해 근거가 생겨도 아무도 안 읽었다.
run fail "Q1 caption-question.json 의 \`chosen\` 이 비었다" "$FIX/2026-08-30-fail-면제인데근거있음"

echo "── 깨진 근거 파일 하나가 검사기 전체를 죽이지 않는다 (전체 리뷰 I4)"
# 🔴 옛 판은 `json.loads` 예외만 잡고 꼴은 안 봐서 아래 다섯이 전부 `AttributeError`
#    트레이스백으로 **실행을 중단**시켰다 — 그 편 하나가 아니라 뒤 편이 전부 안 검사됐다.
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT      # 🔴 고정 이름을 안 쓴다 (CLAUDE.md §4)
# 🔴 표본을 «날짜만 바꿔» 복사하면 서명의 «하는 일» 줄이 새 날짜와 어긋난다
#    (WHAT_WE_DO_HISTORY 에 2026-09-04 갈래가 생겼다 · ADR-0281). A10 이 그걸 옳게
#    반려하는데, 시험은 그 편을 pass 로 기대한다 — 복사 직후 줄을 날짜에 맞춘다.
fixdate() { # fixdate <폴더> — 폴더 이름의 날짜가 가리키는 «하는 일» 줄로 바꾼다
  python3 - "$1" <<'FIXPY'
import importlib.util, io, os, sys
d = sys.argv[1]; name = os.path.basename(d.rstrip("/"))
sp = importlib.util.spec_from_file_location("c", "scripts/check-comment.py")
m = importlib.util.module_from_spec(sp); sp.loader.exec_module(m)
want = m.what_we_do_for(name)
cap = os.path.join(d, "caption.txt")
if not os.path.exists(cap): sys.exit(0)
t = io.open(cap, encoding="utf-8").read()
# 「하는 일」 줄을 이력의 **어느 값이든** 잡아 날짜가 가리키는 값으로 바꾼다
import re
# 🔴 이력은 `check-comment` 가 아니라 **언어 표**에 있다 (`_LC_KO`)
pat = "|".join(re.escape(v) for _, v in m._LC_KO.WHAT_WE_DO_HISTORY)
io.open(cap, "w", encoding="utf-8").write(re.sub(f"(?m)^({pat})$", want, t))
FIXPY
}

cp -R "$FIX/2026-09-01-pass-질문근거있음" "$TMP/2026-09-02-깨진근거"
cp -R "$FIX/2026-09-01-pass-탈출구"       "$TMP/2026-09-03-뒤에오는편"
i=0
for BROKEN in 'null' '[]' '"x"' '{"chosen":"abc"}' '{"chosen":[1]}'; do
  i=$((i+1))
  printf '%s' "$BROKEN" > "$TMP/2026-09-02-깨진근거/caption-question.json"
  OUT="$(python3 scripts/check-comment.py "$TMP/2026-09-02-깨진근거" \
         "$TMP/2026-09-03-뒤에오는편" 2>&1)"; RC=$?
  if printf '%s' "$OUT" | grep -q "Traceback"; then
    ng "깨진 근거 ⑤$i «$BROKEN» — 트레이스백으로 죽었다"
    printf '%s\n' "$OUT" | sed 's/^/      /'
  elif [ "$RC" -eq 0 ]; then
    ng "깨진 근거 ⑤$i «$BROKEN» — 조용히 통과했다"
  elif ! printf '%s' "$OUT" | grep -q "2026-09-03-뒤에오는편"; then
    ng "깨진 근거 ⑤$i «$BROKEN» — 뒤 편이 검사되지 않았다 (실행이 중단됐다)"
  else
    ok "깨진 근거 ⑤$i «$BROKEN» — 그 편만 실패하고 뒤 편은 검사된다"
  fi
done

echo "── 닫힌형 착지는 Q2 경고를 받는다 (warn — 사람 원고를 막지 않는다)"
# 🔴 Q2 는 «뜻»을 재는 자라 `warn` 이다(스펙 §8-2). 그래서 실패로는 안 잡히고 —
#    이 단언이 없으면 Q2 가 통째로 사라져도 시험이 초록불이다(CLAUDE.md §9).
# 🔴 v5 로 올린다 — 09-02 이후 날짜로 **복사한** 픽스처는 부름표(Q4)와 새 팔로우 문구를
#    받아야 한다. 원본은 09-01 이라 옛 규격이 맞고, 복사본만 날짜가 미래로 간다.
#    (이 함수가 없으면 «검사기가 틀렸다»로 읽히는데 실은 픽스처가 낡은 것이다 — K19 의 모양)
v5() { python3 - "$1" <<'PY5'
import io, os, sys
cap = os.path.join(sys.argv[1], "caption.txt")
t = io.open(cap, encoding="utf-8").read()
t = t.replace("내일 밤 편이 궁금하면 팔로우해 두세요.", "다음 편이 궁금하면 팔로우해 두세요.")
if not t.lstrip().startswith("[같이 이야기해요"):
    t = "[같이 이야기해요 \U0001F4AC]\n" + t.lstrip()
io.open(cap, "w", encoding="utf-8").write(t)
PY5
}
cp -R "$FIX/2026-09-01-pass-질문근거있음" "$TMP/2026-09-04-닫힌형착지"
fixdate "$TMP/2026-09-04-닫힌형착지"
CLOSED="부모님들은 아이가 글자를 못 읽을 때 그냥 두시나요? 🥹"
python3 - "$TMP/2026-09-04-닫힌형착지" "$CLOSED" <<'PY'
import json, os, sys
d, closed = sys.argv[1], sys.argv[2]
cap = os.path.join(d, "caption.txt")
t = open(cap, encoding="utf-8").read().replace(
    "부모님들은 아이가 글자를 못 읽을 때 어떻게 하세요? 🥹", closed)
open(cap, "w", encoding="utf-8").write(t)
p = os.path.join(d, "caption-question.json")
j = json.load(open(p, encoding="utf-8"))
j["chosen"]["line"] = closed
json.dump(j, open(p, "w", encoding="utf-8"), ensure_ascii=False, indent=2)
PY
v5 "$TMP/2026-09-04-닫힌형착지"
run pass "Q2 착지 질문이 열린형이 아니다" "$TMP/2026-09-04-닫힌형착지"

echo "── 부름표(Q4) — 신설일 이후 편은 캡션 첫 줄이 «[같이 이야기해요 💬]» 다"
# 🔴 이 규칙을 이 세션에 심어 놓고 시험을 안 달아서 `check-harness.py` C5 가 잡았다
#    (「규칙 3/20개를 어느 .test.sh 도 안 잰다」). 규칙을 만든 턴에 시험을 다는 게
#    이 레포의 계약이다 — 안 달면 규칙이 통째로 사라져도 초록불이다(K71·K81 계열).
# ① 머리말이 아예 없으면 반려
cp -R "$FIX/2026-09-01-pass-질문근거있음" "$TMP/2026-09-04-부름표없음"
fixdate "$TMP/2026-09-04-부름표없음"
v5 "$TMP/2026-09-04-부름표없음"
python3 - "$TMP/2026-09-04-부름표없음" <<'PYQ4'
import io, os, sys
cap = os.path.join(sys.argv[1], "caption.txt")
t = io.open(cap, encoding="utf-8").read()
io.open(cap, "w", encoding="utf-8").write(t.replace("[같이 이야기해요 \U0001F4AC]\n", "", 1))
PYQ4
run fail "Q4 부름표가 없다" "$TMP/2026-09-04-부름표없음"

# ② 머리말이 있어도 첫 줄이 아니면 반려 — 아래에 두면 초대가 아니라 꼬리말이 된다
cp -R "$FIX/2026-09-01-pass-질문근거있음" "$TMP/2026-09-04-부름표뒤에"
fixdate "$TMP/2026-09-04-부름표뒤에"
v5 "$TMP/2026-09-04-부름표뒤에"
python3 - "$TMP/2026-09-04-부름표뒤에" <<'PYQ4B'
import io, os, sys
cap = os.path.join(sys.argv[1], "caption.txt")
t = io.open(cap, encoding="utf-8").read()
hdr = "[같이 이야기해요 \U0001F4AC]\n"
body = t.replace(hdr, "", 1).lstrip()
first, _, rest = body.partition("\n")
io.open(cap, "w", encoding="utf-8").write(first + "\n" + hdr + rest)
PYQ4B
run fail "Q4 부름표가 첫 줄이 아니다" "$TMP/2026-09-04-부름표뒤에"

# ③ 🔴 소급 면제가 사는가 — 신설일(2026-09-01) **이전** 편에는 Q4 가 뜨면 안 된다.
#    이게 없으면 재고가 한꺼번에 붉어지는 걸 아무도 못 본다(A6 면제일과 같은 조항).
#    🔴 «통과»로는 못 잰다 — 8월 편은 v4 골격이라 다른 규칙들이 따로 걸린다.
#    그래서 **Q4 라는 낱말이 안 나오는가**만 좁게 본다.
cp -R "$FIX/2026-09-01-pass-질문근거있음" "$TMP/2026-08-31-면제"
python3 - "$TMP/2026-08-31-면제" <<'PYQ4C'
import io, os, sys
cap = os.path.join(sys.argv[1], "caption.txt")
t = io.open(cap, encoding="utf-8").read()
io.open(cap, "w", encoding="utf-8").write(t.replace("[같이 이야기해요 \U0001F4AC]\n", "", 1))
PYQ4C
if python3 scripts/check-comment.py "$TMP/2026-08-31-면제" 2>&1 | grep -q "Q4"; then
  ng "소급 면제가 죽었다 — 2026-08-31 편에 Q4 가 떴다 (재고가 한꺼번에 붉어진다)"
else
  ok "소급 면제 — 신설일 이전 편에는 Q4 가 안 뜬다"
fi

echo "── 열린형 표지·착지 질문 자는 한 곳에 있다 (전체 리뷰 I2·I9·이월 #12)"
if python3 - <<'PY'
import importlib.util, sys
spec = importlib.util.spec_from_file_location("cs", "scripts/_caption_shape.py")
cs = importlib.util.module_from_spec(spec); spec.loader.exec_module(cs)
bad = []
# 🔴 우리 캡션 착지 질문 55줄 중 12줄이 이 꼴이다 — 옛 6개 목록으로는 하나도 안 걸렸다
for q in ("부모님들은 뭐라고 해주시나요?", "책 넘기기 전에 무슨 질문을 하세요?"):
    if not cs.is_open(q):
        bad.append(f"열린형인데 닫힌형으로 봤다: {q}")
if cs.is_open("이런 경우, 부모도 사과해야 할까요?"):
    bad.append("닫힌형인데 열린형으로 봤다")
# 이월 #12 — 따옴표 안의 «?» 는 장면이지 질문이 아니다 (`_asking_marks` 와 같은 자)
hook = '어젯밤에 아이가 "엄마, 나 못해?" 하고 물었어요.\n\n부모님들은 어떻게 하세요?'
if cs.last_question(hook) != "부모님들은 어떻게 하세요?":
    bad.append(f"착지 질문을 잘못 골랐다: {cs.last_question(hook)!r}")
if cs.last_question('아이가 "왜?" 하고 물었어요.') != "":
    bad.append("인용만 있는 줄을 착지 질문으로 봤다")
# 게이트가 자기 목록을 안 갖는다 (사전 두 벌 금지)
src = open("scripts/check-comment.py", encoding="utf-8").read()
if '"어디까지"' in src:
    bad.append("check-comment.py 가 열린형 표지 목록을 또 들고 있다")
for b in bad:
    print("      " + b)
sys.exit(1 if bad else 0)
PY
then ok "OPEN_MARK·last_question 이 «_caption_shape.py» 한 곳에서 나온다"
else ng "공유 모듈이 갈렸다 — 사전을 두 벌 두면 한쪽만 고치는 사고가 난다"; fi

# 🔴 2026-09-01 (P1 게이트 감사 §3-③) — B5·B7 이 «어느 시험도 안 재는» 규칙이었다.
#    B5 는 회귀 이력이 실재한다: «인가요» 꼴을 CHOICE 가 못 받아 **사용자가 Buffer 에서
#    직접 고친 정상 원고 4편을 반려**했다 (check-comment.py CHOICE ④ · 2026-08-26).
#    정규식 한 줄이 네 갈래를 감당하므로 네 갈래 + 반려됐던 실문장을 여기 못 박는다.
echo "── B5 «보기» 네 갈래 (CHOICE ①~④ · 2026-08-26 «인가요» 회귀)"
# mkc <폴더이름> <착지 질문부> — 다른 규칙은 전부 통과하는 첫 댓글에 질문부만 바꿔 끼운다.
mkc() {
  local d="$TMP/$1"; mkdir -p "$d"
  printf '어젯밤에도 현관 앞에서 삼십 분을 서 있었어요.\n달래도 안 되고, 혼내도 안 되고요.\n\n솔직히 그날은 그냥 나가버리고 싶었어요.\n\n%s\n' "$2" > "$d/comment.txt"
  echo "$d"
}
b5c() { python3 scripts/check-comment.py "$1" 2>&1 | grep -c 'B5 질문 뒤에'; }

D="$(mkc b5-1-인지 '부모님들은 먼저 다가가시는지, 그냥 기다리시는지 궁금해요?')"
[ "$(b5c "$D")" = 0 ] && ok "①「A인지, B인지」를 B5 보기로 알아본다" \
                      || ng "①「A인지, B인지」를 B5 보기로 못 알아봤다"
D="$(mkc b5-2-나요 '부모님들은 먼저 달래시나요, 다 울게 두시나요?')"
[ "$(b5c "$D")" = 0 ] && ok "②「A하시나요, B하시나요」를 B5 보기로 알아본다" \
                      || ng "②「A하시나요, B하시나요」를 B5 보기로 못 알아봤다"
D="$(mkc b5-3-본보기 '그날 밤 다들 어떻게 넘기셨어요?
"그때 나는 이렇게 했다" 하는 경험담 좀 풀어주세요.')"
[ "$(b5c "$D")" = 0 ] && ok "③ 답의 본보기 문장을 B5 보기로 알아본다 (사용자 원고 2026-08-20 꼴)" \
                      || ng "③ 본보기 문장을 B5 보기로 못 알아봤다"
# 🔴 ④ 회귀의 실문장 — 사용자가 Buffer 에서 고친 원고 그대로다 (내일이면 · 못하면어떡해).
#    옛 CHOICE ② 의 «나요,…나요» 가 이 둘을 못 받아 정상 원고를 반려했다.
D="$(mkc b5-4-인가요 '부모님에게는 위로인가요, 아쉬움인가요?')"
[ "$(b5c "$D")" = 0 ] && ok "④「A인가요, B인가요」를 B5 보기로 알아본다 (내일이면 실문장)" \
                      || ng "④「인가요」 B5 회귀 — 반려됐던 실문장을 또 반려한다"
D="$(mkc b5-4-편인가요 '일부러 들려주는 편인가요, 되도록 숨기는 편인가요?')"
[ "$(b5c "$D")" = 0 ] && ok "④「A편인가요, B편인가요」를 B5 보기로 알아본다 (못하면어떡해 실문장)" \
                      || ng "④「편인가요」 B5 회귀 — 반려됐던 실문장을 또 반려한다"
D="$(mkc b5-4-물음표 '그 자리에서 바로 잡아주시나요? 나중에 따로 말하시나요?')"
[ "$(b5c "$D")" = 0 ] && ok "④ 물음표로 가른 「A하시나요? B하시나요?」도 B5 보기로 받는다" \
                      || ng "④ 물음표 구분자를 B5 보기로 못 알아봤다"
# 🔴 양방향 — 보기가 정말 없으면 경고가 떠야 한다. 이 단언이 없으면 CHOICE 가 통째로
#    사라져도(모든 질문을 보기로 인정해도) 위 여섯이 전부 초록이다 (CLAUDE.md §9).
D="$(mkc b5-보기없음 '부모님들은 다들 어떻게 하고 계세요?')"
[ "$(b5c "$D")" = 1 ] && ok "보기 없는 질문에는 B5 경고가 뜬다 (양방향)" \
                      || ng "보기 없는 질문이 B5 경고 없이 지나갔다 — 규칙이 죽었다"
run fail "B5 열린 질문이 없다" "$(mkc b5-질문없음 '오늘도 다들 고생 많으셨어요.')"

echo "── B7 시대 분기 (ADR-0014 첫 댓글 3~5개 ↔ ADR-0031 캡션 맨 끝 · 경계 2026-08-19)"
# 🔴 하드 실패 규칙인데(err) 시대 분기가 있어 조용히 틀리기 좋은 자리다 (감사 §3-③).
#    폴더명 날짜가 규격을 정한다 — 같은 첫 댓글이 날짜에 따라 통과/반려가 갈려야 한다.
OLDQ='부모님들은 먼저 달래시나요, 다 울게 두시나요?

#육아일상 #네살아이 #부모마음 #떼쓰기'
D="$(mkc 2026-08-16-옛편정상 "$OLDQ")"
[ "$(python3 scripts/check-comment.py "$D" 2>&1 | grep -c 'B7')" = 0 ] \
  && ok "옛 편(ADR-0014)의 첫 댓글 해시태그 4개는 B7 이 통과시킨다" \
  || ng "옛 편의 정상 해시태그를 B7 이 반려했다"
run fail "B7 해시태그가 2개 — 3~5개다 (ADR-0014 시절 편)" \
  "$(mkc 2026-08-16-옛편두개 '부모님들은 먼저 달래시나요, 다 울게 두시나요?

#육아일상 #부모마음')"
# 🔴 소급 면제는 면제지 강제가 아니다 (2026-08-24 사용자 «첫 댓글이 없는 게 좋은 거고») —
#    옛 편을 오늘 다시 쓰면 태그 0개가 정답이다. 실측: 거짓말(08-17) 편이 이걸로 반려됐었다.
D="$(mkc 2026-08-16-옛편무태그 '부모님들은 먼저 달래시나요, 다 울게 두시나요?')"
[ "$(python3 scripts/check-comment.py "$D" 2>&1 | grep -c 'B7')" = 0 ] \
  && ok "옛 편의 해시태그 0개도 B7 이 통과시킨다 (면제지 강제가 아니다)" \
  || ng "옛 편에 B7 이 옛 규격을 강요했다 — 2026-08-24 에 고친 자리가 되살아났다"
run fail "B7 첫 댓글에 해시태그 4개" \
  "$(mkc 2026-08-26-새편태그 "$OLDQ")"
# 캡션 쪽 — ADR-0031 이후 편은 해시태그가 캡션 맨 끝 3~5개다. 모자라면 잡는다.
# 🔴 v4 표본에서 깎는다 — 옛 v3 표본을 «2026-09-0x» 이름으로 복사하면 A2 상한까지
#    같이 떨어져서 «무엇을 재는 검사인지»가 흐려진다 (2026-09-01 · ADR-0162).
cp -R "$FIX/2026-09-01-pass-질문근거있음" "$TMP/2026-09-05-캡션태그부족"
fixdate "$TMP/2026-09-05-캡션태그부족"
python3 - "$TMP/2026-09-05-캡션태그부족/caption.txt" <<'PY'
import sys
p = sys.argv[1]
t = open(p, encoding="utf-8").read().replace(
    "#육아 #한글떼기 #문해력 #그림책 #리틀테일", "#육아 #한글떼기")
open(p, "w", encoding="utf-8").write(t)
PY
run fail "B7 캡션 해시태그가 2개" "$TMP/2026-09-05-캡션태그부족"

echo "── A10 시대 분기 (ADR-0206 · 경계 2026-08-26 = 정체성 2줄이 캡션에 들어온 날)"
# 🔴 문구에는 갈래가 없다 — **이 줄을 가진 편은 전부** 현행 문구여야 한다. 갈리는 건
#    «이 줄을 요구하는가»뿐이고, 08-26 이전 편은 꼬리 골격이 통째로 달라 그 줄이 없었다.
#    이 두 단언이 없으면 경계를 지우거나 옮겨도 초록이다 (CLAUDE.md §9).
cp -R "$FIX/fail-하는일옛문구" "$TMP/2026-08-25-A10옛시대"
[ "$(python3 scripts/check-comment.py "$TMP/2026-08-25-A10옛시대" 2>&1 | grep -c '· caption · A10')" = 0 ] \
  && ok "옛 시대(08-25) 편은 A10 이 하드로 안 잡는다 — 그 줄이 없던 규격이다" \
  || ng "옛 시대 편을 A10 이 반려했다 — 없던 규격을 소급했다"
cp -R "$FIX/fail-하는일옛문구" "$TMP/2026-08-26-A10새시대"
run fail "A10 «하는 일» 한 줄이 없다" "$TMP/2026-08-26-A10새시대"

# ── 🔴 v4 · 캡션은 질문 한 줄이다 (2026-09-01 · ADR-0162) ─────────────────────
#    실측이 뒤집었다 — 첫 v3 편이 조회 N · 댓글 N · 팔로우 N. 인스타는 «더 보기» 위에
#    두 줄만 보여주는데 v3 골격은 질문이 **네 번째 덩어리**였다. 그래서 A2 의 하한(덩어리
#    2개 이상)이 v4 에서는 **상한**으로 뒤집힌다.
echo "── v4 훅부는 질문 한 줄이다 (ADR-0162 · V4_DATE 2026-09-01)"
# 🔴 v4 골격이 나머지 규칙(A3·A6·A8·A9·B7·Q1~Q3)을 **전부** 통과하는지는 위
#    «착지 질문 근거» 절의 `2026-09-01-pass-*` 표본이 이미 재고 있다 — 그 표본들이
#    ADR-0162 로 v4 골격(질문 한 줄 + 서명 블록)으로 다시 쓰였기 때문이다.
#    여기서는 **상한이 실제로 걸리는가**만 격리해서 본다.
cp -R "$FIX/2026-09-01-pass-질문근거있음" "$TMP/2026-09-06-v4인데두덩어리"
fixdate "$TMP/2026-09-06-v4인데두덩어리"
python3 - "$TMP/2026-09-06-v4인데두덩어리/caption.txt" <<'PY'
import sys
p = sys.argv[1]
t = open(p, encoding="utf-8").read()
# 질문 앞에 v3 시절의 «장면 고백» 한 덩어리를 되살린다 — 이모지는 안 붙인다
# (한 표본이 여러 이유로 떨어지면 무엇을 재는 검사인지 흐려진다).
open(p, "w", encoding="utf-8").write(
    "어젯밤에 아이가 그림책을 펴더니 글자는 건너뛰고 그림만 짚었어요.\n\n" + t)
PY
run fail "A2 캡션 훅부가 2덩어리" "$TMP/2026-09-06-v4인데두덩어리"
# 🔴 **양방향** — 옛 편에서는 하한이 그대로 살아 있어야 한다. 이 단언이 없으면 v4 분기가
#    옛 시대까지 삼켜도(즉 A2 가 통째로 사라져도) 시험이 초록불이다 (CLAUDE.md §9).
run fail "A2 캡션 훅부가 1덩어리" "$FIX/fail-고백이없다"

echo "── v4 는 캡션 연구 문단(A7·A25)을 요구하지 않는다 (ADR-0162 이 ADR-0093 §1 을 갈음)"
# 🔴 A2 상한과 A7 강제를 같이 켜 두면 v4 편은 **어느 쪽으로도 통과할 수 없다** —
#    연구를 넣으면 덩어리가 둘이 되고, 안 넣으면 A7 이 떨어진다.
A7OUT="$(python3 scripts/check-comment.py "$FIX/2026-09-01-pass-질문근거있음" 2>&1)"
[ "$(printf '%s' "$A7OUT" | grep -c 'A7')" = 0 ] \
  && ok "v4 편은 연구 문단이 없어도 A7 이 안 뜬다" \
  || { ng "v4 편에 A7 이 떴다 — 갈음이 안 걸렸다"; printf '%s\n' "$A7OUT" | sed 's/^/      /'; }
# 🔴 **양방향** — 옛 편에서는 A7 이 그대로 살아 있어야 한다. 갈음은 날짜로 가른 것이지
#    규칙을 지운 게 아니다(소급 면제는 «면제지 강제가 아니다»와 같은 계열).
cp -R "$FIX/pass-고백캡션" "$TMP/옛편-연구없음"
python3 - "$TMP/옛편-연구없음/caption.txt" <<'PY'
import re, sys
p = sys.argv[1]
t = open(p, encoding="utf-8").read()
# 연구 문단 한 덩어리만 들어낸다 — 나머지(장면·실토·질문·서명)는 규격 그대로다
t = re.sub(r"부부에게 2주 동안.*?\(Laurenceau 외, JPSP, 1998\)\n\n", "", t, flags=re.S)
open(p, "w", encoding="utf-8").write(t)
PY
run fail "A7 연구 한 문단이 없다" "$TMP/옛편-연구없음"

# 🔴 **R1 도 같이 갈음해야 한다.** A7 과 A25 은 같은 지시(「캡션에 무조건 연구」)를 두
#    세션이 따로 구현한 자리다(check-comment.py `main()` 주석). A7 만 풀고 A25 을 두면
#    v4 편이 **옆문으로** 반려되고, 고친 사람은 A7 만 보고 있어서 원인을 못 찾는다.
echo "── R1(연구 컷 없는 편은 캡션이 진다)도 v4 에서 갈음된다"
mkr1() { # mkr1 <폴더이름> — 연구 컷 없는 대본 + 연구 없는 v4 캡션
  local d="$TMP/$1"; mkdir -p "$d"
  cp "$FIX/2026-09-01-pass-질문근거있음/caption.txt" "$d/caption.txt"
  cp "$FIX/2026-09-01-pass-질문근거있음/caption-question.json" "$d/caption-question.json"
  printf '{"meta":{},"cuts":[{"n":0}]}\n' > "$d/storyboard.json"
  echo "$d"
}
D="$(mkr1 2026-09-07-v4-연구컷없음)"
[ "$(python3 scripts/check-comment.py "$D" 2>&1 | grep -c 'A25')" = 0 ] \
  && ok "v4 편은 연구 컷도 캡션 연구도 없어도 A25 이 안 뜬다" \
  || ng "v4 편에 A25 이 떴다 — A7 만 갈음하고 A25 을 놔뒀다"
# 양방향 — 옛 편(V4_DATE 이전)에서는 A25 이 그대로 산다.
D="$(mkr1 2026-08-31-옛편-연구컷없음)"
[ "$(python3 scripts/check-comment.py "$D" 2>&1 | grep -c 'A25 연구 컷이 없는 편인데')" = 1 ] \
  && ok "옛 편은 A25 이 그대로 산다 (갈음은 날짜로 가른 것이다)" \
  || ng "옛 편에서 A25 이 사라졌다 — 갈음이 시대를 넘어 샜다"

echo "── v4 이모지는 «문단 끝에 하나»가 곧 상한이다 (warn · ADR-0162)"
# 🔴 ADR-0113 의 «고백부 3~4개»는 고백부가 문단 넷이던 시절 값이다. v4 훅부는 문단
#    하나라 그 규격을 그대로 두면 v4 편이 **전부** «이모지 부족»으로 반려된다 —
#    규칙이 «실패»가 아니라 **엉뚱한 것을 실패시키는** 자리다.
# ① 제일 큰 위험 — v4 편은 이모지가 **0개여도** 통과해야 한다. 사용자가 확정한 골격
#    자체에 이모지가 없다(「부모님들은 아이가 글자를 못 읽을 때 어떻게 하세요?」).
v4emo() { # v4emo <폴더이름> <질문 꼬리> — 질문 줄과 근거 파일을 함께 바꾼다
  local d="$TMP/$1"; rm -rf "$d"; cp -R "$FIX/2026-09-01-pass-질문근거있음" "$d"
  TAIL="$2" python3 - "$d" <<'PY'
import json, os, sys
d, tail = sys.argv[1], os.environ["TAIL"]
old = "부모님들은 아이가 글자를 못 읽을 때 어떻게 하세요? 🥹"
new = ("부모님들은 아이가 글자를 못 읽을 때 어떻게 하세요?" + tail).rstrip()
p = os.path.join(d, "caption.txt")
# 🔴 반드시 **먼저 읽고** 쓴다 — `open(p,"w").write(open(p).read())` 는 바깥 open 이
#    먼저 평가돼 파일을 비우고, 안쪽 read 가 빈 문자열을 돌려준다.
t = open(p, encoding="utf-8").read()
open(p, "w", encoding="utf-8").write(t.replace(old, new))
j = os.path.join(d, "caption-question.json")
o = json.load(open(j, encoding="utf-8")); o["chosen"]["line"] = new
json.dump(o, open(j, "w", encoding="utf-8"), ensure_ascii=False, indent=2)
PY
  fixdate "$d"
  echo "$d"
}
_E8="$(v4emo 2026-09-08-이모지없음 '')"; v5 "$_E8"
run pass - "$_E8"
# ② 상한 초과는 **경고지 실패가 아니다** — 이모지 개수는 구조를 지지 않는다.
#    🔴 «실패가 아니다»를 rc 로만 재면 안 된다. 규칙이 통째로 사라져도 rc 는 0이다.
#    경고가 **실제로 떴는지**까지 본다 (CLAUDE.md §9 «조용히 죽는 게이트»).
EOUT="$(python3 scripts/check-comment.py "$(v4emo 2026-09-09-이모지둘 ' 🥹🤍')" 2>&1)"
if [ "$(printf '%s' "$EOUT" | grep -c '⚠️.*이모지가 훅부에 2개')" = 1 ] \
   && [ "$(printf '%s' "$EOUT" | grep -c '· caption · 이모지')" = 0 ]; then
  ok "v4 이모지 상한 초과는 경고로만 뜬다 (양방향 — 경고가 실제로 뜬다)"
else
  ng "v4 이모지 규칙이 죽었거나 실패로 잡혔다"; printf '%s\n' "$EOUT" | sed 's/^/      /'
fi
# 양방향 — 옛 편에서는 이모지 0개가 그대로 실패다 (`fail-이모지부족` 이 그 자리다).

# ── 캡션 v5 — 훅 한 줄 + 간판 (2026-09-13~ · 사장님이 인스타에서 바꾼 실물) ──────────
# 🔴 **규격에 시험을 붙인다.** 이 레포는 «규칙은 세우고 기계는 안 붙여» 같은 사고를 여러 번
#    겪었다(CLAUDE.md §6·§9). v5 는 문서가 아니라 실물에서 왔으므로 더더욱 자가 필요하다.
echo "── 캡션 v5 (2026-09-13~) — 훅 한 줄 + 간판"
v5cap() { # v5cap <폴더이름> <캡션본문>
  # 🔴 **레포 안에 만들지 않는다** (2026-09-19). 옛 판은 `$FIX`(tests/fixtures/caption)
  #    아래에 만들고 안 치워서, 시험을 돌릴 때마다 untracked 폴더 일곱이 남았다 —
  #    추적되는 «시험지» 51개 옆에 섞여서 어느 게 표본이고 어느 게 찌꺼기인지 갈리지 않았다.
  #    `$TMP` 는 242 줄에서 trap 으로 치운다. 검사기는 경로를 인자로 받으므로 어디 있어도 된다
  #    (폴더 «이름»만 날짜 판정에 쓰인다 — `_ep_date`).
  local d="$TMP/fix/$1"; mkdir -p "$d"
  printf '%s' "$2" > "$d/caption.txt"
  python3 - "$d" <<'PYV' || true
import json, os, sys
d = sys.argv[1]
json.dump({"meta": {"coverQuote": "엄마, 물//먹고 싶어", "series": "속마음 ==극장=="},
           "cuts": [{"n": 1, "kind": "scene", "vo": ["\"엄마, 물 먹고 싶어.\""]}],
           "cta": {}}, open(os.path.join(d, "storyboard.json"), "w"), ensure_ascii=False)
PYV
  echo "$d"
}
_V5OK='엄마, 물 먹고 싶어

—
🎬 Little Tale (@littletale.kids) | 속마음 극장
아이의 속마음을 들려주는 공간

#육아 #훈육 #엄마마음 #아이마음 #리틀테일
'
run pass - "$(v5cap 2026-09-18-v5정상 "$_V5OK")"
# ① 덩어리가 셋이 아니면 반려 — v4 의 제품 줄이 되살아난 경우가 이 자리다
run fail "V1 캡션은 **덩어리 셋**이다" "$(v5cap 2026-09-18-v5네덩어리 "$_V5OK
동화를 읽는 아이에서 동화를 만드는 아이로, 곧 나와요.
")"
# ② 부름표·질문이 되살아나면 반려 (v4 회귀 방지)
run fail "V2 부름표" "$(v5cap 2026-09-18-v5부름표 '[같이 이야기해요 💬] 어떻게 하세요?

—
🎬 Little Tale (@littletale.kids) | 속마음 극장
아이의 속마음을 들려주는 공간

#육아 #훈육 #엄마마음
')"
# ③ 간판 두 줄은 글자까지 같아야 한다
run fail "V4 간판 두 줄이 다르다" "$(v5cap 2026-09-18-v5간판틀림 '엄마, 물 먹고 싶어

—
리틀테일 (@littletale.kids)
아이의 속마음을 들려주는 공간

#육아 #훈육 #엄마마음
')"
# ④ 해시태그 개수
run fail "V5 해시태그는 3~5개다" "$(v5cap 2026-09-18-v5태그둘 '엄마, 물 먹고 싶어

—
🎬 Little Tale (@littletale.kids) | 속마음 극장
아이의 속마음을 들려주는 공간

#육아 #훈육
')"
# ⑤ 🔴 **소급 금지 — 양방향.** v5 규칙이 옛 편에 새면 재고가 전부 반려된다.
_OLD="$(v5cap 2026-09-12-v5소급금지 "$_V5OK")"
if python3 scripts/check-comment.py "$_OLD" 2>&1 | grep -q "V4 간판\|V1 캡션은"; then
  ng "v5 규칙이 2026-09-13 이전 편에 샜다 — 소급 금지가 깨졌다"
else
  ok "v5 규칙은 2026-09-13 이전 편에 안 걸린다 (소급 금지)"
fi
# ══ 간판 둘째 줄이 배우 이름을 진다 (2026-09-21~ · ADR-0442) ══════════════════════
# 🔴 **네 갈래를 다 민다.** 새 문장만 시험하면 «창»과 «소급 금지»가 헛돈다 —
#    이 파일이 ⑤에서 이미 배운 것이다(규칙이 옛 편에 새면 재고가 전부 반려된다).
_MILLI='엄마, 물 먹고 싶어

—
🎬 Little Tale (@littletale.kids) | 속마음 극장
여섯 살 밀리의 속마음을 들려주는 공간

#육아 #훈육 #엄마마음 #아이마음 #리틀테일
'
# ⓐ 창 뒤(09-30~)는 **새 줄만** 통과한다
run pass - "$(v5cap 2026-09-30-밀리간판 "$_MILLI")"
# ⓑ 같은 날짜에 옛 줄이면 반려 — 양방향이라야 가드다
run fail "V4 간판 두 줄이 다르다" "$(v5cap 2026-09-30-밀리없음 "$_V5OK")"
# ⓒ 전환 창(09-21~09-29)은 **둘 다** 통과한다 — 이미 나간 편을 지키는 자리다
run pass - "$(v5cap 2026-09-22-창새줄 "$_MILLI")"
run pass - "$(v5cap 2026-09-22-창옛줄 "$_V5OK")"
# ⓓ 🔴 **소급 금지 — 양방향.** 창 이전(~09-20) 편에 새 줄을 넣으면 반려여야 한다.
#    안 그러면 재고 편의 캡션이 «둘 다 맞는» 상태가 되어 규격이 두 벌로 갈린다.
run fail "V4 간판 두 줄이 다르다" "$(v5cap 2026-09-18-밀리너무이름 "$_MILLI")"
# ⓔ 🔴 **생성기도 날짜를 따른다** — 검사기만 바뀌면 생성본이 자기 게이트에 걸린다
_GENM="$TMP/fix/2026-09-30-밀리생성본"; mkdir -p "$_GENM"
python3 - "$_GENM" <<'PYM'
import json, os, sys
json.dump({"meta": {"coverQuote": "엄마, 물//먹고 싶어", "series": "속마음 ==극장==",
                    "title": "\"엄마, 물 먹고 싶어\"//그날 밤의 ==속마음=="},
           "cuts": [{"n": 1, "kind": "scene", "vo": ["\"엄마, 물 먹고 싶어.\""]}],
           "cta": {}}, open(os.path.join(sys.argv[1], "storyboard.json"), "w"), ensure_ascii=False)
PYM
python3 scripts/make-caption.py "$_GENM" >/dev/null 2>&1
# 🔴 **2026-09-21 에 이 단언이 뒤집혔다** (사장님 「지금 캡션 규칙 다삭제」). 09-30 편은
#    이제 v6 이라 **간판이 아예 없다** — 옛 판은 「여섯 살 밀리」가 나오기를 요구했고,
#    규격이 갈린 뒤에도 그대로 두면 **시험이 죽은 규격을 지키며 새 생성기를 반려한다.**
#    축은 그대로 살린다: «생성기와 검사기가 같은 시대를 보는가».
if grep -q "Little Tale (@\|리틀테일 (@" "$_GENM/caption.txt" 2>/dev/null; then
  ng "09-30 편(v6)인데 생성기가 간판을 달았다 — 생성기가 옛 시대에 남았다"
elif python3 scripts/check-comment.py "$_GENM" 2>&1 | grep -qE "· caption · (A1[4-9]|A2[0-2]|V[1-9])"; then
  ng "생성기↔검사기가 갈렸다 — v6 생성본이 A13(자리표시자) 밖의 규칙에 걸린다"
  python3 scripts/check-comment.py "$_GENM" 2>&1 | sed 's/^/      /'
else
  ok "09-30 편은 생성기가 v6 뼈대(간판 없음)를 내고, 자리표시자 말고는 안 걸린다 (배선)"
fi
# 🔴 그리고 **자리표시자를 채우면 통과해야 한다** — 뼈대가 규격 밖이면 사람이 채워도 못 낸다.
_GENF="$TMP/fix/2026-09-30-v6채운본"; mkdir -p "$_GENF"
# 🔴 자리표시자를 **전부** 채운다 — 하나라도 남기면 A13 에 걸려서 이 시험이 «채운 뼈대»가
#    아니라 «덜 채운 뼈대»를 재게 된다. 이 대본 표본은 속마음·연구 칸도 비어 나온다.
python3 - "$_GENM/caption.txt" "$_GENF/caption.txt" <<'PYF'
import re, sys
t = open(sys.argv[1], encoding="utf-8").read()
fill = ["왜 자꾸 다시 물을까요?", '"목마른 건 아닌데 엄마가 한 번 더 왔으면 했어"',
        "4~6세 아이를 본 연구에서, 잠들기 전 요청은 목마름보다 곁에 있어 달라는 신호였어요",
        '"한 번만 더 안아 줄까?"']
for f in fill:
    t = re.sub(r"\[[^\]]{4,}\]", lambda m, v=f: v, t, count=1)
assert "[" not in re.sub(r"#\S+", "", t), "자리표시자가 남았다 — fill 을 늘려라"
open(sys.argv[2], "w", encoding="utf-8").write(t)
PYF
run pass - "$_GENF"

# ⑥ 🔴 **생성기 ↔ 검사기 배선** — build_v5 가 만든 것이 그대로 통과해야 한다
_GEN="$TMP/fix/2026-09-18-v5생성본"; mkdir -p "$_GEN"   # 레포 안에 안 만든다 (위 v5cap 주석)
python3 - "$_GEN" <<'PYG'
import json, os, sys
json.dump({"meta": {"coverQuote": "엄마, 물//먹고 싶어", "series": "속마음 ==극장==",
                    "title": "\"엄마, 물 먹고 싶어\"//그날 밤의 ==속마음=="},
           "cuts": [{"n": 1, "kind": "scene", "vo": ["\"엄마, 물 먹고 싶어.\""]}],
           "cta": {"soft": "동화를 읽는 아이에서 동화를 만드는 아이로, 곧 나와요."}},
          open(os.path.join(sys.argv[1], "storyboard.json"), "w"), ensure_ascii=False)
PYG
python3 scripts/make-caption.py "$_GEN" >/dev/null 2>&1
if [ -f "$_GEN/caption.txt" ] && python3 scripts/check-comment.py "$_GEN" >/dev/null 2>&1; then
  ok "build_v5 생성본이 check_caption_v5 를 통과한다 (배선)"
else
  ng "생성기와 검사기가 갈렸다 — build_v5 산출물이 게이트에 반려됐다"
  python3 scripts/check-comment.py "$_GEN" 2>&1 | sed 's/^/      /'
fi
# ⑦ 🔴 제품 줄이 v5 생성본에 안 실린다 (cta.soft 가 있어도)
if grep -q "동화를 읽는 아이" "$_GEN/caption.txt" 2>/dev/null; then
  ng "v5 생성본에 제품 줄(cta.soft)이 실렸다 — v5 에서 걷어낸 것이다"
else
  ok "v5 생성본은 cta.soft 가 있어도 제품 줄을 안 싣는다"
fi

# ⑧ 🔴 대사 두 개 대구 제목이 안 깨진다 — 실측 1위 문형이다 (2026-09-19 · ADR-0439)
#    옛 판은 조각을 **이어 붙인 뒤** 따옴표를 벗겨서 가운데 것만 남겼다:
#      `"오늘 뭐 했어?"//"몰라"` → `오늘 뭐 했어?" "몰라`  (팔로우 1위 편이 이 상태로 게시됐다)
_FQ="$(python3 - <<'PYQ'
import importlib.util
spec = importlib.util.spec_from_file_location("cc", "scripts/check-comment.py")
cc = importlib.util.module_from_spec(spec); spec.loader.exec_module(cc)
print(cc._flat_quote('"오늘 뭐 했어?"//"몰라"'))
PYQ
)"
if [ "$_FQ" = "오늘 뭐 했어? 몰라" ]; then
  ok "대사 두 개 대구 제목이 안 깨진다 (_flat_quote)"
else
  ng "_flat_quote 가 대구 제목을 깨뜨린다: [$_FQ]"
fi

# ⑨ 🔴 **생성기와 같은 함수를 안 거치는 독립 가드**가 산다 — 검사기가 자기를 검사하면 안 된다
_V7="$(python3 - <<'PYV'
import importlib.util
spec = importlib.util.spec_from_file_location("cc", "scripts/check-comment.py")
cc = importlib.util.module_from_spec(spec); spec.loader.exec_module(cc)
bad = '오늘 뭐 했어?" "몰라\n\n—\n🎬 Little Tale (@littletale.kids) | 속마음 극장\n아이의 속마음을 들려주는 공간\n\n#육아'
err, _ = cc.check_caption_v5(bad, "2026-09-25-몰라만해")
print("CAUGHT" if any("V7" in e for e in err) else "MISSED")
PYV
)"
if [ "$_V7" = "CAUGHT" ]; then
  ok "깨진 첫 줄을 독립 가드(V7)가 잡는다"
else
  ng "V7 독립 가드가 깨진 첫 줄을 놓쳤다"
fi

echo "── v7 이야기형 (2026-10-02 사장님 확정 · A29~A33 = 사장님 문서 C1~C5)"
# 🔴 **이 일곱은 사장님 쪽에서 이미 쓰여 나간 글이다** — 인스타 게시 EP.19·21·22·23·25 와
#    Buffer 예약 EP.26·27. 규격 문서(`docs/CAPTION-COMMENT.md` §v7)보다 이쪽이 정본이고,
#    **게이트가 이걸 반려하면 틀린 건 게이트다**(ADR-0061).
#    실측으로 걸렸던 것(2026-10-02): 옛 A19 부모탓 자(`[셨시]죠\s*\?`)를 그대로 대면
#    포맷의 초대말 「🙋 이런 적 있으시죠?」에 걸려 **일곱이 전부 반려된다.**
for _f in "$FIX"/2026-10-25-pass-v7s-ep*; do run pass - "$_f"; done

# 🔴 반례는 **각자 제 규칙으로만** 떨어진다 (v6 표본에서 배운 것 — 길이에 먼저 걸려
#    정작 재려던 규칙을 한 번도 안 재는 일이 있었다).
run fail "A29 칸 머리가 없다"     "$FIX/2026-10-25-fail-v7s-머리빠짐"
run fail "A29 칸 순서가"          "$FIX/2026-10-25-fail-v7s-순서바뀜"
run fail "A30 꺾쇠 괄호가 있다"    "$FIX/2026-10-25-fail-v7s-꺾쇠"
run fail "A30 강조용 작은따옴표"   "$FIX/2026-10-25-fail-v7s-작은따옴표"
run fail "A31 줄표"               "$FIX/2026-10-25-fail-v7s-줄표"
run fail "A32 부모인 척"          "$FIX/2026-10-25-fail-v7s-부모인척"
run fail "A32 부모 탓"            "$FIX/2026-10-25-fail-v7s-부모탓"
run fail "A33 해시태그가"          "$FIX/2026-10-25-fail-v7s-해시태그"
# 🔴 **번호를 되살리면 걸린다** (2026-10-02 · ADR-0610). 이 표본이 없으면
#    누가 `make-caption` 에 `[EP.NN]` 한 줄을 되돌려도 아무 시험도 안 빨개진다.
run fail "A29 캡션 머리의"        "$FIX/2026-10-25-fail-v7s-회차번호"

# 🔴 **기계가 안 보는 자리를 숨기지 않는다.** 사장님 지시: 「문장 표현은 검사로 묶지
#    않는다(창의성을 막지 않기 위해)」. 그래서 §2 의 «은유 금지»는 **사람이 보는 칸**이고
#    이 표본은 기계로는 통과한다 — 그 사실 자체를 시험으로 박아 둔다. 통과가 **뒤집히면**
#    누군가 검사를 §2 까지 넓힌 것이니, 그때는 이 줄과 사장님 지시를 같이 읽어야 한다.
run pass - "$FIX/2026-10-25-pass-v7s-은유는기계가안본다"

# 🔴 **옛 정보형은 그 시대의 자로 잰다** (소급 0). 열다섯 편이 그 자로 쓰였고 열셋이 나갔다.
_INFO="$(python3 - <<'PYI'
import importlib.util
s = importlib.util.spec_from_file_location("cc", "scripts/check-comment.py")
cc = importlib.util.module_from_spec(s); s.loader.exec_module(cc)
info = open("output/drafts/2026-10-04-물줘/caption.txt", encoding="utf-8").read()
story = open("tests/fixtures/caption/2026-10-25-pass-v7s-ep22-다해야돼/caption.txt",
             encoding="utf-8").read()
print("OK" if (not cc.caption_is_v7_story(info) and cc.caption_is_v7(info)
               and cc.caption_is_v7_story(story)) else "BAD")
PYI
)"
if [ "$_INFO" = "OK" ]; then
  ok "옛 정보형(1️⃣ ✨ 📌)은 정보형 자로, 이야기형은 이야기형 자로 간다"
else
  ng "갈래 가르기가 틀렸다 — 정보형 캡션이 이야기형 자를 받거나 그 반대다"
fi

# 🔴 **칸 머리가 편마다 같아도 중복이 아니다.** 「🧠 그런데 그때 아이 마음은 이래요.」는
#    정규화하면 14자라 두 편만 있어도 B3 중복으로 잡힌다 — 포맷이 고정한 문장은 «표현의
#    겹침»이 아니다. 서명 블록을 먹이에서 뺀 것과 같은 자리다.
run pass - "$FIX/2026-10-25-pass-v7s-ep19-내가안했어" "$FIX/2026-10-25-pass-v7s-ep22-다해야돼"

# ── A34 (2026-10-06 · ADR-0655) — 「한 번에 읽히나」 ─────────────────────────────
# 🔴 넷 다 **경고**다. 그래서 `run pass` 로 «통과는 하는데 그 말이 찍히나»를 본다 —
#    여기서 pass 가 fail 로 바뀌면 누군가 A34 를 하드로 올린 것이고, 그건 이 파일 머리의
#    「검사기가 사장님 원고를 세 번 반려했다」로 되돌아가는 길이다.
run pass "A34 «A 가 아니라 B»"  "$FIX/2026-10-25-pass-a34-두번읽어야한다"
run pass "A34 35자 넘는 문장이"  "$FIX/2026-10-25-pass-a34-두번읽어야한다"
run pass "A34 가리키는 말이"     "$FIX/2026-10-25-pass-a34-두번읽어야한다"
run pass "A34 평균 문장이"       "$FIX/2026-10-25-pass-a34-두번읽어야한다"

# 🔴 **짝이 없으면 「늘 운다」도 통과한다** — 같은 편을 고쳐 쓴 판에서 넷이 다 사라지는지
#    본다. «없음»은 grep 으로 직접 센다(run 은 있음만 본다).
_A34_OK="$(python3 scripts/check-comment.py "$FIX/2026-10-25-pass-a34-한번에읽힌다" 2>&1 | grep -c 'A34' || true)"
if [ "$_A34_OK" = "0" ]; then
  ok "A34 — 고쳐 쓴 판에서는 넷이 다 사라진다"
else
  ng "A34 가 한 번에 읽히는 판에서도 운다 ($_A34_OK건) — 자가 너무 좁다"
fi

# 🔴 **소급 없음** — 글자가 같아도 폴더 날짜가 2026-10-06 전이면 안 잰다
#    (`new-rules-apply-forward-not-backward`). 두 표본의 caption.txt 는 **같은 파일**이다.
_A34_OLD="$(python3 scripts/check-comment.py "$FIX/2026-10-05-pass-a34-기준일전은안잰다" 2>&1 | grep -c 'A34' || true)"
if [ "$_A34_OLD" = "0" ]; then
  ok "A34 — 기준일 전 편은 같은 글이어도 안 잰다"
else
  ng "A34 가 기준일 전 편까지 잰다 ($_A34_OLD건) — 재고 편이 통째로 빨개진다"
fi

# 🔴 **숨기지 않는다 — 사장님 원고 일곱도 A34 가 운다** (평균 30~37자 · 2026-10-06 실측).
#    오늘 지시(「뇌의 흐름 거치지 않고 바로 이해가 되어야」)가 그 판보다 **더 짧게** 가자는
#    것이라 그렇다. 그래서 A34 는 **경고**이고, 이 표본들은 **계속 통과해야 한다.**
#    통과가 깨지면 그건 A34 가 하드가 됐다는 뜻이다.
run pass - "$FIX/2026-10-25-pass-v7s-ep27-나못해"
run pass - "$FIX/2026-10-25-pass-v7s-ep21-반창고"

echo "── $PASS 통과 · $FAIL 실패"
[ "$FAIL" -eq 0 ]
